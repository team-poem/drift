#include "internal.hpp"
#include <cstdio>

namespace drift {
using std::string;
using std::to_string;
static std::int64_t readingTime(const LimitReport &report) {
    // Sync timestamps are deliberately kept out of the tool activity ranking.
    return report.synced ? report.synced : report.recorded;
}
static string glanceClock(std::time_t stamp) {
    std::tm local{};
#ifdef _WIN32
    if (localtime_s(&local, &stamp)) return {};
#else
    if (!localtime_r(&stamp, &local)) return {};
#endif
    char time[6]{};
    std::strftime(time, sizeof time, "%H:%M", &local);
    return time;
}
string App::Impl::quotaNotice(int source) const {
    if (sync.busy(source)) return t("Checking…", "확인 중");
    switch (sync.issue(source)) {
    case QuotaIssue::MissingCLI: return t("CLI not found", "CLI 없음");
    case QuotaIssue::MissingKey: return t("API key missing", "API 키 없음");
    case QuotaIssue::SignIn: return t("Sign in again", "다시 로그인");
    case QuotaIssue::Denied: return t("Access denied", "접근 권한 없음");
    case QuotaIssue::Throttled: return t("Too many requests", "요청 횟수 초과");
    case QuotaIssue::Timeout: return t("Timed out", "응답 시간 초과");
    case QuotaIssue::Network: return t("Connection failed", "연결 실패");
    case QuotaIssue::Workspace: return t("Choose workspace", "워크스페이스 선택");
    case QuotaIssue::Unreported: return t("No limit reported", "한도 정보 없음");
    case QuotaIssue::None: break;
    }
    if (sync.recorded(source)) return t("Expired · refresh", "만료됨 · 새로고침");
    if (source == CodexCLI) return t("Check CLI login", "CLI 로그인 확인");
    if (source == 2) return t("Check API key", "API 키 확인");
    return t("Check login or plan", "로그인·요금제 확인");
}
string App::Impl::periodLabel(int m) const {
    if (m < 0) {
        switch (m) {
        case -2:
            return t("Chat", "채팅");
        case -3:
            return t("Code", "자동완성");
        case -4:
            return t("Premium", "프리미엄");
        case -5:
            return t("Monthly", "월간");
        default:
            return t("Plan", "플랜");
        }
    }
    return m % 60     ? to_string(m) + t("m", "분")
           : m % 1440 ? to_string(m / 60) + t("h", "시간")
                      : to_string(m / 1440) + t("d", "일");
}
string App::Impl::shortTool(int i) const {
    return i == 4 ? tool(i) : brands[i];
}
std::vector<int> App::Impl::ranked(const Limits &limits) const {
    std::vector<int> list;
    if (!s.monitoring()) return list;
    for (int i = 0; i < brandCount; i++)
        if (limits[i].windows[0].minutes) list.push_back(i);
    auto rank = [&](int i) {
        return std::make_tuple(
            std::find(s.pins.begin(), s.pins.end(), i),
            -(i < 7 && pulse.lastUse[i] ? pulse.lastUse[i] : double(limits[i].recorded)), shortTool(i));
    };
    std::sort(list.begin(), list.end(), [&](int a, int b) { return rank(a) < rank(b); });
    // Let recency choose the visible pair, but don't swap their places on each response.
    if (s.pins.empty() && list.size() >= 2 && list[0] > list[1])
        std::swap(list[0], list[1]);
    return list;
}
string App::Impl::summary(const Limits &limits) const {
    auto list = ranked(limits);
    string result;
    for (int i : list) {
        if (!result.empty()) result += "  ";
        result += (i == 1 && limits[i].shared ? "ChatGPT/Codex" : shortTool(i)) + " " +
                  to_string(limits[i].windows[0].left) + "%";
        if (i != list.front()) break;
    }
    if (list.size() > 2) result += "  +" + to_string(list.size() - 2);
    return result;
}
void App::Impl::sampleGlance() {
    const auto now = std::time(nullptr);
    const auto data = s.monitoring() && s.counter == 5 ? limits() : Limits{};
    for (int i = 0; i < brandCount; ++i) {
        int n = 0;
        for (auto w : data[i].windows) {
            if (!w.minutes) continue;
            driftObserveWindow(&trends[i], n++, w.minutes, w.reset, w.left, readingTime(data[i]), now);
        }
        driftTrimWindows(&trends[i], n);
    }
    const int git = host.testMode() ? 0 : gitActivity.poll(s.gitFolder);
    if (git) {
        gitUntil = now + 8;
        gitEvent = git;
    } else if (now >= gitUntil || gitUntil > now + 8 || s.gitFolder.empty()) {
        gitEvent = 0;
    }

    int best = 0, edge = 0;
    bool working = false;
    for (unsigned i = 0; i < signals.size(); ++i) {
        double previousReply = activityDetails[i].completed;
        activityDetails[i] = s.monitoring() && s.counter && (s.sources & (1u << i))
                                 ? usage.activitySummary(i) : DriftActivitySummary{};
        working |= driftHasWork(activityDetails[i]);
        int state = activityDetails[i].state;
        if (driftSignalPriority(state) > driftSignalPriority(best)) best = state;
        int signal = driftNewSignal(activityDetails[i], signals[i], previousReply);
        if (driftSignalPriority(signal) > driftSignalPriority(edge)) edge = signal;
        signals[i] = state;
    }
    bool alert = best == DriftApproval || best == DriftInterrupted;
    int mark = gitEvent && !alert ? gitEvent + 5 : best;
    if (mark != swim.barSignal) {
        swim.barSignal = mark;
        swim.makeIcon(s);
    }
    if (hide || suspended) {
        swim.reaction = {};
        return;
    }
    int event = alert ? (edge == DriftApproval ? 8 : 0)
                      : git ? git
                      : edge == DriftWorking ? 6
                      : edge == DriftCompleted ? 7 : 0;
    bool quiet = timer <= 0 && swim.idle && !swim.typing && !swim.pressed &&
                 !swim.reduced && swim.alignEdge < 0 && swim.party.idle >= 3 && !swim.resting() &&
                 !swim.game && !swim.trick && swim.move < 0 && swim.foodTime < 0 && swim.sleeping <= 0;
    driftSampleWork(&swim.reaction, working, swim.age);
    driftReact(&swim.reaction, event, swim.age, quiet);
}
string App::Impl::glanceTip(const Limits &data) const {
    string result;
    auto add = [&](const string &line) {
        if (line.empty()) return false;
#ifdef _WIN32
        // NOTIFYICONDATAW::szTip holds 127 UTF-16 units and a terminator. Keep lines intact.
        auto units = [](const string &text) {
            int count = 0;
            for (unsigned char c : text)
                if ((c & 0xc0) != 0x80) count += c >= 0xf0 ? 2 : 1;
            return count;
        };
        if (units(result) + !result.empty() + units(line) > 127) return false;
#endif
        if (!result.empty()) result += "\n";
        result += line;
        return true;
    };
    auto duration = [&](std::int64_t seconds) {
        auto minutes = (seconds + 59) / 60;
        if (minutes < 60) return to_string(minutes) + t("m", "분");
        if (minutes >= 1440)
            return to_string(minutes / 1440) + t("d ", "일 ") + to_string(minutes % 1440 / 60) +
                   t("h", "시간");
        return to_string(minutes / 60) + t("h", "시간") +
               (minutes % 60 ? " " + to_string(minutes % 60) + t("m", "분") : "");
    };
    auto reading = [](double value) { return to_string(int(std::round(value * 100))) + "%"; };
    string header = "Drift  CPU " + reading(stats.cpu) + "  RAM " + reading(stats.memory);
    if (timer > 0) header += "  " + duration(std::int64_t(std::ceil(timer)));
    if (!latest.empty() && latest != "error") header += "  ↑ " + latest;
    add(header);
    const auto now = std::time(nullptr);
    auto list = s.counter == 5 ? ranked(data) : std::vector<int>{};
    string level = s.grow && s.barLevel ? "Lv. " + to_string(s.active().level()) : "";
    if (!list.empty()) add((level.empty() ? "" : level + "  ") + summary(data));
    else add(level);

    std::vector<int> active;
    for (int i = 0; i < int(signals.size()); ++i)
        if (signalFor(i)) active.push_back(i);
    std::stable_sort(active.begin(), active.end(), [&](int a, int b) {
        return driftSignalPriority(signals[a]) > driftSignalPriority(signals[b]);
    });
    auto show = [&](int i) {
        const char *en[] = {"", "recent activity", "working", "needs approval", "reply complete",
                            "interrupted"};
        const char *ko[] = {"", "최근 활동", "작업 중", "승인 대기", "응답 완료", "작업 중단"};
        int state = signals[i];
        auto d = activityDetails[i];
        string line = shortTool(i) + " " + t(en[state], ko[state]);
        int count = state == DriftApproval ? d.approvals : state == DriftWorking ? d.working : 0;
        if (count > 1) line += " ×" + to_string(count);
        if (d.approvals && d.working && add(line + " · " + t("working", "작업 중") + " ×" + to_string(d.working)))
            return;
        add(line);
    };
    for (int i : active)
        if (signals[i] == DriftApproval || signals[i] == DriftInterrupted) show(i);

    // A healthy short window can hide a nearly exhausted weekly limit. Give
    // warnings first choice of space on hosts with a short tooltip.
    enum class Priority { Risk, Stale, Normal };
    auto showWindows = [&](Priority priority) {
        for (int k = 0; k < std::min(2, int(list.size())); ++k) {
            int i = list[k];
            auto stamp = readingTime(data[i]);
            bool stale = driftQuotaStale(stamp, now);
            for (const auto &w : data[i].windows) {
                if (!w.minutes || w.reset <= now) continue;
                auto eta = driftWindowForecast(&trends[i], w.minutes, w.reset, w.left, now);
                bool primary = &w == &data[i].windows[0];
                auto rank = w.left <= 10 || eta ? Priority::Risk
                            : primary && stale  ? Priority::Stale
                                                : Priority::Normal;
                if (rank != priority) continue;
                string label = shortTool(i);
                if (!primary) label += " " + periodLabel(w.minutes) + " " + to_string(w.left) + "%";
                string reset = t(" resets in ", " 초기화까지 ") + duration(w.reset - now);
                string estimate = eta ? t(" · empty in ~", " · 소진까지 약 ") + duration(eta) : "";
                string updated;
                if (stamp && (primary || stale))
                    updated = (stale ? t(" · stale ", " · 오래된 정보 ") : t(" · updated ", " · 갱신 "))
                              + glanceClock(stamp);
                if (add(label + reset + estimate + updated)) continue;
                if (stale && add(label + updated)) continue;
                if (eta && add(label + estimate)) continue;
                if (!eta && !stale && add(label + reset)) continue;
                if (priority == Priority::Risk && !primary) add(label);
            }
        }
    };
    showWindows(Priority::Risk);
    for (int i : active)
        if (signals[i] != DriftApproval && signals[i] != DriftInterrupted) show(i);
    showWindows(Priority::Stale);
    if (s.monitoring() && s.counter) {
        for (unsigned i = 0; i < activityDetails.size(); ++i) {
            auto stamp = activityDetails[i].completed;
            if (stamp && (s.sources & (1u << i)))
                add(shortTool(i) + t(" last reply ", " 마지막 응답 ") + glanceClock(std::time_t(stamp)));
        }
    }
    if (gitEvent && now < gitUntil) {
        const char *en[] = {"", "Git commit", "Git push", "PR merged", "Build passed", "Build failed"};
        const char *ko[] = {"", "Git 커밋", "Git 푸시", "PR 병합", "빌드 성공", "빌드 실패"};
        add(t(en[gitEvent], ko[gitEvent]));
    }
    showWindows(Priority::Normal);
    if (s.monitoring() && s.counter) {
        if (sync.ok(2)) add("DeepSeek " + sync.balance());
        auto count = compactTokens(total(displayCounts().fresh));
        if (s.grow) {
            string line = t("Today ", "오늘 ") + count + t(" tokens", " 토큰");
            auto previous = s.recent.find(s.today.date - 1);
            if (previous != s.recent.end())
                line += t(" · Yesterday ", " · 어제 ") + compactTokens(previous->second.fresh());
            add(line);
        } else {
            add(t("Session ", "이번 세션 ") + count + t(" tokens", " 토큰"));
        }
    }
    if (s.grow) add(memorySummary(s.active()));
    return result;
}
string App::Impl::tool(int i) const {
    const char *labels[] = {"Claude Code", "Codex",    "Gemini CLI", "Cursor",
                            "Other",       "OpenCode", "Copilot"};
    return i == 4 ? t("Other", "기타") : labels[i];
}
string App::Impl::moveName(int number) const {
    switch (number) {
    case 1:
        return t("Bubble ring", "거품 고리");
    case 2:
        return t("Tail slap", "꼬리치기");
    case 3:
        return t("Belly roll", "배 보이며 돌기");
    case 4:
        return t("Orbit pointer", "포인터 주위 돌기");
    case 5:
        return s.kind ? t("Signature encore", "특기 한 번 더") : t("Twisting breach", "회전 브리칭");
    case 6:
        return t("Fish parade", "물고기 행진");
    case 7:
        return s.kind < 4 ? t("Whale song", "고래 노래") : t("Bubble trail", "거품 꼬리");
    case 8:
        return s.kind < 4 ? t("Calf duet", "새끼 고래와 듀엣") : t("Pup duet", "새끼 상어와 듀엣");
    default:
        return {};
    }
}
string App::Impl::metric() const {
    if (swim.game)
        return (swim.game == 7   ? "◎ "
                : swim.game == 6 ? t("Catch ", "먹이 ")
                                 : "♥ ") +
               to_string(swim.score) + "   " + to_string(int(std::ceil(swim.remaining))) + "s";
    if (swim.result > 0 && timer <= 0)
        return swim.resultRing   ? "◎ " + to_string(s.lastSlalom)
               : swim.resultHunt ? t("Catch ", "먹이 ") + to_string(s.lastHunt)
                                 : "♥ " + to_string(s.lastHearts);
    if (timer > 0) {
        char buf[24];
        int n = int(std::ceil(timer));
        std::snprintf(buf, sizeof(buf), "%d:%02d", n / 60, n % 60);
        return buf;
    }
    if (finished > 0) return t("✓ Focus", "✓ 집중 완료");
    switch (s.reading) {
    case 6:
        return "CPU " + to_string(int(std::round(stats.cpu * 100))) + "%";
    case 1:
        return "CPU " + to_string(int(std::round(stats.cpu * 100))) + "%";
    case 2:
        return "RAM " + to_string(int(std::round(stats.memory * 100))) + "%";
    case 3:
        return "↓ " + rate(stats.down);
    case 4:
        return "↑ " + rate(stats.up);
    case 5:
        return "↓ " + rate(stats.down) + "  ↑ " + rate(stats.up);
    default:
        return {};
    }
}
string App::Impl::live() const {
    if (!s.monitoring() || !s.counter || !s.sources || swim.game) return {};
    if (s.counter == 1) {
        if (s.barLevel && swim.showXP > 0 && swim.extra && swim.earned > 0)
            return "+" + to_string(swim.earned) + t(" bonus XP", " 보너스 XP");
        if (!pulse.history.empty()) {
            auto &last = pulse.history.back();
            auto age = pulse.now - last.time;
            auto &counts = last.delta.fresh;
            if (age < 3 && total(counts)) {
                if (s.barLevel && last.xp && age >= 2) return "+" + to_string(last.xp) + " XP";
                auto largest = std::max_element(counts.begin(), counts.end());
                string label = *largest == total(counts) ? tool(int(largest - counts.begin())) : "AI";
                return label + " +" + compactTokens(total(counts));
            }
        }
    }
    if (s.counter == 2) return compactTokens(total(pulse.minute.fresh)) + t(" /min", " /분");
    auto value = s.counter == 3 ? total(pulse.session.fresh) : total(displayCounts().fresh);
    return compactTokens(value) + t(" tok", " 토큰");
}
string App::Impl::dropStatus() const {
    if (!s.sources || !s.drop) return t("Off", "끔");
    if (hide || swim.reduced) return t("Paused", "일시 정지");
    if (swim.bonus && swim.foodTime >= 0) return t("Chasing", "먹이 추적 중");
    if (swim.autoQueued) {
        if (timer > 0) return t("After focus", "집중이 끝나면");
        if (swim.rest > 0) return to_string(int(std::ceil(swim.rest))) + t(" s cooldown", "초 대기");
        return t("Waiting for idle", "잠시 대기 중");
    }
    auto n = dropInterval[s.drop];
    return compactTokens(n - s.today.fresh() % n) + t(" tokens", " 토큰");
}
int App::corner() const {
    return suspended() ? 4 : p->s.corner;
}
void App::anchor(int x, int y) {
    p->anchor = Point{double(x), double(y)};
}
const Panel &App::readings() {
    auto &bar = p->strip;
    bar.texts.clear();
    p->anchor.reset();
    auto &s = p->s;
    int left = 31;
    auto add = [&](const string &str, Color accent) {
        if (str.empty()) return;
        int width = p->host.readingWidth(str, s.ko);
        bar.texts.push_back({{left, 0, width + 6, 26}, str, accent, 13, true, 1});
        left += width + 12;
    };
    auto limits = p->limits();
    auto list = p->ranked(limits);
    std::vector<std::array<int, 4>> icons;
    bool compact = s.counter == 5;
    if (!compact && s.barLevel && s.grow) add("Lv." + to_string(s.active().level()), 0x87efdf);
    if (compact && !p->swim.game && p->swim.result <= 0 && p->timer <= 0 && p->finished <= 0 &&
        (!list.empty() || s.reading == 6)) {
        std::vector<string> metrics;
        if (s.reading == 6 || s.reading == 2)
            metrics.push_back("RAM " + to_string(int(std::round(p->stats.memory * 100))) + "%");
        if (s.reading == 6 || s.reading == 1)
            metrics.push_back("CPU " + to_string(int(std::round(p->stats.cpu * 100))) + "%");
        if (s.reading >= 3 && s.reading <= 5) metrics.push_back(p->metric());
        int width = list.empty() ? 64 : 124;
        if (s.reading >= 3 && s.reading <= 5)
            width = std::max(width, p->host.readingWidth(metrics.front(), s.ko));
        int count = std::min(2, int(list.size()));
        for (int k = 0; k < count; k++) {
            int x = left + (width / count) * k + (width / count - 58) / 2;
            int y = metrics.empty() ? 6 : 0, pct = limits[list[k]].windows[0].left;
            auto id = list[k];
            auto &windows = limits[id].windows;
            auto now = std::time(nullptr);
            bool low = std::any_of(windows.begin(), windows.end(), [&](auto w) {
                return w.minutes && (w.left <= 10 || driftWindowForecast(&p->trends[id], w.minutes,
                                                                         w.reset, w.left, now) > 0);
            });
            int state = p->signalFor(id);
            icons.push_back({p->logo(id, limits), x, y, state ? state : low ? 11 : 0});
            bar.texts.push_back({{x + 15, y, 36, 14},
                                 to_string(pct) + "%",
                                 low ? 0xffce77u : 0x87efdfu,
                                 11,
                                 true,
                                 1});
        }
        int cols = list.empty() ? 1 : int(metrics.size());
        for (int k = 0; k < int(metrics.size()); k++)
            bar.texts.push_back(
                {{left + (k % cols) * width / cols, list.empty() ? k * 13 : 13, width / cols, 13},
                 metrics[k],
                 0xf4f9ff,
                 10,
                 true,
                 1});
        left += width + 4;
    } else {
        add(p->metric(), 0xf4f9ff);
        if (!compact) add(p->live(), 0xf8dc99);
    }
    if (!p->latest.empty() && p->latest != "error") add("↑", 0x87efdf);
    auto &img = bar.background;
    if (bar.texts.empty() || corner() == 4) {
        img.clear(0, 0);
    } else {
        img.clear(left + 2, 26);
        block(img, 0, 0, img.w, img.h, 0x10273e, 9);
        for (auto [logo, x, y, state] : icons) {
            drawLogo(img, logo, x, y, 0xf4f9ff);
            if (!state) continue;
            Color ink = state == DriftApproval || state == DriftInterrupted || state == 11 ? 0xffce77 : 0x87efdf;
            for (int row = 0; row < 7; ++row)
                for (int col = 0; col < 5; ++col)
                    if (driftGlyph(state, row) & (16 >> col))
                        block(img, x + 52 + col, y + 3 + row, 1, 1, ink);
        }
        auto &fish = icon();
        if (fish.w) blit(img, fish.pixels.data(), fish.w, fish.h, 17, 13, .85);
    }
    return bar;
}

void App::Impl::exportCard() {
    Panel card;
    const auto &a = s.active();
    auto &bg = card.background;
    bg.clear(960, 1000);
    ocean(bg, bg.h, a.route);
    auto text = [&](string value, int x, int y, int w, int font, Color ink, int align = 0) {
        card.texts.push_back({{x, y, w, font + 18}, std::move(value), ink, font, true, align});
    };
    auto draw = [&](const Profile &member, int x, int y, double scale, bool primary) {
        Color image[112 * 60];
        uint8_t mask[112 * 60];
        Pose pose{};
        pose.power = 1;
        pose.fin = .2;
        swimmer(image, mask, &pose, .6, member.species, 0, member.stage(), member.route, member.dye,
                member.hat, -1, member.seed, primary && s.showMix ? s.accent() : 0, s.skin,
                member.markingProgress().count);
        blit(bg, image, 112, 60, x, y, scale);
    };
    char serial[24];
    std::snprintf(serial, sizeof(serial), "#DW-%08X", unsigned(a.seed));
    text("Drift", 54, 38, 220, 42, 0xffffff);
    text(serial, 562, 51, 342, 24, 0xbde9ef, 2);
    int y = (s.friends() & ~s.dismissed) ? 245 : 286;
    auto width = growthWidths[a.stage()] * 4.6;
    draw(a, s.partner < 0 ? 480 : 325, y, std::min(s.partner < 0 ? 620. : 500., width) / 112, true);
    if (s.partner >= 0) {
        auto &other = s.pod[s.partner];
        draw(other, 730, y - 10, std::min(288., growthWidths[other.stage()] * 3.1) / 112, false);
    }
    int mask = s.friends() & ~s.dismissed;
    int count = 0;
    for (int i = 0; i < 7; ++i)
        if (mask & (1 << i)) ++count;
    int x = 480 - (count - 1) * 60;
    for (int i = 0; i < 7; ++i) {
        if (!(mask & (1 << i))) continue;
        Color pixels[40 * 28];
        companion(pixels, companionID[i], .41 * i, -1);
        blit(bg, pixels, 40, 28, x, 415 + int(8 * std::sin(i * 3.7)), 2.3);
        x += 120;
    }
    auto center = [&](string value, int y, int font, Color ink = 0xffffff) {
        text(value, 30, y, 900, font, ink, 1);
    };
    center(a.name, 476, a.name.size() > 28 ? 40 : 58);
    center("Lv. " + to_string(a.level()) + "   ·   " + stageLabel(a.stage()) + "   ·   " +
               themeLabel(a.route) + " " + species(a.species),
           567, 31, 0x87f2df);
    block(bg, 56, 660, 848, 2, 0x5793a9);
    if (s.showTotals) {
        char distance[64];
        std::snprintf(distance, sizeof(distance), "%.1f km", a.totalTokens / 1000.);
        center(daysTogether(a) + "    ·    " + distance, 697, 34);
        center(compactTokens(a.totalTokens) + t(" tokens", " 토큰"), 776, 29);
    } else {
        center(daysTogether(a) + t("    ·    Bond ", "    ·    친밀도 ") + to_string(a.bond) + "%", 705,
               36);
    }
    if (s.showMix) {
        auto counts = s.mix();
        auto sum = total(counts);
        int used = 0;
        string line;
        for (size_t i = 0; i < counts.size(); ++i) {
            if (!counts[i]) continue;
            if (!line.empty()) line += "   ·   ";
            line += tool(int(i)) + " " + to_string(int(std::round(100. * counts[i] / sum))) + "%";
            if (++used == 3) {
                center(line, 836, 23);
                line.clear();
            }
        }
        if (!line.empty()) center(line, used > 3 ? 878 : 836, 23);
        std::uint64_t before = 0;
        if (sum)
            for (size_t i = 0; i < counts.size(); ++i) {
                int start = int(830.0 * before / sum);
                before += counts[i];
                block(bg, 65 + start, 944, int(830.0 * before / sum) - start, 10, mixColors[i]);
            }
    }
    auto result = host.savePNG(card, s.ko);
    if (result)
        messageFor(result > 0 ? t("Card saved.", "카드를 저장했습니다.")
                              : t("Couldn’t save the card.", "카드를 저장하지 못했습니다."));
}
} // namespace drift

namespace drift {
Limits App::Impl::limits() const {
    auto data = usage.limits();
    if (s.monitoring()) sync.merge(data);
    data[1].shared = !data[7].windows[0].minutes && (data[1].shared || s.sharedIcon);
    return data;
}
} // namespace drift
