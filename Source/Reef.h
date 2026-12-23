#pragma once
#include "Harbor.h"
#include <string.h>

// One round belongs to the open panel. No timer, global pointer hook or background polling.
typedef struct {
    uint32_t seed;
    int mode, gear, upgraded, step, lane, lives, score, streak, gain;
    int first, second, matched, tries, pairs;
    int ended, won, booked, prize, record;
    unsigned char board[60];
} ReefRound;
static inline uint32_t reefRandom(ReefRound *g) {
    uint32_t x = g->seed;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    return g->seed = x;
}
static inline const char *reefUpgrade(int id, int ko) {
    static const char *text[][2] = {{"+1 extra shield", "방패 1개 더 추가"},
                                    {"Reach two lanes away", "자석 범위 2칸으로 확대"},
                                    {"+2 more guesses", "기회 2번 더 추가"},
                                    {"Start with two pairs", "두 쌍을 맞춘 채 시작"}};
    return text[id - 28][ko];
}
static inline ReefRound reefBegin(int mode, uint32_t seed, const int64_t *s) {
    ReefRound g;
    memset(&g, 0, sizeof(g));
    g.mode = mode;
    g.seed = seed ? seed : 17;
    g.first = g.second = -1;
    g.gear = (int)s[mode == 1 ? SeaDiveGear : SeaPairGear] - 1;
    if (g.gear >= 28 && g.gear < 32)
        g.upgraded = seaPolished(s, g.gear);
    else
        g.gear = -1;
    if (mode == 1) {
        g.lane = 2;
        g.lives = 2 + (g.gear == 28 ? 1 + g.upgraded : 0);
        // At least one pearl and at most two separated hazards per row.
        for (int y = 0; y < 12; y++) {
            unsigned char *row = g.board + 5 * y;
            int a = reefRandom(&g) % 5;
            row[a] = 3;
            if (y >= 4) row[(a + 2) % 5] = 3;
            int b = (a + 1 + 2 * (reefRandom(&g) % 2)) % 5;
            row[b] = y % 3 == 2 ? 2 : 1;
            row[(a + 4) % 5] = 1;
        }
    } else {
        g.tries = 12 + (g.gear == 30 ? 2 + 2 * g.upgraded : 0);
        for (int i = 0; i < 12; i++) {
            int j = reefRandom(&g) % (i + 1);
            g.board[i] = g.board[j];
            g.board[j] = 1 + i / 2;
        }
        if (g.gear == 31) {
            g.pairs = 1 + g.upgraded;
            for (int i = 0; i < 12; i++)
                if (g.board[i] <= g.pairs) g.matched |= 1 << i;
        }
    }
    return g;
}
static inline int reefTile(const ReefRound *g, int i) {
    if (i < 0) return 0;
    if (g->mode == 1) return i < 15 && g->step * 5 + i < 60 ? g->board[g->step * 5 + i] : 0;
    if (i >= 12) return 0;
    return g->ended || i == g->first || i == g->second || (g->matched & (1 << i)) ? g->board[i] : 7;
}
static inline int reefCan(const ReefRound *g, int i) {
    if (g->ended || i < 0) return 0;
    if (g->mode == 1) return i < 5 && i >= g->lane - 1 && i <= g->lane + 1;
    return g->mode == 2 && i < 12 && !(g->matched & (1 << i)) && (g->second >= 0 || g->first != i);
}
static inline int reefTurn(ReefRound *g, int i) {
    if (!reefCan(g, i)) return 0;
    g->gain = 0;
    if (g->mode == 1) {
        int v = reefTile(g, i);
        g->lane = i;
        if (v == 3) g->lives--;
        if (v == 1 || v == 2) {
            g->streak++;
            g->gain = (v == 2 ? 3 : 1) + (g->streak >= 3 ? 1 : 0);
        } else
            g->streak = 0;
        if (v != 3 && g->gear == 29)
            for (int j = 0; j < 5; j++) {
                int other = reefTile(g, j);
                if (j != i && j >= i - 1 - g->upgraded && j <= i + 1 + g->upgraded &&
                    (other == 1 || other == 2))
                    g->gain += other == 2 ? 3 : 1;
            }
        g->step++;
        g->ended = !g->lives || g->step == 12;
        g->won = g->lives && g->step == 12;
    } else {
        if (g->second >= 0) g->first = g->second = -1;
        if (g->first < 0) {
            g->first = i;
            return 1;
        }
        g->second = i;
        g->tries--;
        if (g->board[i] == g->board[g->first]) {
            g->matched |= (1 << i) | (1 << g->first);
            g->pairs++;
            g->gain = 10 + 2 * g->streak++;
            g->first = g->second = -1;
        } else
            g->streak = 0;
        g->won = g->pairs == 6;
        g->ended = g->won || !g->tries;
        if (g->won) g->gain += g->tries * 3;
    }
    g->score += g->gain;
    return 1;
}
static inline int reefFinish(ReefRound *g, int64_t *s, int day) {
    if (!g->ended || g->booked) return 0;
    g->booked = 1;
    int best = g->mode == 1 ? SeaDiveBest : SeaPairBest, stamp = g->mode == 1 ? SeaDiveDay : SeaPairDay;
    if (g->score > s[best]) {
        s[best] = g->score;
        g->record = 1;
    }
    if (g->won && day > s[stamp]) {
        s[stamp] = day;
        g->prize = 6;
        s[SeaBonus] += 6;
    }
    return 1;
}
// Same 12px artwork for both native panels. Different silhouettes keep color optional.
static inline void reefSprite(uint32_t *out, int id) {
    static const char *rows[][12] = {
        {"", "", "", "", "", ".....aa.....", ".....aa....."},
        {"", "....bbbb....", "...bwwaab...", "..bwwaaaab..", "..bwaaaaab..", "..baaaaaab..",
         "..baaaaacb..", "..baaaaccb..", "...bccccb...", "....bbbb...."},
        {".....aa.....", ".....aa.....", "....awwa....", "....abba....", "...awbbwa...", "aaaabbbbaaaa",
         ".aabbbbbbaa.", "...abbbba...", "...abaaba...", "..aba..aba..", "..aa....aa.."},
        {".....b......", ".b...b...b..", "..bbbabbb...", "...baaab....", "..baaaaab...", "bbbaaaaabbb.",
         "..bawawab...", "...baaab....", "..bbbabbb...", ".b...b...b..", ".....b......"},
        {"", "", "...bbbbb....", "..baaaaab..a", ".bwwaaaaaba.", "bawaaaaaaab.", "babcaaaaaaba",
         ".baaaaaaaba.", "..bwwwwwb..a", "...bbbbb...."},
        {".....bb.....", "....baab....", "...bawaab...", "..bawaaaab..", "..baaaaaab..", "..baaaaaab..",
         "..bwwwwwwb..", "...babab....", "..a.a.a.a...", "...a...a...."},
        {"", "....b..b....", "...ba..ab...", "..baa..aab..", "..baabbaab..", "...baaaab...",
         "..baawaaab..", "..baaaaaab..", "...baaaab...", "....bbbb...."},
        {"", "....aaaa....", "..aabbaabba.", ".ababbabbaba", ".ababbabbaba", ".ababbabbaba",
         "..ababbaba..", "...aabbaa...", "....abba....", "....aaaa...."},
        {".....aa.....", "...aawwaa...", ".aawwwwwwaa.", ".awaaaaaawa.", ".awaaaaaawa.", ".awaaaaaawa.",
         "..awaaaawa..", "..awaaaawa..", "...awaawa...", "....awwa....", ".....aa....."},
        {"", ".www....www.", ".www....www.", ".aaa....aaa.", ".aaa....aaa.", ".aaa....aaa.",
         ".aaa....aaa.", ".aaaa..aaaa.", "..aaaaaaaa..", "...aaaaaa..."},
        {"", "....bbbb....", "..bbwwwwbb..", ".bwwwaawwwb.", ".bwwwaawwwb.", ".bwwwaawwwb.",
         ".bwwwaaaawb.", ".bwwwwwwwwb.", "..bbwwwwbb..", "....bbbb...."},
        {"", "", "......aa....", "...a...aa...", "....aa...a..", ".aa..aa..a..", ".aa..aa..a..",
         "....aa...a..", "...a...aa...", "......aa...."}};
    static const uint32_t colors[] = {0x346082, 0xaef5ff, 0xffcf51, 0xf65678, 0xff9355, 0xcb96ff,
                                      0x69e5b2, 0x64b2d8, 0x68edcb, 0xff616e, 0xffcc61, 0x89a4ff};
    if (id < 0 || id > 11) id = 0;
    memset(out, 0, 144 * sizeof(*out));
    for (int y = 0; y < 12; y++) {
        const char *row = rows[id][y];
        if (!row) continue;
        for (int x = 0; x < 12 && row[x]; x++) {
            char ch = row[x];
            if (ch == '.') continue;
            out[12 * y + x] = 0xff000000u | (ch == 'w'   ? 0xffffff
                                             : ch == 'a' ? colors[id]
                                             : ch == 'c' ? 0x538abe
                                             : id == 3   ? 0x932f5b
                                                         : 0x16436a);
        }
    }
}

// A pass needs an entry and an exit on opposite sides. Test the whole stroke,
// including low frame rates where both samples can be outside the ring.
typedef struct {
    double x, y, entryX, entryY, closest;
    int armed, inside, combo, cleared;
} BubbleGate;
static inline int bubblePass(BubbleGate *g, double x, double y) {
    double d = hypot(x, y);
    if (!g->armed) {
        if (d > 34) {
            g->x = x;
            g->y = y;
            g->armed = 1;
        }
        return 0;
    }
    double dx = x - g->x, dy = y - g->y;
    double t = fmax(0, fmin(1, -(dx * g->x + dy * g->y) / fmax(.0001, dx * dx + dy * dy)));
    double nearPoint = hypot(g->x + dx * t, g->y + dy * t);
    if (!g->inside && nearPoint <= 29) {
        g->inside = 1;
        g->entryX = g->x;
        g->entryY = g->y;
        g->closest = nearPoint;
    }
    g->x = x;
    g->y = y;
    if (!g->inside) return 0;
    g->closest = fmin(g->closest, nearPoint);
    if (d < 33) return 0;
    g->inside = 0;
    if (g->entryX * x + g->entryY * y >= 0) {
        g->combo = 0;
        return 0;
    }
    g->cleared++;
    g->combo = g->closest <= 12 ? g->combo + 1 : 0;
    g->armed = 0;
    return 1 + (g->combo > 3 ? 3 : g->combo);
}
static inline void bubbleArt(uint32_t *pixels, int phase, int gold) {
    for (int y = -40; y < 40; y++)
        for (int x = -40; x < 40; x++) {
            int r = x * x + y * y;
            uint32_t c = 0;
            if (r >= 27 * 27 && r < 34 * 34) {
                c = r < 28 * 28 || r >= 33 * 33 ? 0xff135679 : gold ? 0xffffc745 : 0xff54e5ee;
                if ((x + y < -30 || x + y > 34) && r > 28 * 28 && r < 32 * 32) c = 0xffffffff;
            }
            if (r >= 10 * 10 && r <= 12 * 12) c = 0xffffdf78;
            if (r < 7) c = 0xffffffff;
            pixels[(y + 40) * 80 + x + 40] = c;
        }
    for (int i = 0; i < 6; i++) {
        double a = (i * 8 + phase) * .130899694;
        int k = (40 + (int)(36 * sin(a))) * 80 + 40 + (int)(36 * cos(a));
        pixels[k] = pixels[k - 1] = pixels[k + 1] = pixels[k - 80] = pixels[k + 80] = 0xffffffff;
    }
}
