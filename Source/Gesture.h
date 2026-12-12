// Pointer samples are in logical points relative to the whale. No global event tap.
typedef struct {
    double movedAt, spinDirection, hover, previousAngle, angleSum, turnStart, lastAngle;
    double extreme, strokeTime;
    int direction, strokes;
    BOOL inRing;
} Gesture;
enum { Pat = 1, Spin = 2 };
static int observe(Gesture *g, double dx, double dy, double time, double dt) {
    int event = 0;
    BOOL over = fabs(dx) < 52 && fabs(dy) < 22;
    g->hover = over ? fmin(2, g->hover + dt) : 0;
    if (!over || time - g->strokeTime > .85) {
        g->direction = 0;
        g->extreme = dx;
        g->strokes = 0;
        g->strokeTime = time;
    } else {
        double move = dx - g->extreme;
        if ((g->direction > 0 && move > 0) || (g->direction < 0 && move < 0))
            g->extreme = dx;
        else if (fabs(move) > 19) {
            g->direction = move > 0 ? 1 : -1;
            g->extreme = dx;
            g->strokeTime = time;
            if (++g->strokes >= 2) {
                event = Pat;
                g->strokes = 0;
            }
        }
    }
    double radius = hypot(dx, dy);
    if (radius >= 24 && radius <= 148) {
        double angle = atan2(dy, dx);
        double delta = remainder(angle - g->previousAngle, 2 * M_PI);
        if (fabs(delta) > .025)
            g->movedAt = time;
        if (time - g->movedAt > .28 || !g->inRing || time - g->turnStart > 2.8 ||
            time - g->lastAngle > .24 || fabs(delta) > 1.65) {
            g->angleSum = 0;
            g->turnStart = time;
        } else {
            g->angleSum += delta;
            if (fabs(g->angleSum) > 5.55 && time - g->turnStart > .27) {
                event = Spin;
                g->spinDirection = copysign(1, g->angleSum);
                g->angleSum = 0;
                g->turnStart = time;
            }
        }
        g->lastAngle = time;
        g->previousAngle = angle;
        g->inRing = YES;
    } else {
        g->inRing = NO;
        g->angleSum = 0;
    }
    return event;
}
@protocol WhaleControl
- (void)whaleEvent:(NSEvent *)event;
@end
@interface WhaleSurface : NSView
@property(nonatomic, weak) id<WhaleControl> handler;
@end
@implementation WhaleSurface
- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}
- (BOOL)mouseDownCanMoveWindow {
    return NO;
}
- (void)mouseDown:(NSEvent *)event {
    [self.handler whaleEvent:event];
}
- (void)mouseDragged:(NSEvent *)event {
    [self.handler whaleEvent:event];
}
- (void)mouseUp:(NSEvent *)event {
    [self.handler whaleEvent:event];
}
@end
