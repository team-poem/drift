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
    double front, slip, power, curl, fin;
} SwimStyle;

// Project the head and tail separately. A turning whale has a round chest
// even when its spine points straight at the viewer.
static void drawLifeWhale(Pixel *a, double t, int school, double spray, int skin, double load,
                          int kind, Breach pose, SwimStyle swim, int stage, int route,
                          unsigned seed, unsigned accent) {
    memset(a, 0, W * H * 4);
    static const Pixel palettes[][6] = {
        {0x101f40, 0x19325b, 0x204878, 0x31699a, 0x539bc0, 0x99dfe6},
        {0x082938, 0x0d4853, 0x116c75, 0x219789, 0x65d6ba, 0xbefae3},
        {0x282043, 0x43316b, 0x644594, 0x986cc0, 0xe6a0d9, 0xffdecf},
        {0x59283d, 0x9e3f52, 0xcd5a58, 0xe88966, 0xffc785, 0xffefcc},
        {0x253757, 0x809bbc, 0xaac8df, 0xcde4ef, 0xe6f8ff, 0xffffff}};
    const Pixel *colors = palettes[skin >= 0 && skin < 5 ? skin : 0];
    LifeArt art = lifeArt(colors, stage, route, seed, accent);
    Pixel ink = art.ink, deep = art.deep, blue = art.blue, mid = art.mid, light = art.light,
          ice = art.ice;
    int tops[W] = {0}, bottoms[W] = {0};
    double bank = pose.roll;
    double front = swim.front, side = sqrt(fmax(0, 1 - front * front));
    double head = 55.5 - 22.5 * side, radius = kind == 2 ? 18 : kind == 3 ? 14 : 16;
    radius += 2 * art.youth + art.age;
    double left = head - hypot(29 * side, radius * front);
    double tail = 55.5 + 34.5 * side + 16 * swim.slip;
    double end = fmax(head + radius * front, tail);
    double wave = swim.power * (1 - .74 * pose.weight);
    double v = sin(t) * wave + swim.curl + pose.flex * 1.05 + pose.kick * .36;
    double b = cos(t) * (1 - .82 * pose.weight) + pose.sweep * .83;
    double ty = 28 + 9 * v,
           tip = ty - 7 + 5 * sin(t - .85) * swim.power * (1 - .7 * pose.weight) + 6 * pose.flex;
    double fan = fabs(bank) * 9 + front * 3;
    tip += 2 * bank;
    double flukeScale = 1 - art.youth * .26 + art.age * .08;
// Flukes spread across the view while the spine foreshortens.
#define fluke(c, ...)                                                                              \
    do {                                                                                           \
        Pt pts[] = {__VA_ARGS__};                                                                  \
        int n = sizeof pts / sizeof(Pt);                                                           \
        for (int i = 0; i < n; ++i)                                                                \
            pts[i].x = tail + (pts[i].x - 90) * (1 - .18 * front) * flukeScale;                    \
        polygon(a, c, pts, n);                                                                     \
    } while (0)
    fluke(ink, {78, ty + 1}, {81, tip + 3}, {78 - fan * .35, tip - 3 + fan * .4}, {85, tip - 2},
          {91, tip + 2}, {95, tip + 3}, {102, tip + 1 - fan * .82},
          {108 - fan * .18, tip + 2 - fan}, {101, tip + 8}, {91, ty + 4}, {84, ty + 4});
    fluke(blue, {80, tip - 2}, {86, tip}, {92, tip + 5}, {104, tip + 2 - fan * .72}, {98, tip + 7},
          {88, ty + 3}, {83, ty});
    fluke(mid, {80, tip - 2}, {86, tip}, {90, tip + 4}, {85, tip + 1}, {82, tip + 1});
    fluke(light, {93, tip + 5}, {102, tip + 2 - fan * .72}, {105, tip + 2 - fan * .8},
          {99, tip + 4});
    if (art.stage >= 3) {
        fluke(art.mark, {94, tip + 4}, {106, tip + 2 - fan * .8}, {100, tip + 4 - fan * .5},
              {98, tip + 5});
        fluke(ice, {81, tip - 2}, {86, tip}, {88, tip + 2}, {84, tip});
    }
#undef fluke
#define dorsal(c, ...)                                                                             \
    do {                                                                                           \
        Pt pts[] = {__VA_ARGS__};                                                                  \
        int n = sizeof pts / sizeof(Pt);                                                           \
        for (int i = 0; i < n; ++i) {                                                              \
            pts[i].x = head + (pts[i].x - 33) * side;                                              \
            pts[i].y += (22 - pts[i].y) * art.youth * .46;                                         \
        }                                                                                          \
        polygon(a, c, pts, n);                                                                     \
    } while (0)
    if (kind == 1) {
        dorsal(ink, {38, 21}, {44, 13}, {52, 3}, {54, 3}, {53, 11}, {57, 22});
        dorsal(deep, {41, 20}, {52, 5}, {51, 13}, {54, 21});
        dorsal(mid, {41, 20}, {52, 5}, {47, 14});
    } else if (kind != 3) {
        dorsal(ink, {50, 25}, {58, 19}, {66, 18}, {63, 22}, {67, 28});
        dorsal(mid, {53, 24}, {59, 20}, {64, 19}, {61, 22}, {64, 26});
    }
#undef dorsal
    if (art.stage >= 4)
        lifeCrest(a, art, head, side, t, bank);
    double far = pose.sweep * 2 - 9 * bank;
    // Sweep the far fin outward as the near fin rotates into view.
    double span = kind == 0 ? 37 : kind == 1 ? 29 : 24;
    double root = head - 6 * front;
    double tipX = head - span * front + (-18 + pose.sweep * 6) * side;
    double tipY = 49 + far + front * (-8 + 3 * b - 2 * swim.slip) + 5 * swim.fin;
    tipX = root + (tipX - root) * (1 - .33 * art.youth + .09 * art.age);
    tipY = 37 + (tipY - 37) * (1 - .25 * art.youth);
    double elbow = root + (tipX - root) * .54;
    poly(ink, {root - 4, 36}, {elbow, 44 - 9 * front}, {tipX, tipY - 3 * front},
         {tipX + 4, tipY + 1}, {elbow + 2, tipY + 1}, {root + 5, 40});
    if (front > .15) {
        poly(kind == 3 ? 0xb7d9ed : blue, {root, 36}, {elbow, 45 - 9 * front},
             {tipX + 2, tipY - 2 * front}, {elbow + 1, tipY}, {root, 39});
    }
    if (fabs(bank) > .01) {
        double wing = 29 - 27 * fabs(bank);
        poly(ink, {32, 29}, {38, 19}, {56, wing}, {66, wing - 1}, {62, wing + 5}, {46, wing + 15},
             {39, 33});
        poly(mid, {36, 28}, {41, 19}, {58, wing + 1}, {62, wing + 1}, {48, wing + 12});
    }
    int first = (int)round(left), last = (int)round(end);
    for (int col = first; col <= last; col++) {
        double fraction = (col - head) / (col < head ? head - left : end - head);
        int x = (int)round(33 + (fraction < 0 ? 29 : 57) * fraction);
        x = x < 4 ? 4 : x > 90 ? 90 : x;
        double u = fmax(0, (x - 41) / 49.),
               bend = 9 * u * u *
                      (sin(t + 1.25 * (1 - u)) * wave + swim.curl * (1 + 1.6 * (1 - u)) +
                       pose.flex * (1.05 + 1.6 * (1 - u)) + pose.kick * .36);
        double r = x < 33 ? sqrt(fmax(0, 1 - pow((x - 33) / 29.5, 2)))
                          : .14 + .86 * (1 + cos(M_PI * (x - 33) / 57.)) / 2;
        if (kind == 2 && x < 33)
            r = .96 + .10 * fmin(1, (x - 4) / 6.);
        if (kind == 3 && x < 33)
            r = x < 10 ? .22 + .03 * (x - 4)
                       : .62 + .53 * sqrt(fmax(0, 1 - pow((x - 22) / 13., 2)));
        double facing = easeB((front - .60) / .40);
        double lateral = (col - head) / radius;
        double chest = front > 0 ? sqrt(fmax(0, 1 - lateral * lateral)) : 0;
        if (front > 0) {
            r = fmax(r, chest * front);
            if (kind == 2)
                r = fmax(r, 1.05 * front * sqrt(fmax(0, 1 - pow(lateral, 6))));
            if (chest > 0) {
                bend *= 1 - facing;
                u *= 1 - facing;
            }
        }
        r *= 1 + (.23 * art.youth + .08 * art.age) * (1 - u);
        double center = 30 - 2 * u + bend;
        int top = round(center - 12 * r), bottom = round(center + 14 * r);
        if (kind == 2 && x < 44) {
            top -= round(3 * fmin(1, (44 - x) / 12.));
            bottom -= x < 15 ? 3 : 0;
        }
        if (kind == 3 && x < 10) {
            top += 2;
            bottom += 2;
        }
        if (front > .6 && (chest > 0 || col < head)) {
            double h = kind == 2 ? 15 : kind == 3 ? 14 : 13;
            top += round((30 - h * chest - top) * facing);
            bottom += round((30 + 14 * chest - bottom) * facing);
        }
        if (bottom <= top)
            continue;
        if (col >= 0 && col < W) {
            tops[col] = top;
            bottoms[col] = bottom;
        }
        for (int y = top; y <= bottom; y++) {
            int d = y - top, h = bottom - y;
            double f = d / (double)(bottom - top);
            int z = (x * 97 + y * 41 + x * y * 13) % 71;
            Pixel c = f < .13 ? mid : f < .33 ? blue : f < .66 ? deep : ink;
            if (d == 1)
                c = x < 55 ? light : mid;
            if (d == 2 && x > 15 && x < 39)
                c = light;
            if (d == 1 && x > 19 && x < 34)
                c = ice;
            if (f < .43 && z < 5)
                c = f < .22 ? light : mid;
            if (f > .46 && f < .72 && z < 4)
                c = blue;
            double roll = bank * r;
            int jaw = round(33 + .095 * (x - 4) + bend - 10 * roll);
            if (y >= jaw && h > 0 && x < 66) {
                c = y == jaw ? ink : h == 1 ? 0x5586aa : y == jaw + 1 ? 0xe1f5ec : 0x9bcbd5;
                if (y > jaw + 1 && x < 37 && (x - (y - jaw) / 2) % 4 == 0)
                    c = 0x699bb7;
                if (x > 40)
                    c = h < 3 ? mid : light;
            }
            if (kind == 1) {
                c = f < .14 ? deep : art.route ? whaleMix(0x101827, deep, 39) : 0x101827;
                if (d == 1)
                    c = mid;
                if ((x < 58 && y > 34 + .09 * x + 2 * sin(x * .13) - 9 * roll) ||
                    pow((x - 29) / 7., 2) + pow((y - 27 + .32 * (x - 29) + 6 * roll) / 3., 2) < 1)
                    c = 0xf3fcff;
                if (x > 52 && x < 66 && f < .32 && f > .1 + .015 * (x - 52))
                    c = 0x99b7cc;
            }
            if (kind == 2) {
                if (y >= round(34 - 8 * roll) && x < 38)
                    c = y == round(34 - 8 * roll) ? ink : y == round(35 - 8 * roll) ? ice : mid;
                if (x < 32 && y < 32 && y > 21 && z < 7)
                    c = blue;
                if (x > 39 && x < 69 && x % 4 == 1 && f > .34 && f < .56)
                    c = blue;
            }
            if (kind == 3) {
                c = f < .13 ? 0xffffff : f < .5 ? 0xe7f5ff : f < .69 ? 0xc4e1f4 : light;
                if (x < 21 && y == 33 + (x > 15 ? -1 : 0) - round(7 * roll))
                    c = deep;
                if (f > .74 - .23 * roll)
                    c = mid;
            }
            if (facing > .42 && chest > 0) {
                int chin = round(36 - 4 * lateral * lateral);
                c = f < .16 ? mid : f < .40 ? blue : deep;
                if (kind == 3)
                    c = f < .25 ? 0xffffff : 0xe7f5ff;
                if (kind == 1)
                    c = f < .18 ? deep : 0x101827;
                if (d == 1)
                    c = light;
                if (y >= chin)
                    c = y == chin                                   ? ink
                        : (kind == 1 || kind == 3 || y == chin + 1) ? 0xf3fcff
                        : kind == 2                                 ? mid
                                    : (col % 4 ? 0x9bcbd5 : 0x699bb7);
            }
            if (kind == 3 && art.route && f > .2 && h > 0)
                c = whaleMix(c, mid, 18);
            if (art.stage >= 3 && d == 1 && x < 52)
                c = ice;
            if (art.stage >= 4 && d == 2 && x < 38)
                c = art.mark;
            if (!d || !h || col == first || (front > .9 && col == last))
                c = ink;
            if (art.route == 5 && d > 1 && h > 1 && col >= 0 && col < W && y >= 0 && y < H)
                a[y * W + col] = 0xca000000 | whaleMix(0, c, 79);
            else
                dot(a, col, y, c);
        }
    }
    if (art.count)
        lifeSpots(a, art, kind, side, bank, head, end, tops, bottoms);
    double wing = pose.sweep * 3 + 6 * bank + 9 * swim.fin;
    {
        double reach = kind == 0 ? 34 : kind == 1 ? 18 : 15;
#define pectoral(c, ...)                                                                           \
    do {                                                                                           \
        Pt pts[] = {__VA_ARGS__};                                                                  \
        int n = sizeof pts / sizeof(Pt);                                                           \
        for (int i = 0; i < n; ++i) {                                                              \
            double u = easeB((pts[i].x - 33) / reach);                                             \
            pts[i].x = head + (pts[i].x - 33) * side + front * (6 + (span - 6) * u);               \
            pts[i].y -= front * (1 + 3 * u - 2 * swim.slip);                                       \
            pts[i].x = head + (pts[i].x - head) * (1 - .37 * art.youth + .16 * art.age);           \
            pts[i].y = 34 + (pts[i].y - 34) * (1 - .25 * art.youth + .07 * art.age);               \
        }                                                                                          \
        polygon(a, c, pts, n);                                                                     \
    } while (0)
        if (kind != 0) {
            int fx = kind == 2 ? 37 : 32;
            double len = (kind == 1 ? 18 : 12) + pose.sweep * 5;
            pectoral(ink, {fx, 35 - 6 * bank}, {fx + 8, 33 - 6 * bank},
                     {fx + len, 40 + 3 * b + wing * .25}, {fx + len + 2, 46 + 4 * b + wing * .45},
                     {fx + len - 2, 49 + 4 * b + wing * .45}, {fx + 7, 46 + 3 * b + wing * .25});
            pectoral(kind == 3 ? 0xb7d9ed : deep, {fx + 1, 35}, {fx + 7, 34},
                     {fx + len - 1, 40 + 3 * b + wing * .25},
                     {fx + len + 1, 46 + 4 * b + wing * .45},
                     {fx + len - 2, 48 + 4 * b + wing * .45}, {fx + 8, 45 + 3 * b + wing * .25});
            pectoral(kind == 3 ? 0xffffff : blue, {fx + 1, 35}, {fx + 7, 34},
                     {fx + len, 43 + 3 * b + wing * .25});
        } else {
            pectoral(ink, {31, 34 - 6 * bank}, {40, 32 - 6 * bank}, {46, 36}, {54, 40 + 2 * b},
                     {62, 44 + 4 * b + wing * .45}, {68, 46 + 5 * b + wing * .5},
                     {66, 48 + 5 * b + wing * .5}, {58, 49 + 5 * b + wing * .5},
                     {48, 46 + 4 * b + wing * .45}, {39, 41 + 2 * b});
            pectoral(blue, {32, 34 - 5 * bank}, {41, 33 - 5 * bank}, {49, 39 + 2 * b},
                     {65, 46 + 5 * b + wing * .5}, {60, 47 + 5 * b + wing * .5},
                     {48, 44 + 4 * b + wing * .45}, {38, 39 + b});
            pectoral(mid, {33, 34 - 5 * bank}, {41, 33 - 5 * bank}, {51, 40 + 3 * b + wing * .25},
                     {42, 36 + b});
            pectoral(light, {48, 44 + 4 * b + wing * .45}, {59, 47 + 5 * b + wing * .5},
                     {66, 46 + 5 * b + wing * .5}, {61, 48 + 5 * b + wing * .5},
                     {55, 47 + 5 * b + wing * .5});
        }
    }
#undef pectoral
    int eyeRise = round(bank * 7);
    if (front > 0) {
        double center = head - (kind == 2 ? 1 : 11) * side;
        for (int sign = -1; sign <= 1; sign += 2) {
            double eye = center + sign * (radius - 5) * front;
            if (sign < 0 && front < .83)
                continue;
            int ex = round(eye), ey = 31 - eyeRise;
            if (art.stage < 2)
                lifeEye(a, ex, ey, art);
            else
                for (int j = -2; j <= 2; ++j)
                    for (int i = -2; i <= 2; ++i)
                        if (i * i + j * j <= 5)
                            dot(a, ex + i, ey + j, 0x101f36);
            dot(a, ex - 1, ey - 1, ice);
            dot(a, ex, ey - 1, 0xffefbd);
            if (kind == 1 && front > .78) {
                poly(0xf3fcff, {ex - 3, 26}, {ex + 1, 24}, {ex + 4, 25}, {ex + 1, 28},
                     {ex - 3, 28});
            }
        }
    } else {
        if (art.stage < 2)
            lifeEye(a, kind == 2 ? 32 : 22, 30 - eyeRise, art);
        else if (kind == 2) {
            poly(ink, {29, 31 - eyeRise}, {31, 28 - eyeRise}, {34, 28 - eyeRise},
                 {35, 31 - eyeRise}, {33, 33 - eyeRise}, {30, 33 - eyeRise});
            dot(a, 31, 30 - eyeRise, ice);
            dot(a, 32, 30 - eyeRise, 0xffefbd);
        } else {
            poly(ink, {19, 31 - eyeRise}, {21, 29 - eyeRise}, {24, 29 - eyeRise},
                 {25, 32 - eyeRise}, {23, 34 - eyeRise}, {20, 33 - eyeRise});
            dot(a, 21, 30 - eyeRise, 0xffefbd);
            dot(a, 22, 30 - eyeRise, 0xffefbd);
            dot(a, 21, 31 - eyeRise, ice);
        }
        if (kind == 0)
            for (int i = 0; i < 3; i++) {
                dot(a, 10 + i * 3, 26 - i, light);
                dot(a, 11 + i * 3, 26 - i, mid);
            }
    }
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
            int x = 30 + i * q * 3, y = 17 - (58 - abs(i) * 4) * q + 51 * q * q;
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

static void drawSwimmingWhale(Pixel *a, double t, int school, double spray, int skin, double load,
                              int kind, Breach pose, SwimStyle swim) {
    drawLifeWhale(a, t, school, spray, skin, load, kind, pose, swim, 2, 0, 0, 0);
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
    drawSwimmingWhale(a, t, school, spray, skin, load, kind, (Breach){0},
                      (SwimStyle){0, 0, 1, 0, 0});
}
