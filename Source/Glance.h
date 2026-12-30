#pragma once
#include <stdint.h>
#include <math.h>

// One observed percentage per minute. Never retain a transcript or account ID.
typedef struct { int64_t date; int left; } DriftPoint;
typedef struct {
    int64_t reset, last, changed;
    int minutes, count;
    DriftPoint points[31];
} DriftTrend;
static inline void driftObserve(DriftTrend *t, int minutes, int64_t reset, int left,
                                int64_t stamp, int64_t now) {
    if (!minutes || reset <= now || left < 0 || left > 100 || stamp <= 0 ||
        stamp > now + 5 || now - stamp > 900) {
        t->count = 0;
        return;
    }
    if (t->count && (t->reset != reset || t->minutes != minutes || stamp < t->last ||
                     stamp - t->last > 900 || left > t->points[t->count - 1].left))
        t->count = 0;
    if (t->count && stamp == t->last && left == t->points[t->count - 1].left) return;
    t->minutes = minutes;
    t->reset = reset;
    t->last = stamp;
    if (!t->count || left != t->points[t->count - 1].left) t->changed = stamp;
    while (t->count && stamp - t->points[0].date > 1800) {
        for (int i = 1; i < t->count; i++) t->points[i - 1] = t->points[i];
        --t->count;
    }
    if (t->count && t->points[t->count - 1].date / 60 == stamp / 60) --t->count;
    if (t->count < 31) {
        DriftPoint point = {stamp, left};
        t->points[t->count++] = point;
    }
}
static inline int64_t driftForecast(const DriftTrend *t, int minutes, int64_t reset, int left,
                                    int64_t now) {
    if (t->minutes != minutes || t->reset != reset || left <= 0 || t->count < 3 ||
        t->points[t->count - 1].left != left || now - t->changed > 600 || now < t->last) return 0;
    int drops = 0, used = t->points[0].left - left;
    for (int i = 1; i < t->count; ++i) drops += t->points[i].left < t->points[i - 1].left;
    int64_t span = t->last - t->points[0].date;
    if (drops < 2 || used < 3 || span < 300) return 0;
    int64_t remaining = left * span / used - (now - t->last);
    return remaining > 0 && remaining < reset - now ? remaining : 0;
}

static inline int driftSignalPriority(int state) {
    const int order[] = {0, 1, 3, 5, 2, 4};
    return state > 0 && state <= 5 ? order[state] : 0;
}
static inline unsigned driftGlyph(int signal, int y) {
    static const uint8_t marks[][7] = {
        {0}, {0,0,14,14,14,0,0}, {0,4,4,5,21,21,21}, {12,12,12,12,0,12,12},
        {0,1,3,6,28,8,0}, {0,17,27,14,27,17,0},
        {0,0,14,27,14,0,0}, {4,14,31,4,4,4,4}, {17,17,17,10,4,4,4},
        {31,17,17,17,21,31,0}, {31,21,21,17,21,31,0},
        {0,0,17,27,14,4,0}
    };
    return signal >= 0 && signal < 12 && y >= 0 && y < 7 ? marks[signal][y] : 0;
}

// Never queue a cue behind a turn, typing or focus time.
typedef struct { int kind; double start, until; } DriftReaction;
typedef struct { double beat, pace, fin, roll, nod, curl, bubble; } DriftGesture;
static inline void driftReact(DriftReaction *r, int event, double now, int quiet) {
    if (!quiet || !event || now < r->until) return;
    r->start = now;
    r->until = now + 15;
    r->kind = event;
}
static inline DriftGesture driftGesture(DriftReaction *r, double now, int quiet) {
    DriftGesture out = {0,0,0,0,0,0,0};
    double x = (now - r->start) / 1.65;
    if (!r->kind || !quiet || x < 0 || x >= 1) { r->kind = 0; return out; }
    double a = sin(x * 3.141592654);
    a *= a;
    double wave = a * sin(x * 6.283185307);
    switch (r->kind) {
    case 1: out.bubble = x; out.fin = .20 * a; break;
    case 2: case 6: out.beat = .24 * a; out.pace = .13 * a; out.curl = .24 * wave; break;
    case 3: out.roll = .32 * wave; out.fin = .42 * a; break;
    case 4: case 7: out.nod = .23 * wave; out.fin = .32 * a; break;
    case 5: case 8: out.pace = -.18 * a; out.nod = -.11 * a; break;
    }
    return out;
}
