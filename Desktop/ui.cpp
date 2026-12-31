#include "drift_version.h"
#include "internal.hpp"
#include <cstdio>
#include <ctime>
#include <cctype>

namespace drift {
namespace {
using std::string;
using std::to_string;
string percent(double f) {
    return to_string(int(std::round(unit(f) * 100))) + "%";
}
string clockText(double seconds) {
    int n = int(std::ceil(seconds));
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%d:%02d", n / 60, n % 60);
    return buf;
}
constexpr Color white = 0xf6faff, mint = 0x73ebd5, gold = 0xffd580;
struct Canvas {
    Panel &view;
    Image &im;
    int hover;
    Color bg, cell, ink, hint, accent, line;
    Canvas(Panel &v, int hot, bool light)
        : view(v), im(v.background), hover(hot), bg(light ? 0xf2f7fa : 0x101e30),
          cell(light ? 0xffffff : 0x1b2e46), ink(light ? 0x0a2841 : white),
          hint(light ? 0x466176 : 0xadc3d8), accent(light ? 0x086e6c : mint),
          line(light ? 0xd6e3ec : 0x263d54) {
        v.texts.clear();
        v.buttons.clear();
        im.clear(panelW, panelH);
        block(im, 0, 0, panelW, panelH, bg);
    }
    void text(string str, int x, int y, int w, int h, int size, Color c, bool bold = false,
              int align = 0) {
        view.texts.push_back({{x, y, w, h}, std::move(str), c, size, bold, align});
    }
    void button(int id, string label, int x, int y, int w, int h, bool primary = false, int font = 14) {
        Color base = primary && id ? mint : cell;
        if (id == hover && id) base = blend(base, primary ? white : accent, .19);
        block(im, x, y, w, h, base, 9);
        if (id) view.buttons.push_back({{x, y, w, h}, id});
        text(label, x + 3, y, w - 6, h, font, !id ? hint : primary ? 0x072a36 : ink, true, 1);
    }
    void row(int id, string label, string detail, int y, int h = 40, bool on = false, int left = 26,
             int split = 175) {
        block(im, 14, y, 340, h, id && id == hover ? blend(cell, accent, .16) : cell, 9);
        if (id) view.buttons.push_back({{14, y, 340, h}, id});
        text(label, left, y, split - left - 2, h, 14, ink, true);
        text(detail, split, y, 341 - split, h, 13, on ? accent : hint, on, 2);
    }
    void foot(string msg, int y = 435) { text(std::move(msg), 10, y, 348, 30, 12, hint, false, 1); }
    void meter(int x, int y, int w, double amount, Color color) {
        block(im, x, y, w, 6, line, 3);
        block(im, x, y, int(w * unit(amount)), 6, color, 3);
    }
    void figure(const State &s, int k, int x, int y, double scale, double phase, int preview = -1,
                int item = -1) {
        Pose p{};
        p.power = 1;
        p.fin = .25 * std::sin(phase);
        auto a = s.active();
        if (preview >= 0 && preview < 5) a.hat = preview + 1;
        if (preview >= 5 && preview < 10) a.dye = preview - 4;
        auto market = s.harbor;
        if (item >= 0 && seaProduct(item).slot) {
            market[seaProduct(item).slot] = item + 1;
            market[SeaOwned] |= 1LL << item;
        }
        if (preview >= 0 && preview < 10) market[preview < 5 ? SeaHat : SeaSkin] = 0;
        if (market[SeaHat]) a.hat = 0;
        if (market[SeaSkin]) a.dye = -int(market[SeaSkin]);
        Color pixels[112 * 60];
        uint8_t mask[112 * 60];
        swimmer(pixels, mask, &p, phase, k, 0, s.displayStage(), s.grow ? a.route : 0,
                s.grow ? a.dye : 0, s.grow ? a.hat : 0, -1, s.grow ? a.seed : 0,
                s.grow ? s.accent() : 0, s.skin, s.grow ? a.markingProgress().count : 0);
        if (s.grow) seaPaint(pixels, market.data(), phase, 0, 0, seaMonth(), item == 22, item == 23);
        blit(im, pixels, 112, 60, x, y, scale);
    }
};
} // namespace
std::string App::Impl::species(int i) const {
    const char *en[] = {"Humpback", "Orca", "Sperm whale", "Beluga", "Great white", "Whale shark"};
    const char *ko[] = {"혹등고래", "범고래", "향유고래", "흰고래", "백상아리", "고래상어"};
    return t(en[i], ko[i]);
}
std::string App::Impl::region(int i) const {
    auto stop = seaStop(i);
    return t(stop.name, stop.koName);
}
std::string App::Impl::buddy(int i) const {
    const char *en[] = {"Clownfish",  "Sea turtle",  "Manta ray", "Jellyfish",
                        "Anglerfish", "Giant squid", "Nautilus"};
    const char *ko[] = {"흰동가리", "바다거북",   "만타가오리", "해파리",
                        "초롱아귀", "대왕오징어", "앵무조개"};
    return t(en[i], ko[i]);
}

void App::Impl::paint(int hover) {
    Canvas c(view, hover, s.light);
    auto reefIcon = [&](int kind, int x, int y, int size) {
        uint32_t px[144];
        reefSprite(px, kind);
        blit(view.background, px, 12, 12, x, y, size);
    };
    auto &im = c.im;
    using std::to_string;
    auto on = [&](bool v) { return v ? t("On", "켬") : t("Off", "끔"); };
    auto sub = [&](std::string str, int y) { c.text(str, 18, y, 330, 24, 12, c.hint, true); };
    bool update = !latest.empty() && latest != "error";
    const char *en[] = {"Overview", "My whale", "Settings", "Play & focus", "Map",     "AI usage",
                        "Shop",     "System",   "Friends",  "Updates",      "Displays"};
    const char *ko[] = {"요약", "내 고래", "설정", "놀이와 집중", "지도",     "AI 사용량",
                        "상점", "시스템",  "동료", "업데이트",    "화면 연결"};
    string title;
    switch (page) {
    case Page::Swimming:
        title = t("Swimming", "유영");
        break;
    case Page::Advanced:
        title = t("Advanced", "고급");
        break;
    case Page::MoreGames:
        title = t("More games", "놀이 더 보기");
        break;
    case Page::Bar:
        title = t("Live readings", "실시간 표시줄");
        break;
    case Page::Moves:
        title = t("Moves", "동작");
        break;
    case Page::HowTo:
        title = t("How to play", "놀이 방법");
        break;
    case Page::TokenChart:
        title = t("Token details", "토큰 상세");
        break;
    case Page::Sources:
        title = syncMenu ? t("Auto limits", "한도 연동") : t("AI tools", "AI 도구");
        break;
    case Page::Breakdown:
        title = t("System details", "시스템 상세");
        break;
    case Page::Bridge:
        title = t("Local bridge", "로컬 연동");
        break;
    case Page::Quick:
        title = "Drift";
        break;
    case Page::About:
        title = t("About Drift", "Drift 소개");
        break;
#include "growth_titles.inc"
    default:
        title = t(en[int(page)], ko[int(page)]);
    }
    bool signedUpdate = update && !offer.digest.empty();
    string updateAction = signedUpdate ? t("Update & Relaunch", "업데이트 후 다시 열기")
                                       : t("View on GitHub", "GitHub에서 보기");
    if (staging.valid()) updateAction = t("Installing…", "설치 중…");
    if (page != Page::Home) {
        c.button(Back, t("‹  Back", "‹  뒤로"), 14, 12, 74, 33, false, 13);
        c.text(title, 91, 9, 186, 39, 18, c.ink, true, 1);
        if (page != Page::Update) c.button(Home, t("Home", "요약"), 280, 12, 74, 33, false, 13);
    }
    auto &a = s.active();
    int level = a.level();
    double fraction =
        level == 100 ? 1 : (a.xp - threshold(level)) / double(threshold(level + 1) - threshold(level));
    auto progress = level == 100 ? t("Max level", "최고 레벨")
                                 : to_string(a.xp - threshold(level)) + " / " +
                                       to_string(threshold(level + 1) - threshold(level)) + " XP";
    auto coins = s.ko ? "진주 " + compact(s.pearls()) + "개" : compact(s.pearls()) + " pearls";
    bool gated = !s.grow && (page == Page::Map || page == Page::Shop);
    if (gated) {
        c.figure(s, s.kind, 184, 144, 2.1, swim.phase);
        c.text(t("Raise a calf", "새끼 고래 키우기"), 12, 220, 344, 42, 22, c.ink, true, 1);
        c.foot(t("Earn XP from play, focus timers and AI tools.",
                 "놀이와 집중 시간, AI 사용량으로 경험치를 얻어요."),
               274);
        c.foot(t("You choose which local logs to count.", "연결할 도구는 직접 선택할 수 있어요."), 298);
        c.button(Growth, a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"),
                 36, 354, 296, 48, true, 16);
        return;
    }
    switch (page) {
    case Page::Home: {
        ocean(im, 149, s.grow ? s.region : 0);
        c.text("DRIFT", 18, 11, 94, 20, 12, mint, true);
        c.text(s.grow ? a.name : species(s.kind), 17, 33, 184, 34, 23, white, true);
        c.text(s.grow ? "Lv. " + to_string(level) + "    " + progress
                      : t("Free to explore", "오늘도 헤엄치는 중"),
               18, 70, 192, 22, 13, 0xc5e5f2, true);
        if (s.grow) {
            block(im, 18, 102, 156, 6, 0x315575, 3);
            block(im, 18, 102, int(fraction * 156), 6, mint, 3);
        }
        c.figure(s, s.kind, 276, 60, 1.53, swim.phase);
        c.button(ProfilePage, t("View profile   ›", "프로필 보기   ›"), 199, 100, 153, 32, true, 13);
        view.buttons.back().bounds = {0, 0, 368, 149};
        if (timer > 0)
            c.text(clockText(timer), 99, 11, 82, 21, 13, gold, true, 2);
        else if (s.grow)
            c.text(region(s.region), 75, 11, 140, 20, 11, 0xade2ea, false, 2);
        auto systemReading = [&](int x, string label, int id, double ratio, Color color) {
            if (id == hover) block(im, x, 154, 167, 74, blend(c.bg, c.accent, .11), 9);
            view.buttons.push_back({{x, 154, 167, 74}, id});
            c.text(label, x + 10, 162, 50, 34, 15, c.ink, true);
            c.text(percent(ratio), x + 62, 162, 76, 34, 20, c.ink, true, 2);
            c.text("›", x + 141, 162, 20, 31, 19, c.hint, false, 1);
            c.meter(x + 10, 205, 147, ratio, color);
        };
        systemReading(12, "CPU", System, stats.cpu, 0x5fe2c5);
        systemReading(189, "RAM", MemoryPage, stats.memory, 0x7bafff);
        block(im, 184, 165, 1, 51, c.line);
        block(im, 20, 230, 328, 1, c.line);
        auto reading = [&](int y, string label, string value, int id) {
            const bool network = id == NetworkPage;
            int h = network ? 47 : 64;
            Color back = id == hover ? blend(c.bg, c.accent, .11) : c.bg;
            block(im, 11, y, 346, h, back, 9);
            view.buttons.push_back({{11, y, 346, h}, id});
            c.text(label, 20, y, 116, h, network ? 13 : 15, network ? c.hint : c.ink, !network);
            c.text(value, network ? 111 : 137, y, network ? 214 : 188, h, network ? 13 : 16,
                   network ? c.hint : c.accent, !network, 2);
            c.text("›", 329, y, 20, h - 2, 20, c.hint, false, 1);
            block(im, 20, y + h, 328, 1, c.line);
        };
        if (auto data = limits(); s.counter == 5 && !ranked(data).empty()) {
            reading(231, t("AI limits", "AI 한도"), "", TokensPage);
            auto list = ranked(data);
            int x = list.size() > 2 ? 135 : list.size() == 2 ? 165 : 246;
            for (int n = 0; n < std::min(2, int(list.size())); ++n, x += 80) {
                int i = list[n];
                drawLogo(c.im, logo(i, data), x, 256, c.ink);
                c.text(to_string(data[i].windows[0].left) + "%", x + 18, 231, 52, 64, 15, c.accent,
                       true);
            }
            if (list.size() > 2)
                c.text("+" + to_string(list.size() - 2), x, 231, 33, 64, 12, c.hint, true);
        } else
            reading(231,
                    !s.grow && s.monitorPaused ? t("Session tokens", "실행 후 토큰")
                                               : t("Tokens today", "오늘 쓴 토큰"),
                    s.monitoring() && (s.sources || total(displayCounts().fresh))
                        ? compactTokens(total(displayCounts().fresh))
                        : t("Connect", "연결하기"),
                    s.monitoring() ? TokensPage : Sources);
        reading(297, t("Network", "네트워크"), "↓ " + rate(stats.down) + "   ↑ " + rate(stats.up),
                NetworkPage);
        c.button(Play, t("Play", "놀이"), 14, 360, 60, 42, false, 13);
        c.button(Map, t("Map", "지도"), 79, 360, 60, 42, false, 13);
        c.button(Shop, t("Shop", "상점"), 144, 360, 60, 42, false, 13);
        c.button(Toggle, hide ? t("Show", "표시") : t("Hide", "숨기기"), 209, 360, 62, 42, false, 13);
        c.button(Settings, t("Settings", "설정"), 276, 360, 78, 42, false, 13);
        if (update)
            c.button(staging.valid() ? Update
                     : signedUpdate  ? Install
                                     : Release,
                     "↑  " + latest + "  ·  " + updateAction, 14, 416, 340, 44, true);
        else if (timer > 0)
            c.button(Stop, t("End focus   ", "집중 종료   ") + clockText(timer), 14, 416, 340, 44);
        else if (s.grow)
            c.button(Friends, region(s.region) + "    ·    " + coins + "    ›", 14, 416, 340, 44);
        else
            c.button(Growth,
                     a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"), 14,
                     416, 340, 44, true);
        break;
    }
#include "growth_ui.inc"
#include "controls.inc"
    case Page::System: {
        for (int i = 0; i < 3; i++) {
            int y = 62 + i * 122;
            Color color = i == 0 ? 0x56d6bd : i == 1 ? 0x75abff : 0xb298ff;
            c.text(i == 0   ? "CPU"
                   : i == 1 ? t("Memory", "메모리")
                            : t("Network", "네트워크"),
                   18, y, 99, 30, 15, c.ink, true);
            string val = i == 0   ? percent(stats.cpu)
                         : i == 1 ? compact(stats.totalGiB * stats.memory) + " / " +
                                        compact(stats.totalGiB) + " GiB"
                                  : "↓ " + rate(stats.down) + "   ↑ " + rate(stats.up);
            c.text(val, 111, y, 239, 30, 15, c.ink, true, 2);
            block(im, 14, y + 36, 340, 72, c.cell, 9);
            double maxRate = 1;
            for (auto v : history)
                maxRate = std::max({maxRate, v.down, v.up});
            for (int j = 0; j < 60; j++) {
                auto v = history[j];
                double a = i == 0 ? v.cpu : i == 1 ? v.memory : v.down / maxRate;
                int h = int(unit(a) * 58);
                block(im, 21 + int(j * 5.5), y + 101 - h, 4, h, color);
                if (i == 2) {
                    int b = int(v.up / maxRate * 58);
                    block(im, 21 + int(j * 5.5), y + 101 - b, 2, b, gold);
                }
            }
        }
        for (int i = 0; i < 3; ++i)
            view.buttons.push_back({{14, 62 + i * 122, 340, 108}, DetailID + i});
        c.button(Breakdown, t("Last minute   ·   Details   ›", "최근 1분   ·   상세 보기   ›"), 14, 429,
                 340, 34);
        break;
    }
#include "charts.inc"
    case Page::Map: {
        bool deep = selected >= SeaCoast;
        c.text(compact(s.distance / 1000.) + " km", 17, 56, 105, 32, 16, c.accent, true);
        c.button(deep ? MapPrevious : 0, "‹", 123, 55, 32, 34, false, 19);
        c.text(deep ? "2 / 2" : "1 / 2", 156, 55, 46, 34, 13, c.ink, true, 1);
        c.button(deep ? 0 : MapNext, "›", 203, 55, 32, 34, false, 19);
        c.button(Friends, t("Friends   ›", "동료   ›"), 242, 55, 112, 34);
        int first = deep ? SeaCoast : 0, end = deep ? SeaStops : SeaCoast;
        int spacing = deep ? 46 : 40;
        for (int i = first; i < end; i++) {
            auto stop = seaStop(i);
            bool open = i <= s.unlocked();
            int y = 98 + (i - first) * spacing;
            int mid = y + spacing / 2 - 2;
            c.row(RegionID + i, region(i),
                  i == s.region ? t("Here", "현재 위치")
                  : open        ? t("Open", "이동 가능")
                                : to_string(stop.km) + " km · Lv." + to_string(stop.level),
                  y, spacing - 4, open, 55, 211);
            if (deep) {
                Image icon;
                meal(icon, i);
                blit(im, icon.pixels.data(), icon.w, icon.h, 35, mid, .95);
            } else {
                Color fish[1120];
                companion(fish, companionID[i], swim.phase, -1);
                blit(im, fish, 40, 28, 35, mid, .88);
            }
            if (selected == i) block(im, 14, mid - 12, 4, 24, c.accent, 2);
        }
        auto stop = seaStop(selected);
        Image food;
        meal(food, selected);
        blit(im, food.pixels.data(), 36, 36, 43, 418, 1.15);
        c.text(t(stop.food, stop.koFood), 67, 398, 136, 42, 14, c.ink, true);
        bool allowed = selected <= s.unlocked() && selected != s.region;
        c.button(allowed ? Confirm : 0,
                 selected == s.region ? t("You’re here", "현재 위치")
                 : allowed            ? t("Travel", "이동")
                                      : t("Locked", "잠김"),
                 207, 396, 147, 42, allowed);
        if (!allowed && selected > s.unlocked()) {
            c.text(t("Distance", "거리") + "  " + compact(s.distance / 1000.) + " / " +
                       to_string(stop.km) + " km",
                   16, 439, 200, 20, 11, c.hint);
            c.text(t("Best Lv. ", "최고 레벨 ") + to_string(s.bestLevel()) + " / " +
                       to_string(stop.level),
                   220, 439, 132, 20, 11, c.hint, true, 2);
            c.meter(16, 462, 186, s.distance / (1000. * stop.km), c.accent);
            c.meter(219, 462, 133, double(s.bestLevel()) / stop.level, 0x739ee9);
        } else {
            auto detail = (deep ? string() : buddy(selected) + "   ·   ") + t(stop.stroke, stop.koStroke);
            if (s.sightings & (1 << selected)) {
                auto scene = seaEncounter(selected);
                c.text(t("Seen here", "여기서 발견") + "  ·  " + t(scene.name, scene.koName),
                       10, 439, 348, 17, 12, c.accent, true, 1);
                c.text(detail, 10, 456, 348, 17, 12, c.hint, false, 1);
            } else
                c.foot(detail, 438);
        }
        break;
    }
    case Page::Friends: {
        c.foot(!s.grow ? t("Enable growth to swim with friends.", "고래 키우기를 켜면 친구들이 함께 헤엄쳐요.")
               : s.partner >= 0 ? t("Your second whale has priority.", "두 번째 고래가 친구보다 먼저 동행해요.")
                                : t("Idle time  ·  1 at 3s, 2 at 10s, 3 at 20s, all at 40s",
                                    "쉴 때 3초, 10초, 20초에 한 마리씩, 40초엔 모두 와요."), 50);
        for (int i = 0; i < 7; i++) {
            bool open = s.friends() & (1 << i), enabled = open && !(s.dismissed & (1 << i));
            auto days = visitLabel(i);
            c.row(s.grow && open ? FriendID + i : 0, buddy(i),
                  open ? (days.empty() ? "" : days + " · ") + on(enabled)
                       : to_string(i ? seaStop(i).km : 1) + " km  ·  Lv." + to_string(seaStop(i).level),
                  82 + 37 * i, 34, enabled, 68, 201);
            Color fish[1120];
            companion(fish, companionID[i], swim.phase, -1);
            blit(im, fish, 40, 28, 40, 99 + i * 37, 1.05);
        }
        c.button(!s.grow ? Growth : s.friends() ? AllFriends : 0,
                 !s.grow ? (a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"))
                 : s.friends() & s.dismissed ? t("Select all", "모두 선택") : t("Clear all", "모두 해제"),
                 14, 345, 340, 37, true);
        string nearby[] = {t("While charging", "전원 연결 중"), t("Always", "항상"), t("Never", "끔")};
        c.row(Nearby, t("Nearby life", "주변 생물"), nearby[s.nearby], 393, 38);
        auto scene = s.sightings & (1 << s.region) ? seaEncounter(s.region)
            : encounterHint(s.grow, s.nearby != 2, !(s.friends() & ~s.dismissed) && s.partner < 0);
        c.foot(t("Sightings ", "발견 ") + to_string(encounterCount(s.sightings)) + "/" +
               to_string(SeaStops) + "  ·  " + t(scene.name, scene.koName), 431);
        break;
    }
    case Page::Shop: {
#include "market.inc"
        break;
    }
    case Page::Update: {
        c.figure(s, s.kind, 184, 116, 1.68, swim.phase);
        c.text("Drift " DRIFT_VERSION, 12, 171, 344, 40, 24, c.ink, true, 1);
        string status =
            staging.valid()
                ? t("Keep Drift open until it restarts.", "다시 열릴 때까지 앱을 켜 두세요.")
            : installError      ? t("Couldn’t install. Retry or download manually.",
                                    "설치 실패. 재시도하거나 직접 내려받으세요.")
            : request.valid()   ? t("Checking…", "확인 중…")
            : latest == "error" ? t("Couldn’t check for updates.", "업데이트를 확인할 수 없습니다.")
            : update            ? latest + t(" available", " 출시")
            : checked ? t("No newer build for this platform.", "이 환경에 맞는 새 버전이 없습니다.")
                      : t("Updates from GitHub Releases", "GitHub Releases에서 업데이트");
        c.foot(status, 215);
        c.row(Automatic, t("Check automatically", "자동 확인"), on(s.automatic), 269, 46, s.automatic,
              26, 234);
        c.button(request.valid() || staging.valid() ? 0 : Check, t("Check now", "지금 확인"), 14, 328,
                 340, 43);
        c.button(staging.valid() ? 0
                 : signedUpdate  ? Install
                                 : Release,
                 updateAction, 14, 383, 340, 43, true);
        if (signedUpdate && !staging.valid()) {
            c.button(Release, t("View on GitHub", "GitHub에서 보기"), 14, 434, 166, 32, false, 12);
            c.button(Later, t("Later", "나중에"), 188, 434, 166, 32, false, 12);
        } else
            c.foot(staging.valid()
                       ? t("Checking the signed download…", "다운로드한 파일의 서명을 확인합니다.")
                       : t("Signed updates install in Drift.",
                           "서명이 있는 버전은 앱에서 설치할 수 있어요."));
        break;
    }
    case Page::Alignment: {
        if (swim.links.empty()) {
            c.figure(s, s.kind, 184, 162, 1.8, swim.phase);
            c.foot(t("No shared display edges.", "연결된 화면 경계가 없어요."), 251);
            c.foot(t("Place displays side by side or stack them.",
                     "시스템 설정에서 화면을 서로 맞닿게 배치하세요."),
                   279);
            break;
        }
        auto &l = swim.links[edge];
        int offset = swim.alignShifts.count(l.key) ? swim.alignShifts.at(l.key) : 0;
        int scale = swim.alignScales.count(l.key) ? swim.alignScales.at(l.key) : 100;
        c.button(PreviousEdge, "‹", 14, 63, 54, 40, false, 23);
        c.button(NextEdge, "›", 300, 63, 54, 40, false, 23);
        c.text(t("Displays  ", "화면  ") + to_string(l.from + 1) + (l.vertical ? "  ↕  " : "  ↔  ") +
                   to_string(l.to + 1),
               74, 62, 220, 42, 17, c.ink, true, 1);
        auto a = swim.screens[l.from], b = swim.screens[l.to];
        double left = std::min(a.x, b.x), top = std::min(a.y, b.y);
        double w = std::max(a.x + a.w, b.x + b.w) - left, h = std::max(a.y + a.h, b.y + b.h) - top;
        bool portrait = l.portrait;
        double f = std::min(306. / w, (portrait ? 77. : 109.) / h);
        offset = l.clampOffset(offset);
        auto X = [&](double x) { return 184 + int((x - left - w * .5) * f); };
        auto Y = [&](double y) { return (portrait ? 149 : 169) + int((y - top - h * .5) * f); };
        for (int i : {l.from, l.to}) {
            auto r = swim.screens[i];
            int ww = int(r.w * f), hh = int(r.h * f);
            block(im, X(r.x), Y(r.y), ww - 2, hh - 2, 0x265476, 5);
            c.text(to_string(i + 1), X(r.x), Y(r.y), ww, hh, 18, white, true, 1);
        }
        auto anchor = swim.guideAnchor(s, l);
        int x = X(anchor.x), y = Y(anchor.y);
        if (l.vertical) {
            block(im, x - 2, y - 18, 4, 18, gold, 2);
            block(im, X(anchor.x + offset) - 2, y, 4, 18, gold, 2);
        } else {
            block(im, x - 18, y - 2, 18, 4, gold, 2);
            block(im, x, Y(anchor.y + offset) - 2, 18, 4, gold, 2);
        }
        if (portrait) {
            c.button(AlignTop, t("Top", "위 맞춤"), 14, 199, 75, 33, false, 12);
            c.button(AlignCenter, t("Center", "중앙 맞춤"), 93, 199, 75, 33, false, 12);
            c.button(AlignBottom, t("Bottom", "아래 맞춤"), 172, 199, 75, 33, false, 12);
            c.button(AlignUpFine, "↑ 1", 251, 199, 49, 33, false, 12);
            c.button(AlignDownFine, "↓ 1", 304, 199, 50, 33, false, 12);
        }
        auto adjust = [&](int y, string label, string value, int less, int more) {
            c.text(label, 18, y, 132, 36, 14, c.ink, true);
            c.button(less, "−", 152, y, 48, 36, false, 19);
            c.text(value, 201, y, 102, 36, 15, c.accent, true, 1);
            c.button(more, "+", 305, y, 49, 36, false, 19);
        };
        adjust(241, l.vertical ? t("Horizontal", "좌우") : t("Height", "높이"),
               to_string(offset) + " px", AlignLess, AlignMore);
        adjust(285, t("Whale size", "고래 크기"), to_string(scale) + "%", ScaleLess, ScaleMore);
        c.button(AlignReset, t("Reset pair", "이 경계 초기화"), 14, 332, 124, 38, false, 13);
        c.button(Preview,
                 swim.preview ? t("Show guides", "안내선 보기")
                              : t("Preview both ways", "왕복 미리보기"),
                 146, 332, 208, 38);
        c.foot(to_string(edge + 1) + " / " + to_string(swim.links.size()) +
                   t("  ·  Adjust display ", "  ·  보정할 화면  ") + to_string(l.to + 1),
               374);
        c.button(Settings, t("Cancel", "취소"), 14, 412, 166, 44);
        c.button(SaveAlign, t("Save", "저장"), 188, 412, 166, 44, true);
        break;
    }
    }
    if (msgTime > 0 || readOnly || writeFailed) {
        bool home = page == Page::Home;
        // The hosts paint all text last. Replace the title instead of drawing
        // a second string across the back and home buttons.
        auto &texts = view.texts;
        texts.erase(std::remove_if(texts.begin(), texts.end(),
                                   [home](const Text &text) {
                                       return home ? text.bounds.y < 30
                                                   : text.bounds.y == 9 && text.bounds.x == 91;
                                   }),
                    texts.end());
        int x = home ? 10 : 91, w = home ? 348 : 186, y = home ? 3 : 12;
        block(im, x, y, w, 31, 0xffdf99, 7);
        c.text(readOnly      ? t("Read-only settings", "설정 파일 읽기 전용")
               : writeFailed ? t("Couldn’t save changes", "저장하지 못했습니다.")
                             : message,
               x + 2, y, w - 4, 31, 12, 0x272103, true, 1);
    }
}
} // namespace drift
