#include "internal.hpp"
#include "../Source/Steering.h"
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
    if (big || k < 4) {
        leap_pose(&p, k, time, big, sign);
        constexpr double heights[] = {164, 30, -135, 84, 152, 76};
        return big ? heights[k] : 109;
    }
    if (k == 4) {
        double launch = .34, flight = .76;
        double u = (time - launch) / flight, q = unit(time / launch);
        double v = std::max(0., u - 1.);
        p.lift = u < 0   ? 4 * launch / flight * q * q * (q - 1)
                 : u > 1 ? -4 * v * std::exp(-13 * v) * (1 - range(v, .28, .58))
                         : 4 * u * (1 - u);
        p.weight = range(u, -launch / flight, 0) - range(u, 1, 1.44);
        p.pitch = std::atan(1.94 * (1 - 2 * u)) * p.weight -
                  .11 * pulse(u, -.44, -.31, -.15) + .16 * pulse(u, 1.33, 1.50, 1.72);
        p.roll = .07 * pulse(u, .05, .53, .96);
        p.flex = -.18 * pulse(u, .05, .52, .90);
        p.sweep = -.30 * p.weight;
        p.kick = pulse(u, -.41, -.08, .17) - .45 * pulse(u, .98, 1.16, 1.52);
        p.impact = time - launch - flight;
        p.drive = range(u, -launch / flight, .02) - range(u, .94, 1.6);
        p.entry = u;
        return 74;
    }
    double u = time / duration(k, big);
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
    clearWorkArea();
    course = {};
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
                auto &link = links.back();
                auto dest = screens[link.to];
                link.portrait = !vertical && (a.h > a.w || b.h > b.w);
                link.destLow = link.portrait ? dest.y + inset : link.low;
                link.destHigh = link.portrait ? dest.y + dest.h - inset : link.high;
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
double run(const Swim &v, const Crossing &edge, const State &s) {
    Rect a = v.screens[edge.from], b = v.screens[edge.to];
    double room = edge.vertical ? std::min(a.h, b.h) : std::min(a.w, b.w);
    double reach = std::max(220., 150 * v.scale);
    const auto &shifts = v.alignEdge >= 0 ? v.alignShifts : s.shifts;
    auto it = shifts.find(edge.key);
    if (edge.portrait && it != shifts.end()) reach = std::max(reach, 100. + 1.4 * std::abs(it->second));
    return std::min(.42 * room, reach);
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
    double reach = run(v, edge, s);
    double factor = 1 - ease((distance / reach - .2) / .8);
    double shift = offset == shifts.end() ? 0 : edge.clampOffset(offset->second);
    double ratio = size == scales.end() ? 1 : std::clamp(size->second, 50, 170) * .01;
    Point anchor = edge.middle;
    if (!edge.vertical && (edge.portrait || (!s.freeSwim && s.lane != 1))) {
        // Keep both guides on the shared edge, even when a fixed path
        // normally runs close to the top or bottom of a display.
        double lo = std::max(edge.low, edge.destLow - shift);
        double hi = std::min(edge.high, edge.destHigh - shift);
        double margin = std::max(0., 47 * v.scale + 17 - 64);
        anchor.y = std::clamp(s.freeSwim || s.lane == 1 ? anchor.y
                              : s.lane == 0             ? edge.high - margin
                                                        : edge.low + margin,
                              lo, hi);
    }
    return {mix(1, ratio, factor), shift * factor, anchor};
}
void paint(const State &s, Color *raw, uint8_t *mask, const Pose &pose, double phase, double load,
           int stage, double spout) {
    const auto &a = s.active();
    swimmer(raw, mask, &pose, phase, s.kind, load, stage, s.grow ? a.route : 0,
            s.grow ? (s.harbor[SeaSkin] ? -int(s.harbor[SeaSkin]) : a.dye) : 0,
            s.grow && !s.harbor[SeaHat] ? a.hat : 0, spout, s.grow ? a.seed : 0,
            s.grow ? s.accent() : 0, s.skin, s.grow ? a.markingProgress().count : 0);
}
} // namespace
Point Swim::guideAnchor(const State &s, const Crossing &link) const {
    return projection(*this, s, link, link.middle).anchor;
}
void Swim::approach(int edge, const State &s) {
    const auto &link = links[crossEdge = edge];
    next = link.from == screen ? link.to : link.from;
    direction = next == link.to ? 1 : -1;
    crossing = true;
    straight = false;
    Point anchor = projection(*this, s, link, link.middle).anchor;
    goal = at(link, anchor, -direction * run(*this, link, s));
}

void Swim::target(const State &s) {
    auto r = screens[screen];
    auto roll = [&]() { return std::generate_canonical<double, 24>(random); };
    auto activity = [&](int i) {
        auto rect = screens[i];
        return s.freeSwim && !reduced
                   ? workActivity(&workArea, rect.x, rect.y, rect.w, rect.h)
                   : 0.;
    };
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
            int edge = edges[random() % edges.size()];
            auto destination = [&](int i) {
                return links[i].from == screen ? links[i].to : links[i].from;
            };
            // Prefer a quieter exit without making any display unreachable.
            int quieter = edge;
            double heat = activity(destination(edge));
            if (edges.size() > 1 && heat >= .4) {
                for (int other : edges) {
                    double candidate = activity(destination(other));
                    if (heat - candidate >= .4) {
                        quieter = other;
                        heat = candidate;
                    }
                }
            }
            if (deferredCrossing || heat - activity(screen) < .4) {
                deferredCrossing = false;
                if (quieter != edge && roll() < .6) edge = quieter;
                approach(edge, s);
                return;
            }
            deferredCrossing = true;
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
        if (activity(screen) > 0)
            goal.y = workRouteY(&workArea, scale, r.y + r.h * .18, r.y + r.h * .82,
                                pos.x, pos.y, pos.x, pos.y, goal.x, goal.y, goal.x, goal.y);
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
        goal = at(links[crossEdge], goal, direction * run(*this, links[crossEdge], s));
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
    double radius = std::min(170 * scale, run(*this, edge, s));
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
    showXP = isBonus ? 2.1 : 1.7;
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
    if (barSignal) {
        block(icon, 0, 16, 14, 16, 0x102338, 4);
        Color ink = barSignal == 3 || barSignal == 5 || barSignal == 10 ? 0xffce77 : 0x87efdf;
        for (int y = 0; y < 7; ++y)
            for (int x = 0; x < 5; ++x)
                if (driftGlyph(barSignal, y) & (16 >> x))
                    block(icon, 2 + x * 2, 17 + y * 2, 2, 2, ink);
    }
    if (updateBadge) {
        block(icon, 21, 0, 11, 11, 0x102338, 5);
        block(icon, 23, 2, 7, 7, 0x72f2d9, 3);
    }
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
    if (alignEdge >= 0 || !s.freeSwim || reduced) clearWorkArea();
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
    if (!party.seed) party.seed = random();
    double since = std::min(inputAge, age - movedAt);
    bool interrupted = focused || pressed || ((!idle || typing) && inputAge >= 3);
    partyClock(&party, since, interrupted, dt);
    double drift = waterEase(party.rest);
    double stride = gestures(s, dt) * (1 - .94 * drift);
    playStep(s, elapsed);
    bool chasing = game || foodTime >= 0;
    bool playing = chasing || move >= 0 || trick;
    if (s.freeSwim && hasCursor && !focused && !reduced && !playing && hold <= 0 && !resting()) {
        workSample(&workArea, age, cursor.x, cursor.y, pressed);
    } else {
        clearWorkArea();
    }
    bool quiet = idle && !focused && !typing && !pressed && age - movedAt > 1.5;
    bool turning = yaw > 0 && yaw < 1;
    if (!s.grow || s.quietEvolution || reduced) {
        spark = 0;
        s.evolved = s.levelUp = false;
    } else {
        if (s.levelUp && quiet && !resting()) {
            spark = 3;
            s.levelUp = false;
        }
        if (s.evolved && !playing && quiet && !resting() && !turning && !queued) {
            trick = 9;
            trickTime = 0;
            playing = true;
            spark = 3;
            s.evolved = false;
        }
    }
    if (trick) {
        double previous = trickTime;
        if (!turning || trickTime > 0 || (trick != 2 && trick != 3 && trick != 5 && trick != 8))
            trickTime += dt;
        if (trick == 2) stride *= 1 - .89 * actionBlend(trickTime / 1.8);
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
    if (ambient.active) {
        if (hold > 0)
            ambientStop(&ambient);
        else
            ambientStep(&ambient, k, dt, s.ambientPlay && quiet && party.idle >= 3 && !reduced &&
                        !turning && !playing && !straight && look < .05 && fade > .9);
    }
    const auto &gesturePose = ambient.frame;
    stride *= 1 + gesturePose.pace;
    if (playing || hold > 0 || hover > 0) keyTime = 0;
    Rect bounds = screens[screen];
    bool localLeg = s.freeSwim && !reduced && !crossing && !playing && hold <= 0 &&
                    !resting() && !focused && !pressed;
    bool visit = localLeg && quiet && !keyTime && s.grow && s.ambientPlay && !turning &&
                 !ambient.active && !ocean.breathing && !socialSwim.mode && !reaction.kind && !reaction.depth &&
                 !ocean.day.elapsed && !ocean.detour && look < .05 && !gesture.hover && fade > .88;
    bool inside = hasCursor && cursor.x >= bounds.x && cursor.x < bounds.x + bounds.w &&
                  cursor.y >= bounds.y && cursor.y < bounds.y + bounds.h;
    int changeLeg = coursePlan(&course, dt, party.seed, pos.x - bounds.x, pos.y - bounds.y,
                               cursor.x - bounds.x, cursor.y - bounds.y, bounds.w, bounds.h,
                               scale, yaw > .5 ? 1 : -1, velocity, keyTime, party.idle,
                               visit ? s.active().bond : 0, localLeg, visit, inside,
                               std::hypot(goal.x - pos.x, goal.y - pos.y) < 4);
    if (changeLeg > 0) goal = {bounds.x + course.x, bounds.y + course.y};
    if (changeLeg < 0 && !crossing && !playing) goal = pos;
    if (!chasing && hold <= 0 && move < 0 && !trick && !course.mode) advanceRoute(s);
    Point aim = goal;
    if (course.mode) {
        // Look a short distance ahead on a cubic with horizontal ends.
        double span = goal.x - bounds.x - course.fromX;
        double left = goal.x - pos.x;
        if (std::abs(left) > 32 && std::abs(span) > 32) {
            aim.x = pos.x + std::copysign(32., left);
            double u = unit(1 - (goal.x - aim.x) / span);
            aim.y = bounds.y + mix(course.fromY, course.y, ease(u));
        }
    }
    if (chasing) {
        if (foodTime >= 0) {
            aim = steer(s, foodTime < 1.65 ? landing : Point{foodX, foodY}, preyScreen);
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
    bool feeding = foodTime >= 0 && !crossing;
    bool eating = feeding || game == 6;
    double afterMeal = age - bubbleUntil + .55;
    bool gliding = !playing && bubbleUntil > age && love <= 0;
    double recover = gliding ? waterEase(afterMeal / .50) : 1;
    if (feeding) {
        double room = turnGoal ? r.x + r.w - pos.x : pos.x - r.x;
        turnGoal = feedingSide(&mealRun, k, scale, turnGoal ? 1 : -1, dx, pos.y - aim.y,
                               room - 56 * scale) > 0;
    } else if ((!gliding || hold <= 0) && std::abs(dx) > turnDistance) turnGoal = dx > 0 ? 1 : 0;
    double desired = turnGoal;
    constexpr double turnTime[] = {1.9, 1.65, 2.08, 1.60, 1.72, 2.16};
    oceanHelm(&ocean.helm, party.seed, k, stage, yaw * 2 - 1, desired > .5,
              localLeg && !crossing);
    double timing = ocean.helm.active ? ocean.helm.duration : 1;
    double change = dt / (chasing ? .87 + .12 * (turnTime[k] - 1.6) : turnTime[k] * timing);
    if ((move < 0 && trick != 2 && trick != 3) || turning) yaw += std::clamp(desired - yaw, -change, change);
    double angle = pi * sweep(yaw);
    angle += .052 * std::sin(2 * angle);
    double heading = -std::cos(angle), bank = std::sin(angle);
    int sign = yaw > .5 ? 1 : -1;
    double nose = heading * scale * (game == 3 ? 36 : k >= 4 ? 46 : 43);
    if (chasing && !crossing) {
        double margin = std::min(56 * scale, .42 * r.w);
        auto jaw = feedingJaw(k, scale, heading, heading * depth.angle);
        if (feeding && screen == preyScreen) {
            double x = pos.x + jaw.x - foodX, y = pos.y - jaw.y - foodY;
            auto draw = feedingDraw(&mealRun, x, y, -heading * depth.angle, scale, foodTime, bank, dt);
            foodX += draw.x;
            foodY += draw.y;
            food.x = int(std::round(foodX)) - food.image.w / 2;
            food.y = int(std::round(foodY)) - food.image.h / 2;
            if (foodTime >= 1.65) aim = {foodX, foodY};
        }
        aim.x = std::clamp(aim.x - (eating ? jaw.x : nose), r.x + margin, r.x + r.w - margin);
        aim.y += eating ? jaw.y : -3 * scale;
        if (eating) {
            double pad = std::min(30 * scale, .42 * r.h);
            aim.y = std::clamp(aim.y, r.y + pad, r.y + r.h - pad);
        }
    }
    dx = aim.x - pos.x;
    double dy = aim.y - pos.y;
    double distance = std::max(.01, std::hypot(dx, dy));
    auto seed = s.grow ? s.active().seed : 0u;
    bool cruise = !playing && hold <= 0 && !ambient.active && !resting() && !straight &&
                  look < .05 && gesture.hover == 0;
    bool relaxed = cruise && quiet && party.idle >= 3 &&
                   (!hasCursor || std::abs(cursor.x - pos.x) + std::abs(cursor.y - pos.y) > 130 * scale);
    bool breathe = s.ambientPlay && !course.mode && !reaction.depth && !turning && fade > .88 && !socialSwim.mode &&
                   (ocean.breathing || pos.y > r.y + 71 * scale);
    int region = s.grow ? s.region : 0;
    bool refresh = ocean.clock + dt * 1.2 >= ocean.duration || seed != ocean.seed ||
                   ocean.kind != k || ocean.region != region;
    int open = s.grow && refresh ? s.unlocked() : ocean.unlocked;
    oceanStep(&ocean, seed, k, stage, region, open, dt, depth.angle, bank, load, cruise, relaxed,
              breathe, reduced, foodTime, foodTime >= 0 ? pos.y - landing.y : 0);
    bool calm = relaxed && !reduced && !ocean.breathing && !course.mode && !keyTime && !ocean.detour;
    bool subtle = calm && !turning;
    bool canDive = subtle || (calm && reaction.depth > 0);
    const auto cue = driftGesture(&reaction, age, canDive);
    int hour = oceanHour(&ocean.day, age);
    oceanRoutine(&ocean, dt, party.idle, hour, s.grow ? s.active().bond : 0,
                 s.ambientPlay, canDive, keyTime > 0, reduced, cue.rise);
    bool unoccupied = subtle && !cue.rise && !crossing && !socialSwim.mode && !reaction.kind &&
                      fade > .88 && alignEdge < 0;
    oceanVary(&ocean, party.seed, dt, s.freeSwim && !reduced, unoccupied);
    courseExpression(&course, &ocean.frame, pos.x - r.x, pos.y - r.y, dt, scale, relaxed && !reduced);
    auto rhythm = ocean.frame;
    rhythm.pace += cue.pace;
    rhythm.beat += cue.beat;
    rhythm.fin += cue.fin;
    rhythm.roll += cue.roll;
    rhythm.nod += cue.nod;
    rhythm.curl += cue.curl;
    if (s.grow && subtle && !reaction.kind && !party.mask)
        rhythm.beat += schoolAnniversaryBeat(schoolAnniversary(s.active().ageInDays(s.today.date)), party.idle);
    stride *= 1 + rhythm.pace;
    double targetPitch = chasing ? std::clamp(-dy / 110, -.54, .54) : cruisePitch(dx, -dy);
    if (foodTime >= 0 || game == 6) targetPitch = feedingPitch(pursuit.x, -pursuit.y);
    if (gliding && hold > 0) targetPitch = 0;
    bool freeTurn = s.freeSwim && !straight && !chasing && hold <= 0 && !reduced;
    auto arc = oceanSteer(&ocean, heading, bank, depth.angle, targetPitch, pos.y - r.y - 40 * scale,
                         r.y + r.h - pos.y - 40 * scale, scale, freeTurn);
    targetPitch += (arc.pitch - targetPitch) * arc.blend;
    if (move < 0 && !trick) {
        targetPitch += rhythm.pitch;
        if (!chasing) {
            targetPitch += .24 * std::tanh(ocean.offsetSpeed / 60);
            if (party.idle >= 3 && !resting() && !reduced && !ambient.active)
                targetPitch += socialSwim.nod;
        }
    }
    pitch += (targetPitch - pitch) * (1 - std::exp(-dt * (chasing ? 9 : 3 + 3.5 * arc.blend)));
    depth = depthStroke(depth, k, pitch, dt);
    strokeBeat(&cycle, k, stage, age, dt, load, bank);
    strokeFollow(&cycle, depth.angle, bank, dt);
    turnDrive = oceanFollow(turnDrive, (yaw > 0 && yaw < 1) ? (desired ? 1 : -1) : 0,
                            chasing ? 7 : 4.5, dt);
    constexpr double cadence[] = {1.36, 1.16, 1, .82, .82, .82};
    double cruiseRate = cycle.cadence * (s.react ? 1.2 + load * 7.8 : 2) * cadence[stage] *
                        (!playing && s.grow ? seaCurrent(s.region,age) : 1) *
                        std::sqrt(speeds[s.pace]) * (1 - .62 * look) * (1 - .78 * drift) *
                        (1 + gesturePose.beat) * (1 + rhythm.beat);
    if (foodTime >= 0 || game == 6 || chaseDrive || chaseReach) {
        auto jaw = feedingJaw(k, scale, heading, heading * depth.angle);
        double gap = eating ? std::hypot(foodX - pos.x - jaw.x, foodY - pos.y + jaw.y) : INFINITY;
        double speed = foodTime >= 0 || game == 6 ? std::hypot(pursuit.x, pursuit.y) : 0;
        chaseDrive = feedingEffort(chaseDrive, speed, k, dt);
        chaseReach = feedingReach(chaseReach, gap, scale, dt);
    }
    phase += dt * feedingRate(k, phase, cruiseRate, chaseDrive, chaseReach, reduced);
    double impulse = strokeThrust(&cycle, phase, dt, !reduced);
    double targetSpeed = (36 + load * 68) * speeds[s.pace] * (playing ? 1 : impulse);
    velocity = strokeSpeed(velocity, targetSpeed, k, stage, dt, !playing && !reduced);
    Pose pose{};
    pose.impact = -1;
    double lift = 0;
    if (move >= 0) {
        // Hold the first pose through the rest of a turn.
        if (move > 0 || trick == 9 || !turning) move += dt;
        double height = action(pose, move, k, big, int(spin));
        if (height == 0) move = -1;
        height *= scale * (stage == 0 ? .76 : 1);
        bool slap = k == 1 && big;
        double up = std::max(0., pos.y - r.y - (slap ? 38 : 55) * scale);
        double down = std::max(0., r.y + r.h - pos.y - 30 * scale);
        double u = move / duration(k, big);
        double settle = range(u, 0, .28) - range(u, .72, 1);
        lift = pose.lift * height + (slap ? -chestPivot(pose.pitch,scale,u)
                                           : settle * (std::clamp(height,-down,up)-height));
        lift = limitLift(lift,up,down);
        if (s.freeSwim) stride *= actionTravel(k,big,u,pitch);
        double speed = k == 1 && big   ? 12
                       : k == 2 && big ? 46
                       : k == 3 && big ? 59
                       : k == 4        ? (big ? 134 : 82)
                       : k == 5        ? (big ? 43 : 34)
                                       : 67;
        stride *= mix(1., speed * scale / std::max(1., velocity), pose.drive);
    }
    if (feeding) {
        double room = heading > 0 ? r.x + r.w - pos.x : pos.x - r.x;
        double launch = oceanLaunch(seed, k, foodTime, reduced);
        auto v = feedingVelocity(mealRun, k, phase, launch, pursuit.x, pursuit.y, dx, dy,
                                 heading, bank, room - 56 * scale, scale, dt);
        pursuit = {v.x, v.y};
        pos.x += v.x * dt;
        pos.y += v.y * dt;
    } else if (gliding && hold > 0) {
        pursuit.x *= std::exp(-dt * 10);
        pursuit.y *= std::exp(-dt * 10);
        pos.x += pursuit.x * dt;
        pos.y += pursuit.y * dt;
        goal = pos;
    } else if (chasing) {
        double top = foodTime < 0 ? 640 : crossing ? 545 : 385;
        double room = heading > 0 ? r.x + r.w - pos.x : pos.x - r.x;
        double bend = std::tanh(dy / (60 * scale) + (r.y + r.h * .5 - pos.y) / r.h);
        auto v = chaseStroke(pursuit.x, pursuit.y, dx, dy, heading, desired ? 1 : -1, bank,
                             room - 56 * scale, bend, scale, top,
                             foodTime < 0 ? 1 : ease(foodTime / .48), dt);
        pursuit = {v.x, v.y};
        pos.x += v.x * dt;
        pos.y += v.y * dt;
    } else if (hold <= 0) {
        double step = std::min(distance, velocity * dt * stride);
        double horizontal = heading * std::abs(dx / distance) * step;
        if (ocean.helm.active && dx * heading < 0) horizontal *= ocean.helm.radius;
        pos.x += horizontal;
        bool reversing = heading * (desired ? 1 : -1) < 0;
        double advance = freeTurn ? oceanAdvance(oceanVertical(dy / distance), heading, reversing) : 1;
        pos.y += dy / distance * step * advance;
        if (!crossing && dx * horizontal < 0) {
            double edge = horizontal > 0 ? r.x + r.w - pos.x : pos.x - r.x;
            pos.x -= horizontal * (1 - ease(edge / 76.));
        }
    }
    if (trick == 2) pose.weight = actionBlend(trickTime / 1.8);
    pose.front = bank;
    pose.slip = bank * turnDrive * (yaw > .5 ? -1 : 1);
    double strokeTime = strokePhase(k, phase, reduced ? 0 : 1 - pose.weight);
    auto spine = strokePose(&cycle, depth, strokeTime, bank, heading, turnDrive, 1 - pose.weight, !reduced);
    pose.power = spine.power;
    pose.pressure = spine.pressure;
    pose.curl = spine.curl;
    pose.fin = spine.fin;
    pose.nod = spine.nod;
    pose.roll += spine.roll;
    pose.kick += spine.kick;
    pose.flex += spine.flex;
    pose.sweep += spine.sweep;
    double trim = chasing ? 0 : recover * strokeTrim(&cycle, age, phase) * (s.freeSwim ? .46 : 1)
                                    * (1 - ease(std::abs(depth.angle) / .48));
    double blend = move < 0 ? pose.weight : std::max(pose.weight,actionBlend(move / duration(k,big)));
    double inclination = depth.angle + (pitch - depth.angle) * arc.blend;
    double tilt = -heading * ((inclination + trim) * (1 - blend) + pose.pitch);
    double bob = -strokeHeave(&cycle, age - party.slowTime, phase) * (s.freeSwim ? .46 : 1);
    // The desktop pursuit integrates the route center. Carry over any
    // existing offset, then release it along with the fins and pitch.
    bob *= recover;
    if (chasing) bob *= ambient.active ? 1 - waterEase(ambient.release) : 0;
    Point center = {pos.x, pos.y + bob * (1 - pose.weight) - lift};
    center.y -= arc.lift;
    if (ambient.active) {
        double room = 40 * scale;
        center.y -= limitLift(gesturePose.lift * scale, center.y - r.y - room,
                              r.y + r.h - center.y - room);
        tilt = tilt * (1 - gesturePose.level) - heading * gesturePose.pitch;
        pose.roll += gesturePose.roll;
        pose.front += (1 - pose.front) * gesturePose.front;
        pose.slip += gesturePose.slip;
        pose.fin += gesturePose.fin;
        pose.power *= 1 + gesturePose.power;
        pose.curl += gesturePose.curl;
        pose.nod += gesturePose.nod;
    }
    Point mouse = local(cursor, s);
    if (move < 0 && !trick) {
        pose.front += (1 - pose.front) * rhythm.front;
        pose.fin += rhythm.fin;
        pose.curl += rhythm.curl;
        pose.nod += rhythm.nod;
        pose.power *= 1 + rhythm.power;
        pose.roll += rhythm.roll;
        pose.kick += rhythm.kick;
        pose.sweep += rhythm.sweep;
    }
    double up = center.y - r.y - 40 * scale, down = r.y + r.h - center.y - 40 * scale;
    bool avoid = hasCursor && s.freeSwim && !crossing && !playing && !reduced && !resting() &&
                 !turning && look < .05 && gesture.hover == 0 && hold <= 0 &&
                 (!pressed || workArea.dragging) && std::abs(gesture.angleSum) < .3;
    auto lead = avoid ? workAhead(&workArea, center.x, center.y, heading, -1, mouse.x, mouse.y,
                                  scale, ocean.detour != 0, course.mode == CourseVisit)
                      : WorkLead{};
    double offset = oceanAvoid(&ocean, lead.forward, lead.up, up, down, scale, dt, avoid);
    center.y -= limitLift(rhythm.lift * scale + offset, up, down);
    if (look > 0) tilt += sign * look * std::clamp((mouse.y - center.y) / 90, -.22, .22);
    if (trick) poseMove(pose, center, tilt, dt, k);
    if (eating) {
        auto jaw = feedingJaw(k, scale, heading, -tilt);
        if (bank < .35) contact(s, {center.x + jaw.x, center.y - jaw.y});
    } else if (chasing)
        contact(s, {center.x + nose * std::cos(tilt), center.y + nose * std::sin(tilt) + 3 * scale});

    bool near = hasCursor && std::abs(mouse.x - center.x) < 56 * scale + 44 &&
                std::abs(mouse.y - center.y) < 30 * scale + 26;
    bool busy = playing || look > .05 || gesture.hover || std::abs(gesture.angleSum) > .5;
    nearbyLife = !party.mask && !resting() && s.grow && (s.nearby == 1 || (s.nearby == 0 && charging)) &&
                 quiet && !near && !busy && !reduced && keyTime < 1 &&
                 !(s.friends() & ~s.dismissed) && s.partner < 0;
    bool muted = ambientMute(&ambient, move >= 0, quiet && party.idle >= 3 && !near && !reduced);
    double opacity = muted ? .18 : busy ? 1 : near ? .22 : s.typing == 1 && keyTime > 7 ? .48 : 1;
    fade += (opacity - fade) * std::min(1., dt * (near || muted ? 8 : 4));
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
    bool clear = !hasCursor || std::abs(mouse.x - center.x) > 98 * scale + 22 ||
                 std::abs(mouse.y - center.y) > 55 * scale + 18;
    shoal(s, heading, tilt, dt, quiet && clear && !dive);
    if (!muted) effects(s, pose, tilt, sign, false);
    Color raw[112 * 60];
    uint8_t mask[112 * 60];
    double air = breath >= 0 ? breath / 1.45 : rhythm.air;
    if (ambient.active) air = gesturePose.breath > 0 ? gesturePose.breath : -1;
    double afterBite = bubbleUntil > 0 && (love <= 0 || game == 6) && game != 3
                       ? age - bubbleUntil + .55 : -1;
    bool bitten = afterBite >= 0 && afterBite < .52;
    if (move < 0 && !trick && (chaseDrive > 0 || chaseReach > 0 || bitten)) {
        auto stroke = feedingStroke(k, strokeTime, chaseDrive, chaseReach, afterBite,
                                    pose.front, pose.power, reduced);
        pose.power += stroke.power;
        pose.curl += stroke.curl;
        pose.fin += stroke.fin;
        pose.nod += stroke.nod;
        pose.gape = stroke.gape;
        pose.roll += stroke.roll;
        pose.flex += stroke.flex;
        pose.sweep += stroke.sweep;
        pose.kick += stroke.kick;
        if (chasing || bitten) air = -1;
    }
    paint(s, raw, mask, pose, strokeTime, resting() ? 0 : load, stage,
          k < 4 && move < 0 && !resting() && quiet && !reduced ? air : -1.);
    if (nearbyLife) drawVisitors(s, raw, pose.front);
    if (resting() && !reduced && pose.front < .45) restingBubbles(raw, party.idle);
    if (s.grow && s.harbor[SeaOwned])
        seaPaintScene(raw, s.harbor.data(), reduced ? 0 : phase, pose.front, pose.roll,
                 s.harbor[SeaWater] == 16 ? seaMonth() : 1, !reduced && big && move >= 0,
                 !reduced && bubbleUntil > age, !quiet, party.mask != 0 || nearbyLife);
    if (gesturePose.mouth > 0 && !turning && move < 0) bite(raw, k, gesturePose.mouth);
    if (cue.bubble > 0) catch_bubbles(raw, cue.bubble);
    if (bitten && !reduced && !turning) catch_bubbles(raw, afterBite / .52);
    if (big && move >= 0) {
        if (k == 4) bite(raw, k, pulse(move, .36, .77, 1.04));
        if (k == 5)
            bite(raw, k,
                 (range(move, .26, .83) - range(move, 4.56, 5.18)) *
                     (.80 - .16 * std::cos(5.4 * move)));
    }
    blit(im, raw, 112, 60, w / 2, h / 2, scale, tilt, sign > 0, clickable ? &body : nullptr, mask);
    if (!muted) effects(s, pose, tilt, sign, true);
    if (quiet && !resting() && !near && (showXP > 0 || spark > 0) && s.grow && s.showXP &&
        !reduced && !game && move < 0 && result <= 0) {
        int level = s.active().level();
        double pct = level == 100 ? 1
                                  : (s.active().xp - threshold(level)) /
                                        double(threshold(level + 1) - threshold(level));
        notice(im, spark > 0 ? level : 0, pct, extra);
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
