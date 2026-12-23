#include "spring.h"

//
// NOTE: all animations of the payload run on one thread, which follows the display they are shown on: a display link
// calls once per frame with the time that frame will be visible, and everything that moves is placed for that time in a
// single transaction. A request only sets a target. What is already moving goes on from where it is, at its speed.
//

#define ANIMATOR_MAX_DELAY 0.1

static struct
{
    pthread_mutex_t lock;
    pthread_cond_t wake;
    bool has_thread;
    uint32_t did;
    double last_tick;
} animator = { .lock = PTHREAD_MUTEX_INITIALIZER, .wake = PTHREAD_COND_INITIALIZER };

// NOTE: call with the lock held. When displays with different rates are involved, follow the one that asked last.
static void animator_wake(uint32_t did)
{
    animator.did       = did;
    animator.last_tick = CACurrentMediaTime();
    pthread_cond_signal(&animator.wake);
}

//
// NOTE: animates the switch to another space by changing the spaces themselves. Everything on them follows: windows with
// their shadows, and the wallpaper. An animation that starts during another one goes on from what is on the display, and
// all spaces stay shown until it stops, so that no part of the display is left empty.
//
// slide: the spaces lie next to each other on a strip, and the display scrolls over it. The transform maps from the
// display to the space, so its translation is negated; the Dock always passes 4 for the options.
//
// Windows can reach past the edge of the display, such as the columns of the scroll layout, and would lie on top of the
// space beside theirs. So a space is only shown on its own part of the strip. That shape is in display coordinates and
// does not move along with the transform.
//
// fade: the spaces lie on top of each other, in the order of the array, and the lowest one is opaque. The spaces up to
// the focused one fade in, and those above it fade out. Spaces with the same wallpaper have one window for it, which is on
// one of them, and the others show a copy that follows the alpha of that space. So that space goes to the bottom, or the
// wallpaper would turn black everywhere.
//
// A window that is on both spaces has to stay as it is, so it is also added to a space of our own above the others.
//
#define SPACE_ANIMATION_MAX         16
#define SPACE_ANIMATION_MAX_WINDOWS 64

struct space_animation
{
    bool is_running;
    int type;
    uint32_t did;
    CGRect bounds;
    int count;
    uint64_t sid[SPACE_ANIMATION_MAX];
    double offset[SPACE_ANIMATION_MAX];
    double alpha[SPACE_ANIMATION_MAX];
    double from_alpha[SPACE_ANIMATION_MAX];
    int window_count;
    uint32_t window[SPACE_ANIMATION_MAX_WINDOWS];
    uint64_t still_sid;
    uint64_t dst_sid;
    struct spring x;
    struct spring fade; // from 1 to 0, what is left of the way from from_alpha
    double duration;
    double start;
};

static struct space_animation space_animation;

static void space_animation_transform(CFTypeRef transaction, uint64_t sid, double x)
{
    SLSTransactionSetSpaceTransform(transaction, sid, 4, CGAffineTransformMakeTranslation(-x, 0));
}

static void space_animation_clip(CFTypeRef transaction, uint64_t sid, double x)
{
    CGRect display = space_animation.bounds;
    CGRect shape = CGRectIntersection(display, CGRectOffset(display, x, 0));
    if (CGRectIsNull(shape)) shape = CGRectMake(display.origin.x, display.origin.y, 0, 0);

    CFTypeRef region = CGRegionCreateWithRect(shape);
    SLSTransactionSetSpaceShape(transaction, sid, region);
    CFRelease(region);
}

static void space_animation_fade(CFTypeRef transaction, uint64_t sid, int level, double alpha)
{
    SLSTransactionSetSpaceAbsoluteLevel(transaction, sid, level);
    SLSTransactionSetSpaceAlpha(transaction, sid, alpha);
}

static void space_animation_reset(CFTypeRef transaction, uint64_t sid)
{
    if (space_animation.type == SPACE_ANIMATION_FADE) {
        space_animation_fade(transaction, sid, 0, 1.0);
    } else {
        space_animation_transform(transaction, sid, 0);
        SLSTransactionSetSpaceShape(transaction, sid, NULL);
    }
}

static void space_animation_place(CFTypeRef transaction)
{
    if (space_animation.type == SPACE_ANIMATION_FADE) {
        for (int i = 0; i < space_animation.count; ++i) {
            space_animation_fade(transaction, space_animation.sid[i], i, space_animation.alpha[i]);
        }
        return;
    }

    double x = round(space_animation.x.x);
    for (int i = 0; i < space_animation.count; ++i) {
        space_animation_transform(transaction, space_animation.sid[i], space_animation.offset[i] - x);
        space_animation_clip(transaction, space_animation.sid[i], space_animation.offset[i] - x);
    }
}

static void space_animation_remove(CFTypeRef transaction, int index)
{
    SLSTransactionHideSpace(transaction, space_animation.sid[index]);
    space_animation_reset(transaction, space_animation.sid[index]);
    --space_animation.count;
    space_animation.sid[index]    = space_animation.sid[space_animation.count];
    space_animation.offset[index] = space_animation.offset[space_animation.count];
}

static void space_animation_finish(CFTypeRef transaction)
{
    for (int i = space_animation.count - 1; i >= 0; --i) {
        if (space_animation.sid[i] != space_animation.dst_sid) space_animation_remove(transaction, i);
    }
    space_animation_reset(transaction, space_animation.dst_sid);

    for (int i = 0; i < space_animation.window_count; ++i) {
        SLSTransactionRemoveWindowFromSpace(transaction, space_animation.window[i], space_animation.still_sid);
    }
    if (space_animation.window_count) SLSTransactionHideSpace(transaction, space_animation.still_sid);

    space_animation.window_count = 0;
    space_animation.count        = 0;
    space_animation.x.velocity   = 0;
    space_animation.is_running   = false;
}

static int space_animation_find(uint64_t sid)
{
    for (int i = 0; i < space_animation.count; ++i) {
        if (space_animation.sid[i] == sid) return i;
    }

    return -1;
}

static int space_animation_add(uint64_t sid, double offset)
{
    space_animation.sid[space_animation.count]    = sid;
    space_animation.offset[space_animation.count] = offset;
    space_animation.alpha[space_animation.count]  = space_animation.count ? 0.0 : 1.0;
    return space_animation.count++;
}

static NSArray *space_animation_copy_windows(uint64_t sid)
{
    uint64_t set_tags = 0;
    uint64_t clear_tags = 0;
    return (__bridge NSArray *) SLSCopyWindowsWithOptionsAndTags(SLSMainConnectionID(), 0, (__bridge CFArrayRef) @[ @(sid) ], 0x7, &set_tags, &clear_tags);
}

static bool space_animation_has_wallpaper(uint64_t sid)
{
    bool result = false;
    int wallpaper_level = CGWindowLevelForKey(kCGDesktopWindowLevelKey) - 2;
    NSArray *windows = space_animation_copy_windows(sid);

    for (NSNumber *window in windows) {
        int level = 0;
        SLSGetWindowLevel(SLSMainConnectionID(), [window unsignedIntValue], &level);
        if (level == wallpaper_level) { result = true; break; }
    }

    [windows release];
    return result;
}

static int space_animation_add_below(uint64_t sid)
{
    memmove(space_animation.sid + 1, space_animation.sid, space_animation.count * sizeof(space_animation.sid[0]));
    memmove(space_animation.alpha + 1, space_animation.alpha, space_animation.count * sizeof(space_animation.alpha[0]));
    space_animation.sid[0]   = sid;
    space_animation.alpha[0] = 1.0;
    ++space_animation.count;
    return 0;
}

static void space_animation_hold_shared_windows(CFTypeRef transaction, uint64_t src_sid, uint64_t dst_sid)
{
    NSArray *src_windows = space_animation_copy_windows(src_sid);
    NSArray *dst_windows = space_animation_copy_windows(dst_sid);
    NSSet *src_set = [NSSet setWithArray:src_windows ? src_windows : @[]];

    for (NSNumber *window in dst_windows) {
        if (![src_set containsObject:window]) continue;
        if (space_animation.window_count == SPACE_ANIMATION_MAX_WINDOWS) break;

        uint32_t wid = [window unsignedIntValue];
        bool is_held = false;
        for (int i = 0; i < space_animation.window_count; ++i) {
            if (space_animation.window[i] == wid) is_held = true;
        }
        if (is_held) continue;

        if (!space_animation.still_sid) space_animation.still_sid = SLSSpaceCreate(SLSMainConnectionID(), 1, NULL);
        if (!space_animation.still_sid) break;

        if (!space_animation.window_count) {
            SLSTransactionSetSpaceAbsoluteLevel(transaction, space_animation.still_sid, SPACE_ANIMATION_MAX);
            SLSTransactionShowSpace(transaction, space_animation.still_sid);
        }
        SLSTransactionAddWindowToSpace(transaction, wid, space_animation.still_sid);
        space_animation.window[space_animation.window_count++] = wid;
    }

    [src_windows release];
    [dst_windows release];
}

static void space_animation_tick(CFTypeRef transaction, double time)
{
    //
    // NOTE: changing the current space keeps the window server busy for a few frames. Ask it something and wait for
    // the answer before the clock starts, so that these frames are not skipped.
    //
    if (!space_animation.start) {
        uint64_t set_tags = 0, clear_tags = 0;
        CFArrayRef windows = SLSCopyWindowsWithOptionsAndTags(SLSMainConnectionID(), 0, (__bridge CFArrayRef) @[ @(space_animation.dst_sid) ], 0x2, &set_tags, &clear_tags);
        if (windows) CFRelease(windows);
        space_animation.start = CACurrentMediaTime();
    }

    double t = time - space_animation.start;
    if (t >= space_animation.duration) {
        space_animation_finish(transaction);
        return;
    }

    spring_advance(&space_animation.x, t, space_animation.duration);
    spring_advance(&space_animation.fade, t, space_animation.duration);

    int dst = space_animation_find(space_animation.dst_sid);
    for (int i = 0; i < space_animation.count; ++i) {
        double alpha = i <= dst ? 1.0 : 0.0;
        space_animation.alpha[i] = alpha + (space_animation.from_alpha[i] - alpha) * space_animation.fade.x;
    }
    space_animation_place(transaction);
}

static void space_animation_stop(void)
{
    pthread_mutex_lock(&animator.lock);
    if (space_animation.is_running) {
        CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
        space_animation_finish(transaction);
        SLSTransactionCommit(transaction, 0);
        CFRelease(transaction);
    }
    pthread_mutex_unlock(&animator.lock);
}

static int space_animation_direction(uint64_t src_sid, uint64_t dst_sid)
{
    int result = 1;
    NSArray *displays = (__bridge NSArray *) SLSCopyManagedDisplaySpaces(SLSMainConnectionID());

    for (NSDictionary *display in displays) {
        for (NSDictionary *space in display[@"Spaces"]) {
            uint64_t sid = [space[@"id64"] unsignedLongLongValue];
            if (sid == src_sid) goto out;
            if (sid == dst_sid) { result = -1; goto out; }
        }
    }

out:
    [displays release];
    return result;
}

static void space_animation_to(CFStringRef display_uuid, uint64_t src_sid, uint64_t dst_sid, double duration, int type)
{
    CFUUIDRef uuid = CFUUIDCreateFromString(NULL, display_uuid);
    uint32_t did = uuid ? CGDisplayGetDisplayIDFromUUID(uuid) : 0;
    if (uuid) CFRelease(uuid);
    if (!did) did = CGMainDisplayID();
    CGRect bounds = CGDisplayBounds(did);

    pthread_mutex_lock(&animator.lock);
    CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());

    if (space_animation.is_running && (space_animation.type != type || space_animation.did != did || space_animation.dst_sid != src_sid || space_animation.count == SPACE_ANIMATION_MAX)) {
        space_animation_finish(transaction);
    }

    space_animation.type = type;
    int src = space_animation_find(src_sid);
    if (src == -1) {
        space_animation.x.x = 0;
        src = space_animation_add(src_sid, 0);
    }

    int dst = space_animation_find(dst_sid);
    if (dst == -1) {
        double offset = space_animation.offset[src] + bounds.size.width * space_animation_direction(src_sid, dst_sid);
        for (int i = space_animation.count - 1; type == SPACE_ANIMATION_SLIDE && i >= 0; --i) {
            if (space_animation.offset[i] == offset) space_animation_remove(transaction, i);
        }

        bool is_below = false;
        if (type == SPACE_ANIMATION_FADE) {
            @autoreleasepool { is_below = space_animation_has_wallpaper(dst_sid) && !space_animation_has_wallpaper(space_animation.sid[0]); }
        }
        dst = is_below ? space_animation_add_below(dst_sid) : space_animation_add(dst_sid, offset);
    }

    space_animation.is_running    = true;
    space_animation.did           = did;
    space_animation.bounds        = bounds;
    space_animation.dst_sid       = dst_sid;
    space_animation.duration      = duration;
    space_animation.start         = 0;
    space_animation.fade.velocity = 0;
    spring_start(&space_animation.x, space_animation.x.x, space_animation.offset[dst]);
    spring_start(&space_animation.fade, 1.0, 0.0);
    memcpy(space_animation.from_alpha, space_animation.alpha, sizeof(space_animation.alpha));

    @autoreleasepool { space_animation_hold_shared_windows(transaction, src_sid, dst_sid); }
    space_animation_place(transaction);
    SLSTransactionShowSpace(transaction, dst_sid);
    SLSTransactionCommit(transaction, 0);
    CFRelease(transaction);
    SLSManagedDisplaySetCurrentSpace(SLSMainConnectionID(), display_uuid, dst_sid);

    animator_wake(did);
    pthread_mutex_unlock(&animator.lock);
}

//
// NOTE: windows of the scroll and accordion layouts (struct window_slide).
//

#define MOVING_WINDOW_MAX 256

struct moving_window
{
    struct window_slide slide;
    struct spring x;
    struct spring y;
    double start;
};

static struct moving_window moving_windows[MOVING_WINDOW_MAX];
static int moving_window_count;

static int moving_window_find(uint32_t wid)
{
    for (int i = 0; i < moving_window_count; ++i) {
        if (moving_windows[i].slide.wid == wid) return i;
    }

    return -1;
}

static void moving_window_remove(int index)
{
    moving_windows[index] = moving_windows[--moving_window_count];
}

static void moving_window_place(CFTypeRef transaction, struct window_slide *slide, double x, double y)
{
    CGRect frame;
    if (slide->is_bounded && SLSGetWindowBounds(SLSMainConnectionID(), slide->wid, &frame) == kCGErrorSuccess) {
        x = window_slide_bound_x(slide, x, frame.size.width);
    }

    SLSTransactionMoveWindowWithGroup(transaction, slide->wid, CGPointMake(round(x), round(y)));
}

static void moving_window_tick(CFTypeRef transaction, double time)
{
    for (int i = moving_window_count - 1; i >= 0; --i) {
        struct moving_window *window = &moving_windows[i];
        if (!window->start) window->start = CACurrentMediaTime();

        double t = time - window->start;
        if (t < window->slide.duration) {
            spring_advance(&window->x, t, window->slide.duration);
            spring_advance(&window->y, t, window->slide.duration);
            moving_window_place(transaction, &window->slide, window->x.x, window->y.x);
        } else {
            moving_window_place(transaction, &window->slide, window->slide.end_x, window->slide.end_y);
            moving_window_remove(i);
        }
    }
}

static void moving_window_stop(uint32_t wid)
{
    pthread_mutex_lock(&animator.lock);
    int index = moving_window_find(wid);
    if (index != -1) moving_window_remove(index);
    pthread_mutex_unlock(&animator.lock);
}

static bool window_slide_has_same_target(struct window_slide *a, struct window_slide *b)
{
    return a->to_x == b->to_x && a->to_y == b->to_y && a->end_x == b->end_x && a->end_y == b->end_y;
}

static void moving_window_start(CFTypeRef transaction, struct window_slide *slide)
{
    int index = moving_window_find(slide->wid);
    bool is_full = index == -1 && moving_window_count == MOVING_WINDOW_MAX;

    // NOTE: a window that jumps must not be moved again by a slide it was in the middle of.
    if (slide->is_jump || slide->duration <= 0.0f || is_full || !animator.has_thread) {
        if (index != -1) moving_window_remove(index);
        moving_window_place(transaction, slide, slide->end_x, slide->end_y);
        return;
    }

    struct moving_window *window;
    if (index == -1) {
        window = &moving_windows[moving_window_count++];
        *window = (struct moving_window) { .x.x = slide->from_x, .y.x = slide->from_y };
    } else {
        window = &moving_windows[index];

        // NOTE: the layout is updated again when the window gains focus, which must not start the slide over.
        if (!slide->is_held && !window->slide.is_held && window_slide_has_same_target(slide, &window->slide)) {
            slide->duration = window->slide.duration;
            window->slide   = *slide;
            return;
        }
    }

    window->slide = *slide;
    window->start = 0;

    if (slide->is_held) {
        window->x.velocity = 0;
        window->y.velocity = 0;
        spring_start(&window->x, slide->to_x, slide->to_x);
        spring_start(&window->y, slide->to_y, slide->to_y);
    } else if (slide->is_rolling) {
        spring_roll(&window->x, window->x.x, slide->to_x, slide->duration);
        spring_roll(&window->y, window->y.x, slide->to_y, slide->duration);
    } else {
        spring_start(&window->x, window->x.x, slide->to_x);
        spring_start(&window->y, window->y.x, slide->to_y);
    }

    moving_window_place(transaction, slide, window->x.x, window->y.x);
}

//
// NOTE: windows that get another frame (struct window_resize). The daemon asks the application for the new frame at
// once. The window is hidden meanwhile, and a picture of it goes to the new frame in its place. Nothing in a picture is
// ever scaled, its frame only shows more or less of it (picture_place). As soon as the application is done, a picture of
// what the window looks like now comes in below the first one, which fades out on the way. At the end the window takes the
// place of its pictures in the same way. Both together can be seen through as much as one of them at any time
// (alpha_below). A window that ends up with another size than the one it was asked for, such as a terminal that only shows
// whole lines, gets pictures that go to the frame it really has.
//
// The windows of the Dock are above all others of their level, whatever they are asked for. So the pictures are only in
// order among themselves, and a window that does not move but is above one that does is covered with a picture of it too.
// Below a picture that fades out, the next picture shows and not the window. So they go from the lowest to the highest: a
// picture stays until there is none below it anymore.
//
// The window itself must not get a transform. When the Dock restarts, the window server takes back every transform that
// it ever set, even one that puts the window where it belongs, and the window is then shown far from its place.
//

#define RESIZING_WINDOW_MAX    256
#define WINDOW_COVER_MAX       16
#define RESIZING_WINDOW_STABLE 0.1  // seconds without a change, after which the application is done
#define RESIZING_WINDOW_SETTLE 0.025 // seconds without a change, after which a picture of a window with another size is worth it
#define RESIZING_WINDOW_WAIT   0.25 // seconds after the end to wait for an application that did not do anything
#define RESIZING_WINDOW_FADE   0.15 // of the duration, at its end, in which the window takes the place of its pictures
#define RESIZING_WINDOW_BLEND  0.15 // of the duration, in which a picture gives way to the next one
#define RESIZING_WINDOW_ADJUST 0.3  // of the duration, in which the pictures turn to the frame that the window really has
#define WINDOW_PICTURE_MAX     4
#define RESIZING_WINDOW_RETRY  0.016 // seconds, after which to look again at a window that has not drawn its new part yet
#define PICTURE_COLORS         8
#define PICTURE_CORNER         32.0f // points, enough for every corner that a window can have
#define PICTURE_EDGE           2.0f  // points that stay at the right and at the bottom edge between the corners
#define PICTURE_LINES          7
#define PICTURE_POINTS         (2 * (PICTURE_LINES - 1))

struct picture
{
    uint32_t wid;
    CGRect frame;
    double opacity;
    uint32_t right[PICTURE_COLORS], bottom[PICTURE_COLORS]; // colors along these edges
    double time; // since when it is shown
    struct { float deviation, density; int x, y, flags; double shown; } shadow;
};

struct resizing_window
{
    uint32_t wid;
    struct picture pictures[WINDOW_PICTURE_MAX]; // from the oldest, which is the highest, to the latest
    int picture_count;
    uint32_t request;
    struct spring x, y, w, h;
    CGRect to;
    CGRect frame;  // as shown
    CGRect bounds; // of the window itself
    bool is_changed;
    double change_time;
    double duration;
    double start;
    double done_time;
    CGSize result_size; // of the window, when its latest picture was asked for
    bool has_result;    // the latest picture shows what the application did
    double fade_start;
    double fade; // from 0 to 1, the pictures fade out above the window
    double held; // of the fade, waiting for the pictures below
    int order;   // from the highest to the lowest picture
};

static struct resizing_window resizing_windows[RESIZING_WINDOW_MAX];
static int resizing_window_count;
static uint32_t resizing_window_request;

struct window_cover
{
    uint32_t wid;
    struct picture picture;
    int order;
};

static struct window_cover window_covers[RESIZING_WINDOW_MAX];
static int window_cover_count;

// NOTE: released as soon as the transaction that hides them is committed.
static uint32_t unused_pictures[2 * RESIZING_WINDOW_MAX];
static int unused_picture_count;

//
// NOTE: the frame a window got when it was asked for another one. The layout asks for the same frame again and again,
// and nothing moves then.
//
static struct { uint32_t wid; CGRect to; CGRect bounds; } resize_results[RESIZING_WINDOW_MAX];

static bool frame_equals(CGRect a, CGRect b)
{
    return fabs(a.origin.x - b.origin.x) < 1.0 && fabs(a.size.width  - b.size.width)  < 1.0 &&
           fabs(a.origin.y - b.origin.y) < 1.0 && fabs(a.size.height - b.size.height) < 1.0;
}

static bool window_is_shown_in_place(uint32_t wid, CGRect bounds)
{
    CGAffineTransform transform;
    if (SLSGetWindowTransform(SLSMainConnectionID(), wid, &transform) != kCGErrorSuccess) return true;
    return CGAffineTransformEqualToTransform(transform, CGAffineTransformMakeTranslation(-bounds.origin.x, -bounds.origin.y));
}

// NOTE: the shadow of the picture gives way to the one of the window, or it would get darker where both are.
static void picture_set_shadow(struct picture *picture, double amount)
{
    if (picture->shadow.shown == amount) return;

    picture->shadow.shown = amount;
    SLSSetWindowShadowAndRimParameters(SLSMainConnectionID(), picture->wid, picture->shadow.deviation, picture->shadow.density * amount, picture->shadow.x, picture->shadow.y, picture->shadow.flags);
}

// NOTE: on the space of the window, so that it goes away with it. Nothing can be seen of it yet.
static void picture_order_in(uint32_t picture_wid, uint32_t wid)
{
    int cid = SLSMainConnectionID();
    SLSSetWindowAlpha(cid, picture_wid, 0.0f);
    SLSOrderWindow(cid, picture_wid, 1, wid);

    CFArrayRef spaces = SLSCopySpacesForWindows(cid, 0x7, (__bridge CFArrayRef) @[ @(wid) ]);
    if (!spaces) return;

    if (CFArrayGetCount(spaces) == 1) {
        uint64_t sid = [((__bridge NSArray *) spaces)[0] unsignedLongLongValue];
        SLSMoveWindowsToManagedSpace(cid, (__bridge CFArrayRef) @[ @(picture_wid) ], sid);
    }
    CFRelease(spaces);
}

static uint32_t image_color(CGImageRef image, double x, double y)
{
    static CGColorSpaceRef color_space;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ color_space = CGColorSpaceCreateDeviceRGB(); });

    uint32_t result = 0;
    CGImageRef part = CGImageCreateWithImageInRect(image, CGRectMake(floor(x * CGImageGetWidth(image)), floor(y * CGImageGetHeight(image)), 1, 1));
    CGContextRef context = CGBitmapContextCreate(&result, 1, 1, 8, sizeof(result), color_space, (CGBitmapInfo) kCGImageAlphaPremultipliedLast);
    if (part && context) CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), part);
    if (context) CGContextRelease(context);
    if (part) CGImageRelease(part);
    return result;
}

// NOTE: the window server calls every window opaque, so look at some points of the image.
static double image_opacity(CGImageRef image)
{
    static const double points[][2] = { { 0.5, 0.5 }, { 0.25, 0.25 }, { 0.75, 0.25 }, { 0.25, 0.75 }, { 0.75, 0.75 } };
    uint32_t alpha = 0xff;
    for (int i = 0; i < 5; ++i) alpha = MIN(alpha, image_color(image, points[i][0], points[i][1]) >> 24);
    return alpha / 255.0;
}

// NOTE: away from the title bar and the corners. The position is the one across the line, from 0 to 1.
static void image_colors(CGImageRef image, bool is_column, double position, uint32_t *colors)
{
    for (int i = 0; i < PICTURE_COLORS; ++i) {
        double along = 0.15 + 0.7 * i / (PICTURE_COLORS - 1);
        colors[i] = is_column ? image_color(image, position, along) : image_color(image, along, position);
    }
}

//
// NOTE: a browser has its new size some time before it draws the page for it. Until then, all of its new part has a color
// that has nothing to do with the page, which would flash up.
//
static bool image_has_empty_part(CGImageRef image, bool is_column, double size, double last_size, uint32_t *last_colors)
{
    if (size - last_size < 2.0 * PICTURE_EDGE) return false;

    uint32_t colors[PICTURE_COLORS];
    image_colors(image, is_column, 0.5 * (last_size + size) / size, colors);
    for (int i = 1; i < PICTURE_COLORS; ++i) {
        if (colors[i] != colors[0]) return false;
    }
    return memcmp(colors, last_colors, sizeof(colors)) != 0;
}

// NOTE: with the last picture of the window, there is none as long as the window has an empty part.
static struct picture picture_create(uint32_t wid, struct picture *last)
{
    struct picture result = {};
    int cid = SLSMainConnectionID();
    if (SLSGetWindowBounds(cid, wid, &result.frame) != kCGErrorSuccess) return result;

    // NOTE: with the part of the window that is off the display, and whatever shape it has at the moment (window_set_hidden).
    CFArrayRef images = SLSHWCaptureWindowList(cid, &wid, 1, (1 << 15) | (1 << 11) | (1 << 8));
    if (!images) return result;

    CGImageRef image = CFArrayGetCount(images) ? (CGImageRef) CFArrayGetValueAtIndex(images, 0) : NULL;
    if (image && last) {
        CGSize size = result.frame.size;
        if (image_has_empty_part(image, true,  size.width,  last->frame.size.width,  last->right) ||
            image_has_empty_part(image, false, size.height, last->frame.size.height, last->bottom)) image = NULL;
    }

    if (image) {
        CFTypeRef region;
        CGSNewRegionWithRect(&result.frame, &region);
        CFTypeRef empty_region = CGRegionCreateEmptyRegion();

        int level = 0;
        uint64_t window_tags = 0;
        uint64_t tags = 1ULL << 46;
        SLSGetWindowLevel(cid, wid, &level);
        SLSGetWindowTags(cid, wid, &window_tags, 64);
        SLSNewWindowWithOpaqueShapeAndContext(cid, 2, region, empty_region, 13, &tags, 0, 0, 64, &result.wid, NULL);
        CFRelease(region);
        CFRelease(empty_region);

        if (result.wid) {
            SLSGetWindowShadowAndRimParameters(cid, wid, &result.shadow.deviation, &result.shadow.density, &result.shadow.x, &result.shadow.y, &result.shadow.flags);
            if (window_tags & (1 << 3)) result.shadow.density = 0.0f;
            picture_set_shadow(&result, 1.0);
            SLSSetWindowOpacity(cid, result.wid, 0);
            SLSSetWindowResolution(cid, result.wid, 2.0);
            SLSSetWindowLevel(cid, result.wid, level);
            SLSSetWindowSubLevel(cid, result.wid, SLSGetWindowSubLevel(cid, wid));

            //
            // NOTE: the opacity of the window is part of the image. In the same color space it is just copied, which takes
            // a fourth of the time.
            //
            CGRect rect = { CGPointZero, result.frame.size };
            result.opacity = image_opacity(image);
            image_colors(image, true,  1.0 - PICTURE_EDGE / result.frame.size.width,  result.right);
            image_colors(image, false, 1.0 - PICTURE_EDGE / result.frame.size.height, result.bottom);
            SLSSetWindowColorSpace(cid, result.wid, CGImageGetColorSpace(image));
            CGContextRef context = SLWindowContextCreate(cid, result.wid, NULL);
            CGContextSetBlendMode(context, kCGBlendModeCopy);
            CGContextDrawImage(context, rect, image);
            CGContextFlush(context);
            CGContextRelease(context);
            picture_order_in(result.wid, wid);
        }
    }

    CFRelease(images);
    return result;
}

static int resizing_window_find(uint32_t wid)
{
    for (int i = 0; i < resizing_window_count; ++i) {
        if (resizing_windows[i].wid == wid) return i;
    }

    return -1;
}

static void picture_drop(CFTypeRef transaction, struct picture *picture)
{
    if (!picture->wid) return;

    SLSTransactionSetWindowAlpha(transaction, picture->wid, 0.0f);
    if (unused_picture_count < 2 * RESIZING_WINDOW_MAX) unused_pictures[unused_picture_count++] = picture->wid;
    picture->wid = 0;
}

//
// NOTE: a picture is shown through a mesh. Everything keeps its size and its place from the top left corner, the other
// corners stay in the corners of the frame, and a thin edge between them stays at the right and at the bottom. So a frame
// that is smaller than the picture cuts it. In a larger one, the last points before the edge fill what is missing, which
// is only the background in most windows. If it is larger in both directions, they are taken from before the corner, as
// that would show otherwise.
//
static void picture_mesh_lines(float *lines, float size, float shown_size, float corner)
{
    float values[PICTURE_LINES] = { 0.0f, corner, size - corner, size - PICTURE_EDGE, shown_size - corner, shown_size - PICTURE_EDGE, shown_size };

    for (int i = 0; i < PICTURE_LINES; ++i) {
        float value = fmaxf(fminf(values[i], shown_size), 0.0f);
        int at = i;
        for (; at > 0 && lines[at - 1] > value; --at) lines[at] = lines[at - 1];
        lines[at] = value;
    }
}

// NOTE: the place in the picture of one end of a part of the frame, which has the same source from one end to the other.
static float picture_mesh_source(float from, float to, bool is_end, float size, float shown_size, float edge)
{
    float center = 0.5f * (from + to);
    float value  = is_end ? to : from;
    if (center > shown_size - edge) return value - shown_size + size;
    if (center < size - edge)       return value;
    return size - edge - (is_end ? 0.5f : 1.0f);
}

static void picture_place(CFTypeRef transaction, struct picture *picture, CGRect frame, double alpha)
{
    float w = picture->frame.size.width;
    float h = picture->frame.size.height;
    float shown_w = fmaxf(frame.size.width, 1.0f);
    float shown_h = fmaxf(frame.size.height, 1.0f);
    float corner  = fminf(PICTURE_CORNER, 0.5f * fminf(fminf(w, h), fminf(shown_w, shown_h)));
    bool is_larger = shown_w > w && shown_h > h;

    float x[PICTURE_LINES], y[PICTURE_LINES];
    picture_mesh_lines(x, w, shown_w, corner);
    picture_mesh_lines(y, h, shown_h, corner);

    // NOTE: each part has four points of its own, so that parts beside each other can come from different places.
    struct mesh_point mesh[PICTURE_POINTS * PICTURE_POINTS];
    for (int i = 0; i < PICTURE_POINTS * PICTURE_POINTS; ++i) {
        int column = i % PICTURE_POINTS, row = i / PICTURE_POINTS;
        float x0 = x[column / 2], x1 = x[column / 2 + 1];
        float y0 = y[row / 2],    y1 = y[row / 2 + 1];
        bool is_corner_column = 0.5f * (x0 + x1) < corner || 0.5f * (x0 + x1) > shown_w - corner;
        bool is_corner_row    = 0.5f * (y0 + y1) < corner || 0.5f * (y0 + y1) > shown_h - corner;

        mesh[i] = (struct mesh_point) {
            .local_x  = picture_mesh_source(x0, x1, column % 2, w, shown_w, is_larger || is_corner_row    ? corner : fminf(PICTURE_EDGE, corner)),
            .local_y  = picture_mesh_source(y0, y1, row % 2,    h, shown_h, is_larger || is_corner_column ? corner : fminf(PICTURE_EDGE, corner)),
            .global_x = frame.origin.x + (column % 2 ? x1 : x0),
            .global_y = frame.origin.y + (row % 2    ? y1 : y0)
        };
    }

    SLSTransactionSetWindowWarp(transaction, picture->wid, PICTURE_POINTS, PICTURE_POINTS, mesh);
    SLSTransactionSetWindowAlpha(transaction, picture->wid, alpha);
}

// NOTE: call after the commit.
static void picture_release_unused(void)
{
    for (int i = 0; i < unused_picture_count; ++i) {
        SLSReleaseWindow(SLSMainConnectionID(), unused_pictures[i]);
    }
    unused_picture_count = 0;
}

//
// NOTE: a window is hidden by a shape with nothing in it, which a picture of the window does not have to follow. With a
// system alpha of 0, there would be nothing in the picture either.
//
static void window_set_hidden(CFTypeRef transaction, uint32_t wid, bool is_hidden)
{
    CFTypeRef region = is_hidden ? CGRegionCreateEmptyRegion() : NULL;
    SLSTransactionSetWindowGlobalClipShape(transaction, wid, region);
    if (region) CFRelease(region);
}

static void resizing_window_drop_pictures(CFTypeRef transaction, struct resizing_window *window, int count)
{
    for (int i = 0; i < count; ++i) picture_drop(transaction, &window->pictures[i]);
    window->picture_count -= count;
    memmove(window->pictures, window->pictures + count, window->picture_count * sizeof(struct picture));
}

static void resizing_window_finish(CFTypeRef transaction, int index)
{
    struct resizing_window *window = &resizing_windows[index];
    int result = window->wid % RESIZING_WINDOW_MAX;
    resize_results[result].wid    = window->wid;
    resize_results[result].to     = window->to;
    resize_results[result].bounds = window->bounds;

    window_set_hidden(transaction, window->wid, false);
    SLSTransactionSetWindowSystemAlpha(transaction, window->wid, 1.0f);
    resizing_window_drop_pictures(transaction, window, window->picture_count);
    resizing_windows[index] = resizing_windows[--resizing_window_count];
}

static void window_cover_remove(CFTypeRef transaction, int index)
{
    picture_drop(transaction, &window_covers[index].picture);
    window_covers[index] = window_covers[--window_cover_count];
}

static int window_cover_find(uint32_t wid)
{
    for (int i = 0; i < window_cover_count; ++i) {
        if (window_covers[i].wid == wid) return i;
    }

    return -1;
}

static bool frame_overlaps(CGRect a, CGRect b)
{
    CGRect overlap = CGRectIntersection(a, b);
    return !CGRectIsNull(overlap) && overlap.size.width > 1.0 && overlap.size.height > 1.0;
}

static bool resizing_window_is_above_picture(struct resizing_window *window)
{
    for (int i = 0; i < window_cover_count; ++i) {
        if (window_covers[i].order > window->order && frame_overlaps(window_covers[i].picture.frame, window->frame)) return true;
    }

    for (int i = 0; i < resizing_window_count; ++i) {
        if (resizing_windows[i].order > window->order && frame_overlaps(resizing_windows[i].frame, window->frame)) return true;
    }

    return false;
}

// NOTE: a cover stays as long as anything moves below it, and its window stays where it is.
static void window_cover_tick(CFTypeRef transaction)
{
    for (int i = window_cover_count - 1; i >= 0; --i) {
        bool is_needed = false;
        for (int j = 0; j < resizing_window_count; ++j) is_needed |= resizing_windows[j].order > window_covers[i].order;

        CGRect bounds;
        uint8_t is_ordered_in = 0;
        SLSWindowIsOrderedIn(SLSMainConnectionID(), window_covers[i].wid, &is_ordered_in);
        bool is_there = is_ordered_in && SLSGetWindowBounds(SLSMainConnectionID(), window_covers[i].wid, &bounds) == kCGErrorSuccess && CGRectEqualToRect(bounds, window_covers[i].picture.frame);
        if (!is_there || !is_needed) window_cover_remove(transaction, i);
    }
}

// NOTE: from front to back, without the windows of the Dock.
static int copy_windows_on_screen(uint32_t *list, int max_count)
{
    int count = 0;
    CFArrayRef windows = CGWindowListCreate(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
    if (!windows) return 0;

    for (CFIndex i = 0; i < CFArrayGetCount(windows) && count < max_count; ++i) {
        int cid = 0;
        uint32_t wid = (uint32_t)(uintptr_t) CFArrayGetValueAtIndex(windows, i);
        SLSGetWindowOwner(SLSMainConnectionID(), wid, &cid);
        if (cid != SLSMainConnectionID()) list[count++] = wid;
    }

    CFRelease(windows);
    return count;
}

static bool animator_is_active(void)
{
    return space_animation.is_running || moving_window_count || resizing_window_count || window_cover_count;
}

//
// NOTE: the windows that are above one that is going to move and in its way. The list is in the order of the display.
//
static int find_windows_to_cover(uint32_t *window_list, int window_count, struct window_resize *list, uint32_t *moving_list, int count, uint32_t *result, int max_count)
{
    int cid = SLSMainConnectionID();
    int result_count = 0;
    CGRect path[count + max_count];
    int path_level[count + max_count];
    int path_count = 0;

    for (int i = window_count - 1; i >= 0; --i) {
        int level = 0;
        CGRect bounds;
        SLSGetWindowLevel(cid, window_list[i], &level);
        if (SLSGetWindowBounds(cid, window_list[i], &bounds) != kCGErrorSuccess) continue;

        int index = -1;
        for (int j = 0; j < count; ++j) {
            bool is_moving = moving_list[j] || resizing_window_find(list[j].wid) != -1;
            if (is_moving && list[j].wid == window_list[i]) index = j;
        }

        if (index != -1) {
            int moving = resizing_window_find(window_list[i]);
            CGRect from = moving == -1 ? bounds : resizing_windows[moving].frame;
            path[path_count] = CGRectUnion(from, CGRectMake(list[index].x, list[index].y, list[index].w, list[index].h));
            path_level[path_count++] = level;
            continue;
        }

        if (resizing_window_find(window_list[i]) != -1 || window_cover_find(window_list[i]) != -1) continue;

        for (int j = 0; j < path_count && result_count < max_count; ++j) {
            if (path_level[j] != level || !CGRectIntersectsRect(path[j], bounds)) continue;
            result[result_count++] = window_list[i];
            path[path_count]         = bounds;
            path_level[path_count++] = level;
            break;
        }
    }

    return result_count;
}

static bool resizing_window_is_done(struct resizing_window *window, double time)
{
    if (frame_equals(window->bounds, window->to)) return true;
    if (window->is_changed && time - window->change_time >= RESIZING_WINDOW_STABLE) return true;
    return time - window->start >= window->duration + RESIZING_WINDOW_WAIT;
}

//
// NOTE: the alpha of something with this opacity, so that it and the same thing above it with the other alpha let through
// as much as one alone: (1 - opacity * below) * (1 - opacity * above) = 1 - opacity. What is opaque is there at once.
//
static double alpha_below(double opacity, double above)
{
    if (opacity >= 1.0)  return 1.0;
    if (opacity <= 0.01) return 1.0 - above;
    return (1.0 - (1.0 - opacity) / (1.0 - opacity * above)) / opacity;
}

static void resizing_window_add_result(uint32_t wid, uint32_t request, struct picture picture)
{
    pthread_mutex_lock(&animator.lock);
    int index = resizing_window_find(wid);
    if (index == -1 || resizing_windows[index].request != request) {
        if (picture.wid) SLSReleaseWindow(SLSMainConnectionID(), picture.wid);
        pthread_mutex_unlock(&animator.lock);
        return;
    }

    struct resizing_window *window = &resizing_windows[index];
    window->has_result = true;

    if (picture.wid) {
        CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
        if (window->picture_count == WINDOW_PICTURE_MAX) resizing_window_drop_pictures(transaction, window, 1);
        picture.time = CACurrentMediaTime();
        picture_place(transaction, &picture, window->frame, alpha_below(picture.opacity, 1.0));
        SLSTransactionOrderWindowGroup(transaction, picture.wid, -1, window->pictures[window->picture_count - 1].wid);
        window->pictures[window->picture_count++] = picture;
        SLSTransactionCommit(transaction, 1);
        CFRelease(transaction);
        picture_release_unused();
    }
    pthread_mutex_unlock(&animator.lock);
}

//
// NOTE: at the deadline, the window takes the place of the picture there is.
//
static void resizing_window_take_result(uint32_t wid, uint32_t request, struct picture last, double deadline)
{
    @autoreleasepool {
        struct picture picture = picture_create(wid, &last);
        if (picture.wid || CACurrentMediaTime() + RESIZING_WINDOW_RETRY >= deadline) {
            resizing_window_add_result(wid, request, picture);
            return;
        }
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, RESIZING_WINDOW_RETRY * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        resizing_window_take_result(wid, request, last, deadline);
    });
}

//
// NOTE: taking the picture must not hold up what is moving. An answer to anything but the last request is thrown away. A
// window that still has, or has again, the size of its latest picture looks like it already.
//
static void resizing_window_request_result(struct resizing_window *window)
{
    window->result_size = window->bounds.size;
    if (CGSizeEqualToSize(window->pictures[window->picture_count - 1].frame.size, window->result_size)) {
        window->request    = 0;
        window->has_result = true;
        return;
    }

    uint32_t wid     = window->wid;
    uint32_t request = ++resizing_window_request;

    window->request    = request;
    window->has_result = false;

    struct picture last = window->pictures[window->picture_count - 1];
    double deadline = window->start + window->duration * (1.0 - RESIZING_WINDOW_FADE);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{ resizing_window_take_result(wid, request, last, deadline); });
}

// NOTE: from 0 to 1, the picture above it fades out.
static double resizing_window_blend(struct resizing_window *window, int index, double time)
{
    if (index >= window->picture_count) return 0.0;
    return fmax(fmin((time - window->pictures[index].time) / (window->duration * RESIZING_WINDOW_BLEND), 1.0), 0.0);
}

// NOTE: the size is enough for a picture, the application often gets to the position later.
static bool resizing_window_has_result_size(struct resizing_window *window, double time)
{
    if (window->done_time) return true;
    if (window->is_changed && time - window->change_time >= RESIZING_WINDOW_SETTLE) return true;
    return fabs(window->bounds.size.width - window->to.size.width) < 1.0 && fabs(window->bounds.size.height - window->to.size.height) < 1.0;
}

static void resizing_window_tick(CFTypeRef transaction, double time)
{
    int cid = SLSMainConnectionID();

    for (int i = resizing_window_count - 1; i >= 0; --i) {
        struct resizing_window *window = &resizing_windows[i];
        if (!window->start) window->start = CACurrentMediaTime();

        CGRect bounds;
        uint8_t is_ordered_in = 0;
        SLSWindowIsOrderedIn(cid, window->wid, &is_ordered_in);
        if (!is_ordered_in || SLSGetWindowBounds(cid, window->wid, &bounds) != kCGErrorSuccess) {
            resizing_window_finish(transaction, i);
            continue;
        }

        if (!CGRectEqualToRect(bounds, window->bounds)) {
            window->bounds      = bounds;
            window->is_changed  = true;
            window->change_time = time;
        }

        double t = time - window->start;
        spring_advance(&window->x, t, window->duration);
        spring_advance(&window->y, t, window->duration);
        spring_advance(&window->w, t, window->duration);
        spring_advance(&window->h, t, window->duration);

        if (!window->done_time && resizing_window_is_done(window, time)) window->done_time = time;
        if (!window->fade_start && !CGSizeEqualToSize(bounds.size, window->result_size) && resizing_window_has_result_size(window, time)) {
            resizing_window_request_result(window);
        }

        bool is_result_shown = window->done_time && window->has_result && resizing_window_blend(window, window->picture_count - 1, time) >= 1.0;
        if (!window->fade_start && t >= window->duration * (1.0 - RESIZING_WINDOW_FADE) && is_result_shown) {
            window->fade_start = time;
            window_set_hidden(transaction, window->wid, false);
        }

        double progress = window->fade_start ? (time - window->fade_start) / (window->duration * RESIZING_WINDOW_FADE) : 0.0;
        if (resizing_window_is_above_picture(window)) window->held = progress - window->fade;

        window->fade = fmin(progress - window->held, 1.0);
        if (window->fade >= 1.0 && t >= window->duration) {
            resizing_window_finish(transaction, i);
            continue;
        }

        double settled = window->done_time ? fmin((time - window->done_time) / (window->duration * RESIZING_WINDOW_ADJUST), 1.0) : 0.0;
        settled = settled * settled * (3.0 - 2.0 * settled);
        window->frame = CGRectMake(window->x.x + settled * (bounds.origin.x    - window->to.origin.x),
                                   window->y.x + settled * (bounds.origin.y    - window->to.origin.y),
                                   window->w.x + settled * (bounds.size.width  - window->to.size.width),
                                   window->h.x + settled * (bounds.size.height - window->to.size.height));
        while (resizing_window_blend(window, 1, time) >= 1.0) resizing_window_drop_pictures(transaction, window, 1);

        double opacity = window->pictures[window->picture_count - 1].opacity;
        if (window->fade_start) SLSTransactionSetWindowSystemAlpha(transaction, window->wid, alpha_below(opacity, 1.0 - window->fade));
        for (int j = 0; j < window->picture_count; ++j) {
            struct picture *picture = &window->pictures[j];
            double alpha = alpha_below(picture->opacity, 1.0 - resizing_window_blend(window, j, time)) * (1.0 - resizing_window_blend(window, j + 1, time));
            picture_place(transaction, picture, window->frame, alpha * (1.0 - window->fade));
        }
    }

    window_cover_tick(transaction);

    // NOTE: the shadow of the window can not be seen either as long as there is a picture between them.
    for (int i = 0; i < resizing_window_count; ++i) {
        struct resizing_window *window = &resizing_windows[i];
        for (int j = 0; j < window->picture_count - 1; ++j) {
            picture_set_shadow(&window->pictures[j], 1.0 - alpha_below(window->pictures[j + 1].opacity, 1.0 - resizing_window_blend(window, j + 1, time)));
        }

        struct picture *last = &window->pictures[window->picture_count - 1];
        if (window->fade_start) picture_set_shadow(last, resizing_window_is_above_picture(window) ? 1.0 : 1.0 - alpha_below(last->opacity, 1.0 - window->fade));
    }
}

static bool resizing_window_goes_to(uint32_t wid, float x, float y)
{
    int index = resizing_window_find(wid);
    return index != -1 && fabs(resizing_windows[index].to.origin.x - x) < 1.0 && fabs(resizing_windows[index].to.origin.y - y) < 1.0;
}

static void resizing_window_stop(CFTypeRef transaction, uint32_t wid)
{
    int index = resizing_window_find(wid);
    if (index == -1) return;

    SLSGetWindowBounds(SLSMainConnectionID(), wid, &resizing_windows[index].bounds);
    resizing_window_finish(transaction, index);
}

static bool resizing_window_needs_picture(struct window_resize *resize)
{
    CGRect to = CGRectMake(resize->x, resize->y, resize->w, resize->h);

    // NOTE: the picture of a window that already gave way to the window does not look like it anymore.
    int index = resizing_window_find(resize->wid);
    if (index != -1) return resizing_windows[index].fade > 0.5 && !frame_equals(resizing_windows[index].to, to);

    CGRect bounds;
    uint8_t is_ordered_in = 0;
    SLSWindowIsOrderedIn(SLSMainConnectionID(), resize->wid, &is_ordered_in);
    if (!is_ordered_in || SLSGetWindowBounds(SLSMainConnectionID(), resize->wid, &bounds) != kCGErrorSuccess) return false;
    if (frame_equals(bounds, to)) return false;

    int result = resize->wid % RESIZING_WINDOW_MAX;
    if (resize_results[result].wid == resize->wid && frame_equals(resize_results[result].to, to) && frame_equals(resize_results[result].bounds, bounds)) return false;

    // NOTE: a window that is shown as picture-in-picture (do_window_scale) stays that way.
    return window_is_shown_in_place(resize->wid, bounds);
}

static void resizing_window_start(CFTypeRef transaction, struct window_resize *resize, struct picture picture, double duration)
{
    CGRect to = CGRectMake(resize->x, resize->y, resize->w, resize->h);
    int index = resizing_window_find(resize->wid);
    struct resizing_window *window;

    if (index != -1) {
        window = &resizing_windows[index];
        if (frame_equals(window->to, to)) {
            picture_drop(transaction, &picture);
            return;
        }

        if (picture.wid) {
            resizing_window_drop_pictures(transaction, window, window->picture_count);
            window->pictures[window->picture_count++] = picture;
        } else {
            picture_set_shadow(&window->pictures[window->picture_count - 1], 1.0);
        }
    } else if (picture.wid) {
        window  = &resizing_windows[resizing_window_count++];
        *window = (struct resizing_window) { .wid = resize->wid, .pictures = { picture }, .picture_count = 1, .frame = picture.frame };
    } else {
        return;
    }

    int cover = window_cover_find(window->wid);
    if (cover != -1) window_cover_remove(transaction, cover);
    window_set_hidden(transaction, window->wid, true);
    SLSTransactionSetWindowSystemAlpha(transaction, window->wid, 1.0f);

    window->to          = to;
    window->is_changed  = false;
    window->change_time = 0;
    window->duration    = duration;
    window->start       = 0;
    window->request     = 0;
    window->done_time   = 0;
    window->result_size = CGSizeZero;
    window->has_result  = false;
    window->fade_start  = 0;
    window->fade        = 0;
    window->held        = 0;
    SLSGetWindowBounds(SLSMainConnectionID(), window->wid, &window->bounds);

    spring_start(&window->x, window->frame.origin.x,    to.origin.x);
    spring_start(&window->y, window->frame.origin.y,    to.origin.y);
    spring_start(&window->w, window->frame.size.width,  to.size.width);
    spring_start(&window->h, window->frame.size.height, to.size.height);

    // NOTE: those that are on their way in or out go on with that at the next frame.
    if (picture.wid) picture_place(transaction, &window->pictures[0], window->frame, 1.0);
}

//
// NOTE: returns once the windows are covered, so that the daemon can change them. Taking the pictures is slow, and must
// not hold up what is moving.
//
static void resizing_window_list_start(struct window_resize *list, int count, double duration)
{
    if (!animator.has_thread || duration <= 0.0) return;

    uint32_t windows[RESIZING_WINDOW_MAX];
    int window_count = copy_windows_on_screen(windows, RESIZING_WINDOW_MAX);

    // NOTE: the windows of the list, and then those to cover.
    uint32_t wids[count + WINDOW_COVER_MAX];
    struct picture pictures[count + WINDOW_COVER_MAX];
    memset(wids, 0, sizeof(wids));
    memset(pictures, 0, sizeof(pictures));

    pthread_mutex_lock(&animator.lock);
    int space = RESIZING_WINDOW_MAX - resizing_window_count;
    bool is_moving = false;
    for (int i = 0; i < count; ++i) {
        int index = moving_window_find(list[i].wid);
        if (index != -1) moving_window_remove(index);
        if (space > 0 && resizing_window_needs_picture(&list[i])) {
            wids[i] = list[i].wid;
            --space;
        }
        if (wids[i] || resizing_window_find(list[i].wid) != -1) is_moving = true;
    }
    int cover_count = is_moving ? find_windows_to_cover(windows, window_count, list, wids, count, wids + count, MIN(WINDOW_COVER_MAX, RESIZING_WINDOW_MAX - window_cover_count)) : 0;
    pthread_mutex_unlock(&animator.lock);
    if (!is_moving) return;

    uint32_t *wid = wids;
    struct picture *result = pictures;
    dispatch_apply(count + cover_count, dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^(size_t i) {
        @autoreleasepool { if (wid[i]) result[i] = picture_create(wid[i], NULL); }
    });

    pthread_mutex_lock(&animator.lock);
    CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
    for (int i = 0; i < count; ++i) {
        resizing_window_start(transaction, &list[i], pictures[i], duration);
    }
    for (int i = count; i < count + cover_count; ++i) {
        if (!pictures[i].wid) continue;
        window_covers[window_cover_count++] = (struct window_cover) { .wid = wids[i], .picture = pictures[i] };
        picture_place(transaction, &pictures[i], pictures[i].frame, 1.0);
    }

    // NOTE: each one goes on top.
    for (int i = window_count - 1; i >= 0; --i) {
        int moving = resizing_window_find(windows[i]);
        int cover  = window_cover_find(windows[i]);
        if (moving != -1) resizing_windows[moving].order = i;
        if (cover  != -1) window_covers[cover].order     = i;
        for (int j = moving != -1 ? resizing_windows[moving].picture_count - 1 : -1; j >= 0; --j) {
            SLSTransactionOrderWindowGroup(transaction, resizing_windows[moving].pictures[j].wid, 1, 0);
        }
        if (cover != -1) SLSTransactionOrderWindowGroup(transaction, window_covers[cover].picture.wid, 1, 0);
    }
    SLSTransactionCommit(transaction, 1);
    CFRelease(transaction);
    picture_release_unused();

    if (animator_is_active()) {
        uint32_t did = 0, did_count = 0;
        CGGetDisplaysWithPoint(CGPointMake(list[0].x + 0.5 * list[0].w, list[0].y + 0.5 * list[0].h), 1, &did, &did_count);
        animator_wake(did_count ? did : CGMainDisplayID());
    }
    pthread_mutex_unlock(&animator.lock);
}

static void animator_tick(double time)
{
    @autoreleasepool {
        pthread_mutex_lock(&animator.lock);
        if (animator_is_active()) {
            CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
            if (space_animation.is_running) space_animation_tick(transaction, time);
            moving_window_tick(transaction, time);
            resizing_window_tick(transaction, time);
            SLSTransactionCommit(transaction, unused_picture_count ? 1 : 0);
            CFRelease(transaction);
            picture_release_unused();
        }
        animator.last_tick = CACurrentMediaTime();
        bool is_active = animator_is_active();
        pthread_mutex_unlock(&animator.lock);

        if (!is_active) CFRunLoopStop(CFRunLoopGetCurrent());
    }
}

@interface YabaiPlusDisplayLinkTarget : NSObject
@end

@implementation YabaiPlusDisplayLinkTarget
- (void)tick:(CADisplayLink *)link
{
    animator_tick(link.targetTimestamp);
}
@end

//
// NOTE: AppKit has the public way to get a link for a certain display, but the Dock does not load AppKit.
// Without that display, or if QuartzCore changes, follow the main display.
//

static CADisplayLink *animator_create_link(uint32_t did, id target)
{
    CADisplayLink *link = nil;
    Class display_class = objc_getClass("CADisplay");
    SEL link_selector = @selector(displayLinkWithDisplay:target:selector:);

    if ([display_class respondsToSelector:@selector(displays)] && [CADisplayLink respondsToSelector:link_selector]) {
        for (id display in ((NSArray *(*)(id, SEL)) objc_msgSend)(display_class, @selector(displays))) {
            if (![display respondsToSelector:@selector(displayId)]) break;
            if (((uint32_t (*)(id, SEL)) objc_msgSend)(display, @selector(displayId)) != did) continue;

            link = ((id (*)(id, SEL, id, id, SEL)) objc_msgSend)([CADisplayLink class], link_selector, display, target, @selector(tick:));
            break;
        }
    }

    if (!link && [CADisplayLink respondsToSelector:@selector(displayLinkWithTarget:selector:)]) {
        link = ((id (*)(id, SEL, id, SEL)) objc_msgSend)([CADisplayLink class], @selector(displayLinkWithTarget:selector:), target, @selector(tick:));
    }

    [link addToRunLoop:[NSRunLoop currentRunLoop] forMode:NSDefaultRunLoopMode];
    return [link retain];
}

static void *animator_thread_proc(void *unused)
{
    pthread_setname_np("yabai-plus animator");
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);

    CADisplayLink *link = nil;
    uint32_t link_did = 0;
    id target = [[YabaiPlusDisplayLinkTarget alloc] init];

    for (;;) {
        @autoreleasepool {
            pthread_mutex_lock(&animator.lock);
            bool is_idle = !animator_is_active();
            uint32_t did = animator.did;
            pthread_mutex_unlock(&animator.lock);

            if (link && (is_idle || link_did != did)) {
                [link invalidate];
                [link release];
                link = nil;
            }

            if (is_idle) {
                pthread_mutex_lock(&animator.lock);
                while (!animator_is_active()) pthread_cond_wait(&animator.wake, &animator.lock);
                pthread_mutex_unlock(&animator.lock);
                continue;
            }

            if (!link) {
                link = animator_create_link(did, target);
                link_did = did;
            }

            //
            // NOTE: a display that sleeps or is unplugged has no frames. Go on without it, or the animation would never
            // end and leave windows and spaces halfway.
            //
            bool has_source = CFRunLoopRunInMode(kCFRunLoopDefaultMode, ANIMATOR_MAX_DELAY, false) != kCFRunLoopRunFinished;
            if (!has_source) usleep(NSEC_PER_SEC / 120 / 1000);

            pthread_mutex_lock(&animator.lock);
            double now = CACurrentMediaTime();
            bool is_late = !has_source || now - animator.last_tick >= ANIMATOR_MAX_DELAY;
            pthread_mutex_unlock(&animator.lock);
            if (is_late) animator_tick(now);
        }
    }

    return NULL;
}

//
// NOTE: windows that a previous Dock gave a transform (do_window_scale) lost it with that Dock, see above.
//
static void restore_window_transforms(void)
{
    int cid = SLSMainConnectionID();
    CFArrayRef windows = CGWindowListCreate(kCGWindowListOptionAll, kCGNullWindowID);
    if (!windows) return;

    for (CFIndex i = 0; i < CFArrayGetCount(windows); ++i) {
        uint32_t wid = (uint32_t)(uintptr_t) CFArrayGetValueAtIndex(windows, i);

        CGRect bounds;
        CGAffineTransform transform;
        if (SLSGetWindowBounds(cid, wid, &bounds) != kCGErrorSuccess || CGPointEqualToPoint(bounds.origin, CGPointZero)) continue;
        if (SLSGetWindowTransform(cid, wid, &transform) != kCGErrorSuccess || !CGAffineTransformIsIdentity(transform)) continue;

        SLSSetWindowTransform(cid, wid, CGAffineTransformMakeTranslation(-bounds.origin.x, -bounds.origin.y));
    }
    CFRelease(windows);
}

static void animator_begin(void)
{
    restore_window_transforms();

    pthread_t thread;
    animator.has_thread = pthread_create(&thread, NULL, &animator_thread_proc, NULL) == 0;
    if (animator.has_thread) pthread_detach(thread);
}
