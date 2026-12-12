// All geometry uses AppKit desktop points. Backing scale belongs to each window.
typedef struct {
    NSRect frame, safe;
} Display;
typedef struct {
    BOOL vertical;
    double edge, lo, hi, dir;
    BOOL calibrated;
    double crossingY;
} Passage;
static double limit(double v, double lo, double hi) {
    return hi < lo ? (lo + hi) * .5 : fmin(hi, fmax(lo, v));
}
static BOOL linkScreens(Display a, Display b, Passage *p) {
    for (int vertical = 0; vertical < 2; vertical++) {
        double a0 = vertical ? NSMinY(a.frame) : NSMinX(a.frame),
               a1 = vertical ? NSMaxY(a.frame) : NSMaxX(a.frame);
        double b0 = vertical ? NSMinY(b.frame) : NSMinX(b.frame),
               b1 = vertical ? NSMaxY(b.frame) : NSMaxX(b.frame);
        int sign = fabs(a1 - b0) < .51 ? 1 : fabs(a0 - b1) < .51 ? -1 : 0;
        if (!sign)
            continue;
        double lo =
            vertical ? fmax(NSMinX(a.safe), NSMinX(b.safe)) : fmax(NSMinY(a.safe), NSMinY(b.safe));
        double hi =
            vertical ? fmin(NSMaxX(a.safe), NSMaxX(b.safe)) : fmin(NSMaxY(a.safe), NSMaxY(b.safe));
        if (hi <= lo) {
            lo = vertical ? fmax(NSMinX(a.frame), NSMinX(b.frame))
                          : fmax(NSMinY(a.frame), NSMinY(b.frame));
            hi = vertical ? fmin(NSMaxX(a.frame), NSMaxX(b.frame))
                          : fmin(NSMaxY(a.frame), NSMaxY(b.frame));
        }
        if (hi <= lo)
            continue;
        *p = (Passage){vertical, sign > 0 ? a1 : a0, lo, hi, sign, NO, 0};
        return YES;
    }
    return NO;
}
static double laneY(Display s, int lane, double depth) {
    NSRect r = s.safe;
    return lane == 2 ? NSMaxY(r) - depth
                     : NSMinY(r) + depth + (lane == 1 ? r.size.height * .13 : 0);
}
// The two halves meet at the same point with a common tangent.
static NSPoint crossing(Display a, Display b, Passage p, double u, int lane, double depth,
                        double size, double bob) {
    double ay = laneY(a, lane, depth), by = laneY(b, lane, depth);
    double ax = NSMidX(a.safe), bx = NSMidX(b.safe);
    double clearance = (p.vertical ? W : H) * size * .59 + 12;
    double shared = limit(p.vertical  ? (ax + bx) * .5
                          : lane == 2 ? fmin(ay, by)
                                      : fmax(ay, by),
                          p.lo + clearance, p.hi - clearance);
    if (p.calibrated)
        shared = p.crossingY;
    double from = p.vertical ? ay : ax, to = p.vertical ? by : bx;
    double q = from + u * (to - from), dist = fabs(q - p.edge);
    BOOL before = (q - p.edge) * p.dir < 0;
    double length = fabs((before ? from : to) - p.edge);
    double flat = fmin(.38 * length, (p.vertical ? H : W) * size * .59 + 10);
    // Keep the local lane until there is just enough room for an S-shaped climb.
    double run = length - flat;
    if (!p.vertical) {
        double rise = fabs((before ? ay : by) - shared);
        if (!p.calibrated || rise > 90)
            run = fmin(run * .68, limit(rise * 1.65, 180 * size, 640 * size));
    }
    double mix = smooth((dist - flat) / fmax(1, run));
    double side = before ? (p.vertical ? ax : ay) : (p.vertical ? bx : by);
    double across = shared + (side - shared) * mix;
    if (p.vertical)
        return NSMakePoint(across, q + bob * mix);
    if (p.calibrated)
        bob *= smooth((dist - flat) / 130);
    return NSMakePoint(q, across + bob * fmin(1, (p.hi - p.lo) / fmax(1, 2 * clearance)));
}

// Signed rotation in the desktop coordinate system. Ignore the small idle bob.
static double pitchForStep(NSPoint here, NSPoint ahead, Passage p) {
    if (p.vertical)
        return 0;
    return p.dir * limit(atan2(ahead.y - here.y, fabs(ahead.x - here.x)) * .82, -.57, .57);
}
