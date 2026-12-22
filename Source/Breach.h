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
    double swing = (turn < 0 ? -.62 : 1) * bank;
    double sweep = pulseB(u, -.05, .42, .95) - .32 * pulseB(u, .9, 1.03, 1.31);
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
