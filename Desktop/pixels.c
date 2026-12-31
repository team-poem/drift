#include "pixels.h"
#include "../Source/MarketArt.h"
#include "../Source/Whale.h"
#include "../Source/Companion.h"

const char *growth_title(int kind, int stage, int korean) {
    return growthTitle(kind, stage, korean);
}
void leap_pose(Pose *p, int kind, double time, int high, int sign) {
    Breach b = high ? signatureB(kind, time, sign) : breachPose(time, 0, sign);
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
LocalPath companion_path(int id, double time, double phase) {
    BuddyPath p = buddyPath(id, time, phase);
    return (LocalPath){p.arc, p.reach, p.tilt};
}
void companion(Pixel *image, int index, double phase, double heading) {
    drawTurningBuddy(image, index, phase, heading);
}
void wake(Pixel *image, int kind, double u, double pitch) {
    signatureWake(image, kind, u, pitch);
}
void spray(Pixel *image, double impact, int big) {
    splash(image, impact, big);
}

// Outfit.swift applies color before headwear. Neither changes the underlying body hit mask.
static int eyeColor(Pixel rgb) {
    switch (rgb) {
    case 0x050c15:
    case 0x09151e:
    case 0x091936:
    case 0x172b4d:
    case 0x63727a:
    case 0x283748:
    case 0xecece3:
    case 0xf4fff8:
        return 1;
    default:
        return 0;
    }
}

static void tint(Pixel *a, int dye, int kind) {
    static const Pixel colors[][9] = {
        {0x041225, 0x063b50, 0x006770, 0x039288, 0x19bda5, 0x52d9c1, 0x8aebd6, 0xc3f9ec, 0xeffffa},
        {0x140e29, 0x47204d, 0x8d3559, 0xd45150, 0xf67d49, 0xffa653, 0xffca77, 0xffe7b5, 0xfff7e1},
        {0x160e32, 0x3b2265, 0x6939ae, 0x9554de, 0xb385f8, 0x6fc4eb, 0x44e5cd, 0x9bf8dd, 0xeffff9},
        {0x24132a, 0x5b2b21, 0x99501a, 0xd8861b, 0xf9b423, 0xffd24b, 0xffe68b, 0xffefba, 0xfffae9},
        {0x040920, 0x11183b, 0x182e61, 0x254b96, 0x4378cc, 0x6aa8ff, 0x9bd6ff, 0xcce8ff, 0xf2f6ff}};
    const Pixel *c = colors[dye - 1];
    for (int i = 0; i < W * H; i++) {
        unsigned alpha = a[i] >> 24;
        Pixel rgb = a[i] & 0xffffff;
        if ((alpha != 255 && alpha != 202) || eyeColor(rgb)) continue;
        switch (rgb) {
        case 0x225573:
        case 0x6ce4d6:
        case 0xffedaf:
        case 0xfffef5:
        case 0xfffef6:
        case 0xffedbc:
        case 0xe1e6df:
        case 0xe7edeb:
        case 0xe3e2c6:
        case 0xf9fcfb:
        case 0xffffff:
            continue;
        }
        int r = rgb >> 16, g = (rgb >> 8) & 255, b = rgb & 255;
        int high = r > g ? r : g, low = r < g ? r : g;
        if (b > high) high = b;
        if (b < low) low = b;
        if (high > 206 && high - low > 91) continue;
        int luma = (54 * r + 183 * g + 19 * b) >> 8;
        // Spectral markings use premultiplied alpha. Restore luminance before mapping the dye.
        if (alpha == 202) luma = luma > 202 ? 255 : luma * 255 / 202;
        if (luma < 10 || (kind != 3 && luma >= 217)) continue;
        if (kind == 1 && luma < 64) luma += (64 - luma) / 5;
        Pixel shade = whaleMix(c[luma >> 5], c[(luma >> 5) + 1], (luma & 31) * 100 / 32);
        a[i] = alpha == 255 ? 0xff000000 | shade : 0xca000000 | whaleMix(0, shade, 79);
    }
}

static Pixel santa(int row, double x, double edge, double side) {
    double light = x * side;
    if (row <= 4 || row >= 36) {
        if (edge < 1 || row == 0 || row == 36 || row == 42) return 0x42182d;
        if (edge < 1.8 || row == 1 || row == 37) return 0xb5cadb;
        int tuft = (int)round(fabs(x + 1.4 * side)) % 5;
        if ((row == 4 && tuft == 0) || (row == 2 && tuft == 2) || light > 6) return 0xe0e9ee;
        return 0xfffdf1;
    }
    if (edge < 1 || row == 17) return 0x69102e;
    if (row == 5 || light > 3.2 || (row > 17 && light < -.5)) return 0xaf172f;
    if (light < -1.5 && edge < 3.2) return 0xff6652;
    return row > 17 ? 0xcd1b32 : 0xed2639;
}
static Pixel sailor(int row, double x, double edge, double side) {
    if (edge < 1 || row == 0 || row == 13) return 0x0d1931;
    double light = x * side;
    if (row <= 2) {
        if (row == 1 && edge > 2) return 0xffc354;
        return light < -5 ? 0x36547b : 0x152744;
    }
    if (row <= 6) {
        int badge = round(fabs(x + 4.5 * side));
        if (badge == 0 || (row == 5 && badge == 1) || (row == 4 && badge == 2) ||
            (row == 3 && badge == 1) || (row == 5 && edge < 2.1))
            return row > 4 ? 0xffed99 : 0xfdb43e;
        return row == 6 ? 0x364978 : 0x162342;
    }
    if (row == 7) return light < -1 ? 0xd1e4eb : 0x9ab1c9;
    if (edge < 2 || light > 6) return 0xbcd2e1;
    if (row == 8 || light > 3) return 0xdfeef2;
    return 0xfffdf4;
}
static Pixel beanie(int row, double x, double edge, double side) {
    if (edge < 1 || row == 0 || row == 16) return 0x591f3b;
    double light = x * side;
    if (row >= 12) {
        if (row == 12 || light > .8) return 0xffb48b;
        return row == 14 && light < 0 ? 0xffffff : 0xffefd1;
    }
    int rib = (int)round(fabs(x + 1.5 * side)) % 3 == 0;
    if (row < 5) {
        if (fabs(x + 4.5 * side) < 2 && row <= 3) return row == 2 ? 0xffcb72 : 0xffefcc;
        if (row == 4) return 0xff9b78;
        return rib || light > 6 ? 0xbc3752 : 0xff635b;
    }
    if (row == 5) return 0x982a50;
    if (edge < 2 || light > 4) return 0xc53952;
    if (rib) return 0xe94d56;
    if (row % 2 == 0 && (int)round(fabs(x)) % 3 == 0) return 0xffb185;
    return row > 8 || light < -2 ? 0xff9a75 : 0xff775e;
}
static Pixel crown(int row, double x, double side) {
    double dx = fabs(x);
    double height = 15 - fmin(dx * 1.62, 3 + fabs(dx - 9.4) * 1.55);
    if (row > height) return 0;
    if (row == 0 || dx > 9.7 || height - row < 1) return 0x633326;
    if (row == 1 || row == 6) return 0xffe781;
    double gem = fabs(x + 1.6 * side);
    if (gem + abs(row - 4) < 2.65) return row == 5 ? 0xffaf98 : row == 3 ? 0xae153b : 0xf33154;
    if (fabs(gem - 6.7) + abs(row - 4) < 1.7) return row >= 4 ? 0x77fbee : 0x058994;
    if (row == 2 || height - row < 2) return 0xcf6c1a;
    if (dx < 1.5 || (row >= 7 && dx > 7.8)) return 0xfff6be;
    return x * side > 3 ? 0xf1a41b : 0xffca29;
}
static Pixel straw(int row, double x, double edge, double side) {
    if (row == 0 || edge < 1 || row == 13) return 0x633028;
    if (row >= 4 && row <= 6) return row == 4 ? 0x911c27 : x * side > 4 ? 0xc52b2c : 0xf54930;
    if (row == 1 || row == 7) return 0xb96427;
    int stitch = (int)round(fabs(x + side * 1.8)) + row * 2;
    if (stitch % 4 == 0 || x * side > 6) return 0xe69739;
    return row == 3 || stitch % 4 == 1 ? 0xffe496 : 0xffc455;
}
static void headwear(Pixel *a, int hat, int kind, int stage, const Pose *p, double phase) {
    // Each entry is a horizontal half-width, starting at the brim. The Santa
    // hat folds back from row 18 and the pom moves independently after row 35.
    static const int count[] = {0, 43, 14, 17, 16, 14};
    static const int rows[][43] = {{0},
                                   {11, 12, 12, 12, 11, 10, 10, 9, 9, 8, 8, 7, 7, 6, 5,
                                    4,  3,  2,  3,  3,  3,  3,  4, 4, 4, 4, 4, 4, 3, 3,
                                    3,  3,  2,  2,  2,  2,  2,  3, 4, 4, 4, 3, 2},
                                   {10, 12, 11, 10, 10, 10, 11, 12, 12, 12, 11, 10, 8, 5},
                                   {9, 10, 10, 10, 10, 9, 9, 9, 8, 7, 6, 4, 2, 3, 3, 3, 2},
                                   {9, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11, 3, 2, 1},
                                   {14, 16, 16, 15, 10, 10, 10, 10, 9, 9, 8, 7, 6, 5}};
    static const int forehead[] = {23, 22, 19, 22, 20, 21};
    static const double radius[] = {11.3, 12.2, 14.6, 14.4, 10.3, 12.6};
    if (kind < 0 || kind > 5) return;
    double side = sqrt(fmax(0, 1 - p->front * p->front));
    double youth = stage == 0 ? 1 : stage == 1 ? .43 : 0;
    double age = fmax(0, stage - 2) / 3;
    double tilt = cos(p->roll), bank = sin(p->roll);
    double neck = kind == 3 ? belugaNeck(forehead[kind], side, p->nod) : 0;
    double center = 30.5 + neck - (kind == 2 ? 1.8 : kind == 3 ? 1.4 : 0) * tilt;
    double skull = radius[kind] * (1 + .19 * youth + .09 * age);
    double turn = 1.6 * p->slip;
    double x0 = 55.5 + (forehead[kind] - 55.5) * side + turn;
    double mount = fmin(skull - .8, (skull - 2 + 9 * bank * bank) * fabs(tilt));
    double y0 = center - (tilt >= 0 ? mount : -mount);
    double length = hat == 1 ? 17 : count[hat] - 1;
    double scale = fmin(1, (fmin(y0, H - 1 - y0) - 1.5) / length);
    double width = 1 + .07 * youth - .07 * p->front;
    double slope = side * tilt * (kind == 4 ? -.18 : kind == 2 ? -.03 : -.09);
    double overhead = bank * bank * bank * bank;
    double depth = overhead * .52;
    double badgeSide = side * tilt;
    int blend = round(100 * overhead);
    double tip = hat == 1 ? (7.2 + .72 * sin(phase - .42)) * side + turn : 0;
    double trail = hat == 1 ? (9.4 + .83 * sin(phase - 1.14)) * side + 7 * p->slip : 0;
    double bob = hat == 1 ? 1.22 * p->power * sin(phase - 1.64) - .6 * p->sweep : 0;

    for (int j = 0; j < count[hat]; j++) {
        double spread = rows[hat][j] * width;
        double height = j * scale;
        double lean = 0;
        if (hat == 3)
            lean = 2.8 * j / length * side;
        else if (hat == 2)
            lean = (j < 3 ? -2.6 : .6) * side;
        else if (hat == 1) {
            if (j < 18) {
                double u = j / length;
                lean = tip * u * u;
            } else if (j < 36) {
                double u = (j - 17) / 18.;
                lean = tip + trail * u * (2 - u);
                height = (length - (8.5 - bob) * u * u) * scale;
            } else {
                lean = tip + trail;
                height = (7 + bob) * scale + (j - 39);
            }
        }
        double cx = x0 + lean, cy = y0 - height * tilt;
        int left = fmax(0, ceil(cx - spread)), right = fmin(W - 1, floor(cx + spread));
        for (int x = left; x <= right; x++) {
            double dx = x - cx;
            double section = depth * sqrt(fmax(0, spread * spread - dx * dx));
            double y = cy + slope * (hat == 1 ? dx : x - x0);
            int first = fmax(0, round(y - section)), last = fmin(H - 1, round(y + section));
            double edge = spread - fabs(dx);
            Pixel paint, fabric;
            switch (hat) {
            case 1:
                paint = santa(j, dx, edge, badgeSide);
                fabric = j <= 4 || j >= 36 ? 0xfffbeb : 0xe82939;
                break;
            case 2:
                paint = sailor(j, dx, edge, badgeSide);
                fabric = j < 7 ? 0x162342 : j < 10 ? 0xbcd2e1 : 0xfffdf4;
                break;
            case 3:
                paint = beanie(j, dx, edge, badgeSide);
                fabric = j >= 12 ? 0xffefd1 : j <= 5 ? 0xa5324b : 0xf7675c;
                break;
            case 4:
                paint = crown(j, dx / width, badgeSide);
                if (!paint) continue;
                fabric = j < 6 ? 0xffc637 : 0xcc7220;
                break;
            default:
                paint = straw(j, dx, edge, badgeSide);
                fabric = j < 4 ? 0xf3bb56 : j < 7 ? 0xca2431 : 0xffd377;
            }
            Pixel color = blend > 0 ? whaleMix(paint, fabric, blend) : paint;
            for (int row = first; row <= last; row++) {
                int i = row * W + x;
                if (!eyeColor(a[i] & 0xffffff)) a[i] = 0xff000000 | color;
            }
        }
    }
}
void swimmer(Pixel *image, uint8_t *mask, const Pose *p, double phase, int kind, double load, int stage,
             int route, int dye, int hat, double breath, uint32_t seed, uint32_t accent, int skin, int marks) {
    Breach b = {p->lift, p->pitch,  p->roll,   p->flex,  p->sweep,
                p->kick, p->weight, p->impact, p->drive, p->entry};
    SwimStyle s = {p->front, p->slip, p->power, p->curl, p->fin, p->nod, p->gape, p->pressure};
    drawMaskedWhale(image, phase, 0, breath, skin, load, kind, b, s, stage, route, seed, accent, marks, mask);
    if (dye < 0) seaMark(image, -dye-1);
    if (dye > 0 && dye <= 5) tint(image, dye, kind);
    if (hat > 0 && hat <= 5) headwear(image, hat, kind, stage, p, phase);
}
void bite(Pixel *image, int kind, double amount) {
    sharkBite(image, kind, amount);
}
void catch_bubbles(Pixel *image, double progress) {
    feedingBubbles(image, progress);
}
