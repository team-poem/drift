#include "pixels.h"
#include "../Source/Whale.h"
#include "../Source/Companion.h"

void leap_pose(Pose *p, double time, int high, int sign) {
    Breach b = breachPose(time, high, sign);
    p->lift = b.lift;
    p->pitch = b.pitch;
    p->roll = b.roll;
    p->flex = b.flex;
    p->sweep = b.sweep;
    p->kick = b.kick;
    p->weight = b.weight;
    p->impact = b.impact;
    p->drive = b.drive;
    p->entry = b.entry;
}
void companion(Pixel *image, int index, double phase, double heading) {
    drawTurningBuddy(image, index, phase, heading);
}
void spray(Pixel *image, double impact, int big) {
    splash(image, impact, big);
}

// Apply the same dye stops as Outfit.swift without recoloring the eye and the rim.
static void tint(Pixel *a, int dye, int kind) {
    static const Pixel colors[][9] = {
        {0x041225, 0x063b50, 0x006770, 0x039288, 0x19bda5, 0x52d9c1, 0x8aebd6, 0xc3f9ec, 0xeffffa},
        {0x140e29, 0x47204d, 0x8d3559, 0xd45150, 0xf67d49, 0xffa653, 0xffca77, 0xffe7b5, 0xfff7e1},
        {0x160e32, 0x3b2265, 0x6939ae, 0x9554de, 0xb385f8, 0x6fc4eb, 0x44e5cd, 0x9bf8dd, 0xeffff9},
        {0x24132a, 0x5b2b21, 0x99501a, 0xd8861b, 0xf9b423, 0xffd24b, 0xffe68b, 0xffefba, 0xfffae9},
        {0x040920, 0x11183b, 0x182e61, 0x254b96, 0x4378cc, 0x6aa8ff, 0x9bd6ff, 0xcce8ff, 0xf2f6ff}};
    const Pixel *c = colors[dye - 1];
    for (int i = 0; i < W * H; i++) {
        if ((a[i] >> 24) != 255) continue;
        int r = (a[i] >> 16) & 255, g = (a[i] >> 8) & 255, b = a[i] & 255;
        int l = (54 * r + 183 * g + 19 * b) >> 8;
        if (l < 21 || (kind != 3 && l >= 217) || l >= 246) continue;
        a[i] = 0xff000000 | whaleMix(c[l >> 5], c[(l >> 5) + 1], (l & 31) * 100 / 32);
    }
}

static void headwear(Pixel *a, uint8_t *mask, int hat, double front, double roll) {
    if (!hat || fabs(roll) > .98) return;
    int x = 32 + round(23 * front), y = 0;
    while (y < H && mask[y * W + x] < 150)
        y++;
    if (y >= H) return;
    static const int tones[] = {0, 0xd93449, 0xf2f7fc, 0xff845a, 0xfeb832, 0xe7bd6a};
    int h = hat == 1 ? 14 : (hat == 5 ? 8 : 11);
    for (int j = 0; j < h; j++) {
        int mid = x + (hat == 1 ? j * j / 18 : 0);
        int w = hat == 1   ? 11 - j * 3 / 4
                : hat == 4 ? 10
                : hat == 5 ? (j < 3 ? 16 : 9)
                           : 10 - j * j / 18;
        for (int i = -w; i <= w; i++) {
            if (hat == 4 && j > 6 && abs(i) % 9 > 1 && abs(i) % 9 < 8 && j > 10 - abs(i) % 9) continue;
            Pixel col = tones[hat];
            if ((hat == 1 || hat == 3) && j < 3) col = 0xfff6e4;
            if (hat == 2 && j < 4) col = 0x264263;
            if (hat == 5 && j == 3) col = 0xc7433d;
            if (hat == 4 && j == 3 && abs(i) % 6 < 2) col = 0xcd3052;
            if (i > 3) col = whaleMix(col, 0x331428, 27);
            if (abs(i) == w || j == 0) col = 0x273656;
            dot(a, mid + i, y + 1 - j, col);
        }
    }
    if (hat == 1 || hat == 3)
        for (int j = -2; j <= 2; j++)
            for (int i = -2; i <= 2; i++)
                if (i * i + j * j < 8) dot(a, x + (hat == 1 ? 11 : 0) + i, y + 1 - h + j, 0xfff8ec);
}
void swimmer(Pixel *image, uint8_t *mask, const Pose *p, double phase, int kind, double load, int stage,
             int route, int dye, int hat, double breath) {
    Breach b = {p->lift, p->pitch,  p->roll,   p->flex,  p->sweep,
                p->kick, p->weight, p->impact, p->drive, p->entry};
    SwimStyle s = {p->front, p->slip, p->power, p->curl, p->fin, p->nod};
    drawMaskedWhale(image, phase, 0, breath, 0, load, kind, b, s, stage, route, 763, 0, mask);
    if (dye > 0 && dye <= 5) tint(image, dye, kind);
    if (hat > 0 && hat <= 5) headwear(image, mask, hat, p->front, p->roll);
}
