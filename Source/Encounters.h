#pragma once
#include "Voyage.h"
#include <stdlib.h>

// One sighting per sea, in the same append-only order as the map.
// The guide belongs to the whole pod. Seeing a scene grants no XP or items.
typedef struct { const char *name, *koName; } SeaEncounter;
static inline SeaEncounter seaEncounter(int region) {
    static const SeaEncounter list[SeaStops] = {
        {"Butterflyfish school", "나비고기 떼"}, {"Coral spawn", "산호의 산란"},
        {"Sardine run", "정어리 대이동"}, {"Polar lights", "극지의 오로라"},
        {"Firefly squid", "반딧불오징어"}, {"Mineral plume", "열수 기둥"},
        {"Shooting stars", "유성우"}, {"Whale echo", "고래의 잔영"},
        {"Lanternfish", "샛비늘치 무리"}, {"Sunken arches", "물에 잠긴 아치"},
        {"Jelly bloom", "해파리 무리"}, {"Ammonite drift", "암모나이트"},
        {"Passing giant", "거대한 고래"}
    };
    return list[region >= 0 && region < SeaStops ? region : 0];
}

static inline SeaEncounter encounterHint(int growth, int nearby, int solo) {
    static const SeaEncounter hints[] = {
        {"Turn on growth", "고래 키우기를 켜 주세요."},
        {"Turn on Nearby life", "주변 생물을 켜 주세요."},
        {"Swim solo to spot rare scenes", "동료 없이 헤엄칠 때만 볼 수 있어요."},
        {"On long breaks while swimming solo", "잠시 자리를 비우면 가끔 나타나요."}
    };
    return hints[!growth ? 0 : !nearby ? 1 : !solo ? 2 : 3];
}

static inline int encounterCount(int seen) {
    int count = 0;
    for (int i = 0; i < SeaStops; ++i) count += (seen >> i) & 1;
    return count;
}

// Use the existing break clock. Never make up for an interrupted visit or
// wake a resting swimmer. No extra timers, random draws or per-frame I/O.
static inline double encounterStart(uint32_t seed, int region) {
    return 100 + ((seed ^ (uint32_t)region * 2654435761u) % 120);
}
static inline double encounterTime(double idle, uint32_t seed, int region) {
    if (idle < 100 || idle >= 233 || region < 0 || region >= SeaStops) return -1;
    double t = idle - encounterStart(seed, region);
    return t >= 0 && t < 14 ? t : -1;
}

typedef struct {
    uint32_t *pixels;
    double opacity;
    int painted, shift;
} EncounterArt;

static inline void encounterDot(EncounterArt *a, int x, int y, uint32_t color, double light) {
    // The shared 112 x 60 swimmer sprite already contains clothes and spray.
    // Never paint over it or touch the body hit mask.
    x += a->shift;
    if (x < 0 || x >= 112 || y < 0 || y >= 60 || a->pixels[112 * y + x]) return;
    uint32_t alpha = (uint32_t)fmin(255, 210 * a->opacity * light);
    if (!alpha) return;
    uint32_t rb = (((color & 0xff00ff) * alpha) >> 8) & 0xff00ff;
    uint32_t g = (((color & 0xff00) * alpha) >> 8) & 0xff00;
    a->pixels[112 * y + x] = (alpha << 24) | rb | g;
    ++a->painted;
}

static inline double encounterFade(double x) {
    x = fmin(1, fmax(0, x));
    return x * x * (3 - 2 * x);
}

static inline void encounterGlint(EncounterArt *a, int x, int y, uint32_t color, double strength) {
    encounterDot(a, x, y, 0xf7ffff, strength);
    for (int i = -1; i <= 1; i += 2) {
        encounterDot(a, x + i, y, color, strength * .66);
        encounterDot(a, x, y + i, color, strength * .82);
    }
}

// A regular visitor fades out before a sighting and back in after it.
static inline double encounterVisitorOpacity(double idle, uint32_t seed, int region) {
    if (idle < 99 || idle >= 234) return 1;
    return encounterFade(fabs(idle - encounterStart(seed, region) - 7) - 7);
}

// A distant whale. The body is a few pixels high, with a wave running to
// the flukes. In the graveyard the outline appears and dissolves in pieces.
static inline void encounterWhale(EncounterArt *a, double t, int echo) {
    const char *rows[] = {
        "...........................b............",
        "...........bbbbbbbbbbbb...bb............",
        "......bbbbbccccccccccccbbbbbb...........",
        "...bbbcccccccccccccccccccccccbbb.....bb.",
        ".bbcccccccccccccccccccccccccccccbbbbbbb.",
        "bcccccccccccccccccccccccccccccccccccccbb",
        "aaaadccccccccccbbbccccccaaaaaaaaa.....bb",
        "..aaaaaaaaaaaacccccbaaaa................",
        "......aaaaaaaaaaacccb...................",
        "...................bbb.................."
    };
    int left = (int)round(a->shift ? 44 - t * .84 : 48 - t * 1.9);
    for (int i = 0; i < 40; ++i) {
        double tail = encounterFade((i - 21.) / 17);
        int y = (int)round(4 + sin(.62 * t) + tail * 2.3 * sin(1.7 * t - .13 * i));
        double light = echo ? .28 + .23 * sin(.48 * i - 1.7 * t) : .76;
        for (int j = 0; j < 10; ++j) {
            char v = rows[j][i];
            if (v == '.') continue;
            uint32_t color = v == 'a' ? 0x89dbea : v == 'b' ? 0xa3ebff :
                             v == 'c' ? (echo ? 0x789bc8 : 0x295480) : 0xffeda1;
            encounterDot(a, left + i, y + j, color, light * (v == 'c' && echo ? .38 : 1));
        }
    }
    if (echo) {
        for (int i = 0; i < 9; ++i)
            encounterDot(a, left + 37 + i * 2, 8 + (int)round(3 * sin(.8 * t - i)), 0xbce9ff,
                         .48 - .05 * i);
    } else {
        encounterGlint(a, left + 12, 3, 0x9de9ff, .55 + .35 * cos(t * 1.4));
    }
}

static inline void encounterShoal(EncounterArt *a, int region, double t) {
    int count = region == 0 ? 3 : region == 2 ? 12 : 5;
    for (int i = 0; i < count; ++i) {
        double phase = t * 1.34 - i * .77;
        int x = (int)round(50 - 2.85 * t + (i * 17 % 47) + sin(phase));
        int y = (int)round(6 + (i * 5 % 8) + sin(phase) * 1.9);
        int flick = (int)round(sin(phase * 2));
        if (region == 0) {
            // Gold butterflyfish with a dark eye stripe and a white flank.
            for (int k = 0; k <= 6; ++k) {
                int radius = k == 0 || k == 6 ? 0 : k == 1 || k == 5 ? 1 : 2;
                for (int j = -radius; j <= radius; ++j) {
                    uint32_t color = k == 1 ? 0x284660 : k == 3 ? 0xfff5c8 :
                                     j == -2 ? 0xffcd47 : 0xff914b;
                    encounterDot(a, x + k, y + j, color, .98);
                }
            }
            for (int j = -1; j <= 1; ++j)
                encounterDot(a, x + 7, y + j + flick, 0xffd052, .89);
        } else {
            int dark = region == 8;
            double glint = .68 + .30 * cos(1.6 * phase);
            for (int j = 0; j < 5; ++j) {
                encounterDot(a, x + j, y, dark ? 0x4388d3 : 0xb8f6ff, glint);
                if (j > 0 && j < 4)
                    encounterDot(a, x + j, y + 1, dark ? 0x53f4dc : 0x448abe, .84);
            }
            encounterDot(a, x + 5, y + flick, 0x73c9f7, .76);
            if (dark) encounterGlint(a, x - 2, y, 0x43ffef, glint);
        }
    }
}

// Returns the region bit only once enough artwork is visible to identify
// the scene. During a turn the sprite mirrors, so dissolve it edge-on.
static inline int paintEncounter(uint32_t *pixels, int region, int species, double t, double front) {
    if (!pixels || region < 0 || region >= SeaStops || !(t >= 0 && t < 14)) return 0;
    double alpha = encounterFade(t / 2) * encounterFade((14 - t) / 2) *
                   encounterFade((.79 - front) / .52);
    if (alpha < .01) return 0;
    // An orca or shark's dorsal fin can fill the gap above the swimmer.
    // Place compact scenes near its tail or in front of the fin instead.
    int shift = 0;
    if (species == 1 || species >= 4) {
        if (region == 4 || region == 11) shift = -27;
        if (region == 5) shift = -36;
        if (region == 7 || region == 12 || region == 9) shift = 27;
    }
    EncounterArt art = {pixels, alpha, 0, shift};
    EncounterArt *a = &art;
    switch (region) {
    case 0: case 2: case 8:
        encounterShoal(a, region, t);
        break;
    case 1: case 5: { // Drifting coral eggs or a stream of hot, dark minerals.
        int plume = region == 5;
        for (int i = 0; i < 22; ++i) {
            double u = fmod(i * .38197 + t * (plume ? .21 : .093), 1.);
            double shimmer = sin(u * 3.14159265);
            int x = (int)round(plume ? 72 + 7 * u * sin(i * 4.) - 9 * u * u :
                                       32 + (i * 17 % 50) + 4 * sin(4 * u + i));
            int y = (int)round(16 - u * 14);
            encounterDot(a, x, y, plume ? 0xffb56d : 0xffdad4, shimmer);
            encounterDot(a, x, y + 1, plume ? 0xdf603b : 0xff7c92, shimmer * .87);
            encounterDot(a, x + 1, y + 1, plume ? 0x794f60 : 0xff879b, shimmer * .63);
            if (plume) encounterDot(a, x + 1, y + 2, 0x745f73, shimmer * .53);
        }
        break;
    }
    case 3: // Two translucent ribbons of polar light.
        for (int i = 0; i < 45; ++i) {
            double w = sin(.19 * i - t);
            int y = (int)round(7 + 1.6 * w + 1.5 * sin(.35 * i + .7 * t));
            double light = sin(i * .0714) * (.48 + .13 * w);
            for (int k = -4; k <= 3; ++k)
                encounterDot(a, 33 + i, y + k, k == 0 ? 0x9bffd7 : k < 0 ? 0x54e6d0 : 0xb498ff,
                             light * (1 - .21 * fabs((double)k)));
        }
        break;
    case 4: case 10: { // Firefly squid jet in pairs. Jellies contract and drift up.
        int jelly = region == 10;
        for (int i = 0; i < (jelly ? 3 : 2); ++i) {
            double beat = t * (jelly ? 2. : 2.6) + i * 2.;
            int x = (int)round(39 + i * 17 + (jelly ? 3 * sin(beat * .4) : 16 - 1.6 * t));
            int y = (int)round(8 + (i % 2) * 3 - .32 * t + sin(beat));
            int r = jelly ? 4 + (int)round(sin(beat)) : 3;
            for (int k = -r; k <= r; ++k) {
                int h = jelly ? (int)round(3 * sqrt(1. - k * k / (double)(r * r))) : 4 - abs(k);
                for (int j = 0; j <= h; ++j)
                    encounterDot(a, x + k, y - j, j == h ? 0xb7ffff : jelly ? 0xa984ff : 0x3265d7,
                                 j == h || !j ? .94 : .62);
            }
            for (int k = -2; k <= 2; k += 2)
                for (int j = 1; j <= 4; ++j)
                    encounterDot(a, x + k + (int)round(sin(beat - .8 * j)), y + j,
                                 jelly ? 0xebafff : 0x47faff, 1 - .15 * j);
        }
        break;
    }
    case 6: // Meteor trails, staggered so the sky stays quiet.
        for (int i = 0; i < 4; ++i) {
            double u = fmod(t * .22 + i * .25, 1.);
            int x = (int)round(43 + (i * 17 % 49) - 18 * u);
            int y = (int)round(3 + 10 * u);
            double light = sin(3.14159265 * u);
            encounterGlint(a, x, y, 0xffd589, light);
            for (int k = 1; k <= 8; ++k)
                encounterDot(a, x + k, y - k / 2, 0xb094ff, light * (.86 - .09 * k));
        }
        break;
    case 7: case 12:
        encounterWhale(a, t, region == 7);
        break;
    case 9: // A drowned colonnade seen through ripples.
        for (int i = 0; i < 3; ++i) {
            int x = 41 + 9 * i + (int)round(4 * cos(.25 * t));
            int y = 6 + (i == 1 ? -2 : 0);
            for (int k = 0; k < 9; ++k) {
                int h = k < 2 || k > 7 ? 9 : k == 2 || k == 7 ? 4 : 2;
                double light = .49 + .21 * cos(.9 * t - .38 * (x + k));
                for (int j = 0; j < h; ++j)
                    encounterDot(a, x + k, y + j, !j ? 0xffd590 : k == 1 ? 0x3a778b : 0x77d7c3,
                                 light * (1 - .065 * j));
            }
        }
        break;
    case 11: // An ammonite with curling tentacles.
        for (int i = 0; i < 2; ++i) {
            double beat = t * 1.7 - i;
            int x = (int)round(53 + i * 18 - 1.3 * t + sin(beat));
            int y = (int)round(7 + 4 * i + sin(beat * .65));
            for (int k = 0; k < 47; ++k) {
                double u = k * .27;
                int dx = (int)round(.338 * u * cos(u));
                int dy = (int)round(.338 * u * sin(u));
                encounterDot(a, x + dx, y + dy, 0xffdda2, .90);
                encounterDot(a, x + dx, y + dy + 1, 0xc47642, .82);
            }
            for (int j = 0; j < 6; ++j)
                encounterDot(a, x - 2 - j, y + 3 + (int)round(sin(beat - .8 * j)), 0xfca56f, .9);
        }
        break;
    }
    return alpha > .72 && a->painted >= 8 ? 1 << region : 0;
}
