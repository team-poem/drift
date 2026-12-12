// Cubic legs stay inside the visible rectangle. Crossings have a straight
// approach on each side so the tail clears the shared edge before banking.
static double randomUnit(void) { return arc4random_uniform(10001) / 10000.; }
static NSPoint blendPoint(NSPoint a, NSPoint b, double t) {
    return NSMakePoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);
}
static NSPoint onCurve(NSPoint *c, double t) {
    NSPoint a = blendPoint(c[0], c[1], t), b = blendPoint(c[1], c[2], t),
            d = blendPoint(c[2], c[3], t);
    return blendPoint(blendPoint(a, b, t), blendPoint(b, d, t), t);
}
- (void)roamFrom:(NSPoint)point {
    screenIndex = [self screenAt:point];
    sea = displays[screenIndex].safe;
    path[3] = point;
    path[2] = NSMakePoint(point.x + (right ? -90 : 90), point.y);
    pathU = 1;
    gateStage = 0;
    localLegs = 0;
    roamAngle = 0;
    next = -1;
    entering = NO;
}
- (void)planLeg {
    NSPoint a = path[3], v = NSMakePoint(a.x - path[2].x, a.y - path[2].y);
    double margin = 90 * base;
    NSRect area =
        NSInsetRect(sea, fmin(margin, sea.size.width * .2), fmin(margin, sea.size.height * .2));
    path[0] = a;
    pathU = 0;
    if (gateStage == 1) {
        path[3] = NSMakePoint(a.x + gateDelta.x * 2, a.y + gateDelta.y * 2);
        path[1] = blendPoint(a, path[3], .333);
        path[2] = blendPoint(a, path[3], .667);
        gateStage = 2;
        return;
    }
    if (gateStage == 2) {
        screenIndex = destination;
        sea = displays[screenIndex].safe;
        gateStage = 0;
        localLegs = 0;
        [self roamFrom:a];
        path[0] = a;
        pathU = 0;
        area =
            NSInsetRect(sea, fmin(margin, sea.size.width * .2), fmin(margin, sea.size.height * .2));
    }
    double d = fmax(1, hypot(v.x, v.y));
    path[1] = NSMakePoint(limit(a.x + v.x / d * 180, NSMinX(area), NSMaxX(area)),
                          limit(a.y + v.y / d * 180, NSMinY(area), NSMaxY(area)));
    if (localLegs >= 2) {
        Passage gate = {0};
        destination = -1;
        visits[screenIndex] = ++serial;
        for (int i = 0; i < countScreens; i++) {
            Passage candidate;
            if (i == screenIndex || !linkScreens(displays[screenIndex], displays[i], &candidate))
                continue;
            if (destination < 0 || visits[i] < visits[destination]) {
                gate = candidate;
                destination = i;
            }
        }
        if (destination >= 0) {
            double side = limit(gate.lo + (.18 + .64 * randomUnit()) * (gate.hi - gate.lo),
                                gate.lo + margin, gate.hi - margin);
            if (hasAlignment && alignment.side >= 0 && !gate.vertical)
                side = guideY;
            double advance = margin * gate.dir;
            gateDelta = gate.vertical ? NSMakePoint(0, advance) : NSMakePoint(advance, 0);
            NSPoint edge =
                gate.vertical ? NSMakePoint(side, gate.edge) : NSMakePoint(gate.edge, side);
            path[3] = NSMakePoint(edge.x - gateDelta.x, edge.y - gateDelta.y);
            path[2] = NSMakePoint(edge.x - 2 * gateDelta.x, edge.y - 2 * gateDelta.y);
            gateStage = 1;
            return;
        }
    }
    localLegs++;
    double dx = a.x < NSMidX(area) ? 1 : -1;
    if (fabs(a.x - NSMidX(area)) < area.size.width * .25)
        dx = right ? 1 : -1;
    double tx = limit(a.x + dx * (460 + randomUnit() * 760), NSMinX(area), NSMaxX(area));
    double f = a.y > NSMidY(area) ? .40 * randomUnit() : .6 + .4 * randomUnit();
    double ty = NSMinY(area) + f * area.size.height;
    path[3] = NSMakePoint(tx, ty);
    path[2] = NSMakePoint(tx - dx * fmin(240, .42 * fabs(tx - a.x)),
                          limit(ty + randomUnit() * 190 - 95, NSMinY(area), NSMaxY(area)));
}
- (NSPoint)roam:(double)dt {
    if (pathU >= 1)
        [self planLeg];
    NSPoint p = onCurve(path, pathU);
    double dist = dt * fmax(26 * rate, speed * 1.12);
    // Subdivide tight turns to keep the distance per frame bounded.
    for (int j = 0; j < 12 && dist > 0 && pathU < 1; j++) {
        double du = fmin(.01, 1 - pathU);
        NSPoint trial = onCurve(path, pathU + du);
        double n = hypot(trial.x - p.x, trial.y - p.y);
        pathU += du * fmin(1, dist / fmax(.0001, n));
        dist -= n;
        p = onCurve(path, pathU);
    }
    NSPoint ahead = onCurve(path, fmin(1, pathU + .015));
    double dx = ahead.x - p.x, dy = ahead.y - p.y;
    if (fabs(dx) > .15 && game != 2 && game != 4)
        right = dx > 0;
    double angle = (right ? 1 : -1) * limit(atan2(dy, fabs(dx)) * .8, -.8, .8);
    roamAngle += (angle - roamAngle) * fmin(1, dt * 5);
    pitch = roamAngle;
    return p;
}
