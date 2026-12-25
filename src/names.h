#ifndef NAMES_H
#define NAMES_H

//
// NOTE: every name that the system or another program sees is built from these: the command, sockets, config and service
// paths, the scripting addition and the notification channel of real fullscreen. None of them may be shared with yabai,
// so that both can be installed at the same time. The makefile has the names of the command and of the application as well,
// and assets/Info.plist the identifier.
//

#define YABAI_NAME      "yabai-plus"
#define YABAI_BUNDLE_ID "com.christian-sc26.yabai-plus"
#define YABAI_OSAX_PATH "/Library/ScriptingAdditions/" YABAI_NAME ".osax"

#endif
