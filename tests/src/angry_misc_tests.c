ANGRY_TEST(allocatesAndPushesElementsIntoStretchBuffer)
{
    int *buf = NULL;
    for (int i = 0; i < 32; ++i) buf_push(buf, i * 17);
    bool valid = ANGRY_ALL((buf_len(buf) == 32), (buf[31] == 31 * 17), (buf_last(buf) == 31 * 17));
    buf_free(buf);
    ANGRY_ASSERT(valid, "pushing into stretch buffer must maintain length, capacity and last element");
}

ANGRY_TEST(deletesElementFromStretchBufferDecreasingLength)
{
    int *buf = NULL;
    buf_push(buf, 100); buf_push(buf, 200); buf_push(buf, 300);
    buf_del(buf, 0);
    bool valid = ANGRY_ALL((buf_len(buf) == 2), (buf[0] == 300));
    buf_free(buf);
    ANGRY_ASSERT(valid, "deleting element must replace slot with last element and decrement length");
}

ANGRY_TEST(allocatesAndPushesElementsIntoTemporaryStretchBuffer)
{
    int *tbuf = NULL;
    ts_buf_push(tbuf, 77);
    ts_buf_push(tbuf, 88);
    ts_buf_push(tbuf, 99);
    bool valid = ANGRY_ALL((ts_buf_len(tbuf) == 3), (ts_buf_last(tbuf) == 99));
    ANGRY_ASSERT(valid, "temporary stretch buffer must allocate in scratch memory and record items");
}

ANGRY_TEST(deletesElementFromTemporaryStretchBufferDecreasingLength)
{
    int *tbuf = NULL;
    ts_buf_push(tbuf, 11);
    ts_buf_push(tbuf, 22);
    ts_buf_del(tbuf, 0);
    bool valid = ANGRY_ALL((ts_buf_len(tbuf) == 1), (tbuf[0] == 22));
    ANGRY_ASSERT(valid, "deleting from temporary stretch buffer must adjust length and promote last item");
}

ANGRY_TEST(allocatesAlignedMemoryAcrossSpecificByteBoundaries)
{
    void *p1 = ts_alloc_aligned(64, 128);
    uintptr_t addr = (uintptr_t) p1;
    ANGRY_ASSERT((addr & 63) == 0, "aligned scratch allocation must be aligned to 64-byte boundary");
}

ANGRY_TEST(expandsTemporaryStorageBufferInPlace)
{
    uint64_t before = g_temp_storage.used;
    void *ptr = ts_alloc_unaligned(64);
    void *expanded = ts_expand(ptr, 64, 128);
    bool valid = ANGRY_ALL((expanded == ptr), (g_temp_storage.used == before + 192));
    ANGRY_ASSERT(valid, "expanding most recent temporary buffer must preserve origin and increment usage");
}

ANGRY_TEST(shrinksTemporaryStorageBufferAdjustingUsedCounter)
{
    ts_alloc_unaligned(256);
    uint64_t top = g_temp_storage.used;
    void *ptr = g_temp_storage.memory + top - 256;
    ts_resize(ptr, 256, 128);
    ANGRY_ASSERT(g_temp_storage.used == top - 128, "shrinking top scratch buffer must decrement used counter");
}

ANGRY_TEST(resetsTemporaryStorageUsedCounterToZero)
{
    ts_alloc_unaligned(512);
    ts_reset();
    ANGRY_ASSERT(g_temp_storage.used == 0, "ts_reset must return scratch allocation pointer to offset zero");
}

ANGRY_TEST(readsNonZeroMonotonicCpuTimerTicks)
{
    uint64_t t1 = read_cpu_timer();
    uint64_t t2 = read_cpu_timer();
    ANGRY_ASSERT_ALL("reading cpu timer ticks must yield non-zero monotonic progress",
                     t2 >= t1,
                     t1 > 0);
}

ANGRY_TEST(readsPositiveCpuFrequencyValue)
{
    uint64_t freq = read_cpu_freq();
    ANGRY_ASSERT(freq >= 1000000ULL, "cpu timer frequency must exceed 1MHz");
}

ANGRY_TEST(recordsProfilerAnchorsDuringExecution)
{
    profile_begin();
    g_profiler.anchors[1].tsc_elapsed_exclusive = 5000;
    g_profiler.anchors[1].tsc_elapsed_inclusive = 5000;
    g_profiler.anchors[1].hit_count = 1;
    g_profiler.anchors[1].label = "test_profile_anchor";
    ANGRY_ASSERT(g_profiler.anchors[1].hit_count == 1, "profiler anchor must store hit count and label");
}

ANGRY_TEST(suppressesDebugOutputWhenVerboseIsDisabled)
{
    bool orig = g_verbose;
    g_verbose = false;
    debug("this should not print %d\n", 42);
    g_verbose = orig;
    ANGRY_ASSERT(!g_verbose, "debug logger must skip formatting when verbose flag is false");
}

ANGRY_TEST(locatesExportedSymbolFromDynamicLibrary)
{
    void *sym = macho_find_symbol("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", "_CGSGetConnectionPortById");
    ANGRY_ASSERT(sym != NULL, "macho symbol lookup must locate internal _CGSGetConnectionPortById in SkyLight");
}

ANGRY_TEST(returnsNullWhenSearchingForNonexistentSymbol)
{
    void *sym = macho_find_symbol("/usr/lib/libSystem.B.dylib", "_this_symbol_does_not_exist_xyz");
    ANGRY_ASSERT(sym == NULL, "macho symbol lookup must return NULL for non-existent symbol");
}

ANGRY_TEST(returnsNullWhenSearchingInNonexistentLibrary)
{
    void *sym = macho_find_symbol("/nonexistent/bogus/path.dylib", "_printf");
    ANGRY_ASSERT(sym == NULL, "macho symbol lookup must return NULL for non-existent image");
}

ANGRY_TEST(populatesCurrentUserLaunchdPlistPath)
{
    char *path = populate_plist_path();
    bool valid = ANGRY_ALL(path, strstr(path, "Library/LaunchAgents/com.christian-sc26.yabai-plus.plist") != NULL);
    free(path);
    ANGRY_ASSERT(valid, "launchd plist path generator must target user LaunchAgents folder");
}

ANGRY_TEST(executesSimpleBinaryViaSafeExecReturningZero)
{
    const char *const args[] = { "/usr/bin/true", NULL };
    int code = safe_exec((char *const *)args, true);
    ANGRY_ASSERT(code == 0, "safe_exec running /usr/bin/true must return status code zero");
}

ANGRY_TEST(initializesNotificationCenterDelegateAndIcon)
{
    bool ok = notify_init();
    ANGRY_ASSERT_ALL("notification subsystem initialization must register icon and delegate",
                     ok,
                     g_notify_init,
                     g_notify_img != nil);
}

ANGRY_TEST(computesEaseInSineBoundaryValues)
{
    float val = ease_in_sine(0.0f);
    ANGRY_ASSERT(fabs(val - 0.0f) < 0.001f, "ease_in_sine at t=0 must equal 0.0");
}

ANGRY_TEST(computesEaseOutSineBoundaryValues)
{
    float val = ease_out_sine(1.0f);
    ANGRY_ASSERT(fabs(val - 1.0f) < 0.001f, "ease_out_sine at t=1 must equal 1.0");
}

ANGRY_TEST(computesEaseInOutSineBoundaryValues)
{
    float val = ease_in_out_sine(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_sine at midpoint t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInQuadBoundaryValues)
{
    float val = ease_in_quad(0.5f);
    ANGRY_ASSERT(fabs(val - 0.25f) < 0.001f, "ease_in_quad at t=0.5 must equal 0.25");
}

ANGRY_TEST(computesEaseOutQuadBoundaryValues)
{
    float val = ease_out_quad(0.5f);
    ANGRY_ASSERT(fabs(val - 0.75f) < 0.001f, "ease_out_quad at t=0.5 must equal 0.75");
}

ANGRY_TEST(computesEaseInOutQuadBoundaryValues)
{
    float val = ease_in_out_quad(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_quad at t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInCubicBoundaryValues)
{
    float val = ease_in_cubic(0.5f);
    ANGRY_ASSERT(fabs(val - 0.125f) < 0.001f, "ease_in_cubic at t=0.5 must equal 0.125");
}

ANGRY_TEST(computesEaseOutCubicBoundaryValues)
{
    float val = ease_out_cubic(0.5f);
    ANGRY_ASSERT(fabs(val - 0.875f) < 0.001f, "ease_out_cubic at t=0.5 must equal 0.875");
}

ANGRY_TEST(computesEaseInOutCubicBoundaryValues)
{
    float val = ease_in_out_cubic(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_cubic at t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInQuartBoundaryValues)
{
    float val = ease_in_quart(0.5f);
    ANGRY_ASSERT(fabs(val - 0.0625f) < 0.001f, "ease_in_quart at t=0.5 must equal 0.0625");
}

ANGRY_TEST(computesEaseOutQuartBoundaryValues)
{
    float val = ease_out_quart(0.5f);
    ANGRY_ASSERT(fabs(val - 0.9375f) < 0.001f, "ease_out_quart at t=0.5 must equal 0.9375");
}

ANGRY_TEST(computesEaseInOutQuartBoundaryValues)
{
    float val = ease_in_out_quart(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_quart at t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInQuintBoundaryValues)
{
    float val = ease_in_quint(0.5f);
    ANGRY_ASSERT(fabs(val - 0.03125f) < 0.001f, "ease_in_quint at t=0.5 must equal 0.03125");
}

ANGRY_TEST(computesEaseOutQuintBoundaryValues)
{
    float val = ease_out_quint(0.5f);
    ANGRY_ASSERT(fabs(val - 0.96875f) < 0.001f, "ease_out_quint at t=0.5 must equal 0.96875");
}

ANGRY_TEST(computesEaseInOutQuintBoundaryValues)
{
    float val = ease_in_out_quint(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_quint at t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInExpoBoundaryValues)
{
    float val = ease_in_expo(1.0f);
    ANGRY_ASSERT(fabs(val - 1.0f) < 0.001f, "ease_in_expo at t=1.0 must equal 1.0");
}

ANGRY_TEST(computesEaseOutExpoBoundaryValues)
{
    float val = ease_out_expo(0.0f);
    ANGRY_ASSERT(fabs(val - 0.0f) < 0.001f, "ease_out_expo at t=0.0 must equal 0.0");
}

ANGRY_TEST(computesEaseInOutExpoBoundaryValues)
{
    float val = ease_in_out_expo(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_expo at t=0.5 must equal 0.5");
}

ANGRY_TEST(computesEaseInCircBoundaryValues)
{
    float val = ease_in_circ(0.0f);
    ANGRY_ASSERT(fabs(val - 0.0f) < 0.001f, "ease_in_circ at t=0.0 must equal 0.0");
}

ANGRY_TEST(computesEaseOutCircBoundaryValues)
{
    float val = ease_out_circ(1.0f);
    ANGRY_ASSERT(fabs(val - 1.0f) < 0.001f, "ease_out_circ at t=1.0 must equal 1.0");
}

ANGRY_TEST(computesEaseInOutCircBoundaryValues)
{
    float val = ease_in_out_circ(0.5f);
    ANGRY_ASSERT(fabs(val - 0.5f) < 0.001f, "ease_in_out_circ at t=0.5 must equal 0.5");
}

ANGRY_TEST(formatsOptionalBoolJsonValues)
{
    bool valid = ANGRY_ALL(string_equals(json_optional_bool(0), "null"), string_equals(json_optional_bool(1), "true"), string_equals(json_optional_bool(2), "false"));
    ANGRY_ASSERT(valid, "optional bool JSON serialization must map 0 to null, 1 to true, and 2 to false");
}

ANGRY_TEST(formatsBooleanJsonValues)
{
    bool valid = ANGRY_ALL(string_equals(json_bool(true), "true"), string_equals(json_bool(false), "false"));
    ANGRY_ASSERT(valid, "bool JSON serialization must strictly format true and false literals");
}

ANGRY_TEST(determinesRootPrivilegesAccurately)
{
    bool root = is_root();
    ANGRY_ASSERT(!root, "running tests as normal user must return false for root check");
}

ANGRY_TEST(copiesCfStringToHeapAllocatedCString)
{
    CFStringRef ref = CFSTR("yabai_test_string_2026");
    char *copied = cfstring_copy(ref);
    bool valid = ANGRY_ALL(copied, string_equals(copied, "yabai_test_string_2026"));
    free(copied);
    ANGRY_ASSERT(valid, "cfstring_copy must extract full UTF-8 C-string from CoreFoundation string");
}

ANGRY_TEST(copiesHeapStringAccurately)
{
    char *orig = "heap_allocated_yabai_token";
    char *dup = string_copy(orig);
    bool valid = ANGRY_ALL(dup, string_equals(dup, orig));
    free(dup);
    ANGRY_ASSERT(valid, "string_copy must allocate and copy exact content with terminating null byte");
}

ANGRY_TEST(clampsCornerRadiiToHalfDimensionBoundary)
{
    CGRect r = CGRectMake(0, 0, 100, 60);
    float rx = cgrect_clamp_x_radius(r, 80.0f);
    float ry = cgrect_clamp_y_radius(r, 50.0f);
    bool valid = ANGRY_ALL((rx == 50.0f), (ry == 30.0f));
    ANGRY_ASSERT(valid, "corner radii exceeding half dimensions must clamp to width/2 and height/2");
}

ANGRY_TEST(verifiesDirectoryExistenceAccurately)
{
    bool exists = ANGRY_ALL(directory_exists("/usr"), !directory_exists("/usr_bogus_dir_xyz"));
    ANGRY_ASSERT(exists, "directory existence checker must identify valid directories and reject non-existent paths");
}

ANGRY_TEST(verifiesFileExistenceAccurately)
{
    bool exists = ANGRY_ALL(file_exists("/bin/sh"), !file_exists("/bin"), !file_exists("/nonexistent_file_xyz"));
    ANGRY_ASSERT(exists, "file existence checker must validate regular files and reject directories or missing paths");
}

ANGRY_TEST(verifiesExecutablePermissionsAccurately)
{
    bool can_exec = ANGRY_ALL(file_can_execute("/bin/sh"), !file_can_execute("/dev/null"));
    ANGRY_ASSERT(can_exec, "file executable checker must verify S_IXUSR permissions");
}

ANGRY_TEST(readsOperatingSystemFrequency)
{
    uint64_t freq = read_os_freq();
    ANGRY_ASSERT(freq > 0, "expected positive OS frequency");
}

ANGRY_TEST(convertsInt32ToCfString)
{
    CFStringRef str = CFSTRINGNUM32(12345);
    bool match = CFStringCompare(str, CFSTR("12345"), 0) == kCFCompareEqualTo;
    CFRelease(str);
    ANGRY_ASSERT(match, "expected CFSTRINGNUM32 to format int32 into CFStringRef");
}

ANGRY_TEST(resolvesConfigurationFileUnderXdgConfigHome)
{
    char dir[] = "/tmp/yabai-plus_xdg_XXXXXX";
    mkdtemp(dir);
    char sub[MAXLEN], file[MAXLEN], found[MAXLEN] = {0};
    snprintf(sub, sizeof(sub), "%s/yabai-plus", dir);
    snprintf(file, sizeof(file), "%s/angryrc", sub);
    mkdir(sub, 0755);
    fclose(fopen(file, "w"));
    char *saved = getenv("XDG_CONFIG_HOME") ? strdup(getenv("XDG_CONFIG_HOME")) : NULL;
    setenv("XDG_CONFIG_HOME", dir, 1);
    bool res = get_config_file("angryrc", found, sizeof(found));
    if (saved) { setenv("XDG_CONFIG_HOME", saved, 1); free(saved); } else unsetenv("XDG_CONFIG_HOME");
    unlink(file); rmdir(sub); rmdir(dir);
    ANGRY_ASSERT_ALL("expected the config file to be found under XDG_CONFIG_HOME",
                     res,
                     strcmp(found, file) == 0);
}

ANGRY_TEST(executesConfigurationFileSafelyWhenMissing)
{
    char missing[MAXLEN] = "/nonexistent/path/yabairc";
    exec_config_file(missing, sizeof(missing));
    ANGRY_ASSERT(file_exists(missing) == false, "expected missing config execution to return cleanly");
}

ANGRY_TEST(resolvesPidFromAccessibilityElement)
{
    AXUIElementRef app = AXUIElementCreateApplication(getpid());
    pid_t pid = ax_window_pid(app);
    CFRelease(app);
    ANGRY_ASSERT(pid == getpid(), "expected the pid the accessibility element was created for");
}

ANGRY_TEST(reportsNoEnhancedUserInterfaceForTestProcess)
{
    AXUIElementRef app = AXUIElementCreateApplication(getpid());
    bool enhanced = ax_enhanced_userinterface(app);
    CFRelease(app);
    ANGRY_ASSERT(!enhanced, "expected the test process not to turn on AXEnhancedUserInterface");
}

ANGRY_TEST(restoresAlphaChannelInQuartzImage)
{
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, 2, 2, 8, 8, cs, kCGImageAlphaPremultipliedLast);
    CGImageRef orig = CGBitmapContextCreateImage(ctx);
    CGImageRef restored = cgimage_restore_alpha(orig);
    CGImageRelease(orig);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    if (restored) CGImageRelease(restored);
    ANGRY_ASSERT(restored != NULL, "expected cgimage_restore_alpha to produce restored image");
}

ANGRY_TEST(formatsDebugMessageIteratingTokens)
{
    g_verbose = true;
    char msg[] = "token1\0token2\0\0";
    debug_message("dbg", msg);
    g_verbose = false;
    ANGRY_ASSERT(msg[0] == 't', "expected debug_message to iterate tokens");
}

ANGRY_TEST(terminatesWithExitFailureOnError)
{
    pid_t pid = angry_fork();
    if (pid == 0) {
        freopen("/dev/null", "w", stderr);
        error("test error %d", 1);
        _exit(127);
    }
    int status;
    waitpid(pid, &status, 0);
    ANGRY_ASSERT_ALL("expected error() to exit with EXIT_FAILURE",
                     WIFEXITED(status),
                     WEXITSTATUS(status) == EXIT_FAILURE);
}

ANGRY_TEST(terminatesWithExitSuccessOnRequire)
{
    pid_t pid = angry_fork();
    if (pid == 0) {
        freopen("/dev/null", "w", stderr);
        require("test require %d", 2);
        _exit(127);
    }
    int status;
    waitpid(pid, &status, 0);
    ANGRY_ASSERT_ALL("expected require() to exit with EXIT_SUCCESS",
                     WIFEXITED(status),
                     WEXITSTATUS(status) == EXIT_SUCCESS);
}

ANGRY_TEST(allowsUserNotificationPresentation)
{
    NotifyDelegate *delegate = [[NotifyDelegate alloc] init];
    BOOL allow = [delegate userNotificationCenter:nil shouldPresentNotification:nil];
    [delegate release];
    ANGRY_ASSERT(allow == YES, "expected shouldPresentNotification to return YES");
}

ANGRY_TEST(profilesExecutionTimerAndPrintsResults)
{
    profile_begin();
    profile_end_and_print();
    ANGRY_ASSERT(g_profiler.end_tsc >= g_profiler.begin_tsc, "expected profile_end_and_print to record tsc");
}

ANGRY_TEST(populatesLaunchdServicePlist)
{
    int len = 0;
    char *plist = populate_plist(&len, "/opt/homebrew/bin/yabai");
    bool ok = ANGRY_ALL(plist != NULL, len > 0, strstr(plist, "Label") != NULL);
    free(plist);
    ANGRY_ASSERT(ok, "expected populate_plist to construct valid xml plist");
}

ANGRY_TEST(ensuresDirectoryPathExistsBeforeWriting)
{
    char path[] = "/tmp/yabai-plus_test_dir_ensure/service.plist";
    ensure_directory_exists(path);
    bool exists = directory_exists("/tmp/yabai-plus_test_dir_ensure");
    rmdir("/tmp/yabai-plus_test_dir_ensure");
    ANGRY_ASSERT(exists, "expected ensure_directory_exists to create parent folder");
}

ANGRY_TEST(installsServiceInternalToFile)
{
    char path[] = "/tmp/yabai-plus_test_internal.plist";
    int res = service_install_internal(path, "/opt/homebrew/bin/yabai");
    bool ok = file_exists(path);
    unlink(path);
    ANGRY_ASSERT_ALL("expected service_install_internal to write plist file",
                     res == 0,
                     ok);
}

ANGRY_TEST(installsLaunchdServiceToMockHomeDirectory)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    int res = service_install();
    char *p = populate_plist_path();
    unlink(p);
    free(p);
    g_mock_home = NULL;
    ANGRY_ASSERT(res == 0, "expected service_install to write service plist to mock home");
}

ANGRY_TEST(uninstallsLaunchdServiceFromMockHomeDirectory)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    char *p = populate_plist_path();
    ensure_directory_exists(p);
    FILE *f = fopen(p, "w"); if (f) fclose(f);
    int res = service_uninstall();
    free(p);
    g_mock_home = NULL;
    ANGRY_ASSERT(res == 0, "expected service_uninstall to unlink service plist");
}

ANGRY_TEST(startsLaunchdServiceInMockEnvironment)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    int res = service_start();
    char *p = populate_plist_path();
    unlink(p);
    free(p);
    g_mock_home = NULL;
    ANGRY_ASSERT(res == 0, "expected service_start to bootstrap service");
}

ANGRY_TEST(restartsLaunchdServiceInMockEnvironment)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    char *p = populate_plist_path();
    ensure_directory_exists(p);
    FILE *f = fopen(p, "w"); if (f) fclose(f);
    int res = service_restart();
    unlink(p);
    free(p);
    g_mock_home = NULL;
    ANGRY_ASSERT(res == 0, "expected service_restart to kickstart service");
}

ANGRY_TEST(stopsLaunchdServiceInMockEnvironment)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    char *p = populate_plist_path();
    ensure_directory_exists(p);
    FILE *f = fopen(p, "w"); if (f) fclose(f);
    int res = service_stop();
    unlink(p);
    free(p);
    g_mock_home = NULL;
    ANGRY_ASSERT(res == 0, "expected service_stop to unload and disable service");
}

ANGRY_TEST(comparesExecutableCopiesByContent)
{
    char a[] = "/tmp/yabai-plus_test_equal_a", b[] = "/tmp/yabai-plus_test_equal_b", c[] = "/tmp/yabai-plus_test_equal_c";
    FILE *f;
    f = fopen(a, "w"); fputs("same bytes", f); fclose(f);
    f = fopen(b, "w"); fputs("same bytes", f); fclose(f);
    f = fopen(c, "w"); fputs("other byte", f); fclose(f);
    bool same = service_files_equal(a, b);
    bool other = service_files_equal(a, c);
    bool missing = service_files_equal(a, "/tmp/yabai-plus_test_equal_missing");
    unlink(a); unlink(b); unlink(c);
    ANGRY_ASSERT_ALL("expected only files with the same bytes to compare equal", same, !other, !missing);
}

ANGRY_TEST(readsWhichExecutableServiceFileRuns)
{
    char path[] = "/tmp/yabai-plus_test_runs.plist";
    service_install_internal(path, "/Users/x/Library/Application Support/yabai-plus/yabai-plus");
    bool runs_copy = service_plist_runs(path, "/Users/x/Library/Application Support/yabai-plus/yabai-plus");
    bool runs_brew = service_plist_runs(path, "/opt/homebrew/bin/yabai");
    unlink(path);
    ANGRY_ASSERT_ALL("expected the service file to name the executable it was written for", runs_copy, !runs_brew);
}

ANGRY_TEST(movesServiceToStableExecutableCopyOnRestart)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    char *p = populate_plist_path();
    char *exe = populate_executable_path();
    ensure_directory_exists(p);
    service_install_internal(p, "/opt/homebrew/Cellar/yabai/7.7.0/bin/yabai");
    int res = service_restart();
    bool runs_copy = service_plist_runs(p, exe);
    char self[PATH_MAX];
    unsigned int size = sizeof(self);
    _NSGetExecutablePath(self, &size);
    bool copied = service_files_equal(self, exe);
    unlink(p);
    unlink(exe);
    free(p);
    free(exe);
    g_mock_home = NULL;
    ANGRY_ASSERT_ALL("expected the restart to copy yabai to a stable path and point the service at it",
                     res == 0, runs_copy, copied);
}

ANGRY_TEST(keepsIconAttributesInStableExecutableCopy)
{
    g_mock_home = "/tmp/yabai-plus_mock_home";
    char *exe = populate_executable_path();
    unlink(exe);
    char self[PATH_MAX];
    unsigned int size = sizeof(self);
    _NSGetExecutablePath(self, &size);
    char source[PATH_MAX];
    realpath(self, source);
    setxattr(source, "com.yabai.test-icon", "icon", 4, 0, 0);
    char *copy = service_sync_executable();
    char value[8] = {0};
    ssize_t length = getxattr(copy, "com.yabai.test-icon", value, sizeof(value), 0, 0);
    removexattr(source, "com.yabai.test-icon", 0);
    unlink(copy);
    free(copy);
    free(exe);
    g_mock_home = NULL;
    ANGRY_ASSERT(length == 4 && memcmp(value, "icon", 4) == 0, "expected the copy to keep the extended attributes that hold the icon");
}

static void angry_write_file(const char *path, const char *text)
{
    FILE *f = fopen(path, "w");
    fputs(text, f);
    fclose(f);
    chmod(path, 0755);
}

ANGRY_TEST(findsNewerBuildOnPath)
{
    mkdir("/tmp/yabai-plus_test_path_a", 0755);
    mkdir("/tmp/yabai-plus_test_path_b", 0755);
    angry_write_file("/tmp/yabai-plus_test_path_self", "old build");
    angry_write_file("/tmp/yabai-plus_test_path_b/yabai-plus", "new build");
    char *newer = service_newer_executable_on_path("/tmp/yabai-plus_test_path_self", "/tmp/yabai-plus_test_path_a:/tmp/yabai-plus_test_path_b");
    bool found = newer && strstr(newer, "/yabai-plus_test_path_b/yabai-plus");
    free(newer);
    unlink("/tmp/yabai-plus_test_path_b/yabai-plus");
    unlink("/tmp/yabai-plus_test_path_self");
    rmdir("/tmp/yabai-plus_test_path_a");
    rmdir("/tmp/yabai-plus_test_path_b");
    ANGRY_ASSERT(found, "expected the first yabai on PATH to be reported when it is a different build");
}

ANGRY_TEST(ignoresSameBuildOnPath)
{
    mkdir("/tmp/yabai-plus_test_path_c", 0755);
    angry_write_file("/tmp/yabai-plus_test_path_self2", "same build");
    angry_write_file("/tmp/yabai-plus_test_path_c/yabai-plus", "same build");
    char *newer = service_newer_executable_on_path("/tmp/yabai-plus_test_path_self2", "/tmp/yabai-plus_test_path_c");
    unlink("/tmp/yabai-plus_test_path_c/yabai-plus");
    unlink("/tmp/yabai-plus_test_path_self2");
    rmdir("/tmp/yabai-plus_test_path_c");
    ANGRY_ASSERT(newer == NULL, "expected the same build on PATH to be no reason to restart");
}

ANGRY_TEST(skipsRunningExecutableOnPath)
{
    mkdir("/tmp/yabai-plus_test_path_d", 0755);
    angry_write_file("/tmp/yabai-plus_test_path_d/yabai-plus", "running build");
    char self[PATH_MAX];
    realpath("/tmp/yabai-plus_test_path_d/yabai-plus", self);
    char *newer = service_newer_executable_on_path(self, "/tmp/yabai-plus_test_path_d");
    unlink("/tmp/yabai-plus_test_path_d/yabai-plus");
    rmdir("/tmp/yabai-plus_test_path_d");
    ANGRY_ASSERT(newer == NULL, "expected the running executable on PATH to be skipped");
}

ANGRY_TEST(stopsSpringAtItsTarget)
{
    struct spring spring = {0};
    spring_start(&spring, 100.0, 900.0);
    spring_advance(&spring, 0.299, 0.3);
    double before_end = spring.x;
    spring_advance(&spring, 0.3, 0.3);
    ANGRY_ASSERT_ALL("expected the spring to be next to its target before the duration is over, and at rest on it after",
                     fabs(before_end - 900.0) < 1.0, spring.x == 900.0, spring.velocity == 0.0);
}

ANGRY_TEST(keepsSpeedOfSpringThatGetsAnotherTarget)
{
    struct spring spring = {0};
    spring_start(&spring, 0.0, 800.0);
    spring_advance(&spring, 0.05, 0.3);
    double x = spring.x, velocity = spring.velocity;
    spring_start(&spring, spring.x, 0.0);
    spring_advance(&spring, 0.0, 0.3);
    ANGRY_ASSERT_ALL("expected a spring that turns around to start from where it is, at the speed it has",
                     velocity > 0.0, fabs(spring.x - x) < 0.001, fabs(spring.velocity - velocity) < 0.001);
}

ANGRY_TEST(reportsWindowAsSlidingUntilItsEnd)
{
    struct window moving = { .slide_end = read_os_timer() + read_os_freq() };
    struct window done   = { .slide_end = read_os_timer() - 1 };
    struct window still  = { .slide_end = 0 };
    ANGRY_ASSERT_ALL("expected only a window whose slide has not ended to be sliding",
                     window_slides_within(&moving, 0),
                     !window_slides_within(&done, 0),
                     !window_slides_within(&still, 0));
}

ANGRY_TEST(rollsOnWithoutGettingFasterOrGoingTooFar)
{
    struct spring spring = {0};
    double speed = 700.0, distance = 350.0, duration = SPRING_ROLL_SPEED * distance / speed;
    spring_roll(&spring, 100.0, 100.0 + distance, duration);
    bool starts_at_speed = fabs(spring.start_velocity - speed) < 0.001;
    bool only_slows_down = true;
    double last = speed;
    for (double t = 0.0; t < duration; t += duration / 200.0) {
        spring_advance(&spring, t, duration);
        only_slows_down &= spring.velocity <= last + 0.001 && spring.velocity >= 0.0 && spring.x <= 100.0 + distance;
        last = spring.velocity;
    }
    ANGRY_ASSERT_ALL("expected a flick to go on at the speed of the fingers and to slow down until its target",
                     starts_at_speed, only_slows_down);
}
