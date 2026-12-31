#pragma once
#include "LivingOcean.h"

// Replace a local leg, never a display crossing or a chase. All coordinates
// are relative to the current safe frame in the host's orientation.
enum { CourseRoam, CourseEdge, CourseVisit };
typedef struct {
    double x, y, fromX, fromY, wait, cooldown, side, glance, age;
    unsigned count;
    int mode;
} SwimCourse;

// Return 1 for a new leg, -1 to resume roaming and 0 to keep the route.
static inline int coursePlan(SwimCourse *c, double dt, uint32_t session, double x, double y,
                             double mx, double my, double width, double height, double scale,
                             double heading, double speed, double keyTime, double idle, int bond, int local,
                             int visit, int pointer, int arrived) {
    c->cooldown = fmax(0, c->cooldown - dt);
    if (idle < 3) c->wait = 0;
    if (c->mode == CourseVisit) {
        c->age += dt;
        if (visit && local && pointer && bond >= 15 && idle >= 3 && !arrived && c->age < 16)
            return 0;
        c->mode = CourseRoam;
        c->x = c->y = 0;
        return -1;
    }
    double padX = fmin(width * .23, 60 * scale + 12);
    double padY = fmin(height * .23, 42 * scale + 16);
    if (c->mode == CourseEdge && (!local || keyTime <= .25)) {
        c->mode = CourseRoam;
        return -1;
    }
    if (!local) return 0;
    if (keyTime >= 3 || c->mode == CourseEdge) {
        if (c->mode == CourseEdge && !arrived) return 0;
        if (c->mode != CourseEdge) {
            c->side = y < height * .5 ? -1 : 1;
            double nearest = c->side < 0 ? padY : height - padY;
            double ahead = (mx - x) * heading;
            if (pointer && fabs(y - height * .5) < .17 * height &&
                ahead > -padX && ahead < fmin(.6 * width, 2 * height) &&
                fabs(my - nearest) < 50 * scale + 42) c->side *= -1;
        }
        c->mode = CourseEdge;
        c->fromX = x;
        c->fromY = y;
        c->y = c->side < 0 ? padY : height - padY;
        double dir = heading >= 0 ? 1 : -1;
        double run = fmin(width * .60, fmax(230 * scale, fabs(c->y - y) * .97));
        double room = dir > 0 ? width - padX - x : x - padX;
        if (room < fmin(run * .49, width * .2)) {
            dir = -dir;
            room = dir > 0 ? width - padX - x : x - padX;
        }
        c->x = x + dir * fmin(room, fabs(c->y - y) < 10 ? width : run);
        return 1;
    }
    if (!visit || !pointer || idle < 3 || c->cooldown || bond < 15 || fabs(heading) < .99)
        return 0;
    if (!c->wait) {
        unsigned r = oceanMix(session + 0x9e3779b9u * ++c->count);
        c->wait = 12 - .07 * bond + (r % 9);
    }
    c->wait = fmax(.001, c->wait - dt);
    if (c->wait > .001) return 0;
    // One fixed waypoint, never a pursuit. Keep the whole sprite clear of
    // the pointer even at its closest and largest.
    double sign = copysign(1, heading);
    double gap = 84 + 66 * scale;
    double travel = (mx - x) * sign - gap;
    if (travel < 82 || travel > 480 || fabs(my - y) > fmin(310, 1.35 * travel)) return 0;
    double side = y < my ? -1 : 1;
    c->x = mx - sign * gap;
    c->y = fmax(padY, fmin(height - padY, my + side * (25 + scale * 18)));
    if (c->x < padX || c->x > width - padX ||
        hypot(travel, c->y - y) > 10 * fmax(13, speed)) return 0;
    c->fromX = x;
    c->fromY = y;
    c->mode = CourseVisit;
    c->cooldown = 135 - .5 * bond;
    c->age = c->wait = 0;
    return 1;
}

static inline void courseExpression(SwimCourse *c, OceanFrame *f, double x, double y, double dt,
                                    double scale, int quiet) {
    double target = 0;
    if (quiet && c->mode == CourseVisit) {
        double left = hypot(c->x - x, c->y - y);
        target = waterEase(1 - left / (114 * scale + 32)) * waterEase(c->age / .8);
    }
    c->glance = oceanFollow(c->glance, target, target > 0 ? 4 : 3.6, dt);
    double a = c->glance;
    if (a < .001) return;
    f->front += (1 - f->front) * .43 * a;
    f->fin += .56 * a;
    f->nod += .63 * a;
    f->roll += .18 * a;
    f->pace -= .34 * a * (1 + f->pace);
    f->beat -= .22 * a * (1 + f->beat);
}
