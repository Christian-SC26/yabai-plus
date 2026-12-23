//
// NOTE: `yabai-plus`, the command for the terminal and for key bindings. Commands are sent from here, so that none of them
// has to wait for the libraries of the window manager and its settings window: that takes longer than the command itself.
// Everything else is done by yabai+, which is beside it in the application.
//

#include <errno.h>
#include <limits.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <mach-o/dyld.h>
#include <sys/socket.h>
#include <sys/un.h>

#include "names.h"
#include "client.h"
#include "misc/macros.h"
#include "misc/log.h"

static int client_send_message(int argc, char **argv)
{
    if (argc <= 1) {
        error("yabai-plus-msg: no arguments given! abort..\n");
    }

    char *user = getenv("USER");
    if (!user) {
        error("yabai-plus-msg: 'env USER' not set! abort..\n");
    }

    int message_length = argc;
    int argl[argc];

    for (int i = 1; i < argc; ++i) {
        argl[i] = strlen(argv[i]);
        message_length += argl[i];
    }

    char *message = malloc(sizeof(int)+message_length);
    char *temp = sizeof(int)+message;

    memcpy(message, &message_length, sizeof(int));
    for (int i = 1; i < argc; ++i) {
        memcpy(temp, argv[i], argl[i]);
        temp += argl[i];
        *temp++ = '\0';
    }
    *temp++ = '\0';

    int sockfd;
    struct sockaddr_un address = { .sun_family = AF_UNIX };
    snprintf(address.sun_path, sizeof(address.sun_path), SOCKET_PATH_FMT, user);

    if ((sockfd = socket(AF_UNIX, SOCK_STREAM, 0)) == -1) {
        error("yabai-plus-msg: failed to open socket..\n");
    }

    if (connect(sockfd, (struct sockaddr *) &address, sizeof(address)) == -1) {
        error("yabai-plus-msg: failed to connect to socket..\n");
    }

    if (send(sockfd, message, sizeof(int)+message_length, 0) == -1) {
        error("yabai-plus-msg: failed to send data..\n");
    }

    shutdown(sockfd, SHUT_WR);
    free(message);

    int result = EXIT_SUCCESS;
    FILE *output = stdout;
    int bytes_read = 0;
    char rsp[BUFSIZ];

    while ((bytes_read = read(sockfd, rsp, sizeof(rsp)-1)) > 0) {
        rsp[bytes_read] = '\0';

        // NOTE: each error starts with the failure character, and can come after other output.
        for (char *text = rsp; text;) {
            char *failure = strchr(text, FAILURE_MESSAGE[0]);
            if (failure) *failure++ = '\0';

            fputs(text, output);
            fflush(output);

            if (failure) {
                result = EXIT_FAILURE;
                output = stderr;
            }
            text = failure;
        }
    }

    close(sockfd);
    return result;
}

#ifndef TESTS
bool g_verbose;

static void client_run_application(char **argv)
{
    char path[PATH_MAX];
    char application[PATH_MAX];
    uint32_t size = sizeof(path);

    // NOTE: the command is mostly run through a link, and the application is where the link leads to.
    if (_NSGetExecutablePath(path, &size) != 0 || !realpath(path, application)) {
        error("yabai-plus: unable to retrieve path of executable! abort..\n");
    }

    char *name = strrchr(application, '/') + 1;
    snprintf(name, sizeof(application) - (name - application), "%s", APP_EXECUTABLE_NAME);

    execv(application, argv);
    error("yabai-plus: could not run '%s': %s! abort..\n", application, strerror(errno));
}

int main(int argc, char **argv)
{
    if (argc > 1 && (strcmp(argv[1], CLIENT_OPT_LONG) == 0 || strcmp(argv[1], CLIENT_OPT_SHRT) == 0)) {
        return client_send_message(argc-1, argv+1);
    }

    client_run_application(argv);
}
#endif
