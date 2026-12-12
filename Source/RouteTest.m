#import "Whale.h"
#import <Cocoa/Cocoa.h>
static double smooth(double t) {
    t = fmin(1, fmax(0, t));
    return t * t * (3 - 2 * t);
}
#import "Passage.h"
int main(void) {
    NSRect main = NSMakeRect(0, 0, 1440, 960);
    NSRect layouts[] = {NSMakeRect(-1920, -260, 1920, 1080), NSMakeRect(1440, 415, 1920, 1080),
                        NSMakeRect(-100, 960, 1600, 900), NSMakeRect(600, -900, 1600, 900),
                        NSMakeRect(1440, -850, 2560, 1440)};
    int runs = 0;
    for (int i = 0; i < 5; i++)
        for (int rev = 0; rev < 2; rev++)
            for (int lane = 0; lane < 3; lane++)
                for (int zoom = 0; zoom < 3; zoom++) {
                    NSRect af = rev ? layouts[i] : main, bf = rev ? main : layouts[i];
                    Display a = {af, NSInsetRect(af, 0, 35)}, b = {bf, NSInsetRect(bf, 0, 35)};
                    Passage p;
                    assert(linkScreens(a, b, &p));
                    double size = (double[]){.75, 1, 1.6}[zoom];
                    NSPoint last = {0};
                    for (int j = 0; j <= 2000; j++) {
                        NSPoint q = crossing(a, b, p, j / 2000., lane, 47 * size + 17, size,
                                             10 * sin(.02 * j));
                        assert(NSPointInRect(q, af) || NSPointInRect(q, bf));
                        if (j)
                            assert(hypot(q.x - last.x, q.y - last.y) < 8);
                        last = q;
                    }
                    runs++;
                }
    Display a = {main, main};
    NSRect upper = NSMakeRect(1440, 200, 1920, 1000);
    Display b = {upper, upper};
    Passage p;
    for (int reverse = 0; reverse < 2; reverse++) {
        Display start = reverse ? b : a, end = reverse ? a : b;
        assert(linkScreens(start, end, &p));
        double width = NSMidX(b.safe) - NSMidX(a.safe);
        double lastY = reverse ? 260 : 60, peak = 0;
        for (int j = 0; j <= (int)width; j++) {
            double u = j / width;
            NSPoint here = crossing(start, end, p, u, 0, 60, 1, 0);
            NSPoint ahead = crossing(start, end, p, u + 1 / width, 0, 60, 1, 0);
            if (here.x < 1000)
                assert(fabs(here.y - 60) < .01);
            if (here.x >= 1380)
                assert(fabs(here.y - 260) < .01);
            assert((here.y - lastY) * p.dir >= -.0001);
            double angle = pitchForStep(here, ahead, p);
            assert(angle >= -1e-5);
            peak = fmax(peak, angle);
            lastY = here.y;
        }
        assert(peak > .45 && peak <= .57);
    }
    printf("%d routes passed\n", runs);
}
