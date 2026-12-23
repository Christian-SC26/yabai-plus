extern char g_socket_file[MAXLEN];
extern char g_config_file[4096];

char *app_send_message(const char *arguments, int length)
{
    int sockfd;
    if (!socket_open(&sockfd)) return NULL;

    char *result = NULL;
    if (!socket_connect(sockfd, g_socket_file)) goto out;

    // NOTE: the message ends with an argument that is empty.
    int message_length = length + 1;
    if (send(sockfd, &message_length, sizeof(int), 0) == -1) goto out;
    if (send(sockfd, arguments, length, 0) == -1) goto out;
    if (send(sockfd, "", 1, 0) == -1) goto out;
    shutdown(sockfd, SHUT_WR);

    int size = 0;
    int capacity = BUFSIZ;
    result = malloc(capacity);

    int bytes_read;
    while ((bytes_read = read(sockfd, result + size, capacity - size - 1)) > 0) {
        size += bytes_read;
        if (capacity - size < BUFSIZ / 2) result = realloc(result, capacity *= 2);
    }
    result[size] = '\0';

out:
    socket_close(sockfd);
    return result;
}

bool app_has_scripting_addition(void)
{
    uint32_t attrib = 0;
    char version[SA_SOCKET_BUFF_LEN] = {0};
    return scripting_addition_request_handshake(version, &attrib);
}

const char *app_config_file(void)
{
    return g_config_file;
}

void app_focus_window(uint32_t window_id)
{
    ProcessSerialNumber psn;
    if (SLSGetConnectionPSN(SLSMainConnectionID(), &psn) != kCGErrorSuccess) return;

    _SLPSSetFrontProcessWithOptions(&psn, window_id, kCPSUserGenerated);
    window_manager_make_key_window(&psn, window_id);
}

bool app_has_access(void)
{
    return ax_is_trusted(false);
}

void app_ask_for_access(void)
{
    ax_is_trusted(true);
}

bool app_has_separate_spaces(void)
{
    return SLSGetSpaceManagementMode(SLSMainConnectionID()) == 1;
}

void app_config_loaded(void)
{
    event_loop_post(&g_event_loop, CONFIG_LOADED, NULL, 0);
}

bool app_starts_at_login(void)
{
    return service_is_enabled();
}

void app_set_starts_at_login(bool enabled)
{
    CFPreferencesSetAppValue(CFSTR("startsAtLogin"), enabled ? kCFBooleanTrue : kCFBooleanFalse, CFSTR(YABAI_BUNDLE_ID));
    CFPreferencesAppSynchronize(CFSTR(YABAI_BUNDLE_ID));
    service_set_enabled(enabled);
}

//
// NOTE: launchd runs the service under the name of the service. A yabai+ that was opened, for example in Finder, has a name
// that starts like this. It does not manage windows itself: it starts the service, which launchd also starts again after a
// crash and at login, and shows its settings.
//
static bool app_was_opened(void)
{
    const char prefix[] = "application." YABAI_BUNDLE_ID;
    char *name = getenv("XPC_SERVICE_NAME");
    return name && strncmp(name, prefix, sizeof(prefix) - 1) == 0;
}

static int app_hand_over(void)
{
    // NOTE: the service needs a path that stays. A disk image goes away, and so does the place macOS runs downloads from.
    char *executable = service_executable();
    bool stays = strncmp(executable, "/Volumes/", 9) != 0 && !strstr(executable, "/AppTranslocation/");
    free(executable);

    if (!stays) {
        app_show_wrong_folder();
        return EXIT_FAILURE;
    }

    // NOTE: what counts is that launchd has the service. It refuses one that was turned off in the Login Items.
    service_start();
    if (!service_is_bootstrapped()) {
        app_show_start_failure();
        return EXIT_FAILURE;
    }

    // NOTE: without access to windows it does not answer, and shows what is missing by itself.
    if (!app_has_access() || !app_has_separate_spaces()) return EXIT_SUCCESS;

    char socket_file[MAXLEN];
    snprintf(socket_file, sizeof(socket_file), SOCKET_PATH_FMT, getenv("USER"));

    for (int attempt = 0; attempt < 50; ++attempt) {
        int sockfd;
        if (!socket_open(&sockfd)) break;

        bool answers = socket_connect(sockfd, socket_file);
        socket_close(sockfd);

        if (answers) {
            notify_post(APP_SETTINGS_NOTIFICATION);
            break;
        }
        usleep(100000);
    }

    return EXIT_SUCCESS;
}

//
// NOTE: an application that was opened in Finder has a PATH with the folders of macOS only. yabairc and the actions of
// signals need the command, and the programs that were installed beside it. The folder in the application comes last:
// sudo compares the path it finds with its rules, and those have the path of the link.
//
static void app_extend_path(void)
{
    char *folder = service_executable();
    *strrchr(folder, '/') = '\0';

    const char *folders[] = { "/opt/homebrew/bin", "/usr/local/bin", folder };
    for (int i = 0; i < array_count(folders); ++i) {
        char *path = getenv("PATH");
        char *current = NULL, *entry = NULL, *extended = NULL;
        asprintf(&current, ":%s:", path ? path : "");
        asprintf(&entry, ":%s:", folders[i]);

        if (!strstr(current, entry)) {
            asprintf(&extended, "%s%s%s", path ? path : "", path && *path ? ":" : "", folders[i]);
            setenv("PATH", extended, 1);
        }

        free(current);
        free(entry);
        free(extended);
    }

    free(folder);
}
