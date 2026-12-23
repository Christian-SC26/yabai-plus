#ifndef SA_COMMON_H
#define SA_COMMON_H

#include <math.h>
#include <stdbool.h>
#include <stdint.h>

#include "../names.h"

#define SA_SOCKET_PATH_FMT "/tmp/" YABAI_NAME "-sa_%s.socket"
#define SA_SOCKET_BUFF_LEN 0x1000

#define OSAX_VERSION                "3.3.10"

#define OSAX_ATTRIB_DOCK_SPACES     0x01
#define OSAX_ATTRIB_DPPM            0x02
#define OSAX_ATTRIB_ADD_SPACE       0x04
#define OSAX_ATTRIB_REM_SPACE       0x08
#define OSAX_ATTRIB_MOV_SPACE       0x10
#define OSAX_ATTRIB_SET_WINDOW      0x20
#define OSAX_ATTRIB_ANIM_TIME       0x40

#define OSAX_ATTRIB_REDUCED         (OSAX_ATTRIB_DOCK_SPACES | \
                                     OSAX_ATTRIB_ADD_SPACE | \
                                     OSAX_ATTRIB_REM_SPACE | \
                                     OSAX_ATTRIB_ANIM_TIME)

#define OSAX_ATTRIB_ALL             (OSAX_ATTRIB_REDUCED | \
                                     OSAX_ATTRIB_DPPM | \
                                     OSAX_ATTRIB_MOV_SPACE | \
                                     OSAX_ATTRIB_SET_WINDOW)

enum sa_opcode
{
    SA_OPCODE_HANDSHAKE             = 0x01,
    SA_OPCODE_SPACE_FOCUS           = 0x02,
    SA_OPCODE_SPACE_CREATE          = 0x03,
    SA_OPCODE_SPACE_DESTROY         = 0x04,
    SA_OPCODE_SPACE_MOVE            = 0x05,
    SA_OPCODE_WINDOW_MOVE           = 0x06,
    SA_OPCODE_WINDOW_OPACITY        = 0x07,
    SA_OPCODE_WINDOW_OPACITY_FADE   = 0x08,
    SA_OPCODE_WINDOW_LAYER          = 0x09,
    SA_OPCODE_WINDOW_STICKY         = 0x0A,
    SA_OPCODE_WINDOW_SHADOW         = 0x0B,
    SA_OPCODE_WINDOW_FOCUS          = 0x0C,
    SA_OPCODE_WINDOW_SCALE          = 0x0D,
    SA_OPCODE_WINDOW_ORDER          = 0x10,
    SA_OPCODE_WINDOW_ORDER_IN       = 0x11,
    SA_OPCODE_WINDOW_LIST_TO_SPACE  = 0x12,
    SA_OPCODE_WINDOW_TO_SPACE       = 0x13,
    SA_OPCODE_WINDOW_LIST_SLIDE     = 0x14,
    SA_OPCODE_WINDOW_SLIDE_STOP     = 0x15,
    SA_OPCODE_WINDOW_LIST_RESIZE    = 0x16,
};

enum space_animation_type
{
    SPACE_ANIMATION_SLIDE           = 0,
    SPACE_ANIMATION_FADE            = 1,
};

struct window_order
{
    uint32_t wid;
    int order; // 1 = above, -1 = below
    uint32_t other_wid;
};

//
// NOTE: scroll and accordion. A window goes from (from_x, from_y), or from where it is if it slides already, to
// (to_x, to_y). It is then placed at (end_x, end_y), which only differs for a column that is parked once it is out of
// view.
//

struct window_slide
{
    uint32_t wid;
    bool is_jump;    // goes to its place without sliding
    bool is_held;    // stays at to_x and to_y for the duration, then jumps to end_x and end_y
    bool is_rolling; // starts at the speed of the fingers that let go of it (spring_roll)
    float from_x, from_y;
    float to_x, to_y;
    float end_x, end_y;
    float w, h;
    float duration; // in seconds, layout_animation_duration if 0

    // NOTE: the center must stay between these if is_bounded (window_slide_bound_x), at every width the window can have.
    bool is_bounded;
    float min_center, max_center;
    float min_w, max_w;
};

//
// NOTE: windows that change their size. A window goes from the frame it has to this one, while its application changes the size.
//
struct window_resize
{
    uint32_t wid;
    float x, y, w, h;
};

//
// NOTE: a window that gets another size takes a moment to do so, and macOS goes by the size it has. Its center has to
// stay on the display with either one, or it is moved to the space of the display next to it.
//
static inline float window_slide_bound_x(struct window_slide *slide, float x, float current_w)
{
    if (!slide->is_bounded) return x;
    x = fminf(x, floorf(slide->max_center - 0.5f * fmaxf(slide->max_w, current_w)) - 1.0f);
    x = fmaxf(x, ceilf(slide->min_center - 0.5f * fminf(slide->min_w, current_w)) + 1.0f);
    return x;
}

#endif
