#include <nlohmann/json.hpp>
#include "drift_version.h"
#include "internal.hpp"
#include "play_tests.hpp"
#include "work_area_tests.hpp"
#include "native.hpp"
#include <fstream>
#include <thread>
#include <map>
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
#include "growth_tests.hpp"
#include "encounter_tests.hpp"
void dashboard() {
    for (bool left : {false, true}) {
        Sandbox env;
        App view(env.dir, env.dir, false, env);
        if (left)
            view.displays({{0, 0, 1080, 1920}, {1080, 0, 1920, 1080}});
        else
            view.displays({{0, 0, 1920, 1080}, {1920, 0, 1080, 1920}});
        view.overview();
        view.choose(Alignment);
        checkPanel(view.panel());
        view.choose(AlignCenter);
        view.choose(SaveAlign);
        State saved;
        assert(saved.load(env.dir) && saved.shifts.size() == 1);
        assert(saved.shifts.begin()->second == (left ? -420 : 420));
    }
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
        app.choose(Play);
        app.choose(MoreGames);
        checkPanel(app.panel());
        for (int game : {ReefDive, ReefPairs}) {
            app.choose(game);
            checkPanel(app.panel());
            app.choose(ReefTile + (game == ReefDive ? 2 : 0));
            checkPanel(app.panel());
            app.back();
        }
        app.choose(Shop);

        for (int i = 0; i < 9; i++) {
            app.choose(Shelf + i);
            checkPanel(app.panel());
            for (int row = 0; row < 4; row++) {
                checkPanel(app.panel(MarketRow + row));
                app.choose(MarketRow + row);
                checkPanel(app.panel());
            }
        }
        app.choose(Basics);
        app.choose(ShopID);
        checkPanel(app.panel());
        app.back();
    }
    app.choose(Alignment);
    app.choose(AlignMore);
    app.choose(NextEdge);
    app.choose(AlignLess);
    app.choose(ScaleMore);
    app.choose(Preview);
    app.tick(.02);
    app.choose(SaveAlign);
    app.choose(Alignment);
    app.choose(AlignReset);
    app.dismiss();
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
    assert(saved.kind == 4 && saved.grow && saved.active().xp == 40);
    assert(saved.shifts.size() == 2 && saved.scales.size() == 1 && !saved.click);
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
bool hasLabel(const Panel &panel, const std::string &needle) {
    return std::any_of(panel.texts.begin(), panel.texts.end(),
                       [&](const Text &t) { return t.value.find(needle) != std::string::npos; });
}
void readingTests() {
    assert(compactTokens(999) == "999" && compactTokens(1000) == "1K");
    assert(compactTokens(1250) == "1.3K" && compactTokens(999500) == "1M");
    assert(compactTokens(2400000) == "2.4M" && compactTokens(999500000) == "1B");
    assert(compactTokens(1000000000) == "1B" && compactTokens(2400000000ULL) == "2.4B");
    Pulse pulse;
    Tokens first, second;
    first.fresh[0] = 3;
    first.cached[1] = 10;
    second.fresh[5] = 14;
    assert(!mealSource(0, first.fresh, 5000));
    assert(mealSource(4997, first.fresh, 5000) == 1);
    assert(mealSource(4999, second.fresh, 5000) == 16);
    assert(!mealSource(4999, second.fresh, 0));
    pulse.push(first, 5);
    pulse.advance(59);
    pulse.push(second, 0);
    assert(pulse.chart().front() == 3 && pulse.chart().back() == 14 &&
           total(pulse.minute.cached) == 10);
    pulse.advance(1);
    assert(total(pulse.minute.fresh) == 14 && !total(pulse.minute.cached) && pulse.hour == 17);
    pulse.advance(3540);
    assert(pulse.hour == 14 && total(pulse.session.fresh) == 17 && !total(pulse.minute.fresh));
    pulse.advance(60);
    assert(!pulse.hour && pulse.history.empty() && total(pulse.session.cached) == 10);

    ActivityClock input;
    input.update(10, 420, 410, false, false, 0);
    assert(!input.sample.idle && !input.sample.typing);
    input.update(11, 420, 410, false, false, 0);
    assert(input.sample.typing);
    input.update(14, 420, 410, false, false, 3);
    assert(input.sample.idle && !input.sample.typing);
    auto box = statusRect(2, {-200, 0, 600, 500}, 140, 26);
    assert(box.x == -192 && box.y == 466 && !obscures(box, input.sample, {}));
    assert(obscures(box, {-185, 470}, {}));
    assert(obscures(box, input.sample, {-120, 100, 368, 476}));
    assert(whaleSong().size() == 88244);
}
void quotaTests() {
    using Json = nlohmann::json;
    QuotaWake clock;
    assert(!clock.ready(100, false) && !clock.ready(101, false));
    assert(!clock.ready(130, false) && !clock.ready(131, false));
    assert(clock.ready(132, false) && !clock.ready(133, false));
    assert(!clock.ready(134, true) && !clock.ready(135, false) && clock.ready(137, false));
    assert(syncIndex(1) == CodexCLI && syncIndex(9) == 1 && syncIndex(4) < 0);
    assert(parseQuota(ClaudeWeb, "[-401]").issue == QuotaIssue::SignIn);
    assert(parseQuota(ClaudeWeb, "[-502]").issue == QuotaIssue::Network);
    assert(webIssue("[-403]") == QuotaIssue::Denied && webIssue("[-409]") == QuotaIssue::Workspace);
    assert(webIssue("[-429]") == QuotaIssue::Throttled && webIssue("[-1]") == QuotaIssue::None);
    auto reset = std::time(nullptr) + 4000;
    Json pool = {
        {"limitId", "codex"},
        {"planType", "business"},
        {"primary", {{"usedPercent", 31.2}, {"windowDurationMins", 300}, {"resetsAt", reset}}}};
    Json answer = {{"id", 2}, {"result", {{"rateLimits", pool}}}};
    auto codex = parseQuota(CodexCLI, answer.dump()).report;
    assert(codex.shared && codex.windows[0].left == 68 && codex.windows[0].minutes == 300);
    auto &named = answer["result"]["rateLimitsByLimitId"]["codex"];
    named = {{"primary", nullptr}};
    assert(parseQuota(CodexCLI, answer.dump()).report.windows[0].left == 68);
    named = pool;
    named["primary"]["windowDurationMins"] = nullptr;
    named["primary"]["usedPercent"] = 18;
    auto plan = parseQuota(CodexCLI, answer.dump()).report.windows[0];
    assert(plan.minutes == -1 && plan.left == 82);
    named["limitId"] = "other";
    answer["result"]["rateLimits"]["limitId"] = "someOtherLimit";
    assert(!parseQuota(CodexCLI, answer.dump()).report.recorded);
    answer["result"]["rateLimitsByLimitId"]["codex"] = pool;
    assert(parseQuota(CodexCLI, answer.dump()).report.windows[0].left == 68);
    QuotaHistory history;
    history.receive(parseQuota(CodexCLI, answer.dump()));
    auto stamp = history.lastSuccess;
    history.receive(parseQuota(CodexCLI, R"({"id":2,"error":{"message":"Not signed in"}})"));
    assert(stamp && stamp == history.lastSuccess && !history.data.report.recorded);
    assert(history.data.issue == QuotaIssue::SignIn && !history.retrying);
    auto offline = parseQuota(CodexCLI, R"({"id":2,"error":{"message":"Error sending request"}})");
    history.receive(offline);
    assert(history.data.issue == QuotaIssue::Network && history.retrying);
    history.receive(offline);
    assert(!history.retrying && history.lastSuccess == stamp);
    history.receive(parseQuota(ClaudeWeb, "[-429]"));
    assert(!history.retrying);
    Json q = {{"unlimited", false},
              {"entitlement", 350},
              {"percent_remaining", 84.6},
              {"quota_reset_at", reset}};
    Json gh;
    gh["quota_snapshots"]["chat"] = q;
    auto chat = parseQuota(0, gh.dump()).report.windows[0];
    assert(chat.minutes == -2 && chat.left == 84);
    gh["quota_snapshots"]["chat"]["unlimited"] = true;
    assert(!parseQuota(0, gh.dump()).report.recorded);
    auto t = std::time_t(reset);
    char date[48];
    std::strftime(date, sizeof date, "%Y-%m-%dT%H:%M:%SZ", std::gmtime(&t));
    Json grok = {{"status", "ok"},
                 {"partialFailure", nullptr},
                 {"period", "weekly"},
                 {"usedPercent", 24.7},
                 {"resetsAt", date}};
    auto weekly = parseQuota(1, grok.dump()).report.windows[0];
    assert(weekly.minutes == 10080 && weekly.left == 75 && weekly.reset == reset);
    grok["partialFailure"] = true;
    assert(!parseQuota(1, grok.dump()).report.recorded);
    assert(parseQuota(2, R"({"balance_infos":[{"currency":"USD","total_balance":"2.00"}]})").balance ==
           "USD 2.00");
    auto windows = Json::array(
        {Json::array({300, 0, reset}), Json::array({10080, 91, reset}), Json::array({-5, 100, reset})});
    assert(parseQuota(5, windows.dump()).report.windows[2].left == 100);
    assert(!parseQuota(4, "[[300,88,123]]").report.recorded);
    assert(!parseQuota(3, "<html>").report.recorded);
    Sandbox h;
    for (auto version : {"v9.1.0", "v22.1.2", "v22", "other"})
        fs::create_directories(h.dir / "node" / version);
    auto versions = nodeVersions(h.dir / "node");
    assert(versions.size() == 2 && versions.front().filename() == "v22.1.2");
    State s;
    s.midnight();
    s.begin();
    s.sources = 16;
    s.pins = {10, 7};
    s.syncMask = 195;
    s.sharedIcon = true;
    assert(s.save(h.dir));
    State restored;
    assert(restored.load(h.dir) && restored.pins == s.pins && restored.syncMask == 195 &&
           restored.sharedIcon);
    for (int i = 7; i < brandCount; i++)
        assert(!recordLimit(
            {"--record-limit", brands[i], "300", std::to_string(i), std::to_string(reset)}, h.dir));
    App app(h.dir, h.dir, false, h);
    for (int k = 0; k < 250 && app.tooltip().find("+21") == std::string::npos; ++k)
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    assert(app.tooltip().find("Qwen 10%  ChatGPT 7%  +21") != std::string::npos);
    assert(hasLabel(app.readings(), "10%") && hasLabel(app.readings(), "7%"));
    app.choose(TokensPage);
    checkPanel(app.panel());
    assert(hasLabel(app.panel(), "Updated"));
    assert(hasLabel(app.panel(), "10%"));
    app.choose(LimitNext);
    checkPanel(app.panel());
    assert(!hasLabel(app.panel(), "10%"));
    app.choose(LimitPrev);
    assert(hasLabel(app.panel(), "10%"));
}
void workingReactionTests() {
    DriftActivity a{};
    driftRecordActivity(&a, 1, DriftWorking, false, 100, 90, 100);
    driftRecordActivity(&a, 2, DriftApproval, false, 101, 90, 101);
    assert(driftHasWork(driftActivitySummary(&a, 102)));
    driftRecordActivity(&a, 2, DriftCompleted, false, 188, 90, 188);
    auto parallel = driftActivitySummary(&a, 189);
    auto expired = driftActivitySummary(&a, 190);
    assert(driftHasWork(parallel) && !driftHasWork(expired));
    assert(expired.state == DriftCompleted && !driftNewSignal(expired, parallel.state, parallel.completed));
    driftRecordActivity(&a, 0, DriftWorking, true, 192, 90, 192);
    assert(driftHasWork(driftActivitySummary(&a, 193)));

    for (int fps : {15, 30, 60}) {
        DriftReaction r{};
        for (int i = 0; i <= 37 * fps; ++i) {
            double t = double(i) / fps;
            if (i % fps == 0) driftSampleWork(&r, true, t);
            if (t == 35) driftReact(&r, 6, t, true); // A different provider joined.
            if (t == 36) driftReact(&r, 7, t, true); // A different provider finished.
            double rise = driftGesture(&r, t, true).rise;
            if (t <= 30) assert(!rise);
            if (t == 32) assert(rise < -.9 && rise > -1.2);
            if (t >= 35) assert(rise < -2.99 && rise >= -3 && !r.kind);
        }
        auto lost = r, busy = r;
        driftSampleWork(&lost, false, 37);
        driftSampleWork(&r, false, 37);
        driftReact(&r, 7, 37, true);
        assert(!driftGesture(&busy, 37, false).rise);
        assert(driftGesture(&busy, 37 + 1. / fps, true).rise > -.01);
        double peak = 0;
        for (int i = 1; i <= 5 * fps; ++i) {
            double t = 37 + double(i) / fps;
            double rise = driftGesture(&r, t, true).rise;
            peak = std::max(peak, rise);
            assert(driftGesture(&lost, t, true).rise <= 0);
            if (i == fps) assert(rise < -1);
            if (i == 5 * fps) assert(!rise && !lost.depth);
        }
        assert(peak > .99);
        driftSampleWork(&busy, true, 60);
        assert(busy.workSince == 60 && !driftGesture(&busy, 60, true).rise);
    }
}
void agentDetailTests() {
    workingReactionTests();
    DriftActivity a{};
    auto event = [&](int session, int state, int stamp) {
        driftRecordActivity(&a, session, state, false, stamp, 90, stamp);
    };
    event(1, DriftWorking, 100);
    event(1, DriftWorking, 101);
    event(2, DriftApproval, 102);
    event(3, DriftApproval, 103);
    event(3, DriftRecent, 104);
    auto summary = driftActivitySummary(&a, 105);
    assert(summary.state == DriftApproval && summary.approvals == 2 && summary.working == 1);
    assert(!summary.completed);
    event(2, DriftCompleted, 106);
    event(2, DriftWorking, 107);
    summary = driftActivitySummary(&a, 120);
    assert(summary.completed == 106 && summary.approvals == 1 && summary.working == 2);
    assert(driftActivitySummary(&a, 285).state == DriftQuiet);
    assert(driftActivitySummary(&a, 285).completed == 106);
    assert(!driftActivitySummary(&a, 3706).completed);
    driftRecordActivity(&a, 0, DriftQuiet, true, 290, 90, 290);
    assert(!driftActivitySummary(&a, 290).completed);

    DriftTrends windows{};
    for (int stamp : {1000, 1150, 1300}) {
        driftObserveWindow(&windows, 0, 300, 1500, 75, stamp, stamp);
        driftObserveWindow(&windows, 1, 10080, 60000, 50 - (stamp - 1000) / 30, stamp, stamp);
    }
    assert(!driftWindowForecast(&windows, 300, 1500, 75, 1300));
    assert(driftWindowForecast(&windows, 10080, 60000, 40, 1300) == 1200);
    driftObserveWindow(&windows, 0, 10080, 60000, 40, 1300, 1500);
    driftTrimWindows(&windows, 1);
    assert(driftWindowForecast(&windows, 10080, 60000, 40, 1500) == 1000);
    driftObserveWindow(&windows, 0, 300, 9000, 100, 1501, 1501);
    driftObserveWindow(&windows, 1, 10080, 60000, 39, 1501, 1501);
    assert(driftWindowForecast(&windows, 10080, 60000, 39, 1501) > 0);
    assert(!driftWindowForecast(&windows, 10080, 60100, 39, 1501));
    assert(driftQuotaStale(1501, 2101));
    assert(!driftWindowForecast(&windows, 10080, 60000, 39, 2101));
    driftTrimWindows(&windows, 0);
    assert(!driftWindowForecast(&windows, 10080, 60000, 39, 1501));

    Sandbox host;
    State state;
    state.midnight();
    state.monitorPaused = true;
    state.sources = 16;
    assert(state.save(host.dir));
    auto now = std::time(nullptr);
    nlohmann::json report = {
        {"recorded", now - 610},
        {"primary", {{"window_minutes", 300}, {"used_percent", 12}, {"resets_at", now + 3600}}},
        {"secondary", {{"window_minutes", 10080}, {"used_percent", 91}, {"resets_at", now + 86400}}}};
    std::ofstream(host.dir / "other-limits.json") << report;
    App app(host.dir, host.dir, false, host);
    for (int i = 0; i < 250 && app.tooltip().find("7d 9%") == std::string::npos; ++i)
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    auto tip = app.tooltip();
    assert(tip.find("stale") != std::string::npos);
    assert(tip.find("7d 9%") < tip.find("stale"));
    auto &bar = app.readings();
    assert(std::any_of(bar.texts.begin(), bar.texts.end(), [](const auto &item) {
        return item.value == "88%" && item.rgb == 0xffce77;
    }));
}
void glanceTests() {
    agentDetailTests();
    DriftTrend trend{};
    auto observe = [&](int stamp, int left) {
        driftObserve(&trend, 300, 6000, left, stamp, stamp);
    };
    observe(1000, 50);
    observe(1150, 45);
    assert(!driftForecast(&trend, 300, 6000, 45, 1150));
    observe(1300, 40);
    assert(driftForecast(&trend, 300, 6000, 40, 1300) == 1200);
    assert(!driftForecast(&trend, 300, 6000, 40, 1901));
    assert(!driftForecast(&trend, 300, 7000, 40, 1300));
    observe(1400, 80);
    assert(!driftForecast(&trend, 300, 6000, 80, 1400));
    DriftReaction reaction{};
    driftReact(&reaction, 6, 1, false);
    assert(!reaction.kind);
    driftReact(&reaction, 6, 2, true);
    driftReact(&reaction, 8, 3, true);
    assert(reaction.kind == 6 && driftGesture(&reaction, 3, true).beat > 0);
    driftGesture(&reaction, 3.1, false);
    assert(!reaction.kind);

    Sandbox host;
    State state;
    state.midnight();
    state.monitorPaused = true;
    state.sources = 16;
    state.animateIcon = false;
    assert(state.save(host.dir));
    App app(host.dir, host.dir, false, host);
    auto before = app.icon().pixels;
    assert(!recordActivity({"other", "approval"}, host.dir));
    auto waitFor = [&](const std::string &text) {
        for (int k = 0; k < 250; ++k) {
            app.tick(.2);
            if (app.tooltip().find(text) != std::string::npos) return true;
            std::this_thread::sleep_for(std::chrono::milliseconds(20));
        }
        return false;
    };
    assert(waitFor("Other needs approval")); // No quota and no dashboard click.
    assert(app.icon().pixels != before);
    auto reset = std::to_string(std::time(nullptr) + 3600);
    assert(!recordLimit({"--record-limit", "other", "300", "10", reset}, host.dir));
    assert(waitFor("Other resets in"));
    auto &strip = app.readings();
    assert(strip.background.w < 180);
    assert(std::any_of(strip.texts.begin(), strip.texts.end(), [](const auto &item) {
        return item.value == "10%" && item.rgb == 0xffce77;
    }));
    auto amber = std::count(strip.background.pixels.begin(), strip.background.pixels.end(), 0xffffce77u);
    assert(amber > 0);
    app.choose(Language);
    assert(app.tooltip().find("승인 대기") != std::string::npos);
    app.choose(Sources);
    app.choose(SourceID + 4);
    app.tick(1);
    assert(app.tooltip().find("승인 대기") == std::string::npos);
}
void monitorOnlyTests() {
    Sandbox h;
    App app(h.dir, h.dir, false, h);
    app.choose(Sources);
    checkPanel(app.panel());
    assert(hasLabel(app.panel(), "Track AI without growth"));
    app.choose(MonitorPaused);
    app.choose(SourceID + 4);
    app.choose(SyncMenu);
    app.choose(SyncID + CodexCLI);
    app.choose(SyncNow);
    checkPanel(app.panel());
    assert(hasLabel(app.panel(), "Codex CLI"));
    auto reset = std::to_string(std::time(nullptr) + 3000);
    assert(!recordLimit({"--record-limit", "other", "300", "45", reset}, h.dir));
    assert(!recordUsage({"other", "monitor", "322", "0"}, h.dir));
    app.displays({{0, 0, 1280, 800}});
    for (int i = 0; i < 250; ++i) {
        app.tick(.2);
        if (hasLabel(app.readings(), "45%")) break;
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    }
    assert(hasLabel(app.readings(), "45%"));
    app.choose(Back);
    app.choose(TokensPage);
    app.choose(RangeID + 2);
    // A quota can arrive one worker pass before its independent token batch.
    for (int i = 0; i < 250 && !hasLabel(app.panel(), "322"); ++i) {
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
        app.tick(.2);
    }
    assert(hasLabel(app.panel(), "322"));
    app.choose(Growth);
    State restored;
    assert(restored.load(h.dir) && restored.grow && restored.monitorPaused);
    assert(!restored.today.fresh() && !restored.distance && !restored.active().xp);
}
void limitRoutes() {
    Sandbox h;
    State state;
    state.midnight();
    state.begin();
    state.sources = 1 | 4 | 8 | 16;
    assert(state.save(h.dir));
    auto reset = std::to_string(std::time(nullptr) + 1000);
    for (auto [name, pct] : std::map<std::string, std::string>{
             {"claude", "97"}, {"other", "44"}, {"cursor", "7"}, {"gemini", "0"}})
        assert(recordLimit({"--record-limit", name, "300", pct, reset}, h.dir) == 0);
    App app(h.dir, h.dir, false, h);
    for (int i = 0; i < 250 && app.tooltip().find("+2") == std::string::npos; ++i)
        std::this_thread::sleep_for(std::chrono::milliseconds(20));
    assert(!hasLabel(app.readings(), "+2"));
    assert(app.tooltip().find("  +2") != std::string::npos);
    app.choose(TokensPage);
    checkPanel(app.panel());
    assert(hasLabel(app.panel(), "97%") && hasLabel(app.panel(), "44%"));
    for (int id : {int(Home), int(Settings), int(Bar), int(PinMenu), int(PinID), PinID + 4, PinID + 2})
        app.choose(id);
    assert(app.tooltip().find("Claude 97%  Other 44%  +2") != std::string::npos);
    State loaded;
    assert(loaded.load(h.dir) && loaded.pins == std::vector<int>({0, 4}));
    app.choose(AutoPins);
    assert(app.readings().background.w < 180);
}
void desktopRoutes() {
    struct MockHost : Sandbox {
        int sounds = 0;
        void song() override { ++sounds; }
    } h;
    State initial;
    initial.midnight();
    initial.begin();
    initial.earn(threshold(50));
    initial.quietEvolution = true;
    initial.sources = 16;
    initial.distance = 4999;
    assert(initial.save(h.dir));
    App app(h.dir, h.dir, false, h);
    app.displays({{0, 0, 1280, 800}, {1280, 120, 1440, 900}});
    app.input({350, 300});
    app.metrics({.42, .63, 1000, 9000, 16});
    app.tick(.02);
    assert(hasLabel(app.readings(), "CPU 42%") && hasLabel(app.readings(), "RAM 63%"));
    assert(app.panel().hit(260, 56) == ProfilePage);
    auto press = [&](int id) {
        auto &panel = app.panel();
        checkPanel(panel);
        assert(std::any_of(panel.buttons.begin(), panel.buttons.end(),
                           [=](auto &b) { return b.id == id; }));
        app.choose(id);
        checkPanel(app.panel());
    };
    press(Shop);
    press(MarketQuest);
    press(Shelf);
    press(MarketRow);
    press(Shelf + 7);
    press(MarketRow + 1);
    assert(hasLabel(app.panel(), "Daily goal"));
    press(Basics);
    press(ColorList);
    press(ShopID + 5);
    press(TokensPage);
    press(Back);
    press(Back);
    press(Settings);
    press(Bar);
    press(BarReading);
    assert(hasLabel(app.readings(), "RAM 63%"));
    press(PinMenu);
    press(PinNext);
    press(PinPrev);
    press(PinID);
    press(PinID + 1);
    press(AutoPins);
    press(Back);
    press(BarCounter);
    press(BarCounter);
    press(BarCounter);
    assert(hasLabel(app.readings(), "/min"));
    for (int i = 0; i < 4; ++i)
        press(BarCorner);
    assert(!app.readings().background.w);
    press(BarCorner);
    press(Back);
    press(Swimming);
    press(Free);
    press(Friends);
    press(Nearby);
    press(Back);
    press(Advanced);
    press(Interval);
    press(IdleMove);
    press(AnimateIcon);
    press(Back);
    press(Typing);
    press(Back);
    press(Sources);
    auto &tools = app.panel();
    for (int i = 0; i < 7; ++i)
        assert(std::any_of(tools.buttons.begin(), tools.buttons.end(),
                           [i](auto &button) { return button.id == SourceID + i; }));
    assert(mealSource(4999, Counts{0, 0, 0, 0, 0, 1, 0}, 5000, 32) == 32);
    press(SyncMenu);
    press(SharedIcon);
    press(SyncNow);
    press(Back);
    press(Bridge);
    press(Back);
    press(Back);
    press(Home);
    press(TokensPage);
    press(LimitTab);
    press(RangeID + 2);
    press(TokenChart);
    assert(hasLabel(app.panel(), "5K tokens"));
    press(Back);
    press(Home);
    press(NetworkPage);
    app.metrics({.1, .2, 0, 0, 16, 0, 0, true});
    app.metrics({.3, .4, 800, 700, 16});
    assert(hasLabel(app.panel(), "800B/s"));
    press(DetailID);
    press(DetailID + 1);
    press(Home);
    press(Play);
    press(HowTo);
    press(Back);
    press(Focus50);
    assert(hasLabel(app.readings(), "50:00"));
    press(Stop);
    press(Play);
    press(Moves);
    press(MoveID + 6);
    assert(h.sounds == 1 && app.closeRequested());
    app.overview();
    press(Play);
    press(FishHunt);
    assert(app.closeRequested());
    app.tick(.1);
    assert(app.food().visible && hasLabel(app.readings(), "Catch"));
    app.overview();
    press(Play);
    press(EndGame);
    press(MoreGames);
    press(ReefDive);
    press(Back);
    press(ReefPairs);
    press(Back);
    press(Hearts);
    app.tick(.2);
    assert(hasLabel(app.readings(), "♥"));
    app.overview();
    press(Toggle);
    app.overview();
    press(Settings);
    press(Alignment);
    app.tick(.1);
    assert(app.whale().visible);
    app.dismiss();
    app.tick(.1);
    assert(!app.food().visible && !app.whale().visible && app.hidden());
    app.overview();
    press(Toggle);
    Activity suspended;
    suspended.suspended = true;
    app.input(suspended);
    app.tick(.1);
    assert(!app.whale().visible && app.corner() == 4);
    app.input({350, 300});
    app.tick(.1);
    assert(app.whale().visible && app.corner() == 0);
    app.quickMenu();
    press(Settings);
    press(About);
    press(Back);
    press(Update);
}

void distantSeas() {
    Sandbox h;
    State s;
    s.midnight();
    s.begin();
    s.sources = 1;
    Tokens t;
    t.fresh[0] = 1;
    std::set<std::vector<Color>> foods;
    for (int i = 0; i < SeaStops; ++i) {
        Image food;
        meal(food, i);
        assert(foods.insert(food.pixels).second);
        if (i < SeaCoast) continue;
        auto stop = seaStop(i);
        assert(stop.level == 50 + (i - SeaCoast) * 10 && stop.km > seaStop(i - 1).km);
        s.active().xp = threshold(stop.level) - 1;
        s.distance = stop.km * 1000;
        assert(s.unlocked() == i - 1);
        ++s.active().xp;
        s.active().totalTokens = --s.distance;
        assert(s.unlocked() == i - 1);
        s.consume(t);
        assert(s.unlocked() == i && s.region == i && s.friends() == 127);
        for (double age = 0; age < 20; age += .1) {
            double rate = seaCurrent(i, age);
            assert(rate >= .85 && rate <= 1.15);
        }
    }
    assert(s.save(h.dir));
    State saved;
    assert(saved.load(h.dir) && saved.region == SeaStops - 1);
    App app(h.dir, h.dir, false, h);
    for (int id : {int(Map), int(MapPrevious), int(MapNext), RegionID + SeaCoast, int(Confirm)}) {
        if (id != Map) {
            const auto &p = app.panel();
            assert(std::any_of(p.buttons.begin(), p.buttons.end(),
                               [id](const auto &b) { return b.id == id; }));
        }
        app.choose(id);
        checkPanel(app.panel());
    }
    assert(saved.load(h.dir) && saved.region == SeaCoast);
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
    assert(s.consume(t) == 65 && !s.friends() && !s.pearls());
    t.fresh[0] = 1;
    s.consume(t);
    assert(s.friends() == 1 && s.pearls() == 0);
    s.harbor[SeaBonus] = 56;
    t.fresh[0] = 29000;
    s.consume(t);
    assert(s.unlocked() == 1 && s.region == 1);
    assert(s.equip(0) && s.pearls() == 27 && s.active().hat == 1);
    assert(s.equip(0) && s.pearls() == 27 && s.active().hat == 0);
    assert(s.equip(0) && s.pearls() == 27);
    assert(s.play() == 15 && s.play() == 15 && s.play() == 15 && s.play() == 0);
    t.fresh[0] = 3000000;
    s.consume(t);
    assert(s.today.tokenXP() == 900);
    s.earn(30000);
    assert(s.unlocked() == 6 && s.friends() == 127 && s.region == 6 && s.active().level() == 100);
    assert(s.adopt("Mori", 3));
    assert(s.unlocked() == 6 && s.active().level() == 1);
    for (int i = 0; i < 5; i++)
        assert(s.catchFood() == 25);
    assert(s.catchFood() == 1);
}
void swim() {
    State s;
    s.grow = true;
    s.distance = 3000000;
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
    for (auto reason : {CheckReason::Hourly, CheckReason::Dashboard}) {
        int interval = reason == CheckReason::Hourly ? 3600 : 600;
        assert(!updateDue(reason, interval - 1, true, false, false));
        assert(updateDue(reason, interval, true, false, false));
        assert(!updateDue(reason, interval, false, false, false));
        assert(!updateDue(reason, interval, true, true, false));
    }
    assert(!updateDue(CheckReason::Dashboard, 601, true, false, true));
    Swim swimmer;
    State profile;
    swimmer.makeIcon(profile);
    auto plain = swimmer.icon.pixels;
    swimmer.updateBadge = true;
    swimmer.makeIcon(profile);
    assert(swimmer.icon.pixels != plain);
    swimmer.updateBadge = false;
    swimmer.makeIcon(profile);
    assert(swimmer.icon.pixels == plain);
    auto release = [](std::string tag, std::string platform) {
        return std::string("{\"tag_name\":\"v") + tag +
               "\",\"draft\":false,\"prerelease\":false,\"assets\":[{\"state\":\"uploaded\",\"name\":"
               "\"Drift-" +
               tag + "-" + platform + "\"}]}";
    };
    assert(publishedVersion(release("99.3.10", "windows-x64.zip"), "windows-x64") == "99.3.10");
    assert(publishedVersion(release(DRIFT_VERSION, "linux-x64.tar.gz"), "linux-x64").empty());
    assert(publishedVersion(release("99.3.4", "linux-arm64.tar.gz"), "linux-x64").empty());
    assert(publishedVersion(release("99.4.0", "linux-arm64.tar.gz"), "linux-arm64") == "99.4.0");
    assert(publishedVersion(release("99.4.0-rc", "windows-x64.zip"), "windows-x64").empty());
    assert(publishedVersion("null", "windows-x64") == "error");
}
} // namespace
int main() {
    readingTests();
    quotaTests();
    glanceTests();
    monitorOnlyTests();
    limitRoutes();
    desktopRoutes();
    rewards();
    distantSeas();
    updates();
    growthTests();
    workAreaTests();
    testEncounters();
    drift::playTests();
    dashboard();
    swim();
    std::cout << "State, menus, routes, catches and update detection passed.\n";
}
