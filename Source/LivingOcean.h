#pragma once
#include "Steering.h"
#include <time.h>

// The profile seed survives renames, changes of species, and restore. Use its
// other bits for timing and stroke length so two curious whales can differ.
static inline uint32_t oceanMix(uint32_t x) {
    x ^= x >> 16; x *= 0x7feb352du;
    x ^= x >> 15; x *= 0x846ca68bu;
    return x ^ (x >> 16);
}
enum { OceanCurious, OceanCalm, OceanLively };
static inline int oceanTemper(uint32_t seed) {
    return seed ? (int)(oceanMix(seed) % 3) : OceanCalm;
}
static inline const char *oceanName(uint32_t seed, int ko) {
    static const char *names[][2] = {
        {"Curious", "호기심이 많아요"}, {"Easygoing", "느긋해요"}, {"Playful", "활발해요"}
    };
    return names[oceanTemper(seed)][ko != 0];
}
typedef struct {
    double pace, beat, power, pitch, roll, fin, curl, nod, front, sweep, kick;
    double lift, air;
} OceanFrame;
typedef struct {
    double nextCheck, lastIdle, pending, elapsed, hello, dim, slow, lift, stretch;
    int hour, initialized, morning;
} OceanDay;
typedef struct {
    double heading, entry, height;
} OceanTurn;
typedef struct {
    double duration, radius, entry, depth;
    unsigned count;
    int active;
} OceanHelm;
typedef struct {
    double lift, pitch, blend;
} OceanArc;
typedef struct {
    uint32_t random;
    double wait, elapsed, duration, amount, release;
    int kind, previous;
} OceanGesture;
typedef struct {
    OceanFrame frame;
    OceanDay day;
    OceanTurn turn;
    OceanHelm helm;
    OceanGesture gesture;
    uint32_t seed;
    double clock, duration, gain, attention, drive, trail, size, recovery;
    double breathAt, breathing, soften;
    double offset, offsetSpeed, detour;
    int kind, temper, sea, unlocked, region;
    unsigned cycle;
} OceanSwim;

// Choose a single variation for a complete turn. Advancing the random
// stream per frame would introduce jitter and change the turn at low fps.
static inline void oceanHelm(OceanHelm *h, uint32_t session, int kind, int stage,
                             double heading, int right, int enabled) {
    if (!enabled || (fabs(heading) >= .999999999 && (heading > 0) == right)) {
        h->active = 0;
        return;
    }
    if (h->active || (heading > 0) == right || fabs(heading) < .98) return;
    static const double reach[] = {.94, .77, .98, .81, .88, 1.0};
    uint32_t pick = oceanMix(session ^ (0x9e3779b9u * ++h->count) ^ (uint32_t)kind);
    double wide = (pick & 255) / 255.;
    double bank = ((pick >> 8) & 255) / 255.;
    h->duration = .89 + .15 * wide + .019 * stage;
    h->radius = fmin(1, reach[kind] * (.76 + .22 * wide + .018 * stage));
    h->entry = .17 * (bank - .5);
    h->depth = .80 + .32 * ((pick >> 16) & 255) / 255.;
    h->active = 1;
}

static inline double oceanFollow(double value, double goal, double rate, double dt) {
    return value + (goal - value) * -expm1(-rate * dt);
}
static inline double oceanPulse(double x, double begin, double peak, double end) {
    return waterEase((x - begin) / (peak - begin)) - waterEase((x - peak) / (end - peak));
}
static inline double oceanWatch(uint32_t seed, int kind) {
    static const double focus[] = {.39, .26, .11};
    static const double linger[] = {.05, 0, .08, .02, -.03, .10};
    return (seed ? focus[oceanTemper(seed)] : .18) + linger[kind];
}
// Keep the original deadline and let momentum carry the animal during the look.
static inline double oceanLaunch(uint32_t seed, int kind, double elapsed, int reduced) {
    if (reduced) return elapsed;
    return elapsed - .86 * fmin(elapsed, oceanWatch(seed, kind));
}
static inline void oceanStartStroke(OceanSwim *o, int region, int unlocked, int stage) {
    static const double span[] = {7.8, 5.2, 9.6, 5.8, 5.1, 9.1};
    static const double rhythm[] = {1, 1.25, .78};
    uint32_t pick = oceanMix(o->seed ^ (0x9e3779b9u * ++o->cycle));
    double pace = o->seed ? rhythm[o->temper] : 1;
    o->duration = span[o->kind] * pace * (.83 + .064 * stage) * (.93 + .14 * (pick & 255) / 255.);
    o->region = region;
    o->unlocked = unlocked;
    // Each sea teaches one variation. Occasionally recall a previous one
    // after travelling away, without changing the actual region or food.
    o->sea = region;
    if (o->cycle % 3 == 0 && unlocked > 0) {
        int other = (int)((pick >> 8) % (unsigned)unlocked);
        o->sea = other + (other >= region);
    }
}

static inline void oceanCurrent(OceanFrame *f, int sea, double u, double gain) {
    double first = oceanPulse(u, .06, .24, .48) * gain;
    double second = oceanPulse(u, .36, .53, .78) * gain;
    double glide = oceanPulse(u, .36, .69, 1) * gain;
    double sway = first - glide;
    switch (sea) {
    case 0: f->fin += .21 * sway; f->nod += .25 * first; break; // Shallows
    case 1: f->roll += .33 * sway; f->fin += .35 * second; break;
    case 2: f->sweep += .46 * first; f->pace += .18 * second; break;
    case 3: f->pitch += .10 * sway; f->power -= .32 * glide; break;
    case 4: f->pitch -= .16 * sway; f->curl -= .22 * second; break;
    case 5: f->kick += .42 * second; f->pitch += .16 * sway; break;
    case 6: f->roll -= .40 * glide; f->front += .18 * glide; break;
    case 7: f->fin += .42 * glide; f->beat -= .22 * glide; break;
    case 8: f->pace += .19 * second; f->sweep += .42 * second; break;
    case 9: f->kick += .46 * (first + second); f->power += .18 * (first + second); break;
    case 10: f->roll += .21 * sway; f->curl += .24 * (first - second); break;
    case 11: f->pace += .26 * first; f->power += .24 * first; f->fin -= .33 * second; break;
    case 12: f->sweep += .54 * glide; f->power -= .39 * glide; f->beat -= .19 * glide; break;
    }
}

// Commit to one arc on entry. Switching to the next leg's slope while
// still facing the old direction makes the nose dip ahead of the body.
static inline OceanArc oceanTurn(OceanTurn *turn, double heading, double bank, double inclination,
                                double exitSlope, double up, double down, double scale, int allowed) {
    OceanArc arc = {};
    if (!allowed || bank < .00001) {
        turn->heading = 0;
        return arc;
    }
    if (!turn->heading) {
        turn->heading = copysign(1, heading);
        turn->entry = inclination;
        double sign = fabs(inclination) > .12 ? copysign(1, inclination) : up + 24 > down ? 1 : -1;
        if ((sign > 0 ? up : down) < 16 * scale) sign = -sign;
        double steep = fmax(fabs(inclination), fabs(exitSlope));
        turn->height = sign * 16 * scale * (1 - waterEase((steep - .48) / .50));
    }
    // cos(theta) goes from 1 to -1. Delay the apex a little so the
    // swimmer is still moving vertically as its horizontal speed hits zero.
    double c = heading * turn->heading;
    double h = limitLift(turn->height, up, down);
    arc.lift = h * bank * bank * (.88 - .47 * c);
    double tangent = bank * (1.76 * c + .47 * (1 - 3 * c * c));
    double exit = waterEase((.25 - c) / .92);
    arc.pitch = .30 * tangent * h / fmax(1, 16 * scale)
              + (1 - exit) * turn->entry * (1 - bank) + exit * exitSlope;
    // On entry, the next leg can already point down while the swimmer
    // is still climbing. Only give that leg control on the way out.
    arc.blend = c > 0 ? 1 : waterEase(bank / .65);
    return arc;
}

static inline double oceanVertical(double rise) {
    return waterEase((fabs(rise) - .68) / .32);
}
static inline OceanArc oceanSteer(OceanSwim *o, double heading, double bank, double inclination,
                                  double slope, double up, double down, double scale, int enabled) {
    OceanArc arc = oceanTurn(&o->turn, heading, bank, inclination, slope, up, down, scale, enabled);
    if (o->helm.active && arc.blend > 0) {
        double entry = fmax(0, heading * o->turn.heading);
        arc.pitch += o->helm.entry * 2 * bank * entry;
        arc.lift = limitLift(arc.lift * o->helm.depth, up, down);
    }
    return arc;
}
static inline double oceanAdvance(double vertical, double heading, int reversing) {
    return vertical + (1 - vertical) * (reversing ? 0 : fabs(heading));
}

enum { OceanBank = 1, OceanStretch, OceanGlance, OceanFlick };

// Draw only at a decision, never once per frame. This keeps the intervals
// independent of frame rate and leaves the pod's random sequence alone.
static inline double oceanDraw(OceanGesture *g) {
    g->random += 0x9e3779b9u;
    return (oceanMix(g->random) >> 8) / 16777216.;
}
static inline void oceanVary(OceanSwim *o, uint32_t session, double dt, int enabled, int quiet) {
    OceanGesture *g = &o->gesture;
    if (!enabled) {
        if (g->kind) {
            g->wait = 12 + 16 * oceanDraw(g);
            g->kind = 0;
        }
        return;
    }
    quiet = quiet && !o->breathing && !o->day.elapsed && o->day.hello < .02;
    if (!g->kind) {
        if (!quiet) return;
        if (g->wait <= 0) {
            g->random = oceanMix(session ^ o->seed ^ (uint32_t)o->kind);
            g->wait = 3 + 6 * oceanDraw(g);
        }
        if ((g->wait -= dt) > 0) return;
        static const double duration[] = {0, 3.85, 3.35, 2.70, 2.48};
        static const double rhythm[] = {1.08, .94, 1.26, .90, .96, 1.22};
        // Favor the rolling glide, but never repeat the last gesture.
        int pick = (int)(5 * oceanDraw(g));
        g->kind = pick < 2 ? OceanBank : pick;
        if (g->previous == g->kind)
            g->kind = 1 + (g->kind + (int)(3 * oceanDraw(g))) % 4;
        g->previous = g->kind;
        g->elapsed = g->release = 0;
        g->duration = duration[g->kind] * rhythm[o->kind] * (.91 + .18 * oceanDraw(g));
        g->amount = (.84 + .16 * oceanDraw(g)) * (oceanDraw(g) < .5 ? -1 : 1);
    }
    if (!quiet || g->release > 0) g->release += dt / .76;
    double u = (g->elapsed += dt) / g->duration;
    if (u >= 1 || g->release >= 1) {
        g->kind = 0;
        g->wait = 12 + 16 * oceanDraw(g);
        return;
    }
    // Keep the route and speed. Load the fin before the torso rolls,
    // then let the flukes finish after the chest is level again.
    OceanFrame *f = &o->frame;
    double weight = 1 - waterEase(g->release);
    double lean = weight * oceanPulse(u, .05, .46, .95);
    double lead = weight * oceanPulse(u, 0, .27, .72);
    double follow = weight * oceanPulse(u, .31, .68, 1);
    double side = g->amount;
    int shark = o->kind >= 4;
    switch (g->kind) {
    case OceanBank: {
        static const double angle[] = {1.08, 1.20, .91, 1.13, .64, .55};
        f->roll += (angle[o->kind] * side - f->roll) * lean;
        f->fin += .66 * lead - .35 * follow;
        f->sweep += .47 * side * follow;
        f->curl -= .13 * follow;
        break;
    }
    case OceanStretch:
        f->roll += side * .41 * lead;
        f->fin += (o->kind == 0 ? 1.24 : .95) * lean - .28 * follow;
        f->sweep += side * .53 * follow;
        f->power *= 1 - .38 * lean;
        break;
    case OceanGlance:
        f->front += (1 - f->front) * .52 * lean;
        f->roll += side * .36 * lean;
        f->nod += (o->kind == 3 ? 1.06 : .65) * (lead - .55 * follow);
        f->fin += .55 * follow;
        break;
    case OceanFlick: {
        double push = weight * (oceanPulse(u, 0, .21, .49) - .72 * oceanPulse(u, .34, .55, .85));
        f->roll += .23 * side * push;
        f->kick += (shark ? .32 : .67) * push;
        f->sweep += (shark ? .92 : .39) * side * push;
        f->curl += .19 * (lead - follow);
        break;
    }
    }
}

// A cetacean rises, levels off to breathe, then folds its fins before diving.
// Local offsets never replace the current swim path. Finish softly on input.
static inline void oceanSurface(OceanSwim *o, OceanFrame *f, double dt, int allowed) {
    // Slow the existing clock, including a stroke already in progress at
    // nightfall. Input always interrupts in real time.
    double night = o->day.slow;
    if (!o->breathing) {
        if (!allowed || o->kind >= 4 || (o->breathAt -= dt * (1 - .28 * night)) > 0) return;
        o->breathing = .001;
    }
    static const double surface[] = {5.9, 4.25, 7.15, 4.6};
    double duration = surface[o->kind] + o->size * .95;
    double u = (o->breathing += dt * (1 - .16 * night)) / duration;
    if (!allowed || o->soften > 0) o->soften += dt / .83;
    if (u >= 1 || o->soften >= 1) {
        static const double rest[] = {34, 26, 49, 28};
        o->breathAt = rest[o->kind] + (oceanMix(o->seed + o->cycle) % 17);
        o->soften = o->breathing = 0;
        return;
    }
    double gain = 1 - waterEase(o->soften);
    double arc = (waterEase(u / .43) - waterEase((u - .51) / .49)) * gain;
    double climb = gain * oceanPulse(u, 0, .22, .44);
    double dive = gain * oceanPulse(u, .49, .75, 1);
    f->lift += (24 + o->size * 10) * arc * (1 - .24 * night);
    f->pitch += (.34 * climb - .39 * dive) * (1 - .20 * night);
    f->power -= .38 * arc;
    f->beat -= .35 * arc;
    f->pace -= .32 * arc;
    f->fin += .54 * climb - .61 * dive;
    f->curl += .25 * (climb - dive);
    double a = (u - .35) * duration / 1.45;
    if (allowed && !o->soften && a > 0 && a < 1) f->air = a;
}

// Nose, trunk, tail and speed follow separate clocks. The tail finishes
// pushing after the head levels off, and the body coasts between strokes.
static inline void oceanStep(OceanSwim *o, uint32_t seed, int kind, int stage, int region, int unlocked,
                             double dt, double slope, double bank, double load, int cruise, int idle,
                             int canBreathe, int reduced, double mealAge, double rise) {
    if (o->duration == 0 || o->seed != seed || o->kind != kind) {
        OceanSwim fresh = {};
        // The desktop integration selects the turn before the first stroke.
        fresh.helm = o->helm;
        *o = fresh;
        o->seed = seed;
        o->kind = kind;
        o->temper = oceanTemper(seed);
        o->size = .74 + .18 * stage;
        o->breathAt = 10 + oceanMix(seed + 3u) % 9;
        oceanStartStroke(o, region, unlocked, stage);
    }
    // Finish a stroke in progress when the player travels. Cache the new
    // frontier once, and start the next stroke in the destination sea.
    if (region != o->region) {
        o->region = region;
        o->unlocked = unlocked;
    }
    o->size = oceanFollow(o->size, .74 + .18 * stage, 1.6, dt);
    int swimming = !reduced && cruise;
    o->gain = oceanFollow(o->gain, swimming, swimming ? 2.8 : 9, dt);
    o->attention = oceanFollow(o->attention, idle ? 1 : 0, idle ? 1.8 : 6, dt);
    OceanFrame f = {};
    f.air = -1;
    if (o->gain > .001) {
        o->clock += dt * (1 + .16 * load);
        if (o->clock >= o->duration) {
            o->clock -= o->duration;
            oceanStartStroke(o, region, unlocked, stage);
        }
        double u = o->clock / o->duration;
        double glide = oceanPulse(u, .31, .65, .99);
        double first = oceanPulse(u, 0, .19, .43);
        double again = oceanPulse(u, .29, .43, .62);
        double brace = waterEase(bank);
        double free = o->gain * (1 - .82 * brace);
        double show = free * o->attention;
        double energy = free * (.46 + .54 * o->attention);
        double curiosity = seed && o->temper == OceanCurious ? show : 0;
        double ease = seed && o->temper == OceanCalm ? 1 : 0;
        double play = seed && o->temper == OceanLively ? 1 : 0;
        double effort = (.82 + .36 * ((oceanMix(seed) >> 12) & 255) / 255.);
        double pulse = effort * (first + play * .94 * again);
        double coast = glide * (1 + .6 * ease) * (1 - .5 * load);
        double slopeGain = tanh(slope * 2.1);
        double want = .38 * pulse - .32 * coast + .09 * slopeGain;
        o->drive = oceanFollow(o->drive, want, 5 / o->size, dt);
        o->trail = oceanFollow(o->trail, o->drive, 3.3 / o->size, dt);
        double energyLag = o->drive - o->trail;
        // The incoming turn loads the inside fin. The next push starts
        // only after the swimmer has shown its other flank.
        o->recovery = fmax(brace, o->recovery * exp(-dt * 1.8));
        double release = free * (o->recovery - brace);
        double large = (kind == 0 || kind == 2 || kind == 5) ? 1 : 0;
        f.pace = energy * (.84 * o->trail + .08 * play - .04 * ease)
                 - .27 * o->gain * brace + .32 * release;
        f.beat = energy * (o->drive + .10 * play - .08 * ease) + .30 * release;
        f.power = energy * (o->drive * .82 + .25 * energyLag) + .23 * release;
        f.fin = energy * (.37 * coast - .32 * pulse) * (.8 + .35 * large);
        f.curl = energy * (.78 + .18 * large) * energyLag;
        f.kick = energy * (.31 * o->trail + energyLag);
        f.sweep = energy * (.32 * pulse - .21 * coast);
        f.pitch = show * (.095 * first - .045 * glide) * (1 - .65 * fabs(slopeGain));
        f.roll = .13 * show * (first - again) + .19 * release;
        // A curious whale looks sideways mid-glide. A playful whale gives
        // a second kick. A relaxed whale holds its fins out much longer.
        f.front = .29 * curiosity * glide;
        f.nod = .54 * curiosity * (glide - again);
        f.roll += .35 * curiosity * glide + play * .21 * show * again;
        f.pace -= .24 * curiosity * glide;
        f.fin += ease * .25 * show * glide;
        oceanCurrent(&f, o->sea, u, show);
    }
    oceanSurface(o, &f, dt, cruise && idle && canBreathe && !reduced && !o->gesture.kind && fabs(slope) < .65);
    if (!reduced && mealAge >= 0 && mealAge < 1) {
        double wait = oceanWatch(seed, kind);
        double focus = oceanPulse(mealAge, 0, wait, wait + .35) * (1 - bank * bank);
        double attention = focus * tanh(rise / 125.);
        f.pitch += .16 * attention;
        f.nod += .67 * attention;
        f.fin += .52 * focus;
        f.roll += .17 * focus;
        f.front += .13 * focus;
        f.curl -= .19 * focus;
        f.beat -= .36 * focus;
    }
    f.power = fmin(.38, fmax(-.72, f.power));
    f.beat = fmin(.56, fmax(-.65, f.beat));
    f.pace = fmin(.48, fmax(-.63, f.pace));
    o->frame = f;
}

static inline double oceanReach(double scale) { return 112 * scale + 94; }
static inline double oceanClearance(double scale) { return 31 * scale + 25; }
static inline double oceanLead(double scale) { return 50 * scale + 20; }

// Reserve a small corridor around the pointer ahead of the animal. Commit
// to one side until clear so small pointer movements cannot reverse a dodge.
static inline double oceanAvoid(OceanSwim *o, double forward, double up, double top, double bottom,
                                double scale, double dt, int allowed) {
    double target = 0;
    double reach = oceanReach(scale);
    double clearance = oceanClearance(scale);
    if (allowed && forward > -reach && forward < reach && fabs(up) < clearance + 38) {
        if (!o->detour && forward > oceanLead(scale) && fabs(up) < clearance) {
            double side = up > 0 ? -1 : 1;
            if ((side > 0 ? top : bottom) < clearance * .65) side = -side;
            o->detour = side;
        }
        double arc = waterEase((reach - fabs(forward)) / (reach * .67));
        double near = 1 - waterEase((fabs(up) - clearance * .66) / (clearance * .8));
        target = o->detour * arc * near * clearance;
    } else o->detour = 0;
    if (target == 0 && fabs(o->offset) < .01 && fabs(o->offsetSpeed) < .1) {
        o->offset = o->offsetSpeed = 0;
        return 0;
    }
    // Exact critically damped step. Bound the vertical speed at low fps.
    double k = 6.2, delta = o->offset - target, z = o->offsetSpeed + k * delta;
    double decay = exp(-dt * k);
    double next = target + (delta + z * dt) * decay;
    o->offsetSpeed = (o->offsetSpeed - k * z * dt) * decay;
    o->offset += fmin(68 * dt, fmax(-68 * dt, next - o->offset));
    return limitLift(o->offset, top, bottom);
}

// The animation clock checks local time at most once a minute.
static inline int oceanHour(OceanDay *d, double age) {
    if (age >= d->nextCheck || age + 60 < d->nextCheck) {
        d->nextCheck = age + 60;
        time_t now = time(NULL);
        struct tm m;
#ifdef _WIN32
        if (!localtime_s(&m, &now)) d->hour = m.tm_hour;
#else
        if (localtime_r(&now, &m)) d->hour = m.tm_hour;
#endif
    }
    return d->hour;
}

// Give a returning user a few seconds to settle. If input continues,
// skip this greeting. No daily streak, timer or record of work hours.
static inline void oceanRoutine(OceanSwim *o, double dt, double idle, int hour, int bond,
                                int enabled, int quiet, int typing, int reduced, double agent) {
    OceanDay *d = &o->day;
    OceanFrame *f = &o->frame;
    int returning = d->lastIdle >= 300 && idle < 1;
    if (returning || (!d->initialized && idle < 3 && hour >= 5 && hour < 10)) {
        d->morning = !returning;
        d->pending = 18;
    }
    d->initialized = 1;
    d->lastIdle = idle;
    if (!enabled || reduced) d->pending = 0;
    if (d->pending > 0) {
        d->pending = fmax(0, d->pending - dt);
        if (quiet && !typing && idle >= 3 && !agent) {
            d->pending = 0;
            d->elapsed = .001;
        }
    }
    double welcome = 0, stretch = 0;
    if (!quiet || !enabled || typing || reduced || agent) d->elapsed = 0;
    if (d->elapsed > 0) {
        d->elapsed += dt;
        double t = d->elapsed / (d->morning ? 3.8 : o->temper == OceanCalm ? 3.5 : 2.6);
        double familiar = fmin(1, fmax(0, bond / 100.));
        welcome = (.58 + .42 * familiar) * oceanPulse(t, 0, .38, .92);
        if (d->morning)
            stretch = oceanPulse(t, 0, .29, .86);
        else if (o->temper == OceanLively)
            welcome += .42 * familiar * oceanPulse(t, .52, .77, 1);
        if (t >= 1) d->elapsed = 0;
    }
    d->hello = oceanFollow(d->hello, welcome, 10, dt);
    d->stretch = oceanFollow(d->stretch, stretch, 8, dt);
    double night = hour >= 22 || hour < 6;
    d->slow = oceanFollow(d->slow, night * o->gain, .85, dt);
    d->dim = oceanFollow(d->dim, typing ? o->gain : 0, 2.6, dt);
    double before = d->lift;
    double target = quiet ? agent * 8 + welcome * 6 : 0;
    d->lift = oceanFollow(before, target, fabs(target - before) > 8 ? 1.8 : 5, dt);
    if (fabs(d->lift) < .001 && !welcome && !agent) d->lift = 0;
    if (reduced) {
        d->lift = d->hello = d->dim = d->slow = d->stretch = 0;
        return;
    }
    f->lift += d->lift;
    if (dt > 0) f->pitch += .14 * tanh((d->lift - before) / (dt * 12));
    f->front += (1 - f->front) * (d->morning ? .38 : .48) * d->hello;
    // Unfold the shoulders before starting the first full tail stroke.
    f->fin += .52 * d->stretch;
    f->sweep -= .43 * d->stretch;
    f->curl += .21 * d->stretch;
    f->beat -= .31 * d->stretch * (1 + f->beat);
    f->pace -= .42 * d->stretch * (1 + f->pace);
    f->fin += .61 * d->hello;
    f->roll += .23 * d->hello;
    f->nod += .44 * d->hello;
    f->kick += .27 * d->hello;
    f->power -= .19 * d->dim + .09 * d->slow;
    f->beat -= .13 * d->dim + .12 * d->slow;
    f->pace -= .08 * d->dim + .06 * d->slow + .13 * d->hello;
    f->pace = fmax(-.82, f->pace);
    f->beat = fmax(-.82, f->beat);
}
