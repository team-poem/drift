#pragma once
#include "Steering.h"

// Small gestures ride the route. They never pick a new destination or take
// control of the pointer. Speeds, stroke power and body angles are deltas.
typedef struct {
    double pace, beat, power, lift, pitch, level, roll;
    double front, slip, curl, fin, nod, play, mouth, breath;
} AmbientFrame;
typedef struct {
    AmbientFrame frame;
    double elapsed, release, side;
    int active, friends, visits, automaticSignature, muted;
} AmbientCycle;

static inline double ambientDuration(int kind) {
    static const double seconds[] = {6.2, 4.8, 9.6, 4.2, 7.4, 7.1};
    return seconds[kind];
}

static inline double ambientPulse(double u, double a, double b, double c) {
    return waterEase((u - a) / (b - a)) - waterEase((u - b) / (c - b));
}

static inline AmbientFrame ambientSample(int kind, double u, double side, int friends, double gain) {
    const double angle = 6.283185307179586 * u;
    double arc = (.5 - .5 * cos(angle)) * gain;
    double tip = sin(angle) * actionBlend(u) * gain;
    AmbientFrame f = {};
    switch (kind) {
    case 0: { // Crest, exhale while level, then fold the long fins for the descent.
        double up = ambientPulse(u, 0, .19, .42) * gain;
        double dive = ambientPulse(u, .47, .67, .93) * gain;
        double surface = (waterEase(u / .41) - waterEase((u - .49) / .47)) * gain;
        f.lift = 36 * surface;
        f.level = .70 * surface;
        f.pitch = .43 * up - .48 * dive;
        f.beat = .25 * up - .51 * surface;
        f.pace = -.56 * surface + .21 * dive;
        f.fin = .64 * up - .74 * dive;
        f.curl = .26 * (up - dive);
        double breath = (u - .31) * ambientDuration(kind) / 1.45;
        if (breath > 0 && breath < 1 && gain > .5) f.breath = breath;
        break;
    }
    case 1: { // Present one eye, bank back to level, then push off the flukes.
        double look = ambientPulse(u, 0, .39, .71) * gain;
        double push = ambientPulse(u, .51, .74, 1) * gain;
        f.roll = .98 * look - .16 * push;
        f.front = .39 * look;
        f.slip = -.22 * look;
        f.lift = 9 * look;
        f.pitch = .19 * look - .13 * push;
        f.power = -.42 * look + .15 * push;
        f.beat = -.48 * look + .64 * push;
        f.pace = -.69 * look + .80 * push;
        f.fin = .44 * look - .42 * push;
        f.curl = -.27 * look + .30 * push;
        break;
    }
    case 2: { // Let the tail sink first. Keep a small corrective stroke while upright.
        double rest = (waterEase(u / .31) - waterEase((u - .67) / .33)) * gain;
        f.lift = 12 * rest + 2 * arc * sin(2 * angle);
        f.pitch = (1.51 + .035 * sin(angle)) * rest;
        f.level = rest;
        f.beat = -.79 * rest;
        f.power = -.81 * rest;
        f.pace = -.995 * rest;
        f.fin = -.36 * rest;
        f.curl = .22 * tip;
        break;
    }
    case 3: { // Look toward a friend, dip the melon twice, then tuck back in.
        double nod = ambientPulse(u, 0, .23, .49) + .78 * ambientPulse(u, .44, .67, 1);
        f.play = friends ? arc : 0;
        f.nod = side * (1.14 * nod * gain - .47 * arc);
        f.roll = side * (.46 * arc + .18 * tip);
        f.lift = side * (friends ? 14 : 8) * arc;
        f.pitch = side * (.22 * tip + .09 * nod * gain);
        f.front = (friends ? .47 : .23) * arc;
        f.slip = -.19 * tip;
        f.fin = .56 * tip;
        f.beat = .25 * tip;
        f.pace = -.39 * arc;
        break;
    }
    case 4: { // A wide bank toward the camera. Forward travel foreshortens with the body.
        f.lift = side * 47 * arc;
        f.pitch = side * .52 * tip;
        f.front = .89 * arc;
        f.slip = -.48 * tip;
        f.roll = side * .57 * arc;
        f.level = .63 * arc;
        f.pace = -.57 * arc;
        f.curl = .42 * tip;
        f.fin = .26 * arc;
        break;
    }
    case 5: { // Open on the rising stroke, strain, close before the tail accelerates.
        double skim = (waterEase((u - .08) / .24) - waterEase((u - .70) / .22)) * gain;
        f.lift = 17 * arc;
        f.mouth = (.81 - .12 * cos(3 * angle)) * skim;
        f.pitch = .15 * tip + .08 * skim;
        f.roll = .18 * tip;
        f.power = .07 * skim;
        f.beat = -.34 * skim;
        f.pace = -.48 * skim;
        f.fin = .29 * skim;
        break;
    }
    }
    return f;
}

// Wait until the group has arrived. Reserve every fourth visit for an
// existing signature and leave space before the five-minute rest.
static inline int ambientDue(AmbientCycle *a, double idle) {
    return !a->active && idle >= 45 && idle < 289;
}
static inline int ambientBegin(AmbientCycle *a, int kind, double side, int friends) {
    if (++a->visits == 4) {
        a->visits = 0;
        return 1;
    }
    a->elapsed = a->release = 0;
    a->active = kind + 1;
    a->side = side;
    a->friends = friends;
    return 0;
}
static inline void ambientStop(AmbientCycle *a) {
    AmbientFrame empty = {};
    a->frame = empty;
    a->active = 0;
    a->automaticSignature = a->muted = 0;
}
// Finish an automatic leap without jumping back to the swim path on input.
// Suppress its spray and dim the swimmer until it has settled.
static inline int ambientMute(AmbientCycle *a, int signature, int quiet) {
    if (!signature || !a->automaticSignature) a->automaticSignature = a->muted = 0;
    else if (!quiet) a->muted = 1;
    return a->muted;
}
static inline void ambientStep(AmbientCycle *a, int kind, double dt, int quiet) {
    if (!a->active) return;
    a->elapsed += dt;
    // Do not replay a gesture if the pointer moves away during its release.
    if (!quiet || a->release > 0) a->release += dt / (kind == 2 ? .85 : .62);
    double u = a->elapsed / ambientDuration(kind);
    if (u >= 1 || a->release >= 1 || a->active != kind + 1) {
        ambientStop(a);
        return;
    }
    a->frame = ambientSample(kind, u, a->side, a->friends, 1 - waterEase(a->release));
}
