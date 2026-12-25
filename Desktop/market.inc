const int pages[] = {-1, 1, 5, 8, 7, 0};
const string categories[] = {t("Basics", "기본"), t("Style", "꾸미기"), t("Care", "돌봄"),
                             t("Gear", "장비"),   t("Quests", "탐험"),  t("Deals", "오늘")};
int group = marketPage >= 1 && marketPage <= 4 ? 1 : marketPage == 6 ? 5 : marketPage;
for (int i = 0; i < 6; ++i)
    c.button(i == 1   ? MarketStyle
             : i == 2 ? MarketFood
             : i      ? Shelf + pages[i]
                      : Basics,
             categories[i], 14 + i * 57, 54, 55, 33, group == pages[i], 12);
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

    if (group == 1 || group == 5) {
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

    c.button(HatList, t("Hats", "모자"), 14, 93, 108, 29, !colors, 13);
    c.button(ColorList, t("Colors", "색상"), 128, 93, 108, 29, colors, 13);
    c.button(Snack, t("XP snack", "경험치 간식"), 242, 93, 112, 29, pending == 10, 13);
    int preview = hover >= ShopID && hover < ShopID + 10 ? hover - ShopID
                  : pending >= 0                         ? pending
                  : colors                               ? 5
                                                         : 0;
    c.figure(s, s.kind, 81, 166, 1.12, swim.phase, preview);
    heading(t(labels[preview], names[preview]));
    auto equipped = [&](int i) {
        return i < 5 ? !s.harbor[SeaHat] && a.hat == i + 1 : !s.harbor[SeaSkin] && a.dye == i - 4;
    };
    bool snack = preview == 10;
    c.foot(snack ? "+ " + to_string(SeaSnackXP) + " XP   ·   " + to_string(seaClassic(10)) +
                       t(" pearls", " 진주") + "   ·   " + to_string(3 - s.today.snacks) + "/3"
                 : t("1 pearl per 20K tokens", "토큰 2만 개마다 진주 1개"),
           207);
    for (int j = 0; j < 5; j++) {
        int i = j + (colors ? 5 : 0), y = 240 + j * 33;
        c.row(ShopID + i, t(labels[i], names[i]),
              equipped(i)          ? t("Equipped", "착용 중")
              : s.owned & (1 << i) ? t("Owned", "보유 중")
                                   : to_string(seaClassic(i)) + t(" pearls", " 진주"),
              y, 30, i == preview, 68, 198);
        if (i == preview) block(im, 17, y + 5, 3, 20, c.accent, 1);
        c.figure(s, s.kind, 43, y + 15, .37, swim.phase, i);
    }
    if (pending == preview) {
        bool owned = !snack && (s.owned & (1 << preview));
        bool ok = owned || (s.pearls() >= unsigned(seaClassic(preview)) &&
                            (!snack || (s.today.snacks < 3 && level < 100)));
        c.button(ok ? Confirm : 0,
                 !ok                 ? t("Unavailable", "구매 불가")
                 : snack             ? t("Feed", "먹이 주기")
                 : !owned            ? t("Buy & wear", "구매 후 착용")
                 : equipped(preview) ? t("Remove", "해제")
                                     : t("Wear", "착용"),
                 14, 409, 340, 43, ok);
    } else
        c.foot(t("Hover to preview · Select to buy or wear",
                 "올려서 미리 보고 선택해서 구매하거나 착용하세요"),
               415);
}
