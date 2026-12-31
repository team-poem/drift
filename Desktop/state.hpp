#pragma once
#include "drift.hpp"
#include "usage.hpp"
#include "../Source/MarketArt.h"
#include "../Source/Reef.h"
#include <ctime>
#include <algorithm>
#include <cmath>
#include <numeric>
#include <map>

namespace drift {
inline constexpr int companionID[] = {3, 1, 2, 0, 5, 4, 6};

inline constexpr int milestones[] = {1, 5, 20, 50, 75, 100};
inline constexpr int growthWidths[] = {68, 88, 112, 140, 150, 168};
inline constexpr int dropInterval[] = {0, 1000, 5000, 20000};
inline constexpr Color mixColors[] = {0xef956d, 0x67c8ff, 0xbb98ff, 0xbac9d9,
                                      0xffe5ac, 0x69ddac, 0xff93b6};
constexpr int threshold(int lv) {
    int n = std::clamp(lv, 1, 100) - 1;
    return 24 * n + 12 * n * n / 5;
}
constexpr std::uint64_t maxCount = 1000000000000000ULL;
struct Profile {
    int xp = 0, hat = 0, dye = 0;
    std::string name = "Mochi";
    int species = 0, born = 0, form = 0, route = 0, bond = 0;
    std::uint32_t seed = 0;
    std::uint64_t totalTokens = 0;
    int firstEvolutionDay = 0, maxLevelDay = 0;
    struct Visit { int lastDay = 0, count = 0; };
    std::map<int, Visit> visits;
    int ageInDays(int day) const { return born ? std::max(1, day - born + 1) : 1; }
    int level() const {
        int l = 1;
        while (l < 100 && xp >= threshold(l + 1))
            ++l;
        return l;
    }
    int stage() const { return form; }
    SeaMarkProgress markingProgress() const { return seaMarkProgress(xp - threshold(100)); }
    int nextStage() const { return std::min(form + 1, 5); }
    bool pending() const { return form < 5 && xp >= threshold(milestones[form + 1]); }
};
struct Day {
    int date = 0, plays = 0, sessions = 0, catches = 0, snacks = 0, badges = 0, xp = 0;
    bool huntWon = false;
    Tokens counts;
    std::uint64_t fresh() const {
        return std::accumulate(counts.fresh.begin(), counts.fresh.end(), std::uint64_t(0));
    }
    int legacyPlay = 0, legacyFocus = 0, legacyCatch = 0, legacySnacks = 0, tokenOffset = 0;
    int boosted = 0, marketXP = 0;
    int tokenXP() const { return std::min(900, seaXP(fresh()) - tokenOffset); }
    int untilXP() const { return seaNext(fresh()); }
    int catchXP() const {
        return 24 * std::min(catches, 5) + catches - legacyCatch * 13 + boosted * 25;
    }
    int nextCatchXP() const { return catches < 5 ? SeaCatchXP : 1; }
    int playXP() const { return plays * SeaPlayXP - legacyPlay * 10; }
    int focusXP() const { return sessions * SeaFocusXP - legacyFocus * 20; }
    int shopXP() const { return snacks * SeaSnackXP - legacySnacks * 65 + marketXP; }
    int activityXP() const {
        return tokenXP() + catchXP() + playXP() + focusXP() + shopXP() + (huntWon ? 15 : 0);
    }
    void migrate() {
        legacyPlay = plays;
        legacyFocus = sessions;
        legacyCatch = std::min(5, catches);
        legacySnacks = snacks;
        if (fresh())
            tokenOffset =
                seaXP(fresh()) - 50 - std::min(320, int(std::round(std::sqrt(fresh() / 10.0))));
    }
};
struct State {
    std::vector<Profile> pod{Profile{}};
    int index = 0, partner = -1, workDays = 0, focusCount = 0, achievements = 0;
    int sightings = 0; // Saved map regions, shared by the pod.
    int kind = 0, region = 0, owned = 0, dismissed = 127, pace = 1, size = 1, drop = 2;
    int growthMode = 0, skin = 0, opacity = 3, lane = 0, nearby = 2, typing = 1, afterCross = 0;
    int syncMask = 0;
    bool sharedIcon = false, monitorPaused = false;
    std::string gitFolder;
    bool monitoring() const { return grow || monitorPaused; }
    int reading = 6, counter = 5, corner = 0;
    int lastSlalom = 0, bestSlalom = 0;
    int lastHunt = 0, bestHunt = 0, lastHearts = 0, bestHearts = 0;
    bool ko = false, grow = false, click = true, automatic = true, react = true, light = false,
         freeSwim = true, eco = false, ambientPlay = false, barLevel = true, showXP = true,
         animateIcon = true;
    bool autoEvolve = true, tint = true, quietEvolution = false, showTotals = false, showMix = false;
    bool levelUp = false, evolved = false; // Consumed by the animation loop, never persisted.
    std::vector<int> pins;
    unsigned sources = 0;
    std::uint64_t distance = 0, spent = 0;
    Day today;
    std::map<int, Day> recent; // Other local calendar days, keyed by ordinal.
    std::map<std::string, int> shifts, scales;
    Profile &active() { return pod[index]; }
    const Profile &active() const { return pod[index]; }
    std::uint64_t priorTokens = 0;
    std::array<int64_t, SeaFields> harbor{};
    std::uint64_t pearls() const {
        auto gross = std::uint64_t(seaEarned(distance, priorTokens) + harbor[SeaBonus]);
        return gross - std::min(gross, spent);
    }
    SeaContext context() const {
        return {std::time(nullptr), int64_t(pearls()), today.date, today.plays,
                today.sessions,     active().bond,     friends(),  active().level() == 100};
    }
    bool order(int id, bool upgrade = false);
    int nextCatchXP() const { return today.nextCatchXP() + (harbor[SeaBoost] ? 25 : 0); }
    bool marketReady() const {
        auto c = context();
        return seaAction(harbor.data(), c, 24) == SeaClaim ||
               seaAction(harbor.data(), c, 25) == SeaClaim;
    }
    int bestLevel() const;
    int unlocked() const;
    int friends() const;
    void midnight();
    void rollDay(int ordinal);
    Counts mix() const;
    Color accent() const;
    void begin();
    int displayStage() const { return !grow ? 2 : growthMode == 3 ? 0 : active().stage(); }
    double widthForMode(int mode) const;
    double width() const { return widthForMode(growthMode); }
    bool canAdopt() const { return grow && bestLevel() >= 50; }
    void setSpecies(int species);
    bool select(int i);
    bool adopt(const std::string &name, int species);
    bool rename(const std::string &name);
    int visitDays(int slot) const;
    bool rememberSwim(int mask);
    void advance();
    bool evolve(int stage, int route);
    int earn(int xp);
    int play();
    int focus();
    int completeHunt(int score);
    int catchFood();
    int consume(Tokens t);
    bool equip(int item);
    bool load(const fs::path &folder); // false preserves invalid or newer state
    bool save(const fs::path &folder);

  private:
    // Only populated between a successful v1 load and the first successful v2 save.
    std::string originalV1;
};
} // namespace drift
