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
    c.foot(coins, 58);
    if (marketID < 0) {
        c.button(MarketLeft, "‹", 14, 89, 48, 37);
        c.button(MarketRight, "›", 306, 89, 48, 37);
        c.text(string(seaCategory(marketPage, s.ko)) + "   " + to_string(marketPage + 1) + "/9", 65, 88,
               238, 38, 16, c.ink, true, 1);
        for (int i = 0; i < 4; i++) {
            int id = seaItem(ctx.day, marketPage, i);
            auto p = seaProduct(id);
            c.row(MarketRow + i, t(p.en, p.ko) + (seaPolished(h, id) ? " ✦" : ""), status(id),
                  145 + i * 57, 50, seaSale(ctx.day, id), 18, 158);
        }
        c.button(MarketOpen, t("Today", "오늘"), 14, 404, 64, 43, marketPage == 0);
        c.button(MarketStyle, t("Style", "꾸미기"), 83, 404, 64, 43, marketPage == 1);
        c.button(MarketFood, t("Food", "먹이"), 152, 404, 64, 43, marketPage == 5);
        c.button(MarketQuest, (s.marketReady() ? "● " : "") + t("Quests", "탐험"), 221, 404, 64, 43,
                 marketPage == 7, 12);
        c.button(MarketGear, t("Gear", "장비"), 290, 404, 64, 43, marketPage == 8);
    } else {
        auto p = seaProduct(marketID);
        if (marketID >= 28)
            reefIcon(marketID - 20, 184, 154, 5);
        else
            c.figure(s, s.kind, 184, 154, 1.9, swim.phase, -1, marketID);
        c.text(t(p.en, p.ko), 14, 225, 340, 32, 19, c.ink, true, 1);
        c.foot(t(p.info, p.hint), 262);
        c.foot(status(marketID), 298);
        if (seaPolished(h, marketID))
            c.foot(marketID >= 28 ? reefUpgrade(marketID, s.ko)
                                  : t("✦ Gold sparks", "✦ 금빛 반짝임 강화 완료"),
                   347);
        else if (seaOwned(h, marketID)) {
            int cost = seaUpgrade(marketID);
            c.button(ctx.balance >= cost ? MarketShine : 0,
                     (marketID >= 28 ? t("Upgrade · ", "장비 강화 · ")
                                     : t("Gold sparks · ", "금빛 반짝임 강화 · ")) +
                         to_string(cost) + t(" pearls", " 진주"),
                     14, 340, 340, 41);
        }
        int action = seaAction(h, ctx, marketID);
        bool shortfall = (action == SeaBuy || action == SeaUse || action == SeaStart) &&
                         ctx.balance < seaPrice(ctx.day, marketID);
        bool ok = action <= SeaClaim && !shortfall;
        c.button(MarketList, t("‹ List", "‹ 목록"), 14, 405, 105, 45);
        c.button(ok ? MarketBuy : 0,
                 shortfall ? t("Need more pearls", "진주 부족") : seaVerb(action, s.ko), 127, 405, 227,
                 45, ok);
    }
    break;
}
