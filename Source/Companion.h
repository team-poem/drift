#pragma once
// Include after Whale.h. The guide uses the left profile. Swimmers can turn towards the viewer.
enum { BuddyWidth = 40, BuddyHeight = 28 };

typedef struct { double arc, reach, tilt; } BuddyPath;

// Paths are local to the school. The leader always supplies the translation.
static BuddyPath buddyPath(int id, double t, double phase) {
    switch (id) {
    case 0: {  // Rise on a bell contraction, then sink slowly.
        return (BuddyPath){-0.12 * sin(phase) + 0.10 * cos(t), 0.08 * sin(0.92 * t), 0.09 * cos(t)};
    }
    case 1: {
        double paddle = sin(phase) + 0.26 * sin(2 * phase);
        return (BuddyPath){0.15 * sin(0.86 * t) + 0.04 * paddle, 0.09 * cos(1.27 * t), 0.11 * paddle};
    }
    case 2: {
        return (BuddyPath){0.27 * sin(0.74 * t), 0.16 * cos(1.17 * t), 0.16 * sin(1.17 * t)};
    }
    case 3: {
        double dart = pow(0.5 + 0.5 * sin(1.56 * t), 4);
        return (BuddyPath){0.15 * sin(1.12 * t) - 0.21 * dart, 0.16 * dart, 0.16 * cos(2.1 * t)};
    }
    case 4: {
        double jet = pow(0.5 + 0.5 * cos(1.37 * t), 3);
        return (BuddyPath){0.22 * jet - 0.11 * sin(0.89 * t), -0.16 * jet, -0.17 * sin(1.37 * t)};
    }
    case 5: {
        return (BuddyPath){0.20 * cos(0.79 * t), 0.13 * sin(1.21 * t), 0.13 * cos(1.21 * t)};
    }
    default: {
        return (BuddyPath){0.16 * cos(1.13 * t), 0.12 * sin(1.13 * t), 0.15 * sin(1.13 * t)};
    }
    }
}

static void buddyDot(Pixel *p, int x, int y, Pixel color) {
    if (x >= 0 && y >= 0 && x < BuddyWidth && y < BuddyHeight)
        p[y * BuddyWidth + x] = 0xff000000 | color;
}

static void buddyOval(Pixel *p, int x, int y, int rx, int ry, Pixel color) {
    for (int j = -ry; j <= ry; j++)
        for (int i = -rx; i <= rx; i++)
            if (i * i * ry * ry + j * j * rx * rx <= rx * rx * ry * ry)
                buddyDot(p, x + i, y + j, color);
}

static void buddyLine(Pixel *p, int ax, int ay, int bx, int by, Pixel color) {
    int dx = bx - ax, dy = by - ay;
    int n = abs(dx) > abs(dy) ? abs(dx) : abs(dy);
    buddyDot(p, ax, ay, color);
    for (int i = 1; i <= n; i++)
        buddyDot(p, ax + round(dx * i / (double)n), ay + round(dy * i / (double)n), color);
}

// Project a profile coordinate onto the body axis. The fins and eyes also have
// lateral offsets, so they spread apart as the nose turns towards the viewer.
typedef struct {
    int center;
    double side, front;
} BuddyPose;

static int buddyX(BuddyPose a, int x, double lateral) {
    return a.center + round((x - a.center) * a.side + lateral * a.front);
}

static void buddyEyes(Pixel *p, BuddyPose a, int x, int y, int spread, Pixel rim) {
    for (int sign = -1; sign <= 1; sign += 2) {
        if (sign < 0 && a.side > .61)
            continue;
        int cx = buddyX(a, x, sign * spread);
        int r = sign < 0 && a.side > .43 ? 1 : 2;
        if (rim)
            buddyOval(p, cx, y, r + 1, r + 1, rim);
        buddyOval(p, cx, y, r, 2, 0x08172a);
        if (r == 2)
            buddyDot(p, cx - sign, y - 1, 0xfffcdb);
        buddyDot(p, cx, y - 1, 0xfffcdb);
        buddyDot(p, cx + sign, y + 1, 0x54bed8);
    }
}

static void buddyWing(Pixel *p, BuddyPose a, int sign, double beat) {
    int near = sign > 0;
    int root = buddyX(a, near ? 13 : 14, sign * 8);
    int tip = buddyX(a, near ? 26 : 27, sign * 18);
    int span = abs(tip - root);
    int peak = near ? 10 : 9;
    for (int i = 0; i <= span; ++i) {
        int x = root + (tip > root ? i : -i);
        double t = i / (double)(span ? span : 1);
        double u = t * 13;
        double arch = u < peak ? u / peak : (13 - u) / (13 - peak);
        double rise = (near ? 8 + 3 * beat : -10 + 3 * beat) * arch;
        int base = 14 + round(a.side * !near + a.front * (2 - 4 * t + 6 * beat * t));
        int wing = round(rise * a.side);
        // Keep both edges of the fin visible as it swings from vertical to horizontal.
        if (near)
            base += round(a.front * a.side * 4 * arch);
        wing -= round(a.front * (6 - 5 * t) * (near ? 1 - 2 * a.side : 1));
        buddyLine(p, x, base, x, base + wing, near ? 0x204777 : 0x215b89);
        if (near || a.side < .42)
            buddyLine(p, x, base, x, base + wing * .7, 0x306395);
        buddyDot(p, x, base + wing, near || a.side < .42 ? 0x81bce0 : 0x76bfd3);
        if ((near || a.side < .42) && i % 3 == 1)
            buddyDot(p, x, base + wing * .4, 0x8ce5eb);
    }
}

static void buddyFlipper(Pixel *p, BuddyPose a, int sign, int kick) {
    int near = sign > 0, n = near ? 9 : 8;
    for (int i = 0; i <= n; i++) {
        double t = i / (double)n;
        int x = buddyX(a, near ? 14 + i : 17 - i, sign * (9 + 7 * t));
        double profile = near ? 16 + (6 + .6 * kick) * sin(i * .18) : 14 - (7 + kick) * sin(i * .19);
        double stroke = 16 - kick * sin(t * 1.62);
        int y = round(a.side * profile + (1 - a.side) * stroke);
        int wide = near || a.side < .54;
        buddyOval(p, x, y, wide ? 2 : 1, wide && t < .74 ? 2 : 1, wide ? 0x168182 : 0x329988);
        buddyDot(p, x, y - 1, wide ? 0x4cd899 : 0x73d6aa);
    }
}

static void drawTurningBuddy(Pixel *p, int index, double phase, double heading) {
    memset(p, 0, BuddyWidth * BuddyHeight * sizeof(Pixel));
    double beat = sin(phase);
    int wave = round(3 * beat);
    const Pixel ink = 0x0a1d34, pearl = 0xfff1d7;
    double side = fmin(fabs(heading), 1);
    // Ease the long tentacles through the frontal pose, where one pixel
    // of rounding on each side would otherwise look like a two-pixel jump.
    if (side < .1)
        side *= side * (20 - 100 * side);
    if (side < 1.0 / BuddyWidth)
        side = 0;
    double front = 1 - side * side;
    // Mirror about the canvas midpoint, keeping the head-on pose at x=20
    // on both sides of zero despite the even canvas width.
    int mirror = heading > 0 && side > 0;
    BuddyPose a = {BuddyWidth / 2 - mirror, side, front};
    switch (index) {
    case 0: { // Moon jelly
        int cx = buddyX(a, 20, 0);
        int width = 10 + round(beat) + round(front), rim = 13 - round(beat);
        for (int i = -2; i <= 2; i++) {
            int start = cx + 4 * i, last = start;
            for (int j = 0; j < 12 - abs(i); j++) {
                double drift = 2.1 * sin(phase - j * .52 + i) + .21 * j;
                double sway = i * 1.5 * sin(phase - j * .52 + abs(i));
                int x = a.center + 4 * i + round(side * (20 - a.center + drift) + front * sway);
                buddyLine(p, last, rim + j, x, rim + j + 1, i % 2 ? 0xaf8ce7 : 0x70dfed);
                last = x;
            }
            buddyDot(p, last, rim + 12 - abs(i), pearl);
        }
        for (int x = -width; x <= width; x++) {
            int top = 5 + round((rim - 5) * (1 - sqrt(1 - x * x / (double)(width * width))));
            int low = rim + round(cos(x * 1.33));
            for (int y = top; y <= low; y++) {
                Pixel c = y == top       ? 0xffdcff
                          : y == low     ? 0xc5f4ff
                          : y < top + 3  ? 0xc79aef
                          : y >= rim - 1 ? 0x69bedf
                                         : 0x8965c7;
                buddyDot(p, x + cx, y, c);
            }
        }
        buddyLine(p, buddyX(a, 14, 0), 8, buddyX(a, 17, 0), 6, 0xfff6ff);
        buddyDot(p, buddyX(a, 23, -3), 8, 0xffd3ff);
        buddyDot(p, buddyX(a, 25, 3), 8 + round(side), 0xffddff);
        break;
    }
    case 1: { // Sea turtle
        int kick = round(5 * beat);
        buddyFlipper(p, a, -1, kick);
        if (side < .35)
            buddyFlipper(p, a, 1, kick);
        buddyOval(p, buddyX(a, 32, 0), 17 + wave, 4, 2, 0x17858a);
        buddyLine(p, buddyX(a, 29, 0), 15, buddyX(a, 35, 0), 18 + wave, 0x74d69c);
        int cx = buddyX(a, 22, 0), r = 12 - round(2 * front);
        buddyOval(p, cx, 14, r, 8, ink);
        buddyOval(p, cx, 14, r - 1, 7, 0x225c5a);
        cx = buddyX(a, 21, 0);
        buddyOval(p, cx, 12, 9, 5, 0x9cbf70);
        for (int j = -1; j <= 1; j++) {
            buddyOval(p, cx + 6 * j, 11 + j * j, 3, 3, 0x42845a);
            buddyLine(p, cx - 1 + 6 * j, 9 + j * j, cx + 1 + 6 * j, 9 + j * j, 0x76b76e);
        }
        buddyOval(p, cx - 3, 15, 3, 2, 0x296952);
        buddyOval(p, cx + 4, 15, 3, 2, 0x296952);
        buddyLine(p, cx - 9, 17, cx + 10, 17, 0xb0d885);
        buddyLine(p, cx - 7, 18, cx + 8, 18, 0xffebaa);
        buddyLine(p, cx - 5, 19, cx + 6, 19, 0xe7cc8b);
        cx = buddyX(a, 9, 0);
        buddyOval(p, cx, 14, 6 + round(front), 5, ink);
        buddyOval(p, cx, 14, 5 + round(front), 4, 0x60cf92);
        buddyLine(p, cx - 4, 16, cx + 1 + round(3 * front), 16 + round(side), 0xffedaf);
        buddyEyes(p, a, 8, 13, 4, 0);
        if (side >= .35)
            buddyFlipper(p, a, 1, kick);
        break;
    }
    case 2: { // Manta ray
        int last = 14;
        for (int x = 21; x < 39; x++) {
            int y = 14 + round(3 * sin(phase - .26 * (x - 21)));
            buddyLine(p, buddyX(a, x - 1, 0), last, buddyX(a, x, 0), y, 0x82c5db);
            last = y;
        }
        buddyWing(p, a, -1, beat);
        int cx = buddyX(a, 16, 0), r = 12 - round(4 * front);
        buddyOval(p, cx, 14, r, 5, ink);
        buddyOval(p, cx, 14, r - 1, 4, 0x3378a9);
        buddyOval(p, buddyX(a, 14, 0), 16, r - 3, 2, 0xe4fbff);
        int left = buddyX(a, 4, -4), right = buddyX(a, 6, 4);
        buddyLine(p, left, 14 + round(2 * front), left - 2, 10 + round(7 * front),
                  front > .75 ? pearl : 0x72cce8);
        if (front > .75)
            buddyLine(p, left - 2, 17, left - 3, 15, pearl);
        buddyLine(p, right, 16, right - 4 + round(6 * front), 17, pearl);
        buddyLine(p, right - 4 + round(6 * front), 17, right - 5 + round(8 * front), 15, pearl);
        buddyWing(p, a, 1, beat);
        buddyEyes(p, a, 8, 13, 4, 0);
        break;
    }
    case 3: { // Clownfish
        int reach = round(2 * cos(phase));
        int dorsal = buddyX(a, 19, 0), ventral = buddyX(a, 20, 0);
        int fin = 7 - round(5 * front);
        buddyOval(p, dorsal, 8, fin, 3, ink);
        buddyOval(p, dorsal, 8, fin - 1, 2, 0xe5582c);
        fin = 5 - round(3 * front);
        buddyOval(p, ventral, 20, fin, 3, ink);
        buddyOval(p, ventral, 20, fin - 1, 2, 0xdf572a);
        for (int i = 0; i < 8 + reach; i++) {
            int h = round(i * .56) + 2, mid = 14 + round(i * beat * .16);
            int x = buddyX(a, 27 + i, 0);
            buddyLine(p, x, mid - h, x, mid + h, ink);
            if (i < 7 + reach)
                buddyLine(p, x, mid - h + 2, x, mid + h - 2, 0xff8f24);
        }
        double cx = a.center + (16.5 - a.center) * side;
        // Sample the bands on the visible half of an ellipsoid.
        double r = sqrt(12.5 * 12.5 * side * side + 6.5 * 6.5 * front);
        for (int x = ceil(cx - r); x <= cx + r; x++) {
            double depth = sqrt(fmax(0, 1 - pow((x - cx) / r, 2)));
            int h = round(7 * depth);
            int u = round(16.5 + (x - cx) * side - 11 * front * depth);
            for (int j = -h; j <= h; j++) {
                int stripe = u - round(1.5 * cos(j * .32));
                int dist = abs(stripe - 11);
                if (abs(stripe - 21) < dist)
                    dist = abs(stripe - 21);
                Pixel c = (abs(j) == h || dist == 2 || u == 26) ? ink
                          : dist < 2 || u == 27                 ? 0xfffae6
                          : j < -3                              ? 0xffc541
                          : j > 2                               ? 0xf05522
                                                                : 0xff8525;
                buddyDot(p, x, j + 14, c);
            }
        }
        buddyEyes(p, a, 8, 13, 3, 0);
        buddyLine(p, buddyX(a, 4, -2), 16 - round(side), buddyX(a, 7, 2), 16, ink);
        for (int sign = side < .62 ? -1 : 1; sign <= 1; sign += 2) {
            int x = buddyX(a, 17, sign * 7);
            int y = 16 + round(beat + 2 * front);
            buddyOval(p, x, y, 3, 2, 0x89321f);
            buddyLine(p, x - 2 * sign, 15 + round(2 * front), x + 2 * sign, y, 0xffb23b);
        }
        break;
    }
    case 4: { // Giant squid
        for (int arm = -2; arm <= 2; arm++) {
            int last = 14, prev = buddyX(a, 17, 0);
            for (int j = 0; j < 15 - abs(arm); j++) {
                double drift = arm * (1 + .21 * j) + 1.65 * sin(phase - .41 * j + arm);
                int y = 14 + round(side * drift + front * (.74 * j + sin(phase - .41 * j + abs(arm))));
                int x = buddyX(a, 16 - j, arm * (.48 * j + 1.2 * sin(.4 * j + phase)));
                buddyLine(p, prev, last, x, y, arm % 2 ? 0xc3476f : 0xfa8975);
                last = y;
                prev = x;
            }
            buddyOval(p, prev, last, 1, 1, 0xffc293);
        }
        int fin = round(6 * front);
        buddyOval(p, buddyX(a, 29, -4), 9 + wave, 5 - round(front), 4, side < .36 ? 0xe65668 : 0xbc406c);
        buddyOval(p, buddyX(a, 29, 4), 19 + wave - round(10 * front), 5 - round(front), 4, 0xe65668);
        for (int i = 0; i < 22; i++) {
            int h = round(6 * sqrt(1 - pow(i / 21., 2))), y = 14 + round((wave - fin) * i / 21.);
            int x = buddyX(a, 16 + i, 0);
            buddyLine(p, x, y - h, x, y + h, 0x652854);
            buddyLine(p, x, y - h + 1, x, y + h - 1, 0xe76773);
            buddyDot(p, x, y - h + 1, 0xffc180);
            if (i % 3 == 0 && i < 18)
                buddyDot(p, x, y - 2, pearl);
        }
        // The mantle hides the inner tips of both fins at the top of the turn.
        for (int j = 0; j < round(8 * front * front); ++j) {
            int x = buddyX(a, 27 - j, 0), y = 11 - j + round(.5 * front * wave);
            int w = round((8 - j) * .7 * front);
            buddyLine(p, x - w, y, x + w, y, j == 5 ? 0xffc180 : 0xfa8975);
        }
        buddyOval(p, buddyX(a, 16, 0), 14, 5 + round(3 * front), 5, 0xfd9083);
        buddyEyes(p, a, 16, 14, 4, pearl);
        break;
    }
    case 5: { // Anglerfish
        for (int i = 0; i <= 8; i++) {
            int mid = 15 + round(beat * i * .38), h = 2 + i / 2;
            int x = buddyX(a, 26 + i, 0);
            buddyLine(p, x, mid - h, x, mid + h, 0x574291);
            buddyDot(p, x, mid - h, 0x99a0fa);
        }
        int cx = buddyX(a, 18, 0), r = 12 - round(2 * front);
        buddyOval(p, cx, 16, r, 9, ink);
        buddyOval(p, cx, 16, r - 1, 8, 0x434083);
        buddyOval(p, cx, 14, r - 3, 5, 0x6965be);
        int mouth = buddyX(a, 12, 0);
        buddyOval(p, mouth, 18, 7, 4, 0x0c1536);
        for (int i = -1; i <= 1; ++i) {
            int x = mouth + 3 * i;
            buddyLine(p, x - round(side), 15, x, 17, pearl);
            buddyLine(p, x - round(side), 21, x, 19, pearl);
        }
        for (int i = 0; i < 4; i++)
            buddyDot(p, buddyX(a, 20 + 2 * i, 2 * i - 3), 12 + round(side * (i % 2)), 0x60e4e5);
        buddyEyes(p, a, 14, 12, 5, 0x94e8ed);
        buddyLine(p, buddyX(a, 22, 8), 18, buddyX(a, 26, 13), 18 + wave, 0xb3a1fa);
        if (side < .5)
            buddyLine(p, buddyX(a, 22, -8), 18, buddyX(a, 26, -13), 18 + wave, 0xb3a1fa);
        int x = buddyX(a, 6 + round(beat), 0);
        int bend = buddyX(a, 14, 0), arch = x + round(3 * side);
        buddyLine(p, cx, 8, bend, 3, 0x75b9e7);
        buddyLine(p, bend, 3, arch, 3, 0x75b9e7);
        int lantern = 7 - round(2 * front);
        buddyLine(p, arch, 3, x, lantern - 1, 0x9fefee);
        buddyOval(p, x, lantern, 3, 3, 0x39cce4);
        buddyOval(p, x, lantern, 2, 2, 0xb5fffd);
        buddyDot(p, x - round(side), lantern - 1, 0xffffff);
        break;
    }
    case 6: { // Nautilus
        int cx = buddyX(a, 22, 0), shell = 10 - round(3 * front);
        buddyOval(p, cx, 13, shell + 1, 11, 0x682c4a);
        buddyOval(p, cx, 13, shell, 10, 0xffe7b8);
        for (int j = -10; j <= 10; j++)
            for (int i = -shell; i <= shell; i++) {
                double u = i * 10.0 / shell;
                double r = hypot(u, j);
                double twist =
                    i < 0 ? .45 * r * side + (3.141592653589793 - .45 * r) * (1 - side) : .45 * r;
                if (r <= 10 && r > 6 && sin(atan2(j, u) * 12 + twist) > .23)
                    buddyDot(p, cx + i, 13 + j, 0xd86639);
            }
        for (int i = 0; i < 92; i++) {
            double angle = .14 * i, r = .6 + .49 * angle;
            double u = cos(angle), v = sin(angle);
            buddyDot(p, round(cx + r * (side * u + front * v)), round(13 + r * v * side - 4 * front),
                     0x984234);
        }
        for (int i = -2; i <= 2; i++) {
            int last = 17, prev = buddyX(a, 13, 0);
            for (int j = 1; j <= 10; j++) {
                double drift = i * j * .23 + 1.25 * sin(phase - .42 * j + i);
                int y = 17 + round(drift * side + front * (.75 * j + sin(phase - .42 * j + abs(i))));
                int x = buddyX(a, 13 - j, i * (.47 * j + sin(phase - .42 * j)));
                if (j >= 3)
                    buddyLine(p, prev, last, x, y, 0xf5bb9a);
                last = y;
                prev = x;
            }
        }
        cx = buddyX(a, 13, 0);
        buddyOval(p, cx, 18, 5 + round(2 * front), 4, 0xf08962);
        buddyLine(p, cx - 4, 15 + round(side), cx + 4 - round(side), 15, pearl);
        buddyEyes(p, a, 12, 18, 4, 0);
        break;
    }
    default:
        return;
    }
    for (int y = 1; y < BuddyHeight - 1; y++)
        for (int x = 1; x < BuddyWidth - 1; x++) {
            int i = y * BuddyWidth + x;
            if (!p[i] && ((p[i - 1] | p[i + 1] | p[i - BuddyWidth] | p[i + BuddyWidth]) >> 24) == 255)
                p[i] = 0x77435965;
        }
    if (mirror) {
        for (int y = 0; y < BuddyHeight; y++, p += BuddyWidth)
            for (int x = 0; x < BuddyWidth / 2; x++) {
                Pixel tmp = p[x];
                p[x] = p[BuddyWidth - 1 - x];
                p[BuddyWidth - 1 - x] = tmp;
            }
    }
}

static void drawBuddy(Pixel *p, int index, double phase) {
    drawTurningBuddy(p, index, phase, -1);
}
