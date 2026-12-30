int previewStage = 0, previewTheme = 0, podSelection = 0, adoptSpecies = 0;
std::string adoptName;
Page beforeXP = Page::GrowthDetails;
Page beforeEvolution = Page::Profile, beforePod = Page::Profile, beforeBadges = Page::GrowthDetails;
std::string stageLabel(int i, int kind = -1) const {
    return growth_title(kind < 0 ? s.kind : kind, i, s.ko);
}
std::string markSummary(const Profile &p) const {
    auto marks = p.markingProgress();
    if (!marks.remaining)
        return t("3/3 markings  ·  Foam, Current, Moonlight", "무늬 3/3  ·  물거품, 물결, 달빛");
    std::string name = seaMarkName(marks.count, s.ko);
    std::string count = std::to_string(marks.count) + "/3", xp = std::to_string(marks.remaining);
    if (s.ko) return "무늬 " + count + "  ·  " + name + "까지 " + xp + " XP";
    return count + " markings  ·  " + xp + " XP to " + name;
}
std::string themeLabel(int i) const {
    static const char *en[] = {"Ocean", "Abyss", "Arctic", "Coral", "Cosmic", "Spectral"};
    static const char *ko[] = {"대양", "심연", "북극", "산호", "우주", "유령"};
    return t(en[i], ko[i]);
}
std::string daysTogether(const Profile &p) const {
    int days = p.ageInDays(s.today.date);
    if (s.ko) return "함께한 지 " + std::to_string(days) + "일";
    return std::to_string(days) + (days == 1 ? " day together" : " days together");
}
std::string memorySummary(const Profile &p) const {
    auto text = daysTogether(p);
    switch (schoolAnniversary(p.ageInDays(s.today.date))) {
        case 1: return text + t(" · Double beat", " · 두 번의 꼬리질");
        case 2: return text + t(" · Long glide", " · 긴 활강");
        case 3: return text + t(" · Ripple", " · 잔물결");
        default: return text;
    }
}
std::string memoryMilestones(const Profile &p) const {
    std::string text;
    if (p.firstEvolutionDay) {
        auto day = std::to_string(p.firstEvolutionDay);
        text = s.ko ? day + "일째 첫 진화" : "First evolution on day " + day;
    }
    if (p.maxLevelDay) {
        if (!text.empty()) text += " · ";
        auto day = std::to_string(p.maxLevelDay);
        text += s.ko ? day + "일째 100레벨 달성" : "Lv. 100 on day " + day;
    }
    return text.empty() ? daysTogether(p) : text;
}
std::string visitLabel(int slot) const {
    int n = s.visitDays(slot);
    if (n <= 0) return "";
    return std::to_string(n) + (s.ko ? "일" : n == 1 ? " day" : " days");
}
std::string profileColor(int color) const {
    const char *en[] = {"Natural", "Jade",   "Lilac",  "Coral", "Glacier",
                        "Lagoon",  "Sunset", "Aurora", "Honey", "Midnight"};
    const char *ko[] = {"기본", "비취", "라일락", "산호", "빙하",
                        "라군", "노을", "오로라", "꿀빛", "한밤"};
    return t(en[color], ko[color]);
}
std::string modeLabel(int mode) const {
    const char *en[] = {"Natural growth", "Compact growth", "Fixed size", "Forever baby"};
    const char *ko[] = {"자연스럽게 성장", "작게 성장", "크기 고정", "항상 새끼 고래"};
    return t(en[mode], ko[mode]);
}
void portrait(Image &im, const Profile &p, int x, int y, double scale, int skin = -1) const {
    Pose pose{};
    pose.power = 1;
    pose.fin = .25 * std::sin(swim.phase);
    Color pixels[112 * 60];
    uint8_t mask[112 * 60];
    swimmer(pixels, mask, &pose, swim.phase, p.species, 0, p.stage(), p.route, p.dye, p.hat, -1, p.seed,
            s.accent(), skin < 0 ? s.skin : skin, p.markingProgress().count);
    blit(im, pixels, 112, 60, x, y, scale);
}
