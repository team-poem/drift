const int pages[] = {-1, 1, 5, 8, 0};
const int actions[] = {Basics, MarketStyle, MarketFood, Shelf + 8, MarketQuest};
const string ready = s.marketReady() ? " •" : "";
const string categories[] = {t("Basics", "기본"), t("Style", "꾸미기"), t("Care", "성장"),
                             t("Gear", "장비"), t("Today", "오늘") + ready};
int group = marketPage >= 1 && marketPage <= 4 ? 1
            : marketPage == 6 ? 5 : marketPage == 7 ? 0 : marketPage;
for (int i = 0; i < 5; ++i)
    c.button(actions[i], categories[i], 14 + i * 69, 54, 64, 33, group == pages[i], 12);
auto heading = [&](string name) {
    c.text(name, 152, 133, 196, 32, 17, c.ink, true);
    c.text(coins, 152, 165, 196, 26, 14, c.accent, true);
    c.meter(152, 196, 186, seaProgress(s.distance, s.priorTokens) / double(SeaPearlRate), c.accent);
};
// The market shares its catalogue, pricing and transaction checks with macOS.
if (marketPage >= 0) {
    auto ctx = s.context();
    const auto h = s.harbor.data();
    auto status = [&](int id) -> string {
        int action = seaAction(h, ctx, id);
        if (action == SeaAway)
            return to_string((h[SeaReturn] - ctx.now + 59) / 60) + t(" min left", "분 남음");
        if (action == SeaClosed) return to_string(3 - ctx.day % 3) + t(" days left", "일 후");
        if (action == SeaActive) return to_string(h[SeaBoost]) + " / 5";
        if (action == SeaNeedGoal)
            return t("Play ", "놀이 ") + to_string(std::min(2, ctx.plays)) + "/2  " +
                   t("Focus ", "집중 ") + to_string(std::min(1, ctx.focus)) + "/1";
        if (action == SeaBuy || action == SeaUse || action == SeaStart)
            return string(seaSale(ctx.day, id) ? "−25%   " : "") + to_string(seaPrice(ctx.day, id)) +
                   t(" pearls", " 진주");
        return seaVerb(action, s.ko);
    };

    if (group == 0) {
        c.button(Shelf, t("Deals", "할인"), 14, 93, 167, 29, marketPage == 0, 12);
        c.button(Shelf + 7, t("Quests & trips", "목표와 파견") + ready, 187, 93, 167, 29, marketPage == 7, 12);
    } else if (group == 1 || group == 5) {
        int count = group == 1 ? 4 : 2;
        for (int i = 0; i < count; i++) {
            int page = group + i;
            c.button(Shelf + page, seaCategory(page, s.ko), 14 + i * (344 / count), 93, 344 / count - 4,
                     29, marketPage == page, 12);
        }
    } else
        c.foot(seaCategory(marketPage, s.ko), 93);
    int preview = hover >= MarketRow && hover < MarketRow + 4
                      ? seaItem(ctx.day, marketPage, hover - MarketRow)
                  : marketID >= 0 && marketDay == ctx.day ? marketID
                                                          : seaItem(ctx.day, marketPage, 0);
    auto p = seaProduct(preview);
    heading(t(p.en, p.ko));
    if (preview >= 28)
        reefIcon(preview - 20, 81, 166, 5);
    else
        c.figure(s, s.kind, 81, 166, 1.12, swim.phase, -1, preview);
    c.foot(seaPolished(h, preview) && preview >= 28 ? reefUpgrade(preview, s.ko) : t(p.info, p.hint),
           207);
    for (int i = 0; i < 4; i++) {
        int id = seaItem(ctx.day, marketPage, i);
        auto item = seaProduct(id);
        int y = 241 + i * 40;
        c.row(MarketRow + i, t(item.en, item.ko) + (seaPolished(h, id) ? " ✦" : ""), status(id), y, 37,
              id == preview, 48, 182);
        if (id == preview) block(im, 17, y + 6, 3, 25, c.accent, 1);
        if (id >= 28)
            reefIcon(id - 20, 34, y + 18, 2);
        else
            c.figure(s, s.kind, 34, y + 18, .24, swim.phase, -1, id);
    }
    if (marketID == preview && marketDay == ctx.day) {
        int action = seaAction(h, ctx, preview);
        bool low = (action == SeaBuy || action == SeaUse || action == SeaStart) &&
                   ctx.balance < seaPrice(ctx.day, preview);
        bool ok = action <= SeaClaim && !low;
        bool upgrade = seaOwned(h, preview) && !seaPolished(h, preview);
        if (upgrade) {
            int cost = seaUpgrade(preview);
            c.button(
                ctx.balance >= cost ? MarketShine : 0,
                (preview >= 28 ? t("Upgrade · ", "강화 · ") : t("Gold sparks · ", "금빛 효과 · ")) +
                    to_string(cost),
                14, 407, 173, 45, false, 13);
        }
        c.button(ok ? MarketBuy : 0, low ? t("Need more pearls", "진주 부족") : seaVerb(action, s.ko),
                 upgrade ? 193 : 14, 407, upgrade ? 161 : 340, 45, ok, 13);
    } else
        c.foot(t("Select an item to see its actions", "아이템을 선택하면 할 수 있는 일이 표시돼요"),
               414);
} else {
    const char *labels[] = {"Santa hat", "Sailor cap", "Coral beanie", "Crown",
                            "Straw hat", "Lagoon",     "Sunset",       "Aurora",
                            "Honey",     "Midnight",   "XP snack"};
    const char *names[] = {"산타 모자", "선원 모자", "산호 비니", "왕관", "밀짚모자",   "라군",
                           "노을",      "오로라",    "꿀빛",      "한밤", "경험치 간식"};

    c.button(HatList, t("Hats", "모자"), 14, 93, 167, 30, !colors, 13);
    c.button(ColorList, t("Colors", "색상"), 187, 93, 167, 30, colors, 13);
    auto equipped = [&](int i) {
        return i < 5 ? !s.harbor[SeaHat] && a.hat == i + 1 : !s.harbor[SeaSkin] && a.dye == i - 4;
    };
    int first = colors ? 5 : 0;
    int preview = hover >= ShopID + first && hover < ShopID + first + 5 ? hover - ShopID : pending;
    if (preview < 0) {
        preview = first;
        for (int i = first; i < first + 5; i++)
            if (equipped(i)) preview = i;
    }
    block(im, 14, 131, 340, 83, c.cell, 10);
    c.figure(s, s.kind, 73, 173, 1.02, swim.phase, preview);
    c.text(t(labels[preview], names[preview]), 131, 140, 110, 30, 14, c.ink, true);
    c.text(coins, 131, 170, 110, 28, 13, c.accent, true);
    bool owned = s.owned & (1 << preview);
    bool ok = owned || s.pearls() >= unsigned(seaClassic(preview));
    c.button(pending == preview && ok ? Confirm : 0,
             pending != preview  ? t("Select below", "아래에서 선택")
             : !ok               ? t("Need pearls", "진주 부족")
             : equipped(preview) ? t("Remove", "해제")
             : owned             ? (colors ? t("Apply", "적용") : t("Wear", "착용"))
             : colors            ? t("Buy & apply", "구매 후 적용")
                                 : t("Buy & wear", "구매 후 착용"),
             242, 153, 105, 39, ok, 13);
    for (int j = 0; j < 5; j++) {
        int i = first + j, x = 14 + j * 69;
        bool selected = preview == i;
        block(im, x, 225, 64, 77, selected ? c.accent : c.cell, 9);
        if (selected) block(im, x + 2, 227, 60, 73, blend(c.cell, c.accent, .11), 8);
        view.buttons.push_back({{x, 225, 64, 77}, ShopID + i});
        c.figure(s, s.kind, x + 32, 250, .55, swim.phase, i);
        c.text(equipped(i)          ? t("Equipped", "착용 중")
               : s.owned & (1 << i) ? t("Owned", "보유 중")
                                    : "◉ " + to_string(seaClassic(i)),
               x, 273, 64, 24, 12, selected ? c.accent : c.ink, true, 1);
    }
    block(im, 14, 315, 340, 1, c.line);
    c.text(t("XP snack", "경험치 간식"), 18, 323, 180, 24, 14, c.ink, true);
    c.text("+" + to_string(SeaSnackXP) + " XP  ·  " + to_string(3 - s.today.snacks) + "/3", 18, 347,
           180, 24, 13, c.hint);
    bool available = s.today.snacks < 3 && level < 100 && s.pearls() >= SeaSnack;
    c.button(available ? Snack : 0,
             level >= 100 ? t("Max level", "최고 레벨")
             : s.today.snacks >= 3
                 ? t("Back tomorrow", "내일 다시 만나요")
                 : t("Feed · ", "먹이 주기 · ") + to_string(SeaSnack) + t(" pearls", " 진주"),
             201, 327, 153, 42, false, 13);
    block(im, 14, 382, 340, 1, c.line);
    auto progress = seaProgress(s.distance, s.priorTokens);
    // Don't round up to the next pearl before it is earned.
    auto shown = progress >= 1000 ? progress / 100 * 100 : progress;
    c.text(t("Next pearl · ", "다음 진주 · ") + compactTokens(shown) + " / " + compactTokens(SeaPearlRate),
           18, 393, 202, 26, 13, c.hint, true);
    c.meter(18, 428, 189, progress / double(SeaPearlRate), c.accent);
    c.button(TokensPage, t("AI usage  ›", "토큰 기록  ›"), 222, 394, 132, 48, false, 13);
}
