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
// NOTE: slides to another space by moving the spaces themselves. Everything on them moves along: windows with their
// shadows, and the wallpaper. The spaces lie next to each other on a strip, and the display scrolls over it. A slide
// that starts during another one goes on from where the strip is, at the speed it has, and all spaces stay shown until
// it stops, so that no part of the display is left empty. The transform maps from the display to the space, so its
// translation is negated; the Dock always passes 4 for the options.
//
// A window that is on both spaces has to stay in place, so it is also added to a space of our own that does not move.
//
#define SPACE_SLIDE_MAX         16
#define SPACE_SLIDE_MAX_WINDOWS 64

struct space_slide
{
    bool is_running;
    uint32_t did;
    int count;
    uint64_t sid[SPACE_SLIDE_MAX];
    double offset[SPACE_SLIDE_MAX];
    int window_count;
    uint32_t window[SPACE_SLIDE_MAX_WINDOWS];
    uint64_t still_sid;
    uint64_t dst_sid;
    struct spring x;
    double duration;
    double start;
};

static struct space_slide space_slide;

static void space_slide_transform(CFTypeRef transaction, uint64_t sid, double x)
{
    SLSTransactionSetSpaceTransform(transaction, sid, 4, CGAffineTransformMakeTranslation(-x, 0));
}

static void space_slide_place(CFTypeRef transaction)
{
    double x = round(space_slide.x.x);
    for (int i = 0; i < space_slide.count; ++i) {
        space_slide_transform(transaction, space_slide.sid[i], space_slide.offset[i] - x);
    }
}

static void space_slide_remove(CFTypeRef transaction, int index)
{
    SLSTransactionHideSpace(transaction, space_slide.sid[index]);
    space_slide_transform(transaction, space_slide.sid[index], 0);
    --space_slide.count;
    space_slide.sid[index]    = space_slide.sid[space_slide.count];
    space_slide.offset[index] = space_slide.offset[space_slide.count];
}

static void space_slide_finish(CFTypeRef transaction)
{
    for (int i = space_slide.count - 1; i >= 0; --i) {
        if (space_slide.sid[i] != space_slide.dst_sid) space_slide_remove(transaction, i);
    }
    space_slide_transform(transaction, space_slide.dst_sid, 0);

    for (int i = 0; i < space_slide.window_count; ++i) {
        SLSTransactionRemoveWindowFromSpace(transaction, space_slide.window[i], space_slide.still_sid);
    }
    if (space_slide.window_count) SLSTransactionHideSpace(transaction, space_slide.still_sid);

    space_slide.window_count = 0;
    space_slide.count        = 0;
    space_slide.x.velocity   = 0;
    space_slide.is_running   = false;
}

static int space_slide_find(uint64_t sid)
{
    for (int i = 0; i < space_slide.count; ++i) {
        if (space_slide.sid[i] == sid) return i;
    }

    return -1;
}

static int space_slide_add(uint64_t sid, double offset)
{
    space_slide.sid[space_slide.count]    = sid;
    space_slide.offset[space_slide.count] = offset;
    return space_slide.count++;
}

static NSArray *space_slide_copy_windows(uint64_t sid)
{
    uint64_t set_tags = 0;
    uint64_t clear_tags = 0;
    return (__bridge NSArray *) SLSCopyWindowsWithOptionsAndTags(SLSMainConnectionID(), 0, (__bridge CFArrayRef) @[ @(sid) ], 0x7, &set_tags, &clear_tags);
}

static void space_slide_hold_shared_windows(CFTypeRef transaction, uint64_t src_sid, uint64_t dst_sid)
{
    NSArray *src_windows = space_slide_copy_windows(src_sid);
    NSArray *dst_windows = space_slide_copy_windows(dst_sid);
    NSSet *src_set = [NSSet setWithArray:src_windows ? src_windows : @[]];

    for (NSNumber *window in dst_windows) {
        if (![src_set containsObject:window]) continue;
        if (space_slide.window_count == SPACE_SLIDE_MAX_WINDOWS) break;

        uint32_t wid = [window unsignedIntValue];
        bool is_held = false;
        for (int i = 0; i < space_slide.window_count; ++i) {
            if (space_slide.window[i] == wid) is_held = true;
        }
        if (is_held) continue;

        if (!space_slide.still_sid) space_slide.still_sid = SLSSpaceCreate(SLSMainConnectionID(), 1, NULL);
        if (!space_slide.still_sid) break;

        if (!space_slide.window_count) {
            SLSTransactionSetSpaceAbsoluteLevel(transaction, space_slide.still_sid, 1);
            SLSTransactionShowSpace(transaction, space_slide.still_sid);
        }
        SLSTransactionAddWindowToSpace(transaction, wid, space_slide.still_sid);
        space_slide.window[space_slide.window_count++] = wid;
    }

    [src_windows release];
    [dst_windows release];
}

static void space_slide_tick(CFTypeRef transaction, double time)
{
    //
    // NOTE: changing the current space keeps the window server busy for a few frames. Ask it something and wait for
    // the answer before the clock starts, so that these frames are not skipped.
    //
    if (!space_slide.start) {
        uint64_t set_tags = 0, clear_tags = 0;
        CFArrayRef windows = SLSCopyWindowsWithOptionsAndTags(SLSMainConnectionID(), 0, (__bridge CFArrayRef) @[ @(space_slide.dst_sid) ], 0x2, &set_tags, &clear_tags);
        if (windows) CFRelease(windows);
        space_slide.start = CACurrentMediaTime();
    }

    double t = time - space_slide.start;
    spring_advance(&space_slide.x, t, space_slide.duration);

    if (t < space_slide.duration) {
        space_slide_place(transaction);
    } else {
        space_slide_finish(transaction);
    }
}

static void space_slide_stop(void)
{
    pthread_mutex_lock(&animator.lock);
    if (space_slide.is_running) {
        CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
        space_slide_finish(transaction);
        SLSTransactionCommit(transaction, 0);
        CFRelease(transaction);
    }
    pthread_mutex_unlock(&animator.lock);
}

static int space_slide_direction(uint64_t src_sid, uint64_t dst_sid)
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

static void space_slide_to(CFStringRef display_uuid, uint64_t src_sid, uint64_t dst_sid, double duration)
{
    CFUUIDRef uuid = CFUUIDCreateFromString(NULL, display_uuid);
    uint32_t did = uuid ? CGDisplayGetDisplayIDFromUUID(uuid) : 0;
    if (uuid) CFRelease(uuid);
    if (!did) did = CGMainDisplayID();
    double width = CGDisplayBounds(did).size.width;

    pthread_mutex_lock(&animator.lock);
    CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());

    if (space_slide.is_running && (space_slide.did != did || space_slide.dst_sid != src_sid || space_slide.count == SPACE_SLIDE_MAX)) {
        space_slide_finish(transaction);
    }

    int src = space_slide_find(src_sid);
    if (src == -1) {
        space_slide.x.x = 0;
        src = space_slide_add(src_sid, 0);
    }

    int dst = space_slide_find(dst_sid);
    if (dst == -1) {
        double offset = space_slide.offset[src] + width * space_slide_direction(src_sid, dst_sid);
        for (int i = space_slide.count - 1; i >= 0; --i) {
            if (space_slide.offset[i] == offset) space_slide_remove(transaction, i);
        }
        dst = space_slide_add(dst_sid, offset);
    }

    space_slide.is_running = true;
    space_slide.did        = did;
    space_slide.dst_sid    = dst_sid;
    space_slide.duration   = duration;
    space_slide.start      = 0;
    spring_start(&space_slide.x, space_slide.x.x, space_slide.offset[dst]);

    @autoreleasepool { space_slide_hold_shared_windows(transaction, src_sid, dst_sid); }
    space_slide_place(transaction);
    SLSTransactionShowSpace(transaction, dst_sid);
    SLSTransactionCommit(transaction, 0);
    CFRelease(transaction);
    SLSManagedDisplaySetCurrentSpace(SLSMainConnectionID(), display_uuid, dst_sid);

    animator_wake(did);
    pthread_mutex_unlock(&animator.lock);
}

//
// NOTE: windows of the scroll and accordion layouts. A window goes to (x.to, y.to) and is then placed at (end_x, end_y),
// which only differs for a column that is parked once it is out of view.
//

#define WINDOW_SLIDE_MAX 256

struct window_slide
{
    uint32_t wid;
    struct spring x;
    struct spring y;
    float end_x;
    float end_y;
    double duration;
    double start;
};

static struct window_slide window_slides[WINDOW_SLIDE_MAX];
static int window_slide_count;

static int window_slide_find(uint32_t wid)
{
    for (int i = 0; i < window_slide_count; ++i) {
        if (window_slides[i].wid == wid) return i;
    }

    return -1;
}

static void window_slide_remove(int index)
{
    window_slides[index] = window_slides[--window_slide_count];
}

static void window_slide_place(CFTypeRef transaction, uint32_t wid, double x, double y)
{
    SLSTransactionMoveWindowWithGroup(transaction, wid, CGPointMake(round(x), round(y)));
}

static void window_slide_tick(CFTypeRef transaction, double time)
{
    for (int i = window_slide_count - 1; i >= 0; --i) {
        struct window_slide *slide = &window_slides[i];
        if (!slide->start) slide->start = CACurrentMediaTime();

        double t = time - slide->start;
        if (t < slide->duration) {
            spring_advance(&slide->x, t, slide->duration);
            spring_advance(&slide->y, t, slide->duration);
            window_slide_place(transaction, slide->wid, slide->x.x, slide->y.x);
        } else {
            window_slide_place(transaction, slide->wid, slide->end_x, slide->end_y);
            window_slide_remove(i);
        }
    }
}

static void window_slide_stop(uint32_t wid)
{
    pthread_mutex_lock(&animator.lock);
    int index = window_slide_find(wid);
    if (index != -1) window_slide_remove(index);
    pthread_mutex_unlock(&animator.lock);
}

static void window_slide_list_to(uint32_t did, double duration, struct sa_window_slide *list, int count)
{
    pthread_mutex_lock(&animator.lock);
    CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());

    for (int i = 0; i < count; ++i) {
        struct sa_window_slide *target = &list[i];
        int index = window_slide_find(target->wid);

        bool is_jump = target->is_jump || duration <= 0.0 || !animator.has_thread || (index == -1 && window_slide_count == WINDOW_SLIDE_MAX);
        if (is_jump) {
            if (index != -1) window_slide_remove(index);
            window_slide_place(transaction, target->wid, target->end_x, target->end_y);
            continue;
        }

        struct window_slide *slide;
        if (index == -1) {
            slide = &window_slides[window_slide_count++];
            *slide = (struct window_slide) { .wid = target->wid, .x.x = target->from_x, .y.x = target->from_y };
        } else {
            // NOTE: the layout is applied again for many reasons, a window that is on its way there is left alone.
            slide = &window_slides[index];
            if (slide->x.to == target->to_x && slide->y.to == target->to_y && slide->end_x == target->end_x && slide->end_y == target->end_y) continue;
        }

        spring_start(&slide->x, slide->x.x, target->to_x);
        spring_start(&slide->y, slide->y.x, target->to_y);
        slide->end_x    = target->end_x;
        slide->end_y    = target->end_y;
        slide->duration = duration;
        slide->start    = 0;
        window_slide_place(transaction, slide->wid, slide->x.x, slide->y.x);
    }

    SLSTransactionCommit(transaction, 0);
    CFRelease(transaction);
    if (window_slide_count) animator_wake(did);
    pthread_mutex_unlock(&animator.lock);
}

static bool animator_is_active(void)
{
    return space_slide.is_running || window_slide_count;
}

static void animator_tick(double time)
{
    @autoreleasepool {
        pthread_mutex_lock(&animator.lock);
        if (animator_is_active()) {
            CFTypeRef transaction = SLSTransactionCreate(SLSMainConnectionID());
            if (space_slide.is_running) space_slide_tick(transaction, time);
            window_slide_tick(transaction, time);
            SLSTransactionCommit(transaction, 0);
            CFRelease(transaction);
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

static void animator_begin(void)
{
    pthread_t thread;
    animator.has_thread = pthread_create(&thread, NULL, &animator_thread_proc, NULL) == 0;
    if (animator.has_thread) pthread_detach(thread);
}
