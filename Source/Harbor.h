#pragma once
#include <stdint.h>
#include <math.h>

#include "Voyage.h"
// Stable storage indices. Append only. Equipped slots store item ID + 1.
enum {
    SeaOwned,
    SeaPolished,
    SeaHat,
    SeaSkin,
    SeaWake,
    SeaPet,
    SeaWater,
    SeaMove,
    SeaBite,
    SeaBoost,
    SeaSupper,
    SeaQuest,
    SeaVoyage,
    SeaReturn,
    SeaBonus,
    SeaTreat,
    SeaOriginalFields,
    SeaDiveGear = SeaOriginalFields, SeaPairGear,
    SeaDiveBest, SeaPairBest, SeaDiveDay, SeaPairDay,
    SeaFields
};
enum {
    SeaPearlRate = 20000,
    SeaSnack = 30,
    SeaSnackXP = 80,
    SeaCatchXP = 25,
    SeaPlayXP = 15,
    SeaFocusXP = 40
};
static inline int seaXP(uint64_t n) { return n ? 50 + (int)fmin(850, floor(sqrt(n / 4.0))) : 0; }
static inline int seaNext(uint64_t n) {
    int xp = seaXP(n);
    if (!xp) return 1;
    return xp == 900 ? 0 : 4 * (xp - 49) * (xp - 49) - (int)n;
}
// Preserve the old fractional progress without multiplying the whole token balance.
static inline int64_t seaEarned(int64_t tokens, int64_t prior) {
    int64_t fresh = tokens - prior;
    return prior / 1000 + fresh / SeaPearlRate +
           (fresh % SeaPearlRate + (prior % 1000) * 20) / SeaPearlRate;
}
static inline int seaProgress(int64_t tokens, int64_t prior) {
    return (int)(((tokens - prior) % SeaPearlRate + (prior % 1000) * 20) % SeaPearlRate);
}
static inline int seaClassic(int id) {
    static const int prices[] = {30, 45, 70, 100, 60, 50, 95, 150, 65, 85, SeaSnack};
    return id >= 0 && id <= 10 ? prices[id] : 0;
}
static inline const char *seaCategory(int page, int ko) {
    static const char *names[][2] = {{"Today", "오늘의 상점"},          {"Headwear", "특별 모자"},
                                     {"Markings", "특수 무늬"},         {"Trails & koi", "물결과 잉어"},
                                     {"Life & seasons", "동료와 계절"}, {"Food & boosts", "먹이와 성장"},
                                     {"Care & moves", "돌봄과 묘기"},   {"Expeditions", "탐험과 보상"},{"Play gear","놀이 장비"}};
    return names[page][ko];
}
typedef struct {
    const char *en, *ko, *info, *hint;
    int slot, price;
} SeaProduct;
static inline SeaProduct seaProduct(int i) {
    static const SeaProduct catalog[] = {
        {"Pirate hat", "해적모", "Skull and gold trim", "황금 테두리와 해골 문장", SeaHat, 220},
        {"Headphones", "헤드셋", "Neon ear pads", "네온빛 이어 패드", SeaHat, 260},
        {"Space helmet", "우주 헬멧", "Glass dome with a radio antenna", "안테나가 달린 유리 돔", SeaHat,
         420},
        {"Tide crown", "파도 왕관", "Three sapphire tips", "사파이어로 장식한 세 갈래 왕관", SeaHat, 500},
        {"Deep glow", "심해 발광", "Cyan spots on a deep blue coat", "짙은 푸른빛 위에 발광 무늬",
         SeaSkin, 190},
        {"Polar lights", "극광", "Violet and jade ribbons", "보라와 비취색이 흐르는 무늬", SeaSkin, 250},
        {"Star atlas", "별자리", "Stars across a navy back", "남색 등 위에 수놓은 별자리", SeaSkin, 320},
        {"Sun gold", "황금 고래", "Gold scales and a pale belly", "황금빛 등과 밝은 배", SeaSkin, 480},
        {"Stardust", "별가루", "Tiny sparks follow the tail", "꼬리 끝에 남는 작은 별빛", SeaWake, 110},
        {"Cherry petals", "벚꽃", "Petals drift in the wake", "꼬리 물결에 흩날리는 꽃잎", SeaWake, 125},
        {"Rainbow", "무지개", "A ribbon of seven colors", "일곱 빛깔로 이어지는 물결", SeaWake, 165},
        {"Moon koi", "달빛 잉어", "A spotted fish swims alongside", "점박이 잉어가 곁에서 헤엄쳐요",
         SeaPet, 140},
        {"Bell jelly", "종해파리", "A jelly pulses beside the pod", "작은 해파리가 곁에서 춤춰요", SeaPet,
         185},
        {"Blue calf", "꼬마 흰긴수염", "A calf follows your swimmer", "아기 고래가 헤엄치며 따라와요",
         SeaPet, 340},
        {"Silver current", "은빛 해류", "Ripples beneath the swimmer", "고래 아래로 흐르는 은빛 물살",
         SeaWater, 155},
        {"Four seasons", "사계절", "Changes with the calendar", "계절에 따라 바뀌는 주변 생물", SeaWater,
         280},
        {"Golden shrimp", "황금 새우", "+100 XP · One premium feed daily",
         "+100 XP · 고급 먹이 하루 한 번", 0, 38},
        {"Giant squid", "대왕 오징어", "+180 XP · One premium feed daily",
         "+180 XP · 고급 먹이 하루 한 번", 0, 68},
        {"Plankton feast", "플랑크톤 만찬", "+130 XP · One premium feed daily",
         "+130 XP · 고급 먹이 하루 한 번", 0, 49},
        {"Catch booster", "포획 부스터", "+25 XP on the next 5 auto catches",
         "다음 자동 포획 5회에 각각 +25 XP", 0, 45},
        {"Bond treat", "친밀도 간식", "+5 bond · Up to 100%", "친밀도 +5% · 최대 100%", 0, 35},
        {"Daily special", "오늘의 특식", "+60 XP · Once a day", "+60 XP · 하루 한 번", 0, 18},
        {"Halo spin", "후광 회전", "Orbiting stars during signature moves",
         "고유 동작에 맞춰 별이 회전해요", SeaMove, 230},
        {"Bubble snap", "거품 사냥", "A bubble vortex when feeding", "먹이를 먹을 때 소용돌이가 생겨요",
         SeaBite, 175},
        {"Send a scout", "동료 파견", "First friend · 2h · 120 XP + rare pet",
         "첫 동료 · 2시간 후 120 XP와 희귀 동료", 0, 40},
        {"Daily goal", "오늘의 목표", "Play twice + focus once · 15 pearls + 40 XP",
         "놀이 2번과 집중 1번 · 진주 15개와 40 XP", 0, 0},
        {"Comet merchant", "혜성 상인", "Exclusive comet trail · Every third day",
         "사흘마다 열리는 한정 혜성 물결", SeaWake, 390},
        {"Star ray", "별빛 가오리", "Return from a voyage to unlock",
         "첫 파견 보상으로 얻는 특별한 가오리", SeaPet, 0},
        {"Reef shield","산호 방패","Dive · Survive one more urchin","잠수 · 성게를 한 번 더 견뎌요",SeaDiveGear,90},
        {"Pearl magnet","진주 자석","Dive · Collect nearby pearls on safe moves","잠수 · 안전한 칸에서 옆 진주도 모아요",SeaDiveGear,150},
        {"Tide clock","파도 시계","Pairs · Two extra guesses","짝맞추기 · 기회 2번 추가",SeaPairGear,80},
        {"Shell echo","조개 메아리","Pairs · Start with one pair solved","짝맞추기 · 한 쌍을 맞춘 채 시작해요",SeaPairGear,160}};

    return catalog[i];
}
static inline int seaDeal(int day, int n) {
    uint32_t v = (uint32_t)day * 2654435761u;
    return ((v >> 20) + n * ((v >> 12) | 1u)) % 16;
}
static inline int seaItem(int day, int page, int row) {
    return page ? (page - 1) * 4 + row : (row == 3 ? 26 : seaDeal(day, row));
}
static inline int seaSale(int day, int i) {
    return i == seaDeal(day, 0) || i == seaDeal(day, 1) || i == seaDeal(day, 2);
}
static inline int seaPrice(int day, int i) { return seaProduct(i).price * (seaSale(day, i) ? 3 : 4) / 4; }
static inline int seaOwned(const int64_t *s, int i) { return (s[SeaOwned] >> i) & 1; }
static inline int seaPolished(const int64_t *s, int i) { return (s[SeaPolished] >> i) & 1; }
static inline int seaUpgrade(int i) { return 60 + seaProduct(i).price / 2; }
static inline int seaEquipped(const int64_t *s, int i) {
    int slot = seaProduct(i).slot;
    return slot && s[slot] == i + 1;
}
typedef struct {
    int64_t now, balance;
    int day, plays, focus, bond, friends, maxLevel;
} SeaContext;
enum {
    SeaBuy,
    SeaEquip,
    SeaRemove,
    SeaUse,
    SeaStart,
    SeaClaim,
    SeaLocked,
    SeaDone,
    SeaAway,
    SeaNeedFriend,
    SeaNeedGoal,
    SeaMax,
    SeaClosed,
    SeaActive
};
static inline int seaAction(const int64_t *s, SeaContext c, int i) {
    if (i < 0 || i >= 32) return SeaLocked;
    if (seaOwned(s, i)) return seaEquipped(s, i) ? SeaRemove : SeaEquip;
    if (i == 27) return SeaLocked;
    if (i == 26 && c.day % 3) return SeaClosed;
    if (i == 24) {
        if (s[SeaReturn]) return c.now >= s[SeaReturn] ? SeaClaim : SeaAway;
        if (!c.friends) return SeaNeedFriend;
        if (s[SeaVoyage] >= c.day) return SeaDone;
        return SeaStart;
    }
    if (i == 25) {
        if (s[SeaQuest] >= c.day) return SeaDone;
        return c.plays >= 2 && c.focus >= 1 ? SeaClaim : SeaNeedGoal;
    }
    if (i == 19 && s[SeaBoost]) return SeaActive;
    if ((i >= 16 && i <= 18 && s[SeaTreat] >= c.day) || (i == 21 && s[SeaSupper] >= c.day))
        return SeaDone;
    if ((i == 20 && c.bond >= 100) || (c.maxLevel && ((i >= 16 && i <= 19) || i == 21))) return SeaMax;
    return seaProduct(i).slot ? SeaBuy : SeaUse;
}
static inline const char *seaVerb(int a, int ko) {
    static const char *words[][2] = {{"Buy & equip", "구매 후 장착"},
                                     {"Equip", "장착"},
                                     {"Remove", "해제"},
                                     {"Use", "사용"},
                                     {"Send", "파견"},
                                     {"Claim", "받기"},
                                     {"Locked", "잠김"},
                                     {"Done today", "오늘 완료"},
                                     {"At sea", "탐험 중"},
                                     {"Need a friend", "동료 필요"},
                                     {"In progress", "진행 중"},
                                     {"Max", "최대"},
                                     {"Closed", "휴무"},
                                     {"Active", "사용 중"}};
    return words[a][ko];
}
typedef struct {
    int ok, cost, xp, bond;
} SeaReceipt;
static inline SeaReceipt seaOrder(int64_t *s, SeaContext c, int i, int upgrade) {
    SeaReceipt r = {0, 0, 0, 0};
    int a = seaAction(s, c, i);
    if (a >= SeaLocked) return r;
    if (upgrade && (!seaOwned(s, i) || seaPolished(s, i))) return r;
    r.cost =
        upgrade ? seaUpgrade(i) : (a == SeaBuy || a == SeaUse || a == SeaStart ? seaPrice(c.day, i) : 0);
    if (c.balance < r.cost) return r;
    r.ok = 1;
    if (upgrade)
        s[SeaPolished] |= 1LL << i;
    else if (seaProduct(i).slot) {
        s[SeaOwned] |= 1LL << i;
        s[seaProduct(i).slot] = a == SeaRemove ? 0 : i + 1;
    } else if (i == 24) {
        if (a == SeaStart) {
            s[SeaVoyage] = c.day;
            s[SeaReturn] = c.now + 7200;
        } else {
            s[SeaReturn] = 0;
            s[SeaOwned] |= 1LL << 27;
            r.xp = 120;
        }
    } else if (i == 25) {
        s[SeaQuest] = c.day;
        s[SeaBonus] += 15;
        r.xp = 40;
    } else if (i == 19)
        s[SeaBoost] = 5;
    else if (i == 20)
        r.bond = 5;
    else if (i == 21) {
        s[SeaSupper] = c.day;
        r.xp = 60;
    } else {
        s[SeaTreat] = c.day;
        r.xp = i == 16 ? 100 : i == 17 ? 180 : 130;
    }
    return r;
}
