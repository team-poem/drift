import AppKit

extension MenuSheet {
  private var focusLengths: [Int] { [5, 15, 25, 50] }
  func lifeControls() {
    switch route {
    case .whale:
      link(tr("Edit", "편집")) { $0.open(.edit) }
      control("feed", tr("Feed", "먹이 주기"), 17, 161, 150, 35, .accent, symbol: "fish") { $0.play(1) }
      control("jump", tr("Jump", "점프"), 177, 161, 150, 35, .button, symbol: "water.waves") {
        $0.play(2)
      }
      if app.growing {
        let xp =
          w.pending
          ? tr("Evolve now", "진화 가능")
          : tr("+\(number(j.dailyXP)) XP today", "오늘 +\(number(j.dailyXP)) XP")
        row("growth", MenuPage.growth.title, xp, 222) { $0.open(.growth) }
        row(
          "shop", MenuPage.shop.title, tr("\(number(j.pearls)) pearls", "진주 \(number(j.pearls))개"),
          263
        ) { $0.open(.shop) }
        row("pod", MenuPage.pod.title, j.memorySummary, 304) { $0.open(.pod) }
      } else {
        control("startGrowth", startTitle, 17, 213, 310, 37, .primary) { $0.startGrowth() }
        row("preview", tr("Preview growth stages", "성장 미리보기"), "", 278) { $0.app.showLog(1) }
      }
    case .growth:
      link(tr("XP details", "XP 상세")) { $0.open(.milestones) }
      control("journal", tr("Journey", "여정"), 14, 54, 316, 100, .hit, detail: app.levelSummary) {
        $0.open(.journal)
      }
      if let m = app.moveList.first(where: { $0.level > w.level }) {
        row("nextMove", local(m.name), "Lv. \(m.level)", 204, 35, icon: "sparkles") {
          $0.open(.play)
        }
      } else {
        row("moves", tr("All moves learned", "모든 동작을 배웠어요"), "", 204, 35, icon: "sparkles") {
          $0.open(.play)
        }
      }
      let level = Journey.milestones[w.nextStage]
      row(
        "evolution", w.pending ? tr("Evolve", "진화하기") : tr("Evolution", "진화"),
        stageName(w.nextStage, w.species) + "  ·  Lv. \(level)", 244, 36, icon: "water.waves",
        highlight: w.pending
      ) { $0.app.showLog(1) }
      control("journalButton", MenuPage.journal.title, 17, 279, 149, 37, .button, symbol: "book") {
        $0.open(.journal)
      }
      control("play", MenuPage.play.title, 177, 279, 150, 37, .button, symbol: "gamecontroller") {
        $0.open(.play)
      }
    case .pod:
      link(tr("Manage", "관리")) { $0.app.showLog(3) }
      control("current", w.name, 14, 82, 316, 64, .hit, detail: app.levelSummary) {
        $0.app.showLog(3)
      }
      row(
        "adopt", tr("Adopt a calf", "새끼 고래 입양"), j.canAdopt ? tr("Adopt", "입양하기") : "Lv. 50", 190,
        42, arrow: j.canAdopt ? "chevron.right" : "lock.fill"
      ) { $0.app.showLog(3) }
      control(
        "friends", tr("Find friends on the map", "지도에서 친구 찾기"), 17, 279, 310, 37, .button,
        symbol: "map"
      ) { $0.open(.map) }
    case .play:
      link(tr("How to play", "놀이 방법")) { $0.open(.techniques) }
      control(
        "rings", app.game == 7 ? tr("Stop", "종료") : tr("Start · 30s", "시작 · 30초"), 21, 113, 109, 30,
        .primary
      ) { $0.play(7) }
      control(
        "hunt", app.game == 6 ? tr("Stop hunt", "사냥 종료") : tr("Fish Hunt · 20s", "먹이 사냥 · 20초"),
        138, 113, 133, 30, .button
      ) { $0.play(6) }
      row(
        "signature", local(signatureName(app.kind)), speciesName(app.kind), 177, 38,
        icon: "water.waves", arrow: "play.fill"
      ) { $0.play(4) }
      let food = habitatFoodName(app.habitat)
      row(
        "drop", tr("Drop " + food.lowercased(), food + " 떨어뜨리기"), regionName(app.habitat), 216, 38,
        icon: "food", arrow: "play.fill"
      ) { $0.play(5) }
      let moves = app.moveList
      let unlocked = app.growing ? moves.filter { $0.level <= w.level }.count : 0
      row(
        "moves", tr("Moves", "배운 동작"), app.growing ? "\(unlocked) / \(moves.count)" : startTitle,
        255, 38, icon: "sparkles", arrow: "chevron.down"
      ) { sheet in
        guard sheet.app.growing else {
          sheet.open(.whale)
          return
        }
        sheet.pick(
          "moves", moves.map { "Lv. \($0.level)    " + local($0.name) }, -1, available: unlocked
        ) { menu, index in
          menu.app.popover?.close()
          menu.app.performMove(index + 1)
        }
      }
      if app.game == 3 {
        control("hearts", tr("Stop Hearts", "하트 놀이 종료"), 17, 280, 310, 38, .accent, symbol: "stop.fill") {
          $0.play(3)
        }
      } else {
        control("moreGames", MenuPage.moreGames.title, 17, 280, 310, 38, .button, symbol: "gamecontroller") {
          $0.open(.moreGames)
        }
      }
    case .moreGames:
      row("dive", tr("Deep dive", "심해 잠수"), tr("Dodge urchins", "성게 피하기"),
          104, 44, icon: "arrow.down", arrow: "play.fill") { $0.startReef(1) }
      row("pairs", tr("Shell pairs", "조개 짝맞추기"), tr("Match six pairs", "여섯 쌍 찾기"),
          150, 44, icon: "square.grid.2x2", arrow: "play.fill") { $0.startReef(2) }
      row(
        "hearts", tr("Hearts", "하트 놀이"), tr("20s", "20초"), 254, 44,
        icon: "heart.fill", arrow: "play.fill"
      ) { $0.play(3) }
    case .focus:
      for (i, m) in focusLengths.enumerated() {
        control(
          "minutes\(m)", tr("\(m) min", "\(m)분"), 21 + 75.5 * Double(i), 176, 75, 34, .segment,
          highlight: nav.minutes == m, enabled: app.deadline == 0
        ) { $0.nav.minutes = m }
      }
      control(
        "startTimer", app.deadline > 0 ? tr("Cancel timer", "타이머 취소") : tr("Start focus", "집중 시작"),
        20, 270, 304, 42, .primary
      ) { sheet in
        sheet.app.setTimer(minutes: sheet.app.deadline > 0 ? 0 : sheet.nav.minutes)
      }
    case .guide:
      settingRow("fish", 342)
      if app.growing {
        let all = j.equippedCompanions.count == j.discoveries.count
        if !j.discoveries.isEmpty {
          link(all ? tr("Clear all", "모두 해제") : tr("Select all", "모두 선택")) { sheet in
            sheet.j.setAllCompanions(!all)
            sheet.app.refreshJourney()
          }
        }
      } else {
        link(j.hasStarted ? tr("Resume", "성장 재개") : tr("Start", "키우기 시작")) { $0.startGrowth() }
      }
      let discovered = j.discoveries
      for (i, k) in Journey.discoveryOrder.enumerated() {
        let found = discovered.contains(k)
        let joined = j.equippedCompanions.contains(k)
        let days = j.visitLabel(i)
        let detail = regionName(i) + (days.isEmpty ? "" : " · " + days)
        let button = row(
          "friend\(i)", creatureName(k), found ? detail : discoveryRequirement(i),
          115 + Double(i) * 31, 30, icon: found ? "buddy:\(k)" : "lock.fill",
          arrow: found ? (joined ? "checkmark.circle" : "plus.circle") : "",
          highlight: joined, enabled: found && app.growing
        ) { sheet in
          sheet.j.toggleCompanion(k)
          sheet.app.refreshJourney()
        }
        if found && app.growing {
          let action = joined ? tr("Dismiss", "동행 해제") : tr("Swim together", "함께 수영")
          button.toolTip = creatureName(k) + " · " + action
          button.setAccessibilityLabel(creatureName(k) + ", " + detail + ", " + action)
          button.setAccessibilityValue(joined ? 1 : 0)
        }
      }
    default: break
    }
  }
  func drawLife() {
    switch route {
    case .whale:
      let subtitle =
        app.growing
        ? stageName(w.stage, w.species) + "  ·  " + regionName(app.habitat)
        : tr("Growth off", "성장 꺼짐")
      let wrap = app.growing && measure(subtitle, 12) > 164
      drawSwimmerName(
        app.growing ? w.name : speciesName(app.kind),
        CGRect(x: 20, y: wrap ? 39 : 44, width: 164, height: wrap ? 30 : 34), 21, .white)
      if wrap {
        line(stageName(w.stage, w.species), 21, 76, 12, .medium, rgb(0xd7efff), 0, 164)
        line(regionName(app.habitat), 21, 92, 12, .medium, rgb(0xd7efff), 0, 164)
      } else {
        line(subtitle, 21, 85, 12, .medium, rgb(0xd7efff), 0, 164)
      }
      drawIcon(whale, .init(x: 251, y: 74), 126)
      if app.growing {
        let nature = String(cString: oceanName(w.seed, DriftLanguage.korean ? 1 : 0))
        line("Lv. \(w.level)  ·  " + nature, 21, 110, 12, .bold, mint, 0, 177)
        line(xp, 323, 110, 12, .medium, .white, 1)
        levelMeter(.init(x: 21, y: 124, width: 302, height: 5), w, app.rewards.visible(at: now()))
        divider(242)
        divider(283)
      } else {
        hint(tr("Growth unlocks the shop, moves and maps.", "키우기를 시작하면 상점과 동작, 지도가 열려요."), 310)
      }
    case .growth:
      line("Lv. \(w.level)", 21, 78, 23, .bold, ink)
      line(xp + "    ›", 323, 79, 14, .semibold, teal, 1)
      meterBar(
        .init(x: 21, y: 101, width: 302, height: 7), Double(w.levelXP) / Double(max(w.nextXP, 1)),
        teal)
      let rest = number(w.nextXP - w.levelXP)
      line(
        w.level == 100
          ? tr("Max level", "최고 레벨")
          : tr("\(rest) XP to level \(w.level+1)", "레벨 \(w.level+1)까지 \(rest) XP"), 21, 130, 12,
        .medium, sub)
      line(
        tr("+\(number(j.dailyXP)) XP today", "오늘 +\(number(j.dailyXP)) XP"), 323, 130, 12,
        .semibold, teal, 1)
      divider(154)
      line(tr("Next goals", "다음 목표"), 21, 175, 12, .semibold, sub)
      divider(223)
    case .pod:
      line(tr("Active whale", "키우는 고래"), 21, 72, 12, .medium, sub)
      let days = j.visitLabel(7, partner: app.partner)
      if !days.isEmpty {
        let name = j.pod[app.partner].name
        line(name + " · " + days, 323, 72, 12, .medium, teal, 1, 194)
      }
      drawIcon(whale, .init(x: 68, y: 113), 98)
      drawSwimmerName(w.name, CGRect(x: 135, y: 84, width: 170, height: 35), 16, ink)
      line("Lv. \(w.level)  ·  " + speciesName(app.kind), 135, 127, 12, .medium, sub, 0, 182)
      glyph("chevron.right", 319, 111, 11, sub)
      divider(157)
      hint(
        j.canAdopt
          ? tr("Choose your next calf in Manage.", "관리에서 새끼 고래의 이름과 종류를 골라 보세요.")
          : tr("Reach level 50 with any whale to adopt a calf.", "한 마리라도 레벨 50에 도달하면 입양할 수 있어요."),
        225)
      let moments = j.memoryMilestones
      hint(moments.isEmpty ? tr("Choose a friend in the field guide.", "도감에서 동행할 친구를 골라 보세요.") : moments, 252)
    case .play:
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current?.cgContext.translateBy(x: 0, y: 48)
      reef(110)
      line(tr("Bubble slalom", "버블 슬라럼"), 21, 23, 17, .bold, .white)
      let best = app.prefs.integer(forKey: "bestSlalom")
      line(tr("Best \(best)", "최고 \(best)"), 215, 23, 12, .bold, .white, 1, 75)
      line(
        tr("Swim through the gold center", "커서로 고래를 이끌어 금색 중심을 지나세요"), 21, 47, 11, .medium, .white,
        0, 210)
      drawIcon(whale, .init(x: 279, y: 45), 94)
      NSGraphicsContext.restoreGraphicsState()
      for y in [196.0, 235] { divider(y) }
    case .moreGames:
      line(tr("In this window", "창 안에서 놀기"), 21, 68, 12, .semibold, sub)
      divider(127)
      hint(tr("Play at your own pace. There’s no timer.", "시간 제한 없이 천천히 즐겨 보세요."), 185)
      divider(201)
      line(tr("On your desktop", "화면에서 놀기"), 21, 219, 12, .semibold, sub)
      hint(tr("Let your whale catch the pointer.", "고래가 포인터를 따라잡도록 이끌어 주세요."), 293)
    case .focus:
      let time = app.deadline > 0 ? app.clockText : String(format: "%02d:00", nav.minutes)
      line(time, 172, 100, 41, .bold, ink, 0.5)
      hint(
        tr(
          "Focus pauses auto-feeding and nearby life.",
          "집중하는 동안 자동 먹이와 주변 생물이 잠시 쉬어요."), 144)
      tile(.init(x: 19, y: 174, width: 306, height: 38), 10, rule)
      if app.growing {
        line(
          j.focusToday < 3
            ? tr("Finish for +40 XP", "완료하면 +40 XP") : tr("Daily XP goal reached", "오늘의 집중 보상 완료"),
          21, 247, 12, .medium, sub)
        line(
          tr("Today  \(j.focusToday) / 3", "오늘 \(j.focusToday) / 3회"), 323, 247, 12, .medium, sub, 1
        )
      }
    case .guide:
      let joined = j.equippedCompanions.count
      let count = "\(joined) / \(j.discoveries.count)"
      let label = tr("Selected  ", "선택됨  ")
      line(label + count, 21, 64, 13, .semibold, teal)
      let km = j.distanceKM.formatted(.number.precision(.fractionLength(0...2)))
      line("Lv. \(j.bestLevel)  ·  \(km) km", 323, 64, 12, .semibold, ink, 1, 170)
      let hint =
        app.growing
        ? (app.partner >= 0
          ? tr("Your second whale has priority.", "두 번째 고래가 친구보다 먼저 동행해요.")
          : tr("Idle time  ·  1 at 3s, 2 at 10s, 3 at 20s, all at 40s", "쉴 때 3초, 10초, 20초에 한 마리씩, 40초엔 모두 와요."))
        : tr("Enable growth to swim with your friends.", "고래 키우기를 켜면 친구들이 함께 헤엄쳐요.")
      line(hint, 21, 85, 11.5, .medium, sub, 0, 304)
      divider(97)
      divider(320)
      let sightings = "\(j.sightingCount)/\(Journey.regions.count)"
      let nearby = app.prefs.integer(forKey: "fish") != 2
      let tip = encounterHint(
        app.growing ? 1 : 0, nearby ? 1 : 0, joined == 0 && app.partner < 0 ? 1 : 0)
      let detail = j.sighting(in: j.activeRegion)
        ?? String(cString: DriftLanguage.korean ? tip.koName : tip.name)
      self.hint(tr("Sightings \(sightings)", "발견 \(sightings)") + "  ·  " + detail, 369)
    default: break
    }
  }
}
