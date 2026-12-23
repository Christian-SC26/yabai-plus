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
    return layout_store_resolve_path(name_or_path && *name_or_path ? name_or_path : "session", 0);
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

static NSData *layout_store_json(NSDictionary *dict, char *err_msg, size_t err_size)
{
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:&err];
    if (!data) snprintf(err_msg, err_size, "JSON serialization error: %s", err ? [[err localizedDescription] UTF8String] : "unknown");
    return data;
}

static bool layout_store_write(NSDictionary *dict, NSString *path, char *err_msg, size_t err_size)
{
    if (!layout_store_ensure_dir(path)) {
        snprintf(err_msg, err_size, "could not create directory for '%s'", [path UTF8String]);
        return false;
    }

    NSData *data = layout_store_json(dict, err_msg, err_size);
    if (!data) return false;

    if (![data writeToFile:path atomically:YES]) {
        snprintf(err_msg, err_size, "could not write file to '%s'", [path UTF8String]);
        return false;
    }

    return true;
}

static bool layout_store_print(NSDictionary *dict, FILE *rsp, char *err_msg, size_t err_size)
{
    NSData *data = layout_store_json(dict, err_msg, err_size);
    if (!data) return false;

    fprintf(rsp, "%.*s\n", (int) [data length], (const char *) [data bytes]);
    return true;
}

static NSDictionary *layout_store_serialize_node(struct window_node *node, bool with_titles)
{
    if (!node) return nil;
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];

    if (window_node_is_leaf(node)) {
        [dict setObject:@"leaf" forKey:@"type"];
        NSMutableArray *apps = [NSMutableArray array];
        NSMutableArray *titles = [NSMutableArray array];
        NSMutableArray *ids = [NSMutableArray array];
        NSMutableArray *pids = [NSMutableArray array];
        for (int i = 0; i < node->window_count; ++i) {
            struct window *w = window_manager_find_window(&g_window_manager, node->window_list[i]);
            if (w && w->application && w->application->name) {
                [apps addObject:[NSString stringWithUTF8String:w->application->name]];
                char *title = with_titles ? window_title_ts(w) : NULL;
                [titles addObject:title ? [NSString stringWithUTF8String:title] : @""];
                [ids addObject:@(w->id)];
                [pids addObject:@(w->application->pid)];
            }
        }
        [dict setObject:apps forKey:@"apps"];
        [dict setObject:titles forKey:@"titles"];
        [dict setObject:ids forKey:@"ids"];
        [dict setObject:pids forKey:@"pids"];
        if (node->zoom) [dict setObject:(node->zoom->parent ? @"parent" : @"fullscreen") forKey:@"zoom"];
    } else {
        [dict setObject:@"branch" forKey:@"type"];
        [dict setObject:(node->split == SPLIT_X ? @"horizontal" : @"vertical") forKey:@"split"];
        [dict setObject:@(node->ratio) forKey:@"ratio"];
        if (node->left) {
            NSDictionary *left_dict = layout_store_serialize_node(node->left, with_titles);
            if (left_dict) [dict setObject:left_dict forKey:@"left"];
        }
        if (node->right) {
            NSDictionary *right_dict = layout_store_serialize_node(node->right, with_titles);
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

static NSDictionary *layout_store_build_layout_dict(uint64_t sid, const char *action, char *err_msg, size_t err_size)
{
    struct view *view = space_manager_find_view(&g_space_manager, sid);

    if (view->layout != VIEW_BSP) {
        snprintf(err_msg, err_size, "can only %s layout for BSP spaces", action);
        return nil;
    }

    if (window_node_is_leaf(view->root) && !window_node_is_occupied(view->root)) {
        snprintf(err_msg, err_size, "space has no tiled windows to %s", action);
        return nil;
    }

    return @{
        @"version": @1,
        @"layout": @"bsp",
        @"top_padding": @(view->top_padding),
        @"bottom_padding": @(view->bottom_padding),
        @"left_padding": @(view->left_padding),
        @"right_padding": @(view->right_padding),
        @"window_gap": @(view->window_gap),
        @"tree": layout_store_serialize_node(view->root, true)
    };
}

bool layout_store_save(uint64_t sid, const char *name_or_path, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSDictionary *root_dict = layout_store_build_layout_dict(sid, "save", err_msg, err_size);
        return root_dict && layout_store_write(root_dict, layout_store_resolve_path(name_or_path, sid), err_msg, err_size);
    }
}

bool layout_store_dump(uint64_t sid, FILE *rsp, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSDictionary *root_dict = layout_store_build_layout_dict(sid, "dump", err_msg, err_size);
        return root_dict && layout_store_print(root_dict, rsp, err_msg, err_size);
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
    int desktop = 0;

    for (int i = 0; i < display_count; ++i) {
        int space_count = 0;
        uint64_t *space_list = display_space_list(display_list[i], &space_count);
        if (!space_list) continue;

        for (int j = 0; j < space_count; ++j) {
            uint64_t sid = space_list[j];
            if (!space_is_user(sid)) continue;

            ++desktop;
            int mci = space_manager_mission_control_index(sid);
            struct view *view = space_manager_find_view(&g_space_manager, sid);

            NSMutableDictionary *s_dict = [NSMutableDictionary dictionary];
            [s_dict setObject:@(mci) forKey:@"index"];
            [s_dict setObject:@(desktop) forKey:@"desktop"];
            [s_dict setObject:@(i + 1) forKey:@"display"];
            [s_dict setObject:[NSString stringWithUTF8String:view_type_str[view->layout]] forKey:@"layout"];
            [s_dict setObject:@(view->top_padding) forKey:@"top_padding"];
            [s_dict setObject:@(view->bottom_padding) forKey:@"bottom_padding"];
            [s_dict setObject:@(view->left_padding) forKey:@"left_padding"];
            [s_dict setObject:@(view->right_padding) forKey:@"right_padding"];
            [s_dict setObject:@(view->window_gap) forKey:@"window_gap"];

            if (view->layout == VIEW_BSP && view->root && (!window_node_is_leaf(view->root) || window_node_is_occupied(view->root))) {
                NSDictionary *tree_dict = layout_store_serialize_node(view->root, true);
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

bool layout_store_save_session(const char *name_or_path, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSDictionary *root_dict = layout_store_build_session_dict();
        if (!root_dict) {
            snprintf(err_msg, err_size, "failed to collect space session state");
            return false;
        }

        return layout_store_write(root_dict, layout_store_resolve_session_path(name_or_path), err_msg, err_size);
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

        return layout_store_print(root_dict, rsp, err_msg, err_size);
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
    NSDictionary *leaf; // of the tree of a bsp layout, or nil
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

static int layout_store_collect_leaves(NSDictionary *node, uint64_t sid, struct session_entry *entry_list, int count, int max_count)
{
    if (![node isKindOfClass:[NSDictionary class]]) return count;

    if (![layout_store_string(node[@"type"]) isEqualToString:@"leaf"]) {
        count = layout_store_collect_leaves(node[@"left"], sid, entry_list, count, max_count);
        return layout_store_collect_leaves(node[@"right"], sid, entry_list, count, max_count);
    }

    // NOTE: a leaf always gets an entry, so that it can take a window that is left over.
    NSDictionary *key_list = @{ @"apps": @"app", @"titles": @"title", @"ids": @"id", @"pids": @"pid" };
    int window_count = [node[@"apps"] isKindOfClass:[NSArray class]] ? min((int) [node[@"apps"] count], NODE_MAX_WINDOW_COUNT) : 0;
    for (int i = 0; i < max(window_count, 1) && count < max_count; ++i) {
        NSMutableDictionary *dict = [NSMutableDictionary dictionary];
        for (NSString *key in key_list) {
            NSArray *list = node[key];
            if ([list isKindOfClass:[NSArray class]] && i < (int) [list count]) [dict setObject:list[i] forKey:key_list[key]];
        }
        entry_list[count++] = (struct session_entry) { .dict = dict, .leaf = node, .sid = sid };
    }

    return count;
}

static struct window_node *layout_store_reconstruct_node(NSDictionary *dict, struct session_entry *leaf_list, int leaf_count, struct window_node *parent, enum window_node_child child)
{
    if (![dict isKindOfClass:[NSDictionary class]]) return NULL;

    NSString *type = layout_store_string(dict[@"type"]);
    if ([type isEqualToString:@"leaf"]) {
        struct window_node *leaf = calloc(1, sizeof(struct window_node));
        leaf->parent = parent;
        leaf->child = child;
        leaf->ratio = 0.5f;

        for (int i = 0; i < leaf_count; ++i) {
            if (leaf_list[i].leaf != dict || !leaf_list[i].window) continue;
            leaf->window_list[leaf->window_count]  = leaf_list[i].window->id;
            leaf->window_order[leaf->window_count] = leaf_list[i].window->id;
            ++leaf->window_count;
        }

        if (leaf->window_count) return leaf;
        free(leaf);
    } else if ([type isEqualToString:@"branch"]) {
        struct window_node *branch = calloc(1, sizeof(struct window_node));
        branch->parent = parent;
        branch->child = child;
        branch->split = [layout_store_string(dict[@"split"]) isEqualToString:@"horizontal"] ? SPLIT_X : SPLIT_Y;
        branch->ratio = [layout_store_number(dict[@"ratio"]) floatValue];
        if (!(branch->ratio >= 0.05f && branch->ratio <= 0.95f)) branch->ratio = 0.5f;

        branch->left  = layout_store_reconstruct_node(dict[@"left"], leaf_list, leaf_count, branch, CHILD_FIRST);
        branch->right = layout_store_reconstruct_node(dict[@"right"], leaf_list, leaf_count, branch, CHILD_SECOND);
        if (branch->left && branch->right) return branch;

        struct window_node *only = branch->left ? branch->left : branch->right;
        if (only) {
            only->parent = parent;
            only->child = child;
        }
        free(branch);
        return only;
    }

    return NULL;
}

//
// NOTE: for the window that was zoomed only, not for one that got its leaf.
//
static void layout_store_restore_zoom(struct window_node *root, struct session_entry *leaf_list, int leaf_count)
{
    if (!root || window_node_is_leaf(root)) return;

    for (int i = 0; i < leaf_count; ++i) {
        NSString *zoom = layout_store_string(leaf_list[i].leaf[@"zoom"]);
        struct window *window = leaf_list[i].window;
        if (!zoom || !window || !layout_store_entry_matches(&leaf_list[i], window, 0, SESSION_MATCH_WINDOW)) continue;

        for (struct window_node *node = window_node_find_first_leaf(root); node; node = window_node_find_next_leaf(node)) {
            if (window_node_contains_window(node, window->id)) node->zoom = [zoom isEqualToString:@"parent"] ? node->parent : root;
        }
    }
}

//
// NOTE: the windows of a tree are matched like those of a session. The leaves that no window belongs to get the ones that are
// left, so that the tree keeps its shape. Windows that are in the new tree are marked as used.
//
static struct window_node *layout_store_build_tree(NSDictionary *tree, uint64_t sid, struct window **window_list, bool *is_used, int window_count)
{
    struct session_entry leaf_list[SESSION_MAX_WINDOWS];
    int leaf_count = layout_store_collect_leaves(tree, sid, leaf_list, 0, SESSION_MAX_WINDOWS);

    uint64_t window_sid[SESSION_MAX_WINDOWS];
    window_count = min(window_count, SESSION_MAX_WINDOWS);
    for (int i = 0; i < window_count; ++i) window_sid[i] = sid;
    layout_store_match_entries(leaf_list, leaf_count, window_list, window_sid, is_used, window_count);

    for (int i = 0; i < leaf_count; ++i) {
        bool is_empty = true;
        for (int j = 0; j < leaf_count; ++j) is_empty &= leaf_list[j].leaf != leaf_list[i].leaf || !leaf_list[j].window;

        for (int j = 0; is_empty && j < window_count; ++j) {
            if (is_used[j]) continue;
            leaf_list[i].window = window_list[j];
            is_used[j] = true;
            is_empty = false;
        }
    }

    struct window_node *root = layout_store_reconstruct_node(tree, leaf_list, leaf_count, NULL, CHILD_NONE);
    layout_store_restore_zoom(root, leaf_list, leaf_count);
    return root;
}

//
// NOTE: gives the view a new tree, or an empty one, and adds the windows that are not in it. The areas have to be known
// before that, as they decide how a node is split.
//
static void layout_store_set_tree(struct view *view, struct window_node *root, struct window **window_list, bool *is_used, int window_count)
{
    insert_feedback_destroy(view->root);
    window_node_destroy(view->root);
    view->root = root ? root : calloc(1, sizeof(struct window_node));
    view_update(view);

    for (int i = 0; i < window_count; ++i) {
        if (!is_used[i]) view_add_window_node(view, window_list[i]);
        window_manager_adjust_layer(window_list[i], LAYER_BELOW);
        window_manager_add_managed_window(&g_window_manager, window_list[i], view);
    }

    view_update(view);
    view_flush(view);
}

static void layout_store_set_padding(struct view *view, NSDictionary *dict)
{
    if (dict[@"top_padding"])    view->top_padding    = [layout_store_number(dict[@"top_padding"]) intValue];
    if (dict[@"bottom_padding"]) view->bottom_padding = [layout_store_number(dict[@"bottom_padding"]) intValue];
    if (dict[@"left_padding"])   view->left_padding   = [layout_store_number(dict[@"left_padding"]) intValue];
    if (dict[@"right_padding"])  view->right_padding  = [layout_store_number(dict[@"right_padding"]) intValue];
    if (dict[@"window_gap"])     view->window_gap     = [layout_store_number(dict[@"window_gap"]) intValue];
}

static bool layout_store_can_place_window(struct window *window)
{
    return window && window_manager_should_manage_window(window) && !window_check_flag(window, WINDOW_TAB_MEMBER);
}

static NSDictionary *layout_store_read(NSString *path, char *err_msg, size_t err_size)
{
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) {
        snprintf(err_msg, err_size, "file not found or unreadable: '%s'", [path UTF8String]);
        return nil;
    }

    NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        snprintf(err_msg, err_size, "invalid JSON format in '%s'", [path UTF8String]);
        return nil;
    }

    return dict;
}

bool layout_store_restore(uint64_t sid, const char *name_or_path, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSString *path = layout_store_resolve_path(name_or_path, sid);
        NSDictionary *root_dict = layout_store_read(path, err_msg, err_size);
        if (!root_dict) return false;

        if ([root_dict[@"spaces"] isKindOfClass:[NSArray class]]) {
            return layout_store_restore_session(name_or_path, err_msg, err_size);
        }

        NSDictionary *tree_dict = root_dict[@"tree"];
        if (![tree_dict isKindOfClass:[NSDictionary class]]) {
            snprintf(err_msg, err_size, "missing 'tree' key in layout file '%s'", [path UTF8String]);
            return false;
        }

        if (!space_is_user(sid)) {
            snprintf(err_msg, err_size, "cannot apply a layout to a macOS fullscreen space");
            return false;
        }

        int total_windows = 0;
        uint32_t *raw_list = space_window_list(sid, &total_windows, false);
        struct window *window_list[256];
        bool is_used[256] = {false};
        int window_count = 0;

        for (int i = 0; i < total_windows && window_count < 256; ++i) {
            struct window *window = window_manager_find_window(&g_window_manager, raw_list[i]);
            if (layout_store_can_place_window(window)) window_list[window_count++] = window;
        }

        if (window_count == 0) {
            snprintf(err_msg, err_size, "no eligible managed windows found on space %llu to apply layout", sid);
            return false;
        }

        struct window_node *root = layout_store_build_tree(tree_dict, sid, window_list, is_used, window_count);
        if (!root) {
            snprintf(err_msg, err_size, "failed to reconstruct tree from '%s'", [path UTF8String]);
            return false;
        }

        struct view *view = space_manager_find_view(&g_space_manager, sid);
        view->layout = VIEW_BSP;
        layout_store_set_padding(view, root_dict);
        layout_store_set_tree(view, root, window_list, is_used, window_count);
        return true;
    }
}

//
// NOTE: the index counts the native fullscreen spaces as well, which come and go, so sessions also have the number of the
// desktop among all others. Only older files do not.
//
static uint64_t layout_store_session_space(NSDictionary *space)
{
    int desktop = [layout_store_number(space[@"desktop"]) intValue];
    if (desktop <= 0) {
        int index = [layout_store_number(space[@"index"]) intValue];
        uint64_t sid = index > 0 ? space_manager_mission_control_space(index) : 0;
        return sid && space_is_user(sid) ? sid : 0;
    }

    int display_count = 0;
    uint32_t *display_list = display_manager_active_display_list(&display_count);
    for (int i = 0; display_list && i < display_count; ++i) {
        int space_count = 0;
        uint64_t *space_list = display_space_list(display_list[i], &space_count);
        for (int j = 0; space_list && j < space_count; ++j) {
            if (space_is_user(space_list[j]) && --desktop == 0) return space_list[j];
        }
    }

    return 0;
}

static int layout_store_collect_entries(NSArray *spaces, struct session_entry *entry_list, int max_count)
{
    int count = 0;
    for (NSDictionary *space in spaces) {
        if (![space isKindOfClass:[NSDictionary class]]) continue;

        uint64_t sid = layout_store_session_space(space);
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

static void layout_store_forget_place(struct window *window)
{
    window->place               = (struct window_place) {0};
    window->column_id           = 0;
    window->column_height       = 0.0f;
    window->is_column_accordion = false;
}

// NOTE: the columns of a session get ids that no other column has.
static void layout_store_apply_entry(struct session_entry *entry, uint32_t column_id_base)
{
    struct window_place place = layout_store_parse_record(entry->dict).place;
    layout_store_forget_place(entry->window);
    if (!entry->dict[@"rank"]) return;

    place.sid = entry->sid;
    if (place.column_id) place.column_id += column_id_base;
    view_scroll_reserve_column_id(place.column_id);
    entry->window->place = place;
}

bool layout_store_restore_session(const char *name_or_path, char *err_msg, size_t err_size)
{
    @autoreleasepool {
        NSString *path = layout_store_resolve_session_path(name_or_path);
        NSDictionary *root_dict = layout_store_read(path, err_msg, err_size);
        if (!root_dict) return false;

        NSArray *spaces_arr = root_dict[@"spaces"];
        if (![spaces_arr isKindOfClass:[NSArray class]]) {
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
                    if (layout_store_can_place_window(w)) {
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

            uint64_t sid = layout_store_session_space(s_dict);
            if (!sid) continue;

            struct view *view = space_manager_find_view(&g_space_manager, sid);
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
                    layout_store_forget_place(all_windows[m]);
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

            enum view_type layout = layout_store_view_type(layout_store_string(s_dict[@"layout"]));
            layout_store_set_padding(view, s_dict);

            if (layout == VIEW_FLOAT) {
                space_manager_clear_view(view, layout);
                view_flush(view);
                continue;
            }

            //
            // NOTE: the windows have already been taken from their old views, so a tree that gives no root, as an invalid
            // one does, must still put them back. They are then added the way a missing tree adds them.
            //

            view->layout = layout;
            struct window_node *root = layout == VIEW_BSP && space_win_count ? layout_store_build_tree(s_dict[@"tree"], sid, space_windows, space_used, space_win_count) : NULL;
            layout_store_set_tree(view, root, space_windows, space_used, space_win_count);
        }

        return true;
    }
}

// NOTE: windows from the file that were not found yet. An application can be slow to tell about its windows.
static struct window_record *g_window_records;
static NSArray *g_saved_trees; // of the spaces with bsp, until yabairc is done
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
        [g_saved_trees release];
        g_places_path  = [path copy];
        g_saved_places = nil;
        g_saved_trees  = nil;
        buf_free(g_window_records);
        g_window_records = NULL;

        NSData *data = [NSData dataWithContentsOfFile:path];
        NSDictionary *root_dict = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![root_dict isKindOfClass:[NSDictionary class]]) return;
        if (![layout_store_string(root_dict[@"boot"]) isEqualToString:layout_store_boot_id()]) return;
        if ([root_dict[@"trees"] isKindOfClass:[NSArray class]]) g_saved_trees = [root_dict[@"trees"] retain];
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

static bool layout_store_tree_has_window(NSDictionary *tree, struct window **window_list, int window_count)
{
    struct session_entry leaf_list[SESSION_MAX_WINDOWS];
    int leaf_count = layout_store_collect_leaves(tree, 0, leaf_list, 0, SESSION_MAX_WINDOWS);

    for (int i = 0; i < leaf_count; ++i) {
        for (int j = 0; j < window_count; ++j) {
            if (layout_store_entry_matches(&leaf_list[i], window_list[j], 0, SESSION_MATCH_WINDOW)) return true;
        }
    }

    return false;
}

static void layout_store_restore_tree(struct view *view, NSDictionary *tree)
{
    int id_count = 0;
    uint32_t *id_list = view_find_window_list(view, &id_count);
    if (id_count > SESSION_MAX_WINDOWS) return;

    int window_count = 0;
    struct window *window_list[SESSION_MAX_WINDOWS];
    for (int i = 0; i < id_count; ++i) {
        struct window *window = window_manager_find_window(&g_window_manager, id_list[i]);
        if (window) window_list[window_count++] = window;
    }

    // NOTE: with none of its windows left, the tree is of no use to the ones that are there now.
    if (!layout_store_tree_has_window(tree, window_list, window_count)) return;

    bool is_used[SESSION_MAX_WINDOWS] = {false};
    struct window_node *root = layout_store_build_tree(tree, view->sid, window_list, is_used, window_count);
    if (root) layout_store_set_tree(view, root, window_list, is_used, window_count);
}

void layout_store_restore_trees(void)
{
    @autoreleasepool {
        for (NSDictionary *dict in g_saved_trees) {
            if (![dict isKindOfClass:[NSDictionary class]]) continue;

            uint64_t sid = [layout_store_number(dict[@"space"]) longLongValue];
            struct view *view = table_find(&g_space_manager.view, &sid);
            if (view && view->layout == VIEW_BSP) layout_store_restore_tree(view, dict[@"tree"]);
        }

        [g_saved_trees release];
        g_saved_trees = nil;
    }
}

static void layout_store_add_tree(NSMutableArray *trees, struct view *view)
{
    if (view->layout != VIEW_BSP || (window_node_is_leaf(view->root) && !window_node_is_occupied(view->root))) return;
    [trees addObject:@{ @"space": @(view->sid), @"tree": layout_store_serialize_node(view->root, false) }];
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

    // NOTE: the layouts are not there yet, and the trees in the file are still needed if this start fails.
    if (!g_places_path || g_space_manager.is_waiting_for_config) return;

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

        NSMutableArray *trees = [NSMutableArray array];
        table_for (struct view *view, g_space_manager.view, {
            layout_store_add_tree(trees, view);
        })

        NSDictionary *root_dict = @{ @"version": @1, @"boot": layout_store_boot_id(), @"windows": windows, @"trees": trees };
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
