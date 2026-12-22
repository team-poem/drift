#include "internal.hpp"
namespace drift {
namespace {
double range(double x, double a, double b) {
    return ease((x - a) / (b - a));
}
double pulse(double x, double a, double b, double c) {
    return range(x, a, b) - range(x, b, c);
}
std::string bounds(Rect r) {
    return std::to_string(r.x) + "," + std::to_string(r.y) + "," + std::to_string(r.w) + "," +
           std::to_string(r.h);
}
double sweep(double f) {
    double x = std::min(f, 1 - f), u = unit(x / .18);
    double v = (.18 * u * u * u * (1 - u * .5) + std::max(0., x - .18)) / .82;
    return f <= .5 ? v : 1 - v;
}
double action(Pose &p, double time, int k, bool big, int sign) {
    constexpr double duration[] = {2.702, 3.3, 4.36, 3.72, 2.6, 5.4};
    if (!big || !k || k == 4) {
        if (time >= (big ? duration[k] : 2.334)) return 0;
        leap_pose(&p, time, big, sign);
        if (k == 4) {
            p.pitch *= 1.1;
            p.roll *= .34;
            p.flex *= .71;
        }
        return big ? (k == 4 ? 152 : 164) : 82;
    }
    if (time >= duration[k]) return 0;
    double u = time / duration[k];
    p.weight = range(u, 0, .22) - range(u, .69, 1);
    p.entry = u;
    if (k == 1) {
        double up = pulse(u, .02, .19, .37), coil = pulse(u, .25, .43, .59),
               slap = pulse(u, .45, .60, .82);
        p.lift = pulse(u, .07, .34, .67) - .12 * pulse(u, .59, .71, .84);
        p.pitch = 1.25 * up - .72 * coil + .88 * slap - .24 * pulse(u, .73, .84, 1);
        p.roll = sign * (.52 * up - .74 * coil + .46 * slap);
        p.sweep = .75 * up - .85 * coil + .48 * slap;
        p.flex = .70 * up - .94 * coil + .93 * pulse(u, .49, .59, .74);
        p.kick = up - .84 * coil + 1.2 * slap;
        p.impact = time - 1.97;
        return 108;
    }
    if (k == 2) {
        double arch = pulse(u, 0, .23, .54), plunge = pulse(u, .26, .57, 1);
        p.lift = plunge - .56 * arch;
        p.pitch = .74 * pulse(u, 0, .12, .24) - 1.49 * pulse(u, .19, .39, .57) + pulse(u, .55, .74, 1);
        p.roll = sign * (.42 * arch - .62 * plunge);
        p.flex =
            .76 * pulse(u, 0, .16, .30) - .94 * pulse(u, .23, .37, .52) + .74 * pulse(u, .42, .59, .81);
        p.sweep = -.68 * arch + .68 * plunge;
        p.kick = -.62 * arch + .78 * plunge;
        return -135;
    }
    if (k == 3) {
        double turn = 2 * pi * sweep(unit((u - .12) / .68)), first = pulse(u, .03, .42, .72),
               second = pulse(u, .67, .82, 1);
        p.lift = first + .29 * second;
        p.pitch = .84 * pulse(u, 0, .20, .42) - .74 * pulse(u, .41, .56, .72) + .36 * second;
        p.roll = sign * turn;
        p.sweep = .41 * (1 - std::cos(turn)) - .31 * second;
        p.flex = .46 * std::sin(turn + .78) * p.weight;
        p.kick = .71 * pulse(u, .03, .15, .31) + .5 * second;
        return 84;
    }
    double up = pulse(u, .07, .41, .76), down = pulse(u, .61, .79, 1);
    double turn = pulse(u, .02, .22, .42) - pulse(u, .41, .61, .79), curl = pulse(u, .77, .89, 1);
    p.lift = up - .38 * down;
    p.pitch = .70 * turn + .37 * curl;
    p.roll = sign * (.59 * turn - .28 * down);
    p.flex = .61 * turn - .28 * curl;
    p.sweep = .83 * up - .79 * down;
    p.kick = .51 * turn;
    return 76;
}
} // namespace
void Swim::setup(std::vector<Rect> work, bool force) {
    std::vector<Rect> valid;
    for (auto r : work)
        if (r.w > 0 && r.h > 0) valid.push_back(r);
    if (valid.empty()) valid.push_back({0, 0, 1024, 768});
    bool found = false;
    screen = 0;
    if (!force && !screens.empty()) {
        for (size_t i = 0; i < valid.size(); i++)
            if (valid[i].contains(int(pos.x), int(pos.y))) {
                screen = int(i);
                found = true;
                break;
            }
    }
    screens = std::move(valid);
    links.clear();
    for (int i = 0; i < int(screens.size()); i++)
        for (int j = i + 1; j < int(screens.size()); j++) {
            auto a = screens[i], b = screens[j];
            // Work areas can be inset by a dock on either side of a shared edge.
            for (bool vertical : {false, true}) {
                int a0 = vertical ? a.y : a.x, b0 = vertical ? b.y : b.x;
                int a1 = a0 + (vertical ? a.h : a.w), b1 = b0 + (vertical ? b.h : b.w);
                int gap = std::max(b0 - a1, a0 - b1);
                int low = vertical ? std::max(a.x, b.x) : std::max(a.y, b.y);
                int high = vertical ? std::min(a.x + a.w, b.x + b.w) : std::min(a.y + a.h, b.y + b.h);
                if (gap < 0 || gap > 128 || high - low < 20) continue;
                double inset = std::min(64., (high - low) * .34);
                double center = (low + high) * .5, at = (std::min(a1, b1) + std::max(a0, b0)) * .5;
                std::string aa = bounds(a), bb = bounds(b);
                links.push_back({i, j, vertical, vertical ? Point{center, at} : Point{at, center},
                                 low + inset, high - inset, std::min(aa, bb) + "/" + std::max(aa, bb)});
            }
        }
    auto r = screens[screen];
    if (!found) {
        pos = {r.x + r.w * .33, r.y + r.h * .64};
        yaw = 1;
    }
    from = next = -1;
    crossing = false;
    goal = pos;
    move = -1;
    foodTime = -1;
    food.visible = false;
    hold = 0;
}
void Swim::target(const State &s) {
    auto r = screens[screen];
    auto roll = [&]() { return std::generate_canonical<double, 24>(random); };
    std::vector<int> edges;
    for (int i = 0; i < int(links.size()); i++) {
        auto &l = links[i];
        if (l.from == screen || l.to == screen) edges.push_back(i);
    }
    if (!crossing && !edges.empty() && (from < 0 || roll() < .72)) {
        if (edges.size() > 1)
            edges.erase(
                std::remove_if(edges.begin(), edges.end(),
                               [&](int i) { return links[i].from == from || links[i].to == from; }),
                edges.end());
        auto &link = links[edges[random() % edges.size()]];
        goal = link.middle;
        auto shift = s.shifts.find(link.key);
        auto &across = link.vertical ? goal.x : goal.y;
        across =
            std::clamp(across + (shift == s.shifts.end() ? 0 : shift->second), link.low, link.high);
        next = link.from == screen ? link.to : link.from;
        crossing = true;
        return;
    }
    // Continue well into the new screen before another crossing.
    bool right = pos.x < r.x + r.w * .5;
    goal = {r.x + r.w * (right ? .75 + .17 * roll() : .08 + .17 * roll()),
            r.y + r.h * (s.freeSwim ? .18 + .64 * roll() : .82)};
    crossing = false;
    next = -1;
}
void Swim::dragTo(int x, int y) {
    for (int i = 0; i < int(screens.size()); i++)
        if (screens[i].contains(x, y)) {
            screen = i;
            goal = pos = {double(x), double(y)};
            crossing = false;
            from = next = -1;
            hold = .32;
            foodTime = move = -1;
            food.visible = false;
            break;
        }
}
void Swim::notify(int xp, bool isBonus) {
    if (!xp) return;
    earned = xp + (showXP > 0 && extra == isBonus ? earned : 0);
    showXP = 2.5;
    extra = isBonus;
}
void Swim::drop(bool automatic) {
    if (automatic)
        autoQueued = true;
    else
        queued = true;
}
void Swim::leap(bool high) {
    if (hold <= 0 && move < 0 && foodTime < 0) {
        move = 0;
        big = high;
    }
}
void Swim::makeIcon(const State &s) {
    icon.clear(32, 32);
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    Pose pose{};
    pose.power = 1;
    swimmer(raw, mask, &pose, phase, s.kind, 0, 2, 0, 0, 0, -1);
    blit(icon, raw, 112, 60, 16, 16, .305);
}
void Swim::animate(State &s, Stats stat, double dt) {
    if (screens.empty()) setup({});
    dt = std::clamp(dt, 0., .10);
    age += dt;
    hold -= dt;
    rest -= dt;
    showXP -= dt;
    const int k = s.kind;
    auto r = screens[screen];
    const bool waiting = queued || (autoQueued && rest <= 0);
    if (waiting && crossing && pos.x > r.x + 80 && pos.x < r.x + r.w - 80 && pos.y > r.y + 70 &&
        pos.y < r.y + r.h - 70) {
        crossing = false;
        next = -1;
        goal = pos;
    }
    if (waiting && foodTime < 0 && move < 0 && hold <= 0 && !crossing) {
        bonus = !queued;
        queued = false;
        if (bonus) autoQueued = false;
        foodTime = 0;
        double dir = pos.x < r.x + r.w * .5 ? 1 : -1;
        foodX = pos.x + dir * std::min(176., r.w * .26);
        foodY = r.y + 2;
        meal(food.image, s.grow ? s.region : 0);
    }
    double dx = goal.x - pos.x, dy = goal.y - pos.y;
    if (foodTime < 0 && move < 0 && hold <= 0 && std::hypot(dx, dy) < 5.) {
        if (crossing && next >= 0) {
            from = screen;
            screen = next;
            r = screens[screen];
        }
        target(s);
        dx = goal.x - pos.x;
        dy = goal.y - pos.y;
    }
    static constexpr double speeds[] = {.64, 1., 1.6}, sizes[] = {.74, 1., 1.35},
                            growth[] = {.78, .93, 1.08, 1.25, 1.44, 1.64};
    double smooth = 1 - std::exp(-dt * 4.5);
    load += ((s.react ? unit(stat.cpu) : 0) - load) * smooth;
    int stage = s.grow ? s.active().stage() : 2;
    double scale =
        (s.grow ? growth[stage] : 1.03) * sizes[s.size] * (1 + (s.react ? .13 * unit(stat.memory) : 0));
    double bob = std::sin(age * .48) * 4 + std::sin(phase - .5) * 1.6;
    if (foodTime >= 0) {
        foodTime += dt;
        double landing = std::min(r.y + r.h * .82, std::max(pos.y, r.y + r.h * .36));
        foodY = mix(r.y + 4., landing, ease(foodTime / 2.4));
        food.visible = true;
        food.x = int(foodX) - 18;
        food.y = int(foodY) - 18;
        dx = foodX - pos.x;
        dy = foodY - (pos.y + bob);
    }
    static constexpr double turnTime[] = {1.9, 1.65, 2.08, 1.60, 1.72, 2.16};
    double yawTarget = dx > 2 ? 1 : dx < -2 ? 0 : (yaw >= .5 ? 1 : 0);
    double change = dt / (foodTime >= 0 ? .85 : turnTime[k]);
    if (move < 0 || (yaw > 0 && yaw < 1)) yaw += std::clamp(yawTarget - yaw, -change, change);
    double angle = pi * sweep(yaw);
    angle += .052 * std::sin(2 * angle);
    double heading = -std::cos(angle), bank = std::sin(angle);
    int sign = yaw > .5 ? 1 : -1;
    double distance = std::max(.01, std::hypot(dx, dy));
    double factor = foodTime >= 0 ? ease((foodTime - .45) / 1.7) : 1;
    double ascent = std::clamp(-dy / distance, -1., 1.);
    double targetPitch = std::asin(ascent) * .53;
    pitch += (targetPitch - pitch) * (1 - std::exp(-dt * 3));
    double tempo[] = {.96,  1.09 + .25 * ease((std::sin(1.41 * age) + .2) / 1.17),
                      .85,  1.08 + .11 * std::sin(age * 1.79),
                      1.21, .74};
    double coast = k >= 4 ? .08
                          : ease((std::sin(age * (k == 2 ? .78 : .99)) - .18) * 1.3) *
                                (k == 2 ? .53 : .27) * (1 - load);
    phase += dt * tempo[k] * (1 - coast + .12 * bank + .13 * ascent) * (3.2 + load * 4.2);
    double targetSpeed =
        (36 + load * 68) * speeds[s.pace] * (1 - coast * .45 + .05 * std::cos(2 * phase));
    if (foodTime >= 0) targetSpeed = std::clamp(distance * 2., 78., 285.) * factor;
    velocity += (targetSpeed - velocity) * smooth;
    if (hold <= 0) {
        double step = std::min(distance, velocity * dt);
        double stride = move >= 0 ? .36 : 1.;
        // Steer through the front view. Only reverse after the nose has followed the curve.
        double horizontal = heading * std::abs(dx / distance) * step * stride;
        double vertical = dy / distance * step * stride;
        if (foodTime >= 0) {
            vertical *= factor;
            horizontal *= factor;
        }
        pos.x += horizontal;
        pos.y += vertical;
        // A crossing can start outside the next work area (a taskbar or
        // dock). Do not snap to an inset as the screen index changes.
        if (!crossing && dx * horizontal < 0) {
            double edge = horizontal > 0 ? r.x + r.w - pos.x : pos.x - r.x;
            pos.x -= horizontal * (1 - ease(edge / 76.));
        }
    }
    Pose pose{};
    pose.impact = -1;
    double lift = 0;
    if (move >= 0) {
        move += dt;
        double height = action(pose, move, k, big, sign);
        if (height == 0) move = -1;
        lift = pose.lift * height * std::min(1., scale);
        double room = lift > 0 ? pos.y - r.y : r.y + r.h - pos.y;
        lift *= unit((room - 42) / std::max(1., std::abs(height)));
    }
    pose.front = bank;
    pose.slip = bank * (yawTarget > .5 ? 1 : -1) * (yaw > .5 ? -1 : 1);
    pose.power = 1 - (coast + .25 * bank) * (1 - pose.weight);
    pose.curl = .22 * pitch;
    pose.fin =
        (.36 * pitch + (k >= 4 ? .10 : .35) * std::sin(phase - 1.6) + .22 * bank) * (1 - pose.weight);
    pose.nod = k == 3 ? std::sin(age * .91) * (1 - pose.weight) : 0;
    double tilt =
        -sign *
        ((pitch + .05 * std::cos(age * .46) - .03 * std::sin(phase)) * (1 - pose.weight) + pose.pitch) *
        std::abs(heading);
    double cx = pos.x, cy = pos.y + bob - lift;
    if (foodTime >= 0) {
        double noseX = cx + heading * scale * (k >= 4 ? 47 : 42) * std::cos(tilt);
        double noseY = cy + heading * scale * 42 * std::sin(tilt);
        if (foodTime > 1.6 && std::hypot(foodX - noseX, foodY - noseY) < 16 * scale + 6) {
            notify(bonus ? s.catchFood() : s.play(), bonus);
            foodTime = -1;
            food.visible = false;
            if (bonus) rest = 45;
            goal = pos;
        } else if (foodTime >= 9) {
            foodTime = -1;
            food.visible = false;
            goal = pos;
        }
    }
    int w = int(std::ceil(115 * scale)) * 2, h = int(std::ceil(84 * scale)) * 2;
    body.x = int(std::round(cx)) - w / 2;
    body.y = int(std::round(cy)) - h / 2;
    body.visible = true;
    auto &im = body.image;
    im.clear(w, h);
    bool clickable = s.click && move < 0;
    if (clickable)
        body.hits.assign(w * h, 0);
    else
        body.hits.clear();
    int friends = s.grow ? s.friends() & ~s.dismissed : 0;
    for (int i = 0; i < 7; i++)
        if (friends & (1 << i)) {
            Color friendPixels[40 * 28];
            double a = age * (.84 + .06 * i) + i * 2.39;
            double t = 2 * pi * i / 7 + .26 * std::sin(a);
            double gap = 1 + .08 * std::sin(a * 1.21);
            double ox = std::cos(t) * 79 * gap, oy = std::sin(t) * 47 * gap;
            double arc = tilt * .46 + .12 * std::sin(a);
            double bx = ox * std::cos(arc) - oy * std::sin(arc),
                   by = ox * std::sin(arc) + oy * std::cos(arc);
            double turn = std::clamp(heading + bank * .16 * std::sin(a), -1., 1.);
            companion(friendPixels, companionID[i], phase * (.8 + i * .09) + i, turn);
            blit(im, friendPixels, 40, 28, w / 2 + int(scale * bx), h / 2 + int(scale * by),
                 .78 * scale, arc);
        }
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    swimmer(raw, mask, &pose, phase, k, load, stage, s.grow ? s.region % 6 : 0, s.active().dye,
            s.active().hat, k < 4 && move < 0 ? (std::fmod(age, 19.) - 12) / 1.45 : -1.);
    blit(im, raw, 112, 60, w / 2, h / 2, scale, tilt, sign > 0, clickable ? &body : nullptr, mask);
    if (pose.impact >= 0 && pose.impact < .86) {
        Color sprayPixels[180 * 92];
        spray(sprayPixels, pose.impact, big);
        blit(im, sprayPixels, 180, 92, w / 2, h / 2 - int(scale * 16), scale * .85);
    }
    if (showXP > 0 && s.grow) {
        int level = s.active().level();
        double pct = level == 100 ? 1
                                  : (s.active().xp - threshold(level)) /
                                        double(threshold(level + 1) - threshold(level));
        notice(im, earned, pct, extra);
    }
}
} // namespace drift
