#include "internal.hpp"

namespace drift {
namespace {
double pulse(double t, double a, double b, double c) {
    return ease((t - a) / (b - a)) - ease((t - b) / (c - b));
}
double trickDuration(int trick, int kind) {
    constexpr double seconds[] = {0, 2.7, 1.8, 0, 4.2, 3, 6, 3, 4.2, 4.2};
    if (trick == 3) return bellyRollDuration(kind);
    if (trick == 5 || trick == 8 || trick == 9) {
        double extra = trick == 8 ? .38 : trick == 9 ? .8 : 0;
        return std::max(seconds[trick], movement::duration(kind, true) + extra);
    }
    return seconds[trick];
}

struct Ink {
    Image &image;
    double scale;
    int direction;
    void mark(double x, double y, Color c, double size = 1) const {
        int n = std::max(1, int(std::round(scale * size)));
        int px = image.w / 2 + int(std::round(scale * direction * x));
        int py = image.h / 2 + int(std::round(scale * y));
        block(image, px - n / 2, py - n / 2, n, n, c);
    }
    void sparkle(double x, double y, Color color) const {
        mark(x, y, 0xffffff);
        for (int i : {-1, 1}) {
            mark(x + i, y, color);
            mark(x, y + i, color);
            mark(x, y + 2 * i, color);
        }
    }
    void bubble(double x, double y, double r) const {
        if (r < .3) return;
        for (int i = 0; i < 8 * r; i++) {
            double a = pi * i / (4 * r);
            double dx = std::cos(a), dy = std::sin(a);
            mark(x + dx * r, y + dy * r, dx + dy < 0 ? 0xf1ffff : 0x60c6e1);
        }
        if (r >= 2.7) mark(x - 1, y - 1, 0xf3ffff);
    }
    void fish(double x, double y, double t, bool gold) const {
        double tail = std::sin(t * 16);
        for (int i = -8; i <= 7; i++) {
            constexpr int radii[] = {3, 2, 1, 0, 1, 1, 2, 2, 3, 3, 3, 3, 2, 2, 1, 0};
            for (int row = -radii[i + 8]; row <= radii[i + 8]; row++) {
                Color c = gold ? (row < 0 ? 0xf78c4e : 0xffdb7e) : (row < 0 ? 0x47aacc : 0x99e5fa);
                mark(x + i, y + row + std::max(0, -4 - i) * .4 * tail, row ? c : 0xf2ffff);
            }
        }
        mark(x + 4, y - 1, 0x122034, 1.5);
    }
};

void heart(Image &im, int x, int y, int n) {
    constexpr int rows[] = {0x36, 0x7f, 0x7f, 0x3e, 0x1c, 0x08};
    for (int j = 0; j < 6; j++)
        for (int i = 0; i < 7; i++)
            if (rows[j] & (1 << i))
                block(im, x + (i - 3) * n, y + j * n, n, n,
                      j == 1 && i == 1 ? 0xffdbe3
                      : j < 3          ? 0xff799b
                                       : 0xf55884);
}
void scoreboard(Image &im, int score, int seconds, bool hunt, bool ring) {
    constexpr int digits[][5] = {{7, 5, 5, 5, 7}, {2, 6, 2, 2, 7}, {7, 1, 7, 4, 7}, {7, 1, 7, 1, 7},
                                 {5, 5, 7, 1, 1}, {7, 4, 7, 1, 7}, {7, 4, 7, 5, 7}, {7, 1, 2, 2, 2},
                                 {7, 5, 7, 5, 7}, {7, 5, 7, 1, 7}};
    auto number = [&](int x, int value, Color c) {
        for (char d : std::to_string(value)) {
            for (int j = 0; j < 5; j++)
                for (int i = 0; i < 3; i++)
                    if (digits[d - '0'][j] & (4 >> i)) block(im, x + i * 2, 10 + j * 2, 2, 2, c);
            x += 8;
        }
    };
    int x = im.w / 2 - (seconds ? 43 : 23);
    block(im, x, 4, seconds ? 86 : 46, 22, 0x0c2940, 9);
    if (ring) {
        block(im, x + 6, 9, 12, 12, 0x62e5ee, 6);
        block(im, x + 8, 11, 8, 8, 0x0c2940, 4);
    } else if (hunt) {
        block(im, x + 9, 11, 10, 8, 0xffb467, 4);
        block(im, x + 6, 12, 4, 6, 0xffda83);
        block(im, x + 15, 13, 2, 2, 0x142f44);
    } else
        heart(im, x + 12, 9, 2);
    number(x + 24, score, 0xffffff);
    if (!seconds) return;
    block(im, x + 46, 9, 12, 12, 0x74ebdc, 6);
    block(im, x + 51, 11, 2, 5, 0x0c2940);
    block(im, x + 52, 14, 4, 2, 0x0c2940);
    number(x + 63, seconds, seconds <= 5 ? 0xffc977 : 0x74ebdc);
}
} // namespace

void Swim::poseMove(Pose &pose, Point &p, double &angle, double dt, int kind) {
    double u = unit(trickTime / trickDuration(trick, kind));
    double q = std::sin(pi * u);
    int sign = yaw > .5 ? 1 : -1;
    Rect r = screens[screen];
    switch (trick) {
    case 1:
    case 7:
        angle -= sign * q * .34;
        p.y -= 8 * q;
        break;
    case 2: {
        TailBeat beat = tailBeat(kind, u);
        pose.weight = beat.weight;
        pose.roll = beat.roll;
        pose.flex = beat.flex;
        pose.kick = beat.kick;
        pose.sweep = beat.sweep;
        angle -= sign * beat.pitch;
        p.y -= limitLift(-chestPivot(beat.pitch, scale, u), p.y - r.y - 36 * scale,
                         r.y + r.h - p.y - 30 * scale);
        break;
    }
    case 3: {
        auto roll = bellyRoll(kind, u, reduced);
        applyBellyRoll(roll, &pose.roll, &pose.sweep, &pose.pressure, &pose.power, &pose.fin);
        angle -= sign * roll.pitch;
        break;
    }
    case 4: {
        if (hasCursor && r.contains(int(cursor.x), int(cursor.y))) {
            double dx = cursor.x - orbit.x, dy = cursor.y - orbit.y;
            double follow = unit(dt * 720 / std::max(1., std::hypot(dx, dy)));
            orbit.x += follow * dx;
            orbit.y += follow * dy;
        }
        double a = 2 * pi * ease(u);
        double mx = std::min(56 * scale, r.w * .4), my = std::min(37 * scale, r.h * .4);
        double x = std::clamp(orbit.x + 82 * std::cos(a), r.x + mx, r.x + r.w - mx);
        double y = std::clamp(orbit.y - 63 * std::sin(a), r.y + my, r.y + r.h - my);
        double f = ease(u / .28) * ease((1 - u) / .28);
        p = {mix(p.x, x, f), mix(p.y, y, f)};
        angle -= .4 * sign * std::cos(a) * f;
        break;
    }
    case 5:
        pose.roll += .32 * q * std::sin(4 * pi * u);
        break;
    case 9:
        p.y += pulse(trickTime, 0, .8, 1.48) * std::clamp(r.y + r.h - p.y - 20 * scale, 0., 40 * scale);
        break;
    }
    if (u >= 1) trick = 0;
}

void Swim::effects(const State &s, const Pose &pose, double angle, int sign, bool foreground) {
    auto &im = body.image;
    Ink art{im, scale, sign};
    const int k = s.kind;
    double u = move / movement::duration(k, big);
    auto splash = [&](double elapsed, double x, double y, double size) {
        if (elapsed < 0 || elapsed >= .86) return;
        Color pixels[180 * 92];
        spray(pixels, elapsed, big);
        blit(im, pixels, 180, 92, im.w / 2 + int(x * scale * sign),
             im.h / 2 + int((y - 24 * size) * scale), scale * size);
    };
    if (move >= 0 && big && k == 3 && u > .025 && u < .9) {
        double cx = 72 - 154 * movement::sweep(unit((u - .11) / .73));
        double cy = -18 + 24 * ease((u - .14) / .26) - 29 * ease((u - .46) / .38);
        double r = 13 + 24 * ease((u - .03) / .3) + 7 * ease((u - .55) / .29);
        for (int i = 0; i < 196; i++) {
            double a = pi * i / 98;
            if ((std::cos(a) > 0) != foreground) continue;
            double wave = std::sin(6 * a - 14 * u);
            art.mark(cx - r * (.47 * std::cos(a) - .17 * std::sin(a)) - wave,
                     cy + (r + wave) * std::sin(a), std::cos(a * 7 + 11 * u) > 0 ? 0xefffff : 0x83deff);
            if (i % 13 == 0) art.bubble(cx - 16 * std::cos(a), cy + 33 * std::sin(a) - 9 * u, 2);
        }
    }
    if (!foreground) {
        if (trick == 6)
            for (int i = 0; i < 5; i++)
                art.fish(47 - 21 * i - 9 * std::cos(2 * trickTime), -27 + 5 * std::sin(age * 5 + i),
                         age + i, i % 2 == 0);
        if (move < 0 || !big) return;
        if (!reduced && u > 0 && u < 1) {
            Color trail[224 * 160] = {};
            wake(trail, k, u, pose.pitch);
            blit(im, trail, 224, 160, im.w / 2, im.h / 2, scale, 0, sign > 0);
        }
        if (k == 0) splash(move - .41, -23, 36 + 24 * std::max(0., pose.lift), .64);
        if (k == 1) {
            splash(move - 1.88, -33, 23 + 15 * pose.lift, .82);
        }
        if (k == 2 && u > .17 && u < .77) {
            double sink = ease((u - .25) / .32),
                   strength = ease((u - .17) / .18) - ease((u - .51) / .26);
            for (int arm = 0; arm < 4; arm++) {
                for (int j = 0; j < 190; j++) {
                    double q = j / 190., a = q * 4.18 - 19 * u + arm * pi / 2;
                    double r = (10 + 50 * q) * strength;
                    double x = -11 - 24 * sink - r * std::cos(a);
                    double y = 30 - 79 * sink + .235 * r * std::sin(a) + 28 * (1 - q) * (1 - q);
                    art.mark(x, y, arm % 2 ? 0x4abadd : 0x9deafa);
                    if (j % 41 == 0) art.bubble(x, y, 2 * strength);
                }
            }
        }
        double jaw = (k == 4 ? 48 : 50);
        double px = jaw * std::cos(angle), py = sign * jaw * std::sin(angle) + 4;
        if (k == 4 && move > .06 && move < 1.5) {
            double rush = ease((move - .23) / .62), escape = ease((move - .44) / .73);
            if (move < .88) art.fish(mix(91, px, rush), mix(-41, py, rush), move, true);
            for (int i : {-1, 1})
                art.fish(91 - 6 * i - escape * (118 + 36 * i),
                         -41 + 14 * i + escape * (53 + 31 * i) - 13 * std::sin(pi * escape), move + i,
                         false);
        }
        if (k == 5 && u > .02 && u < .98) {
            for (int stream = 0; stream < 4; stream++) {
                for (int i = 0; i < 120; i++) {
                    double wave = .06 * i - phase + stream;
                    if (std::sin(wave * 2.3) > .04)
                        art.mark(34 - i * 1.13,
                                 (stream % 2 ? 1 : -1) * (20 + stream / 2 * 6) + 6 * std::sin(wave) -
                                     pose.pitch * 22,
                                 stream < 2 ? 0x71ebd9 : 0x4abadd);
                }
            }
            for (int i = 0; i < 105; i++) {
                double t = (u - .05 - i * .00665) / .21;
                if (t < 0 || t > 1) continue;
                double q = 1 - t * t;
                double dx = std::sin(7 * t + i) * 6 * q;
                double x = mix(px, 104, q) + dx, y = mix(py, (i * 43 % 83) - 41, q) + dx;
                Color c = i % 3 == 0 ? 0xffcd70 : i % 3 == 1 ? 0x71ebd9 : 0xfda47d;
                if (i % 5 == 0)
                    art.sparkle(x, y, c);
                else
                    art.mark(x, y, c, 2);
            }
        }
        return;
    }
    if (move >= 0) splash(pose.impact, 12, -6, .85);
    if (trick == 1 || trick == 2 || trick == 7 || trick == 9) {
        double q = trick == 2 ? (trickTime - 1.07) * 1.8 : trickTime * .49;
        for (int i = 0; q > 0 && i < 22; i++) {
            double a = 2 * pi * i / 22, radius = 4 + 11 * q;
            double x = (trick == 2 ? -36 : 29) + radius * std::cos(a);
            double y = (trick == 2 ? 14 : -9) - 23 * q + .54 * radius * std::sin(a);
            if (trick == 7 && k >= 4) {
                x = 8 - 59 * q + i * 2.4;
                y += 9 * std::sin(age * 4 + a);
            }
            art.bubble(x, y, i % 4 ? 1 : 2.2);
        }
    }
    if (spark > 0 && idle && !typing && !pressed && !focused && !reduced)
        for (int i = 0; i < 10; i++) {
            double a = i * 2.4, radius = 26 + 39 * (1 - spark / 3);
            if (std::sin(age * 8 + a) > -.4)
                art.sparkle(radius * std::cos(a), .65 * radius * std::sin(a), 0xffefb4);
        }
    if (love > 0)
        for (int i = -1; i <= 1; i++) {
            double q = 1 - love / (game ? (game == 3 ? .72 : .60) : 1.35);
            heart(im, im.w / 2 + int(scale * (sign * 18 + 16 * i + 3 * std::sin(age * 5 + i))),
                  im.h / 2 - int(scale * (24 + 34 * q - 6 * std::abs(i))), i ? 1 : 2);
        }
    if (game || result > 0)
        scoreboard(im, score, game ? int(std::ceil(remaining)) : 0, game ? game == 6 : resultHunt,
                   game ? game == 7 : resultRing);
}

namespace {
struct Response {
    double arc, spread, tilt;
};
Response echo(const Swim &v, int kind, double delay) {
    if (v.reduced || (v.move < 0 && !v.trick)) return {};
    double progress = v.move >= 0 ? v.move / movement::duration(kind, v.big)
                                  : v.trickTime / trickDuration(v.trick, kind);
    double u = unit((progress - delay) / (1 - delay));
    double crest = pulse(u, 0, .46, 1), wave = std::sin(2 * pi * u) * std::sin(pi * u);
    if ((v.move >= 0 && v.big && kind == 1) || v.trick == 2) {
        double kick = pulse(u, .38, .58, .85);
        return {.27 * crest - .53 * kick, .32 * kick - .07 * crest, kick * .6 - .32 * crest};
    }
    if ((v.move >= 0 && v.big && kind == 3) || v.trick == 3)
        return {v.spin * .84 * crest, .12 * wave, v.spin * .48 * wave};
    if ((v.move >= 0 && kind == 5) || v.trick == 4) {
        double sway = std::sin(3 * pi * u) * crest;
        return {v.spin * .4 * sway, .13 * wave, .35 * sway};
    }
    if (v.move >= 0) {
        if (v.big && kind == 2) return {.55 * wave, .26 * crest, -.62 * wave};
        if (kind == 4) {
            double burst = pulse(u, .19, .4, .7);
            return {.45 * burst - .18 * crest, .29 * burst, .59 * wave};
        }
        return {-.38 * wave, .11 * crest + .22 * pulse(u, .5, .69, .91), .78 * wave};
    }
    double bounce = std::sin((v.trick == 6 ? 6 : 3) * pi * u) * crest;
    return {.16 * bounce, .15 * bounce, .24 * bounce};
}
} // namespace

void Swim::drawVisitors(State &s, Color *pixels, double front) {
    if (ambient.active || foodTime >= 0 || !nearbyLife) return;
    double time = encounterTime(party.idle, party.seed, s.region);
    if (time < 0) return;
    int sighting = paintEncounter(pixels, s.region, s.kind, time, front);
    if (sighting && !(s.sightings & sighting)) {
        s.sightings |= sighting;
        dirty = true;
    }
}

void Swim::shoal(State &s, double heading, double tilt, double dt, bool quiet) {
    Image &im = body.image;
    int cx = im.w / 2, cy = im.h / 2;
    auto fadeSprite = [](auto &pixels, double alpha) {
        if (alpha >= 1) return;
        unsigned factor = unsigned(alpha * 255);
        constexpr unsigned mask = 0x00ff00ff;
        for (auto &pixel : pixels)
            pixel = (((pixel & mask) * factor >> 8) & mask) |
                    ((((pixel >> 8) & mask) * factor) & ~mask);
    };
    double visitor = nearbyLife && s.region < SeaCoast
                         ? encounterVisitorOpacity(party.idle, party.seed, s.region) : 0;
    if (visitor > 0) {
        double a = age * .49 + s.region;
        Color raw[40 * 28];
        companion(raw, companionID[s.region], age * 3, std::cos(a));
        fadeSprite(raw, visitor);
        blit(im, raw, 40, 28, cx + int(84 * scale * std::sin(a)),
             cy + int(scale * (-44 + 7 * std::sin(3 * a))), std::clamp(.74 * scale, .6, 1.1));
    }
    int invited = s.grow ? s.friends() & ~s.dismissed & (s.harbor[SeaReturn] ? ~1 : ~0) : 0;
    bool partner = s.grow && s.partner >= 0 && s.partner < int(s.pod.size()) && s.partner != s.index;
    bool duet = s.grow && trick == 8;
    partyGather(&party, partner || duet ? 128 : invited, quiet, duet && !focused, dt);
    int arrivals = schoolArrivals(&party, quiet && !duet ? (partner ? 128 : invited) : 0);
    if (arrivals) {
        if (s.rememberSwim(arrivals)) dirty = true;
        for (int slot = 0; slot < 8; ++slot)
            if (arrivals & (1 << slot)) schoolVisit(&party, slot, s.visitDays(slot));
    }
    bool cruise = quiet && !reduced && !game && !trick && move < 0 && foodTime < 0 &&
                  !ambient.active && !ocean.breathing && look < .05;
    schoolStep(&socialSwim, &party, oceanTemper(s.grow ? s.active().seed : 0), heading, dt, cruise);
    bool family = (party.mask & 128) && (partner || duet);
    invited = party.mask & 127;
    const double clock = age - party.slowTime;
    // Animate offsets relative to the leader. An abrupt turn or a new route
    // must never leave a companion on another monitor.
    auto follow = [&](int id, Point aim, double lag, double angle) -> Follower & {
        auto &f = followers[id];
        double dx = aim.x - f.offset.x, dy = aim.y - f.offset.y;
        double fraction = std::min(1 - std::exp(-dt / (.065 + lag * .21)), dt * std::max(74., 121 * scale) /
                                                               std::max(.001, std::hypot(dx, dy)));
        if (!f.visible) fraction = 1;
        f.offset.x += dx * fraction;
        f.offset.y += dy * fraction;
        if (id == 7) f.yaw += (yaw - f.yaw) * (f.visible ? 1 - std::exp(-dt / lag) : 1);
        f.pitch += (angle - f.pitch) * (f.visible ? 1 - std::exp(-dt * 12) : 1);
        f.visible = true;
        return f;
    };
    double widths[8]{};
    if (family) {
        const auto &p = partner ? s.pod[s.partner] : s.active();
        int species = partner ? p.species : s.kind;
        if (partner) {
            bool leads = p.form == s.active().form ? s.partner < s.index : p.form > s.active().form;
            schoolLesson(&socialSwim, &party, leads, cruise && std::abs(heading) > .96);
        }
        double width = widths[7] = std::clamp(60.48 * scale, 42., 82.);
        auto response = echo(*this, s.kind, .09);
        double arc = reduced ? 0 : .16 * std::sin(clock * .83) + .30 * response.arc;
        double trail = -(.32 + arc) * 112 * scale * heading;
        double gap = .38 * (60 * scale + width * 60 / 112) + 5;
        double lean = reduced ? 0 : std::clamp(tilt, -1.4, 1.4);
        Pose pose{};
        pose.power = 1;
        pose.impact = -1;
        if (!reduced && move >= 0) {
            double u = unit((move / movement::duration(s.kind, big) - .065) / .935);
            movement::action(pose, u * movement::duration(species, big), species, big, int(spin));
        }
        double pitch = .72 * std::clamp(tilt, -.6, .6) * (1 - pose.weight) -
                       heading * (pose.pitch + .4 * response.tilt + socialSwim.echoTilt);
        if (!followers[7].visible || partnerCycle.species != species) {
            partnerPhase = -1.3;
            partnerCycle = {};
            partnerDepth = {};
        }
        auto &f = follow(7,
                         {trail * std::cos(lean) - gap * std::sin(lean),
                          trail * std::sin(lean) + gap * std::cos(lean)},
                         .14, pitch);
        int stage = partner ? p.stage() : 0;
        double turn = pi * movement::sweep(f.yaw);
        turn += .052 * std::sin(2 * turn);
        pose.front = std::sin(turn);
        pose.slip = turnDrive * pose.front * (f.yaw > .5 ? -1 : 1);
        strokeBeat(&partnerCycle, species, stage, clock + 1.7, dt, load, pose.front);
        strokeFollow(&partnerCycle, depth.angle, pose.front, dt);
        partnerDepth = depthStroke(partnerDepth, species, depth.angle, dt);
        double tempo = stage == 0 ? 1.36 : stage == 1 ? 1.16 : stage == 2 ? 1 : .82;
        constexpr double speeds[] = {.65, 1, 1.4};
        double rate = partnerCycle.cadence * tempo * (s.react ? 1.2 + 7.8 * load : 2) *
                      std::sqrt(speeds[s.pace]) * (1 - .78 * waterEase(party.rest));
        partnerPhase += std::min(pi / 4, dt * rate);
        double t = strokePhase(species, partnerPhase + socialSwim.echoBeat, reduced ? 0 : 1 - pose.weight);
        auto spine = strokePose(&partnerCycle, partnerDepth, t, pose.front, -std::cos(turn),
                                turnDrive, 1 - pose.weight, !reduced);
        pose.power = spine.power;
        pose.pressure = spine.pressure;
        pose.curl = spine.curl;
        pose.fin = spine.fin;
        pose.nod = spine.nod;
        pose.roll += spine.roll;
        pose.kick += spine.kick;
        pose.flex += spine.flex;
        pose.sweep += spine.sweep;
        if (!reduced && move < 0 && trick == 3) {
            double u = (trickTime / bellyRollDuration(s.kind) - .08) / .92;
            applyBellyRoll(bellyRoll(species, u, 0), &pose.roll, &pose.sweep,
                           &pose.pressure, &pose.power, &pose.fin);
        }
        Color raw[112 * 60];
        uint8_t mask[112 * 60];
        swimmer(raw, mask, &pose, t, species, load,
                stage, p.route, partner ? p.dye : 0, partner ? p.hat : 0, -1, p.seed,
                0, s.skin, partner ? p.markingProgress().count : 0);
        fadeSprite(raw, partyOpacity(&party, 7));
        blit(im, raw, 112, 60, cx + int(f.offset.x), cy + int(f.offset.y), width / 112, f.pitch,
             f.yaw > .5);
    } else
        followers[7].visible = false;

    double unit = std::clamp(28 * scale, 19., 32.);
    double rangeX = 58.24 * scale + 1.08 * unit;
    double rangeY = std::max(29.4 * scale + 1.06 * unit, 53.76 * scale * std::abs(std::sin(tilt)) + .72 * unit);
    auto confine = [&](Point &p, double size) {
        double limit = std::max(1., std::hypot(p.x / rangeX, p.y / rangeY));
        p.x = std::clamp(p.x / limit, -cx + .6 * size, cx - .6 * size);
        p.y = std::clamp(p.y / limit, -cy + .55 * size, cy - .55 * size);
    };
    double facings[7]{}, beats[7]{};
    for (int i = 0; i < 7; i++) {
        int id = companionID[i];
        if (!(invited & (1 << i))) {
            if (followers[id].visible) followers[id] = {};
            continue;
        }
        auto g = friendGait(id);
        double t = clock + id * 2.3;
        double size = widths[id] = unit * g.size;
        auto action = echo(*this, s.kind, g.lag * .48);
        auto &swimmer = followers[id];
        swimmer.yaw += (yaw - swimmer.yaw) * (swimmer.visible ? 1 - std::exp(-dt / g.lag) : 1);
        double facing = -std::cos(pi * movement::sweep(swimmer.yaw));
        double bearing = g.bearing + .44 * facing + (family ? g.opening : 0);
        double slope = .60 * std::tanh(-tilt / .60);
        swimmer.glide += (slope - swimmer.glide) *
                         (swimmer.visible ? 1 - std::exp(-dt / (.055 + g.lag * .62)) : 1);
        double reach = g.radius, lean = swimmer.glide;
        double nod = 0;
        SchoolStroke exchange{};
        if (!reduced) {
            auto path = companion_path(id, t, clock * g.beat + id);
            bearing += path.arc + action.arc * facing + .71 * lean;
            reach += path.reach + action.spread;
            nod = -(action.tilt + path.tilt) * facing - .83 * lean;
            double outside = std::cos(g.bearing) * (turnGoal ? 1 : -1) * std::sin(pi * movement::sweep(yaw));
            double strike = move >= 0 && big && s.kind == 1 ? move / movement::duration(1, true)
                            : trick == 2 ? trickTime / trickDuration(2, s.kind) : 0;
            double delay = g.lag * .48;
            double kick = pulse((strike - delay) / (1 - delay), .46, .65, .97);
            auto social = partyStroke(&party, i, clock, facing, outside, kick,
                                      bubbleUntil > 0 ? age - bubbleUntil + .55 : -1, ambient.frame.play);
            exchange = schoolStroke(&socialSwim, i, id, facing, slope, swimmer.glide);
            bearing += social.arc + exchange.arc;
            reach += social.reach + exchange.reach;
            nod -= (social.tilt + exchange.tilt) * facing;
            double surge = game || foodTime >= 0 ? std::tanh(std::hypot(pursuit.x, pursuit.y) / 275) : 0;
            swimmer.wake += (surge - swimmer.wake) * (1 - std::exp(-dt / (g.lag + .08)));
            bearing += swimmer.wake * .17 * std::sin(bearing) * facing;
            reach -= .05 * swimmer.wake;
        }
        double rx = 48 * scale + .78 * unit, ry = 20 * scale + .82 * unit;
        Point p{rx * std::cos(bearing) * reach - 4 * scale * facing, -ry * std::sin(bearing) * reach};
        if (!reduced && swimmer.visible) {
            double rise = std::tanh((p.y - swimmer.offset.y) / (.22 * ry));
            swimmer.rise += (rise - swimmer.rise) * (1 - std::exp(-dt * 10));
            nod += .24 * swimmer.rise * facing;
        }
        auto separate = [&](int other) {
            auto q = followers[other].offset;
            double dx = p.x - q.x, dy = p.y - q.y;
            double gap = std::hypot(dx, 1.5 * dy) / ((widths[other] + size) * .5 + 1);
            if (gap > .001 && gap < 1) {
                p.x += dx * (1 / gap - 1);
                p.y += dy * (1 / gap - 1);
            }
        };
        if (family) separate(7);
        for (int j = 0; j < i; j++)
            if (invited & (1 << j)) separate(companionID[j]);
        double c = std::cos(tilt), sn = std::sin(tilt);
        double gap = std::hypot((p.x * c + p.y * sn) / (50 * scale + .5 * size),
                                (p.y * c - p.x * sn) / (21 * scale + .4 * size));
        if (gap > .001 && gap < 1) {
            p.x /= gap;
            p.y /= gap;
        }
        confine(p, size);
        double previous = swimmer.visible ? swimmer.offset.x : p.x;
        auto &f = follow(id, p, g.lag, id == 0 ? .36 * nod : nod);
        double lateral = (f.offset.x - previous) / std::max(.001, dt);
        double direction = reduced ? facing : schoolFacing(&socialSwim, i, facing, lateral, velocity, dt);
        facings[id] = direction * (1 - exchange.glance);
        beats[id] = clock * g.beat + id + (reduced ? 0 : action.tilt + exchange.beat + .65 * f.wake);
        // Two clear destinations can still have crossing paths. Split the
        // correction so the faster animal slides past instead of stopping.
        for (int j = 0; j < i; ++j) {
            int other = companionID[j];
            if (!(invited & (1 << j))) continue;
            auto &q = followers[other].offset;
            double dx = f.offset.x - q.x, dy = f.offset.y - q.y;
            double gap = std::hypot(dx, dy / .7) / ((size + widths[other]) * .5);
            if (gap < .001 || gap >= 1) continue;
            double share = schoolShare(&party, i, j);
            double a = share * (1 / gap - 1), b = (1 - share) * (1 / gap - 1);
            f.offset.x += dx * a;
            f.offset.y += dy * a;
            q.x -= dx * b;
            q.y -= dy * b;
        }
    }
    for (int i = 0; i < 7; ++i) {
        if (!(invited & (1 << i))) continue;
        int id = companionID[i];
        double size = widths[id];
        auto &f = followers[id];
        confine(f.offset, size);
        Color raw[40 * 28];
        companion(raw, id, beats[id], facings[id]);
        fadeSprite(raw, partyOpacity(&party, i));
        blit(im, raw, 40, 28, cx + int(f.offset.x), cy + int(f.offset.y), size / 40, f.pitch);
    }
}
} // namespace drift
