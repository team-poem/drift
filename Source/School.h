#pragma once
#include "Steering.h"

// Swimmer IDs are species indices. Slots in SwimParty follow discovery order.
typedef struct { double bearing, radius, size, beat, lag, opening; } FriendGait;
static inline FriendGait friendGait(int id) {
    static const FriendGait gaits[] = {
        {3.08, 1.03, .95, 2.18, .24, 0},     // Jellyfish
        {-2.39, .98, 1.06, 3.14, .17, -.36}, // Turtle
        {1.40, 1.08, 1.17, 2.60, .13, 0},    // Manta
        {2.22, .90, .88, 6.14, .06, 0},      // Clownfish
        {-.58, 1.10, 1.12, 3.73, .10, .36},  // Squid
        {-1.50, 1, .94, 3.39, .20, .65},     // Anglerfish
        {.39, .96, .92, 2.46, .27, .45}     // Nautilus
    };
    return gaits[id];
}

// Give the newcomer room to enter without displacing a fully visible friend.
static inline double schoolShare(const SwimParty *p, int a, int b) {
    double first = partyOpacity(p, a), second = partyOpacity(p, b);
    return first + second > 0 ? second / (first + second) : .5;
}

enum { SchoolPass = 1, SchoolCircle, SchoolDuet };
typedef struct {
    double elapsed, duration, next, release, nod, turn;
    double familiarity, echoTilt, echoBeat;
    int mode, slot, count, side, direction, temper, crowded;
} SchoolCycle;

static inline double schoolPulse(double u, double a, double b, double c) {
    return waterEase((u - a) / (b - a)) - waterEase((u - b) / (c - b));
}

// Signal each visitor once after fading in. A shared day is recorded
// only on arrival, without polling the calendar on every frame.
static inline int schoolArrivals(SwimParty *p, int invited) {
    if (p->idle < 3) p->observed = 0;
    p->observed &= p->mask;
    int arrived = 0;
    if (p->idle < 4 || p->idle >= 300) return 0;
    int waiting = invited & p->mask & ~p->observed;
    for (int i = 0; waiting && i < 8; ++i)
        if ((waiting & (1 << i)) && p->alpha[i] >= 1) arrived |= 1 << i;
    p->observed |= arrived;
    return arrived;
}
static inline void schoolVisit(SwimParty *p, int slot, int days) {
    if (slot >= 0 && slot < 8) p->visits[slot] = days;
}
static inline double schoolFamiliarity(const SwimParty *p, int slot) {
    return waterEase((p->visits[slot] - 1.) / 6.);
}

// The older whale leads a small rise and dip. By their seventh shared
// swimming day the younger one follows almost on the same beat.
static inline void schoolLesson(SchoolCycle *s, const SwimParty *p, int partnerLeads, int quiet) {
    if (!(p->mask & 128) || !quiet || p->idle < 6 || p->idle >= 300 || p->alpha[7] < 1) return;
    double t = fmod(p->idle - 6, 53.);
    if (t >= 5) return;
    double familiarity = schoolFamiliarity(p, 7);
    double delay = .84 - .67 * familiarity;
    double follow = (schoolPulse(t - delay, 0, .96, 1.96) -
                     .82 * schoolPulse(t - delay, 1.96, 2.8, 4.1)) * (.72 + .28 * familiarity);
    double lead = schoolPulse(t, 0, .96, 1.96) - .82 * schoolPulse(t, 1.96, 2.8, 4.1);
    s->nod = .16 * (partnerLeads ? follow : lead);
    // The partner already inherits part of the active whale's pitch.
    s->echoTilt = .20 * (partnerLeads ? lead : follow) - .65 * s->nod;
    s->echoBeat = .24 * (partnerLeads ? lead : follow);
}

static inline int schoolAnniversary(int days) {
    return days >= 365 ? 3 : days >= 100 ? 2 : days >= 30 ? 1 : 0;
}
// Once per break, shape the existing tail beat without moving the whale
// across the desktop or adding an effect. Rest and input cancel it.
static inline double schoolAnniversaryBeat(int stage, double idle) {
    if (!stage || idle < 10 || idle >= 17) return 0;
    double a = schoolPulse(idle, 10, 10.7, 11.6);
    double b = schoolPulse(idle, 11.6, 12.2, 13.1);
    if (stage == 1) return .32 * (a + b);
    if (stage == 2) return .34 * a - .48 * schoolPulse(idle, 11.6, 13.2, 16.8);
    return .38 * a - .40 * b + .33 * schoolPulse(idle, 13.1, 14, 15.6);
}

// Start one exchange at a time. Use arrival order so a selection of seven
// doesn't always give the same friend the first turn. No extra timers.
static inline void schoolStep(SchoolCycle *s, const SwimParty *party, int temper,
                              double heading, double dt, int quiet) {
    int mask = party->mask & 127;
    if (!mask || party->idle >= 300 || (party->mask & 128)) {
        SchoolCycle empty = {};
        *s = empty;
        return;
    }
    // Input stops the whale's gesture immediately. Keep the visitor's pose
    // through the short fade so a backwards-facing fish doesn't flip in place.
    if (party->idle < 3) {
        s->nod = 0;
        return;
    }
    if (!s->mode) {
        if (!s->next) s->next = 5;
        if (!quiet || fabs(heading) < .96 || party->idle < s->next || party->idle > 288) return;
        int n = 0;
        for (int i = 0; i < 7; ++i) n += !!(mask & (1 << i));
        int slot = party->order[s->count % n];
        if (!(mask & (1 << slot)) || partyOpacity(party, slot) < .99) return;
        static const int top[] = {1, -1, 1, 1, -1, -1, 1};
        s->slot = slot;
        s->direction = heading > 0 ? 1 : -1;
        s->side = top[slot];
        s->crowded = n > 2;
        s->temper = temper;
        int turn = s->count++;
        s->familiarity = schoolFamiliarity(party, slot);
        int greet = turn || party->visits[slot] >= 3;
        s->mode = turn % 3 == 2 ? SchoolCircle : greet && turn % 3 == 0 ? SchoolDuet : SchoolPass;
        double rate = temper == 1 ? 1.10 : temper == 2 ? .91 : 1;
        s->duration = rate * (s->mode == SchoolPass ? 4.3 : s->mode == SchoolDuet ? 5.8 : 9.2);
        s->elapsed = s->release = s->turn = 0;
        double delay = turn == 0 ? 8 : turn == 1 ? 11 : turn == 2 ? 21 : 35 * rate + slot;
        s->next = party->idle + delay;
    }
    if (!quiet || !(mask & (1 << s->slot)) || s->release > 0)
        s->release += dt / .86;
    else
        s->elapsed += dt;
    s->nod = 0;
    if (s->release >= 1 || s->elapsed >= s->duration) {
        s->mode = 0;
        return;
    }
    if (s->mode == SchoolDuet) {
        // The whale looks over first. Its friend replies, then they dip together.
        double u = s->elapsed / s->duration;
        s->nod = s->side * (.084 * schoolPulse(u, 0, .17, .36) -
                             .072 * schoolPulse(u, .52, .69, .91)) * (1 - waterEase(s->release));
    }
}

typedef struct { double arc, reach, tilt, beat, glance; } SchoolStroke;
static inline SchoolStroke schoolStroke(const SchoolCycle *s, int slot, int id, double heading,
                                         double slope, double glide) {
    SchoolStroke f = {};
    FriendGait g = friendGait(id);
    // A descent reaches the whale first, then the quick fish and the ray,
    // and finally the drifters. Keep the delay local to the whale's ellipse.
    double lag = heading * tanh(3.1 * (glide - slope));
    f.arc = .24 * lag * cos(g.bearing);
    f.reach = .19 * lag * sin(g.bearing);
    f.tilt = -.16 * lag;
    if (!s->mode || s->slot != slot) return f;
    const double pi = 3.141592653589793;
    double u = s->elapsed / s->duration;
    double gain = 1 - waterEase(s->release);
    double crest = .5 - .5 * cos(2 * pi * u);
    double wave = sin(2 * pi * u) * crest;
    double direction = -s->direction * s->side;
    double strength = s->temper == 1 ? .80 : s->temper == 2 ? 1.10 : 1;
    if (s->mode == SchoolPass) {
        // Pass above or below the shoulder, then fall back into the wake.
        double ahead = s->direction * cos(g.bearing);
        double pass = ahead > .28 ? -1 : 1;
        double distance = s->crowded ? .41 : .98 + .69 * fabs(ahead);
        f.arc += gain * strength * direction * pass * distance * crest;
        f.reach += gain * .13 * crest;
        f.tilt += gain * .24 * s->side * wave;
        f.glance = gain * .29 * crest;
        f.beat = gain * .70 * wave;
    } else if (s->mode == SchoolCircle) {
        // A lone visitor can go all the way around. With a full school, trace
        // a smaller ellipse in its own lane so it needn't push through the others.
        double angle = 2 * pi * (u - sin(2 * pi * u) / (2 * pi));
        if (s->crowded) {
            f.arc += gain * direction * .40 * sin(angle);
            f.reach += gain * .19 * (1 - cos(angle));
        } else {
            // An interruption takes the shorter arc home even late in a lap.
            double arc = angle > pi ? angle - 2 * pi : angle;
            f.arc += gain * direction * arc;
            f.reach += gain * .10 * crest;
        }
        f.tilt += gain * .37 * s->side * cos(g.bearing + direction * angle) * crest;
        f.glance = gain * .42 * crest;
        f.beat = gain * .65 * sin(angle);
    } else {
        double reply = schoolPulse(u + .11 * s->familiarity, .19, .33, .50);
        double dip = schoolPulse(u, .50 + .22 * g.lag, .69 + .22 * g.lag, .96);
        f.arc += gain * direction * (s->crowded ? .27 : .56) * crest;
        f.reach += gain * (.13 * dip - .13 * reply);
        f.tilt -= gain * s->side * (.45 * reply + .32 * dip);
        f.glance = gain * (.38 * reply + .12 * dip);
        f.beat = gain * (.56 * reply + .40 * dip);
    }
    return f;
}

// In a tight orbit the local stream can briefly outrun the whale. Bank
// through the front view instead of drifting backwards with a rigid profile.
static inline double schoolFacing(SchoolCycle *s, int slot, double heading, double glide,
                                  double speed, double dt) {
    if (!s->mode || s->slot != slot || s->crowded || s->mode == SchoolDuet) return heading;
    double u = s->elapsed / s->duration;
    double sideways = waterEase((-heading * glide - speed + 12) / 40);
    double limit = fmax(0, dt * 2.3);
    s->turn += fmax(-limit, fmin(limit, (sideways - s->turn) * (1 - exp(-dt * 7))));
    double weight = waterEase(u / .16) * waterEase((1 - u) / .2) * (1 - waterEase(s->release));
    return heading * cos(3.141592653589793 * s->turn * weight);
}
