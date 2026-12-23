#pragma once
#include <math.h>
typedef struct {
    double lift, pitch, roll, flex, sweep, kick, weight, impact, drive, entry;
} Breach;
static double easeB(double x) {
    x = fmax(0, fmin(1, x));
    return x * x * (3 - 2 * x);
}
static double betweenB(double t, double a, double b) { return easeB((t - a) / (b - a)); }
static double pulseB(double t, double a, double b, double c) {
    return betweenB(t, a, b) - betweenB(t, b, c);
}
// Time is normalized to the takeoff/impact interval. A cubic underwater
// approach meets the ballistic arc at its initial velocity. The recovery
// dissipates that velocity instead of reversing it on the impact frame.
static double flightLift(double u, double approach) {
    if (u < 0) {
        double q = fmax(0, 1 + u / approach);
        return 4 * approach * q * q * (q - 1);
    }
    if (u > 1) {
        double v = u - 1;
        return -4 * v * exp(-13 * v) * (1 - betweenB(v, .28, .58));
    }
    return 4 * u * (1 - u);
}
static Breach breachPose(double elapsed, int big, double turn) {
    double flight = big ? 1.42 : 1.19;
    double u = (elapsed - .43) / flight;
    double z = flightLift(u, .43 / flight);
    double bank = pulseB(u, .04, .55, 1.14) * (big ? 1 : .56);
    double nose = -.21 * pulseB(u, -.29, -.17, -.06) + 1.13 * pulseB(u, -.17, .045, .76) -
                  .76 * pulseB(u, .46, .93, 1.28) + .12 * pulseB(u, 1.15, 1.34, 1.55);
    double flex = .68 * pulseB(u, -.24, -.08, .16) - .92 * pulseB(u, .05, .50, .96) +
                  .86 * pulseB(u, .76, 1.035, 1.36) - .22 * pulseB(u, 1.17, 1.34, 1.52);
    double swing = (turn < 0 ? -1 : 1) * (big ? 2 * M_PI * betweenB(u, -.16, 1.12) : bank);
    if (big) {
        nose = atan(2.23 * (1 - 2 * u)) * (betweenB(u, -.302, .037) - betweenB(u, .96, 1.39))
               + .1 * pulseB(u, 1.22, 1.39, 1.58);
        flex = .54 * pulseB(u, -.29, -.035, .26) - .84 * pulseB(u, .085, .553, 1.01)
               + .72 * pulseB(u, .83, 1.11, 1.48);
    }
    double sweep = (big ? 1.45 : 1) * pulseB(u, -.05, .42, .95) - .32 * pulseB(u, .9, 1.03, 1.31);
    return (Breach){z,
                    nose * (big ? 1 : .83),
                    swing,
                    flex,
                    sweep,
                    pulseB(u, -.19, .05, .28) - .62 * pulseB(u, .64, .98, 1.21),
                    pulseB(u, -.27, .02, 1.51),
                    (u - 1) * flight,
                    pulseB(u, -.24, .01, 1.22),
                    u};
}
static double breachDuration(int big) { return .43 + (big ? 1.42 : 1.19) * 1.6; }
// The same animation clock drives the menu preview, the swimmer and both ports.
// Pitch here is measured in the direction of travel, including on a dive.
static Breach signatureB(int kind, double elapsed, double sign) {
    if (!kind) return breachPose(elapsed, 1, sign);
    const double seconds[] = {0, 3.30, 4.36, 3.72, 2.60, 5.40};
    double u = fmin(1, fmax(0, elapsed / seconds[kind]));
    double bank = sign < 0 ? -1 : 1;
    Breach p = {0};
    p.entry = u;
    p.impact = -1;
    p.weight = betweenB(u, 0, .22) - betweenB(u, .65, 1);
    p.drive = betweenB(u, 0, .32) - betweenB(u, .6, 1);
    if (kind == 1) {
        // The chest rolls into the water first. The tail stock leads the
        // tips by 100 ms, then recoils as the spray fans out at 1.9 s.
        double rise = pulseB(u, 0, .165, .355);
        double anchor = pulseB(u, .14, .404, .63);
        double strike = pulseB(u, .46, .603, .816);
        double rebound = pulseB(u, .67, .796, 1);
        p.lift = pulseB(u, 0, .293, .65) - .09 * pulseB(u, .55, .672, .87) + .036 * rebound;
        p.pitch = .56 * rise - .64 * anchor + .34 * strike - .09 * rebound;
        p.roll = bank * (.42 * rise - .94 * anchor + .47 * strike);
        p.sweep = .55 * rise - .85 * anchor + .44 * strike;
        p.flex = .40 * rise - 1.08 * pulseB(u, .2, .425, .558) + .95 * strike - .22 * rebound;
        p.kick = .38 * rise - .7 * pulseB(u, .26, .459, .574)
                 + 1.16 * pulseB(u, .51, .61, .76) - .19 * rebound;
    } else if (kind == 2) {
        double arch = pulseB(u, 0, .217, .48);
        double plunge = pulseB(u, .217, .594, 1);
        p.lift = plunge - .48 * arch;
        p.pitch = .62 * pulseB(u, 0, .104, .232) - 1.46 * pulseB(u, .175, .389, .609)
                  + .83 * pulseB(u, .53, .769, 1);
        p.roll = bank * (.62 * arch - 1.15 * plunge + .28 * pulseB(u, .67, .816, 1));
        p.flex = .51 * arch - .93 * pulseB(u, .234, .433, .611)
                 + .61 * pulseB(u, .55, .725, .96);
        p.sweep = -.8 * arch + .66 * plunge;
        p.kick = -.75 * pulseB(u, .31, .477, .64) + .54 * pulseB(u, .57, .768, 1);
    } else if (kind == 3) {
        // Ease angular velocity at both ends of a single corkscrew.
        double turn = 2 * M_PI * betweenB(u, .048, .872);
        double first = pulseB(u, 0, .419, .756), second = pulseB(u, .621, .824, 1);
        p.lift = first + .43 * second;
        p.pitch = .67 * pulseB(u, 0, .193, .434) - .56 * pulseB(u, .365, .56, .744)
                  + .24 * pulseB(u, .667, .765, .87) - .16 * pulseB(u, .803, .91, 1);
        p.roll = bank * turn;
        p.sweep = .43 * (1 - cos(turn)) - .39 * second;
        p.flex = .82 * sin(turn + .78) * p.weight;
        p.kick = .64 * cos(turn - .3) * p.weight;
        p.drive = first + .36 * second;
    } else if (kind == 4) {
        double f = (elapsed - .56) / 1.13;
        p.entry = f;
        p.weight = betweenB(f, -.56 / 1.13, 0) - betweenB(f, 1, 1.51);
        p.lift = flightLift(f, .56 / 1.13);
        p.pitch = atan(2.78 * (1 - 2 * f)) * p.weight
                  - .14 * pulseB(f, -.49, -.36, -.21) + .13 * pulseB(f, 1.35, 1.56, 1.79);
        p.roll = bank * (.98 * pulseB(f, -.16, .36, .82) - .52 * pulseB(f, .61, .99, 1.56));
        p.flex = -.71 * pulseB(f, -.01, .56, .989) + .26 * pulseB(f, .82, 1.14, 1.59);
        p.sweep = -.43 * p.weight;
        p.kick = pulseB(f, -.44, -.09, .26) - .55 * pulseB(f, .85, 1.14, 1.57);
        p.impact = elapsed - 1.69;
        p.drive = betweenB(f, -.56 / 1.13, .02) - betweenB(f, .94, 1.6);
    } else {
        double up = pulseB(u, 0, .398, .783), down = pulseB(u, .585, .79, 1);
        double arc = 2 * M_PI * u;
        double gate = betweenB(u, 0, .17) - betweenB(u, .855, 1);
        p.lift = up - .41 * down;
        p.pitch = (.72 * sin(arc + .55) - .16 * sin(2 * arc - .25)) * gate;
        p.roll = bank * 1.06 * sin(arc - .12) * gate;
        p.flex = 1.04 * sin(arc - .74) * gate;
        p.sweep = .85 * up - .78 * down;
        p.kick = .56 * sin(arc - 1.18) * gate;
        p.weight = .55 * up + .33 * down;
        p.drive = .92 * up + .51 * down;
    }
    return p;
}

enum { SW = 180, SH = 92 };
static void mist(Pixel *a, int x, int y, Pixel c, double opacity) {
    if (x < 0 || x >= SW || y < 0 || y >= SH || opacity <= 0)
        return;
    int f = round(255 * fmin(1, opacity));
    a[y * SW + x] = ((unsigned)f << 24) | ((((c >> 16) & 255) * f / 255) << 16) |
                    ((((c >> 8) & 255) * f / 255) << 8) | ((c & 255) * f / 255);
}
static void splash(Pixel *a, double t, int big) {
    memset(a, 0, sizeof(Pixel) * SW * SH);
    if (t < 0 || t >= .86)
        return;
    double k = big ? 1 : .78;
    for (int j = 0; j < 2; j++)
        for (int i = 0; i < 45; i++) {
            double age = t - (i % 8) * .009;
            if (age < 0)
                continue;
            double vx = 38 + (i * 79 + j * 37) % 118, vy = 62 + (i * 47 + j * 13) % 209;
            double decay = 1 - betweenB(age, .32, .78);
            for (int m = 0; m < 4; m++) {
                double u = age - .014 * m;
                if (u < 0)
                    continue;
                double h = k * (vy * u - 332 * u * u);
                if (h < 0)
                    continue;
                int x = 90 + (j ? 1 : -1) * (9 + i % 14 + k * vx * u), y = 70 - h;
                Pixel c = (i % 4 == 0 ? 0x58c7e5 : i % 3 == 0 ? 0xf1ffff : 0x94e9fc);
                double f = decay * (1 - .21 * m);
                mist(a, x, y, c, f);
                if (i % 3 && m == 0)
                    mist(a, x + 1, y, c, f);
            }
        }
    for (int j = 0; j < 3; j++) {
        double r = (t - .085 * j) * k;
        if (r < 0)
            continue;
        double f = (1 - betweenB(r, .18, .64)) * (1 - betweenB(t, .58, .86));
        for (int x = -80; x <= 80; x++) {
            double s = x / (11 + 112 * r);
            if (fabs(s) > 1 || sin(x * .74 + j) < -.45)
                continue;
            int y = 70 + j * 3 + round((3 + 4 * r) * sqrt(1 - s * s));
            mist(a, 90 + x, y, j == 0 ? 0xe2ffff : 0x78dcfa, f);
        }
    }
}

// A sparse secondary wake. The caller supplies a transparent 224 x 160
// tile in left-facing coordinates, behind the swimmer and the main spray.
static void wakePoint(Pixel *pixels, double x, double y, Pixel color, double alpha) {
    int i = 112 + round(x), j = 80 + round(y);
    if (i <= 0 || j <= 0 || i >= 223 || j >= 159 || alpha < .02) return;
    unsigned a = 255 * fmin(1, alpha);
    Pixel *dst = pixels + j * 224 + i;
    if ((*dst >> 24) > a) return;
    *dst = (a << 24) | (((color >> 16) * a / 255) << 16) |
           ((((color >> 8) & 255) * a / 255) << 8) | ((color & 255) * a / 255);
}

static void signatureWake(Pixel *pixels, int kind, double u, double pitch) {
    double start[] = {.16, .37, .19, .09, .15, .08};
    double stop[] = {.68, .84, .73, .89, .65, .93};
    double q = (u - start[kind]) / (stop[kind] - start[kind]);
    if (q <= 0 || q >= 1) return;
    double alpha = pulseB(q, 0, .44, 1);
    const Pixel tones[] = {0x56edff, 0xffcb68, 0xff9260, 0x9da8ff, 0x65cdff, 0xffd272};
    double c = cos(pitch), s = sin(pitch);
    for (int arm = 0; arm < 3; arm++) {
        for (int i = 0; i < 128; i++) {
            double t = i / 127., a = 2 * M_PI * t;
            double x, y, strength = alpha;
            if (kind == 0) {
                // Water ribbons thrown off by the two flippers.
                a = q * 6.8 - t * 3.5 + arm * 2.094;
                x = (30 + 41 * t) * cos(a);
                y = (22 + 30 * t) * sin(a) + 14 * t;
                strength *= 1 - t * t;
            } else if (kind == 1) {
                // Three fans leave the tip on successive beats of the slap.
                double f = (q - .35 - arm * .046) * 1.88;
                if (f <= 0 || f >= 1) continue;
                x = 30 + (t - .5) * 119 * f;
                y = 26 - 4 * f * (1 - f) * (79 - 32 * arm - 36 * fabs(t - .5));
                strength = sin(M_PI * f) * (.6 + .4 * sin(39 * t));
            } else if (kind == 2) {
                // Expanding echolocation fronts leave the blunt forehead.
                double f = q * 2.4 - arm * .52;
                if (f <= 0 || f >= 1) continue;
                a = 2.6 * (t - .5);
                double reach = 31 + (13 + 44 * f) * cos(a);
                double width = (24 + 44 * f) * sin(a);
                x = -reach * c + width * s;
                y = -reach * s - width * c;
                strength *= sin(M_PI * f);
            } else if (kind == 3) {
                // A braided bubble trail rolls around the longitudinal axis.
                a = 8 * t - 10 * q + arm * 2.094;
                x = (t - .5) * 145;
                y = 39 * sin(a) + 13 * (t - .5);
                strength *= (.56 + .43 * cos(a)) * sin(M_PI * t);
            } else if (kind == 4) {
                // Narrow pressure streaks open out along the launch tangent.
                double back = 10 + 64 * t;
                double out = (14 + arm * 5) * (1 + .54 * t) * (i % 2 ? 1 : -1);
                x = back * c - out * s;
                y = back * s + out * c;
                strength *= (1 - t) * (.68 + .32 * cos(16 * t - 24 * q));
            } else {
                // Feeding spiral. The particles converge at the open jaw.
                a = 5 * t + 8 * q + arm * 2.094;
                x = -44 * c + t * (52 + 49 * cos(a));
                y = -44 * s + t * 52 * sin(a);
                strength *= sin(M_PI * t);
            }
            Pixel ink = arm == 1 ? 0xdfffff : tones[kind];
            wakePoint(pixels, x, y, ink, strength);
            wakePoint(pixels, x, y + 1, tones[kind], strength * .52);
            if ((i + 5 * arm) % 23 == 0) {
                for (int d = -2; d <= 2; d++) {
                    wakePoint(pixels, x + d, y, 0xffffff, strength * (1 - .3 * abs(d)));
                    wakePoint(pixels, x, y + d, ink, strength * (1 - .24 * abs(d)));
                }
            }
        }
    }
}
