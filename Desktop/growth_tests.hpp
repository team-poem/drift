#pragma once
// Included inside tests.cpp after Sandbox and checkPanel.
void growthStateTests() {
    assert(!schoolAnniversary(29) && schoolAnniversary(30) == 1 &&
           schoolAnniversary(100) == 2 && schoolAnniversary(365) == 3);
    assert(schoolAnniversaryBeat(3, 0) == 0 && schoolAnniversaryBeat(3, 17) == 0);
    SwimParty party{};
    SchoolCycle pair{};
    party.idle = 4;
    partyGather(&party, 128, true, false, .5);
    assert(!schoolArrivals(&party, 128));
    partyGather(&party, 128, true, false, .5);
    assert(schoolArrivals(&party, 128) == 128 && !schoolArrivals(&party, 128));
    party.idle = 6.96;
    schoolVisit(&party, 7, 1);
    schoolLesson(&pair, &party, false, true);
    double early = pair.echoBeat;
    schoolVisit(&party, 7, 7);
    schoolLesson(&pair, &party, false, true);
    assert(pair.echoBeat > early && pair.nod > .15);
    schoolStep(&pair, &party, 0, 1, .033, false);
    schoolLesson(&pair, &party, false, false);
    assert(!pair.echoTilt && !pair.echoBeat && !pair.nod);
    Profile swimmer;
    for (int level = 2; level <= 100; ++level) {
        swimmer.xp = threshold(level) - 1;
        assert(swimmer.level() == level - 1);
        ++swimmer.xp;
        assert(swimmer.level() == level);
    }
    Day current;
    for (int point = 1; point <= 850; ++point) {
        double edge = point;
        current.counts.fresh[0] = std::uint64_t(std::ceil(4 * edge * edge)) - 1;
        assert(current.tokenXP() == 49 + point && current.untilXP() == 1);
        ++current.counts.fresh[0];
        assert(current.tokenXP() == 50 + point &&
               current.untilXP() == (point == 850 ? 0 : 8 * point + 4));
    }
    Sandbox h;
    State s;
    s.rollDay(750000);
    s.begin();
    auto seed = s.active().seed;
    assert(seed && s.width() == 68 && !s.canAdopt() && !s.adopt("Tiny", 2));
    assert(!s.rename("  \t") && s.rename("   푸른　 바다  ") && s.active().name == "푸른 바다");
    assert(!s.catchFood() && !s.completeHunt(4));
    assert(s.play() == 15 && s.focus() == 40 && s.active().level() == 2);
    assert(s.completeHunt(5) == 15 && !s.completeHunt(6) && s.active().bond == 3);
    assert(s.today.xp == 70 && s.today.activityXP() == 70 && s.active().level() == 3);
    s.setSpecies(3);
    assert(s.kind == 3 && s.active().species == 3 && s.active().xp == 70);
    s.autoEvolve = false;
    s.earn(threshold(20) - 70);
    assert(s.active().pending() && s.active().stage() == 0 && !s.evolve(2, 1));
    assert(s.evolve(1, 4) && s.active().route == 0 && s.active().stage() == 1);
    s.autoEvolve = true;
    s.advance();
    assert(s.active().pending() && s.active().stage() == 1 && !s.evolve(2, 6));
    assert(s.evolve(2, 4) && s.active().route == 4 && s.active().stage() == 2);
    assert(s.evolve(2, 3) && s.active().route == 3);
    s.earn(threshold(100) - s.active().xp);
    assert(s.active().stage() == 5 && !s.active().pending() && s.canAdopt());
    assert(s.active().firstEvolutionDay == 1 && s.active().maxLevelDay == 1);
    for (int n = 0; n < 3; n++) {
        const int goals[] = {300, 1200, 3000};
        int gap = threshold(100) + goals[n] - s.active().xp;
        auto marks = s.active().markingProgress();
        assert(marks.count == n && marks.remaining == gap);
        s.earn(gap - 1);
        assert(s.active().markingProgress().remaining == 1);
        s.earn(1);
        assert(s.active().markingProgress().count == n + 1);
        assert(s.active().level() == 100 && !s.active().pending());
    }
    assert(s.active().markingProgress().remaining == 0);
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
    s.quietEvolution = true;
    assert(s.play() == 15 && s.play() == 15 && !s.play());
    s.partner = 0;
    assert(s.rememberSwim(128) && !s.rememberSwim(128) && s.visitDays(7) == 1);
    s.scales["0-1"] = 115;
    s.showMix = true;
    s.sources = 17;
    Tokens t;
    t.cached[0] = 100;
    t.fresh[1] = 5000;
    assert(!s.consume(t) && !s.workDays && !s.accent() && !s.distance);
    t.fresh[0] = 1000;
    assert(s.consume(t) == 65 && s.today.untilXP() == 24 && s.workDays == 1);
    assert(s.accent() == 0xef956d && !s.levelUp);
    s.tint = false;
    assert(!s.accent());
    s.tint = true;
    s.rollDay(750029);
    assert(!s.today.huntWon && s.today.untilXP() == 1 && !s.today.plays && !s.today.sessions);
    t.fresh[0] = 0;
    t.fresh[5] = 1000;
    assert(s.consume(t) == 65 && s.accent() == 0xacb98d && s.workDays == 2);
    assert(s.today.counts.fresh[5] == 1000 && s.active().totalTokens == 2000 && s.distance == 2000);
    assert(s.rememberSwim(128) && s.visitDays(7) == 2);
    assert(s.save(h.dir));
    State loaded;
    assert(loaded.load(h.dir) && loaded.pod.size() == 2 && loaded.index == 1 && loaded.partner == 0);
    assert(loaded.pod[0].seed == seed && loaded.pod[0].route == 3 && loaded.active().name == "Pip");
    assert(loaded.pod[0].firstEvolutionDay == 1 && loaded.pod[0].maxLevelDay == 1);
    assert(loaded.visitDays(7) == 2 && loaded.visitDays(0) == 0);
    State switched = loaded;
    switched.index = 0;
    switched.partner = 1;
    assert(switched.visitDays(7) == 2);
    assert(loaded.pod[0].markingProgress().count == 3 && !loaded.active().markingProgress().count);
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
    assert(s.consume(t) == 238 && s.achievements == 1 && s.workDays == 1 && s.today.badges == 1);
    assert(!s.consume({}));
    for (int i = 0; i < 5; ++i)
        assert(s.catchFood() == 25);
    assert(s.catchFood() == 1 && s.today.catchXP() == 126 && s.today.xp == 364);
    for (int i = 0; i < 100; ++i) {
        s.rollDay(760000 + i);
        t.fresh[0] = 1;
        int xp = s.consume(t);
        if (i == 6 || i == 99) assert(xp == 80);
        for (int n = 0; n < 3; ++n) {
            assert(s.focus() == (i == 3 && n == 0 ? 70 : 40));
            s.play();
        }
        assert(!s.focus() && !s.play());
    }
    assert(s.achievements == 31 && s.workDays == 100 && s.active().bond == 100);
    t.fresh[0] = 3000000;
    s.consume(t);
    assert(s.achievements == 63 && s.region == 6 && s.today.untilXP() == 0);
    s.region = 1;
    t.fresh[0] = 10000; // Stay below 4000 km to test manual travel without an unlock.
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
    assert(!s.pod[0].firstEvolutionDay && !s.pod[0].maxLevelDay && s.pod[0].visits.empty());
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
                            0xef956d, 0, 3);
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
void marketTests() {
    Sandbox home;
    State s;
    s.rollDay(750000);
    s.begin();
    s.sources = 1;
    Tokens t;
    t.fresh[0] = 2591829;
    s.consume(t);
    s.spent = 8;
    s.owned = 3;
    s.active().hat = 2;
    assert(s.save(home.dir));
    auto file = home.dir / "state.json";
    auto old = nlohmann::json::parse(std::ifstream(file));
    old.erase("priorTokens");
    old.erase("harbor");
    for (auto field :
         {"oldTokens", "oldPlay", "oldFocus", "oldCatch", "oldSnacks", "marketXP", "boosted"})
        old["day"].erase(field);
    std::ofstream(file) << old.dump();
    State next;
    assert(next.load(home.dir) && next.pearls() == 2583 && next.owned == 3 && next.active().hat == 2);
    assert(next.today.tokenXP() == 370);
    t.fresh[0] = 3419;
    next.consume(t);
    assert(next.pearls() == 2583);
    assert(next.save(home.dir) && s.load(home.dir));
    t.fresh[0] = 1;
    s.consume(t);
    assert(s.pearls() == 2584);
    assert(s.order(0) && s.order(0, true) && !s.order(0, true));
    assert(s.equip(1) && s.active().hat == 2 && !s.harbor[SeaHat]);
    assert(s.order(16) && !s.order(17) && s.order(21) && !s.order(21));
    assert(s.order(19) && !s.order(19));
    for (int i = 0; i < 5; i++)
        assert(s.catchFood() == 50);
    assert(s.catchFood() == 1 && s.today.catchXP() == 251);
    assert(!s.order(25));
    s.play();
    s.play();
    s.focus();
    auto coins = s.pearls();
    assert(s.order(25) && s.pearls() == coins + 15 && !s.order(25));
    assert(s.order(24) && !s.order(24) && !s.order(27));
    assert(s.save(home.dir) && next.load(home.dir) && next.harbor == s.harbor &&
           next.pearls() == s.pearls());
    next.harbor[SeaReturn] = 1;
    assert(next.order(24) && !next.order(24) && next.order(27));
    for (int i = 0; i < 28; i++) {
        if (!seaProduct(i).slot) continue;
        next.harbor[SeaBonus] += 1000;
        assert(next.order(i));
        uint32_t pixels[112 * 60] = {};
        seaPaint(pixels, next.harbor.data(), .6, .2, 0, 7, 1, 1);
    }
}
void reefTests() {
    BubbleGate g{};
    for (int points : {2, 3, 4, 4}) {
        assert(!bubblePass(&g, -50, 0));
        assert(bubblePass(&g, 50, 0) == points);
    }
    assert(!bubblePass(&g, -50, 20));
    assert(bubblePass(&g, 50, 20) == 1 && !g.combo);
    assert(!bubblePass(&g, -50, 0));
    assert(!bubblePass(&g, 0, 0));
    assert(!bubblePass(&g, -50, 0) && g.cleared == 5);
    State s;
    s.grow = true;
    s.harbor[SeaBonus] = 2000;
    assert(s.order(28) && s.order(28, true));
    assert(reefBegin(1, 1, s.harbor.data()).lives == 4);
    assert(s.order(29) && s.order(30) && s.order(30, true));
    assert(reefBegin(2, 1, s.harbor.data()).tries == 16);
    assert(s.order(31) && s.order(31, true));
    for (int seed = 1; seed <= 1000; seed++) {
        for (int mode : {1, 2}) {
            auto g = reefBegin(mode, seed, s.harbor.data());
            assert(!reefFinish(&g, s.harbor.data(), 780000));
            if (mode == 1) {
                for (int step = 0; step < 12; step++) {
                    int i = 0;
                    while (i < 5 && (!reefCan(&g, i) || reefTile(&g, i) == 3))
                        ++i;
                    assert(i < 5 && reefTurn(&g, i));
                }
            } else {
                assert(g.pairs == 2);
                for (int i = 0; i < 12; i++) {
                    if (!reefCan(&g, i)) continue;
                    assert(reefTurn(&g, i) && !reefTurn(&g, i));
                    for (int j = i + 1; j < 12; j++)
                        if (g.board[j] == g.board[i]) {
                            assert(reefTurn(&g, j));
                            break;
                        }
                }
            }
            assert(g.won && !reefTurn(&g, 0));
            assert(reefFinish(&g, s.harbor.data(), 780000) && g.prize == (seed == 1 ? 6 : 0));
            assert(!reefFinish(&g, s.harbor.data(), 780000));
        }
    }
    Sandbox h;
    s.midnight();
    s.begin();
    assert(s.save(h.dir));
    State copy;
    assert(copy.load(h.dir) && copy.harbor == s.harbor);
}
void growthTests() {
    reefTests();
    marketTests();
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
    usage.fresh[0] = 1000000;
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
