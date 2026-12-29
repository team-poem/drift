#pragma once
#include "Steering.h"

// Pull the existing phase clock towards the chase tempo. Keeping the clock
// continuous lets the tail finish its current beat on launch and on arrival.
static inline double feedingRate(int kind, double phase, double cruise, double drive,
                                 double reach, int reduced) {
    if (drive <= 0) return cruise;
    static const double fast[] = {8.7, 11.6, 7.4, 10.8, 12.2, 7.8};
    static const double push[] = {.12, .17, .19, .11, .05, .09};
    double downstroke = kind < 4 ? cos(phase - .28) : cos(2 * phase - .4);
    double pace = fast[kind] * (1 + push[kind] * downstroke);
    double burst = fmax(cruise + .7, pace);
    return cruise + drive * (reduced ? .35 : 1) * ((1 - .23 * reach) * burst - cruise);
}

typedef struct {
    double power, curl, fin, nod, roll, flex, sweep, kick, gape;
} FeedingStroke;

// Amplitudes here are relative to the current cruising pose, including any
// bank or slope. The jaw opens on approach, then closes on its own clock.
static inline FeedingStroke feedingStroke(int kind, double phase, double drive, double reach,
                                          double bite, double front, double power, int reduced) {
    static const double close[] = {.34, .19, .28, .24, .17, .39};
    static const double strength[] = {1.25, 1.28, 1.17, 1.18, 1.29, 1.23};
    static const double lead[] = {.84, .51, 1.18, .65, .53, .78};
    FeedingStroke f = {};
    double lateral = fmax(0, 1 - front * front);
    double show = reduced ? .32 : 1;
    double swallow = 0;
    double gape = reach;
    if (kind == 0 || kind == 5) gape = reach * (1.75 - .75 * reach);
    if (kind == 1 || kind == 4) gape = reach * reach;
    if (bite >= 0 && bite < .52) {
        double release = waterEase((bite - .02) / close[kind]);
        double snap = waterEase(bite / .06);
        gape = (1 - release) * (gape + (1 - gape) * snap);
        swallow = release * waterEase((.52 - bite) / .24);
    }
    f.gape = fmax(0, fmin(1, gape * (1 - waterEase((front - .12) / .52))));
    double take = f.gape * show;
    double stop = swallow * lateral * show;
    double run = drive * lateral * (1 - .46 * f.gape) * show;
    double stem = run * sin(phase);
    double tips = run * sin(phase - lead[kind]);
    double shoulder = run * sin(phase + .64);
    f.power = (strength[kind] - power) * run - .22 * power * take;
    switch (kind) {
    case 0: // The long flippers streamline for the lunge and flare at capture.
        f.fin = -.48 * run + .75 * take - .31 * stop;
        f.sweep = .74 * run - .57 * take;
        f.flex = .26 * shoulder - .28 * take + .16 * stop;
        f.kick = .35 * tips + .42 * stop;
        f.roll = .12 * shoulder;
        break;
    case 1: // The trunk stays braced. The stock and the flukes unload in sequence.
        f.roll = .18 * shoulder - .11 * take;
        f.fin = -.46 * run + .34 * take;
        f.flex = .23 * stem - .22 * take + .19 * stop;
        f.kick = .50 * tips + .28 * stop;
        f.sweep = .60 * run - .27 * stop;
        break;
    case 2: // Let the heavy flukes trail the back through the braking stroke.
        f.curl = .19 * shoulder + .17 * stop;
        f.flex = .21 * shoulder - .19 * take;
        f.kick = .54 * tips;
        f.fin = -.41 * run + .55 * take;
        f.sweep = .39 * run;
        break;
    case 3: // A flexible neck dips, then lifts as the short flippers brake.
        f.nod = .32 * shoulder - .57 * take + .50 * stop;
        f.roll = .16 * stem;
        f.fin = .36 * tips + .62 * take;
        f.sweep = .45 * run - .36 * take;
        f.flex = .33 * shoulder - .16 * take;
        f.kick = .28 * tips + .21 * stop;
        break;
    case 4: // A stiff shoulder and narrow, fast oscillations at the tail.
        f.roll = .16 * shoulder - .09 * take;
        f.curl = .19 * stem;
        f.flex = .11 * tips;
        f.fin = -.67 * run + .48 * take;
        f.sweep = -.33 * run + .31 * stop;
        break;
    case 5: // A broader wave carries the spotted flank into a long filter pass.
        f.roll = .24 * shoulder;
        f.curl = .19 * shoulder + .14 * stem;
        f.flex = .14 * tips;
        f.fin = -.38 * run + .59 * take;
        f.sweep = .33 * tips + .42 * stop;
        break;
    }
    return f;
}
