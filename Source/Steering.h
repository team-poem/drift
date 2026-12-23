#pragma once
#include <math.h>

typedef struct { double x, y; } ChaseVelocity;

// Track the mouth, but propel the body along its current axis. During a
// reversal the incoming stroke coasts into a bank. Thrust returns only
// after the head has crossed the front view. Y follows the host's axis.
static inline ChaseVelocity chaseStroke(double vx, double vy, double dx, double dy,
                                        double heading, double direction, double bank,
                                        double clearance, double bend, double scale,
                                        double top, double ramp, double dt) {
    double d = fmax(1, hypot(dx, dy));
    double gain = top * tanh(3.9 * d / top) * ramp / d;
    double forward = fmax(0, heading * direction);
    double open = forward * forward * (3 - 2 * forward);
    double response = 1 - exp(-dt * 13);
    // The nose offset may put the target slightly inside the body at a catch.
    double along = fmax(-34, dx * direction * gain);
    double coast = fmin(115 * scale, fmax(0, clearance) * 5);
    double arc = bank * bank;
    double aimX = heading * (coast * (1 - open) + open * along);
    double aimY = dy * gain * open + arc * bend * 105 * scale;
    double x = vx + (aimX - vx) * response;
    double y = vy + (aimY - vy) * response;
    // Prevent residual speed carrying the swimmer tail-first out of a turn.
    if (x * heading < 0 && (open < .97 || direction * dx > 0)) x = 0;
    if (open < .97 && x * heading > 0)
        x = copysign(fmin(fabs(x), fabs(heading) * (coast + top * open)), heading);
    ChaseVelocity result = {x, y};
    return result;
}
