#pragma once
#include <math.h>
#include <stdint.h>

// Saved destinations are positions in this table. Only append new seas.
// The second chart changes how the swimmer moves without adding more companions.
typedef struct {
    int km, level;
    uint32_t water;
    const char *name, *koName, *food, *koFood, *stroke, *koStroke;
} SeaStop;
enum { SeaStops = 13, SeaCoast = 7 };
static inline SeaStop seaStop(int i) {
    static const SeaStop stops[SeaStops] = {
        {0, 1, 0x127876, "Shallow Waters", "얕은 바다", "Shrimp", "새우", "", ""},
        {30, 4, 0x903e61, "Coral Reef", "산호초", "Seaweed", "해초", "", ""},
        {120, 8, 0x1669a6, "Open Ocean", "대양", "Silver sardine", "은빛 정어리", "", ""},
        {360, 14, 0x377690, "Frozen Sea", "얼어붙은 바다", "Krill", "크릴", "", ""},
        {800, 21, 0x332777, "Midnight Zone", "심해", "Glowing squid", "빛오징어", "", ""},
        {1500, 30, 0x864434, "Hydrothermal Vents", "열수 분출구", "Red crab", "붉은 게", "", ""},
        {2500, 40, 0x703e9a, "Astral Ocean", "별빛 바다", "Star candy", "별사탕", "", ""},
        {4000, 50, 0x5f7183, "Whale Graveyard", "고대 고래의 무덤", "Bone worm", "뼈벌레", "Slow strokes", "느린 꼬리질"},
        {6000, 60, 0x114b99, "Blue Trench", "푸른 해구", "Lanternfish", "샛비늘치", "Quick strokes", "빠른 꼬리질"},
        {9000, 70, 0x167577, "Sunken City", "침몰한 도시", "Golden clam", "황금 조개", "Double beat", "두 번 젓기"},
        {13000, 80, 0x1d466a, "Luminous Deep", "생물 발광 심해", "Comb jelly", "빗해파리", "Soft pulses", "잔잔한 박동"},
        {18000, 90, 0x874650, "Primeval Sea", "태초의 바다", "Trilobite", "삼엽충", "Strong pulses", "힘찬 박동"},
        {25000, 100, 0x36668a, "Whale Sanctuary", "고래의 성역", "Moon pearl", "달빛 진주", "Long glides", "긴 활공"}
    };
    return stops[i >= 0 && i < SeaStops ? i : 0];
}

// Modulate phase velocity, never the absolute phase or the route.
static inline double seaCurrent(int region, double age) {
    switch (region) {
        case 7: return .91 + .04 * sin(.6 * age);
        case 8: return 1.09 + .04 * sin(1.2 * age);
        case 9: return 1 + .06 * sin(1.4 * age) + .07 * sin(2.8 * age);
        case 10: return 1 + .08 * sin(.8 * age);
        case 11: return 1 + .14 * sin(1.65 * age);
        case 12: {
            double rise = .5 + .5 * sin(.72 * age);
            return .86 + .28 * rise * rise * rise;
        }
        default: return 1;
    }
}

// Thirteen-pixel silhouettes shared by falling food, the menu and hand feeding.
// Empty pixels are transparent. Each row runs from the top of the sprite down.
static inline uint32_t seaMorsel(int region, int x, int y) {
    static const char *const art[][13] = {
        {"...w..w......", "....xx..w....", "..w.oxo.x....", "...oxxxo.....", ".....uxx.....",
         ".....ou......", "....owu......", "...ouu.......", "...owu.......", "....uou......",
         "....wuowu....", ".....wuouw...", "........u...."},
        {".............", ".....ooo.....", "....oxxxo....", "...uuxxxuu..o", "..uwouuuuuxuo",
         ".ow.oxxoxxoux", "ouuuuxxoxxuxx", ".uxxxxxxxxuoo", "...oxoxou..uo", "....uuu.....o",
         ".....ou......", ".............", "............."},
        {".............", "....ooooo....", "..oowwowwoo..", ".owoxowoxowo.", "owoxoxoxoxowo",
         "ooxoxxoxxoxoo", "uxoxxxoxxxoxu", ".uxoxxoxxoxu.", "..uxoxoxoxu..", "...uxoooxu...",
         "...uxxxxxu...", "...uuuuuuu...", "............."},
        {".....wow.....", "...oowxwoo...", "..owxxoxxwo..", ".owxoxuxoxwo.", ".oxuoxuxouxo.",
         ".wxuxxuxxuxw.", ".oxuoxuxouxo.", ".owxoxuxoxwo.", "..owxouoxwo..", "...oowxwoo...",
         ".....xox.....", "....x...x....", "...o.....o..."},
        {".....uuu.....", "...uooooou...", "..uowwowwou..", ".uoxxoooxxou.", ".ux.xoxo.xxu.",
         "uxxuxoooxuxxu", "uouuuxoxuuuou", "uoxuuooouuxou", ".uxxuooouxxu.", "..uxuxoxuxu..",
         "...uxoooxu...", "....uxxxu....", ".....uuu....."},
        {"......w......", ".....ow......", "....ow....w..", "...ow...ww...", "..ow..oooo...",
         ".ow..owwwxo..", ".ow..wwoxxu..", ".ox..wooxxu..", "..ox..oxxu..w", "..oox..uu..o.",
         "...ooxxxxxo..", ".....oooo....", "............."}
    };
    static const uint32_t inks[][3] = {
        {0x985451, 0xff6d62, 0xffdcaf}, {0x2c51b0, 0x33bfe9, 0x9effec},
        {0xb86135, 0xffac38, 0xffdd79}, {0x844dc5, 0xff8ce0, 0x79fff4},
        {0x98454b, 0xdf7535, 0xffcd70}, {0x636ac8, 0xa89dff, 0x99f4ff}
    };
    if (region < SeaCoast || region >= SeaStops || x < 0 || y < 0 || x >= 13 || y >= 13) return 0;
    int i = region - SeaCoast;
    switch (art[i][y][x]) {
        case 'u': return inks[i][0];
        case 'x': return inks[i][1];
        case 'o': return inks[i][2];
        case 'w': return 0xffffee;
        default: return 0;
    }
}
