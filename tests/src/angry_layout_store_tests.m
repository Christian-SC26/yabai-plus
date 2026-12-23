#include <ApplicationServices/ApplicationServices.h>
#include <Cocoa/Cocoa.h>
#include "../../src/layout_store.h"

ANGRY_TEST(resolvesLayoutStorePathForNullAndCustomPaths) {
    uint64_t sid = space_manager_active_space();
    NSString *p1 = layout_store_resolve_path(NULL, sid);
    NSString *p2 = layout_store_resolve_path("~/test_layout.json", sid);
    ANGRY_ASSERT_ALL("layout_store_resolve_path failed",
                     [p1 containsString:@".config/yabai-plus/layouts"],
                     [p2 containsString:@"test_layout.json"]);
}

ANGRY_TEST(resolvesLayoutStoreSessionPathForNullAndCustomPaths) {
    NSString *p1 = layout_store_resolve_session_path(NULL);
    NSString *p2 = layout_store_resolve_session_path("/tmp/session.json");
    ANGRY_ASSERT_ALL("layout_store_resolve_session_path failed",
                     [p1 hasSuffix:@"session.json"],
                     [p2 isEqualToString:@"/tmp/session.json"]);
}

ANGRY_TEST(ensuresDirectoryExistsForTargetFilePath) {
    NSString *test_p = @"/tmp/yabai-plus_test_dir_angry/test.json";
    bool ok = layout_store_ensure_dir(test_p);
    [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/yabai-plus_test_dir_angry" error:nil];
    ANGRY_ASSERT(ok, "layout_store_ensure_dir failed to ensure directory");
}

ANGRY_TEST(serializesLeafAndBranchWindowNodesToDictionary) {
    struct window_node leaf = { .window_count = 0 };
    struct window_node branch = { .split = SPLIT_X, .ratio = 0.5f, .left = &leaf };
    NSDictionary *d_leaf = layout_store_serialize_node(&leaf, true);
    NSDictionary *d_branch = layout_store_serialize_node(&branch, true);
    ANGRY_ASSERT_ALL("serialize_node failed",
                     [d_leaf[@"type"] isEqualToString:@"leaf"],
                     [d_branch[@"type"] isEqualToString:@"branch"]);
}

ANGRY_TEST(collectsAppNamesRecursivelyFromSerializedNodeDictionary) {
    NSDictionary *d = @{ @"type": @"leaf", @"apps": @[@"Finder", @"Terminal"] };
    NSMutableArray *apps = [NSMutableArray array];
    layout_store_collect_tree_apps(d, apps);
    ANGRY_ASSERT_ALL("layout_store_collect_tree_apps failed",
                     [apps count] == 2,
                     [apps containsObject:@"Finder"]);
}

ANGRY_TEST(reconstructsWindowNodeHierarchyFromSerializedDictionary) {
    NSDictionary *d = @{ @"type": @"branch", @"split": @"horizontal", @"ratio": @0.5f };
    bool used[1] = {false};
    struct window_node *n = layout_store_build_tree(d, 10, NULL, used, 0);
    ANGRY_ASSERT(n == NULL, "reconstruct_node with no windows correctly returned NULL");
}

ANGRY_TEST(reconstructsWindowNodeFromDictionaryWithWrongValueTypes) {
    NSDictionary *d = @{ @"type": @"branch", @"split": @7, @"ratio": [NSNull null],
                         @"left": @{ @"type": @"leaf", @"apps": @[ @3, [NSNull null] ] },
                         @"right": @{ @"type": @42 } };
    struct window w = { .id = 7401 };
    struct window *avail[1] = { &w };
    bool used[1] = { false };
    NSMutableArray *apps = [NSMutableArray array];
    layout_store_collect_tree_apps(d, apps);
    struct window_node *n = layout_store_build_tree(d, 10, avail, used, 1);
    bool ok = n && n->window_count == 1 && n->window_list[0] == 7401 && [apps count] == 0;
    free(n);
    ANGRY_ASSERT(ok, "reconstruct_node did not skip values of the wrong JSON type");
}

ANGRY_TEST(buildsSessionDictionaryCapturingDisplaysAndSpaces) {
    NSDictionary *dict = layout_store_build_session_dict();
    ANGRY_ASSERT_ALL("build_session_dict failed",
                     dict != nil,
                     [dict[@"type"] isEqualToString:@"session"]);
}

ANGRY_TEST(refusesToSaveLayoutOfFloatingSpace) {
    char err[256] = {0};
    uint64_t sid = 0x7E573001ULL;
    space_manager_find_view(&g_space_manager, sid)->layout = VIEW_FLOAT;
    bool saved = layout_store_save(sid, "/tmp/yabai-plus_layout_test.json", err, sizeof(err));
    ANGRY_ASSERT_ALL("expected saving a floating space to be refused",
                     !saved,
                     strstr(err, "BSP") != NULL);
}

ANGRY_TEST(refusesToDumpLayoutOfFloatingSpace) {
    char buf[1024] = {0}, err[256] = {0};
    FILE *f = fmemopen(buf, sizeof(buf), "w");
    uint64_t sid = 0x7E573002ULL;
    space_manager_find_view(&g_space_manager, sid)->layout = VIEW_FLOAT;
    bool dumped = layout_store_dump(sid, f, err, sizeof(err));
    fclose(f);
    ANGRY_ASSERT_ALL("expected dumping a floating space to be refused",
                     !dumped,
                     strcmp(err, "can only dump layout for BSP spaces") == 0);
}

ANGRY_TEST(restoresSpaceLayoutFromFileHandlingMissingFile) {
    char err[256] = {0};
    uint64_t sid = space_manager_active_space();
    bool res = layout_store_restore(sid, "/tmp/nonexistent_yabai_layout_store.json", err, sizeof(err));
    ANGRY_ASSERT_ALL("layout_store_restore failed to detect missing file",
                     !res,
                     strstr(err, "not found"));
}

ANGRY_TEST(savesSessionStateToFileHandlingErrors) {
    char err[256] = {0};
    bool ok = layout_store_save_session("/tmp/yabai-plus_session_test.json", err, sizeof(err));
    [[NSFileManager defaultManager] removeItemAtPath:@"/tmp/yabai-plus_session_test.json" error:nil];
    ANGRY_ASSERT(ok, "layout_store_save_session failed to save session file");
}

ANGRY_TEST(dumpsSessionStateToJsonStreamHandlingErrors) {
    char buf[4096] = {0}, err[256] = {0};
    FILE *f = fmemopen(buf, sizeof(buf), "w");
    bool ok = layout_store_dump_session(f, err, sizeof(err));
    fclose(f);
    ANGRY_ASSERT_ALL("layout_store_dump_session failed emitting JSON",
                     ok,
                     strstr(buf, "\"type\" : \"session\""));
}

ANGRY_TEST(readsEveryLayoutNameFromSession) {
    ANGRY_ASSERT_ALL("expected each saved layout name to be restored as itself, and an unknown one as bsp",
                     layout_store_view_type(@"bsp")       == VIEW_BSP,
                     layout_store_view_type(@"stack")     == VIEW_STACK,
                     layout_store_view_type(@"float")     == VIEW_FLOAT,
                     layout_store_view_type(@"scroll")    == VIEW_SCROLL,
                     layout_store_view_type(@"accordion") == VIEW_ACCORDION,
                     layout_store_view_type(@"nonsense")  == VIEW_BSP,
                     layout_store_view_type(nil)          == VIEW_BSP);
}

ANGRY_TEST(restoresSessionStateFromFileHandlingMissingFile) {
    char err[256] = {0};
    bool res = layout_store_restore_session("/tmp/nonexistent_yabai_session_store.json", err, sizeof(err));
    ANGRY_ASSERT_ALL("layout_store_restore_session failed to detect missing file",
                     !res,
                     strstr(err, "not found"));
}

ANGRY_TEST(readsPlacesOfWindowsBackForTheSameWindowsOnly) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"yabai-plus_places_test.json"];
    struct application app = { .pid = getpid(), .name = "places_app" };
    struct window saved = { .id = 8301, .application = &app, .place = { .sid = 0x7E573101ULL, .rank = 2.5, .column_id = 41, .column_height = 300.0f, .column_width = 0.7f, .is_accordion = true } };

    layout_store_read_places(path);
    window_manager_add_window(&g_window_manager, &saved);
    layout_store_save_places();
    window_manager_remove_window(&g_window_manager, saved.id);

    struct application other_app = { .pid = getpid() + 1 };
    struct window same  = { .id = 8301, .application = &app };
    struct window other = { .id = 8301, .application = &other_app };
    layout_store_read_places(path);
    layout_store_apply_place(&same);
    layout_store_read_places(path);
    layout_store_apply_place(&other);

    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    [g_places_path release];
    g_places_path = nil;

    ANGRY_ASSERT_ALL("the place of a window must be read back for that window, and not for one of another process with its id",
                     same.place.sid == 0x7E573101ULL,
                     same.place.rank == 2.5,
                     same.place.column_id == 41,
                     same.place.column_height == 300.0f,
                     same.place.column_width == 0.7f && same.place.is_accordion,
                     other.place.sid == 0);
}

static void forget_places_file(NSString *path) {
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    [g_places_path release];
    g_places_path = nil;
}

ANGRY_TEST(restoresTreeOfBspAfterRestart) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"yabai-plus_tree_test.json"];
    struct application app = { .pid = 4410, .name = "tree_app" };
    struct window a = { .id = 8311, .application = &app, .layer = LAYER_BELOW }, b = { .id = 8312, .application = &app, .layer = LAYER_BELOW };
    uint64_t sid = 0x7E573201ULL;
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    view->layout = VIEW_BSP;
    window_manager_add_window(&g_window_manager, &a);
    window_manager_add_window(&g_window_manager, &b);

    view_add_window_node(view, &b);
    view_add_window_node(view, &a);
    view->root->split = SPLIT_X;
    view->root->ratio = 0.3f;
    layout_store_read_places(path);
    layout_store_save_places();

    view_clear(view);
    view_add_window_node(view, &a);
    view_add_window_node(view, &b);
    view->root->split = SPLIT_Y;
    layout_store_read_places(path);
    layout_store_restore_trees();

    struct window_node *root = view->root;
    bool is_restored = root->split == SPLIT_X && fabsf(root->ratio - 0.3f) < 0.001f && root->left && root->right &&
                       root->left->window_list[0] == b.id && root->right->window_list[0] == a.id;

    view_clear(view);
    view->layout = VIEW_FLOAT;
    window_manager_remove_window(&g_window_manager, a.id);
    window_manager_remove_window(&g_window_manager, b.id);
    forget_places_file(path);
    ANGRY_ASSERT(is_restored, "the windows of a bsp space must get back their order, split and ratio");
}

ANGRY_TEST(restoresZoomForItsOwnWindowOnly) {
    struct application app = { .pid = 4412, .name = "zoom_app" };
    struct window windows[] = { { .id = 8315, .application = &app }, { .id = 8316, .application = &app } };
    struct window *list[] = { &windows[0], &windows[1] };
    bool used[2] = {0};
    NSDictionary *tree = @{ @"type": @"branch", @"split": @"vertical", @"ratio": @0.5,
                            @"left":  @{ @"type": @"leaf", @"zoom": @"fullscreen", @"apps": @[ @"zoom_app" ], @"ids": @[ @8315 ], @"pids": @[ @4412 ] },
                            @"right": @{ @"type": @"leaf", @"zoom": @"fullscreen", @"apps": @[ @"zoom_app" ], @"ids": @[ @8317 ], @"pids": @[ @4412 ] } };
    struct window_node *root = layout_store_build_tree(tree, 10, list, used, 2);
    bool is_own = root && root->left && root->left->zoom == root, is_other = root && root->right && root->right->zoom;
    if (root) { free(root->left); free(root->right); free(root); }
    ANGRY_ASSERT_ALL("a zoom must come back for the window that had it, and not for another one in its leaf",
                     is_own,
                     !is_other);
}

ANGRY_TEST(ignoresTreeWithoutAnyOfItsWindows) {
    struct application app = { .pid = 4411, .name = "tree_app" };
    struct window window = { .id = 8313, .application = &app };
    struct window *list[] = { &window };
    NSDictionary *tree = @{ @"type": @"leaf", @"apps": @[ @"tree_app" ], @"ids": @[ @8314 ], @"pids": @[ @4411 ] };
    ANGRY_ASSERT(!layout_store_tree_has_window(tree, list, 1), "a tree must not be used for other windows of the same application only");
}

ANGRY_TEST(keepsSavedPlacesWhileConfigIsLoading) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"yabai-plus_wait_test.json"];
    layout_store_read_places(path);
    g_space_manager.is_waiting_for_config = true;
    layout_store_save_places();
    g_space_manager.is_waiting_for_config = false;
    bool is_written = [[NSFileManager defaultManager] fileExistsAtPath:path];
    forget_places_file(path);
    ANGRY_ASSERT(!is_written, "the places must not be overwritten before the layouts are there");
}

ANGRY_TEST(matchesSessionEntriesWithTheWindowsThatFitBest) {
    struct application app = { .pid = 4400, .name = "term" };
    struct window windows[] = {
        { .id = 1, .application = &app, .title = CFSTR("one") },
        { .id = 2, .application = &app, .title = CFSTR("two") },
        { .id = 3, .application = &app, .title = CFSTR("three") },
        { .id = 4, .application = &app, .title = CFSTR("four") }
    };
    struct window *list[] = { &windows[0], &windows[1], &windows[2], &windows[3] };
    uint64_t sids[] = { 20, 10, 10, 20 };
    bool used[4] = {0};

    struct session_entry entries[] = {
        { .dict = @{ @"app": @"term", @"title": @"gone" }, .sid = 30 },
        { .dict = @{ @"app": @"term", @"title": @"gone" }, .sid = 10 },
        { .dict = @{ @"app": @"term", @"title": @"three" }, .sid = 20 },
        { .dict = @{ @"app": @"term", @"id": @4, @"pid": @4400 }, .sid = 10 },
        { .dict = @{ @"app": @"other", @"title": @"one" }, .sid = 10 }
    };
    layout_store_match_entries(entries, 5, list, sids, used, 4);

    ANGRY_ASSERT_ALL("an entry must get the same window, one with its title, one on its space, or any, in that order",
                     entries[3].window == &windows[3],
                     entries[2].window == &windows[2],
                     entries[1].window == &windows[1],
                     entries[0].window == &windows[0],
                     entries[4].window == NULL);
}

ANGRY_TEST(restoresLeavesOfTreeWithTheirOwnWindowsAndStacks) {
    struct application term = { .pid = 4400, .name = "term" }, mail = { .pid = 4401, .name = "mail" };
    struct window windows[] = {
        { .id = 1, .application = &term, .title = CFSTR("one") },
        { .id = 2, .application = &mail, .title = CFSTR("inbox") },
        { .id = 3, .application = &term, .title = CFSTR("three") },
        { .id = 4, .application = &term, .title = CFSTR("four") }
    };
    struct window *list[] = { &windows[0], &windows[1], &windows[2], &windows[3] };
    bool used[4] = {0};
    NSDictionary *tree = @{ @"type": @"branch", @"split": @"horizontal", @"ratio": @0.3,
                            @"left":  @{ @"type": @"leaf", @"apps": @[ @"gone" ] },
                            @"right": @{ @"type": @"leaf", @"apps": @[ @"term", @"term", @"mail" ], @"titles": @[ @"x", @"three" ], @"ids": @[ @4 ], @"pids": @[ @4400 ] } };
    struct window_node *root = layout_store_build_tree(tree, 10, list, used, 4);
    bool ok = root && root->left && root->right &&
              root->left->window_count == 1 && root->left->window_list[0] == 1 &&
              root->right->window_count == 3 && root->right->window_list[0] == 4 && root->right->window_list[1] == 3 && root->right->window_list[2] == 2;
    if (root) { free(root->left); free(root->right); free(root); }
    ANGRY_ASSERT(ok, "the leaves of a tree must get back their own windows as a stack, and one without any the window that is left");
}
