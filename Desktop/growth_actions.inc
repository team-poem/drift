if (id == Back) {
    switch (page) {
    case Page::Evolution:
        show(beforeEvolution);
        return;
    case Page::Pod:
        show(beforePod);
        return;
    case Page::Achievements:
        show(beforeBadges);
        return;
    case Page::Adopt:
        show(Page::Pod);
        return;
    case Page::XPGuide:
        show(Page::XPDetails);
        return;
    case Page::XPDetails:
        show(beforeXP);
        return;
    case Page::Journey:
        show(Page::GrowthDetails);
        return;
    case Page::ColorPicker:
    case Page::GrowthSizes:
    case Page::SpeciesPicker:
    case Page::GrowthMore:
        show(Page::EditProfile);
        return;
    case Page::GrowthDetails:
    case Page::EditProfile:
        show(Page::Profile);
        return;
    default:
        break;
    }
}
if (id >= GrowthDetails && id < 500) {
    if (!s.grow && id != Evolution && id != CurrentStage && id != EditProfile && id != SpeciesPicker &&
        id != ProfileColor && !(id >= ProfileColorID && id < ProfileColorID + 5) &&
        !(id >= StageID && id < StageID + 6) && !(id >= ThemeID && id < ThemeID + 6))
        return;
    if (id >= StageID && id < StageID + 6) {
        previewStage = id - StageID;
        return;
    }
    if (id >= ThemeID && id < ThemeID + 6) {
        previewTheme = id - ThemeID;
        return;
    }
    if (id >= AdoptSpeciesID && id < AdoptSpeciesID + 6) {
        adoptSpecies = id - AdoptSpeciesID;
        return;
    }
    if (id >= ProfileColorID && id < ProfileColorID + 10) {
        int color = id - ProfileColorID;
        if (color < 5) {
            s.skin = color;
            if (s.grow) {
                s.active().dye = 0;
                s.harbor[SeaSkin] = 0;
            }
        } else if (s.owned & (1 << color)) {
            s.active().dye = color - 4;
            s.harbor[SeaSkin] = 0;
        } else
            return;
        swim.makeIcon(s);
        save();
        return;
    }
    if (id >= GrowthModeID && id < GrowthModeID + 4) {
        s.growthMode = id - GrowthModeID;
        swim.makeIcon(s);
        save();
        return;
    }
    switch (id) {
    case EditProfile:
        show(Page::EditProfile);
        return;
    case GrowthMore:
        show(Page::GrowthMore);
        return;
    case SpeciesPicker:
        show(Page::SpeciesPicker);
        return;
    case GrowthDetails:
        show(Page::GrowthDetails);
        return;
    case XPDetails:
        beforeXP = page == Page::TokenChart ? Page::TokenChart : Page::GrowthDetails;
        show(Page::XPDetails);
        return;
    case XPGuide:
        show(Page::XPGuide);
        return;
    case Journey:
        show(Page::Journey);
        return;
    case Achievements:
        beforeBadges = page;
        show(Page::Achievements);
        return;
    case Evolution:
        beforeEvolution = page;
        previewStage = s.active().pending() ? s.active().nextStage() : s.active().stage();
        previewTheme = s.active().route;
        show(Page::Evolution);
        return;
    case Pod:
        beforePod = page;
        podSelection = s.index;
        show(Page::Pod);
        return;
    case Adopt:
        if (!s.canAdopt()) return;
        adoptName.clear();
        adoptSpecies = 0;
        show(Page::Adopt);
        return;
    case AdoptName: {
        auto value = host.promptName(adoptName, s.ko);
        if (!value.empty()) adoptName = value;
        return;
    }
    case AdoptNow:
        if (!s.adopt(adoptName, adoptSpecies)) return;
        podSelection = s.index;
        swim.cancelPlay();
        swim.showXP = 0;
        show(Page::Pod);
        break;
    case PreviousWhale:
    case NextWhale:
        podSelection = (podSelection + (id == NextWhale ? 1 : -1) + int(s.pod.size())) % s.pod.size();
        return;
    case SelectWhale:
        if (podSelection == s.index || !s.select(podSelection)) return;
        swim.cancelPlay();
        swim.showXP = 0;
        break;
    case SwimTogether:
        if (podSelection == s.index || podSelection < 0 || podSelection >= int(s.pod.size())) return;
        s.partner = s.partner == podSelection ? -1 : podSelection;
        break;
    case Rename:
        if (!s.rename(host.promptName(s.active().name, s.ko))) return;
        break;
    case ProfileColor:
        show(Page::ColorPicker);
        return;
    case GrowthMode:
        show(Page::GrowthSizes);
        return;
    case AutoEvolve:
        s.autoEvolve = !s.autoEvolve;
        s.advance();
        break;
    case Markings:
        s.tint = !s.tint;
        break;
    case QuietEvolution:
        s.quietEvolution = !s.quietEvolution;
        if (s.quietEvolution) {
            s.levelUp = s.evolved = false;
            swim.spark = 0;
        }
        break;
    case ProfileTotals:
        s.showTotals = !s.showTotals;
        break;
    case ProfileMix:
        s.showMix = !s.showMix;
        break;
    case SaveCard:
        exportCard();
        return;
    case CurrentStage:
        previewStage = s.active().stage();
        previewTheme = s.active().route;
        return;
    case ApplyTheme: {
        auto before = s.active().stage();
        if (!s.evolve(previewStage, previewTheme)) return;
        previewStage = s.active().stage();
        previewTheme = s.active().route;
        messageFor(before == previewStage ? t("Theme applied", "테마를 바꿨어요.")
                                          : (s.ko ? stageLabel(previewStage) + " 단계로 진화했어요."
                                                  : "Evolved into " + stageLabel(previewStage)));
        break;
    }
    default:
        return;
    }
    swim.makeIcon(s);
    save();
    return;
}
