case Page::Settings: {
    c.row(Language, t("Language", "언어"), t("English", "한국어"), 56, 35, true);
    c.row(Swimming, t("Swimming", "유영"), t("Path and gestures   ›", "경로와 제스처   ›"), 96, 35);
    c.row(Alignment, t("Display alignment", "화면 연결 보정"), to_string(swim.screens.size()) + "   ›",
          136, 35);
    c.row(Bar, t("Live readings", "실시간 표시줄"), t("Display and XP   ›", "위치와 경험치   ›"), 176,
          35);
    c.row(Sources, t("AI tools", "AI 도구"), t("Connections   ›", "연결 관리   ›"), 216, 35);
    bool login = host.startsAtLogin();
    c.row(Login, t("Open at login", "로그인 시 실행"), on(login), 256, 35, login);
    c.row(Update, t("Updates", "업데이트"), update ? latest + "   ›" : DRIFT_VERSION "   ›", 296, 35,
          update);
    c.button(Light, s.light ? t("Light", "라이트") : t("Dark", "다크"), 14, 343, 166, 42);
    c.button(About, t("About", "앱 소개"), 188, 343, 166, 42);
    c.button(Recall, t("Recall", "불러오기"), 14, 405, 166, 46);
    c.button(Quit, t("Quit Drift", "Drift 종료"), 188, 405, 166, 46);
    break;
}
case Page::Quick: {
    c.row(ProfilePage, t("My whale", "내 고래"), species(s.kind) + "   ›", 60);
    c.row(Play, t("Play", "놀이"), t("Games and focus   ›", "게임과 집중   ›"), 105);
    c.row(HowTo, t("How to play", "놀이 방법"), "›", 150);
    c.row(Alignment, t("Display alignment", "화면 연결 보정"), "›", 195);
    c.row(Bar, t("Live readings", "실시간 표시줄"), "›", 240);
    c.row(Settings, t("Settings", "설정"), "›", 285);
    c.row(Update, t("Updates", "업데이트"),
          update ? latest + "   ›" : t("Check now   ›", "지금 확인   ›"), 330);
    c.button(Toggle, hide ? t("Show", "표시") : t("Hide", "숨기기"), 14, 398, 166, 48);
    c.button(Quit, t("Quit Drift", "Drift 종료"), 188, 398, 166, 48);
    break;
}
case Page::About: {
    c.figure(s, s.kind, 184, 129, 1.95, swim.phase);
    c.text("Drift " DRIFT_VERSION, 14, 201, 340, 46, 24, c.ink, true, 1);
    c.foot(t("A desktop pod that grows as you work.", "일하는 동안 함께 자라는 작은 바다."), 257);
    c.button(OpenLicense, t("Apache 2.0 license", "Apache 2.0 라이선스"), 14, 296, 340, 42);
    c.button(HowTo, t("How to play", "놀이 방법"), 14, 350, 340, 42);
    c.button(Release, t("Releases on GitHub", "GitHub 릴리스"), 14, 402, 340, 42);
    break;
}
case Page::Swimming: {
    string paths[] = {t("Bottom", "맨 아래"), t("Middle", "가운데"), t("Top", "위쪽"),
                      t("Free swim", "자유 유영")};
    string typing[] = {t("Keep swimming", "계속 유영"), t("Fade", "흐리게"), t("Dive", "숨기기")};
    string speeds[] = {t("Slow", "느리게"), t("Normal", "보통"), t("Fast", "빠르게")};
    int sizes[] = {75, 100, 135, 160}, alpha[] = {55, 72, 88, 100};
    c.row(Free, t("Swim path", "유영 경로"), paths[s.freeSwim ? 3 : s.lane], 60, 42);
    c.row(Speed, t("Base speed", "기본 속도"), speeds[s.pace], 108, 42);
    c.row(Typing, t("While typing", "입력 중"), typing[s.typing], 156, 42);
    c.row(Click, t("Pointer gestures", "클릭과 제스처"), on(s.click), 204, 42, s.click);
    c.button(Size, t("Size ", "크기 ") + to_string(sizes[s.size]) + "%", 14, 252, 166, 42);
    c.button(Opacity, t("Opacity ", "불투명도 ") + to_string(alpha[s.opacity]) + "%", 188, 252, 166, 42);
    c.row(Friends, t("Field guide", "도감"), t("Friends & nearby life  ›", "동료와 주변 생물  ›"), 311, 42,
          false, 26, 145);
    c.row(Advanced, t("Advanced", "고급"), t("Idle actions & timing  ›", "쉴 때 동작과 대기 시간  ›"), 359,
          42, false, 26, 145);
    c.foot(t("Select a row to cycle through its options.", "항목을 누르면 다음 설정으로 바뀝니다."), 416);
    break;
}
case Page::Advanced: {
    string rest[] = {t("Turn back", "돌아오기"), "10 s", "65 s", "3 min", "10 min"};
    c.row(s.freeSwim ? 0 : Interval, t("After crossing", "화면 이동 후"),
          s.freeSwim ? t("Off in free swim", "자유 유영 중에는 꺼짐") : rest[s.afterCross], 60, 44);
    c.row(React, t("React to CPU and memory", "CPU와 메모리에 반응"), on(s.react), 111, 44, s.react, 26, 274);
    c.row(IdleMove, t("Idle actions", "쉴 때 일상·고유 동작"), on(s.ambientPlay), 162, 44,
          s.ambientPlay, 26, 270);
    c.row(AnimateIcon, t("Animate tray icon", "트레이 아이콘 움직임"), on(s.animateIcon), 213, 44,
          s.animateIcon, 26, 259);
    c.row(Power, t("Frame rate", "프레임 속도"), s.eco ? "24 FPS" : "60 FPS", 264, 44);
    c.row(GitFolder, t("Git reactions", "Git 활동에 반응"),
          s.gitFolder.empty() ? t("Choose folder…", "폴더 선택…") : t("Disconnect", "연결 해제"),
          315, 44, !s.gitFolder.empty());
    if (!s.gitFolder.empty()) {
        c.foot(gitActivity.state() < 0 ? t("Repository unavailable", "저장소를 찾을 수 없어요")
                                       : fs::u8path(s.gitFolder).filename().u8string(), 365);
    }
    c.foot(t("Each species has its own idle actions", "쉴 때는 종마다 다른 동작을 보여주고"), 406);
    c.foot(t("and sometimes performs its signature move.", "가끔 고유 동작도 선보여요."), 429);
    break;
}
case Page::Bar: {
    if (pinPicker) {
        c.foot(t("Pin up to two tools in display order", "표시할 순서대로 두 개까지 고정하세요"), 52);
        for (int i = pinPage * 7; i < std::min(brandCount, pinPage * 7 + 7); ++i) {
            auto it = std::find(s.pins.begin(), s.pins.end(), i);
            bool pinned = it != s.pins.end();
            c.row(pinned || s.pins.size() < 2 ? PinID + i : 0, shortTool(i),
                  pinned              ? "✓ " + to_string(1 + (it - s.pins.begin()))
                  : s.pins.size() < 2 ? "+"
                                      : "—",
                  88 + (i % 7) * 43, 39, pinned, 46);
            drawLogo(c.im, i, 24, 100 + (i % 7) * 43, c.ink);
        }
        c.button(AutoPins, t("Automatic", "자동 선택"), 82, 400, 204, 46, s.pins.empty());
        c.button(PinPrev, "‹", 14, 400, 60, 46);
        c.button(PinNext, "›", 294, 400, 60, 46);
        break;
    }
    string locations[] = {t("Top right", "오른쪽 위"), t("Bottom right", "오른쪽 아래"),
                          t("Bottom left", "왼쪽 아래"), t("Top left", "왼쪽 위"), on(false)};
    string metrics[] = {on(false),
                        "CPU",
                        t("Memory", "메모리"),
                        t("Download", "다운로드"),
                        t("Upload", "업로드"),
                        t("Both rates", "다운로드와 업로드"),
                        "RAM + CPU"};
    string counters[] = {on(false),
                         t("Today + live", "오늘과 실시간"),
                         t("Last 60 seconds", "최근 60초"),
                         t("Since launch", "앱 실행 후"),
                         t("Today", "오늘"),
                         t("Limits", "한도")};
    c.row(BarCorner, t("Position", "표시 위치"), locations[s.corner], 58, 38, true);
    c.row(BarReading, t("System reading", "시스템 정보"), metrics[s.reading], 101, 38);
    c.row(BarCounter, t("AI display", "AI 표시"), counters[s.counter], 144, 38);
    c.row(BarLevel,
          s.counter == 5 ? t("Level in tooltip", "도움말에 레벨 표시") : t("Whale level", "고래 레벨"),
          on(s.barLevel), 187, 38, s.barLevel);
    c.row(ShowXP, t("Show XP above whale", "고래 위에 경험치 표시"), on(s.showXP), 230, 38, s.showXP,
          26, 259);
    c.row(Drop, t("Auto feed", "자동 먹이"),
          s.drop ? compactTokens(dropInterval[s.drop]) + t(" tokens", " 토큰") : on(false), 273, 38);
    string pins;
    for (int i : s.pins)
        pins += (pins.empty() ? "" : " · ") + shortTool(i);
    c.row(PinMenu, t("Pin tools", "AI 고정"), (pins.empty() ? t("Auto", "자동") : pins) + "  ›", 316,
          38, false, 26, 125);
    c.foot(t("The strip hides near the pointer.", "포인터를 가까이 대면 표시줄이 사라져요."), 410);
    break;
}
case Page::Play: {
    const char *moves[] = {"Breach",      "Tail smash",  "Fluke dive",
                           "Bubble roll", "Ambush leap", "Filter sweep"};
    const char *movesKo[] = {"브리칭",    "꼬리 내려치기", "깊이 잠수",
                             "거품 회전", "기습 점프",     "먹이 훑기"};
    auto water = seaStop(s.grow ? s.region : 0);
    string mealName = water.food;
    if (!mealName.empty()) mealName[0] = char(std::tolower(static_cast<unsigned char>(mealName[0])));
    c.button(Signature, t(moves[s.kind], movesKo[s.kind]), 14, 62, 166, 43, true);
    c.button(Moves, t("Moves   ›", "동작   ›"), 188, 62, 166, 43);
    c.button(Feed, s.ko ? string(water.koFood) + " 주기" : "Drop " + mealName,
             14, 112, 166, 40, false, 13);
    c.button(Leap, t("Jump", "점프"), 188, 112, 166, 40);
    if (!swim.game)
        c.row(Slalom, t("Bubble slalom · 30s", "버블 슬라럼 · 30초"),
              t("Best  ", "최고  ") + to_string(s.bestSlalom) + "   ›", 159, 37);
    if (swim.game) {
        c.button(EndGame, t("Stop   ·   ", "종료   ·   ") + metric(), 14, 194, 340, 54, true);
    } else {
        c.row(FishHunt, t("Fish Hunt", "먹이 사냥"),
              t("Best  ", "최고  ") + to_string(s.bestHunt) + "   ›", 199, 37);
    }
    c.row(MoreGames, t("More games", "놀이 더 보기"), t("Hearts, dive & pairs   ›", "하트, 잠수, 짝맞추기   ›"),
          263, 44, false, 26, 148);
    sub(t("Focus timer", "집중 타이머"), 323);
    if (timer > 0)
        c.button(Stop, t("Stop   ", "중지   ") + clockText(timer), 14, 352, 340, 42);
    else {
        int ids[] = {Focus5, Focus15, Focus25, Focus50}, lengths[] = {5, 15, 25, 50};
        for (int i = 0; i < 4; ++i)
            c.button(ids[i], to_string(lengths[i]) + t(" min", "분"), 14 + 87 * i, 352, 79, 42);
    }
    c.button(HowTo, t("How to play   ›", "놀이 방법   ›"), 14, 408, 340, 43);
    break;
}
case Page::MoreGames: {
#include "reef.inc"
    sub(t("In this window", "창 안에서 놀기"), 65);
    c.row(ReefDive, t("Deep dive", "심해 잠수"), t("Dodge urchins   ›", "성게 피하기   ›"), 99, 48);
    c.row(ReefPairs, t("Shell pairs", "조개 짝맞추기"), t("Match six pairs   ›", "여섯 쌍 찾기   ›"), 155, 48);
    c.foot(t("Play at your own pace. There’s no timer.", "시간 제한 없이 천천히 즐겨 보세요."), 209);
    sub(t("On your desktop", "화면에서 놀기"), 257);
    if (swim.game)
        c.button(EndGame, t("Stop   ·   ", "종료   ·   ") + metric(), 14, 293, 340, 48, true);
    else
        c.row(Hearts, t("Hearts · 20s", "하트 모으기 · 20초"),
              t("Best  ", "최고  ") + to_string(s.bestHearts) + "   ›", 293, 48);
    c.foot(t("Let your whale catch the pointer.", "고래가 포인터를 따라잡도록 이끌어 주세요."), 349);
    break;
}
case Page::Moves: {
    for (int i = 0; i < 8; ++i) {
        bool available = s.grow && level >= moveLevels[i];
        c.row(available ? MoveID + i : 0, moveName(i + 1),
              available ? t("Play   ›", "실행   ›") : "Lv. " + to_string(moveLevels[i]), 59 + i * 44,
              38, available, 26, 259);
    }
    if (!s.grow)
        c.button(Growth, t("Start growing", "키우기 시작"), 14, 414, 340, 42, true);
    else
        c.foot(s.kind < 4 ? t("Only Whale song plays audio.", "고래 노래를 선택할 때만 소리가 납니다.")
                          : t("Shark moves are silent.", "상어의 동작은 소리가 나지 않아요."),
               420);
    break;
}
case Page::HowTo: {
    sub(t("Fish Hunt", "먹이 사냥"), 63);
    c.foot(t("Guide your swimmer to the ring with the pointer.",
             "포인터로 고래를 고리 안의 먹이까지 이끄세요."),
           91);
    c.foot(t("Catch five in 20 seconds for a daily bonus.",
             "20초 안에 5개를 잡으면 하루 한 번 보너스를 받아요."),
           115);
    sub(t("Hearts", "하트 모으기"), 153);
    c.foot(t("Wait for the whale’s head to reach the pointer.",
             "고래의 머리가 포인터에 닿을 때까지 기다리세요."),
           179);
    c.foot(t("Move at least 80 px to score again.", "다음 하트를 받으려면 80px 이상 움직이세요."), 203);
    sub(t("Pointer gestures", "포인터 제스처"), 240);
    c.foot(t("Hover to pause. Stroke its back for hearts.",
             "포인터를 올리면 멈추고 등을 쓰다듬으면 하트가 떠요."),
           266);
    c.foot(t("Draw a circle around it to see its signature move.",
             "고래 주위에 원을 그리면 특기를 보여줘요."),
           290);
    c.foot(t("Alt-click to feed. Alt-double-click to jump.",
             "Alt + 클릭으로 먹이를 주고 두 번 클릭하면 점프해요."),
           314);
    c.foot(t("Hold Alt and drag its body to move it.", "Alt를 누른 채 고래를 끌어 이동할 수 있어요."),
           338);
    c.row(Click, t("Pointer gestures", "포인터 제스처"), on(s.click), 401, 45, s.click, 26, 262);
    break;
}
