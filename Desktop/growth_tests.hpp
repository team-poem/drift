#pragma once
// Included inside tests.cpp after Sandbox and checkPanel.
void growthStateTests() {
    Profile swimmer;
    for (int level = 2; level <= 100; ++level) {
        swimmer.xp = threshold(level) - 1;
        assert(swimmer.level() == level - 1);
        ++swimmer.xp;
        assert(swimmer.level() == level);
    }
    Day current;
    for (int point = 1; point <= 320; ++point) {
        double edge = point - .5;
        current.counts.fresh[0] = std::uint64_t(std::ceil(10 * edge * edge)) - 1;
        assert(current.tokenXP() == 49 + point && current.untilXP() == 1);
        ++current.counts.fresh[0];
        assert(current.tokenXP() == 50 + point && current.untilXP() == (point == 320 ? 0 : 20 * point));
    }
    Sandbox h;
    State s;
    s.rollDay(750000);
    s.begin();
    auto seed = s.active().seed;
    assert(seed && s.width() == 68 && !s.canAdopt() && !s.adopt("Tiny", 2));
    assert(!s.rename("  \t") && s.rename("   푸른　 바다  ") && s.active().name == "푸른 바다");
    assert(!s.catchFood() && !s.completeHunt(4));
    assert(s.play() == 5 && s.focus() == 20 && s.active().level() == 1);
    assert(s.completeHunt(5) == 15 && !s.completeHunt(6) && s.active().bond == 3);
    assert(s.today.xp == 40 && s.today.activityXP() == 40 && s.active().level() == 2);
    s.setSpecies(3);
    assert(s.kind == 3 && s.active().species == 3 && s.active().xp == 40);
    s.autoEvolve = false;
    s.earn(threshold(20) - 40);
    assert(s.active().pending() && s.active().stage() == 0 && !s.evolve(2, 1));
    assert(s.evolve(1, 4) && s.active().route == 0 && s.active().stage() == 1);
    s.autoEvolve = true;
    s.advance();
    assert(s.active().pending() && s.active().stage() == 1 && !s.evolve(2, 6));
    assert(s.evolve(2, 4) && s.active().route == 4 && s.active().stage() == 2);
    assert(s.evolve(2, 3) && s.active().route == 3);
    s.earn(threshold(100) - s.active().xp);
    assert(s.active().stage() == 5 && !s.active().pending() && s.canAdopt());
    constexpr double widths[] = {168, 100, 112, 68};
    for (int i = 0; i < 4; ++i) {
        s.growthMode = i;
        assert(s.width() == widths[i] && s.displayStage() == (i == 3 ? 0 : 5));
    }
    s.grow = false;
    assert(!s.focus() && !s.play() && !s.consume({}) && s.width() == 112 && s.displayStage() == 2);
    s.setSpecies(5);
    s.begin();
    assert(s.kind == 3 && s.active().seed == seed && s.active().name == "푸른 바다");
    s.growthMode = 0;
    assert(s.adopt("Pip", 3) && s.index == 1 && s.pod.size() == 2 && s.active().seed != seed);
    assert(!s.completeHunt(5) && s.active().bond == 0 && s.today.sessions == 1);
    assert(s.play() == 5 && s.play() == 5 && !s.play());
    s.partner = 0;
    s.scales["0-1"] = 115;
    s.quietEvolution = true;
    s.showMix = true;
    s.sources = 17;
    Tokens t;
    t.cached[0] = 100;
    t.fresh[1] = 5000;
    assert(!s.consume(t) && !s.workDays && !s.accent() && !s.distance);
    t.fresh[0] = 1000;
    assert(s.consume(t) == 60 && s.today.untilXP() == 103 && s.workDays == 1);
    assert(s.accent() == 0xef956d && !s.levelUp);
    s.tint = false;
    assert(!s.accent());
    s.tint = true;
    s.rollDay(750029);
    assert(!s.today.huntWon && s.today.untilXP() == 1 && !s.today.plays && !s.today.sessions);
    t.fresh[0] = 0;
    t.fresh[5] = 1000;
    assert(s.consume(t) == 60 && s.accent() == 0xacb98d && s.workDays == 2);
    assert(s.today.counts.fresh[5] == 1000 && s.active().totalTokens == 2000 && s.distance == 2000);
    assert(s.save(h.dir));
    State loaded;
    assert(loaded.load(h.dir) && loaded.pod.size() == 2 && loaded.index == 1 && loaded.partner == 0);
    assert(loaded.pod[0].seed == seed && loaded.pod[0].route == 3 && loaded.active().name == "Pip");
    assert(loaded.showMix && !loaded.showTotals && loaded.quietEvolution && !loaded.evolved);
    assert(loaded.scales["0-1"] == 115 && loaded.mix() == s.mix() && loaded.accent() == s.accent());
    loaded.rollDay(750000);
    assert(loaded.today.huntWon && loaded.today.plays == 3 && loaded.accent() == 0xef956d);
    loaded.rollDay(750030);
    assert(loaded.accent() == 0x69ddac && loaded.recent.size() == 1);
    loaded.rollDay(750059);
    assert(!loaded.accent() && loaded.recent.empty());
    assert(loaded.select(0) && loaded.partner == -1 && !loaded.select(-1));
}
void achievementTests() {
    State s;
    s.rollDay(760000);
    s.begin();
    s.sources = 1;
    Tokens t;
    t.fresh[0] = 100000;
    assert(s.consume(t) == 180 && s.achievements == 1 && s.workDays == 1 && s.today.badges == 1);
    assert(!s.consume({}));
    for (int i = 0; i < 5; ++i)
        assert(s.catchFood() == 12);
    assert(s.catchFood() == 1 && s.today.catchXP() == 61 && s.today.xp == 241);
    for (int i = 0; i < 100; ++i) {
        s.rollDay(760000 + i);
        t.fresh[0] = 1;
        int xp = s.consume(t);
        if (i == 6 || i == 99) assert(xp == 80);
        for (int n = 0; n < 3; ++n) {
            assert(s.focus() == (i == 3 && n == 0 ? 50 : 20));
            s.play();
        }
        assert(!s.focus() && !s.play());
    }
    assert(s.achievements == 31 && s.workDays == 100 && s.active().bond == 100);
    t.fresh[0] = 2500000;
    s.consume(t);
    assert(s.achievements == 63 && s.region == 6 && s.today.untilXP() == 0);
    s.region = 1;
    assert(!s.consume(t) && s.region == 1);
    assert(s.recent.size() == 29 && s.active().stage() == 1);
    assert(s.evolve(2, 4) && s.region == 1 && s.active().route == 4);
}
void legacyGrowthTests() {
    Sandbox h;
    std::ofstream(h.dir / "state.json") << R"({
      "version":1, "species":3, "owned":33, "dismissed":1, "sources":16,
      "speed":1, "size":2, "food":2, "korean":true, "growth":true, "click":true,
      "updates":false, "react":true, "light":false, "free":true, "eco":false,
      "tokens":120000, "spent":9, "region":2, "alignment":{"left":-90},
      "pod":[{"xp":8500,"hat":1,"dye":0},{"xp":0,"hat":0,"dye":0},
             {"xp":0,"hat":0,"dye":0},{"xp":60,"hat":0,"dye":1},
             {"xp":0,"hat":0,"dye":0},{"xp":0,"hat":0,"dye":0}],
      "day":{"date":2025364, "plays":2, "sessions":2, "catches":1, "snacks":0,
             "new":[0,0,0,0,1000], "cached":[0,0,0,0,20]}})";
    auto contents = [](const fs::path &path) {
        std::ifstream file(path, std::ios::binary);
        return std::string(std::istreambuf_iterator<char>(file), {});
    };
    auto original = contents(h.dir / "state.json");
    auto backup = h.dir / "state-v1.json";
    State s;
    assert(s.load(h.dir) && s.ko && s.grow && s.index == 1 && s.pod.size() == 2);
    assert(s.kind == 3 && s.active().xp == 60 && s.active().dye == 1);
    assert(s.pod[0].hat == 1 && s.pod[0].xp == 8500 && s.pod[0].stage() == 3 && s.canAdopt());
    assert(s.pearls() == 111 && s.region == 2 && s.shifts["left"] == -90);
    assert(s.today.xp == 122 && s.today.counts.fresh[4] == 1000 && !s.today.counts.fresh[5]);
    assert(!fs::exists(backup));
    assert(s.save(h.dir));
    assert(contents(backup) == original);
#ifndef _WIN32
    for (const auto &file : {backup, h.dir / "state.json"}) {
        auto permissions = fs::status(file).permissions();
        assert((permissions & (fs::perms::group_all | fs::perms::others_all)) == fs::perms::none);
    }
#endif
    // Simulate restoring the backup, then upgrading again with a different existing backup.
    Sandbox other;
    auto target = other.dir / "state.json";
    fs::copy_file(backup, target);
    std::ofstream(other.dir / "state-v1.json") << "different";
    State restored;
    assert(restored.load(other.dir) && restored.active().xp == 60 && restored.pod[0].hat == 1);
    assert(restored.save(other.dir));
    assert(contents(other.dir / "state-v1.json") == "different");
    assert(contents(other.dir / "state-v1-2.json") == original);
    std::ofstream(target, std::ios::binary) << original;
    assert(restored.load(other.dir) && restored.save(other.dir));
    assert(!fs::exists(other.dir / "state-v1-3.json"));
    // Do not overwrite a save that changed between migration and first write.
    std::ofstream(target, std::ios::binary) << original;
    assert(restored.load(other.dir));
    std::ofstream(target) << "changed";
    assert(!restored.save(other.dir) && contents(target) == "changed");
    State again;
    assert(again.load(h.dir) && again.active().seed == s.active().seed &&
           again.bestLevel() == s.bestLevel());
    assert(again.today.date == 739616 && again.today.sessions == 2 && again.focusCount == 2);
    // An invalid member must not partially replace a previously loaded pod.
    s.pod[0].form = 5;
    assert(s.save(h.dir));
    assert(!again.load(h.dir) && again.index == 1 && again.pod[0].form == 3);
}
void outfitTests() {
    std::array<Color, 112 * 60> plain, dyed, dressed;
    std::array<uint8_t, 112 * 60> mask, initial;
    for (int k = 0; k < 6; ++k) {
        for (int stage : {0, 2, 5}) {
            for (int i = 0; i < 3; ++i) {
                Pose pose{};
                pose.front = i == 1 ? .85 : 0;
                pose.power = 1;
                pose.roll = i * pi * .5;
                auto render = [&](auto &image, int dye, int hat) {
                    swimmer(image.data(), mask.data(), &pose, .6, k, 0, stage, 5, dye, hat, -1, 49452,
                            0xef956d, 0);
                };
                render(plain, 0, 0);
                initial = mask;
                for (int item = 1; item <= 5; ++item) {
                    render(dyed, item, 0);
                    assert(initial == mask && dyed != plain);
                    render(dressed, item, item);
                    assert(initial == mask && dressed != dyed);
                    for (size_t j = 0; j < plain.size(); ++j) {
                        assert((plain[j] >> 24) == (dyed[j] >> 24));
                        if (plain[j] == 0xff091936 || plain[j] == 0xfff4fff8)
                            assert(plain[j] == dressed[j]);
                    }
                }
            }
        }
    }
}
void growthTests() {
    outfitTests();
    growthStateTests();
    achievementTests();
    legacyGrowthTests();
    struct Names : Sandbox {
        std::string card;
        int savePNG(const Panel &panel, bool) override {
            assert(panel.background.w == 960 && !panel.background.pixels.empty());
            card.clear();
            for (const auto &label : panel.texts)
                card += label.value + "\n";
            return 1;
        }
        std::string promptName(const std::string &name, bool) override {
            return name.empty() ? "Dodo" : "Lumi";
        }
    } h;
    State s;
    s.midnight();
    s.begin();
    s.active().xp = threshold(50);
    s.advance();
    s.sources = 1;
    Tokens usage;
    usage.fresh[0] = 6000;
    s.consume(usage);
    assert(s.equip(5));
    s.sources = 0;
    assert(s.save(h.dir));
    App app(h.dir, h.dir, false, h);
    auto press = [&](int id) {
        const auto &v = app.panel();
        checkPanel(v);
        assert(std::any_of(v.buttons.begin(), v.buttons.end(),
                           [=](const Button &b) { return b.id == id; }));
        app.choose(id);
        checkPanel(app.panel());
    };
    for (int i = 0; i < 2; ++i) {
        app.choose(ProfilePage);
        press(EditProfile);
        press(SpeciesPicker);
        press(SpeciesID + 4);
        press(EditProfile);
        press(GrowthMode);
        for (int m = 0; m < 4; ++m)
            press(GrowthModeID + m);
        press(EditProfile);
        press(ProfileColor);
        press(ProfileColorID + 5);
        assert(s.load(h.dir) && s.active().dye == 1 && s.pearls() == 0);
        press(ProfileColorID + 1);
        assert(s.load(h.dir) && !s.active().dye && s.skin == 1);
        press(EditProfile);
        press(AutoEvolve);
        press(AutoEvolve);
        press(GrowthMore);
        press(QuietEvolution);
        press(Markings);
        press(ProfileTotals);
        press(ProfileMix);
        press(Back);
        press(ProfilePage);
        press(GrowthDetails);
        press(XPDetails);
        press(XPGuide);
        press(Back);
        press(Back);
        press(Achievements);
        press(Back);
        press(Journey);
        press(Back);
        press(Evolution);
        press(StageID + 5);
        press(ThemeID + 2);
        press(CurrentStage);
        press(Back);
        press(Back);
        press(Pod);
        press(Adopt);
        press(AdoptSpeciesID + 2);
        press(Back);
        press(Back);
        app.choose(Language);
    }
    press(EditProfile);
    press(Rename);
    press(ProfilePage);
    press(GrowthDetails);
    press(Evolution);
    press(ThemeID + 4);
    press(ApplyTheme);
    press(Back);
    press(Back);
    press(Pod);
    press(Adopt);
    press(AdoptName);
    press(AdoptSpeciesID + 2);
    press(AdoptNow);
    press(PreviousWhale);
    press(SwimTogether);
    assert(s.load(h.dir) && s.active().name == "Dodo" && s.partner == 0 && s.kind == 2);
    assert(s.pod[0].name == "Lumi" && s.pod[0].route == 4 && s.pod[0].stage() == 3);
    press(SelectWhale);
    assert(s.load(h.dir) && s.index == 0 && s.partner == -1);
    press(Back);
    press(EditProfile);
    press(GrowthMore);
    press(SaveCard);
    assert(h.card.find("Lumi") != std::string::npos && h.card.find("tokens") == std::string::npos &&
           h.card.find("Claude") == std::string::npos);
    auto privateCard = h.card;
    press(ProfileTotals);
    press(SaveCard);
    assert(h.card != privateCard && h.card.find("Claude") == std::string::npos);
    auto totalsCard = h.card;
    press(ProfileMix);
    press(SaveCard);
    assert(h.card != totalsCard);
    press(Growth);
    press(Evolution);
    press(StageID + 5);
    press(Growth);
    assert(s.load(h.dir) && s.grow && s.active().name == "Lumi");
    app.choose(TokenChart);
    press(XPDetails);
    press(Back);
    press(XPDetails);
}
