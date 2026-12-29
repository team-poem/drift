#pragma once
#include "drift.hpp"
#include <cmath>
#include <cstring>

namespace drift {
// Estimate sustained typing from the last input timestamp and pointer activity.
// Never subscribe to a keyboard event stream or inspect the keys being pressed.
struct ActivityClock {
    double lastMove = -100, lastInput = -100, lastKey = -100;
    Activity sample;
    void update(double now, int x, int y, bool down, bool dashboard, double idleTime) {
        if (x != sample.x || y != sample.y || down) lastMove = now;
        sample.x = x;
        sample.y = y;
        sample.down = down;
        if (idleTime >= 0 && now - idleTime > lastInput + .04) {
            lastInput = now - idleTime;
            if (lastInput > lastMove + .25 && !dashboard) lastKey = lastInput;
        }
        sample.typing = !dashboard && now - lastKey < 1.7;
        sample.inputAge = dashboard || down ? 0 : std::max(0., now - std::max(lastMove, lastInput));
        sample.idle = sample.inputAge >= 3;
    }
};
inline Rect statusRect(int corner, Rect screen, int w, int h) {
    int x = corner < 2 ? screen.w - w - 8 : 8;
    int y = corner == 1 || corner == 2 ? screen.h - h - 8 : 8;
    return {screen.x + std::max(0, x), screen.y + std::max(0, y), w, h};
}
inline bool obscures(Rect b, Activity activity, Rect panel) {
    Rect guardArea{b.x - 14, b.y - 14, b.w + 28, b.h + 28};
    return guardArea.contains(activity.x, activity.y) ||
           (panel.w && b.x < panel.x + panel.w && b.x + b.w > panel.x && b.y < panel.y + panel.h &&
            b.y + b.h > panel.y);
}
// A short descending call with two harmonics, generated only for Whale song.
inline const std::vector<std::uint8_t> &whaleSong() {
    static const auto wave = [] {
        constexpr int rate = 22050, count = 2 * rate;
        std::vector<std::uint8_t> result(44 + 2 * count, 0);
        auto put = [&](int offset, std::uint32_t n) {
            for (int i = 0; i < 4; ++i)
                result[offset + i] = (n >> (8 * i)) & 255;
        };
        std::memcpy(result.data(), "RIFF....WAVEfmt ", 16);
        put(4, 36 + 2 * count);
        put(16, 16);
        put(20, 65537);
        put(24, rate);
        put(28, rate * 2);
        put(32, 2 + 16 * 65536);
        std::memcpy(result.data() + 36, "data", 4);
        put(40, 2 * count);
        double angle = 0;
        for (int i = 0; i < count; ++i) {
            double t = i / double(rate);
            angle +=
                6.28318530718 * (320 - 92 * t + 31 * std::sin(4.4 * t) + 4 * std::sin(27 * t)) / rate;
            auto v = int(7000 * std::pow(std::sin(t * 1.57079632679), 1.7) *
                         (std::sin(angle) + .26 * std::sin(2 * angle) + .1 * std::sin(3 * angle)));
            result[44 + 2 * i] = v & 255;
            result[45 + 2 * i] = (v >> 8) & 255;
        }
        return result;
    }();
    return wave;
}
} // namespace drift
