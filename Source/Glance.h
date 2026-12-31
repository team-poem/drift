#pragma once
#include <stdint.h>
#include <math.h>
#include "AgentActivity.h"

// One observed percentage per minute. Never retain a transcript or account ID.
typedef struct { int64_t date; int left; } DriftPoint;
typedef struct {
    int64_t reset, last, changed;
    int minutes, count;
    DriftPoint points[31];
} DriftTrend;
static inline void driftObserve(DriftTrend *t, int minutes, int64_t reset, int left,
                                int64_t stamp, int64_t now) {
    if (minutes <= 0 || reset <= now || left < 0 || left > 100 || stamp <= 0 ||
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
static inline int driftQuotaStale(int64_t stamp, int64_t now) {
    return stamp <= 0 || now - stamp >= 600;
}
static inline int64_t driftForecast(const DriftTrend *t, int minutes, int64_t reset, int left,
                                    int64_t now) {
    if (t->minutes != minutes || t->reset != reset || left <= 0 || t->count < 3 ||
        t->points[t->count - 1].left != left || driftQuotaStale(t->changed, now) || now < t->last) return 0;
    int drops = 0, used = t->points[0].left - left;
    for (int i = 1; i < t->count; ++i) drops += t->points[i].left < t->points[i - 1].left;
    int64_t span = t->last - t->points[0].date;
    if (drops < 2 || used < 3 || span < 300) return 0;
    int64_t remaining = left * span / used - (now - t->last);
    return remaining > 0 && remaining < reset - now ? remaining : 0;
}

// A weekly limit can move into the first slot when the shorter limit resets.
// Match the window, not its position. Discard history for missing windows.
typedef struct { DriftTrend series[3]; } DriftTrends;
static inline void driftObserveWindow(DriftTrends *trends, int index, int minutes, int64_t reset,
                                      int left, int64_t stamp, int64_t now) {
    if (index < 0 || index >= 3) return;
    DriftTrend *current = &trends->series[index];
    if (current->minutes != minutes || current->reset != reset) {
        DriftTrend *match = 0;
        for (int j = index + 1; j < 3; ++j) {
            DriftTrend *other = &trends->series[j];
            if (other->minutes == minutes && other->reset == reset && other->count) {
                match = other;
                break;
            }
            // A shorter window may have just returned. Keep the weekly
            // series available for the next call instead of overwriting it.
            if (current->count && current->minutes != minutes &&
                (!other->count || other->reset <= now)) match = other;
        }
        if (match) {
            DriftTrend swap = *current;
            *current = *match;
            *match = swap;
        }
    }
    driftObserve(current, minutes, reset, left, stamp, now);
}
static inline void driftTrimWindows(DriftTrends *trends, int count) {
    for (int i = count; i >= 0 && i < 3; ++i) trends->series[i].count = 0;
}
static inline int64_t driftWindowForecast(const DriftTrends *trends, int minutes, int64_t reset,
                                          int left, int64_t now) {
    for (int i = 0; i < 3; ++i) {
        const DriftTrend *t = &trends->series[i];
        if (t->count && t->minutes == minutes && t->reset == reset)
            return driftForecast(t, minutes, reset, left, now);
    }
    return 0;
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

typedef struct {
    int kind;
    double start, until, duration;
    int working;
    double workSince, sampled, frame, depth;
} DriftReaction;
typedef struct { double beat, pace, fin, roll, nod, curl, bubble, rise; } DriftGesture;

// An approval can mask a second session. Provider hooks have no session count.
static inline int driftHasWork(DriftActivitySummary s) {
    return s.working > 0 || s.state == DriftWorking;
}
// An older parallel reply can become visible when the last worker expires.
static inline int driftNewSignal(DriftActivitySummary s, int previous, double lastReply) {
    if (s.state == DriftCompleted) return s.completed > lastReply ? s.state : DriftQuiet;
    return s.state != previous ? s.state : DriftQuiet;
}
// Both hosts sample once a second. Don't count a suspended sampler as work.
// All times here use the animation clock, never the log's wall clock.
static inline void driftSampleWork(DriftReaction *r, int working, double now) {
    if (now < r->sampled || now - r->sampled > 4) {
        r->working = 0;
        r->depth = 0;
    }
    if (working && !r->working) r->workSince = now;
    if ((!working && r->kind == 6) || (working && r->kind == 7)) r->kind = 0;
    r->working = working;
    r->sampled = now;
}
// Never queue a cue behind a turn, typing or focus time.
static inline void driftReact(DriftReaction *r, int event, double now, int quiet) {
    if (!quiet || !event || now < r->until || (event == 7 && r->working)) return;
    // Another provider joining the same dive must not restart the cooldown.
    if (event == 6 && r->working && now > r->workSince) return;
    r->start = now;
    r->until = now + 15;
    r->duration = event == 7 && r->depth > 0 ? 5 : 1.65;
    r->kind = event;
}
static inline DriftGesture driftGesture(DriftReaction *r, double now, int quiet) {
    DriftGesture out = {};
    double dt = fmax(0, fmin(1, now - r->frame));
    r->frame = now;
    if (!quiet) {
        r->kind = 0;
        r->depth = 0;
        return out;
    }
    if (r->working && (now < r->sampled || now - r->sampled > 4)) r->working = 0;
    // Ease down over five seconds, then hold. A real reply crests as the
    // swimmer comes back up. A lost signal only returns to the original lane.
    if (r->working && now - r->workSince > 30)
        r->depth = fmin(1, r->depth + fmin(dt, now - r->workSince - 30) / 5);
    else
        r->depth = fmax(0, r->depth - dt / 2.5);
    out.rise = -3 * r->depth * r->depth * (3 - 2 * r->depth);
    if (!r->kind) return out;
    double x = (now - r->start) / r->duration;
    if (x < 0 || x >= 1) { r->kind = 0; return out; }
    double a = sin(x * 3.141592654);
    a *= a;
    double wave = a * sin(x * 6.283185307);
    if (r->kind == 6) out.rise = fmin(out.rise, -a);
    if (r->kind == 7) out.rise += a;
    switch (r->kind) {
    case 1: out.bubble = x; out.fin = .20 * a; break;
    case 2: case 6: out.beat = .24 * a; out.pace = .13 * a; out.curl = .24 * wave; break;
    case 3: out.roll = .32 * wave; out.fin = .42 * a; break;
    case 4: case 7: out.nod = .23 * wave; out.fin = .32 * a; break;
    case 5: case 8: out.pace = -.18 * a; out.nod = -.11 * a; break;
    }
    return out;
}
