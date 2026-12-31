#pragma once
#include "internal.hpp"
#include <cassert>

namespace drift {
inline void workAreaTests() {
    WorkArea area{};
    // A parked cursor and a click don't mark an entire display busy.
    for (int i = 0; i < 20; ++i) workSample(&area, i * .15, -620, 400, i == 2);
    assert(workActivity(&area, -1280, 0, 1280, 800) == 0);
    // A fast selection still protects its middle after the cursor leaves.
    workSample(&area, 3, -620, 400, true);
    workSample(&area, 3.15, -235, 400, true);
    workSample(&area, 3.16, -235, 400, false);
    workSample(&area, 3.3, 780, 190, false);
    assert(workActivity(&area, -1280, 0, 1280, 800) > .6);
    assert(workActivity(&area, 0, 0, 1280, 800) == 0);
    auto ahead = workAhead(&area, -566, 400, 1, -1, 780, 190, 1, false, false);
    assert(ahead.forward > 70 && ahead.forward < 205 && std::abs(ahead.up) < 30);
    auto near = workAhead(&area, -566, 400, 1, -1, -545, 410, 1, false, false);
    assert(near.forward == 21 && near.up == -10);

    State s;
    s.freeSwim = true;
    Swim v;
    v.setup({{0, 0, 1280, 800}, {-1280, 0, 1280, 800}});
    v.workArea = area;
    v.target(s);
    assert(!v.crossing && v.goal.x > 0);
    v.pos = v.goal;
    v.target(s);
    assert(v.crossing && v.next == 1); // At most one extra local leg.
    v.setup({{0, 0, 1280, 800}, {-1280, 0, 1280, 800}}, true);
    assert(workActivity(&v.workArea, -1280, 0, 1280, 800) == 0);
    v.workArea = area;
    s.freeSwim = false;
    v.target(s);
    assert(v.crossing && v.next == 1);
    // Over the same set of routes a busy display should receive fewer
    // visits. Keeping it reachable matters even during continuous work.
    int active = 0, usual = 0;
    for (unsigned seed = 1; seed <= 64; ++seed) {
        for (bool free : {false, true}) {
            v.setup({{0, 0, 1280, 800}, {-1280, 0, 1280, 800}, {1280, 0, 1280, 800}}, true);
            v.workArea = area;
            v.random.seed(seed);
            s.freeSwim = free;
            v.target(s);
            if (!v.crossing) v.target(s);
            if (v.next == 1) ++(free ? active : usual);
        }
    }
    assert(active > 0 && active < usual);
    workSample(&area, 24, 780, 190, false);
    assert(workActivity(&area, -1280, 0, 1280, 800) == 0);

    v.setup({{0, 0, 1280, 800}}, true);
    v.random.seed(21);
    v.target(s);
    auto original = v.goal;
    workSample(&v.workArea, 1, original.x - 60, original.y, true);
    workSample(&v.workArea, 1.1, original.x + 20, original.y, false);
    v.random.seed(21);
    v.target(s);
    assert(v.goal.x == original.x && std::abs(v.goal.y - original.y) > 100);

    s.freeSwim = s.react = true;
    for (int fps : {12, 24, 60}) {
        Swim pass;
        pass.setup({{0, 0, 1280, 800}});
        pass.lastLane = 3;
        pass.pos = {255, 408};
        pass.goal = {1100, 408};
        pass.idle = false;
        pass.inputAge = 0;
        Stats load{};
        load.cpu = .7;
        bool passed = false;
        for (int i = 0; i < fps * 6; ++i) {
            if (i == 0) pass.pointer({408, 408}, true);
            if (i == 1) pass.pointer({690, 408});
            if (i == 2) pass.pointer({1230, 700});
            pass.animate(s, load, 1. / fps);
            if (pass.pos.x > 475 && pass.pos.x < 535) {
                assert(std::abs(pass.body.y + pass.body.image.h / 2 - 408) > 25);
                passed = true;
            }
        }
        assert(passed && !pass.gesture.hover && !pass.game);
        pass.reduced = true;
        pass.animate(s, load, 1. / fps);
        assert(!pass.workArea.started);
    }
}
} // namespace drift
