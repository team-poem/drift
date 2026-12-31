#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
    double front, slip, power, curl, fin, nod, gape;
    double lift, pitch, roll, flex, sweep, kick, weight, impact, drive, entry;
    double pressure;
} Pose;
const char *growth_title(int kind, int stage, int korean);
void leap_pose(Pose *p, int kind, double time, int high, int sign);
void swimmer(uint32_t *image, uint8_t *mask, const Pose *pose, double phase, int kind, double load,
             int stage, int route, int dye, int hat, double breath, uint32_t seed, uint32_t accent,
             int skin, int marks);
void bite(uint32_t *image, int kind, double amount);
void catch_bubbles(uint32_t *image, double progress);
typedef struct { double arc, reach, tilt; } LocalPath;
LocalPath companion_path(int id, double time, double phase);
void companion(uint32_t *image, int index, double phase, double heading);
void wake(uint32_t *image, int kind, double u, double pitch);
void spray(uint32_t *image, double impact, int big);
#ifdef __cplusplus
}
#endif
