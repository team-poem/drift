#pragma once
// Included in tests.cpp after Sandbox. All writes use a disposable account.
void testEncounters() {
    Sandbox h;
    State s;
    s.rollDay(750000);
    s.begin();
    s.distance = s.active().totalTokens = 25000000;
    s.earn(threshold(100));
    assert(s.unlocked() == SeaStops - 1 && s.sightings == 0 && s.save(h.dir));
    const auto path = h.dir / "state.json";
    auto legacy = nlohmann::json::parse(std::ifstream(path));
    legacy.erase("sightings");
    std::ofstream(path) << legacy;
    assert(s.load(h.dir) && !s.sightings && s.distance == 25000000);
    auto xp = s.active().xp;
    Swim v;
    v.party.seed = 901;
    std::set<std::string> names, namesKo;
    std::set<std::array<Color, 112 * 60>> pictures;
    for (int i = 0; i < SeaStops; ++i) {
        s.region = i;
        auto scene = seaEncounter(i);
        names.insert(scene.name);
        namesKo.insert(scene.koName);
        double start = encounterStart(v.party.seed, i);
        assert(start >= 100 && start < 220);
        assert(encounterTime(start - .01, v.party.seed, i) < 0);
        assert(encounterTime(start + 14, v.party.seed, i) < 0);
        assert(encounterVisitorOpacity(start - .5, v.party.seed, i) == .5);
        assert(encounterVisitorOpacity(start + 7, v.party.seed, i) == 0);
        assert(encounterVisitorOpacity(start + 14.5, v.party.seed, i) == .5);
        v.party.idle = start + 4;
        std::array<Color, 112 * 60> pixels{};
        v.dirty = v.nearbyLife = false;
        v.drawVisitors(s, pixels.data(), 0);
        assert(!v.dirty && std::all_of(pixels.begin(), pixels.end(), [](auto p) { return !p; }));
        v.nearbyLife = true;
        pixels.fill(0xffdd5533);
        v.drawVisitors(s, pixels.data(), 0);
        assert(!v.dirty && std::all_of(pixels.begin(), pixels.end(), [](auto p) { return p == 0xffdd5533; }));
        pixels.fill(0);
        v.drawVisitors(s, pixels.data(), 1);
        assert(!v.dirty && encounterCount(s.sightings) == i);
        v.drawVisitors(s, pixels.data(), 0);
        assert(v.dirty && encounterCount(s.sightings) == i + 1 && s.active().xp == xp);
        pictures.insert(pixels);
        auto previous = pixels;
        v.dirty = false;
        pixels.fill(0);
        v.party.idle += 2;
        v.drawVisitors(s, pixels.data(), 0);
        assert(!v.dirty && pixels != previous);
    }
    assert(names.size() == SeaStops && namesKo.size() == SeaStops && pictures.size() == SeaStops);
    assert(s.save(h.dir));
    State restored;
    assert(restored.load(h.dir) && restored.sightings == s.sightings && restored.active().xp == xp);
}
