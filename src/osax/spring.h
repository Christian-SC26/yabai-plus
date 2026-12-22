#ifndef SPRING_H
#define SPRING_H

#include <math.h>

//
// NOTE: a critically damped spring starts softly and does not overshoot from rest. It can be given another target at
// any moment and goes on at the speed it has. The decay is chosen so that nothing visible is left of the distance
// after the duration, at which point it stops at the target.
//

#define SPRING_DECAY 10.0

struct spring
{
    double from;
    double to;
    double start_velocity;
    double x;
    double velocity;
};

static inline void spring_start(struct spring *spring, double from, double to)
{
    spring->from           = from;
    spring->to             = to;
    spring->start_velocity = spring->velocity;
    spring->x              = from;
}

//
// NOTE: something that fingers moved goes on at this many times its average speed, so the duration has to be this many
// times the distance divided by the speed of the fingers. At half of the decay it only gets slower from there.
//

#define SPRING_ROLL_SPEED 5.0f

static inline void spring_roll(struct spring *spring, double from, double to, double duration)
{
    spring->velocity = SPRING_ROLL_SPEED * (to - from) / duration;
    spring_start(spring, from, to);
}

static inline void spring_advance(struct spring *spring, double t, double duration)
{
    if (t >= duration) {
        spring->x        = spring->to;
        spring->velocity = 0;
        return;
    }

    if (t < 0) t = 0;

    double w = SPRING_DECAY / duration;
    double d = spring->from - spring->to;
    double c = spring->start_velocity + w * d;
    double e = exp(-w * t);

    spring->x        = spring->to + (d + c * t) * e;
    spring->velocity = (c - w * (d + c * t)) * e;
}

#endif
