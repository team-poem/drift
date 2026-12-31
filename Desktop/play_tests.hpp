#pragma once
#include "internal.hpp"
#include <cassert>
#include <set>

namespace drift {
inline void testStrokeResponse() {
    for (int k = 0; k < 6; ++k) {
        State s;
        s.freeSwim = true;
        s.react = false;
        s.kind = s.active().species = k;
        Swim v;
        v.setup({{0, 0, 1900, 900}});
        v.lastLane = 3;
        v.pos = {345, 540};
        v.goal = {1400, 165};
        v.yaw = v.turnGoal = 1;
        for (int i = 0; i < 18; ++i) v.animate(s, {}, 1. / 60);
        assert(v.cycle.species == k && v.cycle.shoulder > v.cycle.back);
        assert(v.cycle.back > v.cycle.stock && v.cycle.stock > 0);
        v.age = v.party.idle = 8;
        for (int event : {6, 7}) {
            v.reaction = {};
            driftReact(&v.reaction, event, v.age, true);
            for (int i = 0; i < 50; ++i) v.animate(s, {}, 1. / 60);
            assert(event == 6 ? v.ocean.day.lift < -4 : v.ocean.day.lift > 4);
        }
        v.reduced = true;
        v.animate(s, {}, .05);
        assert(!v.ocean.day.lift && !v.reaction.kind);
    }
}

inline void testCourseChanges() {
    {
        State s;
        s.freeSwim = true;
        Swim v;
        v.setup({{0, 0, 1800, 900}});
        v.lastLane = 3;
        v.pos = {800, 450};
        v.goal = {1400, 450};
        v.age = v.party.idle = 42;
        v.animate(s, {}, 1. / 60);
        v.reaction.working = 1;
        v.reaction.sampled = v.age;
        v.reaction.frame = v.age;
        v.reaction.depth = 1;
        v.ocean.day.lift = -24;
        v.yaw = .34;
        v.turnGoal = 1;
        for (int i = 0; i < 90; ++i) {
            driftSampleWork(&v.reaction, 1, v.age);
            v.animate(s, {}, 1. / 60);
            assert(v.ocean.day.lift < -22);
        }
        v.focused = true;
        for (int i = 0; i < 150; ++i) v.animate(s, {}, 1. / 60);
        assert(v.reaction.depth == 0 && std::abs(v.ocean.day.lift) < .01);
    }
    for (int fps : {15, 60}) {
        State s;
        s.freeSwim = s.grow = s.ambientPlay = true;
        s.react = false;
        s.dismissed = 127;
        s.active().bond = 85;
        Swim v;
        v.setup({{-550, 0, 1800, 800}});
        v.lastLane = 3;
        v.pos = {-300, 260};
        v.goal = {1050, 260};
        v.yaw = v.turnGoal = 1;
        v.age = v.party.idle = 8;
        v.pointer({35, fps == 15 ? 260. : 430.});
        v.course.wait = .01;
        bool approached = false;
        for (int frame = 0; frame < 14 * fps; ++frame) {
            v.animate(s, {}, 1. / fps);
            if (frame == 0) assert(v.course.mode == CourseVisit);
            if (!v.course.mode) break;
            assert(v.cursor.x - v.pos.x > 56 * v.scale + 44 && !v.gesture.hover);
            if (v.course.glance > .8 && (fps == 15 || v.pos.y > 330)) approached = true;
        }
        assert(approached && !v.course.mode);
        v.inputAge = 0;
        v.idle = false;
        v.typing = true;
        v.pointer({1110, 400});
        for (int n = 0; n < 24 * fps; ++n) {
            v.animate(s, {}, 1. / fps);
            if (n < 2 * fps) assert(!v.course.mode);
            if (n > 4 * fps) assert(v.course.mode == CourseEdge);
        }
        assert(std::min(v.pos.y, 800 - v.pos.y) < 120);
        v.typing = false;
        for (int n = 0; n < 5 * fps; ++n) v.animate(s, {}, 1. / fps);
        assert(!v.course.mode);
        v.typing = true;
        v.reduced = true;
        for (int n = 0; n < 5 * fps; ++n) v.animate(s, {}, 1. / fps);
        assert(!v.course.mode);
    }
}

inline void testLivingOcean() {
    testCourseChanges();
    for (int fps : {15, 30, 60}) {
        State s;
        s.freeSwim = true;
        s.ambientPlay = false;
        Swim v;
        v.setup({{0, 0, 3500, 850}});
        v.lastLane = 3;
        v.pos = {280, 400};
        v.goal = {3090, 400};
        v.yaw = v.turnGoal = 1;
        v.party.seed = 532;
        v.age = 6;
        for (int n = 0; n < 13 * fps && !v.ocean.gesture.kind; ++n) v.animate(s, {}, 1. / fps);
        assert(v.ocean.gesture.kind && !v.ambient.active && !v.trick && v.pos.x > 280);
        for (int n = 0; n < fps; ++n) v.animate(s, {}, 1. / fps);
        v.typing = true;
        for (int n = 0; n < fps; ++n) v.animate(s, {}, 1. / fps);
        assert(!v.ocean.gesture.kind);
        v.ocean.gesture.wait = .01;
        for (int n = 0; n < fps; ++n) v.animate(s, {}, 1. / fps);
        assert(!v.ocean.gesture.kind);
        v.typing = false;
        v.reduced = true;
        for (int n = 0; n < 5 * fps; ++n) v.animate(s, {}, 1. / fps);
        assert(!v.ocean.gesture.kind);
    }
    for (int fps : {24, 30, 60}) {
        State s;
        s.freeSwim = s.click = s.react = true;
        Swim v;
        v.setup({{0, 0, 1600, 800}});
        v.lastLane = 3;
        v.pos = {255, 400};
        v.goal = {1320, 400};
        v.inputAge = 0;
        v.idle = false;
        v.pointer({552, 400});
        Stats load{};
        load.cpu = .72;
        for (int n = 0; n < 10 * fps; ++n) {
            v.animate(s, load, 1. / fps);
            assert(!v.gesture.hover && v.move < 0 && !v.party.mask);
            if (std::abs(v.pos.x - v.cursor.x) < 40)
                assert(std::abs(v.body.y + v.body.image.h / 2 - v.cursor.y) > 30);
        }
        assert(v.pos.x > v.cursor.x + 100);
    }
    const unsigned seeds[] = {2, 1, 14};
    for (int i = 0; i < 3; ++i) {
        State s;
        s.grow = s.ambientPlay = s.freeSwim = true;
        s.react = false;
        s.kind = s.active().species = 1;
        s.active().seed = seeds[i];
        s.dismissed = 127;
        Swim v;
        v.setup({{0, 0, 3000, 900}});
        v.lastLane = 3;
        v.pos = {280, 400};
        v.goal = {2350, 400};
        v.yaw = v.turnGoal = 1;
        v.age = v.party.idle = 6;
        v.animate(s, {}, 1. / 60);
        v.ocean.day.hour = 12;
        v.ocean.day.nextCheck = 55;
        assert(v.ocean.temper == i);
        v.ocean.breathAt = .15;
        for (int n = 0; n < 175; ++n) v.animate(s, {}, 1. / 60);
        assert(v.ocean.frame.lift > 20 && v.ocean.frame.air > 0);
        v.inputAge = 0;
        v.typing = true;
        double last = v.ocean.frame.lift;
        for (int n = 0; n < 66; ++n) {
            v.animate(s, {}, 1. / 60);
            assert(v.ocean.frame.air < 0 && std::abs(last - v.ocean.frame.lift) < 1.6);
            last = v.ocean.frame.lift;
        }
        assert(!v.ocean.breathing && !v.party.mask && last == 0);
        // Put the cursor beyond the stroke's bob so the expected side is
        // independent of the time of day and the starting tail phase.
        double side = i == 1 ? -1 : 1;
        v.pointer({v.pos.x + 150, v.pos.y + 12 * side});
        for (int n = 0; n < 180; ++n) v.animate(s, {}, 1. / 60);
        assert(v.ocean.offset * side > 12 && !v.party.mask && !v.nearbyLife);
        v.reduced = true;
        for (int n = 0; n < 150; ++n) v.animate(s, {}, 1. / 60);
        assert(v.ocean.frame.pace == 0 && v.ocean.offset == 0);
    }
}

inline void playTests() {
    testStrokeResponse();
    testLivingOcean();
    auto frame = [](Swim &v, State &s, int n) {
        for (int i = 0; i < n; i++)
            v.animate(s, {}, .05);
    };
    {
        State s;
        Swim v;
        v.setup({{0, 0, 1200, 780}});
        assert(v.startGame(s, 7));
        frame(v, s, 1);
        assert(v.food.visible && v.food.image.w == 80 && v.food.hits.empty());
        v.score = 7;
        v.remaining = .01;
        frame(v, s, 1);
        assert(!v.game && !v.food.visible && s.bestSlalom == 7 && s.lastSlalom == 7);
    }
    {
        State s;
        s.grow = true;
        s.today.plays = 3; // isolate the daily hunt bonus
        Swim v;
        v.random.seed(123);
        v.setup({{0, 0, 1200, 780}});
        for (int round = 0; round < 2; round++) {
            assert(v.startGame(s, 6));
            for (int i = 0; i < 400; i++) {
                assert(v.game == 6 && v.remaining > 0);
                v.pointer({v.foodX, v.foodY});
                frame(v, s, 1);
                if (i < 399) assert(v.food.visible && v.body.hits.empty());
            }
            assert(!v.game && v.resultHunt && !v.food.visible && v.dirty);
            assert(s.lastHunt == v.score && s.lastHunt >= 5 && s.bestHunt >= v.score);
            assert(s.today.huntWon && s.active().xp == 15 && s.active().bond == 2);
        }
        assert(v.startGame(s, 3));
        v.pointer({620, 400});
        frame(v, s, 60);
        assert(v.score == 1);
        v.pointer({699, 400});
        frame(v, s, 40);
        assert(v.score == 1);
        v.pointer({700, 400});
        frame(v, s, 40);
        assert(v.score == 2);
        v.animate(s, {}, 13);
        assert(!v.game && !v.resultHunt && s.lastHearts == 2 && s.bestHearts == 2);
        assert(v.startGame(s, 3));
        assert(!v.startGame(s, 3) && !v.game && s.lastHearts == 2);
    }
    {
        State s;
        s.grow = true;
        Swim v;
        v.setup({{0, 0, 1200, 780}});
        v.pointer(v.pos);
        frame(v, s, 23);
        assert(v.hover > 0 && v.look > 0);
        for (int dx : {-28, 28, -28}) {
            v.pointer({v.pos.x + dx * v.scale, v.pos.y});
            frame(v, s, 1);
        }
        assert(v.love > 0 && s.today.plays == 1 && s.active().bond == 1);
        for (bool enabled : {false, true}) {
            s.click = enabled;
            for (int i = 0; i <= 32; i++) {
                double a = i * pi / 16;
                v.pointer({v.pos.x + 80 * v.scale * std::cos(a), v.pos.y + 80 * v.scale * std::sin(a)});
                frame(v, s, 1);
            }
            assert((v.move >= 0) == enabled && v.body.hits.empty());
        }
        assert(v.big && s.today.plays == 2);
    }
    {
        State s;
        s.grow = true;
        Swim v;
        v.setup({{0, 0, 1280, 800}});
        s.quietEvolution = true;
        for (int n = 1; n <= 8; n++) {
            s.active().xp = threshold(moveLevels[n - 1]) - 1;
            assert(!v.perform(s, n));
            s.active().xp++;
            v.pointer(v.pos);
            assert(v.perform(s, n));
            assert(!v.perform(s, n));
            bool orbited = false;
            for (int f = 0; f < 130 && v.trick; f++) {
                frame(v, s, 1);
                if (v.trick) assert(v.body.visible && v.body.hits.empty());
                if (n == 4 && std::abs(v.body.y + v.body.image.h / 2 - v.pos.y) > 35) orbited = true;
                if (n == 8 && v.trick) assert(v.followers[7].visible);
            }
            assert(!v.trick && v.move < 0 && (n != 4 || orbited));
        }
        s.pod.push_back(Profile{});
        s.pod.back().species = 4;
        s.partner = 1;
        s.distance = 2500000;
        v.pointer({0, 0});
        frame(v, s, 82);
        assert(!v.nearbyLife && !v.body.hits.empty());
        auto visible = [&] {
            int n = 0;
            for (const auto &f : v.followers) n += f.visible;
            return n;
        };
        assert(visible() == 1 && v.followers[7].visible);
        assert(s.dismissed == 127 && s.nearby == 2);
        s.partner = -1;
        s.dismissed = 0;
        frame(v, s, 24);
        assert(visible() == 1 && !v.followers[7].visible);
        int first = v.party.mask;
        auto wait = [&](double seconds) {
            for (int i = 0; i < 1000 && v.party.idle < seconds; ++i) frame(v, s, 1);
            assert(v.party.idle >= seconds);
        };
        wait(9.8);
        assert(visible() == 1);
        wait(10.1);
        assert(visible() == 2 && (first & v.party.mask));
        wait(20.1);
        assert(visible() == 3);
        wait(39.8);
        assert(visible() == 3);
        wait(40.1);
        assert(visible() == 4);
        wait(41.8);
        assert(visible() == 7 && v.party.mask == 127);
        v.typing = true;
        v.inputAge = 0;
        frame(v, s, 6);
        assert(!visible());
        v.inputAge = 1e9;
        v.typing = false;
        wait(3.1);
        assert(visible() == 1 && v.party.mask != first);
        v.focused = true;
        frame(v, s, 12);
        assert(!visible() && !v.party.idle);
        v.focused = false;
        v.party.idle = 299.9;
        v.movedAt = v.age - 300;
        frame(v, s, 65);
        assert(v.resting() && v.party.rest == 1 && visible() == 7);
        v.pointer({8, 8});
        frame(v, s, 12);
        assert(!v.resting() && v.party.rest == 0 && !visible());
        v.typing = false;
        s.nearby = 0;
        s.dismissed = 127;
        frame(v, s, 40);
        assert(v.nearbyLife);
        v.charging = false;
        frame(v, s, 1);
        assert(!v.nearbyLife);
        s.nearby = 1;
        frame(v, s, 1);
        assert(v.nearbyLife);
        v.pointer(v.pos);
        frame(v, s, 1);
        assert(!v.nearbyLife);
        v.pointer({0, 0});
        v.typing = true;
        s.typing = 2;
        v.animate(s, {}, 14);
        assert(!v.body.visible && !v.nearbyLife);
        v.setup(v.screens, true);
        frame(v, s, 1);
        assert(v.body.visible);
    }
    // Follow every species through a solo visit. The first pass and
    // the turn at 24 seconds stay within the whale's normal envelope.
    for (int slot = 0; slot < 7; ++slot) {
        State s;
        s.grow = true;
        s.active().xp = threshold(70);
        s.distance = 2500000;
        s.dismissed = 127 ^ (1 << slot);
        Swim v;
        v.party.seed = 517;
        v.body.image.clear(230, 168);
        v.scale = 1;
        int id = companionID[slot];
        int fps = slot % 2 ? 24 : 60;
        double dt = 1. / fps, heading = slot % 2 ? -1 : 1;
        v.yaw = v.turnGoal = heading > 0;
        double orbit = 0, nod = 0;
        for (int frame = 1; frame < 54 * fps; ++frame) {
            auto old = v.followers[id];
            v.age = frame * dt;
            partyClock(&v.party, v.age, 0, dt);
            v.shoal(s, heading, 0, dt, true);
            auto &f = v.followers[id];
            if (!old.visible) continue;
            assert(f.visible && std::hypot(f.offset.x, f.offset.y) < 89);
            assert(std::hypot(f.offset.x - old.offset.x, f.offset.y - old.offset.y) < 125 * dt);
            if (v.age > 24 && v.age < 35)
                orbit += std::atan2(old.offset.x * f.offset.y - old.offset.y * f.offset.x,
                                    old.offset.x * f.offset.x + old.offset.y * f.offset.y);
            nod = std::max(nod, std::abs(v.socialSwim.nod));
        }
        assert(v.socialSwim.count == 4 && nod > .07 && std::abs(orbit) > 4.4);
        v.reduced = true;
        v.party.idle = 90;
        v.shoal(s, heading, 0, dt, true);
        assert(!v.socialSwim.mode);
        v.reduced = false;
        v.ocean.breathing = 1;
        v.shoal(s, heading, 0, dt, true);
        assert(!v.socialSwim.mode);
        v.ocean.breathing = 0;
        v.shoal(s, heading, 0, dt, true);
        assert(v.socialSwim.mode);
        auto pose = v.socialSwim;
        for (int step = 0; step < fps / 2; ++step) {
            partyClock(&v.party, 0, 1, dt);
            v.shoal(s, heading, 0, dt, false);
            assert(!v.socialSwim.nod);
            if (v.followers[id].visible) {
                assert(v.socialSwim.mode == pose.mode && v.socialSwim.elapsed == pose.elapsed);
            }
        }
        assert(!v.socialSwim.mode && !v.socialSwim.nod);
    }
    for (double dir : {-1., 1.}) {
        for (double slope : {-1., 1.}) {
            State s;
            s.kind = 1;
            s.freeSwim = true;
            Swim v;
            v.setup({{0, 0, 1400, 960}});
            frame(v, s, 1);
            v.pos = {700, 480};
            v.goal = {700 + 180 * dir, 480 + 430 * slope};
            v.yaw = .5;
            assert(v.leap(true));
            frame(v, s, 4);
            assert(v.move == 0);
            int y = v.body.y;
            bool seenStrike = false;
            for (int i = 0; i < 330; ++i) {
                v.animate(s, {}, 1. / 60);
                if (v.move > 0) {
                    assert(v.yaw == (dir > 0 ? 1 : 0));
                    if (v.move > 1.94 && v.move < 2.0) seenStrike = true;
                }
                assert(std::abs(v.body.y - y) < 6);
                y = v.body.y;
            }
            assert(v.move < 0 && seenStrike && v.pitch * slope < -.55);
            auto load = tailBeat(1, .40), strike = tailBeat(1, .62);
            assert(load.pitch < -.4 && load.flex < -.7 && strike.pitch > .2 && strike.kick > .8);
        }
    }
    for (bool vertical : {false, true}) {
        State s;
        Swim v;
        v.setup({vertical ? Rect{0, 600, 800, 600} : Rect{800, 0, 800, 600}, {0, 0, 800, 600}});
        assert(v.links.size() == 1);
        auto edge = v.links.front();
        assert(edge.from == 1 && edge.to == 0 && edge.vertical == vertical);
        v.alignShifts[edge.key] = 70;
        v.alignScales[edge.key] = 150;
        v.align(0);
        frame(v, s, 1);
        assert(v.body.hits.empty() && v.food.hits.empty() && v.food.visible);
        assert((vertical ? v.food.x - v.body.x : v.food.y - v.body.y) == 70);
        auto &line = v.food.image;
        assert(line.pixels[vertical ? 59 + 48 : (59 + 48) * line.w] == 0xff34ccff);
        v.align(0, true);
        for (int pass = 0; pass < 2; pass++) {
            v.animate(s, {}, pass ? 4 : 2);
            assert(v.preview && !v.food.visible && v.body.visible && v.body.hits.empty());
            auto middle = edge.middle;
            int left = 0, right = 0;
            for (int y = 0; y < v.body.image.h; y++)
                for (int x = 0; x < v.body.image.w; x++) {
                    if (!v.body.image.pixels[y * v.body.image.w + x]) continue;
                    int px = v.body.x + x, py = v.body.y + y;
                    if (vertical ? py < middle.y : px < middle.x)
                        left++;
                    else
                        right++;
                }
            assert(left > 0 && right > 0);
        }
        v.animate(s, {}, 2);
        assert(!v.preview && v.food.visible && s.shifts.empty() && s.scales.empty());
        v.align();
        assert(!v.body.visible && !v.food.visible);
        s.shifts = v.alignShifts;
        s.scales = v.alignScales;
        v.pos = edge.middle;
        v.straight = v.crossing = true;
        v.crossEdge = 0;
        Point p =
            v.local({edge.middle.x + (vertical ? 85 : 15), edge.middle.y + (vertical ? 15 : 85)}, s);
        assert(std::hypot(p.x - edge.middle.x - 10, p.y - edge.middle.y - 10) < .001);
        v.body.image.clear(40, 40);
        v.body.visible = true;
        v.body.x = int(edge.middle.x) - 20;
        v.body.y = int(edge.middle.y) - 20;
        v.body.hits.assign(40 * 40, 1);
        v.project(s, v.pos);
        int cx = int(edge.middle.x) - v.body.x, cy = int(edge.middle.y) - v.body.y;
        assert(v.body.hit(cx - 10, cy - 10));
        assert(!v.body.hit(cx + 10, cy + 10));
        assert(v.body.hit(cx + (vertical ? 85 : 15), cy + (vertical ? 15 : 85)));
    }
    {
        State s;
        s.grow = true;
        Swim v;
        v.setup({{0, 0, 1280, 800}});
        frame(v, s, 1);
        double before = v.scale;
        s.earn(threshold(5));
        frame(v, s, 8);
        assert(!s.evolved && !s.levelUp && v.spark > 0 && v.trick && v.scale == before);
        frame(v, s, 10);
        assert(v.scale > before && v.move >= 0);
        frame(v, s, 100);
        assert(!v.trick && v.move < 0 && !v.body.hits.empty());
        v.spout();
        frame(v, s, 1);
        assert(v.breath > 0);
        frame(v, s, 35);
        assert(v.breath < 0);
        s.ambientPlay = true;
        v.nextMove = v.age;
        v.party.idle = 5;
        frame(v, s, 1);
        assert(!v.ambient.active && v.move < 0);
        v.age = v.party.idle = 60;
        v.yaw = v.turnGoal = 1;
        v.goal = {1100., 400.};
        v.pos = {320., 400.};
        frame(v, s, 20);
        assert(v.ambient.active && v.move < 0 && v.ambient.frame.lift > 0);
        v.focused = true;
        frame(v, s, 1);
        assert(v.ambient.active && v.ambient.release > 0);
        frame(v, s, 20);
        assert(!v.ambient.active && v.ambient.frame.lift == 0);
        v.focused = false;
        v.age = v.party.idle = 65;
        v.nextMove = v.age;
        v.ambient.visits = 3;
        frame(v, s, 1);
        assert(v.move >= 0 && !s.today.plays);
        v.typing = true;
        frame(v, s, 10);
        assert(v.ambient.muted && v.fade < .2);
        frame(v, s, 80);
        assert(!v.ambient.muted && v.move < 0);
        assert(v.leap(true));
        frame(v, s, 10);
        assert(!v.ambient.muted && v.fade > .9);
    }
    for (int kind = 0; kind < 6; ++kind) {
        State s;
        Swim v;
        v.setup({{0, 0, 1400, 880}});
        s.kind = kind;
        s.ambientPlay = true;
        v.nextMove = 60;
        v.age = v.party.idle = 60;
        v.lastLane = 3;
        v.goal = {1220., v.pos.y};
        frame(v, s, int(ambientDuration(kind) * 10));
        assert(v.ambient.active);
        int x = v.body.x, y = v.body.y;
        v.drop(false);
        v.animate(s, {}, 1. / 60);
        assert(v.food.visible && v.ambient.release > 0);
        assert(std::hypot(v.body.x - x, v.body.y - y) < 4);
        frame(v, s, 20);
        assert(!v.ambient.active);
    }
    // Food lands behind the swimmer. Turn once, build speed and reach the bait mouth first.
    for (int kind = 0; kind < 6; ++kind) {
        for (int fps : {24, 60}) {
            State s;
            s.grow = true;
            s.kind = s.active().species = kind;
            s.active().form = 2;
            s.active().xp = threshold(20);
            s.today.counts.fresh[0] = 5000;
            Swim v;
            v.random.seed(123);
            v.setup({{0, 0, 1280, 800}});
            v.pos = {990., 590.};
            v.goal = {1100., 570.};
            v.yaw = v.turnGoal = 1;
            v.dropAt(true, {120., 0.});
            int turns = 0;
            double peak = 0;
            for (int i = 0; i < 6 * fps && !s.today.catches; ++i) {
                double yaw = v.yaw, pitch = v.depth.angle;
                v.animate(s, {}, 1. / fps);
                turns += (v.yaw > .5) != (yaw > .5);
                assert(std::abs(v.yaw - yaw) < 1.5 / fps);
                assert(std::abs(v.depth.angle - pitch) < 2.5 / fps);
                peak = std::max(peak, v.chaseDrive);
            }
            assert(turns == 1 && peak > .85 && v.chaseReach > .65);
            assert(s.today.catches == 1 && !v.food.visible);
        }
    }
    for (bool reverse : {false, true}) {
        State s;
        s.grow = true;
        s.today.counts.fresh[0] = 5000;
        Swim v;
        v.random.seed(11);
        v.setup({{-800, 0, 800, 600},
                 {0, 0, 800, 600},
                 {800, 0, 800, 600},
                 {800, 600, 800, 600},
                 {800, 1200, 800, 600}});
        for (auto &link : v.links) {
            s.shifts[link.key] = 45;
            s.scales[link.key] = reverse ? 140 : 70;
        }
        v.screen = reverse ? 4 : 0;
        v.pos = {v.screens[v.screen].x + 400., v.screens[v.screen].y + 300.};
        v.dropAt(true, reverse ? Point{-500, 0} : Point{1300, 1200});
        std::set<int> visited;
        for (int i = 0; i < 500; i++) {
            frame(v, s, 1);
            visited.insert(v.screen);
            if (!v.food.visible) break;
            assert(v.food.hits.empty());
            v.pointer({double(i), 15});
            v.typing = true;
        }
        assert(visited.size() == 5 && s.today.catches == 1 && !v.food.visible);
        frame(v, s, 4);
        assert(s.today.catches == 1 && v.rest > 0);
    }
    {
        State s;
        s.grow = true;
        Swim v;
        v.setup({{0, 0, 1280, 800}});
        v.drop(true);
        frame(v, s, 5);
        assert(v.food.visible);
        v.focused = true;
        frame(v, s, 1);
        assert(v.autoQueued && !v.food.visible);
        v.animate(s, {}, 150);
        assert(!v.autoQueued);
        v.focused = false;
        v.reduced = true;
        v.drop(true);
        frame(v, s, 1);
        assert(!v.autoQueued && !v.food.visible);
    }
    {
        State s;
        s.grow = true;
        s.today.counts.fresh[0] = 5000;
        Swim v;
        v.setup({{0, 0, 1280, 800}});
        v.dropAt(true, {250, 770});
        frame(v, s, 2);
        assert(v.food.visible && v.origin.y == 770);
        v.focused = true;
        v.animate(s, {}, 45);
        assert(v.autoQueued && !v.food.visible);
        v.focused = false;
        frame(v, s, 160);
        assert(!v.autoQueued && !v.food.visible && s.today.catches == 1);
        s.freeSwim = false;
        s.afterCross = 1;
        s.lane = 2;
        frame(v, s, 1);
        assert(v.goal.y < 100 && v.exiting);
        v.pos = v.goal;
        frame(v, s, 2);
        assert(!v.body.visible && v.sleeping > 9);
        s.freeSwim = true;
        frame(v, s, 1);
        assert(v.body.visible && v.sleeping == 0);
    }
}
} // namespace drift
