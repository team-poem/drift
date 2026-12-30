case Page::Profile: {
    Image sea;
    sea.clear(panelW, 124);
    ocean(sea, sea.h, s.grow ? s.region : 0);
    blit(im, sea.pixels.data(), sea.w, sea.h, panelW / 2, 116);
    c.text(s.grow   ? "Lv. " + to_string(level) + "    ·    " + stageLabel(a.stage())
           : a.born ? t("Growth paused", "성장 일시 정지")
                    : t("Meet your calf", "새끼 고래와 첫 만남"),
           18, 62, 177, 23, 12, mint, true);
    c.text(s.grow || a.born ? a.name : species(s.kind), 17, 84, 180, 34, 22, white, true);
    c.text(s.grow ? species(s.kind) + "   ·   " + themeLabel(a.route)
                  : t("Grow at your own pace", "천천히 키워 보세요"),
           18, 121, 178, 25, 12, 0xc5e5f2);
    if (s.grow)
        c.text(oceanName(a.seed, s.ko), 18, 145, 177, 22, 12, mint, true);
    auto preview = a;
    if (!s.grow && !a.born) preview.species = s.kind;
    if (s.grow) preview.form = s.displayStage();
    portrait(im, preview, 271, 111, s.grow ? std::min(1.54, s.width() / 82.) : 1.23);
    if (s.grow) {
        c.text(progress, 18, 180, 178, 28, 13, c.ink, true);
        c.text(t("Bond  ", "친밀도  ") + to_string(a.bond) + "%", 201, 180, 147, 28, 13, c.accent, true,
               2);
        c.meter(18, 210, 330, fraction, c.accent);
        c.button(Feed, t("Feed", "먹이 주기"), 14, 230, 107, 40, true);
        c.button(Leap, t("Jump", "점프"), 130, 230, 108, 40);
        c.button(EditProfile, t("Edit", "편집"), 247, 230, 107, 40);
        c.row(GrowthDetails, t("Growth", "성장"),
              a.pending() ? t("Evolve now   ›", "진화 가능   ›")
                          : (s.ko ? "오늘 +" + to_string(s.today.xp) + " XP   ›"
                                  : "+" + to_string(s.today.xp) + " XP today   ›"),
              284, 42, true);
        c.row(Shop, t("Shop", "상점"), (s.ko ? "진주 " + compact(s.pearls()) + "개" : coins) + "   ›",
              332, 42);
        c.row(Pod, t("Pod", "무리"), t("Manage   ›", "관리   ›"), 380, 42);
        c.foot(memorySummary(a), 430);
    } else {
        c.button(Feed, t("Feed", "먹이 주기"), 14, 194, 107, 40);
        c.button(Leap, t("Jump", "점프"), 130, 194, 108, 40);
        c.button(EditProfile, t("Edit", "편집"), 247, 194, 107, 40);
        c.foot(
            a.born
                ? t("Your pod, outfits and XP are saved.", "무리와 의상, XP를 그대로 보관하고 있어요.")
                : t("Play or finish a focus timer to earn XP.", "놀이나 집중 타이머로 XP를 얻어요."),
            253);
        c.foot(s.monitorPaused
                   ? t("AI tracking is on without growth.", "성장을 꺼도 AI 사용량은 집계해요.")
                   : a.born ? t("Resume to reconnect your AI tools.",
                                "성장을 재개하면 선택한 AI 도구를 다시 연결해요.")
                            : t("Connecting AI tools is optional.", "AI 도구는 원할 때 연결하세요."),
               278);
        c.button(Growth, a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"),
                 14, 327, 340, 46, true, 16);
        c.row(Evolution, t("Preview growth stages", "성장 단계 미리보기"), "›", 383, 44, false, 26,
              303);
    }
    break;
}
case Page::GrowthDetails: {
    c.text("Lv. " + to_string(level), 18, 58, 108, 35, 23, c.ink, true);
    c.text(progress, 124, 58, 224, 35, 16, c.accent, true, 2);
    c.meter(18, 100, 330, fraction, c.accent);
    int left = threshold(level + 1) - a.xp;
    c.text(level == 100 ? stageLabel(a.stage())
                        : (s.ko ? "레벨 " + to_string(level + 1) + "까지 " + to_string(left) + " XP"
                                : to_string(left) + " XP to level " + to_string(level + 1)),
           18, 113, 194, 26, 13, c.hint);
    c.text(t("Bond  ", "친밀도  ") + to_string(a.bond) + "%", 213, 113, 135, 26, 13, c.hint, false, 2);
    c.row(
        XPDetails, t("XP details", "경험치 상세"),
        (s.ko ? "오늘 +" + to_string(s.today.xp) + " XP" : "+" + to_string(s.today.xp) + " XP today") +
            "   ›",
        148, 42, true, 26, 146);
    sub(a.stage() == 5 ? markSummary(a) : t("Next goals", "다음 목표"), 204);
    int next = a.nextStage();
    c.row(Evolution, a.pending() ? t("Evolve", "진화하기") : t("Evolution", "진화"),
          stageLabel(next) + "   ·   Lv. " + to_string(milestones[next]) + "   ›", 233, 43, a.pending(),
          26, 131);
    int m = 0;
    while (m < 8 && moveLevels[m] <= level)
        ++m;
    c.row(Moves, m == 8 ? t("All moves learned", "모든 동작을 배웠어요") : moveName(m + 1),
          m == 8 ? "8 / 8   ›" : "Lv. " + to_string(moveLevels[m]) + "   ›", 283, 43, false, 26, 242);
    c.row(Achievements, t("Achievements", "업적"), t("View goals   ›", "목표 보기   ›"), 333, 43);
    c.button(Journey, t("Journey", "여정"), 14, 393, 166, 44);
    c.button(Play, t("Play", "놀이"), 188, 393, 166, 44);
    c.foot(memoryMilestones(a), 441);
    break;
}
case Page::XPDetails: {
    const auto &d = s.today;
    c.text(t("Today’s XP", "오늘 얻은 경험치"), 18, 58, 188, 32, 17, c.ink, true);
    c.text("+" + to_string(d.xp) + " XP", 204, 58, 144, 32, 19, c.accent, true, 2);
    auto xpRow = [&](int i, const string &label, const string &value, int xp) {
        int y = 99 + i * 37;
        c.text(label, 18, y, 122, 35, 13, c.ink, true);
        c.text(value, 141, y, 109, 35, 12, c.hint, false, 2);
        c.text("+" + to_string(xp) + " XP", 251, y, 97, 35, 13, xp ? c.accent : c.hint, true, 2);
        block(im, 18, y + 35, 330, 1, c.line);
    };
    xpRow(0, t("AI tools", "AI 도구"), compactTokens(d.fresh()) + t(" tokens", " 토큰"), d.tokenXP());
    xpRow(1, t("Auto catches", "자동 먹이"), to_string(d.catches) + t(" caught", "개"), d.catchXP());
    xpRow(2, t("Play", "놀이"), to_string(d.plays) + " / 3", d.playXP());
    xpRow(3, t("Focus sessions", "집중 타이머"), to_string(d.sessions) + " / 3", d.focusXP());
    xpRow(4, t("Fish Hunt", "먹이 사냥"), d.huntWon ? t("Done", "완료") : t("Catch 5", "한 판에 5개"),
          d.huntWon ? 15 : 0);
    xpRow(5, t("Shop & quests", "상점과 탐험"), to_string(d.snacks) + " / 3", d.shopXP());
    xpRow(6, t("Achievements", "업적"), to_string(d.badges), d.badges * 30);
    c.foot(t("Daily limits apply across your pod.", "하루 보상 한도는 무리 전체가 공유해요."), 363);
    c.button(XPGuide, t("How to earn XP", "경험치 얻는 법"), 14, 405, 166, 45);
    c.button(a.pending() ? Evolution : Sources,
             a.pending() ? t("Evolve", "진화하기") : t("AI tools", "AI 도구"), 188, 405, 166, 45, true);
    break;
}
case Page::XPGuide: {
    auto rule = [&](int row, const string &label, const string &detail) {
        int y = 57 + 48 * row;
        c.text(label, 18, y, 330, 22, 14, c.ink, true);
        c.text(detail, 18, y + 20, 330, 21, 12, c.hint);
    };
    rule(0, t("Play   ·   +15 XP", "놀이   ·   +15 XP"),
         t("Three times a day. Bond rises by 1% each time.", "하루 세 번까지 친밀도도 1%씩 올라요."));
    rule(1, t("Focus   ·   +40 XP", "집중   ·   +40 XP"),
         t("Finish up to three timers a day.", "집중 시간을 끝까지 채우면 하루 세 번까지 받아요."));
    rule(2, t("Fish Hunt   ·   +15 XP", "먹이 사냥   ·   +15 XP"),
         t("Catch 5 in 20s for +2% bond once a day.",
           "20초 안에 5개를 잡으면 하루 한 번 친밀도도 2% 올라요."));
    rule(3, t("AI tools   ·   +50 XP", "AI 도구   ·   +50 XP"),
         t("First new token each day. Cached reads excluded.",
           "캐시를 제외한 새 토큰이 들어오면 하루 한 번 받아요."));
    rule(4, t("Token bonus   ·   Up to 850 XP", "토큰 보너스   ·   최대 850 XP"),
         t("Round down √(today’s new tokens ÷ 4).",
           "오늘의 신규 토큰 수를 4로 나눈 뒤 제곱근의 소수점을 버려 계산해요."));
    rule(5, t("Automatic food   ·   +25 XP", "자동 먹이   ·   +25 XP"),
         t("After five catches, each extra catch earns 1 XP.",
           "하루 다섯 번까지 25 XP, 이후에는 1 XP씩 받아요."));
    rule(6, t("XP snacks   ·   +80 XP", "경험치 간식   ·   +80 XP"),
         t("Spend 30 pearls each, up to three per day.", "진주 30개로 하루 세 번까지 살 수 있어요."));
    rule(7, t("Achievements   ·   +30 XP", "업적   ·   +30 XP"),
         t("Once per achievement across the pod.", "무리 전체가 각 업적의 보상을 한 번씩 받아요."));
    c.foot(t("Daily limits reset at local midnight.", "매일 자정에 하루 보상 한도가 초기화돼요."), 439);
    break;
}
case Page::Evolution: {
    Profile look = a;
    look.form = previewStage;
    look.route = previewTheme;
    static const int water[] = {0, 4, 3, 1, 6, 2};
    Image sea;
    sea.clear(panelW, 124);
    ocean(sea, sea.h, water[previewTheme]);
    blit(im, sea.pixels.data(), sea.w, sea.h, panelW / 2, 116);
    c.text(t("Preview", "미리보기") + "   ·   Lv. " + to_string(milestones[previewStage]), 18, 65, 151,
           22, 12, mint, true);
    c.text(stageLabel(previewStage), 17, 89, 151, 34, 18, white, true);
    c.text(themeLabel(previewTheme) + "   ·   " + to_string(growthWidths[previewStage]) + " px", 18,
           126, 151, 23, 13, 0xc5e5f2);
    portrait(im, look, 260, 112, growthWidths[previewStage] / 97.);
    if (seaOpal(a.seed))
        c.text(t("Rare opal", "희귀 오팔빛"), 18, 149, 151, 20, 12, mint, true);
    sub(previewStage == 5 && a.stage() < 5
            ? t("3 markings after level 100", "레벨 100 달성 후 무늬 3종 수집")
            : t("Life stages", "성장 단계"),
        182);
    int x = 14;
    for (int i = 0; i < 6; ++i) {
        int width = i < 2 ? 48 : i < 5 ? 54 : 62;
        c.button(StageID + i, "Lv. " + to_string(milestones[i]), x, 209, width, 34, previewStage == i,
                 12);
        x += width + 4;
    }
    sub(t("Themes unlock at level 20", "레벨 20부터 테마 선택 가능"), 253);
    for (int i = 0; i < 6; ++i)
        c.button(ThemeID + i, themeLabel(i), 14 + (i % 3) * 116, 282 + (i / 3) * 40, 108, 35,
                 previewTheme == i, 13);
    bool ready = a.pending() && previewStage == a.nextStage();
    bool apply = a.stage() >= 2 && previewStage == a.stage() && previewTheme != a.route;
    string hint =
        a.stage() == 5 ? markSummary(a)
        : !s.grow ? t("Preview any stage before you start.", "키우기 전에 각 단계를 미리 볼 수 있어요.")
        : a.pending() ? t("Ready for ", "진화 가능   ·   ") + stageLabel(a.nextStage())
                      : t("Next stage   ·   ", "다음 단계   ·   ") + stageLabel(a.nextStage()) +
                            "   ·   Lv. " + to_string(milestones[a.nextStage()]);
    c.foot(hint, 365);
    c.button(CurrentStage, t("Current stage", "현재 단계"), 14, 403, 136, 46, false, 13);
    if (!s.grow)
        c.button(Growth, a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"),
                 157, 403, 197, 46, true);
    else
        c.button(ready || apply ? ApplyTheme : 0,
                 ready ? (s.ko ? stageLabel(previewStage) + " 단계로 진화"
                               : "Evolve into " + stageLabel(previewStage))
                       : t("Apply theme", "테마 적용"),
                 157, 403, 197, 46, true, 13);
    break;
}
case Page::EditProfile: {
    c.figure(s, s.kind, 184, 105, 1.52, swim.phase);
    if (s.grow)
        c.row(Rename, t("Name", "이름"), a.name + "   ›", 161, 39, true, 26, 92);
    else
        c.foot(t("Start growing to name your calf.", "키우기를 시작하면 이름을 지을 수 있어요."), 165);
    c.row(SpeciesPicker, t("Species", "종류"), species(s.kind) + "   ›", 206, 39);
    c.row(ProfileColor, t("Color", "색상"), profileColor(s.grow && a.dye ? a.dye + 4 : s.skin) + "   ›",
          251, 39);
    if (s.grow) {
        c.row(GrowthMode, t("Growth size", "성장 크기"), modeLabel(s.growthMode) + "   ›", 296, 39,
              true, 26, 148);
        c.row(AutoEvolve, t("Auto-evolve", "자동 진화"), on(s.autoEvolve), 341, 39, s.autoEvolve);
        c.foot(t("Choose a theme yourself at level 20.", "레벨 20에서는 테마를 직접 골라야 진화해요."),
               381);
        c.button(GrowthMore, t("More   ›", "더 보기   ›"), 14, 415, 166, 42);
        c.button(ProfilePage, t("Done", "완료"), 188, 415, 166, 42, true);
    } else {
        c.foot(t("Growth settings and profile cards unlock with growth.",
                 "키우기를 시작하면 성장 설정과 프로필 카드를 쓸 수 있어요."),
               309);
        c.button(Growth, a.born ? t("Resume growth", "성장 재개") : t("Start growing", "키우기 시작"),
                 14, 362, 340, 42, true);
        c.button(ProfilePage, t("Done", "완료"), 14, 413, 340, 42);
    }
    break;
}
case Page::GrowthMore: {
    c.row(Growth, t("Enable growth", "성장 켜기"), on(s.grow), 60, 41, s.grow);
    c.foot(s.monitorPaused
               ? t("AI tracking stays on when growth pauses.", "성장을 멈춰도 AI 사용량은 집계해요.")
               : t("Pausing also stops monitoring AI tools.", "성장을 멈추면 AI 사용량 집계도 중지해요."),
           104);
    c.row(QuietEvolution, t("Skip level and evolution effects", "레벨 업과 진화 효과 건너뛰기"),
          on(s.quietEvolution), 146, 41, s.quietEvolution, 26, 292);
    c.row(Markings, t("Tint markings with AI use", "AI 사용량에 따라 무늬 색 변경"), on(s.tint), 193,
          41, s.tint, 26, 292);
    c.foot(
        t("Colors reflect your pod’s last 30 days.", "무리 전체의 최근 30일간 도구별 비율을 반영해요."),
        235);
    sub(t("Profile card", "프로필 카드"), 281);
    c.row(ProfileTotals, t("Include token total", "토큰 합계 표시"), on(s.showTotals), 311, 39,
          s.showTotals, 26, 264);
    c.row(ProfileMix, t("Include 30-day AI mix", "30일간 도구별 비율 표시"), on(s.showMix), 355, 39,
          s.showMix, 26, 264);
    c.button(SaveCard, t("Save PNG…", "PNG 저장…"), 14, 412, 340, 43, true);
    break;
}
case Page::SpeciesPicker:
case Page::Adopt: {
    bool adopting = page == Page::Adopt;
    int current = adopting ? adoptSpecies : s.kind;
    if (adopting)
        c.row(AdoptName, t("Name", "이름"),
              adoptName.empty() ? t("Name your calf   ›", "새끼 고래 이름 짓기   ›")
                                : adoptName + "   ›",
              60, 40, true, 26, 92);
    else
        c.foot(s.grow ? t("Changing species keeps your XP and outfit.",
                          "종류를 바꿔도 XP와 의상은 그대로예요.")
                      : t("Choose your swimmer.", "함께할 친구를 골라 보세요."),
               65);
    for (int i = 0; i < 6; ++i) {
        int x = 14 + (i % 2) * 174, y = 112 + i / 2 * 87;
        c.button((adopting ? AdoptSpeciesID : SpeciesID) + i, "", x, y, 166, 80, current == i);
        if (adopting) {
            Profile calf;
            calf.species = i;
            portrait(im, calf, x + 83, y + 28, .92);
        } else {
            c.figure(s, i, x + 83, y + 28, .92, swim.phase);
        }
        c.text(species(i), x + 4, y + 51, 158, 24, 13, current == i ? 0x062a35 : c.ink, true, 1);
    }
    if (adopting) {
        c.foot(t("Your new calf will become active.", "입양하면 바로 새끼 고래로 전환해요."), 375);
        c.button(s.canAdopt() ? AdoptNow : 0, t("Adopt", "입양하기"), 14, 412, 340, 44, true);
    } else {
        c.button(EditProfile, t("Done", "완료"), 14, 405, 340, 44, true);
    }
    break;
}
case Page::Pod: {
    auto &p = s.pod[podSelection];
    bool active = podSelection == s.index, paired = podSelection == s.partner;
    int n = int(s.pod.size());
    c.text(to_string(podSelection + 1) + " / " + to_string(n) + "    ·    " +
               (active   ? t("Active whale", "키우는 고래")
                : paired ? t("Swimming together", "함께 수영 중")
                         : t("Pod member", "무리의 고래")),
           14, 57, 340, 24, 13, c.accent, true, 1);
    c.button(n > 1 ? PreviousWhale : 0, "‹", 14, 106, 49, 45, false, 24);
    c.button(n > 1 ? NextWhale : 0, "›", 305, 106, 49, 45, false, 24);
    portrait(im, p, 184, 130, 1.48);
    c.text(p.name, 18, 174, 332, 30, 20, c.ink, true, 1);
    c.foot("Lv. " + to_string(p.level()) + "   ·   " + species(p.species) + "   ·   " +
               stageLabel(p.stage(), p.species) + "   ·   " + themeLabel(p.route),
           203);
    c.button(active ? 0 : SelectWhale, active ? t("Active", "키우는 중") : t("Make active", "키우기"),
             14, 240, 166, 41, !active);
    c.button(active ? 0 : SwimTogether,
             paired ? t("Swim apart", "동행 해제") : t("Swim together", "함께 수영"), 188, 240, 166, 41,
             paired);
    if (s.partner >= 0) {
        auto days = visitLabel(7);
        c.foot(t("Swimming with ", "동행 중   ") + s.pod[s.partner].name +
                   (days.empty() ? "" : " · " + days), 289);
    } else
        c.foot(t("Only your active whale earns XP.", "키우는 고래만 XP를 받아요."), 289);
    c.row(s.canAdopt() ? Adopt : 0, t("Adopt a calf", "새끼 고래 입양"),
          s.canAdopt() ? t("Adopt   ›", "입양하기   ›") : "Lv. 50", 330, 42, s.canAdopt());
    c.foot(s.canAdopt() ? t("Daily limits stay the same when you switch.",
                            "고래를 바꿔도 하루 보상 한도는 그대로예요.")
                        : t("Reach level 50 with any whale to adopt.",
                            "한 마리라도 레벨 50에 도달하면 입양할 수 있어요."),
           377);
    c.button(Map, t("Find friends on the map   ›", "지도에서 친구 찾기   ›"), 14, 413, 340, 42);
    break;
}
case Page::Journey: {
    c.text(region(s.region), 18, 56, 210, 32, 17, c.ink, true);
    c.text(compact(s.distance / 1000.) + " km", 226, 56, 122, 32, 16, c.accent, true, 2);
    int found = 0;
    for (int i = 0; i < 7; ++i) {
        bool seen = s.friends() & (1 << i);
        found += seen;
        int y = 97 + i * 38;
        block(im, 18, y + 14, 8, 8, seen ? c.accent : c.line, 4);
        c.text(region(i), 35, y, 166, 35, 13, seen ? c.ink : c.hint, seen);
        auto stop = seaStop(i);
        c.text(seen ? buddy(i) : to_string(i ? stop.km : 1) + " km   ·   Lv. " + to_string(stop.level),
               204, y, 144, 35, 13, seen ? c.accent : c.hint, seen, 2);
        block(im, 18, y + 35, 330, 1, c.line);
    }
    c.foot(t("Found   ", "발견   ") + to_string(found) + " / 7    ·    " +
               t("Best level   ", "최고 레벨   ") + to_string(s.bestLevel()),
           371);
    c.button(Friends, t("Field guide", "도감"), 14, 411, 166, 44);
    c.button(Pod, t("Manage pod", "무리 관리"), 188, 411, 166, 44);
    break;
}
case Page::Achievements: {
    const char *en[] = {"First 100 km", "Seven days at sea",       "Ten focus sessions",
                        "Best friends", "A hundred days together", "Seven seas"};
    const char *ko[] = {"첫 100km",  "바다에서 보낸 일주일", "집중 10회",
                        "단짝 친구", "함께한 100일",         "일곱 바다"};
    const int goals[] = {100, 7, 10, 100, 100, 7};
    int bestBond = 0;
    for (const auto &member : s.pod)
        bestBond = std::max(bestBond, member.bond);
    const int progress[] = {int(std::min<std::uint64_t>(100, s.distance / 1000)),
                            s.workDays,
                            s.focusCount,
                            bestBond,
                            s.workDays,
                            std::min(s.unlocked() + 1, int(SeaCoast))};
    const string labels[] = {t("Distance", "이동 거리"),
                             t("Days using AI", "AI 사용 일수"),
                             t("Timers finished", "집중 완료 횟수"),
                             t("Highest bond", "최고 친밀도"),
                             t("Days using AI", "AI 사용 일수"),
                             t("Regions open", "열린 지역")};
    int done = 0;
    for (int i = 0; i < 6; ++i) {
        int y = 99 + 56 * i;
        bool earned = s.achievements & (1 << i);
        done += earned;
        c.text(t(en[i], ko[i]), 18, y, 230, 24, 14, c.ink, true);
        c.text(earned ? t("Earned", "달성") : to_string(progress[i]) + " / " + to_string(goals[i]), 250,
               y, 98, 24, 13, earned ? c.accent : c.hint, true, 2);
        c.text(labels[i], 18, y + 22, 154, 22, 12, c.hint);
        c.meter(182, y + 30, 166, double(progress[i]) / goals[i], c.accent);
    }
    c.text(to_string(done) + " / 6", 18, 54, 85, 34, 21, c.accent, true);
    c.text(t("Each earns 30 XP for your pod", "업적마다 무리에 30 XP 지급"), 103, 54, 245, 34, 13,
           c.ink, false, 2);
    c.foot(t("Play to grow your bond. A win in Fish Hunt adds 2%.",
             "함께 놀면 친밀도가 올라요. 먹이 사냥에 성공하면 2%가 올라요."),
           433);
    break;
}

case Page::ColorPicker: {
    c.text(t("Base colors", "기본 색상"), 18, 56, 166, 24, 13, c.hint, true);
    if (s.grow) c.text(t("Shop dyes", "상점 색상"), 192, 56, 162, 24, 13, c.hint, true);
    int current = s.grow && a.dye ? a.dye + 4 : s.skin;
    for (int i = 0; i < (s.grow ? 10 : 5); ++i) {
        bool available = i < 5 || (s.owned & (1 << i));
        int x = i < 5 ? 14 : 188, y = 85 + 55 * (i % 5);
        int width = s.grow ? 166 : 340;
        c.button(available ? ProfileColorID + i : 0, "", x, y, width, 49, i == current);
        Profile look = s.grow ? a : Profile{};
        look.species = s.kind;
        look.form = s.displayStage();
        look.dye = i >= 5 ? i - 4 : 0;
        portrait(im, look, x + 37, y + 25, .55, i < 5 ? i : s.skin);
        c.text(profileColor(i), x + 76, y, width - 81, 49, 13,
               !available     ? c.hint
               : i == current ? 0x072a36
                              : c.ink,
               true);
    }
    if (s.grow) {
        c.foot(
            t("Buy dyes in the shop to use them here.", "상점에서 산 색상은 여기서도 고를 수 있어요."),
            365);
        c.button(Shop, t("Shop", "상점"), 14, 409, 166, 44);
        c.button(EditProfile, t("Done", "완료"), 188, 409, 166, 44, true);
    } else {
        c.button(EditProfile, t("Done", "완료"), 14, 409, 340, 44, true);
    }
    break;
}
case Page::GrowthSizes: {
    const char *en[] = {"68 to 168 px", "Up to 100 px", "112 px at every stage", "Calf at every level"};
    const char *ko[] = {"68~168px", "최대 100px", "모든 단계에서 112px", "항상 새끼 모습으로 수영"};
    for (int i = 0; i < 4; ++i) {
        int y = 57 + i * 77;
        bool chosen = i == s.growthMode;
        c.button(GrowthModeID + i, "", 14, y, 340, 71, chosen);
        Profile look = a;
        if (i == 3) look.form = 0;
        portrait(im, look, 82, y + 36, s.widthForMode(i) / 151.);
        c.text(modeLabel(i), 157, y + 10, 185, 26, 15, chosen ? 0x072a36 : c.ink, true);
        c.text(t(en[i], ko[i]), 157, y + 35, 185, 24, 12, chosen ? 0x17444b : c.hint);
    }
    c.foot(t("Widths assume the default size of 100%.", "유영 설정에서 크기가 100%일 때의 너비예요."),
           367);
    c.button(EditProfile, t("Done", "완료"), 14, 408, 340, 45, true);
    break;
}
