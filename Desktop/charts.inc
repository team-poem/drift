case Page::Sources: {
    if (syncMenu) {
        const char *names[] = {"Copilot · gh", "Grok CLI", "DeepSeek · API",
                               "Cursor",       "Gemini",   "Qwen Cloud"};
        c.foot(t("Refreshes every 5 minutes while growing", "성장 중에는 5분마다 확인해요"), 54);
        for (int i = 0; i < 6; i++) {
            bool active = (s.syncMask | sync.pending) & (1 << i);
            string detail = !active && (sync.failed & (1 << i)) ? t("Retry sign-in", "로그인 재시도")
                            : !active      ? (i >= 3 ? t("Sign in", "로그인") : t("Off", "꺼짐"))
                            : !s.grow      ? t("Paused", "일시 중지")
                            : sync.busy(i) ? t("Checking…", "확인 중")
                            : sync.ok(i)   ? (i == 2 ? sync.balance() : t("Connected", "연결됨"))
                            : i == 2       ? t("Check API key", "API 키 확인")
                                           : t("Check login or plan", "로그인·요금제 확인");
            c.row(SyncID + i, names[i], detail, 85 + i * 41, 37, active, 26, 169);
        }
        c.row(SharedIcon, t("Codex icon", "Codex 아이콘"), s.sharedIcon ? "ChatGPT" : "Codex", 333, 37,
              s.sharedIcon);
        c.foot(
            t("Web sign-in requires WebView2 or WebKitGTK", "웹 로그인은 WebView2 또는 WebKitGTK 필요"),
            371);
        c.button(SyncNow, t("Refresh now", "지금 확인"), 14, 406, 340, 44, true);
        break;
    }
    c.foot(t("Select a tool to track new local usage.", "도구를 켜면 새로 기록되는 사용량을 읽어요."),
           54);
    int y = 81;
    for (int i : {0, 1, 2, 3, 5, 6, 4}) {
        bool active = s.sources & (1 << i);
        std::string status = t("Off", "꺼짐");
        switch (usage.status(i)) {
        case LinkState::Checking:
            status = t("Checking…", "확인 중");
            break;
        case LinkState::Missing:
            status = t("No local data", "로컬 기록 없음");
            break;
        case LinkState::Waiting:
            status = t("Waiting", "활동 대기");
            break;
        case LinkState::Connected:
            status = t("Connected", "연결됨");
            break;
        case LinkState::NoCounts:
            status = t("No counts", "수치 없음");
            break;
        case LinkState::Unreadable:
            status = t("Can't read", "읽기 불가");
            break;
        case LinkState::Bridge:
            status = t("Bridge active", "브리지 연결됨");
            break;
        default:
            break;
        }
        c.row(SourceID + i,
              i == 4   ? t("Other tools", "기타 도구")
              : i == 6 ? "Copilot · CLI / VS Code"
                       : tool(i),
              status, y, 35, active, 24, 204);
        y += 38;
    }
    c.button(Bridge, t("Local bridge   ›", "로컬 연동   ›"), 14, 354, 165, 39);
    c.button(SyncMenu, t("Auto limits   ›", "한도 연동   ›"), 188, 354, 166, 39);
    c.button(TokensPage, t("See AI usage   ›", "AI 사용량 보기   ›"), 14, 406, 340, 44, true);
    break;
}
case Page::Bridge: {
    sub(t("Cursor, OpenCode, Copilot and other tools", "Cursor, OpenCode, Copilot 및 기타 도구"), 56);
    c.foot(t("Enable Cursor or Other tools in AI tools.", "AI 도구에서 Cursor나 기타 도구를 켜세요."),
           88);
    c.foot(t("Turn off native OpenCode or Copilot first.",
             "OpenCode와 Copilot은 자동 감지를 먼저 끄세요."),
           114);
    block(im, 14, 163, 340, 110, c.cell, 9);
    c.text(t("Example command", "명령 예시"), 26, 170, 300, 26, 13, c.accent, true);
#ifdef _WIN32
    c.text("Drift.exe --record-usage opencode", 26, 201, 318, 26, 14, c.ink, true);
#else
    c.text("./drift --record-usage opencode", 26, 201, 318, 26, 14, c.ink, true);
#endif
    c.text("request-42 1200 200 300", 26, 229, 318, 26, 14, c.ink, true);
    c.foot(t("Enter both lines as one command.", "두 줄을 공백으로 이어 한 줄로 실행하세요."), 282);
    c.foot(t("The numbers are input, output and cached reads.",
             "숫자는 입력, 출력, 캐시에서 읽은 토큰 수예요."),
           310);
    c.foot(t("This adds 1,100 new tokens and 300 cached.", "새 토큰 1,100개와 캐시 300개가 추가돼요."),
           338);
    c.button(Sources, t("Choose tools   ›", "도구 선택   ›"), 14, 405, 340, 45, true);
    break;
}
case Page::Tokens: {
    string periods[] = {t("Today", "오늘"), t("Last 60s", "최근 60초"), t("Since launch", "실행 후")};
    for (int i = 0; i < 3; ++i)
        c.button(RangeID + i, periods[i], 14 + 86 * i, 56, 82, 35, !showLimits && i == range, 12);
    c.button(LimitTab, t("Limits", "한도"), 272, 56, 82, 35, showLimits, 13);
    if (showLimits) {
        auto data = this->limits();
        c.text(t("Tool / window", "도구 / 기간"), 18, 96, 134, 26, 12, c.hint, true);
        c.text(t("Available", "잔여율"), 154, 96, 86, 26, 12, c.hint, true, 2);
        c.text(t("Resets", "초기화"), 244, 96, 104, 26, 12, c.hint, true, 2);
        std::vector<std::pair<int, LimitWindow>> rows;
        for (int i : ranked(data))
            for (auto w : data[i].windows)
                if (w.minutes) rows.emplace_back(i, w);
        if (sync.ok(2)) rows.emplace_back(8, LimitWindow{});
        for (int i = 0; i < 7; i++)
            if ((s.sources & (1 << i)) && !data[i].windows[0].minutes)
                rows.emplace_back(i, LimitWindow{});
        int pages = std::max(1, (int(rows.size()) + 7) / 8);
        limitPage = (limitPage + pages) % pages;
        if (rows.empty())
            c.foot(t("Connect a tool to see its limits.", "도구를 연결하면 한도가 표시돼요."), 201);
        int y = 123;
        for (int k = 8 * limitPage; k < std::min(int(rows.size()), 8 * limitPage + 8); k++, y += 29) {
            auto [i, w] = rows[k];
            drawLogo(c.im, logo(i, data), 18, y + 7, c.ink);
            c.text((i == 1 && data[i].shared ? string("ChatGPT/Codex") : shortTool(i)) +
                       (w.minutes ? " " + periodLabel(w.minutes) : ""),
                   37, y, 123, 29, i == 1 && data[i].shared ? 10 : 12, c.ink, true);
            if (!w.minutes) {
                c.text(i == 8 ? sync.balance() : t("Not reported", "정보 없음"), 160, y, 188, 29, 13,
                       c.hint, false, 2);
                continue;
            }
            c.meter(162, y + 12, 33, w.left / 100., c.accent);
            c.text(to_string(w.left) + "%", 196, y, 44, 29, 13, c.accent, true, 2);
            std::time_t reset = w.reset;
            char when[24] = "—";
            if (auto local = std::localtime(&reset))
                std::strftime(when, sizeof when, "%m/%d %H:%M", local);
            c.text(when, 244, y, 104, 29, 13, c.hint, false, 2);
        }
        if (pages > 1) {
            c.button(LimitPrev, "‹", 14, 360, 80, 34);
            c.text(to_string(limitPage + 1) + " / " + to_string(pages), 100, 360, 168, 34, 13, c.ink,
                   true, 1);
            c.button(LimitNext, "›", 274, 360, 80, 34);
        }
    } else {
        auto &counts = range == 0 ? s.today.counts : range == 1 ? pulse.minute : pulse.session;
        auto sum = total(counts.fresh);
        c.text(t("New tokens", "새 토큰"), 18, 98, 130, 38, 15, c.ink, true);
        c.text(compactTokens(sum), 151, 98, 196, 38, 23, c.accent, true, 2);
        c.text(t("New", "신규"), 174, 132, 89, 24, 12, c.hint, true, 2);
        c.text(t("Cached", "캐시"), 264, 132, 84, 24, 12, c.hint, true, 2);
        for (int i = 0; i < 7; ++i) {
            int k = i < 4 ? i : i < 6 ? i + 1 : 4;
            int y = 156 + i * 34;
            block(im, 17, y + 12, 7, 7, mixColors[k], 3);
            c.text(tool(k), 30, y, 112, 31, 13, c.ink, true);
            c.meter(143, y + 13, 52, sum ? double(counts.fresh[k]) / sum : 0, mixColors[k]);
            c.text(compactTokens(counts.fresh[k]), 196, y, 67, 31, 13, c.ink, true, 2);
            c.text(compactTokens(counts.cached[k]), 264, y, 84, 31, 13, c.hint, false, 2);
        }
    }
    c.button(Sources, t("AI tools   ›", "도구 연결   ›"), 14, 406, 166, 46, !s.sources);
    c.button(TokenChart, t("Details   ›", "상세 보기   ›"), 188, 406, 166, 46, s.sources);
    break;
}
case Page::TokenChart: {
    auto bins = pulse.chart();
    double peak = std::max<std::uint64_t>(1, *std::max_element(bins.begin(), bins.end()));
    int inspect = hover - SampleID;
    bool tracking = inspect >= 0 && inspect < 60;
    c.text(tracking ? to_string(59 - inspect) + t(" seconds ago", "초 전")
                    : t("Last 60 seconds", "최근 60초"),
           18, 57, 166, 38, 15, c.ink, true);
    c.text(compactTokens(tracking ? bins[inspect] : total(pulse.minute.fresh)), 180, 57, 166, 38, 17,
           c.accent, true, 2);
    block(im, 14, 101, 340, 92, c.cell, 10);
    for (int i = 0; i < 60; ++i) {
        int x = 19 + i * 11 / 2, w = 19 + (i + 1) * 11 / 2 - x;
        view.buttons.push_back({{x, 101, w, 92}, SampleID + i});
        int height = bins[i] ? std::max(2, int(72 * bins[i] / peak)) : 1;
        if (i == inspect) block(im, x, 106, w - 1, 78, c.line);
        block(im, x, 183 - height, w - 1, height, i == inspect ? 0xe9a63e : c.accent);
    }
    c.row(0, t("Last hour", "최근 1시간"), compactTokens(pulse.hour), 204, 32);
    c.row(0, t("Next token XP", "다음 경험치까지"),
          s.today.untilXP() ? compactTokens(s.today.untilXP()) + t(" tokens", " 토큰")
                            : t("Daily cap", "오늘 한도 도달"),
          241, 32);
    c.row(0, t("Next catch", "먹이 보너스"), "+" + to_string(s.nextCatchXP()) + " XP", 278, 32);
    c.row(0, t("Next drop", "다음 먹이"), dropStatus(), 315, 32);
    c.row(Drop, t("Auto feed", "자동 먹이"),
          s.drop ? compactTokens(dropInterval[s.drop]) + t(" tokens", " 토큰") : on(false), 352, 36,
          true);
    c.button(Feed, t("Drop food", "먹이 주기"), 14, 402, 166, 44, true);
    c.button(XPDetails, t("XP details   ›", "경험치 상세   ›"), 188, 402, 166, 44);
    break;
}
case Page::Breakdown: {
    string names[] = {"CPU", t("Memory", "메모리"), t("Network", "네트워크")};
    for (int i = 0; i < 3; ++i)
        c.button(DetailID + i, names[i], 14 + 116 * i, 56, 108, 36, i == detail, 13);
    auto val = [&](Stats sample, bool up = false) {
        return detail == 0 ? sample.cpu : detail == 1 ? sample.memory : up ? sample.up : sample.down;
    };
    bool network = detail == 2;
    auto render = [&](double n) { return network ? rate(n) : percent(n); };
    double maxReading = 0, maxUp = 0, sum = 0, sumUp = 0;
    for (auto sample : history) {
        sum += val(sample);
        sumUp += sample.up;
        maxReading = std::max(maxReading, val(sample));
        maxUp = std::max(maxUp, sample.up);
    }
    double top = network ? std::max({1., maxUp, maxReading}) : 1;
    int inspect = hover - SampleID;
    bool tracking = inspect >= 0 && inspect < 60;
    auto value = tracking ? history[inspect] : stats;
    auto pair = [&](double n, double up) {
        return network ? "↓ " + rate(n) + "   ↑ " + rate(up) : render(n);
    };
    c.text(tracking ? to_string(59 - inspect) + t(" s ago", "초 전") : t("Now", "현재"), 18, 102, 84,
           38, 14, c.hint, true);
    c.text(pair(val(value), value.up), 103, 102, 244, 38, 16, c.ink, true, 2);
    block(im, 14, 145, 340, 100, c.cell, 10);
    for (int i = 0; i < 60; ++i) {
        int x = 19 + i * 11 / 2, w = 19 + (i + 1) * 11 / 2 - x;
        view.buttons.push_back({{x, 145, w, 100}, SampleID + i});
        auto sample = history[i];
        int height = int(82 * unit(val(sample) / top));
        if (inspect == i) block(im, x, 150, w - 1, 88, c.line);
        block(im, x, 236 - height, w - 1, height, c.accent);
        if (network) {
            int up = int(82 * unit(sample.up / top));
            block(im, x, 236 - up, 2, up, 0xe09b38);
        }
    }
    int n = std::max(1, network ? networkSamples : samples);
    c.row(0, t("Average", "평균"), pair(sum / n, sumUp / n), 255, 35, false, 26, 116);
    c.row(0, t("Peak", "최댓값"), pair(maxReading, maxUp), 296, 35, false, 26, 116);
    if (detail == 1) {
        auto gib = [](double amount) {
            char b[48];
            std::snprintf(b, sizeof(b), "%.2f GiB", amount);
            return string(b);
        };
        c.foot(t("In use   ", "사용 중   ") + gib(stats.totalGiB * stats.memory) + " / " +
                   gib(stats.totalGiB),
               338);
#ifdef _WIN32
        c.foot(t("System cache  ", "시스템 캐시  ") + gib(stats.cacheGiB), 365);
#else
        c.foot(t("Cache  ", "캐시  ") + gib(stats.cacheGiB) + t("     Swap  ", "     스왑  ") +
                   gib(stats.swapGiB),
               365);
#endif
    } else
        c.foot(network
                   ? t("Teal ↓ download   ·   Gold ↑ upload", "청록색 ↓ 다운로드   ·   금색 ↑ 업로드")
                   : t("All cores combined   ·   Last minute", "전체 코어 기준   ·   최근 1분"),
               352);
    c.button(Monitor, t("Open system monitor", "시스템 모니터 열기"), 14, 408, 340, 43);
    break;
}
