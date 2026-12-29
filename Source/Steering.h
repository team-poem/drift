#pragma once
#include <math.h>

typedef struct { double x, y; } ChaseVelocity;

// Track the mouth, but propel the body along its current axis. During a
// reversal the incoming stroke coasts into a bank. Thrust returns only
// after the head has crossed the front view. Y follows the host's axis.
static inline ChaseVelocity chaseStroke(double vx, double vy, double dx, double dy,
                                        double heading, double direction, double bank,
                                        double clearance, double bend, double scale,
                                        double top, double ramp, double dt) {
    double d = fmax(1, hypot(dx, dy));
    double gain = top * tanh(3.9 * d / top) * ramp / d;
    double forward = fmax(0, heading * direction);
    double open = forward * forward * (3 - 2 * forward);
    double response = 1 - exp(-dt * 13);
    // The nose offset may put the target slightly inside the body at a catch.
    double along = fmax(-34, dx * direction * gain);
    double coast = fmin(115 * scale, fmax(0, clearance) * 5);
    double arc = bank * bank;
    double aimX = heading * (coast * (1 - open) + open * along);
    double aimY = dy * gain * open + arc * bend * 105 * scale;
    double x = vx + (aimX - vx) * response;
    double y = vy + (aimY - vy) * response;
    // Prevent residual speed carrying the swimmer tail-first out of a turn.
    if (x * heading < 0 && (open < .97 || direction * dx > 0)) x = 0;
    if (open < .97 && x * heading > 0)
        x = copysign(fmin(fabs(x), fabs(heading) * (coast + top * open)), heading);
    ChaseVelocity result = {x, y};
    return result;
}

// The body follows the tangent. Back and fins respond to the change in
// inclination a little later, particularly on larger species.
typedef struct { double angle, trailing, stroke, fin, bend; } DepthStroke;
static inline DepthStroke depthStroke(DepthStroke prev, int kind, double slope, double dt) {
    static const double lag[] = {.32, .20, .42, .18, .24, .43};
    static const double reach[] = {.88, .71, .91, 1.12, .47, .65};
    static const double fins[] = {.78, .56, .36, .82, .24, .39};
    double inertia = lag[kind];
    double a = prev.angle + (slope - prev.angle) * (1 - exp(-dt * 2 / inertia));
    double tail = prev.trailing + (a - prev.trailing) * (1 - exp(-dt / inertia));
    double drive = tanh(a * 1.9);
    double bend = tanh((a - tail) * 3.4);
    // A climbing stroke drives down through the flukes. On descent the
    // flippers streamline and the back unwinds instead of snapping straight.
    DepthStroke result = {a, tail, 1 + .14 * drive,
                          fins[kind] * (.64 * drive + .5 * bend),
                          reach[kind] * (.14 * drive + .49 * bend)};
    return result;
}
static inline double waterEase(double u) {
    u = fmin(1, fmax(0, u));
    return u * u * u * (10 + u * (-15 + 6 * u));
}
// Tangent relative to the nose, independent of display orientation. Ease
// the last few degrees so a nearly vertical run still shows the silhouette.
static inline double cruisePitch(double dx, double rise) {
    double angle = atan2(rise, fabs(dx));
    return angle * (.82 - .12 * waterEase(fabs(angle) / 1.57));
}
// Cross-fade out the cruising trajectory before a signature takes over.
// In particular a tail slap is a pivot at the chest, not a second breach.
static inline double actionBlend(double u) {
    return waterEase(u / .21) * waterEase((1 - u) / .24);
}
static inline double actionTravel(int kind, int signature, double u, double pitch) {
    double steep = waterEase(fabs(pitch) / .72);
    double brake = signature && kind == 1 ? .97 : .84 * steep;
    return 1 - brake * actionBlend(u);
}
// A turn of the chest around a point forward of the sprite center.
static inline double chestPivot(double pitch, double scale, double u) {
    return 20 * scale * actionBlend(u) * sin(pitch);
}
// Soften only the last part of travel at a display boundary.
static inline double limitLift(double lift, double up, double down) {
    double range = fmax(0, lift > 0 ? up : down);
    double d = fabs(lift), knee = range * .70;
    if (d <= knee || range == 0) return range > 0 ? lift : 0;
    return copysign(knee + (range - knee) * tanh((d - knee) / (range - knee)), lift);
}

// The shorter learned slap fits in one stroke. The tail stock leads the tips
// on the way down. Sharks drive laterally, with a shallow roll and less pitch.
typedef struct { double weight, pitch, roll, flex, kick, sweep; } TailBeat;
static inline TailBeat tailBeat(int kind, double u) {
    double brace = waterEase(u / .15) - waterEase((u - .15) / .16);
    double load = waterEase((u - .09) / .32) - waterEase((u - .43) / .18);
    double stock = waterEase((u - .47) / .14) - waterEase((u - .61) / .17);
    double blade = waterEase((u - .53) / .11) - waterEase((u - .64) / .16);
    double relax = waterEase((u - .65) / .17) - waterEase((u - .82) / .18);
    double power = kind == 1 ? 1. : kind >= 4 ? .41 : .78;
    double turn = kind >= 4 ? .77 : .21;
    TailBeat beat = {actionBlend(u), power * (.12 * brace - .45 * load + .23 * stock - .06 * relax),
                     turn * (-load + .7 * blade), power * (-.83 * load + .86 * stock - .22 * relax),
                     -.49 * load + .98 * blade - .24 * relax, -.61 * load + .32 * stock};
    return beat;
}

// Negative means no escort. Slots 0...6 follow discovery order, 7 is a calf.
// Count only visible time and change swimmers after fading out the old one.
typedef struct { int slot; double opacity, seconds; } Escort;
static inline Escort updateEscort(Escort old, int mask, int quiet, int canChange, double dt) {
    int slot = old.slot;
    int valid = slot >= 0 && slot <= 7 && (mask & (1 << slot));
    int rotate = canChange && old.seconds >= 90 && (mask & (mask - 1));
    if ((!valid || rotate) && old.opacity <= 0) {
        old.slot = -1;
        old.seconds = 0;
        for (int i = 1; i <= 8; ++i) {
            int next = (slot + i) & 7;
            if (mask & (1 << next)) { old.slot = next; break; }
        }
        valid = old.slot >= 0;
        rotate = 0;
    }
    if (quiet && valid && !rotate) {
        old.opacity = fmin(1, old.opacity + dt / .85);
        if (old.opacity >= 1 && canChange) old.seconds += dt;
    } else {
        old.opacity = fmax(0, old.opacity - dt / (rotate ? .75 : .24));
    }
    return old;
}
