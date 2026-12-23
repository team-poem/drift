if (reefGame.mode) {
    auto &g = reefGame;
    bool dive = g.mode == 1;
    auto best = s.harbor[dive ? SeaDiveBest : SeaPairBest];
    c.text(dive ? t("Deep dive", "심해 잠수") : t("Shell pairs", "조개 짝맞추기"), 16, 60, 154, 35, 18,
           c.ink, true);
    c.text(to_string(g.score) + t(" pts", "점") + "  ·  " + t("Best ", "최고 ") + to_string(best), 165,
           60, 185, 35, 14, c.accent, true, 2);
    block(im, 14, 104, 340, 241, 0x0b2945, 14);
    if (g.ended) {
        c.figure(s, s.kind, 184, 160, 1.42, swim.phase);
        c.text(g.won ? t("Cleared!", "성공!") : t("Round over", "도전 종료"), 20, 210, 328, 34, 20,
               mint, true, 1);
        c.text((g.record ? t("New best!  ", "최고 기록!  ") : t("Score  ", "점수  ")) +
                   to_string(g.score),
               20, 249, 328, 32, 16, white, true, 1);
        c.text(g.prize ? t("First win today · +6 pearls", "오늘 첫 성공 · 진주 +6개")
               : g.won
                   ? t("Great swim!", "멋진 유영이었어요!")
                   : t("Try a different route or change gear.", "다시 도전하거나 장비를 바꿔 보세요."),
               20, 287, 328, 32, 13, white, false, 1);
        c.button(ReefReplay, t("Play again", "다시 하기"), 14, 362, 340, 43, true);
    } else {
        if (dive) c.figure(s, s.kind, 56 + 64 * g.lane, 134, .62, swim.phase);
        for (int i = 0; i < (dive ? 15 : 12); i++) {
            if (dive && g.step + i / 5 >= 12) continue;
            int x = dive ? 26 + i % 5 * 64 : 27 + i % 4 * 80,
                y = dive ? 159 + i / 5 * 49 : 119 + i / 4 * 59;
            int w = dive ? 60 : 74, h = dive ? 45 : 53;
            bool enabled = reefCan(&g, i);
            Color tone = dive                            ? (enabled ? 0x358a99 : 0x143b5a)
                         : (g.matched & (1 << i))        ? 0x14615e
                         : i == g.first || i == g.second ? (g.second < 0 ? 0x2a789a : 0x784058)
                                                         : 0x17466c;
            if (enabled) view.buttons.push_back({{x, y, w, h}, ReefTile + i});
            block(im, x, y, w, h, enabled && hover == ReefTile + i ? blend(tone, mint, .3) : tone, 8);
            reefIcon(reefTile(&g, i), x + w / 2, y + h / 2, dive && !enabled ? 2 : 3);
        }
        string stat = dive ? to_string(g.step) + "/12   ♥ " + to_string(g.lives)
                           : to_string(g.pairs) + t("/6 pairs · ", "/6쌍 · ") + to_string(g.tries) +
                                 t(" tries", "번 남음");
        if (g.streak > 1) stat += "   " + to_string(g.streak) + t(" streak", "연속");
        if (g.gain) stat += "   +" + to_string(g.gain);
        if (g.gear >= 28) reefIcon(g.gear - 20, 39, 321, 2);
        c.text(stat, 55, 305, 258, 32, 14, mint, true, 1);
        c.foot(dive ? t("Pick a teal tile. Grab stars. Avoid red urchins.",
                        "청록색 칸을 골라 별을 모으고 성게를 피하세요.")
                    : t("Flip two shells. Find all six pairs.",
                        "조개를 두 개씩 뒤집어 여섯 쌍을 찾으세요."),
               361);
    }
    if (s.grow &&
        (g.ended || (!g.step && g.first < 0 && g.tries == reefBegin(g.mode, 1, s.harbor.data()).tries)))
        c.button(ReefGear, t("Play gear  ›", "놀이 장비  ›"), 14, 417, 340, 38);
    break;
}
