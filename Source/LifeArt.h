#pragma once
#include "Voyage.h"

static const char *growthTitle(int kind, int stage, int korean) {
    static const char *const names[][6] = {
        {"Hum", "Melody", "Singer", "Chorus", "Anthem", "Ocean Song"},
        {"Ink", "Patch", "Saddle", "Scout", "Leader", "Eclipse"},
        {"Click", "Pulse", "Diver", "Echo", "Sonar", "Deep Echo"},
        {"Flake", "Frost", "Pearl", "Ice Bell", "Moonbow", "Aurora"},
        {"Pup", "Grayback", "Cutter", "Hunter", "Silver Fang", "Riptide"},
        {"Speck", "Freckle", "Dapple", "Stardust", "Nebula", "Galaxy"},
        {"콧노래", "가락", "노래꾼", "바다 합창", "큰 울림", "대양의 노래"},
        {"먹물", "흰점", "은빛 안장", "정찰꾼", "우두머리", "일식"},
        {"딸깍이", "맥박", "잠수꾼", "반향", "음파", "심해의 메아리"},
        {"눈송이", "서리", "진주", "얼음종", "달무리", "오로라"},
        {"아기 상어", "잿빛 등", "칼날", "사냥꾼", "은빛 송곳니", "급류"},
        {"깨알", "주근깨", "얼룩", "별가루", "성운", "은하수"},
    };
    return names[(korean ? 6 : 0) + kind][stage];
}

// Stage and route are the indices used by Drift's growth settings. Marks follow
// the projected rib cage instead of staying fixed on the 112 by 60 canvas.
typedef struct {
    Pixel ink, deep, blue, mid, light, ice, mark;
    int stage, route, marks, opal;
    unsigned seed;
    double youth, age;
} LifeArt;

static Pixel whaleMix(Pixel a, Pixel b, int percent) {
    int keep = 100 - percent;
    return ((((a >> 16) & 255) * keep + ((b >> 16) & 255) * percent) / 100 << 16) |
           ((((a >> 8) & 255) * keep + ((b >> 8) & 255) * percent) / 100 << 8) |
           (((a & 255) * keep + (b & 255) * percent) / 100);
}

static LifeArt lifeArt(const Pixel *base, int stage, int route, unsigned seed, Pixel accent, int marks) {
    static const Pixel palettes[][6] = {
        {0}, // Ocean retains the player's chosen palette.
        {0x070d30, 0x0c1841, 0x152c68, 0x115889, 0x15c5c3, 0x96fff2},
        {0x173760, 0x315f87, 0x568fc6, 0x84c7ee, 0xb6fcff, 0xffffff},
        {0x511d48, 0x922e54, 0xc5495d, 0xf57271, 0xffad85, 0xffefc4},
        {0x170f3a, 0x2f1e67, 0x482d89, 0x7856c9, 0xb498fb, 0xffdaff},
        {0x123644, 0x205462, 0x387a83, 0x62a99e, 0x93dfbd, 0xdeffdd},
    };
    stage = stage >= 0 && stage <= 5 ? stage : 2;
    route = route >= 0 && route <= 5 ? route : 0;
    Pixel c[6];
    for (int i = 0; i < 6; ++i)
        c[i] = route ? whaleMix(base[i], palettes[route][i], stage >= 4 ? 86 : 73) : base[i];

    Pixel mark = accent ? whaleMix(accent, 0xffffff, 18) : c[5];
    // Only the final form wears the extra marks. The calf option and earlier
    // stages in the evolution preview keep their own proportions and colors.
    if (stage != 5) marks = 0;
    return (LifeArt){c[0],
                     c[1],
                     c[2],
                     c[3],
                     c[4],
                     c[5],
                     mark,
                     stage,
                     route,
                     marks,
                     seaOpal(seed),
                     seaPattern(seed),
                     stage == 0   ? 1.
                     : stage == 1 ? .43
                                  : 0.,
                     stage < 3 ? 0. : (stage - 2) / 3.};
}

// The opal tint catches the edges and midtones but leaves the darkest
// colors intact. Apply it before any purchased dye, pattern or accessory.
static LifeArt lifeHighlights(LifeArt art) {
    if (art.opal) {
        art.mid = whaleMix(art.mid, 0x9e87cd, 31);
        art.light = whaleMix(art.light, 0x7deade, 56);
        art.ice = whaleMix(art.ice, 0xffd8fc, 63);
        art.mark = whaleMix(art.mark, 0xbfffe7, 55);
    }
    return art;
}

static void lifeEye(Pixel *a, int x, int y, LifeArt art) {
    int r = art.stage ? 2 : 3;
    for (int j = -r; j <= r; ++j)
        for (int i = -r; i <= r; ++i)
            if (i * i + j * j <= r * r + 1)
                dot(a, x + i, y + j, j >= r - 1 ? 0x172b4d : 0x091936);
    for (int j = 0; j < r - 1; ++j)
        for (int i = 0; i < r - 1; ++i)
            dot(a, x + i - r + 2, y + j - r + 2, 0xf4fff8);
    dot(a, x + r - 2, y + r - 2, art.ice);
}

// Paint only existing body pixels. The spectral theme is premultiplied and
// its partially transparent flank must keep exactly the same click mask.
static inline void lifePigment(Pixel *a, int x, int row, Pixel color, int coverage) {
    if ((unsigned)row >= H) return;
    Pixel *p = a + row * W + x;
    unsigned opacity = *p >> 24;
    if (!opacity) return;
    if (opacity < 255) color = whaleMix(0, color, opacity * 100 / 255);
    if (coverage < 100) color = whaleMix(*p, color, coverage);
    *p = (opacity << 24) | color;
}

// Three keepsakes follow the swimmer's actual ribs, including on turns.
// Foam sits behind the fin. Current follows the spine. Moonlight reaches
// forward and catches the upper edge of the shoulder.
static void lifeKeepsakes(Pixel *a, LifeArt art, int kind, double side, double bank, double tilt,
                          double head, double span, const int *tops, const int *bottoms) {
    if (!art.marks || side < .24) return;
    int coverage = round(100 * betweenB(side, .24, .54) * betweenB(fabs(tilt), .09, .48));
    if (!coverage) return;
    int down = tilt < 0 ? -1 : 1;
    const Pixel currents[] = {0x42f5ff, 0xffb244, 0xff835c, 0x8684ff, 0x95faff, 0xffce57};
    Pixel flow = whaleMix(currents[kind], art.mark, art.opal ? 62 : 26);
    Pixel foam = whaleMix(flow, 0xffffff, 69);
    Pixel edge = whaleMix(flow, art.ink, 69);
    Pixel shade = whaleMix(flow, art.deep, 48);
    double origin = ((art.seed >> 21) & 7) * .42;
    for (int x = 0; x < W; ++x) {
        double rib = 57 * (x - head) / span;
        int h = bottoms[x] - tops[x];
        if (h < 6 || rib < 5 || rib > 51) continue;
        double base = tops[x] + (.5 - .05 * tilt - bank * (kind < 4 ? .44 * down : .18)) * h;
        double q = rib - origin;
        if (q >= 24 && q <= 47) {
            int bead = (int)((q - 24) / 6);
            double u = q - 27 - 6 * bead;
            int y = round(base + h * tilt * ((bead & 1) ? .04 : -.11));
            if (fabs(u) < 1.65) {
                int radius = fabs(u) < .72 ? 1 : 0;
                lifePigment(a, x, y - radius - 1, edge, coverage);
                lifePigment(a, x, y + radius + 1, edge, coverage);
                lifePigment(a, x, y, radius ? foam : flow, coverage);
                if (radius) {
                    lifePigment(a, x, y - down, foam, coverage);
                    lifePigment(a, x, y + down, flow, coverage);
                }
            }
        }
        if (art.marks >= 2 && rib >= 10 && rib <= 36) {
            double wave = kind == 0 ? .14 * sin(.36 * q)
                        : kind == 1 ? -.13 * cos(.25 * (q - 12))
                        : kind == 2 ? .11 * sin(.59 * q)
                        : kind == 3 ? .17 * cos(.24 * q)
                        : kind == 4 ? .13 - .032 * fmod(q, 8)
                                    : -.09 + .18 * ((int)(q / 4) % 2);
            int y = round(base + (.07 + wave) * h * tilt);
            lifePigment(a, x, y, flow, coverage);
            if (rib > 14 && rib < 28 && kind != 5) lifePigment(a, x, y + down, shade, coverage);
        }
        if (art.marks >= 3) {
            double u = (q - 17) / 12;
            if (fabs(u) >= 1) continue;
            double shift = kind < 4 ? .30 * down : .07;
            int y = round(tops[x] + h * (.5 + (.16 * u * u - .38) * tilt - shift * bank));
            lifePigment(a, x, y, foam, coverage);
            if (fabs(u) < .73) lifePigment(a, x, y + down, flow, coverage);
            if (fabs(u) < .37) lifePigment(a, x, y + 2 * down, edge, coverage);
        }
    }
}

// Project each species' markings onto the current body columns. The sea and
// adoption seed affect the colors and spacing, not the animal's identity.
static void lifeSpots(Pixel *a, LifeArt art, int kind, double side, double bank, double tilt, double head,
                      double end, const int *tops, const int *bottoms) {
    if (art.stage == 2 && !art.seed && !art.route) return;
    if (side < .14 || end <= head) return;
    const Pixel tones[] = {0x82ecff, 0xffd17c, 0xff966c, 0x7892ff, 0xc8edff, 0xffce60};
    int stage = art.stage;
    // Project the nearer flank. Fade it along the contour before the
    // opposite side comes into view, so no marking jumps across the body.
    int coverage = round(100 * betweenB(side, .14, .43) * betweenB(fabs(tilt), .09, .48));
    if (!coverage) return;
    int down = tilt < 0 ? -1 : 1;
    Pixel bright = whaleMix(tones[kind], art.mark, art.route ? 60 : 22);
    // Vary position, spacing, line weight and undertone independently.
    const Pixel glints[] = {0x83e7ea, 0xe2acff, 0xffd892, 0xbdd4ff};
    if (art.seed) bright = whaleMix(bright, glints[(art.seed >> 6) & 3], 32);
    if (art.opal) bright = whaleMix(0x6dffe4, art.ice, 26);
    Pixel dim = whaleMix(art.deep, bright, 53);
    double seed = (art.seed & 31) * .19;
    double spacing = .86 + ((art.seed >> 8) & 7) * .04;
    double drift = ((art.seed >> 11) & 7) * .019 - .06;
    int thick = stage >= 4 || (stage >= 1 && (art.seed & 32));
    double span = end - head;
    // A calf has just a hint of its adult markings.
    bright = whaleMix(art.mid, bright, 35 + 13 * stage);
    for (int x = 0; x < W; x++) {
        double u = (x - head) / span;
        if (u < -.07 || u > .14 + stage * .135 || bottoms[x] - tops[x] < 6) continue;
        double h = bottoms[x] - tops[x];
        double v = .32 + drift;
        double rib = 57 * u * spacing;
        int count = 1 + (stage >= 3) + (stage == 5);
        if (stage == 2 && art.seed && (kind == 2 || (kind == 4 && thick))) ++count;
        for (int j = 0; j < count; j++) {
            double y = v;
            Pixel c = j == 0 ? bright : dim;
            switch (kind) {
            case 0: // Lines of song over the shoulder, with a broken harmony.
                y += .095 * sin(.29 * rib + seed - j * .64) + .107 * j;
                if (j == 1 && fmod(rib + 8 + seed, 9) < 3) continue;
                if (j == 0 && (art.seed & 128) && fmod(rib + 7, 13) < 2) continue;
                break;
            case 1: { // A pale saddle opens into nested crescents.
                double r = (rib - 4 - seed - .8 * stage - j * 6) / (5 + stage);
                if (fabs(r) > 1) continue;
                y += .15 - .29 * sqrt(1 - r * r) + .066 * j;
                c = j == 0 ? whaleMix(art.ice, bright, art.opal ? 70 : 16) : bright;
                break;
            }
            case 2: { // Broken rings like sucker scars.
                double radius = 1.85 + .34 * stage + .21 * ((art.seed >> 17) & 7);
                double r = (fmod(rib + 6 + seed, 13) - 6) / radius;
                if (fabs(r) > 1 || (j == 2 && r > .36)) continue;
                y += (j == 1 ? -.12 : .12) * sqrt(1 - r * r) + (j == 2 ? .076 : 0);
                break;
            }
            case 3: // Folded ribbons of polar light.
                y += .12 * sin(.21 * rib + seed + .75 * j) + .09 * j;
                c = j == 1 ? 0x48cfc8 : j == 2 ? 0xc6a6ff : bright;
                break;
            case 4: { // Swept, silver chevrons behind the gills.
                double r = rib - 1 - seed - 9 * j;
                if (r < 0 || r > 6) continue;
                y += .17 - .051 * ((art.seed & 512) ? 6 - r : r);
                c = j == 1 ? art.ice : bright;
                break;
            }
            default: // Rows of stars, with larger gold centers on the back.
                if (fmod(rib + seed + 4 + 3 * j, 8) > 1.65) continue;
                y += .146 * j - .11;
                c = j == 1 ? art.ice : bright;
            }
            double depth = kind < 4 ? down * sqrt(fmax(0, y * (1 - y))) : .18;
            int row = tops[x] + round((.5 + (y - .5) * tilt - depth * bank) * h);
            if (row <= tops[x] || row >= bottoms[x] || row + down <= tops[x] || row + down >= bottoms[x]) continue;
            lifePigment(a, x, row, c, coverage);
            if (thick && !j && h > 12 && kind != 2)
                lifePigment(a, x, row + down, kind == 5 ? c : dim, coverage);
        }
    }
    lifeKeepsakes(a, art, kind, side, bank, tilt, head, span, tops, bottoms);
}

// Project attachments with the dorsal plane. Roots stay under the body and
// the upper edge folds out of sight during a roll or head-on turn.
static void mantle(Pixel *a, LifeArt art, int kind, double head, double side, double tilt,
                   double offset, double phase) {
    if (art.stage < 2 || side < .08) return;
    double growth[] = {0, 0, .23, .51, .78, 1};
    double g = growth[art.stage], lift = g * tilt * side;
    double root = 30 + offset - 10 * tilt;
    double sway = sin(phase * .53);
    const Pixel hues[] = {0x59eeff, 0xffbf47, 0xff723e, 0x68ffe4, 0x80dfff, 0xffd367};
    Pixel hue = whaleMix(hues[kind], art.mark, art.route ? 38 : 8);
    if (art.opal) hue = whaleMix(hue, 0x66ffdd, 48);
    // Moonlight reaches the tips of the fully grown dorsal fin, too.
    if (art.marks >= 3) hue = whaleMix(hue, 0xafa1ff, 56);
    Pixel gleam = whaleMix(hue, 0xffffff, 62), shade = whaleMix(art.deep, hue, 39);
    if (art.marks >= 3) gleam = 0xfff3ce;
#define crest(color, ...) do { \
    Pt pts[] = {__VA_ARGS__}; \
    int count = sizeof(pts) / sizeof(*pts); \
    for (int n = 0; n < count; n++) { \
        pts[n].x = head + pts[n].x * side; \
        pts[n].y = root - pts[n].y * lift; \
    } \
    polygon(a, color, pts, count); \
} while (0)
    if (kind == 0) {
        // Long, ribbed sails echo the humpback's white pectoral fins.
        for (int i = art.stage - 2; i >= 0; --i) {
            double x = 2 + 10 * i, h = 17 - 3 * i, tip = x + 13 + g * 8;
            double y = h + 1.6 * sin(.52 * phase - i);
            crest(art.deep, {x - 5,-6}, {x + 1,h - 4}, {x + 8,y}, {tip,y - 1},
                  {x + 11,y - 6}, {x + 8,-7});
            crest(shade, {x - 3,-4}, {x + 2,h - 4}, {x + 8,y - 1},
                  {tip - 2,y - 1}, {x + 9,y - 6}, {x + 6,-4});
            crest(hue, {x - 3,0}, {x + 1,h - 4}, {x + 8,y}, {tip,y - 1},
                  {x + 7,y - 3}, {x + 3,h - 5});
            crest(gleam, {x,0}, {x + 6,h - 4}, {x + 11,y - 2}, {x + 7,h - 6});
        }
    } else if (kind == 1) {
        // Gold rim around a single hooked black dorsal. Leave the notch open.
        double tip = 21 + 15 * g;
        crest(art.ink, {3,-4}, {10,11}, {17,17}, {26,19}, {tip,17},
              {23,11}, {22,6}, {29,0}, {39,0}, {29,-5});
        crest(hue, {4,0}, {10,11}, {17,17}, {26,19}, {tip,17},
              {21,16}, {13,11});
        crest(gleam, {11,12}, {18,17}, {26,19}, {18,15});
        if (art.stage >= 4) {
            crest(hue, {tip,17}, {23,11}, {22,6}, {29,0}, {39,0}, {27,-2},
                  {19,5}, {19,10}, {24,15});
            if (art.stage == 5)
                crest(gleam, {27,8}, {30,12}, {33,8}, {30,5});
        }
    } else if (kind == 2) {
        // Terraced basalt vents. Each new chimney exposes another hot fissure.
        for (int i = 0; i < art.stage - 1; i++) {
            double x = 2 + i * 10, h = 16 - 3 * i + (i == 1 ? 5 : 0);
            crest(art.ink, {x - 3,-5}, {x,h - 2}, {x + 6,h}, {x + 9,h - 2}, {x + 13,-6});
            crest(art.blue, {x - 2,-2}, {x + 1,h - 2}, {x + 6,h - 1}, {x + 5,1});
            crest(hue, {x,h - 2}, {x + 6,h}, {x + 9,h - 2}, {x + 4,h - 4});
            crest(gleam, {x + 1,h - 2}, {x + 6,h - 1}, {x + 4,h - 3});
            crest(hue, {x + 4,h - 3}, {x + 6,8}, {x + 3,5}, {x + 4,0},
                  {x + 2,6}, {x + 4,9});
        }
    } else if (kind == 3) {
        // A flowing aurora, with a separate phase along each trailing hem.
        for (int j = 0; j < (art.stage == 5 ? 3 : art.stage >= 4 ? 2 : 1); j++) {
            int length = (int)((26 + 39 * g - 7 * j) * side);
            Pixel tint = j == 0 ? hue : j == 1 ? 0xa595ff : 0xffb6f2;
            for (int i = 0; i <= length; ++i) {
                double u = i / (double)length;
                double y = (14 - 4 * j + 3 * sin(8 * u - phase * .53 - j * .62)) *
                           betweenB(u, 0, .34) - 3 * u - 8 * (1 - betweenB(u, 0, .28));
                int x = round(head + i);
                for (int r = 0; r < 5; r++)
                    dot(a, x, round(root - (y - r * (1 - u)) * lift),
                        r ? whaleMix(tint, art.blue, 12 * r) : gleam);
            }
        }
    } else if (kind == 4) {
        // Serrated ice blades grow backwards from the primary fin.
        for (int i = 0; i < art.stage - 1; ++i) {
            double x = 19 + i * 8, tip = x + 15 - i, h = 18 - i * 3.8;
            crest(art.ink, {x - 6,-3}, {x + 2,h - 7}, {tip,h}, {x + 7,1}, {x + 10,-6});
            crest(shade, {x - 4,-2}, {x + 2,h - 6}, {tip - 1,h - 1}, {x + 5,-3});
            crest(gleam, {x - 6,-3}, {x + 2,h - 7}, {tip,h}, {x + 4,h - 6});
            crest(hue, {x,0}, {tip - 2,h - 3}, {x + 6,2});
        }
    } else {
        // The whale shark's spotted back carries a ringed sun.
        double cx = head + 2 * side, cy = root - (10 + sway) * lift;
        int r = round(8 * fabs(lift));
        for (int y = -r; y <= r; ++y)
            for (int x = -r; x <= r; ++x) {
                int d = x*x + y*y;
                if (d <= r*r) dot(a, round(cx) + x, round(cy) + y,
                    d > (r-1)*(r-1) ? gleam : x + y < -3 ? 0xffed93 : y > 2 ? 0xcb6338 : hue);
            }
        if (art.stage >= 3) {
            for (int i = 0; i < 120; i++) {
                double angle = i * M_PI / 60;
                double dx = cos(angle) * 21 * g;
                double dy = sin(angle) * 4 - .25 * dx;
                if (i > 60 && hypot(dx, dy) < 8) continue;
                dot(a, round(cx + dx * side), round(cy + lift * dy), i < 60 ? gleam : hue);
            }
        }
        if (art.stage == 5) {
            for (int j = 0; j < 4; ++j) {
                double x = 29 + j * 7, y = 11 - 2 * j + 2 * sin(phase * .62 - j);
                crest(hue, {x - 3,y}, {x,y + 4}, {x + 3,y}, {x,y - 4});
                crest(gleam, {x - 1,y}, {x,y + 2}, {x + 1,y}, {x,y - 2});
            }
        }
    }
#undef crest
}
