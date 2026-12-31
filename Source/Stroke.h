#pragma once
#include "LivingOcean.h"

// Keep a single phase through a turn, a lunge and the return to cruise. The
// spine follows the *actual* pitch and bank, not the next waypoint.
typedef struct {
    double cadence, amplitude, coast, surge, nod;
    double shoulder, back, stock, bank, outside, mass;
    double slope, trailing, effort, wake, finTrim;
    int species;
} StrokeCycle;
typedef struct {
    double power, curl, fin, nod, roll, kick, sweep, flex, pressure;
} StrokePose;

static inline double strokeMass(int stage) { return .72 + .14 * stage; }

// Match a new cruising speed faster under power than while coasting. The
// stage scales both response times, leaving the target speed unchanged.
static inline double strokeSpeed(double current, double target, int kind, int stage,
                                 double dt, int enabled) {
    static const double drive[] = {3.0, 4.8, 2.35, 4.2, 3.65, 2.15};
    static const double coast[] = {2.2, 3.05, 1.68, 3.25, 2.7, 1.62};
    double rate = enabled ? (target > current ? drive[kind] : coast[kind]) / strokeMass(stage) : 3;
    return oceanFollow(current, target, rate, dt);
}

static inline void strokeBeat(StrokeCycle *s, int kind, int stage, double age, double dt,
                              double load, double bank) {
    if (!s->mass || s->species != kind) {
        StrokeCycle fresh = {};
        fresh.amplitude = 1;
        fresh.species = kind;
        fresh.mass = strokeMass(stage);
        *s = fresh;
    }
    s->mass = oceanFollow(s->mass, strokeMass(stage), 1.6, dt);
    double up = fmax(0, s->slope), down = fmax(0, -s->slope);
    double head = 0, drive = 0, rest, tempo, reach;
    switch (kind) {
    case 1: { // Orca. Tuck the fins during a short hard run, then coast.
        double run = 1.41 * age + .32 * sin(age * .58);
        drive = waterEase((sin(run) + .20) / 1.17);
        rest = waterEase((-sin(run - .46) - .28) / .71);
        tempo = 1.09 + .25 * drive;
        reach = .91 + .17 * drive;
        break;
    }
    case 2: // Sperm whale. The heavy head settles before the flukes do.
        rest = waterEase((sin(.78 * age + .21 * sin(age * .36) - 1.42) + .24 + .4 * up) / .96)
               * (1 - down);
        tempo = .85 + .1 * down;
        reach = 1.06;
        break;
    case 3: {
        double look = sin(age * .91 + .50 * sin(age * .47));
        head = .97 * waterEase((look - .05) / .94) + .38 * fmin(0, look) + .52 * s->slope;
        rest = waterEase((sin(age * 1.16 + sin(age * .64)) - .5) / .5);
        tempo = 1.08 + .11 * sin(age * 1.79);
        reach = .94;
        break;
    }
    case 4:
        rest = .13 * waterEase(sin(age * 1.21));
        tempo = 1.21 + .04 * sin(age * 1.47);
        reach = .91;
        break;
    case 5:
        rest = .17 * waterEase(sin(age * .70));
        tempo = .74 + .035 * sin(age * .89);
        reach = 1.06;
        break;
    default:
        rest = waterEase((sin(age * .99 + .54 * sin(age * .47)) - .33) / .67);
        tempo = .96;
        reach = 1.06;
        break;
    }
    double response = 4.5 / s->mass;
    double pause = rest * (1 - .72 * load) * (kind == 2 ? 1 : 1 - up);
    s->coast = oceanFollow(s->coast, pause, response, dt);
    s->surge = oceanFollow(s->surge, drive, response, dt);
    s->nod = oceanFollow(s->nod, head, response, dt);
    // Let the fins settle after the last push. Long flippers trail aft,
    // while the shorter steering fins open to brake. Sharks hold a little
    // lift as they descend with a quieter tail.
    static const double trim[] = {-.33, .18, -.24, .19, .27, .40};
    double angle = trim[kind] * s->coast - .26 * s->surge;
    if (kind >= 4) angle += (kind == 4 ? .12 : .26) * down;
    s->finTrim = oceanFollow(s->finTrim, angle, response * .82, dt);
    double slow = (kind == 2 ? .58 : .34) * s->coast + (kind == 2 ? 0 : .20 * down);
    s->cadence = tempo * (1 + .19 * up - slow + .12 * bank);
    double fall = kind == 2 ? .08 * down + .76 * s->coast : .37 * down + .45 * s->coast;
    double target = reach + .17 * up - fall - .32 * bank;
    s->amplitude = oceanFollow(s->amplitude, fmin(1.25, fmax(.16, target)), response, dt);
}

// Drive the spine in small time steps even at the resting frame rate. The
// chest sets the tangent. The rear vertebrae keep their previous direction
// through a crest, then unbend from front to back.
static inline void strokeFollow(StrokeCycle *s, double angle, double bank, double dt) {
    if (!s->mass || dt <= 0) return;
    static const double lag[] = {.145, .099, .198, .095, .106, .176};
    double inertia = lag[s->species] * s->mass;
    int n = (int)ceil(fmin(dt, .25) * 60);
    double h = fmin(dt, .25) / n;
    double a = -expm1(-h / inertia);
    double b = -expm1(-h * 1.55 / inertia);
    double c = -expm1(-h * .73 / inertia);
    for (int i = 0; i < n; ++i) {
        s->shoulder += (angle - s->shoulder) * b;
        s->back += (s->shoulder - s->back) * a;
        s->stock += (s->back - s->stock) * c;
        s->bank += (bank - s->bank) * a;
        s->outside += (s->bank - s->outside) * c;
    }
    s->slope = oceanFollow(s->slope, fmin(1, fmax(-1, angle * 1.85)), 5, dt);
    s->trailing = oceanFollow(s->trailing, s->slope, 2.9, dt);
}

// Move quickly through the propulsive part of a stroke and linger near
// reversal. This remaps phase without skipping a beat when cadence changes.
static inline double strokePhase(int kind, double phase, double strength) {
    static const double snap[] = {.11, .17, .09, .08, .075, .055};
    double amount = fmin(1, fmax(0, strength));
    return phase + amount * (snap[kind] * sin(2 * phase) + (kind < 4 ? .085 : 0) * sin(phase));
}

// The tip trails the tail stock. Use its motion for both the visible bend
// and the push felt by the swimmer. Pressure falls away during a glide
// even while the tail is still completing its last stroke.
static inline double strokeBlade(const StrokeCycle *s, double phase) {
    static const double lag[] = {.50, .28, .63, .38, .27, .40};
    return cos(phase - lag[s->species] * s->mass);
}
static inline double strokeLoad(const StrokeCycle *s) {
    static const double release[] = {.62, .48, .76, .43, .20, .36};
    return s->mass ? s->amplitude * (1 - release[s->species] * s->coast) : 1;
}

// Each crossing gives a push. Cetaceans favor the downstroke, while a
// shark gets the same push in either direction.
static inline double strokeThrust(StrokeCycle *s, double phase, double dt, double strength) {
    static const double impulse[] = {.145, .195, .125, .135, .075, .095};
    static const double drag[] = {.125, .145, .14, .10, .04, .05};
    static const double bias[] = {1.025, .99, 1.035, 1.018, 1.005, 1.005};
    int k = s->species;
    double blade = strokeBlade(s, strokePhase(k, phase, strength));
    double pulse = 2 * blade * blade - 1 + (k < 4 ? .32 * blade : 0);
    double push = impulse[k] * strokeLoad(s) * pulse * strength;
    double rate = 9 / fmax(.72, s->mass);
    s->effort = oceanFollow(s->effort, push, rate, dt);
    s->wake = oceanFollow(s->wake, s->effort, rate * .63, dt);
    double drive = bias[k] + .13 * s->surge - drag[k] * s->coast + s->wake;
    return fmin(1.30, fmax(.70, drive));
}

static inline double strokeHeave(const StrokeCycle *s, double age, double t) {
    double a = s->amplitude;
    switch (s->species) {
    case 1: return 5.2 * sin(age * .39) + 1.32 * a * sin(t - .46);
    case 2: return 5.7 * sin(age * .23) + .97 * a * sin(t - 1.28);
    case 3: return 8 * sin(age * .33) + 2.6 * sin(age * .91) + 2.05 * a * sin(t - .2);
    case 4: return 3.4 * sin(age * .32) + .31 * a * sin(2 * t);
    case 5: return 4.7 * sin(age * .24) + .67 * a * sin(t - .3);
    default: return 8.3 * sin(age * .32) + 2.45 * a * sin(t - .80);
    }
}
static inline double strokeTrim(const StrokeCycle *s, double age, double t) {
    double a = s->amplitude;
    switch (s->species) {
    case 1: return .047 * cos(age * .39) - .023 * a * sin(t - .3);
    case 2: return .033 * cos(age * .23) - .017 * a * sin(t - 1.11);
    case 3: return .063 * cos(age * .33) + .046 * cos(age * .91) - .029 * a * sin(t);
    case 4: return .024 * cos(age * .32) - .005 * sin(2 * t);
    case 5: return .031 * cos(age * .24) - .011 * sin(t - .06);
    default: return .070 * cos(age * .32) - .038 * a * sin(t - .65);
    }
}


static inline StrokePose strokePose(const StrokeCycle *s, DepthStroke depth, double phase,
                                     double bank, double heading, double turn, double free,
                                     double strength) {
    StrokePose f = {};
    int k = s->species;
    double a = s->mass ? s->amplitude : 1;
    // A loaded blade moves the shoulder. Keep the steering contribution
    // independent of that motion, especially for the beluga.
    double load = strokeLoad(s);
    double side = 1 - bank * bank;
    double base = k < 4 ? a : 1;
    double swing = base + (load - base) * strength * side;
    static const double reach[] = {.43, .12, .095, .29, .045, .125};
    static const double lag[] = {1.92, .68, 1.51, .74, 1.28, .90};
    static const double rest[] = {-.27, .15, -.22, 0, 0, 0};
    double trim = rest[k] * s->coast - .26 * s->surge;
    trim += (s->finTrim - trim) * strength * side;
    double paddle = reach[k] * swing * sin(phase - lag[k]) + trim + .32 * s->nod;
    double bend = bank * (k >= 4 ? .43 : .31) * heading * turn;
    f.power = 1 + (fmin(1.25, fmax(.16, a * depth.stroke)) - 1) * free;
    f.nod = s->nod * free;
    f.fin = (depth.fin + paddle + .62 * bank) * free;
    f.curl = (depth.bend + .18 * (s->slope - s->trailing) + bend) * free;
    if (strength <= 0 || free <= 0) return f;

    static const double flex[] = {1., .71, .94, 1.24, .44, .68};
    static const double roll[] = {.28, .40, .21, .34, .32, .24};
    static const double sway[] = {.10, .06, .046, .13, .082, .21};
    double gain = strength * free;
    double arc = tanh((s->shoulder - s->back) * 4.4);
    double trail = tanh((s->back - s->stock) * 4.4);
    double entry = bank - s->outside;
    // Level the shoulders during a glide. Even a small residual roll
    // would lift the tips of a humpback's long flippers.
    double rocking = k == 0 ? a * (1 - s->coast) : load;
    // Change the angle of the inside fin first. The far fin comes into view
    // through the roll, then opens to brake as the heading levels out.
    f.roll = gain * (roll[k] * (s->bank + .70 * entry) * (-heading * turn) +
                     side * sway[k] * rocking * sin(phase + (k >= 4 ? 1.43 : .48)));
    f.fin += gain * (.53 * entry + .32 * arc - .22 * trail);
    f.sweep = gain * (.48 * (s->bank - s->outside) - .42 * arc + .38 * trail);
    // Correct for the rigid rotation of the sprite. A rising nose leaves
    // the stock on the old tangent. The blade changes direction last.
    double wave = gain * side * flex[k];
    double blade = strokeBlade(s, phase) + .28 * (s->effort - s->wake);
    f.pressure = gain * side * fmin(1, load) * blade;
    f.curl -= wave * (.65 * arc + .38 * trail);
    f.flex = wave * (.14 * arc - .12 * trail);
    f.kick = wave * (.27 * (arc - trail) - .16 * trail);
    if (k == 3) f.nod += .55 * arc * wave;
    if (k < 4) {
        double release = s->effort - s->wake;
        f.kick += wave * (.17 * a * sin(phase - 1.15) + .85 * release);
        f.sweep -= wave * (k == 0 ? .37 : .13) * load * cos(phase - .95);
    }
    return f;
}
