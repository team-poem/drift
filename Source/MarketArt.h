#pragma once
#include <stdlib.h>
#include "Harbor.h"

// Decorative pixels never extend the swimmer's click mask.
static inline void seaDot(uint32_t *a, int x, int y, uint32_t color) {
    if ((unsigned)x < 112 && (unsigned)y < 60) a[y * 112 + x] = 0xff000000u | color;
}
static inline void seaStar(uint32_t *a, int x, int y, uint32_t color, int radius) {
    for (int i = -radius; i <= radius; i++) {
        seaDot(a, x + i, y, color);
        seaDot(a, x, y + i, color);
    }
    seaDot(a, x, y, 0xffffff);
}
// Preserve the swimmer's shading. Apply the wash before drawing either style of hat.
static inline void seaMark(uint32_t *a, int skin) {
    if (skin >= 4 && skin <= 7) {
        const unsigned palette[][3] = {{0x083262, 0x166bb1, 0x49faf0},
                                       {0x513786, 0x9672f4, 0x52eebb},
                                       {0x17295b, 0x40529d, 0xffeb9d},
                                       {0x925322, 0xffb72f, 0xffed87}};
        for (int y = 5; y < 52; y++)
            for (int x = 1; x < 110; x++) {
                uint32_t *p = a + y * 112 + x, c = *p;
                int v = ((c & 255) + 2 * ((c >> 8) & 255) + ((c >> 16) & 255)) / 4;
                if ((c >> 24) != 255 || v < 46 || v > 218) continue;
                int stripe = (x + 2 * y) % 19;
                int shine = skin == 5   ? stripe < 5
                            : skin == 7 ? (x % 6 == y % 6)
                                        : (x * 13 + y * 23) % 83 < 2;
                uint32_t base = palette[skin - 4][shine ? 2 : v > 118];
                if (shine)
                    *p = 0xff000000u | base;
                else {
                    uint32_t mixed = 0xff000000u;
                    for (int step = 0; step < 24; step += 8)
                        mixed |= ((((base >> step) & 255) * 3 + ((c >> step) & 255)) / 4) << step;
                    *p = mixed;
                }
            }
    }
}
static inline void seaPaintScene(uint32_t *a, const int64_t *s, double t, double front, double roll, int month,
                            int move, int feeding, int calm, int companion) {
    if (!s[SeaOwned]) return;
    int head = 30 + (int)round(26 * (1 - sqrt(fmax(0, 1 - front * front)))), top = 30;
    for (int y = 8; y < 30; y++)
        if (a[y * 112 + head] >> 24) {
            top = y;
            break;
        }
    double tilt = cos(roll);
    int height = 30 - top;
    top = 30 - (int)round(height * tilt);
    int hat = (int)s[SeaHat] - 1;
    if (hat >= 0) {
        static const char *icons[][10] = {
            {".....yyyyy.....", "....y#####y....", "...y##www##y...", "..y##w#w#w##y..",
             "yy####www####yy", "y#####w#w#####y", ".y###########y.", "..yyyyyyyyyyy..",
             "...rrrrrrrrr...", "...#########..."},
            {"....#######....", "..##bbbbbbb##..", ".#bb#######bb#.", "#b#.........#b#",
             "#b#.........#b#", "###........####", "...........#pp#", "...........#pb#",
             "...........#pp#", "............##."},
            {"....bbbbbbb...r", "..bbwwwwwwwbb.#", ".bw.........b.#", "bw...........b#",
             "bw...........b#", "b............b#", "b...........#wb", "b...........#rb",
             ".b..........#wb", "..bb.........b."},
            {".......b.......", "b.....byb.....b", "yb....yyy....by", "yyb..yyyyy..byy",
             "yyyyyywwwyyyyyy", ".yyyyywbwyyyyy.", ".ybyyybbbyyyby.", ".yyyyyybyyyyyy.",
             ".rrrrrrrrrrrrr.", ".yyyyyyyyyyyyy."}};
        if (hat < 4) {
            int w = (int)round(24 - 4 * front);
            int h = (int)round(16 * fabs(tilt));
            int mount = hat == 1 ? 7 : hat == 2 ? 9 : 13;
            for (int y = 0; y < h; y++)
                for (int x = 0; x < w; x++) {
                    char ch = icons[hat][y * 10 / h][x * 15 / w];
                    if (ch != '.')
                        seaDot(a, head + x - w / 2, top + (tilt < 0 ? -1 : 1) * (y - mount * h / 16),
                               ch == '#'   ? 0x182438
                               : ch == 'w' ? 0xffffff
                               : ch == 'r' ? 0xef4550
                               : ch == 'y' ? 0xffca40
                               : ch == 'b' ? 0x56deff
                                           : 0xed63be);
                }
        }
    }
    if (calm) return;
    int wake = (int)s[SeaWake] - 1;
    static const unsigned rainbow[] = {0xff6288, 0xff995e, 0xffde70, 0x69e992,
                                       0x4cd7ef, 0x7481fe, 0xd897ff};
    if (wake >= 0)
        for (int i = 0; i < 20; i++) {
            int x = 92 + i, y = 31 + (int)(3 * sin(2 * t - .28 * i));
            if (a[y * 112 + x]) continue;
            if (wake == 10)
                for (int j = 0; j < 7; j++)
                    seaDot(a, x, y + j - 3, rainbow[j]);
            else if (wake == 26) {
                seaDot(a, x, y, 0x9382ff);
                if (i == 16) seaStar(a, x, y, 0xffcd70, 3);
            } else if (i % 4 == 1) {
                y += (int)(6 * sin(i + 1.6 * t));
                if (wake == 9) {
                    seaDot(a, x, y, 0xff91af);
                    seaDot(a, x + 1, y - 1, 0xffd0ec);
                } else
                    seaStar(a, x, y, 0xffdf7a, i % 3 == 0);
            }
        }
    if (s[SeaWater] == 15)
        for (int x = 22; x < 88; x++) {
            int y = 51 + (int)(2 * sin(x * .24 + t));
            if ((x + (int)(t * 4)) % 13 < 8) seaDot(a, x, y, 0xa0def6);
        }
    if (s[SeaWater] == 16)
        for (int i = 0; i < 4; i++) {
            int x = 16 + i * 24 + (int)(4 * sin(i + t)), y = 10 + (int)(3 * cos(i + t));
            int season = (month % 12) / 3;
            if (!season)
                seaStar(a, x, y, 0xb5ebff, 2);
            else if (season == 1) {
                seaStar(a, x, y, 0xff9fc9, 1);
                seaDot(a, x, y, 0xffdd74);
            } else if (season == 2) {
                for (int j = -2; j <= 2; j++)
                    seaDot(a, x + j, y, 0x46debc);
                seaDot(a, x + 3, y + 1, 0xffff86);
                seaDot(a, x + 3, y - 1, 0xffff86);
            } else
                for (int j = -2; j <= 2; j++) {
                    seaDot(a, x + j, y + j, 0xff9751);
                    seaDot(a, x + j, y + j + 1, 0xffd452);
                }
        }
    if (!companion && s[SeaPet]) {
        int pet = (int)s[SeaPet] - 1, px = 64 + (int)(8 * sin(t * .55)),
            py = 48 + (int)(3 * cos(t * 1.2));
        for (int j = -3; j <= 3; j++)
            for (int i = -6; i <= 8; i++) {
                int body = i * i + 4 * j * j < 29;
                if (pet == 12) {
                    if (body && j <= 0) seaDot(a, px + i, py + j, j == -2 ? 0xffd4fa : 0xd591f1);
                    if (j > 0 && i >= -3 && i <= 3 && i % 3 == 0)
                        seaDot(a, px + i + (int)round(sin(t + j)), py + j, 0xffbffe);
                } else if (pet == 27) {
                    if (abs(i) + abs(j) <= 4 || (j == 0 && i > 0))
                        seaDot(a, px + i, py + j, i == 0 ? 0xffdd84 : 0x9078fa);
                } else if (body || (i >= 5 && abs(j) <= i - 5))
                    seaDot(a, px + i, py + j,
                           pet == 11 ? ((i + 2 * j) % 4 ? 0xffeed7 : 0xfb6324)
                           : j > 0   ? 0xd1f1ff
                                     : 0x4d9ddd);
            }
        seaDot(a, px - 3, py, 0x162244);
    }
    if (move && s[SeaMove])
        for (int i = 0; i < 7; i++)
            seaStar(a, 56 + (int)(43 * cos(t + i * .898)), 30 + (int)(23 * sin(t + i * .898)), rainbow[i],
                    1 + i % 2);
    if (feeding && s[SeaBite])
        for (int i = 0; i < 12; i++) {
            int x = 17 + (int)((5 + i) * cos(i + t * 2)), y = 32 + (int)((5 + i) * sin(i + t * 2));
            for (int j = 0; j < 8; j++)
                seaDot(a, x + (int)round(1.5 * cos(j * .785)), y + (int)round(1.5 * sin(j * .785)),
                       j < 3 ? 0x57d8fa : 0xd6ffff);
        }
    int xs[] = {head + 9, 49, 95, 73, 35, 79, 27}, ys[] = {top - 6, 18, 39, 47, 55, 14, 26};
    for (int k = SeaHat; k <= SeaBite; k++)
        if (s[k] && seaPolished(s, (int)s[k] - 1)) {
            if (companion && k == SeaPet) continue;
            if ((k == SeaMove && !move) || (k == SeaBite && !feeding)) continue;
            int j = k - SeaHat;
            seaStar(a, xs[j], ys[j], 0xffcb4c, 2 + (sin(3 * t + k) > .4));
            seaStar(a, xs[j] + 4, ys[j] - 3, 0xfff2ae, 1);
        }
}
static inline void seaPaint(uint32_t *a, const int64_t *s, double t, double front, double roll, int month,
                            int move, int feeding) {
    seaPaintScene(a, s, t, front, roll, month, move, feeding, 0, 0);
}
#include <time.h>
static inline int seaMonth(void) {
    time_t now = time(NULL);
    struct tm m;
#ifdef _WIN32
    if (localtime_s(&m, &now)) return 1;
#else
    if (!localtime_r(&now, &m)) return 1;
#endif
    return 1 + m.tm_mon;
}
