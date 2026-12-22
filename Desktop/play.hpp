#pragma once
#include "pixels.h"
#include <cmath>
#include <optional>

namespace drift {
inline constexpr int moveLevels[] = {3, 7, 12, 18, 25, 30, 40, 50};
namespace movement {
double duration(int kind, bool high);
double sweep(double fraction);
double action(Pose &p, double time, int kind, bool high, int spin);
} // namespace movement

// Keep the thresholds and stroke/circle recognizer shared with macOS.
namespace touch {
using BOOL = bool;
constexpr bool YES = true, NO = false;
#include "../Source/Gesture.h"
inline int sample(Gesture &g, double x, double y, double time, double dt) {
    return observeGesture(&g, x, y, time, dt);
}
} // namespace touch
} // namespace drift
