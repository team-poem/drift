// Compare the same pose on both sides of the mirror operation in Renderer.
#include "Whale.h"
#include "Companion.h"
#include <assert.h>
#include <stdio.h>

static void checkMarkings(int species) {
    Pixel previous[W * H], pixels[W * H];
    uint8_t mask[W * H], originalMask[W * H];
    SwimStyle style = {.power = 1};
    assert(!seaOpal(0) && !seaOpal(1) && seaOpal(2));
    for (int route = 0; route < 6; ++route) {
        for (int stage = 0; stage < 6; ++stage) {
            for (unsigned seed = 1; seed <= 3; ++seed) {
                drawMaskedWhale(previous, -.65, 0, -1, 0, 0, species, (Breach){0}, style, stage,
                                route, seed, 0, 0, originalMask);
                for (int marks = 1; marks <= 3; ++marks) {
                    drawMaskedWhale(pixels, -.65, 0, -1, 0, 0, species, (Breach){0}, style, stage,
                                    route, seed, 0, marks, mask);
                    assert(!memcmp(mask, originalMask, sizeof mask));
                    int changed = 0;
                    for (int i = 0; i < W * H; i++)
                        changed += pixels[i] != previous[i];
                    assert(stage == 5 ? changed >= 5 : changed == 0);
                    memcpy(previous, pixels, sizeof previous);
                }
            }
        }
    }
    // Different swimmers of the same species retain distinct markings without
    // relying on the rare opal palette. Returning to a swimmer restores them.
    drawLifeWhale(previous, -.65, 0, -1, 0, 0, species, (Breach){0}, style, 2, 0, 1, 0, 0);
    drawLifeWhale(pixels, -.65, 0, -1, 0, 0, species, (Breach){0}, style, 2, 0, 3, 0, 0);
    assert(memcmp(previous, pixels, sizeof previous));
    drawLifeWhale(pixels, -.65, 0, -1, 0, 0, species, (Breach){0}, style, 2, 0, 1, 0, 0);
    assert(!memcmp(previous, pixels, sizeof previous));
}

static void checkTurn(int species) {
    Pixel left[W * H], right[W * H];
    int peak = 0;
    for (int stage = 0; stage < 6; stage++) {
        for (int step = 0; step < 120; step++) {
            double t = step * M_PI / 60;
            SwimStyle swim = {1, .92 + .08 * sin(t), .87, 0, .3 * sin(t), cos(t), 0};
            drawLifeWhale(left, t, 0, -1, 0, 0, species, (Breach){0}, swim, stage, 0, 15, 0, 3);
            swim.slip *= -1;
            drawLifeWhale(right, t, 0, -1, 0, 0, species, (Breach){0}, swim, stage, 0, 15, 0, 3);
            int diff = 0, area = 0;
            for (int y = 0; y < H; y++) {
                for (int x = 0; x < W; x++) {
                    Pixel a = left[y * W + x], b = right[y * W + W - 1 - x];
                    diff += (!a) != (!b);
                    area += a != 0;
                }
            }
            assert(area > 350);
            if (diff > peak)
                peak = diff;
        }
    }
    printf("Species %d, 720 head-on comparisons, peak outline difference %d pixels\n", species,
           peak);
    assert(peak <= 2);
}

static void checkBuddyTurn(int index) {
    Pixel left[BuddyWidth * BuddyHeight], right[BuddyWidth * BuddyHeight];
    Pixel front[BuddyWidth * BuddyHeight];
    for (int phase = 0; phase < 4; phase++) {
        double t = phase * M_PI_2;
        drawTurningBuddy(left, index, t, -1);
        drawBuddy(right, index, t);
        assert(!memcmp(left, right, sizeof left));
        drawTurningBuddy(right, index, t, 1);
        for (int y = 0; y < BuddyHeight; y++)
            for (int x = 0; x < BuddyWidth; x++)
                assert(left[y * BuddyWidth + x] == right[y * BuddyWidth + BuddyWidth - 1 - x]);

        // The face must stay in place as the heading crosses zero.
        drawTurningBuddy(front, index, t, 0);
        assert(memcmp(front, left, sizeof front));
        drawTurningBuddy(left, index, t, -.000001);
        drawTurningBuddy(right, index, t, .000001);
        assert(!memcmp(front, left, sizeof front) && !memcmp(front, right, sizeof front));

        for (int step = -20; step <= 20; step++) {
            drawTurningBuddy(left, index, t, step / 20.);
            int area = 0;
            for (int i = 0; i < BuddyWidth * BuddyHeight; i++)
                area += (left[i] >> 24) == 255;
            assert(area > 100);
        }
    }
}

// When the two flippers exchange depth, the nearer one must not suddenly
// cover the chest. Compare colors too, since the outline alone can match.
static void checkRoll(int species) {
    Pixel frames[2][W * H];
    for (int direction = -1; direction <= 1; direction += 2) {
        for (int t = 0; t < 64; t++) {
            for (int i = 0; i < 2; i++) {
                Breach pose = {.roll = direction * M_PI_2 + (2 * i - 1) * .000001, .sweep = .83};
                drawLifeWhale(frames[i], t * .1, 0, -1, 0, 0, species, pose,
                              (SwimStyle){.power = .8}, 2, 0, 0, 0, 0);
            }
            int changes = 0;
            for (int i = 0; i < W * H; i++)
                changes += frames[0][i] != frames[1][i];
            assert(changes <= 2);
        }
    }
}

static void checkPalette(int species) {
    Pixel buffer[W * H], dry[W * H];
    for (int stage = 0; stage < 6; stage++) {
        for (int sea = 0; sea < 6; sea++) {
            for (int i = 0; i < 180; i++) {
                double t = M_PI * i / 90;
                double front = i < 90 ? sin(t) : 0;
                Breach pose = i < 90 ? (Breach){0} : breachPose(.031 * (i - 90), 1, 1);
                if (i >= 90 && species < 4 && i % 2)
                    pose.roll = (t - M_PI) * 2;
                SwimStyle style = {front,
                                   cos(t) > 0 ? front : -front,
                                   .2 + 1.04 * sin(t) * sin(t),
                                   .35 * cos(3 * t),
                                   .45 * sin(t + .4),
                                   sin(t), 0};
                drawLifeWhale(buffer, t, i % 2, t - .3, i % 5, .89, species, pose, style, stage,
                              sea, 0xff0122 + i, 0xa6def8, i % 4);
                if (species >= 4) {
                    drawLifeWhale(dry, t, i % 2, -1, i % 5, .89, species, pose, style, stage, sea,
                                  0xff0122 + i, 0xa6def8, i % 4);
                    assert(!memcmp(buffer, dry, sizeof buffer));
                    if (i % 4 == 0)
                        sharkBite(buffer, species, fabs(sin(t)));
                }
                int area = 0;
                for (int j = 0; j < W * H; j++) {
                    Pixel px = buffer[j];
                    unsigned alpha = px >> 24;
                    assert((px & 255) <= alpha && ((px >> 8) & 255) <= alpha &&
                           ((px >> 16) & 255) <= alpha);
                    area += alpha > 0;
                }
                assert(area > 350);
            }
        }
    }
}

static void checkStrokes(void) {
    double mid[4] = {0}, paddle[4] = {0};
    for (int i = 0; i < 240; i++) {
        double t = M_PI * i / 120;
        for (int k = 0; k < 4; k++) {
            WhaleStroke s = whaleStroke(k, t, 1, (Breach){0}, (SwimStyle){.power = 1});
            assert(whaleArc(s, 0) == 0 && fabs(whaleArc(s, .5) - s.middle) < 1e-10);
            assert(fabs(whaleArc(s, 1) - s.stock) < 1e-10 && s.shorten >= 0);
            mid[k] = fmax(mid[k], fabs(s.middle));
            paddle[k] = fmax(paddle[k], fabs(s.paddle));
        }
        SharkStroke white = sharkStroke(t, 0, 1, 1);
        SharkStroke spotted = sharkStroke(t, 1, 1, 1);
        assert(white.joint[1].x == 0 && white.joint[1].y == 0);
        assert(isfinite(white.reach) && isfinite(spotted.reach));
        assert(white.reach > 0 && spotted.reach > 0);
    }
    assert(mid[1] < mid[2] && mid[2] < mid[0] && mid[0] < mid[3]);
    assert(paddle[0] > paddle[1] && paddle[0] > paddle[2]);
    assert(belugaNeck(4, 1, 1) < belugaNeck(22, 1, 1) && belugaNeck(34, 1, 1) == 0);
}

int main(void) {
    checkStrokes();
    for (int i = 0; i < 7; i++)
        checkBuddyTurn(i);
    puts("Checked turns for all seven companions.");
    for (int i = 0; i <= 5; i++) {
        checkMarkings(i);
        checkTurn(i);
        if (i < 4)
            checkRoll(i);
        checkPalette(i);
    }
    puts("Checked 38,880 frames across six species, life stages and seas.");
}
