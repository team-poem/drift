#pragma once
#include "LivingOcean.h"
#include <string.h>

// Short-lived, unordered activity cells. The route planner never needs a list
// of input events, a window identity, or the contents of a selection.
enum { WorkCellCount = 12 };
typedef struct { double x, y, heat; } WorkCell;
typedef struct {
    WorkCell cells[WorkCellCount];
    double sampled, x, y;
    int started, down, dragging;
} WorkArea;

static inline void workMark(WorkArea *a, double x, double y, double amount) {
    x = floor(x / 48) * 48 + 24;
    y = floor(y / 48) * 48 + 24;
    WorkCell *slot = a->cells;
    for (int i = 0; i < WorkCellCount; ++i) {
        WorkCell *cell = a->cells + i;
        if (cell->x == x && cell->y == y) {
            cell->heat = fmin(1, cell->heat + amount);
            return;
        }
        if (cell->heat < slot->heat) slot = cell;
    }
    slot->x = x;
    slot->y = y;
    slot->heat = amount;
}

// Use the host's existing animation clock. A stationary pointer doesn't
// refresh a cell. A button transition is sampled even between regular ticks.
static inline void workSample(WorkArea *a, double now, double x, double y, int down) {
    double dt = now - a->sampled;
    if (dt < 0 || dt >= 20) memset(a, 0, sizeof(*a));
    if (a->started && dt < .1 && down == a->down) return;
    for (int i = 0; i < WorkCellCount; ++i) {
        WorkCell *cell = a->cells + i;
        if (cell->heat == 0) continue;
        cell->heat -= dt / 20;
        if (cell->heat <= 0) cell->x = cell->y = cell->heat = 0;
    }
    x = round(x / 8) * 8;
    y = round(y / 8) * 8;
    int moved = a->started && (x != a->x || y != a->y);
    if (moved && a->down) {
        // Even a short selection may start and end between regular ticks.
        // Fill the swept segment, including the release point.
        int steps = (int)fmin(10, ceil(hypot(x - a->x, y - a->y) / 48));
        for (int i = 0; i <= steps; ++i) {
            double t = (double)i / steps;
            workMark(a, a->x + (x - a->x) * t, a->y + (y - a->y) * t, 1);
        }
        a->dragging = 1;
    } else if (down && a->dragging) {
        workMark(a, x, y, 1);
    } else if (moved && !down) {
        workMark(a, x, y, .24);
    }
    a->x = x;
    a->y = y;
    a->sampled = now;
    a->started = 1;
    a->down = down;
    if (!down) a->dragging = 0;
}

// One pass through a cell carries too little weight to change a route.
static inline double workActivity(const WorkArea *a, double x, double y, double w, double h) {
    double heat = 0;
    for (int i = 0; i < WorkCellCount; ++i) {
        const WorkCell *cell = a->cells + i;
        if (cell->x >= x && cell->x < x + w && cell->y >= y && cell->y < y + h)
            heat = fmax(heat, cell->heat);
    }
    return heat > .25 ? heat : 0;
}

typedef struct { double forward, up; } WorkLead;

// Respect the real pointer first, including attempts to pet or click the
// swimmer. A recently busy cell can use the same damped detour when clear.
static inline WorkLead workAhead(const WorkArea *a, double x, double y, double heading,
                                 double upSign, double mouseX, double mouseY, double scale,
                                 int passing, int visiting) {
    WorkLead lead = {(mouseX - x) * heading, (mouseY - y) * upSign};
    double reach = oceanReach(scale), clear = oceanClearance(scale);
    // The visit ends short of a stationary pointer. Keep avoiding other
    // busy cells. Any new pointer input cancels the visit before this call.
    if (visiting && lead.forward > 56 * scale + 64) lead.forward = reach;
    if (fabs(lead.forward) < reach && fabs(lead.up) < clear) return lead;
    double nearest = reach;
    for (int i = 0; i < WorkCellCount; ++i) {
        const WorkCell *cell = a->cells + i;
        if (cell->heat <= .25) continue;
        double forward = (cell->x - x) * heading, up = (cell->y - y) * upSign;
        if ((!passing && forward <= oceanLead(scale)) || fabs(forward) >= nearest ||
            fabs(up) >= clear) continue;
        nearest = fabs(forward);
        lead.forward = forward;
        lead.up = up;
    }
    return lead;
}

// Keep the incoming tangent and horizontal range. Try alternative depths
// only when planning a new local leg, never in the middle of a crossing.
// A straight desktop segment uses coincident controls at either end.
static inline double workRouteY(const WorkArea *a, double scale, double low, double high,
                                double x0, double y0, double x1, double y1,
                                double x2, double y2, double x3, double y3) {
    double span = high - low;
    if (span <= 0) return y3;
    double options[] = {y3, fmax(low, y3 - .35 * span), fmin(high, y3 + .35 * span), low, high};
    double best = y3, cost = 1e9;
    for (int i = 0; i < 5; ++i) {
        double end = options[i], bend = fmin(high, fmax(low, y2 + end - y3));
        double risk = .3 * fabs(end - y3) / span;
        for (int j = 2; j <= 12; ++j) {
            double t = j / 12., u = 1 - t;
            double x = u*u*u*x0 + 3*u*u*t*x1 + 3*u*t*t*x2 + t*t*t*x3;
            double y = u*u*u*y0 + 3*u*u*t*y1 + 3*u*t*t*bend + t*t*t*end;
            for (int k = 0; k < WorkCellCount; ++k) {
                const WorkCell *cell = a->cells + k;
                if (cell->heat <= .25) continue;
                double dx = (x - cell->x) / (80 + 80 * scale);
                double dy = (y - cell->y) / (62 + 48 * scale);
                risk += cell->heat * fmax(0, 1 - dx*dx - dy*dy);
            }
        }
        if (risk < cost) {
            best = end;
            cost = risk;
            if (cost == 0) break;
        }
    }
    return best;
}
