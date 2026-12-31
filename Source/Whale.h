#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
enum { W = 112, H = 60 };
typedef uint32_t Pixel;
typedef struct {
    double x, y;
} Pt;
static void dot(Pixel *a, int x, int y, Pixel c) {
    if (x >= 0 && x < W && y >= 0 && y < H)
        a[y * W + x] = 0xff000000 | c;
}
static void polygon(Pixel *a, Pixel c, Pt *p, int n) {
    for (int y = 0; y < H; y++) {
        double xs[32];
        int count = 0;
        for (int i = 0, j = n - 1; i < n; j = i++) {
            if ((p[i].y > y) == (p[j].y > y))
                continue;
            double x = p[i].x + (y - p[i].y) * (p[j].x - p[i].x) / (p[j].y - p[i].y);
            int k = count++;
            while (k && xs[k - 1] > x) {
                xs[k] = xs[k - 1];
                k--;
            }
            xs[k] = x;
        }
        for (int i = 0; i < count; i += 2)
            for (int x = ceil(xs[i]); x < xs[i + 1]; x++)
                dot(a, x, y, c);
    }
}
#define poly(c, ...) polygon(a, c, (Pt[]){__VA_ARGS__}, sizeof((Pt[]){__VA_ARGS__}) / sizeof(Pt))
static void fish(Pixel *a, int x, int y) {
    poly(0x225573, {x, y}, {x + 4, y - 2}, {x + 8, y}, {x + 10, y - 2}, {x + 10, y + 3},
         {x + 7, y + 1}, {x + 4, y + 3});
    for (int i = 2; i < 7; i++)
        dot(a, x + i, y, 0x6ce4d6);
    dot(a, x + 3, y, 0xffedaf);
}
// Logical pixels, nose to the left. The wave travels down the spine.
#include "Breach.h"
#include "LifeArt.h"
typedef struct {
    double front, slip, power, curl, fin, nod, gape, pressure;
} SwimStyle;

#include "Shark.h"
#include "Cetacean.h"

static void finishSwimmer(Pixel *a, double t, int school, double spray, double load, double front,
                          double b, double v, Pixel ice, Pixel light, int kind, uint8_t *body) {
    // Sample the swimmer before adding fish, bubbles, spray and the translucent rim.
    if (body)
        for (int i = 0; i < W * H; i++)
            body[i] = a[i] >> 24;
    if (school && front < .5) {
        fish(a, 73 + 2 * b, 47 + 2 * v);
        fish(a, 89 + 2 * v, 51 - 2 * b);
        fish(a, 99 + b, 43 + 3 * v);
    }
    if (front < .5 && spray >= 0 && spray < 1)
        for (int i = -4; i <= 4; i++) {
            double q = spray - .035 * abs(i);
            if (q < 0)
                continue;
            int x = (kind == 2 ? 14 - 13 * q : 30) + i * q * 3,
                y = 17 - (58 - abs(i) * 4) * q + 51 * q * q;
            if (y < 18) {
                dot(a, x, y, ice);
                dot(a, x + 1, y, light);
                dot(a, x, y - 1, 0xe3ffff);
            }
        }
    if (front < .5 && load >= .55) {
        for (int i = 0; i < (load >= .8 ? 6 : 3); i++) {
            double q = fmod(t * .21 + i * .37, 1);
            int x = 74 + q * 36, y = 35 + i % 3 * 4 + sin(t + i) * 2;
            if (x > 90 || y > 39) {
                dot(a, x, y, ice);
                dot(a, x + 1, y, light);
                if (i % 2)
                    dot(a, x + 2, y, ice);
            }
        }
    }
    // Thin cool rim keeps the silhouette legible on dark desktops.
    for (int i = W + 1; i < W * (H - 1) - 1; i++)
        if (!a[i] && ((a[i - 1] | a[i + 1] | a[i - W] | a[i + W]) >> 24) == 255)
            a[i] = 0x88557580;
}

// Project the head and tail separately. A turning whale has a round chest
// even when its spine points straight at the viewer.
static void drawMaskedWhale(Pixel *a, double t, int school, double spray, int skin, double load,
                            int kind, Breach pose, SwimStyle swim, int stage, int route,
                            unsigned seed, unsigned accent, int marks, uint8_t *body) {
    memset(a, 0, W * H * 4);
    static const Pixel palettes[][6] = {
        {0x101f40, 0x19325b, 0x204878, 0x31699a, 0x539bc0, 0x99dfe6},
        {0x082938, 0x0d4853, 0x116c75, 0x219789, 0x65d6ba, 0xbefae3},
        {0x282043, 0x43316b, 0x644594, 0x986cc0, 0xe6a0d9, 0xffdecf},
        {0x59283d, 0x9e3f52, 0xcd5a58, 0xe88966, 0xffc785, 0xffefcc},
        {0x253757, 0x809bbc, 0xaac8df, 0xcde4ef, 0xe6f8ff, 0xffffff}};
    const Pixel *colors = palettes[skin >= 0 && skin < 5 ? skin : 0];
    LifeArt art = lifeArt(colors, stage, route, seed, accent, marks);
    if (kind == 4 || kind == 5) {
        drawShark(a, kind, t, art, pose, swim, skin);
        finishSwimmer(a, t, school, -1, load, swim.front, cos(t), sin(t), art.ice, art.light, kind,
                      body);
        return;
    }
    art = whalePalette(kind, skin, art);
    Pixel ink = art.ink, deep = art.deep, mid = art.mid, light = art.light, ice = art.ice;
    double front = swim.front, side = sqrt(fmax(0, 1 - front * front));
    // The sprite mirrors at the nose-on frame. Bring the two flippers
    // level before the near and far sides exchange places.
    if (side < .57) pose.roll = remainder(pose.roll, 2 * M_PI) * betweenB(side, 0, .57);
    double bank = sin(pose.roll), tilt = cos(pose.roll);
    double head = 55.5 - 22.5 * side, radius = kind == 2 ? 18 : kind == 3 ? 14 : 16;
    radius += 2 * art.youth + art.age;
    WhaleStroke stroke = whaleStroke(kind, t, side, pose, swim);
    // Project the stroke onto the same axis as the ribs. At a quarter
    // roll the flukes beat into the screen, then reverse when belly-up.
    stroke.stock *= tilt;
    stroke.middle *= tilt;
    swim.curl *= tilt;
    swim.nod *= tilt;
    pose.flex *= tilt;
    pose.kick *= tilt;
    double tail = 55.5 + 34.5 * side + 13 * swim.slip - stroke.shorten;
    double v = stroke.stock / 9 + swim.curl + pose.flex * 1.05 + pose.kick * .36;
    double b = stroke.paddle;
    double ty = whaleAxis + (28 - whaleAxis) * tilt + 9 * v;
    double twist = pose.roll - swim.pressure * (kind == 1 ? .19 : .13);
    whaleFlukes(a, art, kind, tail, ty, stroke.fluke, side, front, sin(twist), cos(twist), swim.slip,
                side * side * (1 - pose.weight), swim.pressure);
    double dorsalU = ((kind == 0 ? 60 : kind == 2 ? 56 : 49) - 41) / 49.;
    double dorsalLift = whaleArc(stroke, dorsalU) * side * (1 - pose.weight);
#define dorsal(c, ...)                                                                             \
    do {                                                                                           \
        Pt pts[] = {__VA_ARGS__};                                                                  \
        int n = sizeof pts / sizeof(Pt);                                                           \
        for (int i = 0; i < n; ++i) {                                                              \
            double half = 1.15 + fmax(0, pts[i].y - 2) * .078;                                     \
            pts[i].x = head + (pts[i].x - 33) * side + 2 * swim.slip +                             \
                       front * half * (i < n / 2 ? -1 : 1);                                        \
            pts[i].y = 30 + dorsalLift + (pts[i].y - 30) * tilt;                                   \
            pts[i].y += (22 - pts[i].y) * art.youth * .46;                                         \
        }                                                                                          \
        polygon(a, c, pts, n);                                                                     \
    } while (0)
    if (kind == 1) {
        dorsal(ink, {38, 21}, {44, 10}, {53, 2}, {55, 2}, {53, 11}, {55, 17}, {59, 22});
        int lightSide = (int)round(100 * betweenB(side, 0, .42));
        dorsal(whaleMix(ink, deep, lightSide), {41, 20}, {52, 5}, {51, 13}, {54, 21});
        dorsal(whaleMix(ink, mid, lightSide), {41, 20}, {52, 5}, {47, 14});
    } else if (kind == 2) {
        dorsal(ink, {45, 24}, {52, 18}, {58, 17}, {61, 21}, {65, 20}, {68, 23}, {72, 22}, {75, 25},
               {76, 26}, {64, 28});
        dorsal(mid, {48, 23}, {53, 19}, {57, 18}, {60, 23}, {65, 21}, {67, 24}, {72, 23}, {74, 26});
    } else if (kind == 0) {
        dorsal(ink, {50, 25}, {58, 19}, {66, 18}, {63, 22}, {67, 28});
        dorsal(mid, {53, 24}, {59, 20}, {64, 19}, {61, 22}, {64, 26});
    }
    mantle(a, art, kind, head, side, tilt, dorsalLift, t);
#undef dorsal
    int visible = tilt >= 0 ? 1 : -1;
    whaleFlipper(a, art, kind, -visible, side, front, head, radius, b, pose, swim);
    // At the side of a roll, both roots disappear behind the rib cage.
    // Only blend pixels where a flipper crosses the body, never whole frames.
    int exposure = round(100 * betweenB(fabs(tilt) * side, .05, .49));
    if (exposure < 100)
        whaleFlipper(a, art, kind, visible, side, front, head, radius, b, pose, swim);
    whaleBody(a, art, kind, stroke, head, tail, side, front, radius, pose, swim);
    if (exposure == 100) {
        whaleFlipper(a, art, kind, visible, side, front, head, radius, b, pose, swim);
    } else if (exposure > 0) {
        Pixel finLayer[W * H] = {0};
        whaleFlipper(finLayer, art, kind, visible, side, front, head, radius, b, pose, swim);
        for (int i = 0; i < W * H; i++) {
            if (finLayer[i] && finLayer[i] != a[i]) {
                unsigned alpha = ((a[i] >> 24) * (100 - exposure) + 255 * exposure) / 100;
                a[i] = (alpha << 24) | whaleMix(a[i], finLayer[i], exposure);
            }
        }
    }
    whaleEyes(a, art, kind, side, front, head, radius, bank, tilt, swim.nod);
    finishSwimmer(a, t, school, spray, load, front, b, v, ice, light, kind, body);
}

static void drawLifeWhale(Pixel *a, double t, int school, double spray, int skin, double load,
                          int kind, Breach pose, SwimStyle swim, int stage, int route,
                          unsigned seed, unsigned accent, int marks) {
    drawMaskedWhale(a, t, school, spray, skin, load, kind, pose, swim, stage, route, seed, accent,
                    marks, NULL);
}

static void drawSwimmingWhale(Pixel *a, double t, int school, double spray, int skin, double load,
                              int kind, Breach pose, SwimStyle swim) {
    drawLifeWhale(a, t, school, spray, skin, load, kind, pose, swim, 2, 0, 0, 0, 0);
}

static void feedingBubbles(Pixel *a, double u) {
    for (int i = 0; i < 6; i++) {
        double age = (u - .043 * i) * 1.36;
        if (age < 0 || age >= 1)
            continue;
        int x = round(6 + 3 * i + 3 * sin(i + 4 * age));
        int y = round(29 - age * (18 + i));
        dot(a, x, y, 0xc9fcff);
        if (i % 2 == 0 && age < .75) {
            dot(a, x - 1, y + 1, 0x6ac9e1);
            dot(a, x + 1, y + 1, 0xace4ed);
            dot(a, x, y + 2, 0x69bed8);
        }
    }
}
static void heart(Pixel *a, int x, int y) {
    poly(0xef5779, {x, y + 5}, {x - 6, y}, {x - 6, y - 4}, {x - 2, y - 4}, {x, y - 2},
         {x + 2, y - 4}, {x + 6, y - 4}, {x + 6, y});
    dot(a, x - 4, y - 3, 0xffe3d9);
    dot(a, x - 3, y - 3, 0xffe3d9);
}
static void treat(Pixel *a, double t) {
    if (t >= 0 && t < 1) {
        int y = 4 + 29 * t * t;
        int x = 9 + 4 * sin(t * 4);
        poly(0xffaa36, {x - 5, y - 1}, {x - 1, y - 3}, {x + 4, y - 1}, {x + 4, y - 4},
             {x + 7, y - 4}, {x + 6, y + 2}, {x, y + 3}, {x - 4, y + 2});
        dot(a, x - 3, y, 0x192e47);
        dot(a, x - 1, y - 2, 0xffefaa);
    } else if (t >= 1 && t < 2.6)
        heart(a, 20 + sin(t * 5) * 3, 13 - 5 * (t - 1));
}

static void whale(Pixel *a, double t, int school, double spray, int skin, double load, int kind) {
    drawSwimmingWhale(a, t, school, spray, skin, load, kind, (Breach){0}, (SwimStyle){.power = 1});
}
