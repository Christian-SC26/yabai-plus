#define asm__call_add_space(v0,v1,func) \
    __asm__("mov x0, %0\n""mov x20, %1\n" : :"r"(v0), "r"(v1) :"x0", "x20"); ((void (*)())(func))();

#define asm__call_move_space(v0,v1,v2,v3,func) \
    __asm__("mov x0, %0\n""mov x1, %1\n""mov x2, %2\n""mov x20, %3\n" : :"r"(v0), "r"(v1), "r"(v2), "r"(v3) :"x0", "x1", "x2", "x20"); ((void (*)())(func))();

//
// NOTE: where to start looking for a function or global of the Dock of macOS 27, relative to the
// start of its image, and the instructions to look for.
//

// NOTE: from the doBindingCommand:display function (search the decompiled text in ghidra).
static const uint64_t dock_spaces_start = 0x20000;
static const char *dock_spaces_pattern = "?8 ?? ?? ?? 08 ?? ?? 91 00 01 40 F9 E2 03 13 AA ?? ?? ?? 94 ?? ?? ?? ?? 08";

static const uint64_t fix_animation_start = 0x160000;
static const char *fix_animation_pattern = "00 10 6A 1E A8 ?? ?? D1 ?? 01 ?? F8";

// NOTE: the same place after it was patched, by us or by the scripting addition of yabai in the same Dock.
static const char *fix_animation_done_pattern = "00 E4 00 2F A8 ?? ?? D1 ?? 01 ?? F8";

// NOTE: the first instruction is pacibsp or pacibsppc depending on the arm64e slice.
static const uint64_t add_space_start = 0x160000;
static const char *add_space_pattern = "?? ?? ?? ?? E1 03 1E AA ?? ?? ?? 97 FE 03 01 AA ?? ?? ?? A9 FD 43 01 91 F3 03 14 AA F5 03 00 AA 96 8E 43 F8";

static const uint64_t remove_space_start = 0x120000;
static const char *remove_space_pattern = "?? ?? ?? ?? FF ?? ?? D1 FC ?? ?? A9 FA ?? ?? A9 F8 ?? ?? A9 F6 ?? ?? A9 F4 ?? ?? A9 FD ?? ?? A9 FD ?? ?? 91 ?? 03 03 AA F5 03 02 AA F4 03 01 AA";

//
// NOTE: only in macOS 27.0 and 27.1. DPDesktopPictureManager and these functions no longer exist as of macOS 27.2.
//

static const uint64_t dppm_start = 0x40000;
static const char *dppm_pattern = "?? ?? 00 ?? 08 ?? ?? 91 00 01 40 F9 ?? 03 ?? AA ?? 03 ?? AA ?? ?? ?? 94";

static const uint64_t move_space_start = 0x170000;
static const char *move_space_pattern = "7F 23 03 D5 E3 03 1E AA ?? ?? ?? 97 FE 03 03 AA FD 7B 05 A9 FD 43 01 91 ?? ?? ?? D1 F3 03 14 AA F8 03 02 AA F5 03 01 AA F7 03 00 AA";

static const uint64_t set_front_window_start = 0x10000;
static const char *set_front_window_pattern = "7F 23 03 D5 FF ?? ?? D1 F6 57 ?? A9 F4 4F ?? A9 FD 7B ?? A9 FD ?? ?? 91 F6 03 01 AA F5 03 00 AA";
