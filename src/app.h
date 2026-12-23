#ifndef APP_H
#define APP_H

#include <stdbool.h>
#include <stdint.h>

//
// NOTE: the menu in the menu bar and the settings window are written in Swift (app/), and run on the main thread of the
// daemon. This is all they know of the rest: they ask the daemon over its socket, like `yabai-plus -m` does, so that there
// is one way to change a setting.
//

// NOTE: `yabai-plus --settings` posts it to the instance that runs.
#define APP_SETTINGS_NOTIFICATION YABAI_BUNDLE_ID ".settings"

// NOTE: the arguments follow each other, each one with a zero at its end. The result has to be freed, and is NULL if the
// daemon can not be reached. Do not call it on the main thread, which the daemon can be waiting for.
char *app_send_message(const char *arguments, int length);

bool app_has_scripting_addition(void);

const char *app_config_file(void);

// NOTE: macOS does not let an application take focus unless it was clicked, which `yabai-plus --settings` is not.
void app_focus_window(uint32_t window_id);

// NOTE: the build that is installed now, which is not the one that runs if it was updated since. Has to be freed.
char *app_newest_executable(void);

// NOTE: these are in app/App.swift, for the main thread.
void app_begin(int config_pid);
void app_show_settings(void);

#endif
