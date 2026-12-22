#include "internal.hpp"
namespace drift {
namespace movement {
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
double duration(int k, bool big) {
    constexpr double seconds[] = {2.702, 3.3, 4.36, 3.72, 2.6, 5.4};
    return big ? seconds[k] : k == 4 ? 1.96 : k == 5 ? 2.45 : 2.334;
}
double action(Pose &p, double time, int k, bool big, int sign) {
    if (time >= duration(k, big)) return 0;
    if ((!big && k < 4) || !k) {
        leap_pose(&p, time, big, sign);
        return big ? 164 : 109;
    }
    if (k == 4) {
        double launch = big ? .56 : .34, flight = big ? 1.13 : .76;
        double u = (time - launch) / flight, q = unit(time / launch);
        double v = std::max(0., u - 1.);
        p.lift = u < 0   ? 4 * launch / flight * q * q * (q - 1)
                 : u > 1 ? -4 * v * std::exp(-13 * v) * (1 - range(v, .28, .58))
                         : 4 * u * (1 - u);
        p.weight = range(u, -launch / flight, 0) - range(u, 1, 1.44);
        p.pitch = std::atan((big ? 3.55 : 1.94) * (1 - 2 * u)) * p.weight -
                  (big ? .22 : .11) * pulse(u, -.44, -.31, -.15) + .16 * pulse(u, 1.33, 1.50, 1.72);
        p.roll = (big ? .40 : .07) * pulse(u, .05, .53, .96);
        p.flex = -(big ? .62 : .18) * pulse(u, .05, .52, .90);
        p.sweep = -.30 * p.weight;
        p.kick = pulse(u, -.41, -.08, .17) - .45 * pulse(u, .98, 1.16, 1.52);
        p.impact = time - launch - flight;
        p.drive = range(u, -launch / flight, .02) - range(u, .94, 1.6);
        p.entry = u;
        return big ? 152 : 74;
    }
    double u = time / duration(k, big);
    if (!big) {
        double drift = pulse(u, 0, .53, 1), tip = pulse(u, 0, .23, .51) - pulse(u, .5, .73, 1);
        p.lift = drift;
        p.pitch = .34 * tip;
        p.roll = sign * .33 * tip;
        p.flex = .2 * tip;
        p.sweep = .59 * drift;
        p.kick = .16 * tip;
        p.weight = .36 * drift;
        p.drive = .79 * drift;
        p.entry = u;
        return 28;
    }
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
        p.drive = range(u, .06, .35) - range(u, .63, .94);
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
        p.drive = range(u, 0, .21) - range(u, .57, .95);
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
        p.drive = first + .46 * second;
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
    p.weight = .51 * up + .31 * down;
    p.drive = .92 * up + .51 * down;
    return 76;
}
} // namespace movement
using namespace movement;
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
                links.push_back({a0 < b0 ? i : j, a0 < b0 ? j : i, vertical,
                                 vertical ? Point{center, at} : Point{at, center}, low + inset,
                                 high - inset, std::min(aa, bb) + "/" + std::max(aa, bb)});
            }
        }
    auto r = screens[screen];
    if (!found) {
        pos = {r.x + r.w * .33, r.y + r.h * .64};
        yaw = 1;
    }
    from = next = crossEdge = alignEdge = -1;
    crossing = straight = exiting = preview = false;
    goal = pos;
    hold = sleeping = keyTime = 0;
    fade = 1;
    lastLane = -1;
    cancelPlay();
}
namespace {
double run(const Swim &v, const Crossing &edge) {
    Rect a = v.screens[edge.from], b = v.screens[edge.to];
    double room = edge.vertical ? std::min(a.h, b.h) : std::min(a.w, b.w);
    return std::min(.42 * room, std::max(220., 150 * v.scale));
}
double along(const Crossing &edge, Point p) {
    return edge.vertical ? p.y - edge.middle.y : p.x - edge.middle.x;
}
Point at(const Crossing &edge, Point p, double distance) {
    (edge.vertical ? p.y : p.x) = (edge.vertical ? edge.middle.y : edge.middle.x) + distance;
    return p;
}
struct Projection {
    double ratio, shift;
    Point anchor;
    Point map(Point p) const {
        return {anchor.x + ratio * (p.x - anchor.x), anchor.y + ratio * (p.y - anchor.y)};
    }
};
Projection projection(const Swim &v, const State &s, const Crossing &edge, Point center) {
    const auto &scales = v.alignEdge >= 0 ? v.alignScales : s.scales;
    const auto &shifts = v.alignEdge >= 0 ? v.alignShifts : s.shifts;
    auto offset = shifts.find(edge.key), size = scales.find(edge.key);
    double distance = along(edge, center);
    double reach = run(v, edge);
    double factor = 1 - ease((distance / reach - .2) / .8);
    double amount = std::min(300., (edge.high - edge.low) / 2);
    double shift = offset == shifts.end() ? 0 : std::clamp(double(offset->second), -amount, amount);
    double ratio = size == scales.end() ? 1 : std::clamp(size->second, 50, 170) * .01;
    Point anchor = edge.middle;
    if (!edge.vertical && !s.freeSwim && s.lane != 1) {
        // Keep both guides on the shared edge, even when a fixed path
        // normally runs close to the top or bottom of a display.
        double lo = edge.low - std::min(0., shift);
        double hi = edge.high - std::max(0., shift);
        double margin = std::max(0., 47 * v.scale + 17 - 64);
        anchor.y = std::clamp(s.lane == 0 ? edge.high - margin : edge.low + margin, lo, hi);
    }
    return {mix(1, ratio, factor), shift * factor, anchor};
}
void paint(const State &s, Color *raw, uint8_t *mask, const Pose &pose, double phase, double load,
           int stage, double spout) {
    const auto &a = s.active();
    swimmer(raw, mask, &pose, phase, s.kind, load, stage, s.grow ? a.route : 0, s.grow ? a.dye : 0,
            s.grow ? a.hat : 0, spout, s.grow ? a.seed : 0, s.grow ? s.accent() : 0, s.skin);
}
} // namespace
void Swim::approach(int edge, const State &s) {
    const auto &link = links[crossEdge = edge];
    next = link.from == screen ? link.to : link.from;
    direction = next == link.to ? 1 : -1;
    crossing = true;
    straight = false;
    Point anchor = projection(*this, s, link, link.middle).anchor;
    goal = at(link, anchor, -direction * run(*this, link));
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
        if (!edges.empty()) {
            approach(edges[random() % edges.size()], s);
            return;
        }
    }
    bool right = pos.x < r.x + r.w * .5;
    if (!s.freeSwim) {
        exiting = s.afterCross > 0;
        double x = exiting ? -60 * scale : std::min(r.w * .35, 72 * scale);
        double y = std::min(r.h * .4, 47 * scale + 17);
        goal = {r.x + (right ? r.w - x : x), r.y + (s.lane == 0   ? r.h - y
                                                    : s.lane == 1 ? r.h * .5
                                                                  : y)};
    } else {
        goal = {r.x + r.w * (right ? .75 + .17 * roll() : .08 + .17 * roll()),
                r.y + r.h * (.18 + .64 * roll())};
    }
    crossing = straight = false;
    crossEdge = next = -1;
}

void Swim::advanceRoute(const State &s) {
    bool chasing = game || foodTime >= 0;
    if (crossing && straight && screen != next && direction * along(links[crossEdge], pos) >= 0) {
        from = screen;
        screen = next;
        if (foodTime >= 0) {
            auto r = screens[screen];
            chaseLimit = std::max(chaseLimit, foodTime + std::hypot(r.w, r.h) / 260 + 6);
        }
    }
    if (std::hypot(goal.x - pos.x, goal.y - pos.y) >= 4) return;
    if (crossing && !straight) {
        straight = true;
        goal = at(links[crossEdge], goal, direction * run(*this, links[crossEdge]));
    } else if (chasing) {
        straight = crossing = false;
        crossEdge = next = -1;
    } else {
        if (exiting) {
            constexpr int waits[] = {0, 10, 65, 180, 600};
            sleeping = waits[s.afterCross];
            exiting = false;
        }
        target(s);
    }
}

void Swim::align(int edge, bool showPreview) {
    alignEdge = edge >= 0 && edge < int(links.size()) ? edge : -1;
    preview = alignEdge >= 0 && showPreview;
    previewTime = 0;
    if (alignEdge >= 0) cancelPlay();
    body.visible = food.visible = false;
    body.hits.clear();
}

Point Swim::local(Point p, const State &s) const {
    if (!straight || crossEdge < 0) return p;
    auto &edge = links[crossEdge];
    if (along(edge, p) < 0) return p;
    auto transform = projection(*this, s, edge, pos);
    (edge.vertical ? p.x : p.y) -= transform.shift;
    transform.ratio = 1 / transform.ratio;
    return transform.map(p);
}

// Only the pixels on the right/lower screen change. Resample the same pixels
// in the hit mask so that the rest of the pod remains click-through.
void Swim::project(const State &s, Point center) {
    if (alignEdge < 0 && (!straight || crossEdge < 0)) return;
    const auto &edge = links[alignEdge >= 0 ? alignEdge : crossEdge];
    const auto t = projection(*this, s, edge, center);
    if (t.shift == 0 && t.ratio == 1) return;
    auto &src = body.image;
    double distance = along(edge, center), half = (edge.vertical ? src.h : src.w) * .5;
    if (distance + half <= 0) return;
    Point pivot = t.map(center);
    (edge.vertical ? pivot.x : pivot.y) += t.shift;
    // Both hosts use the window centre as the drag origin.
    Point anchor = distance > 0 ? pivot : center;
    auto extent = [&](int span, double a, double b) {
        double left = distance >= half ? 0 : span * .5;
        double right = span * t.ratio * .5;
        if (distance > 0 && left > 0) left += std::abs(a - b);
        if (distance <= 0) right += std::abs(a - b);
        return 2 * int(std::ceil(std::max(left, right)));
    };
    int w = extent(src.w, center.x, pivot.x), h = extent(src.h, center.y, pivot.y);
    mapped.x = int(std::round(anchor.x)) - w / 2;
    mapped.y = int(std::round(anchor.y)) - h / 2;
    mapped.image.clear(w, h);
    mapped.visible = body.visible;
    if (body.hits.empty())
        mapped.hits.clear();
    else
        mapped.hits.assign(w * h, 0);
    for (int y = 0; y < h; y++) {
        double py = mapped.y + y + .5;
        int row = int(std::floor((py - pivot.y) / t.ratio + src.h * .5));
        for (int x = 0; x < w; x++) {
            double px = mapped.x + x + .5;
            bool second = edge.vertical ? py >= edge.middle.y : px >= edge.middle.x;
            int j = second ? row : mapped.y + y - body.y;
            int i =
                second ? int(std::floor((px - pivot.x) / t.ratio + src.w * .5)) : mapped.x + x - body.x;
            if (j < 0 || j >= src.h || i < 0 || i >= src.w) continue;
            mapped.image.pixels[y * w + x] = src.pixels[j * src.w + i];
            if (!body.hits.empty()) mapped.hits[y * w + x] = body.hits[j * src.w + i];
        }
    }
    std::swap(mapped, body);
}

void Swim::alignment(const State &s, double dt) {
    auto &edge = links[alignEdge];
    if (preview && (previewTime += dt) >= 8) preview = false;
    auto t = projection(*this, s, edge, edge.middle);
    auto guide = [&](Surface &surface, bool second) {
        Rect r = screens[second ? edge.to : edge.from];
        int cx = int(std::round(t.anchor.x)), cy = int(std::round(t.anchor.y));
        int shift = second ? int(std::round(t.shift)) : 0;
        int gap = int(std::round(32 * (second ? t.ratio : 1)));
        bool vertical = edge.vertical;
        int length = std::min(210, vertical ? r.h : r.w);
        surface.x = vertical ? cx - 60 + shift : second ? r.x : r.x + r.w - length;
        surface.y = vertical ? (second ? r.y : r.y + r.h - length) : cy - 60 + shift;
        surface.image.clear(vertical ? 120 : length, vertical ? length : 120);
        surface.hits.clear();
        for (int i = -1; i <= 1; i++) {
            int at = 59 + i * gap;
            block(surface.image, vertical ? at : 0, vertical ? 0 : at, vertical ? 2 : length,
                  vertical ? length : 2, i ? 0x34ccff : 0xffdf2d);
        }
        surface.visible = true;
    };
    if (!preview) {
        guide(body, false);
        guide(food, true);
        return;
    }
    food.visible = false;
    double radius = std::min(170 * scale, run(*this, edge));
    Point center = at(edge, t.anchor, -std::cos(previewTime * pi / 4) * radius);
    double facing = ease((4.9 - previewTime) / 1.8);
    Pose pose{};
    pose.power = 1;
    pose.front = std::sin(pi * facing);
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    paint(s, raw, mask, pose, previewTime * 2, 0, s.displayStage(), -1);
    int n = int(std::ceil(68 * scale));
    body.image.clear(2 * n, 2 * n);
    body.x = int(std::round(center.x)) - n;
    body.y = int(std::round(center.y)) - n;
    body.visible = true;
    body.hits.clear();
    blit(body.image, raw, 112, 60, n, n, scale, edge.vertical ? .52 * std::abs(2 * facing - 1) : 0,
         facing > .5);
    project(s, center);
}
void Swim::dragTo(int x, int y) {
    if (alignEdge >= 0) return;
    for (int i = 0; i < int(screens.size()); i++) {
        auto r = screens[i];
        if (!r.contains(x, y)) continue;
        double mx = std::min(56 * scale, r.w * .5), my = std::min(30 * scale, r.h * .5);
        screen = i;
        goal = pos = {std::clamp(double(x), r.x + mx, r.x + r.w - mx),
                      std::clamp(double(y), r.y + my, r.y + r.h - my)};
        crossing = straight = exiting = false;
        crossEdge = from = next = -1;
        hold = 1.1;
        cancelPlay();
        break;
    }
}
void Swim::notify(int xp, bool isBonus) {
    if (!xp) return;
    earned = xp + (showXP > 0 && extra == isBonus ? earned : 0);
    showXP = 2.5;
    extra = isBonus;
}
void Swim::makeIcon(const State &s) {
    icon.clear(32, 32);
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    Pose pose{};
    pose.power = 1;
    paint(s, raw, mask, pose, phase, 0, s.displayStage(), -1);
    blit(icon, raw, 112, 60, 16, 16, .305);
}
void Swim::animate(State &s, Stats stat, double elapsed) {
    if (screens.empty()) setup({});
    if (!std::isfinite(elapsed) || elapsed < 0) return;
    // Keep real deadlines across dropped frames, but limit each physics step.
    double dt = std::min(elapsed, .10);
    age += elapsed;
    if (autoQueued && age >= autoExpiry) autoQueued = false;
    hold -= elapsed;
    rest -= elapsed;
    result -= elapsed;
    showXP -= elapsed;
    hover -= elapsed;
    love -= elapsed;
    spark -= elapsed;
    if (breath >= 0 && (breath += elapsed) >= 1.45) breath = -1;

    const int k = s.kind;
    int stage = s.displayStage();
    double width = s.width();
    constexpr double sizes[] = {.75, 1, 1.35, 1.6}, speeds[] = {.65, 1, 1.4};
    double size = sizes[s.size] * (1 + (s.react ? .13 * unit(stat.memory) : 0)) / 112;
    scale = width * size;
    if (alignEdge >= 0) {
        alignment(s, elapsed);
        return;
    }

    int lane = s.freeSwim ? 3 : s.lane + 4 * s.afterCross;
    if (lane != lastLane) {
        sleeping = 0;
        exiting = false;
        if (!crossing) goal = pos;
        lastLane = lane;
    }
    if (sleeping > 0) {
        sleeping -= elapsed;
        if (sleeping > 0) {
            body.visible = false;
            body.hits.clear();
            return;
        }
    }
    keyTime = s.typing ? std::clamp(keyTime + elapsed * (typing ? 1 : -4), 0., 15.) : 0;
    double stride = gestures(s, dt);
    playStep(s, elapsed);
    bool chasing = game || foodTime >= 0;
    bool playing = chasing || move >= 0 || trick;
    if (!s.grow || s.quietEvolution || reduced) {
        spark = 0;
        s.evolved = s.levelUp = false;
    } else {
        if (s.levelUp && !focused && idle) {
            spark = 3;
            s.levelUp = false;
        }
        if (s.evolved && !playing && idle && !focused && !queued) {
            trick = 9;
            trickTime = 0;
            playing = true;
            spark = 3;
            s.evolved = false;
        }
    }
    if (trick) {
        double previous = trickTime;
        trickTime += dt;
        if (trick == 9) {
            if (trickTime < .8 && lastStage >= 0) {
                stage = lastStage;
                width = lastWidth;
                scale = width * size;
            } else if (trickTime >= .8 && previous < .8) {
                big = true;
                spin = 1;
                move = 0;
            }
        }
    }
    lastWidth = width;
    lastStage = stage;
    if (playing || hold > 0 || hover > 0) keyTime = 0;
    if (!chasing && hold <= 0 && move < 0 && !trick) advanceRoute(s);
    Point aim = goal;
    if (chasing) {
        if (foodTime >= 0) {
            double anticipate = .75 * (1 - ease(foodTime / 1.65));
            aim = steer(s, {mix(foodX, landing.x, anticipate), mix(foodY, landing.y, anticipate)},
                        preyScreen);
        } else {
            aim = steer(s, hasCursor ? cursor : pos, -1);
        }
        exiting = false;
    }
    Rect r = screens[screen];
    double smooth = 1 - std::exp(-dt * 4.5);
    load += ((s.react ? unit(stat.cpu) : 0) - load) * smooth;
    double dx = aim.x - pos.x;
    double turnDistance = chasing && !crossing ? 56 * scale : 2;
    double desired = dx > turnDistance ? 1 : dx < -turnDistance ? 0 : (yaw >= .5 ? 1 : 0);
    constexpr double turnTime[] = {1.9, 1.65, 2.08, 1.60, 1.72, 2.16};
    double change = dt / (chasing ? .68 : turnTime[k]);
    if (move < 0 || (yaw > 0 && yaw < 1)) yaw += std::clamp(desired - yaw, -change, change);
    double angle = pi * sweep(yaw);
    angle += .052 * std::sin(2 * angle);
    double heading = -std::cos(angle), bank = std::sin(angle);
    int sign = yaw > .5 ? 1 : -1;
    double nose = heading * scale * (game == 3 ? 36 : k >= 4 ? 46 : 43);
    if (chasing && !crossing) {
        double margin = std::min(56 * scale, .42 * r.w);
        aim.x = std::clamp(aim.x - nose, r.x + margin, r.x + r.w - margin);
        aim.y -= 3 * scale;
    }
    dx = aim.x - pos.x;
    double dy = aim.y - pos.y;
    double distance = std::max(.01, std::hypot(dx, dy));
    double ascent = std::clamp(-dy / distance, -1., 1.);
    double targetPitch = chasing ? std::clamp(-dy / 110, -.54, .54) : std::asin(ascent) * .53;
    pitch += (targetPitch - pitch) * (1 - std::exp(-dt * (chasing ? 9 : 3)));
    double tempo[] = {.96,  1.09 + .25 * ease((std::sin(1.41 * age) + .2) / 1.17),
                      .85,  1.08 + .11 * std::sin(age * 1.79),
                      1.21, .74};
    constexpr double cadence[] = {1.36, 1.16, 1, .82, .82, .82};
    double coast = k >= 4 ? .08
                          : ease((std::sin(age * (k == 2 ? .78 : .99)) - .18) * 1.3) *
                                (k == 2 ? .53 : .27) * (1 - load);
    phase += dt * tempo[k] * (1 - coast + .12 * bank + .13 * ascent) * (3.2 + load * 4.2) *
             cadence[stage] * std::sqrt(speeds[s.pace]) * (1 - .62 * look);
    double targetSpeed =
        (36 + load * 68) * speeds[s.pace] * (1 - coast * .45 + .05 * std::cos(2 * phase));
    velocity += (targetSpeed - velocity) * smooth;
    Pose pose{};
    pose.impact = -1;
    double lift = 0;
    if (move >= 0) {
        move += dt;
        double height = action(pose, move, k, big, int(spin));
        if (height == 0) move = -1;
        height *= scale * (stage == 0 ? .76 : 1);
        double up = std::max(0., pos.y - r.y - 55 * scale);
        double down = std::max(0., r.y + r.h - pos.y - 30 * scale);
        double u = move / duration(k, big);
        double settle = range(u, 0, .28) - range(u, .72, 1);
        lift = pose.lift * height + settle * (std::clamp(height, -down, up) - height);
        lift = std::clamp(lift, -down, up);
        double speed = k == 1 && big   ? 12
                       : k == 2 && big ? 46
                       : k == 3 && big ? 59
                       : k == 4        ? (big ? 134 : 82)
                       : k == 5        ? (big ? 43 : 34)
                                       : 67;
        stride *= mix(1., speed * scale / std::max(1., velocity), pose.drive);
    }
    if (chasing) {
        double top = foodTime < 0 ? 640 : crossing ? 545 : 285;
        double weight =
            std::min(5 * dt, dt * top / distance) * (foodTime < 0 ? 1 : ease(foodTime / .52));
        pos.x += dx * weight;
        pos.y += dy * weight;
    } else if (hold <= 0) {
        double step = std::min(distance, velocity * dt * stride);
        double horizontal = heading * std::abs(dx / distance) * step;
        pos.x += horizontal;
        pos.y += dy / distance * step;
        if (!crossing && dx * horizontal < 0) {
            double edge = horizontal > 0 ? r.x + r.w - pos.x : pos.x - r.x;
            pos.x -= horizontal * (1 - ease(edge / 76.));
        }
    }
    pose.front = bank;
    pose.slip = bank * (desired > .5 ? 1 : -1) * (yaw > .5 ? -1 : 1);
    pose.power = 1 - (coast + .25 * bank) * (1 - pose.weight);
    pose.curl = .22 * pitch;
    pose.fin =
        (.36 * pitch + (k >= 4 ? .10 : .35) * std::sin(phase - 1.6) + .22 * bank) * (1 - pose.weight);
    pose.nod = k == 3 ? std::sin(age * .91) * (1 - pose.weight) : 0;
    double trim = chasing ? 0 : .05 * std::cos(age * .46) - .03 * std::sin(phase);
    double tilt = -heading * ((pitch + trim) * (1 - pose.weight) + pose.pitch);
    double bob = chasing ? 0 : std::sin(age * .48) * 4 + std::sin(phase - .5) * 1.6;
    Point center = {pos.x, pos.y + bob - lift};
    Point mouse = local(cursor, s);
    if (look > 0) tilt += sign * look * std::clamp((mouse.y - center.y) / 90, -.22, .22);
    if (trick) poseMove(pose, center, tilt, dt, k);
    if (chasing)
        contact(s, {center.x + nose * std::cos(tilt), center.y + nose * std::sin(tilt) + 3 * scale});

    bool near = hasCursor && std::abs(mouse.x - center.x) < 56 * scale + 44 &&
                std::abs(mouse.y - center.y) < 30 * scale + 26;
    bool busy = playing || look > .05 || gesture.hover || std::abs(gesture.angleSum) > .5;
    nearbyLife = s.grow && (s.nearby == 1 || (s.nearby == 0 && charging)) && idle && !focused &&
                 !near && !busy && !reduced && !typing && !pressed && keyTime < 1 &&
                 age - movedAt > 1.5 && !(s.friends() & ~s.dismissed) && s.partner < 0;
    double opacity = busy ? 1 : near ? .22 : s.typing == 1 && keyTime > 7 ? .48 : 1;
    fade += (opacity - fade) * std::min(1., dt * (near ? 8 : 4));
    constexpr double alpha[] = {.55, .72, .88, 1};
    double dive = s.typing == 2 ? ease((keyTime - 12) / .58) : 0;
    double visibility = fade * alpha[s.opacity] * (1 - dive);
    if (trick == 9) visibility *= 1 - .96 * pulse(trickTime, 0, .8, 1.48);
    center.y += dive * 42;
    body.visible = visibility > .01;
    if (!body.visible) {
        body.hits.clear();
        return;
    }
    int w = std::max(120, int(std::ceil(115 * scale)) * 2);
    int h = std::max(120, int(std::ceil(84 * scale)) * 2);
    body.x = int(std::round(center.x)) - w / 2;
    body.y = int(std::round(center.y)) - h / 2;
    auto &im = body.image;
    im.clear(w, h);
    bool clickable = s.click && !game && !trick && move < 0 && foodTime < 0 && dive == 0;
    if (clickable)
        body.hits.assign(w * h, 0);
    else
        body.hits.clear();
    shoal(s, heading, tilt, dt);
    effects(s, pose, tilt, sign, false);
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    double air = breath >= 0 ? breath / 1.45 : (std::fmod(age, 19.) - 12) / 1.45;
    paint(s, raw, mask, pose, phase, load, stage, k < 4 && move < 0 ? air : -1.);
    if (big && move >= 0) {
        if (k == 4) bite(raw, k, pulse(move, .36, .77, 1.04));
        if (k == 5)
            bite(raw, k,
                 (range(move, .26, .83) - range(move, 4.56, 5.18)) *
                     (.80 - .16 * std::cos(5.4 * move)));
    }
    blit(im, raw, 112, 60, w / 2, h / 2, scale, tilt, sign > 0, clickable ? &body : nullptr, mask);
    effects(s, pose, tilt, sign, true);
    if (showXP > 0 && s.grow && s.showXP && !reduced && !game && result <= 0) {
        int level = s.active().level();
        double pct = level == 100 ? 1
                                  : (s.active().xp - threshold(level)) /
                                        double(threshold(level + 1) - threshold(level));
        notice(im, earned, pct, extra);
    }
    if (visibility < .999) {
        unsigned factor = unsigned(visibility * 255);
        for (auto &pixel : im.pixels)
            if (pixel) {
                constexpr unsigned mask = 0x00ff00ff;
                pixel = (((pixel & mask) * factor >> 8) & mask) |
                        ((((pixel >> 8) & mask) * factor) & ~mask);
            }
    }
    project(s, center);
}
} // namespace drift
