#include "internal.hpp"
#include <fstream>
#include <iostream>
#include <set>
#include <cassert>
using namespace drift;
namespace {
struct Sandbox : Host {
    fs::path dir =
        fs::temp_directory_path() / ("drift-model-" + std::to_string(std::random_device{}()));
    bool login = false;
    Sandbox() {
        if (!fs::create_directory(dir)) throw std::runtime_error("test home failed");
    }
    ~Sandbox() {
        std::error_code ignored;
        fs::remove_all(dir, ignored);
    }
    bool testMode() const override { return true; }
    bool startsAtLogin() override { return login; }
    bool setStartsAtLogin(bool on) override {
        login = on;
        return true;
    }
    void openReleases() override { assert(false); }
};
void checkPanel(const Panel &panel) {
    assert(panel.background.pixels.size() == panelW * panelH);
    std::set<int> ids;
    for (auto &b : panel.buttons) {
        auto r = b.bounds;
        assert(b.id && r.w > 0 && r.h > 0 && r.x >= 0 && r.y >= 0 && r.x + r.w <= panelW &&
               r.y + r.h <= panelH);
        assert(panel.hit(r.x + r.w / 2, r.y + r.h / 2) == b.id);
        assert(ids.insert(b.id).second);
        for (auto &other : panel.buttons)
            if (&other != &b) {
                auto q = other.bounds;
                assert(q.x + q.w <= r.x || r.x + r.w <= q.x || q.y + q.h <= r.y || r.y + r.h <= q.y);
            }
    }
    for (auto &t : panel.texts) {
        auto b = t.bounds;
        assert(b.x >= 0 && b.y >= 0 && b.x + b.w <= panelW && b.y + b.h <= panelH);
    }
}
void dashboard() {
    Sandbox h;
    assert(commandLine({"--smoke-test", "ignored"}, h.dir) == 64);
    App app(h.dir, h.dir, false, h);
    app.displays({{-1024, 120, 1024, 768}, {0, 0, 1600, 900}, {1600, -250, 1080, 1920}});
    app.metrics({.23, .48, 12000000, 84000, 16});
    app.tick(.04);
    app.overview();
    checkPanel(app.panel());
    for (auto page : {System, MemoryPage, NetworkPage}) {
        app.choose(page);
        checkPanel(app.panel());
        app.back();
    }
    app.choose(Growth);
    app.choose(Login);
    assert(h.login);
    for (int pass = 0; pass < 4; pass++) {
        app.choose(pass % 2 == 0 ? Language : Light);
        for (int id = Home; id <= Alignment; id++) {
            app.choose(id);
            checkPanel(app.panel());
        }
        app.choose(Shop);
        app.choose(ShopID);
        checkPanel(app.panel());
        app.back();
    }
    app.choose(Alignment);
    app.choose(AlignMore);
    app.choose(NextEdge);
    app.choose(AlignLess);
    app.choose(Click);
    app.tick(.05);
    assert(app.whale().hits.empty());
    app.choose(Toggle);
    app.tick(.05);
    assert(app.hidden() && !app.whale().visible);
    app.choose(Toggle);
    app.tick(.05);
    assert(!app.hidden() && app.whale().visible);
    app.choose(ProfilePage);
    app.choose(SpeciesID + 4);
    app.choose(Focus5);
    app.tick(301);
    State saved;
    assert(saved.load(h.dir));
    assert(saved.kind == 4 && saved.grow && saved.active().xp == 20);
    assert(saved.shifts.size() == 2 && !saved.click);
    std::ofstream(h.dir / "state.json") << "{\"version\":77}";
    {
        App protectedData(h.dir, h.dir, false, h);
        protectedData.choose(Language);
    }
    std::ifstream in(h.dir / "state.json");
    std::string line;
    std::getline(in, line);
    assert(line == "{\"version\":77}");
}
void rewards() {
    State s;
    Tokens t;
    t.fresh[0] = 999;
    t.cached[0] = 10000000;
    t.fresh[1] = 500000;
    assert(!s.consume(t));
    s.grow = true;
    s.sources = 1;
    s.midnight();
    assert(s.consume(t) == 60 && !s.friends() && !s.pearls());
    t.fresh[0] = 1;
    s.consume(t);
    assert(s.friends() == 1 && s.pearls() == 1);
    t.fresh[0] = 29000;
    s.consume(t);
    assert(s.unlocked() == 1 && s.region == 1);
    assert(s.equip(0) && s.pearls() == 27 && s.active().hat == 1);
    assert(s.equip(0) && s.pearls() == 27 && s.active().hat == 0);
    assert(s.equip(0) && s.pearls() == 27);
    assert(s.play() == 5 && s.play() == 5 && s.play() == 5 && s.play() == 0);
    t.fresh[0] = 2500000;
    s.consume(t);
    assert(s.today.tokenXP() == 370);
    s.earn(30000);
    assert(s.unlocked() == 6 && s.friends() == 127 && s.region == 6 && s.active().level() == 100);
    s.kind = 3;
    assert(s.unlocked() == 6 && s.active().level() == 1);
    for (int i = 0; i < 5; i++)
        assert(s.catchFood() == 12);
    assert(s.catchFood() == 1);
}
void swim() {
    State s;
    s.grow = true;
    s.distance = 2500000;
    Swim v;
    v.random.seed(123);
    v.setup({{0, 0, 800, 600}, {800, -250, 900, 710}, {800, 460, 1024, 710}});
    assert(v.links.size() == 3);
    std::set<int> seen;
    for (int i = 0; i < 2000; i++) {
        auto pos = v.pos;
        v.animate(s, {.82, .2}, .08);
        seen.insert(v.screen);
        assert(std::hypot(v.pos.x - pos.x, v.pos.y - pos.y) < 17.);
    }
    assert(seen.size() == 3);
    std::vector<Rect> displays;
    for (int i = 0; i < 41; i++)
        displays.push_back({i * 700, i % 2 * 200, 700, 660});
    v.setup(displays);
    assert(v.links.size() == 40);
    int errors = 0;
    for (int k = 0; k < 6; k++)
        for (int dir = 0; dir < 2; dir++)
            for (int scale = 0; scale < 3; scale++) {
                v = Swim{};
                v.random.seed(123);
                v.setup({{0, 0, 1440, 900}});
                s.kind = k;
                s.size = scale;
                s.active().xp = scale == 2 ? threshold(100) : 0;
                v.pos.x = dir ? 350 : 1090;
                v.yaw = 1 - dir;
                v.drop(true);
                for (int i = 0; i < 470; i++) {
                    v.animate(s, {.42, .63}, 1. / 48);
                    if (!v.food.visible) break;
                }
                if (v.rest <= 0 || v.food.visible) {
                    ++errors;
                    std::cerr << "Miss " << k << " dir=" << dir << " size=" << scale << "\n";
                }
                v.leap(true);
                for (int i = 0; i < 100; i++)
                    v.animate(s, {.21, .33}, .06);
                assert(v.move < 0 && !v.body.hits.empty() && v.body.visible);
            }
    assert(errors == 0);
}
void updates() {
    auto release = [](std::string tag, std::string platform) {
        return std::string("{\"tag_name\":\"v") + tag +
               "\",\"draft\":false,\"prerelease\":false,\"assets\":[{\"state\":\"uploaded\",\"name\":"
               "\"Drift-" +
               tag + "-" + platform + "\"}]}";
    };
    assert(publishedVersion(release("0.3.10", "windows-x64.zip"), "windows-x64") == "0.3.10");
    assert(publishedVersion(release("0.3.3", "linux-x64.tar.gz"), "linux-x64").empty());
    assert(publishedVersion(release("0.3.4", "linux-arm64.tar.gz"), "linux-x64").empty());
    assert(publishedVersion(release("0.4.0", "linux-arm64.tar.gz"), "linux-arm64") == "0.4.0");
    assert(publishedVersion(release("0.4.0-rc", "windows-x64.zip"), "windows-x64").empty());
    assert(publishedVersion("null", "windows-x64") == "error");
}
} // namespace
int main() {
    rewards();
    updates();
    dashboard();
    swim();
    std::cout << "State, menus, routes, catches and update detection passed.\n";
}
