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
    if (SLSGetConnectionPSN(g_connection, &psn) != kCGErrorSuccess) return;

    _SLPSSetFrontProcessWithOptions(&psn, window_id, kCPSUserGenerated);
    window_manager_make_key_window(&psn, window_id);
}

char *app_newest_executable(void)
{
    char *newer = service_newer_executable();
    if (newer) return newer;

    char path[4096];
    unsigned int size = sizeof(path);
    return _NSGetExecutablePath(path, &size) == 0 ? strdup(path) : NULL;
}
