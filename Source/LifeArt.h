#pragma once

// Stage and route are the indices used by Drift's growth settings. Marks follow
// the projected rib cage instead of staying fixed on the 112 by 60 canvas.
typedef struct {
    Pixel ink, deep, blue, mid, light, ice, mark;
    int stage, route, count;
    unsigned seed;
    double youth, age;
} LifeArt;

static Pixel whaleMix(Pixel a, Pixel b, int percent) {
    int keep = 100 - percent;
    return ((((a >> 16) & 255) * keep + ((b >> 16) & 255) * percent) / 100 << 16) |
           ((((a >> 8) & 255) * keep + ((b >> 8) & 255) * percent) / 100 << 8) |
           (((a & 255) * keep + (b & 255) * percent) / 100);
}

static LifeArt lifeArt(const Pixel *base, int stage, int route, unsigned seed, Pixel accent) {
    static const Pixel palettes[][6] = {
        {0}, // Ocean retains the player's chosen palette.
        {0x070d30, 0x0c1841, 0x152c68, 0x115889, 0x15c5c3, 0x96fff2},
        {0x173760, 0x315f87, 0x568fc6, 0x84c7ee, 0xb6fcff, 0xffffff},
        {0x511d48, 0x922e54, 0xc5495d, 0xf57271, 0xffad85, 0xffefc4},
        {0x170f3a, 0x2f1e67, 0x482d89, 0x7856c9, 0xb498fb, 0xffdaff},
        {0x123644, 0x205462, 0x387a83, 0x62a99e, 0x93dfbd, 0xdeffdd},
    };
    stage = stage >= 0 && stage <= 5 ? stage : 2;
    route = route >= 0 && route <= 5 ? route : 0;
    Pixel c[6];
    for (int i = 0; i < 6; ++i)
        c[i] = route ? whaleMix(base[i], palettes[route][i], stage >= 4 ? 86 : 73) : base[i];
    const int spots[] = {1, 2, 4, 6, 7, 8};
    int count = stage == 2 && !accent && !route ? 0 : spots[stage];
    if (stage == 0 && !accent)
        count = 0;
    Pixel mark = accent ? whaleMix(accent, 0xffffff, 18) : c[5];
    // Mix all seed bits so neighboring adoption IDs don't share a pattern.
    seed ^= seed >> 16;
    seed *= 0x7feb352du;
    seed ^= seed >> 15;
    return (LifeArt){c[0],
                     c[1],
                     c[2],
                     c[3],
                     c[4],
                     c[5],
                     mark,
                     stage,
                     route,
                     count,
                     seed,
                     stage == 0   ? 1.
                     : stage == 1 ? .43
                                  : 0.,
                     stage < 3 ? 0. : (stage - 2) / 3.};
}

static void lifeEye(Pixel *a, int x, int y, LifeArt art) {
    int r = art.stage ? 3 : 4;
    for (int j = -r; j <= r; ++j)
        for (int i = -r; i <= r; ++i)
            if (i * i + j * j <= r * r + 1)
                dot(a, x + i, y + j, j >= r - 1 ? 0x172b4d : 0x091936);
    for (int j = 0; j < r - 1; ++j)
        for (int i = 0; i < r - 1; ++i)
            dot(a, x + i - r + 2, y + j - r + 2, 0xf4fff8);
    dot(a, x + r - 2, y + r - 2, art.ice);
    if (!art.stage) {
        dot(a, x - 6, y + 3, 0xff9f9d);
        dot(a, x - 5, y + 3, 0xff9f9d);
    }
}

static void lifeSpots(Pixel *a, LifeArt art, int kind, double side, double bank, double head,
                      double end, const int *tops, const int *bottoms) {
    int prevX = -1, prevY = 0;
    for (int i = 0; i < art.count; ++i) {
        unsigned code = (art.seed >> (4 * i)) & 15;
        double rib = (kind == 0 || kind == 3 ? 30 : 38) + 5.6 * i + (code & 3);
        int x = round(head + (rib < 33 ? (rib - 33) * side : (rib - 33) * (end - head) / 57.));
        if (x < 0 || x >= W || bottoms[x] <= tops[x] + 5 || x - prevX < 3)
            continue;
        double height = bottoms[x] - tops[x];
        int y = tops[x] + round(height * (.28 + .065 * (code >> 2) - .19 * bank));
        int radius = (art.stage < 2 ? 0 : art.stage < 3 ? 1 : 2);
        radius = (int)fmin(radius, floor(side * 2.7));
        if (y <= tops[x] + radius || y >= bottoms[x] - radius)
            continue;
        Pixel tint = art.mark, glow = whaleMix(art.mid, tint, 50);
        if (radius && prevX >= 0 && (art.route == 4 || art.route == 5)) {
            for (int dx = 1; dx < x - prevX; ++dx) {
                int yy = prevY + round((double)(y - prevY) * dx / (x - prevX));
                if (art.route == 5)
                    yy -= (dx == 2 || dx == 3);
                if (yy > tops[prevX + dx] && yy < bottoms[prevX + dx])
                    dot(a, prevX + dx, yy, art.light);
            }
        }
        prevX = x;
        prevY = y;
        if (kind == 3) {
            dot(a, x - 1, y, art.mid);
            dot(a, x, y + 1, art.mid);
        }
        if (radius >= 1) {
            dot(a, x - 1, y, glow);
            dot(a, x, y - 1, tint);
            dot(a, x, y + 1, glow);
            dot(a, x + 1, y, tint);
        }
        if (radius >= 2 && (i % 2 == 0 || art.stage == 5)) {
            switch (art.route) {
            case 1: // Abyssal photophores.
                dot(a, x - 1, y - 1, art.ice);
                dot(a, x + 1, y - 1, tint);
                dot(a, x + 1, y + 1, tint);
                dot(a, x - 1, y + 1, art.light);
                break;
            case 2: // Ice crystals.
                dot(a, x - 1, y - 1, art.ice);
                dot(a, x + 1, y + 1, art.ice);
                dot(a, x - 2, y - 2, tint);
                dot(a, x + 2, y + 2, tint);
                break;
            case 3: // Forking coral.
                dot(a, x - 1, y - 1, tint);
                dot(a, x - 2, y - 1, art.ice);
                dot(a, x + 1, y - 1, tint);
                dot(a, x + 1, y - 2, art.ice);
                dot(a, x, y + 2, glow);
                break;
            case 5:
                dot(a, x + 1, y - 1, art.ice);
                dot(a, x + 2, y - 2, tint);
                dot(a, x - 2, y + 1, glow);
                break;
            default:
                dot(a, x, y - 2, art.ice);
                dot(a, x, y + 2, tint);
                dot(a, x + 2, y, glow);
                dot(a, x - 2, y, glow);
                break;
            }
        }
        dot(a, x, y, radius >= 2 ? (art.route == 1 ? art.deep : 0xfff6d6) : tint);
    }
}

// Constellations, fronds and lanterns follow the animal through a turn.
// Draw behind the torso so the attachment points stay covered on a roll.
static void lifeCrest(Pixel *a, LifeArt art, double head, double side, double t, double bank) {
    int giant = art.stage == 5;
    int teeth = giant ? 5 : 3;
    double phase = .4 * t + (art.seed & 255) * .02454;
    double y = 18 - bank * 3;
    if (art.route == 4) {
        // An arc of stars over the blowhole.
        for (int i = -teeth / 2; i <= teeth / 2; ++i) {
            int x = round(head + (9 * i - 9) * side);
            int h = round(y - side * (8 + 3 * giant - 2 * abs(i) + sin(phase + i)));
            int r = round(side * (i == 0 ? 2 + giant : 1));
            for (int j = -r; j <= r; j++) {
                dot(a, x + j, h, art.mark);
                dot(a, x, h + j, art.ice);
            }
            dot(a, x, h, 0xfffac7);
            if (r && i < teeth / 2)
                dot(a, x + 4, h + 1, art.light);
        }
        if (giant) {
            int cx = round(head + 3 * side);
            int cy = round(y - 12 * side);
            for (int j = -4; j <= 4; j++)
                for (int i = -4; i <= 4; i++)
                    if (i * i + j * j <= 17 && (i - 2) * (i - 2) + (j + 1) * (j + 1) > 12)
                        dot(a, cx + i, cy + j, j > 2 ? art.mark : 0xffedc3);
        }
        return;
    }
    if (art.route == 1) {
        // A luminous lure tilts with the approaching wave.
        double shift = sin(phase) * 2;
        for (int i = 0; i <= giant; i++) {
            double base = head + (i * 6 - 6) * side;
            double dx = (i ? 10 : -15) * side;
            double height = (i ? 9 : 12 + giant) * side;
            for (int j = 0; j <= 32; j++) {
                double u = j / 32.;
                double ex = base + dx * u + shift * u * side;
                double ey = y + 4 - 4 * u * (1 - u) * (height + 4) - u * 8 * side;
                dot(a, round(ex), round(ey), art.light);
            }
            int x = round(base + dx + shift * side), h = round(y + 4 - 8 * side);
            int r = round((i ? 2 : 3) * side);
            for (int j = -r; j <= r; ++j)
                for (int k = -r; k <= r; ++k)
                    if (k * k + j * j <= r * r)
                        dot(a, x + k, h + j, k * k + j * j <= 2 ? art.ice : art.light);
            dot(a, x - 1, h - 1, 0xffffff);
        }
        return;
    }
    for (int i = 0; i < teeth; i++) {
        int stem = i - teeth / 2;
        double root = head + (8 * stem - 6) * side;
        double height = (11 + 3 * giant - 3 * abs(stem)) * side;
        double sway = sin(phase + i * .62) * 1.5;
        double tipX = root + (4 + stem + sway) * side, tipY = y - height;
        if (art.route == 3) {
            poly(art.ink, {root - 3, y + 4}, {tipX - 1, tipY}, {tipX + 2, tipY}, {root + 3, y + 5});
            poly(art.mid, {root - 2, y + 3}, {tipX, tipY}, {tipX + 1, tipY}, {root + 2, y + 4});
            poly(art.light, {root, y - 2}, {root - 4 * side, tipY + 2}, {root - 2 * side, tipY + 1},
                 {root + 1, y - 4});
            dot(a, round(tipX), round(tipY), art.ice);
        } else if (art.route == 2) {
            poly(art.ink, {root - 5, y + 4}, {tipX, tipY - 1}, {tipX + 1, tipY}, {root + 3, y + 5});
            poly(art.mid, {root - 4, y + 4}, {tipX, tipY}, {root + 2, y + 3});
            poly(art.ice, {root - 3, y + 3}, {tipX, tipY}, {root - 1, y + 4});
            if (side > .4)
                dot(a, round(tipX), round(tipY), art.mark);
        } else if (art.route == 5) {
            double end = tipX + (15 + 3 * stem) * side;
            double high = tipY + sway * side;
            poly(art.mid, {root - 4, y + 5}, {tipX - 4, high + 2}, {end - 6, high + 3}, {end, high},
                 {end - 6, high + 5}, {tipX + 1, high + 5}, {root + 3, y + 5});
            poly(art.light, {root - 3, y + 4}, {tipX - 3, high + 2}, {end - 6, high + 3},
                 {tipX, high + 4});
            dot(a, round(end + 2 * side), round(high), art.ice);
        } else {
            // Wave crests reach back toward the dorsal fin.
            double curl = tipX + 4 * side;
            poly(art.ink, {root - 6, y + 5}, {root - 3, tipY + 3}, {tipX, tipY}, {curl, tipY + 1},
                 {tipX + 1, tipY + 4}, {root + 4, y + 6});
            poly(art.mid, {root - 5, y + 4}, {root - 2, tipY + 3}, {tipX, tipY + 1},
                 {curl - 1, tipY + 1}, {tipX - 1, tipY + 4}, {root + 3, y + 6});
            poly(art.ice, {root - 3, tipY + 5}, {tipX, tipY}, {curl, tipY + 1}, {tipX, tipY + 2});
        }
    }
}
