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

// NOTE: what yabai+ needs to run. Asking for access shows the dialog of macOS that leads to the right place in System Settings.
bool app_has_access(void);
void app_ask_for_access(void);
bool app_has_separate_spaces(void);

// NOTE: these run launchctl, so not on the main thread either.
bool app_starts_at_login(void);
void app_set_starts_at_login(bool enabled);
void app_config_loaded(void);

//
// NOTE: these are in app/App.swift, for the main thread. app_welcome returns once everything that yabai+ needs is there.
//

void app_welcome(void);
void app_begin(int config_pid);
void app_show_settings(void);
void app_example(void);
void app_show_wrong_folder(void);
void app_show_start_failure(void);

#endif
