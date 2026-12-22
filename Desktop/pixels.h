#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
    double front, slip, power, curl, fin, nod;
    double lift, pitch, roll, flex, sweep, kick, weight, impact, drive, entry;
} Pose;
void leap_pose(Pose *p, double time, int high, int sign);
void swimmer(uint32_t *image, uint8_t *mask, const Pose *pose, double phase, int kind, double load,
             int stage, int route, int dye, int hat, double breath, uint32_t seed, uint32_t accent,
             int skin);
void bite(uint32_t *image, int kind, double amount);
void companion(uint32_t *image, int index, double phase, double heading);
void spray(uint32_t *image, double impact, int big);
#ifdef __cplusplus
}
#endif
