#pragma once
#include "usage.hpp"
#include <deque>
#include <ctime>
#include <numeric>
#include <cmath>
#include <algorithm>

namespace drift {
inline std::uint64_t total(const Counts &a) {
    return std::accumulate(a.begin(), a.end(), std::uint64_t{0});
}
inline unsigned mealSource(std::uint64_t today, const Counts &fresh, int every, unsigned enabled = 31) {
    if (every <= 0) return 0;
    unsigned bit = 0;
    for (size_t i = 0; i < fresh.size(); ++i) {
        auto next = today + fresh[i];
        if (next / every != today / every) bit = (enabled & (1u << i)) ? 1u << i : 16u;
        today = next;
    }
    return bit;
}

// Keep only active seconds, never the source records. The rolling windows age
// even if the GUI timer misses frames or the user pauses growth.
struct Pulse {
    struct Sample {
        double time;
        Tokens delta;
        int xp;
    };
    std::deque<Sample> history;
    Tokens session, minute;
    std::uint64_t hour = 0;
    std::array<double, 7> lastUse{};
    double now = 0;
    void advance(double dt) {
        now += dt;
        while (!history.empty() && now - history.front().time >= 3600) {
            hour -= total(history.front().delta.fresh);
            history.pop_front();
        }
        minute = {};
        for (auto i = history.rbegin(); i != history.rend() && now - i->time < 60; ++i)
            add(minute, i->delta);
    }
    static void add(Tokens &to, const Tokens &from) {
        for (size_t i = 0; i < to.fresh.size(); ++i) {
            to.fresh[i] += from.fresh[i];
            to.cached[i] += from.cached[i];
        }
    }
    void push(Tokens delta, int xp) {
        for (int i = 0; i < 7; ++i)
            if (delta.fresh[i] || delta.cached[i]) lastUse[i] = double(std::time(nullptr));
        add(session, delta);
        add(minute, delta);
        hour += total(delta.fresh);
        history.push_back({now, delta, xp});
    }
    std::array<std::uint64_t, 60> chart() const {
        std::array<std::uint64_t, 60> bins{};
        for (auto it = history.rbegin(); it != history.rend() && now - it->time < 60; ++it)
            bins[59 - int(now - it->time)] += total(it->delta.fresh);
        return bins;
    }
};
} // namespace drift
