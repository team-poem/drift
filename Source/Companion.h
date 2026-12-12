#pragma once
// Include after Whale.h. All companions face left on the same transparent canvas.
enum { BuddyWidth = 40, BuddyHeight = 28 };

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

static void buddyEye(Pixel *p, int x, int y) {
    buddyOval(p, x, y, 2, 2, 0x08172a);
    buddyDot(p, x - 1, y - 1, 0xfffcdb);
    buddyDot(p, x, y - 1, 0xfffcdb);
    buddyDot(p, x + 1, y + 1, 0x54bed8);
}

static void drawBuddy(Pixel *p, int index, double phase) {
    memset(p, 0, BuddyWidth * BuddyHeight * sizeof(Pixel));
    double beat = sin(phase);
    int wave = round(3 * beat);
    const Pixel ink = 0x0a1d34, pearl = 0xfff1d7;
    switch (index) {
    case 0: { // Moon jelly
        int width = 10 + round(beat), rim = 13 - round(beat);
        for (int i = -2; i <= 2; i++) {
            int start = 20 + 4 * i, last = start;
            for (int j = 0; j < 12 - abs(i); j++) {
                int x = start + round(2.1 * sin(phase - j * .52 + i) + .21 * j);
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
                buddyDot(p, x + 20, y, c);
            }
        }
        buddyLine(p, 14, 8, 17, 6, 0xfff6ff);
        buddyDot(p, 23, 8, 0xffd3ff);
        buddyDot(p, 25, 9, 0xffddff);
        break;
    }
    case 1: { // Sea turtle
        int kick = round(5 * beat);
        for (int i = 0; i < 9; i++) {
            int y = 14 - round((7 + kick) * sin(i * .19));
            buddyOval(p, 17 - i, y, 1, 1, 0x329988);
            buddyDot(p, 17 - i, y - 1, 0x73d6aa);
        }
        buddyOval(p, 32, 17 + wave, 4, 2, 0x17858a);
        buddyLine(p, 29, 15, 35, 18 + wave, 0x74d69c);
        buddyOval(p, 22, 14, 12, 8, ink);
        buddyOval(p, 22, 14, 11, 7, 0x225c5a);
        buddyOval(p, 21, 12, 9, 5, 0x9cbf70);
        for (int j = -1; j <= 1; j++) {
            buddyOval(p, 21 + 6 * j, 11 + j * j, 3, 3, 0x42845a);
            buddyLine(p, 20 + 6 * j, 9 + j * j, 22 + 6 * j, 9 + j * j, 0x76b76e);
        }
        buddyOval(p, 18, 15, 3, 2, 0x296952);
        buddyOval(p, 25, 15, 3, 2, 0x296952);
        buddyLine(p, 12, 17, 31, 17, 0xb0d885);
        buddyLine(p, 14, 18, 29, 18, 0xffebaa);
        buddyLine(p, 16, 19, 27, 19, 0xe7cc8b);
        buddyOval(p, 9, 14, 6, 5, ink);
        buddyOval(p, 9, 14, 5, 4, 0x60cf92);
        buddyLine(p, 5, 16, 10, 17, 0xffedaf);
        buddyEye(p, 8, 13);
        for (int j = 0; j < 10; j++) {
            int y = round(16 + (6 + .6 * kick) * sin(j * .18));
            buddyOval(p, 14 + j, y, 2, j < 7 ? 2 : 1, 0x168182);
            buddyDot(p, 14 + j, y - 1, 0x4cd899);
        }
        break;
    }
    case 2: { // Manta ray
        int last = 14;
        for (int x = 21; x < 39; x++) {
            int y = 14 + round(3 * sin(phase - .26 * (x - 21)));
            buddyLine(p, x - 1, last, x, y, 0x82c5db);
            last = y;
        }
        for (int i = 0; i <= 13; i++) {
            int base = 14 + i;
            int wing = round((10 - 3 * beat) * (i < 9 ? i / 9. : (13 - i) / 4.));
            buddyLine(p, base, 15, base, 15 - wing, 0x215b89);
            buddyDot(p, base, 15 - wing, 0x76bfd3);
        }
        buddyOval(p, 16, 14, 12, 5, ink);
        buddyOval(p, 16, 14, 11, 4, 0x3378a9);
        buddyOval(p, 14, 16, 9, 2, 0xe4fbff);
        buddyLine(p, 4, 14, 2, 10, 0x72cce8);
        buddyLine(p, 6, 16, 2, 17, pearl);
        buddyLine(p, 2, 17, 1, 15, pearl);
        for (int i = 0; i <= 13; i++) {
            int base = 13 + i;
            int wing = round((8 + 3 * beat) * (i < 10 ? i / 10. : (13 - i) / 3.));
            buddyLine(p, base, 14, base, 14 + wing, 0x204777);
            buddyLine(p, base, 14, base, 14 + wing * .7, 0x306395);
            buddyDot(p, base, 14 + wing, 0x81bce0);
            if (i % 3 == 1)
                buddyDot(p, base, 14 + wing * .4, 0x8ce5eb);
        }
        buddyEye(p, 8, 13);
        break;
    }
    case 3: { // Clownfish
        int reach = round(2 * cos(phase));
        buddyOval(p, 19, 8, 7, 3, ink);
        buddyOval(p, 19, 8, 6, 2, 0xe5582c);
        buddyOval(p, 20, 20, 5, 3, ink);
        buddyOval(p, 20, 20, 4, 2, 0xdf572a);
        for (int i = 0; i < 8 + reach; i++) {
            int h = round(i * .56) + 2, mid = 14 + round(i * beat * .16);
            buddyLine(p, 27 + i, mid - h, 27 + i, mid + h, ink);
            if (i < 7 + reach)
                buddyLine(p, 27 + i, mid - h + 2, 27 + i, mid + h - 2, 0xff8f24);
        }
        for (int x = 4; x <= 29; x++) {
            int h = round(7 * sqrt(1 - pow((x - 16.5) / 12.5, 2)));
            for (int j = -h; j <= h; j++) {
                int stripe = x - round(1.5 * cos(j * .32));
                int dist = abs(stripe - 11);
                if (abs(stripe - 21) < dist)
                    dist = abs(stripe - 21);
                Pixel c = (abs(j) == h || dist == 2 || x == 26) ? ink
                          : dist < 2 || x == 27                 ? 0xfffae6
                          : j < -3                              ? 0xffc541
                          : j > 2                               ? 0xf05522
                                                                : 0xff8525;
                buddyDot(p, x, j + 14, c);
            }
        }
        buddyEye(p, 8, 13);
        buddyLine(p, 4, 15, 7, 16, ink);
        buddyOval(p, 17, 16 + round(beat), 3, 2, 0x89321f);
        buddyLine(p, 15, 15, 19, 16 + round(beat), 0xffb23b);
        break;
    }
    case 4: { // Giant squid
        for (int arm = -2; arm <= 2; arm++) {
            int last = 14;
            for (int j = 0; j < 15 - abs(arm); j++) {
                int y = 14 + round(arm * (1 + .21 * j) + 1.65 * sin(phase - .41 * j + arm));
                buddyLine(p, 17 - j, last, 16 - j, y, arm % 2 ? 0xc3476f : 0xfa8975);
                last = y;
            }
            buddyOval(p, 2 + abs(arm), last, 1, 1, 0xffc293);
        }
        buddyOval(p, 29, 9 + wave, 5, 4, 0xbc406c);
        buddyOval(p, 29, 19 + wave, 5, 4, 0xe65668);
        for (int i = 0; i < 22; i++) {
            int h = round(6 * sqrt(1 - pow(i / 21., 2))), y = 14 + round(wave * i / 21.);
            buddyLine(p, i + 16, y - h, i + 16, y + h, 0x652854);
            buddyLine(p, i + 16, y - h + 1, i + 16, y + h - 1, 0xe76773);
            buddyDot(p, i + 16, y - h + 1, 0xffc180);
            if (i % 3 == 0 && i < 18)
                buddyDot(p, i + 16, y - 2, pearl);
        }
        buddyOval(p, 16, 14, 5, 5, 0xfd9083);
        buddyOval(p, 16, 14, 3, 3, pearl);
        buddyEye(p, 16, 14);
        break;
    }
    case 5: { // Anglerfish
        for (int i = 0; i <= 8; i++) {
            int mid = 15 + round(beat * i * .38), h = 2 + i / 2;
            buddyLine(p, 26 + i, mid - h, 26 + i, mid + h, 0x574291);
            buddyDot(p, 26 + i, mid - h, 0x99a0fa);
        }
        buddyOval(p, 18, 16, 12, 9, ink);
        buddyOval(p, 18, 16, 11, 8, 0x434083);
        buddyOval(p, 18, 14, 9, 5, 0x6965be);
        buddyOval(p, 12, 18, 7, 4, 0x0c1536);
        for (int x = 8; x <= 16; x += 3) {
            buddyLine(p, x, 15, x + 1, 17, pearl);
            buddyLine(p, x, 21, x + 1, 19, pearl);
        }
        buddyOval(p, 14, 12, 3, 3, 0x94e8ed);
        buddyEye(p, 14, 12);
        buddyLine(p, 22, 18, 26, 18 + wave, 0xb3a1fa);
        for (int i = 0; i < 4; i++)
            buddyDot(p, 20 + 2 * i, 12 + i % 2, 0x60e4e5);
        int x = 6 + round(beat);
        buddyLine(p, 18, 8, 14, 3, 0x75b9e7);
        buddyLine(p, 14, 3, x + 3, 3, 0x75b9e7);
        buddyLine(p, x + 3, 3, x, 6, 0x9fefee);
        buddyOval(p, x, 7, 3, 3, 0x39cce4);
        buddyOval(p, x, 7, 2, 2, 0xb5fffd);
        buddyDot(p, x - 1, 6, 0xffffff);
        break;
    }
    case 6: { // Nautilus
        for (int i = -2; i <= 2; i++) {
            int last = 17;
            for (int j = 1; j <= 10; j++) {
                int y = 17 + round(i * j * .23 + 1.25 * sin(phase - .42 * j + i));
                buddyLine(p, 14 - j, last, 13 - j, y, 0xf5bb9a);
                last = y;
            }
        }
        buddyOval(p, 22, 13, 11, 11, 0x682c4a);
        buddyOval(p, 22, 13, 10, 10, 0xffe7b8);
        for (int j = -10; j <= 10; j++)
            for (int i = -10; i <= 10; i++) {
                double r = hypot(i, j);
                if (r <= 10 && r > 6 && sin(atan2(j, i) * 12 + .45 * r) > .23)
                    buddyDot(p, 22 + i, 13 + j, 0xd86639);
            }
        for (int i = 0; i < 92; i++) {
            double a = .14 * i, r = .6 + .49 * a;
            buddyDot(p, round(22 + r * cos(a)), round(13 + r * sin(a)), 0x984234);
        }
        buddyOval(p, 13, 18, 5, 4, 0xf08962);
        buddyLine(p, 9, 16, 16, 15, pearl);
        buddyEye(p, 12, 18);
        break;
    }
    default:
        return;
    }
    for (int y = 1; y < BuddyHeight - 1; y++)
        for (int x = 1; x < BuddyWidth - 1; x++) {
            int i = y * BuddyWidth + x;
            if (!p[i] &&
                ((p[i - 1] | p[i + 1] | p[i - BuddyWidth] | p[i + BuddyWidth]) >> 24) == 255)
                p[i] = 0x77435965;
        }
}
