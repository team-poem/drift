#pragma once
#include "drift.hpp"
#include "usage.hpp"
#include <algorithm>
#include <cmath>
#include <numeric>
#include <map>

namespace drift {
inline constexpr int km[] = {0, 30, 120, 360, 800, 1500, 2500};
inline constexpr int required[] = {1, 4, 8, 14, 21, 30, 40};
inline constexpr int companionID[] = {3, 1, 2, 0, 5, 4, 6};
inline constexpr int price[] = {3, 5, 8, 12, 7, 6, 10, 12, 7, 9};
inline constexpr int milestones[] = {1, 5, 20, 50, 75, 100};
inline constexpr int dropInterval[] = {0, 1000, 5000, 20000};
constexpr int threshold(int lv) {
    int n = lv - 1;
    return 24 * n + 12 * n * n / 5;
}
constexpr std::uint64_t maxCount = 1000000000000000ULL;
struct Profile {
    int xp = 0, hat = 0, dye = 0;
    int level() const {
        int l = 1;
        while (l < 100 && xp >= threshold(l + 1))
            ++l;
        return l;
    }
    int stage() const {
        return int(std::upper_bound(milestones, milestones + 6, level()) - milestones) - 1;
    }
};
struct Day {
    int date = 0, plays = 0, sessions = 0, catches = 0, snacks = 0;
    Tokens counts;
    std::uint64_t fresh() const {
        return std::accumulate(counts.fresh.begin(), counts.fresh.end(), std::uint64_t(0));
    }
    int tokenXP() const {
        return fresh() ? 50 + std::min(320, int(std::round(std::sqrt(fresh() / 10.0)))) : 0;
    }
};
struct State {
    std::array<Profile, 6> pod{};
    int kind = 0, region = 0, owned = 0, dismissed = 0, pace = 1, size = 1, drop = 2;
    bool ko = false, grow = false, click = true, automatic = true, react = true, light = false,
         freeSwim = true, eco = false;
    unsigned sources = 0;
    std::uint64_t distance = 0, spent = 0;
    Day today;
    std::map<std::string, int> shifts;
    Profile &active() { return pod[kind]; }
    const Profile &active() const { return pod[kind]; }
    std::uint64_t pearls() const { return distance / 1000 - spent; }
    int unlocked() const;
    int friends() const;
    void midnight();
    int earn(int xp);
    int play();
    int catchFood();
    int consume(Tokens t);
    bool equip(int item);
    bool load(const fs::path &folder); // false preserves invalid or newer state
    bool save(const fs::path &folder) const;
};
} // namespace drift
