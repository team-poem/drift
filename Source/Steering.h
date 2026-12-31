#pragma once
#include <math.h>
#include <stdint.h>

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
static inline double bellyRollDuration(int kind) {
    static const double seconds[] = {2.94, 2.68, 3.26, 2.62, 2.62, 3.16};
    return seconds[kind];
}
typedef struct { double roll, pitch, sweep, settle; } BellyRoll;
static inline BellyRoll bellyRoll(int kind, double u, int reduced) {
    u = fmin(1, fmax(0, u));
    // Integrate a smooth speed ramp on entry and exit. Keep momentum across
    // the two side views, with a little more time spent belly-up.
    double ramp = .19, edge = fmin(u, 1 - u), x = fmin(1, edge / ramp);
    double progress = (ramp * x*x*x*x * (2.5 + x * (x - 3)) + fmax(0, edge - ramp)) / (1 - ramp);
    double angle = 6.283185307179586 * (u < .5 ? progress : 1 - progress);
    angle += .065 * sin(angle);
    double wave = sin(angle), tuck = .5 * (1 - cos(angle));
    // Sharks bank from side to side. Reduced motion keeps the back upright.
    double roll = kind < 4 ? angle : (kind == 4 ? .77 : .64) * wave;
    double pitch = (kind == 2 || kind == 5 ? .055 : .095) * wave;
    double sweep = (kind == 0 ? .89 : .68) * tuck + .18 * wave;
    BellyRoll pose = {reduced ? .19 * tuck : roll, pitch * (reduced ? .25 : 1),
                      sweep * (reduced ? .35 : 1), actionBlend(u)};
    return pose;
}
// Ease off the cruising stroke as the flippers tuck against the body.
static inline void applyBellyRoll(BellyRoll pose, double *roll, double *sweep,
                                  double *pressure, double *power, double *fin) {
    *roll = *roll * (1 - pose.settle) + pose.roll;
    *sweep = *sweep * (1 - .65 * pose.settle) + pose.sweep;
    *pressure *= 1 - .72 * pose.settle;
    *power *= 1 - .30 * pose.settle;
    *fin *= 1 - .55 * pose.settle;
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

// Coordinates here are relative to the body, with positive Y towards the surface.
// Rotate the jaw as well as the snout. Long heads need noticeably different offsets.
static inline ChaseVelocity feedingJaw(int kind, double scale, double heading, double pitch) {
    static const double length[] = {49, 49, 45, 50, 47, 51};
    static const double drop[] = {5, 5, 7, 3, 5, 6};
    double x = length[kind] * heading * scale, y = -drop[kind] * scale;
    ChaseVelocity jaw = {x * cos(pitch) - y * sin(pitch), x * sin(pitch) + y * cos(pitch)};
    return jaw;
}

typedef struct { double side, draw; int passing; } FeedingRun;

// Pick one side of the landing point. When the fish is straight above the
// back, swim under it first and come around in a single bank. A fish already
// at the lips only calls for a small correction, even if it drifts behind.
static inline double feedingSide(FeedingRun *run, int kind, double scale, double direction,
                                 double dx, double rise, double room) {
    double snout = feedingJaw(kind, scale, 1, 0).x;
    double approach = snout + fmin(48 * scale, .38 * fabs(rise));
    if (!run->side) {
        double ahead = direction * dx;
        int close = fabs(rise) < 68 * scale && ahead >= snout - 26 * scale;
        int pass = !close && ahead < approach && ahead > -approach;
        run->passing = pass && room > ahead + approach + 18 * scale;
        run->side = (run->passing || close) ? direction : (dx > 0 ? 1 : -1);
    }
    if (run->passing && (dx * run->side <= -approach || room < 18 * scale)) {
        run->passing = 0;
        run->side *= -1;
    }
    return run->side;
}

static inline double feedingSpeed(int kind) {
    static const double sprint[] = {356, 385, 334, 366, 385, 320};
    return sprint[kind];
}

static inline ChaseVelocity feedingVelocity(FeedingRun run, int kind, double phase, double age,
                                            double vx, double vy, double dx, double dy,
                                            double heading, double bank, double room, double scale,
                                            double dt) {
    static const double launch[] = {.53, .42, .61, .45, .40, .65};
    static const double pulse[] = {.076, .103, .083, .063, .045, .052};
    double ramp = waterEase(age / launch[kind]);
    double top = feedingSpeed(kind);
    double gap = hypot(dx, dy);
    // Powerful fluke strokes or alternating lateral sweeps, fading into a glide.
    double beat = cos(kind < 4 ? phase - .28 : 2 * phase - .4);
    top *= 1 - pulse[kind] * (.5 - .5 * beat) * waterEase(gap / 130);
    if (run.passing) {
        dx = run.side * fmin(88 * scale, fmax(0, room));
        dy *= .48;
    } else {
        // Keep a little room for the last stroke while the meal descends.
        double wait = 1 - waterEase((age - 1.02) / .58);
        double ahead = dx * run.side;
        double cushion = wait * fmin(25 * scale, fmax(0, ahead) * .72);
        dx -= run.side * cushion;
        double settle = waterEase((gap / scale - 8) / 52);
        dy *= 1 - .70 * wait * (1 - settle);
        // At very short range the current draws the fish the rest of the way.
        // Don't reverse the whole animal to follow a few pixels of drift.
        double back = fmin(0, dx * run.side);
        dx -= run.side * back * (1 - waterEase((-back / scale - 17) / 18));
    }
    double bend = tanh(dy / (54 * scale));
    ChaseVelocity v = chaseStroke(vx, vy, dx, dy, heading, run.side, bank, room, bend,
                                  scale, top, ramp, dt);
    // A new target can arrive mid-stroke, e.g. on entering another display.
    // Limit changes to the travel angle until the fins have turned the body.
    // While banking, yaw itself owns the sign and speed of the turn.
    if (heading * run.side > .92 && vx * run.side > 0 && v.x * run.side >= 0) {
        double from = atan2(vy, fabs(vx));
        double turn = atan2(v.y, fabs(v.x)) - from;
        double limit = 4.4 * dt;
        if (fabs(turn) > limit) {
            double tangent = from + copysign(limit, turn);
            double speed = fmin(hypot(v.x, v.y), hypot(vx, vy) + 950 * dt);
            v.x = run.side * cos(tangent) * speed;
            v.y = sin(tangent) * speed;
        }
    }
    return v;
}

// Fit the tangent to the swimmer's speed. As the nose reaches the food,
// a small Y error must not rotate the whole body onto a vertical tangent.
static inline double feedingPitch(double vx, double riseSpeed) {
    return .78 * tanh(1.25 * atan2(riseSpeed, hypot(vx, 145)));
}

// The last few pixels flow along the jaw. Remove crosswise error first so
// a meal coming from above clears the forehead before it reaches the lips.
static inline ChaseVelocity feedingDraw(FeedingRun *run, double x, double y, double pitch,
                                       double scale, double age, double bank, double dt) {
    double near = waterEase((46 * scale + 8 - hypot(x, y)) / (21 * scale + 4));
    double pull = near * waterEase((age - 1.35) / .31) * (1 - waterEase(bank / .44));
    run->draw += (pull - run->draw) * (1 - exp(-dt * 12));
    double t = run->draw;
    double nx = -sin(pitch), ny = cos(pitch);
    double cross = (x * nx + y * ny) * (1 - t) * t * (2 - t);
    ChaseVelocity offset = {x * t + nx * cross, y * t + ny * cross};
    return offset;
}

static inline double feedingEffort(double previous, double speed, int kind, double dt) {
    double target = waterEase(speed / (.90 * feedingSpeed(kind)));
    double result = previous + (target - previous) * (1 - exp(-dt * (target > previous ? 8 : 5)));
    return result < .001 ? 0 : result;
}

static inline double feedingReach(double previous, double distance, double scale, double dt) {
    double target = waterEase((78 * scale + 8 - distance) / (64 * scale));
    double result = previous + (target - previous) * (1 - exp(-dt * 15));
    return result < .001 ? 0 : result;
}

// Slots follow field guide order. Slot seven is reserved for another whale.
// Keep one clock for the whole group, and a separate fade for each arrival.
typedef struct {
    double idle, rest, slowTime, alpha[8];
    unsigned seed;
    int mask, invited, first, order[7];
    int observed, visits[8], anniversary;
} SwimParty;

static inline void partyClock(SwimParty *p, double inputAge, int blocked, double dt) {
    // Never count time spent asleep, viewing a panel or in a focus session.
    p->idle = blocked ? 0 : fmin(inputAge, p->idle + dt);
    if (p->idle < 3) p->invited = 0;
    p->rest = p->idle >= 300 ? fmin(1, p->rest + dt / 3) : fmax(0, p->rest - dt / .55);
    p->slowTime += dt * .82 * waterEase(p->rest);
}

static inline void partyOrder(SwimParty *p, int invited) {
    int n = 0;
    for (int i = 0; i < 7; ++i)
        if (invited & (1 << i)) p->order[n++] = i;
    // Shuffle once per break. Avoid opening consecutive visits with the same friend.
    for (int i = n - 1; i > 0; --i) {
        p->seed = 1664525u * p->seed + 1013904223u;
        int j = (int)((p->seed >> 8) % (unsigned)(i + 1));
        int tmp = p->order[i]; p->order[i] = p->order[j]; p->order[j] = tmp;
    }
    if (n > 1 && p->order[0] + 1 == p->first) {
        int tmp = p->order[0]; p->order[0] = p->order[1]; p->order[1] = tmp;
    }
    p->first = n ? p->order[0] + 1 : 0;
    p->invited = invited;
}

static inline void partyGather(SwimParty *p, int invited, int clear, int duet, double dt) {
    static const double join[] = {3, 10, 20, 40, 40.23, 40.46, 40.69};
    int target = 0;
    if (duet) target = 128;
    else if (clear && p->idle >= 3) {
        if (invited & 128) target = 128;
        else if (invited) {
            if (p->invited != invited) partyOrder(p, invited);
            int left = invited;
            for (int i = 0; left && i < 7 && p->idle >= join[i]; ++i) {
                int bit = 1 << p->order[i];
                target |= bit;
                left &= ~bit;
            }
        }
    }
    p->mask = 0;
    for (int i = 0; i < 8; ++i) {
        int bit = 1 << i;
        double a = p->alpha[i];
        a = target & bit ? fmin(1, a + dt / .92) : fmax(0, a - dt / .24);
        p->alpha[i] = a;
        if (a > 0) p->mask |= bit;
    }
}
static inline double partyOpacity(const SwimParty *p, int slot) {
    return waterEase(p->alpha[slot]);
}

// Offsets are in the whale's local frame. The leader supplies all translation,
// even during a chase. Friends bank outward, then return along a shorter arc.
typedef struct { double arc, reach, tilt; } SocialStroke;
static inline SocialStroke partyStroke(const SwimParty *p, int slot, double t, double heading,
                                       double outside, double slap, double catchAge, double play) {
    double arrival = 1 - partyOpacity(p, slot);
    double side = slot % 2 ? 1 : -1;
    double arc = side * .26 * arrival, reach = .21 * arrival, tilt = -.16 * arrival;
    double sway = .11 * sin(t * .22 + 2.7 * slot);
    arc += sway + .27 * outside;
    reach += .09 * outside + .055 * cos(t * .32 + slot);
    // A clownfish crosses below the ray, then the pair opens out again.
    if (slot == 0 || slot == 2) {
        double pass = .5 + .5 * cos(t * .58);
        arc += (slot == 0 ? -1.04 : .51) * pass;
        reach += (slot == 0 ? -.14 : .38) * sin(3.141592653589793 * pass);
    }
    // A fluke strike scatters the group away from the tail. After a bite,
    // attention travels from the first fish towards the rest of the school.
    double u = catchAge - slot * .068;
    double interest = waterEase(u / .48) * waterEase((2.15 - u) / 1.15);
    arc += side * (.23 * slap + .15 * play) + .17 * interest * heading;
    reach += .24 * slap - .15 * interest - .12 * play;
    tilt += side * (.22 * slap - .16 * interest) + .16 * play;
    double strength = 1 - .78 * waterEase(p->rest);
    SocialStroke result = {arc * strength, reach * strength, tilt * strength};
    return result;
}

// Two small bubbles every 18 seconds. Draw after hit testing so both
// desktop overlays continue to pass clicks through the transparent water.
static inline void restingBubbles(uint32_t *pixels, double idle) {
    double age = fmod(idle - 300, 18);
    for (int i = 0; i < 2; ++i) {
        double u = (age - .38 * i) / 2.4;
        if (u < 0 || u >= 1) continue;
        int x = 9 + 3 * i + (int)round(2 * sin(6 * u));
        int y = 28 - (int)round(25 * u);
        pixels[y * 112 + x] = 0xff84cadd;
        pixels[y * 112 + x + 1] = 0xffd9ffff;
        if (!i) pixels[(y + 1) * 112 + x] = 0xff5dacc8;
    }
}
