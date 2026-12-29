import AppKit

class DeckPage: NSView {
  unowned let app: SwiftWhale
  var dark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
  var ink: NSColor { rgb(dark ? 0xf6faff : 0x132d45) }
  var sub: NSColor { rgb(dark ? 0xb2c7dd : 0x52687e) }
  var teal: NSColor { rgb(dark ? 0x63e6d4 : 0x007568) }
  var card: NSColor { rgb(dark ? 0x1d2c3e : 0xffffff) }
  var bg: NSColor { rgb(dark ? 0x111d2b : 0xeef3f7) }
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 507))
  }
  @discardableResult func button(
    _ title: String, _ action: Selector, _ x: Double, _ y: Double, _ width: Double, _ tag: Int = 0
  ) -> NSButton {
    let b = NSButton(title: title, target: self, action: action)
    b.tag = tag
    b.font = .systemFont(ofSize: 12, weight: .medium)
    b.frame = CGRect(x: x, y: y, width: width, height: 33)
    addSubview(b)
    return b
  }
  func update() { needsDisplay = true }
  @objc func playAction(_ button: NSButton) {
    app.popover?.close()
    app.play(button.tag)
  }
  @objc func customize() {
    if let host = superview as? DriftTabs { host.open(.bar) } else { app.barOptions() }
  }
}

final class TokenPage: DeckPage {
  let period = NSSegmentedControl(
    labels: [tr("Today", "오늘"), tr("Last 60s", "최근 60초"), tr("Since launch", "실행 후")],
    trackingMode: .selectOne, target: nil,
    action: nil)
  var connect: NSButton!
  var cursor = CGPoint.zero
  required init?(coder: NSCoder) { nil }
  override init(_ app: SwiftWhale) {
    super.init(app)
    period.frame = CGRect(x: 13, y: 147, width: 334, height: 29)
    period.segmentDistribution = .fillEqually
    period.selectedSegment = 0
    period.font = .systemFont(ofSize: 12)
    period.target = self
    period.action = #selector(change)
    addSubview(period)
    connect = button("", #selector(sources), 10, 461, 110)
    _ = button(tr("Drop food", "먹이 떨어뜨리기"), #selector(playAction(_:)), 121, 461, 105, 5)
    _ = button(tr("Menu bar…", "메뉴 막대…"), #selector(customize), 228, 461, 122)
    addTrackingArea(
      NSTrackingArea(
        rect: bounds,
        options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil))
    update()
  }
  @objc func sources() {
    if let host = superview as? DriftTabs { host.open(.sources) } else { app.showLog(4) }
  }
  @objc func change() {
    (superview as? DriftTabs)?.period = period.selectedSegment
    needsDisplay = true
  }
  override func mouseMoved(with event: NSEvent) {
    cursor = convert(event.locationInWindow, from: nil)
    needsDisplay = true
  }
  override func mouseExited(with event: NSEvent) {
    cursor = .zero
    needsDisplay = true
  }
  override func update() {
    connect.title = tr("AI tools…", "AI 도구…")
    needsDisplay = true
  }
  override func draw(_ rect: NSRect) {
    let flow = app.pulse
    let j = app.journey
    let enabled = app.monitoringAI ? app.sources : []
    tile(bounds, 0, bg)
    sky(
      CGRect(x: 0, y: 0, width: 360, height: 139), route: app.lookState.route,
      region: app.growing ? app.habitat : nil)
    let tint = rgb(0x80f2d5)
    caption(app.growing ? tr("NEW TOKENS TODAY", "오늘 사용한 새 토큰") : tr("SINCE LAUNCH", "앱 실행 후"), 18, 11, 10, .bold, tint)
    headline(UsagePulse.compact(app.growing ? j.newToday : flow.session), CGRect(x: 17, y: 25, width: 199, height: 34), 25, .white)
    caption(
      tr("60s    ", "60초    ") + UsagePulse.compact(flow.minute), 341, 13, 12, .semibold, .white,
      true)
    caption(
      tr("1h    ", "1시간    ") + UsagePulse.compact(flow.hour), 341, 32, 12, .semibold, .white, true)
    let series = flow.history
    let peak = max(1, series.max() ?? 0)
    let hovering = CGRect(x: 18, y: 53, width: 324, height: 54).contains(cursor)
    let index = min(59, max(0, Int((cursor.x - 18) / 5.4)))
    for (i, n) in series.enumerated() {
      let h = max(2, 44 * Double(n) / Double(peak))
      tile(
        CGRect(x: 18 + 5.4 * Double(i), y: 103 - h, width: 3.9, height: h), 1.7,
        hovering && i == index ? .white : tint.withAlphaComponent(n == 0 ? 0.29 : 1))
    }
    let info: String
    if hovering {
      info = tr(
        "\(59-index)s ago   ·   \(UsagePulse.compact(series[index])) new tokens",
        "\(59-index)초 전   ·   새 토큰 \(UsagePulse.compact(series[index]))개")
    } else if !app.growing {
      info = tr("Tracking without growth earns no XP", "성장이 꺼져 있을 때는 XP가 쌓이지 않아요")
    } else if enabled.isEmpty {
      info = tr("Choose AI tools to start tracking on this Mac", "이 Mac에서 집계할 AI 도구를 선택하세요")
    } else if let e = flow.latest {
      let age =
        e.age < 60
        ? tr("\(Int(e.age))s", "\(Int(e.age))초") : tr("\(Int(e.age/60))m", "\(Int(e.age/60))분")
      info = tr(
        "\(local(e.provider))   +\(UsagePulse.compact(e.fresh))   ·   \(age) ago",
        "\(local(e.provider))   +\(UsagePulse.compact(e.fresh))   ·   \(age) 전")
    } else {
      info = tr("Waiting for usage from your connected tools", "연결한 도구의 사용 기록을 기다리는 중")
    }
    if !hovering && !enabled.isEmpty && app.growing {
      let goal: String
      if let n = j.tokensUntilXP {
        goal =
          j.newToday == 0
          ? tr("First token   +50 XP", "첫 토큰   +50 XP")
          : tr(
            "\(UsagePulse.compact(n)) \(n == 1 ? "token" : "tokens") to +1 XP", "토큰 \(UsagePulse.compact(n))개 더 쓰면 +1 XP")
      } else {
        goal = tr("Daily token XP limit", "오늘 토큰 XP 한도 도달")
      }
      let latest = flow.latest == nil ? tr("Waiting for tokens", "토큰 대기 중") : info
      headline(latest, CGRect(x: 18, y: 111, width: 181, height: 17), 11, .white)
      caption(goal, 341, 111, 11, .semibold, tint, true)
    } else {
      caption(info, 18, 111, 11, .semibold, .white)
    }
    let totals = [j.today, flow.minuteByProvider, flow.sessionByProvider][period.selectedSegment]
    let maximum = max(1, totals.values.max() ?? 0)
    tile(CGRect(x: 12, y: 181, width: 336, height: 211), 14, card)
    for (i, key) in AIUsage.allProviders.enumerated() {
      let y = 191.0 + Double(i) * 25.5
      let c = rgb(providerColor(key))
      let n = totals[key] ?? 0
      let source = AIUsage.source(for: key, enabled: enabled)
      let watching = enabled.contains(source)
      let status = app.usage[source]?.isWatching == true ? "0" : tr("Unavailable", "사용 불가")
      tile(CGRect(x: 25, y: y + 4, width: 8, height: 8), 4, c)
      caption(local(key), 41, y, 12, .medium, watching || n > 0 ? ink : sub)
      tile(CGRect(x: 129, y: y + 6, width: 86, height: 5), 2.5, sub.withAlphaComponent(0.13))
      if n > 0 {
        tile(
          CGRect(x: 129, y: y + 6, width: max(4, 86 * Double(n) / Double(maximum)), height: 5), 2.5,
          c)
      }
      caption(
        n > 0 ? UsagePulse.compact(n) : watching ? status : tr("Off", "꺼짐"), 333, y, 12, .semibold,
        n > 0 ? ink : sub,
        true)
    }
    let excluded =
      period.selectedSegment == 2
      ? tr(
        "\(UsagePulse.compact(flow.sessionCached)) cached reads since launch",
        "실행 후 캐시 읽기 \(UsagePulse.compact(flow.sessionCached))개")
      : tr("\(UsagePulse.compact(j.cachedToday)) cached reads today", "오늘 캐시 읽기 \(UsagePulse.compact(j.cachedToday))개")
    caption(excluded + tr(" excluded", " 제외"), 26, 371, 10, .medium, sub)
    let threshold = app.threshold
    let next = threshold > 0 ? threshold - j.newToday % threshold : 0
    let status: String
    if !app.growing && app.monitoringAI {
      status = tr("Growth paused", "성장 일시 정지")
    } else if enabled.isEmpty {
      status = tr("No tools connected", "연결한 도구 없음")
    } else if threshold == 0 {
      status = tr("Automatic drops off", "자동 먹이 꺼짐")
    } else if !app.feedingEnabled {
      status = tr("Drops paused", "먹이 일시 정지")
    } else if app.game == 5 && app.bait.automatic {
      status = tr("Food in the water", "먹이 추적 중")
    } else if app.bait.pending != nil {
      status = tr("Waiting for a quiet moment", "작업이 끝나길 기다리는 중")
    } else {
      status = tr("\(UsagePulse.compact(next)) tokens to go", "토큰 \(UsagePulse.compact(next))개 남음")
    }
    caption(tr("Next drop", "다음 먹이"), 20, 403, 12, .bold, ink)
    caption(status, 340, 403, 12, .medium, teal, true)
    meterBar(
      CGRect(x: 20, y: 424, width: 320, height: 6),
      app.growing && threshold > 0 && !enabled.isEmpty
        ? app.bait.pending == nil && !app.bait.automatic ? 1 - Double(next) / Double(threshold) : 1
        : 0, teal)
    if app.growing && !enabled.isEmpty && threshold > 0 {
      let gold = rgb(dark ? 0xffd168 : 0x975600)
      let caught = j.catchesToday
      let award = tr("Next auto catch   +\(j.nextCatchXP) XP", "자동 먹이 보너스   +\(j.nextCatchXP) XP")
      caption(award, 20, 437, 11, .semibold, gold)
      for i in 0..<Journey.fullBonusCatches {
        tile(
          CGRect(x: 204 + 12 * i, y: 441, width: 8, height: 8), 4,
          i < caught ? gold : sub.withAlphaComponent(0.28))
      }
      let count =
        caught < Journey.fullBonusCatches
        ? tr(
          "\(caught) / \(Journey.fullBonusCatches) today",
          "오늘 \(caught) / \(Journey.fullBonusCatches)") : tr("\(caught) today", "오늘 \(caught)회")
      caption(count, 340, 437, 11, .medium, sub, true)
    } else {
      caption(
        tr("New tokens earn XP, food and pearls.", "새 토큰으로 XP, 먹이, 진주를 얻어요."), 20, 437, 11,
        .regular, sub)
    }
  }
}

final class PlayPage: DeckPage {
  var start: NSButton!, hearts: NSButton!, special: NSButton!, drop: NSButton!
  private var foodRegion = -1
  let moves = NSPopUpButton()
  required init?(coder: NSCoder) { nil }
  override init(_ app: SwiftWhale) {
    super.init(app)
    special = button(local(signatureName(app.kind)), #selector(playAction(_:)), 17, 106, 163, 4)
    drop = button("", #selector(playAction(_:)), 181, 106, 162, 5)
    // The two controls sit on dark water under both system appearances.
    special.appearance = NSAppearance(named: .darkAqua)
    drop.appearance = special.appearance
    start = button(tr("Start Fish Hunt", "먹이 사냥 시작"), #selector(playAction(_:)), 20, 264, 193, 6)
    hearts = button(tr("Hearts", "하트 놀이"), #selector(playAction(_:)), 214, 264, 126, 3)
    moves.frame = CGRect(x: 20, y: 358, width: 320, height: 28)
    moves.font = .systemFont(ofSize: 12)
    moves.target = self
    moves.action = #selector(choose)
    moves.addItem(withTitle: tr("Choose a move…", "동작 선택…"))
    for m in app.moveList { moves.addItem(withTitle: "Lv. \(m.level)    \(local(m.name))") }
    moves.menu?.autoenablesItems = false
    addSubview(moves)
    button(tr("Choose species…", "종류 선택…"), #selector(speciesSettings), 10, 461, 176)
    button(tr("Menu bar & food…", "메뉴 막대 및 먹이…"), #selector(customize), 187, 461, 163)
    update()
  }
  override func update() {
    special.title = local(signatureName(app.kind))
    if foodRegion != app.habitat {
      foodRegion = app.habitat
      let food = habitatBaitIcon(foodRegion)
      food.size = NSSize(width: 22, height: 22)
      drop.image = food
      drop.imagePosition = .imageLeading
      let name = habitatFoodName(foodRegion)
      drop.title = tr("Drop " + name.lowercased(), name + " 떨어뜨리기")
    }
    start.title =
      app.game == 6 ? tr("Stop Fish Hunt", "먹이 사냥 종료") : tr("Start Fish Hunt", "먹이 사냥 시작")
    hearts.title = app.game == 3 ? tr("Stop Hearts", "하트 놀이 종료") : tr("Hearts", "하트 놀이")
    moves.isEnabled = app.growing
    for (i, item) in app.moveList.enumerated() {
      moves.item(at: i + 1)?.isEnabled = app.growing && app.journey.whale.level >= item.level
    }
    needsDisplay = true
  }
  @objc func choose() {
    let move = moves.indexOfSelectedItem
    if move == 0 { return }
    app.popover?.close()
    app.performMove(move)
  }
  @objc func speciesSettings() {
    if let host = superview as? DriftTabs { host.open(.edit) } else { app.options() }
  }
  override func draw(_ rect: NSRect) {
    tile(bounds, 0, bg)
    sky(
      CGRect(x: 0, y: 0, width: 360, height: 150), route: app.lookState.route,
      region: app.growing ? app.habitat : nil)
    caption(tr("SIGNATURE MOVE", "고유 동작"), 20, 17, 10, .bold, rgb(0x85edd9))
    caption(speciesName(app.kind), 20, 35, 19, .bold, .white)
    let moves = [
      tr("Twist into a splash", "몸을 비틀며 뛰어올라요"), tr("Strike the water", "꼬리로 수면을 내리쳐요"),
      tr("Dive into a whirlpool", "소용돌이 속으로 잠수해요"),
      tr("Spin through a ring", "물방울 고리를 돌며 통과해요"), tr("Chase a school of fish", "물고기 떼를 쫓아 뛰어올라요"),
      tr("Scoop up plankton", "플랑크톤을 한입에 모아요"),
    ]
    caption(moves[app.kind], 20, 62, 12, .semibold, .white)
    caption(tr("Draw a circle to try it.", "포인터로 원을 그려보세요."), 20, 80, 11, .medium, rgb(0xc5e8ff))
    drawIcon(app.lookState.icon(skin: app.skin, kind: app.kind), CGPoint(x: 268, y: 50), 141)
    tile(CGRect(x: 12, y: 160, width: 336, height: 146), 14, card)
    caption(tr("Fish Hunt", "먹이 사냥"), 25, 172, 17, .bold, ink)
    caption(tr("20 seconds", "20초"), 333, 176, 12, .semibold, teal, true)
    caption(
      tr("Guide your swimmer with the pointer.", "포인터를 움직여 길을 안내하세요."), 25, 201, 12, .medium, ink)
    caption(
      tr("Catch the glowing food with its nose.", "빛나는 먹이에 입이 닿으면 성공이에요."), 25, 218, 12, .medium,
      ink)
    let goal =
      app.growing
      ? app.journey.huntWon
        ? tr("Daily catch complete", "오늘의 목표 달성")
        : tr("Catch 5 in one round   +15 XP", "한 판에 5개 잡으면 +15 XP")
      : tr("Catch as many as you can.", "최대한 많이 잡아보세요.")
    caption(goal, 25, 242, 11, .semibold, teal)
    caption(
      tr(
        "Best  \(app.prefs.integer(forKey:"bestHunt"))",
        "최고  \(app.prefs.integer(forKey:"bestHunt"))"), 332, 242, 11, .semibold, sub, true)
    tile(CGRect(x: 12, y: 316, width: 336, height: 130), 14, card)
    caption(tr("Moves", "배운 동작"), 25, 329, 15, .bold, ink)
    let unlocked =
      app.growing ? app.moveList.filter { app.journey.whale.level >= $0.level }.count : 0
    caption(tr("\(unlocked) of 8", "8개 중 \(unlocked)개"), 333, 330, 12, .semibold, sub, true)
    let upcoming = unlocked < 8 ? app.moveList[unlocked] : nil
    caption(
      !app.growing
        ? tr("Start growing in My whale to unlock moves.", "내 고래에서 키우기를 시작하면 동작을 배울 수 있어요.")
        : upcoming.map {
          tr(
            "Next   ·   \($0.name) at level \($0.level)",
            "다음   ·   레벨 \($0.level)에서 \(local($0.name))")
        } ?? tr("All moves unlocked", "모든 동작을 배웠어요"), 25,
      396, 12, .medium, sub)
    caption(
      app.kind < 4
        ? tr("Whale song plays sound when selected.", "고래의 노래를 선택하면 소리가 납니다.")
        : tr("Try a bubble trail at level 40.", "레벨 40부터 물방울 꼬리를 쓸 수 있어요."),
      25, 416, 11, .regular, sub)
  }
}
