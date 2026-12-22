#include "layout_store.h"

//
// NOTE: a session or layout file is user input. A value of the wrong JSON type
// would raise an unrecognized selector exception and abort the daemon, so read
// strings and numbers through these, which give nil for anything else.
//

static inline NSString *layout_store_string(id value)
{
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

static inline id layout_store_number(id value)
{
    return [value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]] ? value : nil;
}

static NSString *layout_store_resolve_path(const char *name_or_path, uint64_t sid)
{
    NSString *home = NSHomeDirectory();
    NSString *dir = [home stringByAppendingPathComponent:@".config/" YABAI_NAME "/layouts"];

    if (!name_or_path || !*name_or_path) {
        int index = space_manager_mission_control_index(sid);
        if (index > 0) {
            return [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"space_%d.json", index]];
        }
        return [dir stringByAppendingPathComponent:@"default.json"];
    }

    NSString *str = [NSString stringWithUTF8String:name_or_path];
    if ([str hasPrefix:@"~/"]) {
        return [home stringByAppendingPathComponent:[str substringFromIndex:2]];
    } else if ([str hasPrefix:@"/"] || [str hasPrefix:@"."]) {
        return str;
    } else {
        if (![str hasSuffix:@".json"]) {
            str = [str stringByAppendingString:@".json"];
        }
        return [dir stringByAppendingPathComponent:str];
    }
}

static NSString *layout_store_resolve_session_path(const char *name_or_path)
{
    NSString *home = NSHomeDirectory();
    NSString *dir = [home stringByAppendingPathComponent:@".config/" YABAI_NAME "/layouts"];

    if (!name_or_path || !*name_or_path) {
        return [dir stringByAppendingPathComponent:@"session.json"];
    }

    NSString *str = [NSString stringWithUTF8String:name_or_path];
    if ([str hasPrefix:@"~/"]) {
        return [home stringByAppendingPathComponent:[str substringFromIndex:2]];
    } else if ([str hasPrefix:@"/"] || [str hasPrefix:@"."]) {
        return str;
    } else {
        if (![str hasSuffix:@".json"]) {
            str = [str stringByAppendingString:@".json"];
        }
        return [dir stringByAppendingPathComponent:str];
    }
}

static bool layout_store_ensure_dir(NSString *path)
{
    NSString *dir = [path stringByDeletingLastPathComponent];
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        return [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    return true;
}

static NSDictionary *layout_store_serialize_node(struct window_node *node)
{
    if (!node) return nil;
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];

    if (window_node_is_leaf(node)) {
        [dict setObject:@"leaf" forKey:@"type"];
        NSMutableArray *apps = [NSMutableArray array];
        NSMutableArray *titles = [NSMutableArray array];
        for (int i = 0; i < node->window_count; ++i) {
            struct window *w = window_manager_find_window(&g_window_manager, node->window_list[i]);
            if (w && w->application && w->application->name) {
                [apps addObject:[NSString stringWithUTF8String:w->application->name]];
                char *title = window_title_ts(w);
                [titles addObject:title ? [NSString stringWithUTF8String:title] : @""];
            }
        }
        [dict setObject:apps forKey:@"apps"];
        [dict setObject:titles forKey:@"titles"];
    } else {
        [dict setObject:@"branch" forKey:@"type"];
        [dict setObject:(node->split == SPLIT_X ? @"horizontal" : @"vertical") forKey:@"split"];
        [dict setObject:@(node->ratio) forKey:@"ratio"];
        if (node->left) {
            NSDictionary *left_dict = layout_store_serialize_node(node->left);
            if (left_dict) [dict setObject:left_dict forKey:@"left"];
        }
        if (node->right) {
            NSDictionary *right_dict = layout_store_serialize_node(node->right);
            if (right_dict) [dict setObject:right_dict forKey:@"right"];
        }
    }

    return dict;
}

static void layout_store_collect_tree_apps(NSDictionary *node_dict, NSMutableArray *apps)
{
    if (!node_dict || ![node_dict isKindOfClass:[NSDictionary class]]) return;
    NSString *type = layout_store_string(node_dict[@"type"]);
    if ([type isEqualToString:@"leaf"]) {
        NSArray *node_apps = node_dict[@"apps"];
        if (node_apps && [node_apps isKindOfClass:[NSArray class]]) {
            for (NSString *a in node_apps) {
                if ([a isKindOfClass:[NSString class]]) [apps addObject:a];
            }
        }
    } else {
        layout_store_collect_tree_apps(node_dict[@"left"], apps);
        layout_store_collect_tree_apps(node_dict[@"right"], apps);
    }
}

bool layout_store_save(uint64_t sid, const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        struct view *view = space_manager_find_view(&g_space_manager, sid);
        if (!view) {
            snprintf(err_msg, err_size, "could not locate view for space %llu", sid);
            return false;
        }

        if (view->layout != VIEW_BSP) {
            snprintf(err_msg, err_size, "can only save layout for BSP spaces (current is %s)", view_type_str[view->layout]);
            return false;
        }

        if (!view->root || (window_node_is_leaf(view->root) && !window_node_is_occupied(view->root))) {
            snprintf(err_msg, err_size, "space has no tiled windows to save");
            return false;
        }

        NSString *path = layout_store_resolve_path(name_or_path, sid);
        if (!layout_store_ensure_dir(path)) {
            snprintf(err_msg, err_size, "could not create directory for '%s'", [path UTF8String]);
            return false;
        }

        NSDictionary *tree_dict = layout_store_serialize_node(view->root);
        if (!tree_dict) {
            snprintf(err_msg, err_size, "failed to serialize window tree");
            return false;
        }

        NSDictionary *root_dict = @{
            @"version": @1,
            @"layout": @"bsp",
            @"top_padding": @(view->top_padding),
            @"bottom_padding": @(view->bottom_padding),
            @"left_padding": @(view->left_padding),
            @"right_padding": @(view->right_padding),
            @"window_gap": @(view->window_gap),
            @"tree": tree_dict
        };

        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root_dict options:NSJSONWritingPrettyPrinted error:&err];
        if (!data || err) {
            snprintf(err_msg, err_size, "JSON serialization error: %s", err ? [[err localizedDescription] UTF8String] : "unknown");
            return false;
        }

        if (![data writeToFile:path atomically:YES]) {
            snprintf(err_msg, err_size, "could not write file to '%s'", [path UTF8String]);
            return false;
        }

        if (out_path && out_path_size > 0) {
            snprintf(out_path, out_path_size, "%s", [path UTF8String]);
        }

        return true;
    }
}

bool layout_store_dump(uint64_t sid, FILE *rsp, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        struct view *view = space_manager_find_view(&g_space_manager, sid);
        if (!view) {
            snprintf(err_msg, err_size, "could not locate view for space %llu", sid);
            return false;
        }

        if (view->layout != VIEW_BSP) {
            snprintf(err_msg, err_size, "can only dump layout for BSP spaces");
            return false;
        }

        if (!view->root || (window_node_is_leaf(view->root) && !window_node_is_occupied(view->root))) {
            snprintf(err_msg, err_size, "space has no tiled windows to dump");
            return false;
        }

        NSDictionary *tree_dict = layout_store_serialize_node(view->root);
        if (!tree_dict) {
            snprintf(err_msg, err_size, "failed to serialize window tree");
            return false;
        }

        NSDictionary *root_dict = @{
            @"version": @1,
            @"layout": @"bsp",
            @"top_padding": @(view->top_padding),
            @"bottom_padding": @(view->bottom_padding),
            @"left_padding": @(view->left_padding),
            @"right_padding": @(view->right_padding),
            @"window_gap": @(view->window_gap),
            @"tree": tree_dict
        };

        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root_dict options:NSJSONWritingPrettyPrinted error:&err];
        if (!data || err) {
            snprintf(err_msg, err_size, "JSON serialization error");
            return false;
        }

        NSString *json_str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (json_str) {
            fprintf(rsp, "%s\n", [json_str UTF8String]);
            [json_str release];
        }

        return true;
    }
}

static struct window_node *layout_store_reconstruct_node(NSDictionary *dict, struct window **avail, bool *used, int avail_count, struct window_node *parent, enum window_node_child child)
{
    if (!dict || ![dict isKindOfClass:[NSDictionary class]]) return NULL;

    NSString *type = layout_store_string(dict[@"type"]);
    if ([type isEqualToString:@"leaf"]) {
        struct window *matched = NULL;
        NSArray *apps = dict[@"apps"];
        if (apps && [apps isKindOfClass:[NSArray class]]) {
            for (NSString *desired_app in apps) {
                if (![desired_app isKindOfClass:[NSString class]]) continue;
                for (int i = 0; i < avail_count; ++i) {
                    if (!used[i] && avail[i]->application && avail[i]->application->name) {
                        if ([desired_app isEqualToString:[NSString stringWithUTF8String:avail[i]->application->name]]) {
                            matched = avail[i];
                            used[i] = true;
                            break;
                        }
                    }
                }
                if (matched) break;
            }
        }

        if (!matched) {
            for (int i = 0; i < avail_count; ++i) {
                if (!used[i]) {
                    matched = avail[i];
                    used[i] = true;
                    break;
                }
            }
        }

        if (!matched) return NULL;

        struct window_node *leaf = malloc(sizeof(struct window_node));
        memset(leaf, 0, sizeof(struct window_node));
        leaf->parent = parent;
        leaf->child = child;
        leaf->ratio = 0.5f;
        leaf->window_list[0] = matched->id;
        leaf->window_order[0] = matched->id;
        leaf->window_count = 1;
        return leaf;
    } else if ([type isEqualToString:@"branch"]) {
        struct window_node *branch = malloc(sizeof(struct window_node));
        memset(branch, 0, sizeof(struct window_node));
        branch->parent = parent;
        branch->child = child;
        branch->split = [layout_store_string(dict[@"split"]) isEqualToString:@"horizontal"] ? SPLIT_X : SPLIT_Y;
        branch->ratio = [layout_store_number(dict[@"ratio"]) floatValue];
        if (branch->ratio < 0.05f || branch->ratio > 0.95f) branch->ratio = 0.5f;

        branch->left = layout_store_reconstruct_node(dict[@"left"], avail, used, avail_count, branch, CHILD_FIRST);
        branch->right = layout_store_reconstruct_node(dict[@"right"], avail, used, avail_count, branch, CHILD_SECOND);

        if (!branch->left && !branch->right) {
            free(branch);
            return NULL;
        }
        if (!branch->left) {
            struct window_node *r = branch->right;
            r->parent = parent;
            r->child = child;
            free(branch);
            return r;
        }
        if (!branch->right) {
            struct window_node *l = branch->left;
            l->parent = parent;
            l->child = child;
            free(branch);
            return l;
        }

        return branch;
    }

    return NULL;
}

bool layout_store_restore(uint64_t sid, const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        struct view *view = space_manager_find_view(&g_space_manager, sid);
        if (!view) {
            snprintf(err_msg, err_size, "could not locate view for space %llu", sid);
            return false;
        }

        NSString *path = layout_store_resolve_path(name_or_path, sid);
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data) {
            snprintf(err_msg, err_size, "layout file not found or unreadable: '%s'", [path UTF8String]);
            return false;
        }

        NSError *err = nil;
        NSDictionary *root_dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
        if (!root_dict || ![root_dict isKindOfClass:[NSDictionary class]] || err) {
            snprintf(err_msg, err_size, "invalid JSON format in '%s'", [path UTF8String]);
            return false;
        }

        if (root_dict[@"spaces"] && [root_dict[@"spaces"] isKindOfClass:[NSArray class]]) {
            return layout_store_restore_session(name_or_path, out_path, out_path_size, err_msg, err_size);
        }

        NSDictionary *tree_dict = root_dict[@"tree"];
        if (!tree_dict || ![tree_dict isKindOfClass:[NSDictionary class]]) {
            snprintf(err_msg, err_size, "missing 'tree' key in layout file '%s'", [path UTF8String]);
            return false;
        }

        int total_windows = 0;
        uint32_t *raw_list = space_window_list(sid, &total_windows, false);
        struct window *avail[256];
        bool used[256] = {false};
        int avail_count = 0;

        for (int i = 0; i < total_windows && avail_count < 256; ++i) {
            struct window *w = window_manager_find_window(&g_window_manager, raw_list[i]);
            if (w && window_manager_is_window_eligible(w) && !window_check_flag(w, WINDOW_FLOAT)) {
                avail[avail_count++] = w;
            }
        }

        if (avail_count == 0) {
            snprintf(err_msg, err_size, "no eligible managed windows found on space %llu to apply layout", sid);
            return false;
        }

        struct window_node *new_root = layout_store_reconstruct_node(tree_dict, avail, used, avail_count, NULL, CHILD_NONE);
        if (!new_root) {
            snprintf(err_msg, err_size, "failed to reconstruct tree from '%s'", [path UTF8String]);
            return false;
        }

        view->layout = VIEW_BSP;

        if (view->root) {
            insert_feedback_destroy(view->root);
            window_node_destroy(view->root);
        }
        view->root = new_root;

        for (int i = 0; i < avail_count; ++i) {
            if (!used[i]) {
                view_add_window_node_with_insertion_point(view, avail[i], 0);
            }
            window_manager_add_managed_window(&g_window_manager, avail[i], view);
        }

        if (root_dict[@"top_padding"])    view->top_padding    = [layout_store_number(root_dict[@"top_padding"]) intValue];
        if (root_dict[@"bottom_padding"]) view->bottom_padding = [layout_store_number(root_dict[@"bottom_padding"]) intValue];
        if (root_dict[@"left_padding"])   view->left_padding   = [layout_store_number(root_dict[@"left_padding"]) intValue];
        if (root_dict[@"right_padding"])  view->right_padding  = [layout_store_number(root_dict[@"right_padding"]) intValue];
        if (root_dict[@"window_gap"])     view->window_gap     = [layout_store_number(root_dict[@"window_gap"]) intValue];

        view_update(view);
        view_flush(view);

        if (out_path && out_path_size > 0) {
            snprintf(out_path, out_path_size, "%s", [path UTF8String]);
        }

        return true;
    }
}

struct window_record
{
    uint32_t wid;
    pid_t pid;
    struct window_place place;
};

static float layout_store_float(NSDictionary *dict, NSString *key, float max_value)
{
    float value = [layout_store_number(dict[key]) floatValue];
    return isfinite(value) && value > 0.0f ? min(value, max_value) : 0.0f;
}

static NSDictionary *layout_store_serialize_record(struct window_record *record)
{
    return @{
        @"id":                       @(record->wid),
        @"pid":                      @(record->pid),
        @"space":                    @(record->place.sid),
        @"rank":                     @(record->place.rank),
        @"column":                   @(record->place.column_id),
        @"column_height":            @(record->place.column_height),
        @"column_width":             @(record->place.column_width),
        @"column_width_before_zoom": @(record->place.column_width_before_zoom),
        @"zoom_peek":                @(record->place.is_zoom_peek),
        @"accordion":                @(record->place.is_accordion),
        @"expanded":                 @(record->place.is_expanded)
    };
}

static struct window_record layout_store_parse_record(NSDictionary *dict)
{
    struct window_record record = {
        .wid                            = [layout_store_number(dict[@"id"]) intValue],
        .pid                            = [layout_store_number(dict[@"pid"]) intValue],
        .place.sid                      = [layout_store_number(dict[@"space"]) longLongValue],
        .place.rank                     = [layout_store_number(dict[@"rank"]) doubleValue],
        .place.column_id                = [layout_store_number(dict[@"column"]) intValue],
        .place.column_height            = layout_store_float(dict, @"column_height", 100000.0f),
        .place.column_width             = layout_store_float(dict, @"column_width", 1.0f),
        .place.column_width_before_zoom = layout_store_float(dict, @"column_width_before_zoom", 1.0f),
        .place.is_zoom_peek             = [layout_store_number(dict[@"zoom_peek"]) boolValue],
        .place.is_accordion             = [layout_store_number(dict[@"accordion"]) boolValue],
        .place.is_expanded              = [layout_store_number(dict[@"expanded"]) boolValue]
    };
    if (!isfinite(record.place.rank)) record.place.rank = 0;
    return record;
}

static struct window_record layout_store_record(struct window *window)
{
    return (struct window_record) { window->id, window->application ? window->application->pid : 0, window->place };
}

static NSDictionary *layout_store_build_session_dict(void)
{
    int display_count = 0;
    uint32_t *display_list = display_manager_active_display_list(&display_count);
    if (!display_list || display_count == 0) return nil;

    NSMutableArray *spaces_arr = [NSMutableArray array];

    for (int i = 0; i < display_count; ++i) {
        int space_count = 0;
        uint64_t *space_list = display_space_list(display_list[i], &space_count);
        if (!space_list) continue;

        for (int j = 0; j < space_count; ++j) {
            uint64_t sid = space_list[j];
            if (!space_is_user(sid)) continue;

            int mci = space_manager_mission_control_index(sid);
            struct view *view = space_manager_find_view(&g_space_manager, sid);
            if (!view) continue;

            NSMutableDictionary *s_dict = [NSMutableDictionary dictionary];
            [s_dict setObject:@(mci) forKey:@"index"];
            [s_dict setObject:@(i + 1) forKey:@"display"];
            [s_dict setObject:[NSString stringWithUTF8String:view_type_str[view->layout]] forKey:@"layout"];
            [s_dict setObject:@(view->top_padding) forKey:@"top_padding"];
            [s_dict setObject:@(view->bottom_padding) forKey:@"bottom_padding"];
            [s_dict setObject:@(view->left_padding) forKey:@"left_padding"];
            [s_dict setObject:@(view->right_padding) forKey:@"right_padding"];
            [s_dict setObject:@(view->window_gap) forKey:@"window_gap"];

            if (view->layout == VIEW_BSP && view->root && (!window_node_is_leaf(view->root) || window_node_is_occupied(view->root))) {
                NSDictionary *tree_dict = layout_store_serialize_node(view->root);
                if (tree_dict) [s_dict setObject:tree_dict forKey:@"tree"];
            }

            int w_count = 0;
            uint32_t *w_list = space_window_list(sid, &w_count, false);
            NSMutableArray *win_arr = [NSMutableArray array];
            for (int k = 0; k < w_count; ++k) {
                struct window *w = window_manager_find_window(&g_window_manager, w_list[k]);
                if (w && w->application && w->application->name) {
                    struct window_record record = layout_store_record(w);
                    bool has_place = view_remembers_window(view, w);
                    NSMutableDictionary *w_dict = has_place ? [[layout_store_serialize_record(&record) mutableCopy] autorelease] : [NSMutableDictionary dictionary];
                    [w_dict setObject:@(record.wid) forKey:@"id"];
                    [w_dict setObject:@(record.pid) forKey:@"pid"];
                    [w_dict setObject:[NSString stringWithUTF8String:w->application->name] forKey:@"app"];
                    char *title = window_title_ts(w);
                    [w_dict setObject:(title ? [NSString stringWithUTF8String:title] : @"") forKey:@"title"];
                    [win_arr addObject:w_dict];
                }
            }
            [s_dict setObject:win_arr forKey:@"windows"];

            [spaces_arr addObject:s_dict];
        }
    }

    return @{
        @"version": @1,
        @"type": @"session",
        @"spaces": spaces_arr
    };
}

bool layout_store_save_session(const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSDictionary *root_dict = layout_store_build_session_dict();
        if (!root_dict) {
            snprintf(err_msg, err_size, "failed to collect space session state");
            return false;
        }

        NSString *path = layout_store_resolve_session_path(name_or_path);
        if (!layout_store_ensure_dir(path)) {
            snprintf(err_msg, err_size, "could not create directory for '%s'", [path UTF8String]);
            return false;
        }

        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root_dict options:NSJSONWritingPrettyPrinted error:&err];
        if (!data || err) {
            snprintf(err_msg, err_size, "JSON serialization error: %s", err ? [[err localizedDescription] UTF8String] : "unknown");
            return false;
        }

        if (![data writeToFile:path atomically:YES]) {
            snprintf(err_msg, err_size, "could not write session file to '%s'", [path UTF8String]);
            return false;
        }

        if (out_path && out_path_size > 0) {
            snprintf(out_path, out_path_size, "%s", [path UTF8String]);
        }

        return true;
    }
}

bool layout_store_dump_session(FILE *rsp, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSDictionary *root_dict = layout_store_build_session_dict();
        if (!root_dict) {
            snprintf(err_msg, err_size, "failed to collect space session state");
            return false;
        }

        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root_dict options:NSJSONWritingPrettyPrinted error:&err];
        if (!data || err) {
            snprintf(err_msg, err_size, "JSON serialization error");
            return false;
        }

        NSString *json_str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (json_str) {
            fprintf(rsp, "%s\n", [json_str UTF8String]);
            [json_str release];
        }

        return true;
    }
}

static enum view_type layout_store_view_type(NSString *name)
{
    for (int i = VIEW_BSP; i < (int) array_count(view_type_str); ++i) {
        if ([name isEqualToString:[NSString stringWithUTF8String:view_type_str[i]]]) return i;
    }

    return VIEW_BSP;
}

//
// NOTE: which window is meant by an entry of a session. The same window if it is still there, or else one of the application
// with the same title, one that is on the space already, and finally any. An entry must not take a window that fits another
// one better, so all entries are matched in one way before the next.
//
enum session_match
{
    SESSION_MATCH_WINDOW,
    SESSION_MATCH_TITLE,
    SESSION_MATCH_SPACE,
    SESSION_MATCH_APP,
    SESSION_MATCH_COUNT
};

#define SESSION_MAX_WINDOWS 512

struct session_entry
{
    NSDictionary *dict;
    uint64_t sid;
    struct window *window;
};

static bool layout_store_entry_matches(struct session_entry *entry, struct window *window, uint64_t window_sid, enum session_match match)
{
    NSString *app = layout_store_string(entry->dict[@"app"]);
    if (!app || !window->application || !window->application->name) return false;
    if (![app isEqualToString:[NSString stringWithUTF8String:window->application->name]]) return false;

    if (match == SESSION_MATCH_WINDOW) {
        struct window_record record = layout_store_parse_record(entry->dict);
        return record.wid == window->id && record.pid == window->application->pid;
    }

    if (match == SESSION_MATCH_TITLE) {
        NSString *title = layout_store_string(entry->dict[@"title"]);
        char *window_title = window_title_ts(window);
        return [title length] && window_title && [title isEqualToString:[NSString stringWithUTF8String:window_title]];
    }

    return match == SESSION_MATCH_APP || window_sid == entry->sid;
}

static void layout_store_match_entries(struct session_entry *entry_list, int entry_count, struct window **window_list, uint64_t *window_sid, bool *is_used, int window_count)
{
    for (enum session_match match = 0; match < SESSION_MATCH_COUNT; ++match) {
        for (int i = 0; i < entry_count; ++i) {
            for (int j = 0; j < window_count && !entry_list[i].window; ++j) {
                if (is_used[j] || !layout_store_entry_matches(&entry_list[i], window_list[j], window_sid[j], match)) continue;
                entry_list[i].window = window_list[j];
                is_used[j] = true;
            }
        }
    }
}

static int layout_store_collect_entries(NSArray *spaces, struct session_entry *entry_list, int max_count)
{
    int count = 0;
    for (NSDictionary *space in spaces) {
        if (![space isKindOfClass:[NSDictionary class]]) continue;

        int mci = [layout_store_number(space[@"index"]) intValue];
        uint64_t sid = mci > 0 ? space_manager_mission_control_space(mci) : 0;
        if (!sid) continue;

        NSMutableArray *windows = [NSMutableArray array];
        if ([space[@"windows"] isKindOfClass:[NSArray class]]) {
            [windows addObjectsFromArray:space[@"windows"]];
        } else if ([space[@"tree"] isKindOfClass:[NSDictionary class]]) {
            NSMutableArray *apps = [NSMutableArray array];
            layout_store_collect_tree_apps(space[@"tree"], apps);
            for (NSString *app in apps) [windows addObject:@{ @"app": app }];
        }

        for (NSDictionary *window in windows) {
            if ([window isKindOfClass:[NSDictionary class]] && count < max_count) entry_list[count++] = (struct session_entry) { .dict = window, .sid = sid };
        }
    }

    return count;
}

// NOTE: the columns of a session get ids that no other column has.
static void layout_store_apply_entry(struct session_entry *entry, uint32_t column_id_base)
{
    struct window_place place = layout_store_parse_record(entry->dict).place;
    entry->window->place = (struct window_place) {0};
    if (!entry->dict[@"rank"]) return;

    place.sid = entry->sid;
    if (place.column_id) place.column_id += column_id_base;
    view_scroll_reserve_column_id(place.column_id);
    entry->window->place = place;
}

bool layout_store_restore_session(const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSString *path = layout_store_resolve_session_path(name_or_path);
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data) {
            snprintf(err_msg, err_size, "session file not found or unreadable: '%s'", [path UTF8String]);
            return false;
        }

        NSError *err = nil;
        NSDictionary *root_dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
        if (!root_dict || ![root_dict isKindOfClass:[NSDictionary class]] || err) {
            snprintf(err_msg, err_size, "invalid JSON format in '%s'", [path UTF8String]);
            return false;
        }

        NSArray *spaces_arr = root_dict[@"spaces"];
        if (!spaces_arr || ![spaces_arr isKindOfClass:[NSArray class]]) {
            snprintf(err_msg, err_size, "missing 'spaces' array in session file '%s'", [path UTF8String]);
            return false;
        }

        int display_count = 0;
        uint32_t *display_list = display_manager_active_display_list(&display_count);
        struct window *all_windows[SESSION_MAX_WINDOWS];
        uint64_t window_current_sid[SESSION_MAX_WINDOWS];
        bool window_used[SESSION_MAX_WINDOWS] = {false};
        int all_count = 0;

        for (int i = 0; i < display_count && all_count < SESSION_MAX_WINDOWS; ++i) {
            int space_count = 0;
            uint64_t *space_list = display_space_list(display_list[i], &space_count);
            if (!space_list) continue;

            for (int j = 0; j < space_count && all_count < SESSION_MAX_WINDOWS; ++j) {
                uint64_t sid = space_list[j];
                if (!space_is_user(sid)) continue;

                int w_count = 0;
                uint32_t *w_list = space_window_list(sid, &w_count, false);
                for (int k = 0; k < w_count && all_count < SESSION_MAX_WINDOWS; ++k) {
                    struct window *w = window_manager_find_window(&g_window_manager, w_list[k]);
                    if (w && window_manager_is_window_eligible(w) && !window_check_flag(w, WINDOW_FLOAT)) {
                        all_windows[all_count] = w;
                        window_current_sid[all_count] = sid;
                        all_count++;
                    }
                }
            }
        }

        struct session_entry entry_list[SESSION_MAX_WINDOWS];
        uint32_t column_id_base = g_last_column_id;
        int entry_count = layout_store_collect_entries(spaces_arr, entry_list, SESSION_MAX_WINDOWS);
        layout_store_match_entries(entry_list, entry_count, all_windows, window_current_sid, window_used, all_count);

        for (NSDictionary *s_dict in spaces_arr) {
            if (![s_dict isKindOfClass:[NSDictionary class]]) continue;

            int mci = [layout_store_number(s_dict[@"index"]) intValue];
            if (mci <= 0) continue;

            uint64_t sid = space_manager_mission_control_space(mci);
            if (!sid) continue;

            struct view *view = space_manager_find_view(&g_space_manager, sid);
            if (!view) continue;

            struct window *space_windows[256];
            bool space_used[256] = {false};
            int space_win_count = 0;

            for (int m = 0; m < entry_count && space_win_count < 256; ++m) {
                if (!entry_list[m].window || entry_list[m].sid != sid) continue;
                layout_store_apply_entry(&entry_list[m], column_id_base);
                space_windows[space_win_count++] = entry_list[m].window;
            }

            for (int m = 0; m < all_count && space_win_count < 256; ++m) {
                if (!window_used[m] && window_current_sid[m] == sid) {
                    window_used[m] = true;
                    all_windows[m]->place = (struct window_place) {0};
                    space_windows[space_win_count++] = all_windows[m];
                }
            }

            for (int m = 0; m < space_win_count; ++m) {
                struct window *w = space_windows[m];
                struct view *src_view = window_manager_find_managed_window(&g_window_manager, w);
                if (src_view && src_view->sid != sid) {
                    space_manager_untile_window(src_view, w);
                    window_manager_remove_managed_window(&g_window_manager, w->id);
                    space_manager_move_window_to_space(sid, w);
                } else if (!src_view) {
                    space_manager_move_window_to_space(sid, w);
                }
            }

            NSString *layout_str = layout_store_string(s_dict[@"layout"]);
            view->layout = layout_store_view_type(layout_str);

            if (s_dict[@"top_padding"])    view->top_padding    = [layout_store_number(s_dict[@"top_padding"]) intValue];
            if (s_dict[@"bottom_padding"]) view->bottom_padding = [layout_store_number(s_dict[@"bottom_padding"]) intValue];
            if (s_dict[@"left_padding"])   view->left_padding   = [layout_store_number(s_dict[@"left_padding"]) intValue];
            if (s_dict[@"right_padding"])  view->right_padding  = [layout_store_number(s_dict[@"right_padding"]) intValue];
            if (s_dict[@"window_gap"])     view->window_gap     = [layout_store_number(s_dict[@"window_gap"]) intValue];

            if (view->layout == VIEW_BSP) {
                NSDictionary *tree_dict = s_dict[@"tree"];
                struct window_node *new_root = NULL;
                if (tree_dict && [tree_dict isKindOfClass:[NSDictionary class]] && space_win_count > 0) {
                    new_root = layout_store_reconstruct_node(tree_dict, space_windows, space_used, space_win_count, NULL, CHILD_NONE);
                }

                //
                // NOTE: the windows have already been taken from their old views, so a
                // tree that gives no root, as an invalid one does, must still put them
                // back. They are then added the way a missing tree adds them.
                //

                if (new_root) {
                    if (view->root) {
                        insert_feedback_destroy(view->root);
                        window_node_destroy(view->root);
                    }
                    view->root = new_root;

                    for (int k = 0; k < space_win_count; ++k) {
                        if (!space_used[k]) {
                            view_add_window_node_with_insertion_point(view, space_windows[k], 0);
                        }
                        window_manager_add_managed_window(&g_window_manager, space_windows[k], view);
                    }
                } else {
                    if (view->root) {
                        insert_feedback_destroy(view->root);
                        window_node_destroy(view->root);
                    }
                    view->root = malloc(sizeof(struct window_node));
                    memset(view->root, 0, sizeof(struct window_node));
                    for (int k = 0; k < space_win_count; ++k) {
                        view_add_window_node_with_insertion_point(view, space_windows[k], 0);
                        window_manager_add_managed_window(&g_window_manager, space_windows[k], view);
                    }
                }
                view_update(view);
                view_flush(view);
            } else if (view->layout == VIEW_STACK || view_is_linear_layout(view)) {
                if (view->root) {
                    insert_feedback_destroy(view->root);
                    window_node_destroy(view->root);
                }
                view->root = malloc(sizeof(struct window_node));
                memset(view->root, 0, sizeof(struct window_node));
                for (int k = 0; k < space_win_count; ++k) {
                    view_add_window_node(view, space_windows[k]);
                    window_manager_adjust_layer(space_windows[k], LAYER_BELOW);
                    window_manager_add_managed_window(&g_window_manager, space_windows[k], view);
                }
                view_update(view);
                view_flush(view);
            } else if (view->layout == VIEW_FLOAT) {
                view_clear(view);
                view_update(view);
                view_flush(view);
            }
        }

        if (out_path && out_path_size > 0) {
            snprintf(out_path, out_path_size, "%s", [path UTF8String]);
        }

        return true;
    }
}

// NOTE: windows from the file that were not found yet. An application can be slow to tell about its windows.
static struct window_record *g_window_records;
static NSData *g_saved_places;
static NSString *g_places_path;
static bool g_places_are_scheduled;

static NSString *layout_store_boot_id(void)
{
    char id[64] = {0};
    size_t size = sizeof(id) - 1;
    sysctlbyname("kern.bootsessionuuid", id, &size, NULL, 0);
    return [NSString stringWithUTF8String:id];
}

static pid_t layout_store_window_pid(uint32_t wid)
{
    int connection = 0;
    pid_t pid = 0;
    if (SLSGetWindowOwner(g_connection, wid, &connection) == kCGErrorSuccess && connection) SLSConnectionGetPID(connection, &pid);
    return pid;
}

static void layout_store_read_places(NSString *path)
{
    @autoreleasepool {
        [g_places_path release];
        [g_saved_places release];
        g_places_path  = [path copy];
        g_saved_places = nil;
        buf_free(g_window_records);
        g_window_records = NULL;

        NSData *data = [NSData dataWithContentsOfFile:path];
        NSDictionary *root_dict = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![root_dict isKindOfClass:[NSDictionary class]]) return;
        if (![layout_store_string(root_dict[@"boot"]) isEqualToString:layout_store_boot_id()]) return;
        if (![root_dict[@"windows"] isKindOfClass:[NSArray class]]) return;

        for (NSDictionary *dict in root_dict[@"windows"]) {
            if (![dict isKindOfClass:[NSDictionary class]]) continue;

            struct window_record record = layout_store_parse_record(dict);
            if (!record.wid || !record.place.sid) continue;

            view_scroll_reserve_column_id(record.place.column_id);
            buf_push(g_window_records, record);
        }
    }
}

void layout_store_load_places(void)
{
    @autoreleasepool {
        layout_store_read_places([NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/" YABAI_NAME "/places.json"]);
    }
}

void layout_store_apply_place(struct window *window)
{
    for (int i = 0; i < buf_len(g_window_records); ++i) {
        struct window_record record = g_window_records[i];
        if (record.wid != window->id) continue;

        buf_del(g_window_records, i);
        if (record.pid == window->application->pid) window->place = record.place;
        return;
    }
}

//
// NOTE: a slide of the row updates the layout for every frame, so the places are saved a moment later.
//
void layout_store_schedule_places(void)
{
    if (!g_places_path || !__sync_bool_compare_and_swap(&g_places_are_scheduled, false, true)) return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0.5f * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        event_loop_post(&g_event_loop, WINDOW_PLACES_CHANGED, NULL, 0);
    });
}

void layout_store_save_places(void)
{
    __sync_lock_release(&g_places_are_scheduled);
    if (!g_places_path) return;

    @autoreleasepool {
        NSMutableArray *windows = [NSMutableArray array];
        table_for (struct window *window, g_window_manager.window, {
            if (window->place.sid) {
                struct window_record record = layout_store_record(window);
                [windows addObject:layout_store_serialize_record(&record)];
            }
        })

        for (int i = 0; i < buf_len(g_window_records); ++i) {
            struct window_record *record = &g_window_records[i];
            if (layout_store_window_pid(record->wid) == record->pid) [windows addObject:layout_store_serialize_record(record)];
        }

        NSDictionary *root_dict = @{ @"version": @1, @"boot": layout_store_boot_id(), @"windows": windows };
        NSData *data = [NSJSONSerialization dataWithJSONObject:root_dict options:NSJSONWritingSortedKeys error:nil];
        if (!data || [data isEqualToData:g_saved_places]) return;

        if (!layout_store_ensure_dir(g_places_path) || ![data writeToFile:g_places_path atomically:YES]) {
            debug("%s: could not write '%s'\n", __FUNCTION__, [g_places_path UTF8String]);
            return;
        }

        [g_saved_places release];
        g_saved_places = [data retain];
    }
}
