// Compare the same pose on both sides of the mirror operation in Renderer.
#include "Whale.h"
#include "Companion.h"
#include "Stroke.h"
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
        for (int step = 0; step < 240; step++) {
            double t = step * M_PI / 60;
            SwimStyle swim = {1, .92 + .08 * sin(t), .87, 0, .3 * sin(t), cos(t), 0, 0};
            // A glance or a fin sweep may still be unwinding during a turn.
            Breach pose = {0};
            if (step >= 120) {
                pose.roll = .34 * sin(t);
                pose.sweep = .3 * cos(t);
            }
            drawLifeWhale(left, t, 0, -1, 0, 0, species, pose, swim, stage, 0, 15, 0, 3);
            swim.slip *= -1;
            drawLifeWhale(right, t, 0, -1, 0, 0, species, pose, swim, stage, 0, 15, 0, 3);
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
    printf("Species %d, 1440 head-on comparisons, peak outline difference %d pixels\n", species,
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
                                   sin(t), 0, cos(t) * (1 - front * front)};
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


// A strong climb and a quick reversal, measured at the joints. Check both
// low-power and active animation rates without comparing exact pixels at
// different times.
static void checkSpine(int k) {
    for (int stage = 0; stage < 6; stage++) {
        StrokeCycle low = {0}, high = {0};
        for (int hz = 15; hz <= 60; hz *= 2) {
            StrokeCycle gait = {0};
            double dt = 1. / hz, last = 0;
            strokeBeat(&gait, k, stage, 0, dt, .3, 0);
            for (int i = 1; i <= hz * 4; ++i) {
                double t = i * dt, angle = t <= 1 ? .66 : -.4;
                strokeBeat(&gait, k, stage, t, dt, .3, 0);
                strokeFollow(&gait, angle, 0, dt);
                double phase = strokePhase(k, t * 4, 1);
                assert(phase > last && phase - last < 6 * dt);
                last = phase;
                assert(strokePhase(k, t, 0) == t);
                double thrust = strokeThrust(&gait, phase, dt, 1);
                assert(thrust >= .7 && thrust <= 1.30);
                if (i == hz / 3) {
                    assert(gait.shoulder > gait.back && gait.back > gait.stock && gait.stock > 0);
                    if (hz == 15) low = gait;
                    if (hz == 60) high = gait;
                }
                if (i == hz + hz / 3)
                    assert(gait.shoulder < gait.back && gait.back < gait.stock);
                StrokePose still = strokePose(&gait, (DepthStroke){0}, phase, .4, .9, 1, 1, 0);
                assert(!still.pressure && !still.roll && !still.kick && !still.sweep && !still.flex);
            }
            assert(fabs(gait.stock + .4) < .01);
        }
        assert(fabs(high.stock - low.stock) < .001);
    }
    StrokeCycle calf = {0}, elder = {0};
    strokeBeat(&calf, k, 0, 0, .01, .2, 0);
    strokeBeat(&elder, k, 5, 0, .01, .2, 0);
    strokeFollow(&calf, .7, 0, .2);
    strokeFollow(&elder, .7, 0, .2);
    assert(calf.stock > elder.stock);
    if (k < 4) {
        SwimStyle s = {.power = 1, .pressure = 1};
        WhaleStroke a = whaleStroke(k, 0, 1, (Breach){0}, s);
        s.pressure = -1;
        WhaleStroke b = whaleStroke(k, 0, 1, (Breach){0}, s);
        assert(a.middle > b.middle + 1 && a.stock == b.stock);
    }
}

// Compare a fixed interval of acceleration and deceleration. A larger
// swimmer takes longer to launch and holds its speed longer afterward.
static void checkCruiseSpeed(int k) {
    double launch = 1, carry = 0;
    for (int stage = 0; stage < 6; ++stage) {
        double up = strokeSpeed(0, 1, k, stage, .4, 1);
        double down = strokeSpeed(1, 0, k, stage, .4, 1);
        assert(up > 1 - down && up < launch && down > carry);
        if (k != 1) assert(up < strokeSpeed(0, 1, 1, stage, .4, 1));
        if (k != 5) assert(down < strokeSpeed(1, 0, 5, stage, .4, 1));
        assert(strokeSpeed(1, 0, k, stage, .4, 0) == oceanFollow(1, 0, 3, .4));
        launch = up;
        carry = down;
        double previous = 0;
        for (int hz = 15; hz <= 60; hz *= 2) {
            double dt = 1. / hz, speed = 1, phase = 0, distance = 0;
            StrokeCycle s = {0};
            for (int i = 1; i <= 24 * hz; ++i) {
                strokeBeat(&s, k, stage, i * dt, dt, .28, 0);
                phase += dt * s.cadence * (1.2 + 7.8 * .28);
                double target = strokeThrust(&s, phase, dt, 1);
                double next = strokeSpeed(speed, target, k, stage, dt, 1);
                assert(next >= fmin(speed, target) && next <= fmax(speed, target));
                speed = next;
                distance += speed * dt;
            }
            assert(fabs(distance / 24 - 1) < .06);
            if (previous) assert(fabs(distance - previous) < .12);
            previous = distance;
        }
    }
}

// Sample a real glide, then hold the tail excursion constant to isolate
// the change in pressure from the change in stroke length.
static void checkGlide(int k) {
    StrokeCycle cycle = {0}, glide = {0};
    for (int i = 1; i <= 15 * 12; ++i) {
        strokeBeat(&cycle, k, 2, i / 15., 1. / 15, 0, 0);
        if (cycle.coast > glide.coast) glide = cycle;
    }
    assert(k < 4 ? glide.coast > .8 : glide.coast > .1 && glide.coast < .2);
    StrokeCycle active = glide;
    active.coast = active.finTrim = 0;
    DepthStroke depth = {.stroke = 1};
    StrokePose a = strokePose(&active, depth, 0, 0, 1, 0, 1, 1);
    StrokePose b = strokePose(&active, depth, M_PI, 0, 1, 0, 1, 1);
    StrokePose c = strokePose(&glide, depth, 0, 0, 1, 0, 1, 1);
    StrokePose d = strokePose(&glide, depth, M_PI, 0, 1, 0, 1, 1);
    assert(c.power == a.power && c.pressure > 0 && c.pressure < a.pressure);
    assert(fabs(c.fin - d.fin) < fabs(a.fin - b.fin) && fabs(c.roll) < fabs(a.roll));
    double trim = c.fin + d.fin - a.fin - b.fin;
    assert(k == 0 || k == 2 ? trim < 0 : trim > 0);
    // A turn or reduced motion suppresses the extra fin trim.
    for (int bank = 0; bank <= 1; ++bank) {
        StrokeCycle level = glide;
        level.finTrim = 0;
        StrokePose x = strokePose(&level, depth, 0, bank, 1, 0, 1, bank);
        StrokePose y = strokePose(&glide, depth, 0, bank, 1, 0, 1, bank);
        assert(x.fin == y.fin && y.pressure == 0);
    }
    StrokeCycle other = active;
    strokeThrust(&active, 0, .1, 1);
    strokeThrust(&other, M_PI, .1, 1);
    strokeThrust(&glide, 0, .1, 1);
    assert(glide.effort < active.effort && active.effort > active.wake && active.wake > 0);
    if (k < 4) assert(active.effort > other.effort);
    else assert(fabs(active.effort - other.effort) < 1e-10);
}

static void checkRolledMarkings(void) {
    Pixel pixels[W * H];
    for (int sign = -1; sign <= 1; sign += 2) {
        Breach pose = {.roll = sign > 0 ? 0 : M_PI};
        drawLifeWhale(pixels, 0, 0, -1, 0, 0, 1, pose, (SwimStyle){0}, 2, 0, 0, 0, 0);
        int saddle = 0;
        for (int y = 0; y < H; ++y)
            for (int x = 53; x < 70; ++x) {
                Pixel c = pixels[y * W + x] & 0xffffff;
                if (c != 0x9fa7ac && c != 0x647382) continue;
                assert((30.5 - y) * sign > 0);
                saddle++;
            }
        assert(saddle > 12);

        // The shoulder markings and keepsakes follow the same inversion.
        int tops[W], bottoms[W], count = 0, offset = 0;
        for (int x = 0; x < W; ++x) { tops[x] = 17; bottoms[x] = 43; }
        for (int i = 0; i < W * H; ++i) pixels[i] = 0xff000000;
        LifeArt art = {.stage = 5, .marks = 3, .seed = 17};
        lifeSpots(pixels, art, 1, 1, 0, sign, 33, 90, tops, bottoms);
        for (int i = 0; i < W * H; ++i)
            if (pixels[i] != 0xff000000) {
                count++;
                offset += 30 - i / W;
            }
        assert(count > 40 && offset * sign > count);
    }
}

static void checkBellyRoll(int k) {
    double duration = bellyRollDuration(k);
    assert(duration > 2.4 && duration < 4);
    for (int fps = 15; fps <= 60; fps *= 2) {
        double last = 0;
        for (int frame = 0; frame <= ceil(duration * fps); ++frame) {
            double u = frame / (duration * fps);
            BellyRoll move = bellyRoll(k, u, 0);
            assert(fabs(move.pitch) < .10 && fabs(move.sweep) < 1);
            assert(fabs(move.roll - last) * fps < 3.25);
            if (k < 4) assert(move.roll >= last);
            else assert(fabs(move.roll) < .8);
            if (!frame || u >= 1) assert(move.settle == 0);
            assert(fabs(bellyRoll(k, u, 1).roll) < .2);
            last = move.roll;
        }
        assert(fabs(last - (k < 4 ? M_PI * 2 : 0)) < 1e-10);
    }
    // A hard cruising stroke must leave the belly-up pose undisturbed.
    double roll = -.32, sweep = .14, pressure = -1, power = 1, fin = 1;
    applyBellyRoll(bellyRoll(k, .5, 0), &roll, &sweep, &pressure, &power, &fin);
    assert(fabs(roll - (k < 4 ? M_PI : 0)) < 1e-10);
    assert(fabs(pressure) < .3 && power > 0 && power < 1 && fin < .5);
}

int main(void) {
    checkStrokes();
    checkRolledMarkings();
    for (int i = 0; i < 7; i++)
        checkBuddyTurn(i);
    puts("Checked turns for all seven companions.");
    for (int i = 0; i <= 5; i++) {
        checkBellyRoll(i);
        checkSpine(i);
        checkCruiseSpeed(i);
        checkGlide(i);
        checkMarkings(i);
        checkTurn(i);
        if (i < 4)
            checkRoll(i);
        checkPalette(i);
    }
    puts("Checked 38,880 frames across six species, life stages and seas.");
}
