#include "internal.hpp"
#include <cstdio>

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
    void figure(const State &s, int k, int x, int y, double scale, double phase, int preview = -1) {
        Pose p{};
        p.power = 1;
        p.fin = .25 * std::sin(phase);
        auto a = s.pod[k];
        if (preview >= 0 && preview < 5) a.hat = preview + 1;
        if (preview >= 5 && preview < 10) a.dye = preview - 4;
        Color pixels[112 * 60];
        uint8_t mask[112 * 60];
        swimmer(pixels, mask, &p, phase, k, 0, s.grow ? a.stage() : 2, s.grow ? s.region % 6 : 0, a.dye,
                a.hat, -1);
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
    const char *en[] = {"Shallow Waters", "Coral Reef",         "Open Ocean",  "Frozen Sea",
                        "Midnight Zone",  "Hydrothermal Vents", "Astral Ocean"};
    const char *ko[] = {"얕은 바다", "산호초", "대양", "빙해", "심해", "열수구", "별빛 바다"};
    return t(en[i], ko[i]);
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
    auto &im = c.im;
    using std::to_string;
    auto on = [&](bool v) { return v ? t("On", "켬") : t("Off", "끔"); };
    auto sub = [&](std::string str, int y) { c.text(str, 18, y, 330, 24, 12, c.hint, true); };
    bool update = !latest.empty() && latest != "error";
    const char *en[] = {"Overview", "My whale", "Settings", "Play & focus", "Map",     "AI tools",
                        "Shop",     "System",   "Friends",  "Updates",      "Displays"};
    const char *ko[] = {"요약", "내 고래", "설정", "놀이와 집중", "지도",     "AI 도구",
                        "상점", "시스템",  "동료", "업데이트",    "화면 연결"};
    auto title = t(en[int(page)], ko[int(page)]);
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
    auto coins = compact(s.pearls()) + t(" pearls", " 진주");
    bool gated = !s.grow && (page == Page::Map || page == Page::Tokens || page == Page::Shop ||
                             page == Page::Friends);
    if (gated) {
        c.figure(s, s.kind, 184, 144, 2.1, swim.phase);
        c.text(t("Raise a calf", "새끼 고래 키우기"), 12, 220, 344, 42, 22, c.ink, true, 1);
        c.foot(t("Earn XP from play, focus timers and AI tools.",
                 "놀이와 집중 시간, AI 사용량으로 경험치를 얻어요."),
               274);
        c.foot(t("You choose which local logs to count.", "연결할 도구는 직접 선택할 수 있어요."), 298);
        c.button(Growth, t("Start growing", "키우기 시작"), 36, 354, 296, 48, true, 16);
        return;
    }
    switch (page) {
    case Page::Home: {
        ocean(im, 149, s.grow ? s.region : 0);
        c.text("DRIFT", 18, 11, 94, 20, 12, mint, true);
        c.text(species(s.kind), 17, 33, 184, 34, 23, white, true);
        c.text(s.grow ? "Lv. " + to_string(level) + "    " + progress
                      : t("Free to explore", "오늘도 헤엄치는 중"),
               18, 70, 192, 22, 13, 0xc5e5f2, true);
        if (s.grow) {
            block(im, 18, 102, 156, 6, 0x315575, 3);
            block(im, 18, 102, int(fraction * 156), 6, mint, 3);
        }
        c.figure(s, s.kind, 276, 60, 1.53, swim.phase);
        c.button(ProfilePage, t("View profile   ›", "프로필 보기   ›"), 199, 100, 153, 32, true, 13);
        if (timer > 0)
            c.text(clockText(timer), 99, 11, 82, 21, 13, gold, true, 2);
        else if (s.grow)
            c.text(region(s.region), 75, 11, 140, 20, 11, 0xade2ea, false, 2);
        auto reading = [&](int y, string label, string value, Color color, int id, double ratio) {
            Color back = id == hover ? blend(c.bg, c.accent, .11) : c.bg;
            block(im, 11, y, 346, 46, back, 9);
            view.buttons.push_back({{11, y, 346, 46}, id});
            c.text(label, 20, y, 125, 46, 15, c.ink, true);
            if (ratio >= 0) c.meter(137, y + 20, 107, ratio, color);
            c.text(value, 137, y, 188, 46, ratio >= 0 ? 19 : 15, id == TokensPage ? c.accent : c.ink,
                   true, 2);
            c.text("›", 329, y, 20, 44, 20, c.hint, false, 1);
            block(im, 20, y + 46, 328, 1, c.line);
        };
        reading(155, "CPU", percent(stats.cpu), 0x5fe2c5, System, stats.cpu);
        reading(203, t("Memory", "메모리"), percent(stats.memory), 0x7bafff, MemoryPage, stats.memory);
        reading(251, t("Network", "네트워크"), "↓ " + rate(stats.down) + "   ↑ " + rate(stats.up), 0,
                NetworkPage, -1);
        reading(299, t("Tokens today", "오늘 쓴 토큰"),
                s.grow && (s.sources || s.today.fresh()) ? compact(s.today.fresh())
                                                         : t("Connect", "연결하기"),
                0, TokensPage, -1);
        c.button(Play, t("Play", "놀이"), 14, 360, 76, 42);
        c.button(Map, t("Map", "지도"), 97, 360, 76, 42);
        c.button(Toggle, hide ? t("Show", "표시") : t("Hide", "숨기기"), 180, 360, 76, 42);
        c.button(Settings, t("Settings", "설정"), 263, 360, 91, 42);
        if (update)
            c.button(Release, "↑  " + latest + t("  ·  View on GitHub", "  ·  GitHub에서 보기"), 14,
                     416, 340, 44, true);
        else if (timer > 0)
            c.button(Stop, t("End focus   ", "집중 종료   ") + clockText(timer), 14, 416, 340, 44);
        else if (s.grow)
            c.button(Friends, region(s.region) + "    ·    " + coins + "    ›", 14, 416, 340, 44);
        else
            c.button(Growth, t("Start growing", "키우기 시작"), 14, 416, 340, 44, true);
        break;
    }
    case Page::Profile: {
        const char *stages[] = {"Calf", "Juvenile", "Adult", "Elder", "Mythic", "Leviathan"};
        const char *stagesKo[] = {"새끼", "유년기", "성체", "엘더", "신화", "리바이어던"};
        c.text(s.grow ? "Lv. " + to_string(level) + "   " + t(stages[a.stage()], stagesKo[a.stage()])
                      : t("Choose your swimmer", "함께할 친구를 골라 보세요"),
               18, 56, 200, 25, 14, c.ink, true);
        if (s.grow) c.text(progress, 202, 56, 146, 25, 13, c.accent, true, 2);
        c.meter(17, 89, 334, s.grow ? fraction : 0, c.accent);
        for (int k = 0; k < 6; k++) {
            int x = 14 + (k % 2) * 174, y = 109 + k / 2 * 81;
            c.button(SpeciesID + k, "", x, y, 166, 74, s.kind == k);
            c.figure(s, k, x + 83, y + 25, .87, swim.phase);
            c.text(species(k), x + 4, y + 47, 158, 24, 13, s.kind == k ? 0x062a35 : c.ink, true, 1);
        }
        c.button(Feed, t("Feed", "먹이 주기"), 14, 359, 166, 42);
        c.button(Shop, t("Shop", "상점") + "   ›", 188, 359, 166, 42);
        c.button(Growth,
                 s.grow ? t("Pause growth", "키우기 잠시 멈춤") : t("Start growing", "키우기 시작"), 14,
                 414, 340, 44, !s.grow);
        break;
    }
    case Page::Settings: {
        c.row(Language, t("Language", "언어"), t("English", "한국어"), 57, 37, true);
        bool login = host.startsAtLogin();
        c.row(Login, t("Open at login", "로그인 시 실행"), on(login), 99, 37, login);
        c.row(Click, t("Click swimmer", "고래 클릭"), on(s.click), 141, 37, s.click);
        c.row(Free, t("Swim path", "유영 경로"),
              s.freeSwim ? t("Free swim", "자유 유영") : t("Near the bottom", "화면 아래"), 183, 37);
        c.row(Alignment, t("Display alignment", "화면 연결 보정"),
              to_string(swim.screens.size()) + "   ›", 225, 37);
        c.row(Update, t("Updates", "업데이트"), update ? latest + "   ›" : "0.3.3   ›", 267, 37,
              update);
        c.button(Size,
                 s.size == 0   ? t("Small", "작게")
                 : s.size == 1 ? t("Medium", "보통 크기")
                               : t("Large", "크게"),
                 14, 311, 106, 39);
        c.button(Speed,
                 s.pace == 0   ? t("Slow", "느리게")
                 : s.pace == 1 ? t("Steady", "보통 속도")
                               : t("Fast", "빠르게"),
                 130, 311, 108, 39);
        c.button(Light, s.light ? t("Light", "라이트") : t("Dark", "다크"), 248, 311, 106, 39);
        c.button(Power, s.eco ? "24 FPS" : "48 FPS", 14, 357, 106, 40);
        c.button(React, t("React to load   ", "시스템 반응   ") + on(s.react), 130, 357, 224, 40,
                 s.react);
        c.button(Recall, t("Recall", "불러오기"), 14, 412, 166, 45);
        c.button(Quit, t("Quit Drift", "Drift 종료"), 188, 412, 166, 45);
        break;
    }
    case Page::Play: {
        const char *moves[] = {"Breach",      "Tail smash",  "Fluke dive",
                               "Bubble roll", "Ambush leap", "Filter sweep"};
        const char *movesKo[] = {"브리칭",    "꼬리 내려치기", "깊이 잠수",
                                 "거품 회전", "기습 점프",     "먹이 훑기"};
        c.figure(s, s.kind, 184, 112, 1.68, swim.phase);
        c.button(Signature, t(moves[s.kind], movesKo[s.kind]), 14, 178, 340, 48, true, 16);
        c.button(Feed, t("Drop food", "먹이 떨어뜨리기"), 14, 235, 166, 43);
        c.button(Leap, t("Jump", "점프"), 188, 235, 166, 43);
        sub(t("Focus timer", "집중 타이머"), 300);
        if (timer > 0)
            c.button(Stop, t("Stop   ", "중지   ") + clockText(timer), 14, 333, 340, 46);
        else
            for (int i = 0; i < 3; i++)
                c.button(Focus5 + i, to_string(5 + 10 * i) + t(" min", "분"), 14 + i * 116, 333, 108,
                         46);
        c.foot(
            t("Alt-click to feed. Alt-drag to move.", "Alt + 클릭으로 먹이 주기, Alt + 드래그로 이동"),
            408);
        break;
    }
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
        c.foot(t("Last minute    ·    Purple ↓   Gold ↑", "최근 1분    ·    보라 ↓   금색 ↑"));
        break;
    }
    case Page::Tokens: {
        c.text(t("New tokens today", "오늘의 새 토큰"), 18, 56, 185, 37, 15, c.ink, true);
        c.text(compact(s.today.fresh()), 193, 54, 155, 40, 25, c.accent, true, 2);
        auto cached = std::accumulate(s.today.counts.cached.begin(), s.today.counts.cached.end(),
                                      std::uint64_t(0));
        sub(t("Cached reads   ", "캐시 읽기   ") + compact(cached) + "     ·     " +
                to_string(s.today.tokenXP()) + " XP",
            96);
        const char *tools[] = {"Claude Code", "Codex", "Gemini CLI", "Cursor", "Other tools"};
        for (int i = 0; i < 5; i++) {
            bool active = s.sources & (1 << i);
            c.row(SourceID + i, i == 4 ? t("Other tools", "기타 도구") : tools[i],
                  compact(s.today.counts.fresh[i]) + "    ·    " + on(active), 129 + i * 47, 41,
                  active);
        }
        c.row(Drop, t("Auto feed", "자동 먹이"),
              s.drop ? compact(dropInterval[s.drop]) + t(" tokens", " 토큰") : on(false), 371, 43);
        c.foot(t("Counts new activity in enabled local logs.",
                 "켠 도구의 로컬 기록에서 새 사용량만 집계해요."));
        break;
    }
    case Page::Map: {
        c.text(compact(s.distance / 1000.) + " km", 17, 56, 170, 32, 18, c.accent, true);
        c.button(Friends, t("Friends   ›", "동료   ›"), 226, 55, 128, 34);
        for (int i = 0; i < 7; i++) {
            bool open = i <= s.unlocked();
            c.row(RegionID + i, region(i),
                  i == s.region ? t("Here", "현재 위치")
                  : open        ? t("Open", "이동 가능")
                                : to_string(km[i]) + " km  ·  Lv." + to_string(required[i]),
                  98 + i * 40, 36, open, 57, 227);
            Color fish[1120];
            companion(fish, companionID[i], swim.phase, -1);
            blit(im, fish, 40, 28, 35, 116 + i * 40, .88);
            if (selected == i) block(im, 14, 104 + i * 40, 4, 24, c.accent, 2);
        }
        const char *foodEn[] = {"Shrimp",        "Seaweed",  "Sardine",   "Krill",
                                "Glowing squid", "Red crab", "Star candy"};
        const char *foodKo[] = {"새우", "해초", "정어리", "크릴", "빛나는 오징어", "붉은 게", "별사탕"};
        Image food;
        meal(food, selected);
        blit(im, food.pixels.data(), 36, 36, 43, 418, 1.15);
        c.text(t(foodEn[selected], foodKo[selected]), 67, 398, 136, 42, 14, c.ink, true);
        bool allowed = selected <= s.unlocked() && selected != s.region;
        c.button(allowed ? Confirm : 0,
                 selected == s.region ? t("You’re here", "현재 위치")
                 : allowed            ? t("Travel", "이동")
                                      : t("Locked", "잠김"),
                 207, 396, 147, 42, allowed);
        break;
    }
    case Page::Friends: {
        for (int i = 0; i < 7; i++) {
            bool open = s.friends() & (1 << i), enabled = open && !(s.dismissed & (1 << i));
            c.row(open ? FriendID + i : 0, buddy(i),
                  open ? on(enabled)
                       : to_string(i ? km[i] : 1) + " km  ·  Lv." + to_string(required[i]),
                  61 + 47 * i, 41, enabled, 68, 201);
            Color fish[1120];
            companion(fish, companionID[i], swim.phase, -1);
            blit(im, fish, 40, 28, 40, 82 + i * 47, 1.12);
        }
        c.button(s.friends() ? AllFriends : 0,
                 s.friends() & ~s.dismissed ? t("Swim alone", "혼자 헤엄치기")
                                            : t("Invite everyone", "모두 초대"),
                 14, 405, 340, 46, true);
        break;
    }
    case Page::Shop: {
        const char *labels[] = {"Santa hat", "Sailor cap", "Coral beanie", "Crown",
                                "Straw hat", "Lagoon",     "Sunset",       "Aurora",
                                "Honey",     "Midnight",   "XP snack"};
        const char *names[] = {"산타 모자", "선원 모자", "산호 비니", "왕관", "밀짚모자",   "라군",
                               "노을",      "오로라",    "꿀빛",      "한밤", "경험치 간식"};
        int preview =
            pending >= 0 ? pending : (hover >= ShopID && hover < ShopID + 10 ? hover - ShopID : -1);
        c.figure(s, s.kind, 99, 111, 1.4, swim.phase, preview);
        c.text(coins, 182, 76, 153, 32, 17, c.accent, true, 2);
        c.text(t("1 per 1K tokens", "1천 토큰마다 1개"), 167, 110, 168, 23, 13, c.hint, false, 2);
        if (pending >= 0) {
            bool snack = pending == 10;
            int cost = snack ? 4 : price[pending];
            bool ok = s.pearls() >= unsigned(cost) && (!snack || (s.today.snacks < 3 && level < 100));
            c.text(t(labels[pending], names[pending]), 14, 203, 340, 46, 21, c.ink, true, 1);
            c.foot(to_string(cost) + t(" pearls", " 진주") + (snack ? "   ·   +15 XP" : ""), 255);
            c.button(Cancel, t("Cancel", "취소"), 14, 349, 142, 46);
            c.button(ok ? Confirm : 0,
                     ok ? (snack ? t("Feed", "먹이 주기") : t("Buy & wear", "구매 후 착용"))
                        : t("Unavailable", "구매 불가"),
                     165, 349, 189, 46, ok);
        } else {
            for (int i = 0; i < 10; i++) {
                bool use = i < 5 ? a.hat == i + 1 : a.dye == i - 4;
                string note = use ? "  ✓" : s.owned & (1 << i) ? "" : "   ·  " + to_string(price[i]);
                c.button(ShopID + i, t(labels[i], names[i]) + note, i < 5 ? 14 : 188, 170 + i % 5 * 44,
                         166, 38, use, 13);
            }
            c.button(Snack, t("XP snack   ·   4 pearls", "경험치 간식   ·   진주 4개"), 14, 405, 340,
                     45);
        }
        break;
    }
    case Page::Update: {
        c.figure(s, s.kind, 184, 116, 1.68, swim.phase);
        c.text("Drift 0.3.3", 12, 171, 344, 40, 24, c.ink, true, 1);
        string status =
            request.valid() ? t("Checking…", "확인 중…")
            : latest == "error" ? t("Couldn’t check for updates.", "업데이트를 확인할 수 없습니다.")
            : update            ? latest + t(" available", " 출시")
            : checked ? t("No newer build for this platform.", "이 환경에 맞는 새 버전이 없습니다.")
                      : t("Updates from GitHub Releases", "GitHub Releases에서 업데이트");
        c.foot(status, 215);
        c.row(Automatic, t("Check automatically", "자동 확인"), on(s.automatic), 269, 46, s.automatic,
              26, 234);
        c.button(request.valid() ? 0 : Check, t("Check now", "지금 확인"), 14, 328, 340, 43);
        c.button(Release, t("View on GitHub", "GitHub에서 보기"), 14, 383, 340, 43, true);
        c.foot(t("Install new versions manually.", "새 버전은 직접 설치해 주세요."));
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
        int offset = s.shifts.count(l.key) ? s.shifts.at(l.key) : 0;
        c.button(PreviousEdge, "‹", 14, 63, 54, 40, false, 23);
        c.button(NextEdge, "›", 300, 63, 54, 40, false, 23);
        c.text(t("Displays  ", "화면  ") + to_string(l.from + 1) + "  ↔  " + to_string(l.to + 1), 74,
               62, 220, 42, 17, c.ink, true, 1);
        auto a = swim.screens[l.from], b = swim.screens[l.to];
        double left = std::min(a.x, b.x), top = std::min(a.y, b.y);
        double w = std::max(a.x + a.w, b.x + b.w) - left, h = std::max(a.y + a.h, b.y + b.h) - top;
        double f = std::min(306. / w, 142. / h);
        auto X = [&](double x) { return 184 + int((x - left - w * .5) * f); };
        auto Y = [&](double y) { return 198 + int((y - top - h * .5) * f); };
        for (int i : {l.from, l.to}) {
            auto r = swim.screens[i];
            int ww = int(r.w * f), hh = int(r.h * f);
            block(im, X(r.x), Y(r.y), ww - 2, hh - 2, 0x265476, 5);
            c.text(to_string(i + 1), X(r.x), Y(r.y), ww, hh, 18, white, true, 1);
        }
        int x = X(l.middle.x + (l.vertical ? offset : 0)),
            y = Y(l.middle.y + (l.vertical ? 0 : offset));
        block(im, x - (l.vertical ? 2 : 24), y - (l.vertical ? 24 : 2), l.vertical ? 4 : 48,
              l.vertical ? 48 : 4, gold, 2);
        c.text((l.vertical ? t("Horizontal", "좌우") : t("Height", "높이")) + "    " +
                   to_string(offset) + " px",
               14, 289, 340, 39, 16, c.ink, true, 1);
        c.button(AlignLess, l.vertical ? "← 10" : "↑ 10", 14, 341, 105, 45);
        c.button(AlignReset, t("Reset", "초기화"), 130, 341, 108, 45);
        c.button(AlignMore, l.vertical ? "10 →" : "10 ↓", 249, 341, 105, 45);
        c.foot(to_string(edge + 1) + " / " + to_string(swim.links.size()) +
                   t("   ·   Saved for this edge", "   ·   이 경계에만 저장돼요."),
               410);
        break;
    }
    }
    if (msgTime > 0 || readOnly || writeFailed) {
        block(im, 7, 0, 354, 30, 0xffdf99, 7);
        c.text(readOnly      ? t("Unreadable settings. Changes won’t be saved.",
                                 "설정 파일을 읽을 수 없어 저장하지 않습니다.")
               : writeFailed ? t("Could not save your changes.", "저장하지 못했습니다.")
                             : message,
               10, 0, 348, 30, 12, 0x272103, true, 1);
    }
}
} // namespace drift
