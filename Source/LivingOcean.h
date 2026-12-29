#pragma once
#include "Steering.h"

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
    OceanFrame frame;
    uint32_t seed;
    double clock, duration, gain, attention, drive, trail, size, recovery;
    double breathAt, breathing, soften;
    double offset, offsetSpeed, detour;
    int kind, temper, sea, unlocked, region;
    unsigned cycle;
} OceanSwim;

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

// The nose leads the body around the turn, leaving a shallow arc in
// the water. Ease out of the arc as the route gets steeper.
static inline double oceanBend(double room, double slope, double bank, double scale) {
    double level = 1 - .91 * waterEase(fabs(slope) / .95);
    return 26 * scale * tanh(room / 120 + .72) * bank * bank * level;
}

// A cetacean rises, levels off to breathe, then folds its fins before diving.
// Local offsets never replace the current swim path. Finish softly on input.
static inline void oceanSurface(OceanSwim *o, OceanFrame *f, double dt, int allowed) {
    if (!o->breathing) {
        if (!allowed || o->kind >= 4 || (o->breathAt -= dt) > 0) return;
        o->breathing = .001;
    }
    double duration = 5.5 + o->size * 1.4;
    double u = (o->breathing += dt) / duration;
    if (!allowed || o->soften > 0) o->soften += dt / .83;
    if (u >= 1 || o->soften >= 1) {
        o->breathAt = 32 + (oceanMix(o->seed + o->cycle) % 17);
        o->soften = o->breathing = 0;
        return;
    }
    double gain = 1 - waterEase(o->soften);
    double arc = (waterEase(u / .43) - waterEase((u - .51) / .49)) * gain;
    double climb = gain * oceanPulse(u, 0, .22, .44);
    double dive = gain * oceanPulse(u, .49, .75, 1);
    f->lift += (24 + o->size * 10) * arc;
    f->pitch += .34 * climb - .39 * dive;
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
    oceanSurface(o, &f, dt, cruise && idle && canBreathe && !reduced && fabs(slope) < .65);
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

// Reserve a small corridor around the pointer ahead of the animal. Commit
// to one side until clear so small pointer movements cannot reverse a dodge.
static inline double oceanAvoid(OceanSwim *o, double forward, double up, double top, double bottom,
                                double scale, double dt, int allowed) {
    double target = 0;
    double reach = 112 * scale + 94;
    double clearance = 31 * scale + 25;
    if (allowed && forward > -reach && forward < reach && fabs(up) < clearance + 38) {
        if (!o->detour && forward > 50 * scale + 20 && fabs(up) < clearance) {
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
