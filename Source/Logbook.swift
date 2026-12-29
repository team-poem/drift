import AppKit
import UniformTypeIdentifiers

final class LifeScene: NSView {
  unowned let app: SwiftWhale
  var stage: Int, route: Int, kind: Int
  var demo = false
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    let w = app.journey.whale
    stage = w.stage
    route = w.route
    kind = w.species
    super.init(frame: CGRect(x: 0, y: 0, width: 540, height: 147))
  }
  override func draw(_ dirtyRect: NSRect) {
    let j = app.journey
    let w = j.whale
    sky(bounds, route: route, seed: w.seed)
    var state = app.growthLook
    state.stage = stage
    state.route = route
    state.seed = w.seed
    state.marks = w.markingProgress.count
    let title = demo ? stageName(stage, kind) : w.name
    caption(
      demo
        ? tr(
          "PREVIEW   /   LV. \(Journey.milestones[stage])",
          "미리보기   /   Lv. \(Journey.milestones[stage])")
        : "LV. \(w.level)   /   " + stageName(w.stage, w.species).uppercased(), 24, 19, 11, .bold,
      rgb(0x80eeda))
    drawSwimmerName(title, CGRect(x: 22, y: 38, width: 258, height: 36), 26, .white)
    caption(
      tr("\(seaName(route)) theme", "\(seaName(route)) 테마") + "  ·  " + speciesName(kind), 24, 76,
      13, .medium, rgb(0xd4efff))
    if demo {
      let size = Int(growthWidths[stage])
      let sizeLabel = tr("\(size) pt at default size", "기본 크기에서 \(size)pt")
      let opal = seaOpal(w.seed) != 0 ? tr("  ·  Rare opal", "  ·  희귀 오팔빛") : ""
      caption(sizeLabel + opal, 24, 104, 12, .medium, .white)
    } else {
      meterBar(
        CGRect(x: 24, y: 102, width: 206, height: 6), Double(w.levelXP) / Double(w.nextXP),
        rgb(0x73efd5))
      caption(
        w.pending
          ? tr("Ready to evolve", "진화 가능")
          : w.level == 100 ? tr("Max level", "최고 레벨") : "\(w.levelXP) / \(w.nextXP) XP", 24,
        114, 11, .medium, .white)
    }
    let displayWidth = demo ? growthWidths[stage] : app.growing ? state.width : growthWidths[stage]
    drawIcon(
      state.icon(skin: app.skin, kind: kind), CGPoint(x: 400, y: 68), min(244, displayWidth * 1.53))
  }
}
private final class LogBackground: NSView {
  override func draw(_ rect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    rect.fill()
  }
}

final class Logbook: NSObject, NSWindowDelegate {
  unowned let app: SwiftWhale
  var j: Journey { app.journey }
  let window = dialog(tr("Drift  ·  Whale Journey", "Drift  ·  고래의 여정"), 540, 586)
  let tabs = NSSegmentedControl(
    labels: [
      tr("My whale", "내 고래"), tr("Evolution", "진화"), tr("Field guide", "도감"), tr("Pod", "무리"),
      tr("AI tools", "AI 도구"),
    ], trackingMode: .selectOne,
    target: nil, action: nil)
  let scene: LifeScene
  let root = NSView(frame: CGRect(x: 0, y: 0, width: 540, height: 390))
  var previewStage = 0, previewRoute = 0
  var name: NSTextField?, adoption: NSTextField?, speciesList: NSPopUpButton?
  var markHint: NSTextField?
  var amount: NSTextField?, bond: NSTextField?, distance: NSTextField?
  var distanceText: String {
    String(
      format: tr("%.1f km  ·  %d of 7 found", "%.1f km  ·  7종 중 %d종 발견"),
      Double(j.totalTokens) / 1000, j.discoveries.count)
  }
  var bondText: String {
    tr("Bond", "친밀도") + "   \(j.whale.bond)%     ·     \(j.daysTogether)"
  }
  var counters = [NSTextField]()
  var page: Int { tabs.selectedSegment }
  var revision = ""
  init(_ app: SwiftWhale) {
    self.app = app
    scene = LifeScene(app)
    super.init()
    window.delegate = self
    window.contentView = LogBackground(frame: window.contentView!.bounds)
    scene.setFrameOrigin(CGPoint(x: 0, y: 439))
    window.contentView?.addSubview(scene)
    tabs.frame = CGRect(x: 16, y: 397, width: 508, height: 32)
    tabs.segmentDistribution = .fillEqually
    tabs.target = self
    tabs.action = #selector(switchPage)
    window.contentView?.addSubview(tabs)
    window.contentView?.addSubview(root)
  }
  func show(_ i: Int) {
    tabs.selectedSegment = i
    switchPage()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ notification: Notification) { app.logbook = nil }
  @objc func switchPage() {
    let w = j.whale
    previewStage = w.pending ? w.nextStage : w.stage
    previewRoute = w.route
    build()
  }
  @discardableResult func text(
    _ s: String, _ x: Double, _ y: Double, _ width: Double = 490, _ size: Double = 13,
    _ bold: Bool = false
  ) -> NSTextField {
    let l = label(root, s, x, y, width)
    l.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    if size <= 12 { l.textColor = .secondaryLabelColor }
    l.lineBreakMode = .byTruncatingTail
    return l
  }
  @discardableResult func button(
    _ s: String, _ x: Double, _ y: Double, _ width: Double, _ action: Selector, _ tag: Int = 0
  ) -> NSButton {
    let b = NSButton(title: s, target: self, action: action)
    b.frame = CGRect(x: x, y: y, width: width, height: 32)
    b.tag = tag
    root.addSubview(b)
    return b
  }
  func check(_ s: String, _ value: Bool, _ y: Double, _ tag: Int, _ x: Double = 24) -> NSButton {
    let b = NSButton(checkboxWithTitle: s, target: self, action: #selector(toggle))
    b.state = value ? .on : .off
    b.tag = tag
    b.frame = CGRect(x: x, y: y, width: 510 - x, height: 22)
    root.addSubview(b)
    return b
  }
  func popup(
    _ titles: [String], _ index: Int, _ x: Double, _ y: Double, _ width: Double, _ action: Selector?
  ) -> NSPopUpButton {
    let p = NSPopUpButton(frame: CGRect(x: x, y: y, width: width, height: 28), pullsDown: false)
    for (i, title) in titles.enumerated() {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.tag = i
      p.menu?.addItem(item)
    }
    p.selectItem(at: index)
    p.target = self
    p.action = action
    root.addSubview(p)
    return p
  }
  func field(_ value: String, _ x: Double, _ y: Double, _ width: Double) -> NSTextField {
    let f = NSTextField(string: value)
    f.frame = CGRect(x: x, y: y, width: width, height: 25)
    root.addSubview(f)
    return f
  }
  func divider(_ y: Double) {
    let s = NSBox(frame: CGRect(x: 24, y: y, width: 492, height: 1))
    s.boxType = .separator
    root.addSubview(s)
  }
  var key: String {
    let w = j.whale
    let guide = page == 2 ? "\(j.activeRegion)-\(j.equippedCompanions)" : ""
    return
      "\(j.active)-\(w.level)-\(w.stage)-\(w.route)-\(w.species)-\(j.discoveries.count)-\(j.achievements.count)-\(app.growing)-\(app.monitoringAI)-\(guide)"
  }
  func refresh() {
    if !scene.demo {
      scene.stage = app.growthLook.stage
      scene.route = j.whale.route
      scene.kind = j.whale.species
    }
    scene.needsDisplay = true
    bond?.stringValue = bondText
    distance?.stringValue = distanceText
    markHint?.stringValue = j.whale.markSummary
    if revision != key && !(window.firstResponder is NSTextView) {
      switchPage()
      return
    }
    if page == 4 {
      let today = app.growing ? j.today : app.pulse.sessionByProvider
      for (i, l) in counters.enumerated() {
        let source = AIUsage.providers[i]
        let count = today.filter { AIUsage.source(for: $0.key, enabled: app.sources) == source }.values.reduce(0, +)
        if app.sources.contains(source) {
          let state = app.usage[source]?.link.title ?? tr("Paused", "일시 정지")
          l.stringValue = count == 0 ? state : state + " · " + UsagePulse.compact(count)
        } else {
          l.stringValue = count > 0 ? UsagePulse.compact(count) + tr(" · Off", " · 꺼짐") : tr("Off", "꺼짐")
        }
      }
      let total = UsagePulse.compact(today.values.reduce(0, +))
      amount?.stringValue = app.growing
        ? tr("\(total) tokens today", "오늘 \(total)토큰")
        : tr("\(total) since launch", "실행 후 \(total)토큰")
    }
  }
  func build() {
    revision = key
    root.subviews.forEach { $0.removeFromSuperview() }
    amount = nil
    bond = nil
    distance = nil
    markHint = nil
    counters = []
    name = nil
    adoption = nil
    speciesList = nil
    let w = j.whale
    scene.demo = page == 1
    scene.stage = scene.demo ? previewStage : app.growing ? app.growthLook.stage : w.stage
    scene.route = scene.demo ? previewRoute : w.route
    scene.kind = w.species
    scene.needsDisplay = true
    if !app.growing && page != 1 && !(page == 4 && app.monitoringAI) {
      text(tr("Grow with your whale", "고래 키우기"), 24, 341, 480, 17, true)
      text(
        tr(
          "Earn XP by playing, finishing a focus timer or using a connected AI tool.",
          "고래와 놀거나 집중 시간을 채우면 XP를 받아요. AI 도구를 연결해 써도 XP가 쌓여요."), 24, 301)
      text(
        tr(
          "Connections are optional. You choose which local files Drift can read.",
          "AI 연결은 선택 사항이에요. Drift가 읽을 파일을 직접 정할 수 있어요."), 24, 275)
      text(
        tr(
          "You can pause growth at any time without losing your progress.",
          "언제든 성장을 멈춰도 지금까지 키운 기록은 그대로 남아요."), 24, 249)
      button(
        j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작"), 20, 185, 160,
        #selector(start))
      button(tr("Preview stages", "성장 단계 미리보기"), 187, 185, 150, #selector(stages))
      return
    }
    switch page {
    case 0:
      let growth = check(tr("Enable growth", "성장 켜기"), app.growing, 354, 0)
      growth.frame.size.width = 175
      _ = check(
        tr("Skip level-up and evolution effects", "레벨 업과 진화 효과 건너뛰기"),
        app.prefs.bool(forKey: "quietEvolution"), 354, 5, 212
      )
      text(tr("Name", "이름"), 24, 315, 90)
      name = field(w.name, 129, 314, 270)
      name?.target = self
      name?.action = #selector(rename)
      button(tr("Save", "저장"), 404, 310, 115, #selector(rename))
      text(tr("Growth", "성장 방식"), 24, 276, 100)
      let modes = displayModes.map(local)
      _ = popup(modes, app.growthMode, 125, 273, 237, #selector(sizeMode))
      button(tr("Appearance…", "외형 설정…"), 363, 270, 156, #selector(appearance))
      _ = check(
        tr("Tint markings with my last 30 days of AI use", "최근 30일간 AI 도구별 사용량에 따라 무늬 색상 변경"),
        !app.prefs.bool(forKey: "noMarkings"), 238,
        1)
      _ = check(
        tr("Evolve automatically except when choosing a theme", "테마를 고르는 단계 외에는 자동 진화"),
        j.autoEvolve,
        210, 2)
      divider(194)
      text(tr("Moves", "동작"), 24, 161, 150, 14, true)
      bond = text(bondText, 184, 161, 330, 12)
      bond?.alignment = .right
      let actions = app.moveList.map { "Lv. \($0.level)   " + local($0.name) }
      let moves = popup(
        [tr("Choose a move…", "동작 선택…")] + actions, 0, 20, 124, 321, #selector(move))
      for (i, m) in app.moveList.enumerated() {
        moves.item(at: i + 1)?.isEnabled = w.level >= m.level
      }
      moves.menu?.autoenablesItems = false
      button(tr("How XP works", "XP 획득 방법"), 350, 121, 169, #selector(help))
      text(
        tr("The whale song plays only when you choose it.", "고래의 노래는 직접 선택할 때만 들을 수 있어요."), 24, 98,
        476, 11)
      divider(85)
      text(tr("Profile card", "프로필 카드"), 24, 52, 130, 14, true)
      let totals = check(
        tr("Include token total", "토큰 합계 표시"), app.prefs.bool(forKey: "cardTotals"), 22, 3)
      totals.frame.size.width = 168
      let tools = check(
        tr("Include AI mix", "도구별 비율 표시"), app.prefs.bool(forKey: "cardTools"), 22, 4, 204)
      tools.frame.size.width = 138
      button(tr("Save PNG…", "PNG 저장…"), 354, 23, 165, #selector(exportCard))
    case 1:
      text(tr("Life stages", "성장 단계"), 24, 355, 300, 15, true)
      text(
        previewStage == 5 && w.stage < 5
          ? tr("After level 100, keep earning XP to collect three markings.",
               "레벨 100에 도달한 뒤에도 XP를 쌓아 무늬 3종을 모을 수 있어요.")
          : tr("Preview any stage or theme without spending XP.", "XP를 쓰지 않고 성장 단계와 테마를 미리 볼 수 있어요."),
        24, 330, 480, 12)
      let stages = NSSegmentedControl(
        labels: Journey.milestones.map { "Lv. " + String($0) }, trackingMode: .selectOne,
        target: self, action: #selector(stage))
      stages.selectedSegment = previewStage
      stages.segmentDistribution = .fillEqually
      stages.frame = CGRect(x: 20, y: 289, width: 500, height: 32)
      root.addSubview(stages)
      text(tr("Choose a theme", "외형 테마 선택"), 24, 244, 230, 15, true)
      text(tr("Available from level 20", "레벨 20부터 선택 가능"), 268, 244, 244, 12).alignment = .right
      for i in Journey.routes.indices {
        let b = button(
          seaName(i), Double(19 + 168 * (i % 3)), Double(198 - 44 * (i / 3)), 164, #selector(route),
          i)
        b.image = NSImage(
          systemSymbolName: [
            "water.waves", "moon.stars", "snowflake", "sun.max", "sparkles", "cloud.fog",
          ][i], accessibilityDescription: nil)
        b.imagePosition = .imageLeft
        b.bezelColor = rgb(waters[i])
        b.setButtonType(.pushOnPushOff)
        b.state = i == previewRoute ? .on : .off
      }
      divider(130)
      let subtitle =
        w.pending
        ? tr(
          "Your next stage is \(stageName(w.nextStage, w.species)).", "다음 진화 단계 · \(stageName(w.nextStage, w.species))")
        : w.stage == 5
          ? w.markSummary
          : tr(
            "Next stage at level \(Journey.milestones[w.nextStage])  ·  ",
            "다음 진화는 레벨 \(Journey.milestones[w.nextStage])  ·  ")
            + stageName(w.nextStage, w.species)
      let hint = text(subtitle, 24, 92, 480, 14, true)
      if w.stage == 5 { markHint = hint }
      text(
        tr(
          "A theme changes your markings. It keeps you in your current region.",
          "테마를 바꾸면 무늬가 달라져요. 지도에서 선택한 지역은 그대로예요."), 24, 68, 490, 12)
      button(tr("Current stage", "현재 단계"), 20, 18, 165, #selector(currentStage))
      if !app.growing {
        button(
          j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작"), 300, 18, 218,
          #selector(start))
      } else {
        let ready = w.pending && previewStage == w.nextStage
        let b = button(
          ready
            ? tr("Evolve into \(stageName(w.nextStage, w.species))", "\(stageName(w.nextStage, w.species)) 단계로 진화")
            : tr("Apply theme", "테마 적용"), 289, 18, 230,
          #selector(evolve))
        b.isEnabled = ready || (w.stage >= 2 && previewStage == w.stage && previewRoute != w.route)
      }
    case 2:
      text(regionName(j.activeRegion), 24, 355, 300, 16, true)
      distance = text(distanceText, 255, 355, 256, 12)
      distance?.alignment = .right
      let allJoined = j.equippedCompanions.count == j.discoveries.count
      text(
        tr("Idle time  ·  1 at 3s, 2 at 10s, 3 at 20s, all at 40s", "쉴 때 3초, 10초, 20초에 한 마리씩, 40초엔 모두 와요."), 24, 322,
        352, 12)
      button(
        allJoined ? tr("Dismiss all", "모두 해제") : tr("Select all", "모두 선택"),
        390, 316, 128, #selector(toggleAllCompanions)
      ).isEnabled = !j.discoveries.isEmpty
      for (i, index) in Journey.discoveryOrder.enumerated() {
        let y = 284.0 - 34 * Double(i)
        let found = j.discoveries.contains(index)
        let v = NSImageView(frame: CGRect(x: 24, y: y - 2, width: 36, height: 25))
        v.image = buddyIcon(index)
        v.alphaValue = found ? 1 : 0.35
        root.addSubview(v)
        text(creatureName(index), 71, y, 144, 13, true)
        text(regionName(i), 214, y, 172, 12)
        if found {
          button(
            j.equippedCompanions.contains(index)
              ? tr("Dismiss", "동행 해제") : tr("Swim", "함께 수영"), 390, y - 7, 128,
            #selector(companion), index)
        } else {
          text(discoveryRequirement(i), 375, y, 139, 12).alignment = .right
        }
      }
      divider(58)
      button(
        tr("Achievements (\(j.achievements.count))", "업적 (\(j.achievements.count))"), 20, 14, 193,
        #selector(badges))
      text(tr("1K new tokens = 1 km", "신규 토큰 1K개 = 1 km"), 247, 21, 264, 12).alignment =
        .right
    case 3:
      text(tr("Your pod", "내 무리"), 24, 350, 450, 16, true)
      text(
        tr(
          "The active whale earns XP. Each whale keeps its own level and theme.",
          "선택한 고래가 XP를 받아요. 레벨과 테마는 고래마다 따로 저장돼요."), 24, 322, 490, 12)
      _ = popup(
        j.pod.enumerated().map {
          "\($0.offset+1).  \($0.element.name)   ·   Lv. \($0.element.level)   ·   "
            + speciesName($0.element.species)
        }, j.active, 20, 279, 500, #selector(selectWhale))
      text(tr("Swim together", "함께 수영"), 24, 239, 140)
      var labels = [tr("No second whale", "다른 고래 없이 수영")]
      var ids = [-1]
      for (i, p) in j.pod.enumerated() where i != j.active {
        labels.append(p.name + " · " + speciesName(p.species))
        ids.append(i)
      }
      let follower = popup(
        labels, ids.firstIndex(of: app.partner) ?? 0, 171, 235, 348, #selector(partner))
      for (i, id) in ids.enumerated() { follower.item(at: i)?.tag = id }
      text(
        tr(
          "A second whale takes priority over field guide friends.",
          "두 번째 고래를 고르면 도감 친구는 잠시 쉬어요."), 24, 205, 490, 12)
      divider(180)
      text(tr("Adopt a calf", "새끼 고래 입양"), 24, 140, 400, 16, true)
      text(
        j.canAdopt
          ? tr("Welcome a new calf and make it your active whale.", "입양하면 바로 새끼 고래로 전환돼요.")
          : tr(
            "Reach level 50 with any whale to adopt a calf.",
            "고래 한 마리라도 레벨 50에 도달하면 새끼 고래를 입양할 수 있어요."), 24, 111, 480, 12)
      adoption = field("", 24, 64, 235)
      adoption?.placeholderString = tr("Name your calf", "새끼 고래 이름")
      adoption?.isEnabled = j.canAdopt
      speciesList = popup(species.indices.map(speciesName), 0, 267, 62, 252, nil)
      speciesList?.isEnabled = j.canAdopt
      button(tr("Adopt", "입양하기"), 350, 16, 169, #selector(adopt)).isEnabled = j.canAdopt
    case 4:
      text(tr("AI connections", "AI 도구 연결"), 24, 355, 253, 16, true)
      amount = text("", 260, 355, 252, 13, true)
      amount?.alignment = .right
      text(
        tr(
          "Drift reads new local records while it runs. No Keychain access needed.",
          "Drift가 실행 중일 때 추가된 사용량을 집계해요. 키체인 접근은 필요 없어요."), 24, 327, 493, 12)
      text(
        tr(
          "With growth off, counts stay in memory and earn no XP.",
          "성장이 꺼져 있으면 사용량은 메모리에만 남고 XP가 쌓이지 않아요."), 24, 307, 493, 12
      )
      for (i, key) in AIUsage.providers.enumerated() {
        let y = 275.0 - 34 * Double(i)
        let c = check(key == "Copilot" ? "Copilot · CLI / VS Code" : local(key), app.sources.contains(key), y, 10 + i)
        c.frame.size.width = 259
        let count = text("", 291, y, 219, 13, true)
        count.alignment = .right
        counters.append(count)
        let detail: String
        switch key {
        case "Claude Code": detail = "이 Mac에 저장된 Claude Code 세션"
        case "Codex": detail = "이 Mac에 저장된 Codex 세션"
        case "Gemini CLI": detail = "토큰 수가 포함된 Gemini CLI 대화 기록"
        case "Cursor": detail = "Cursor IDE가 토큰 수를 기록할 때만 집계해요."
        case "OpenCode": detail = "OpenCode가 저장한 메시지별 토큰 수"
        case "Copilot": detail = "Copilot CLI와 VS Code Chat이 저장한 토큰 수"
        default: detail = "다른 도구가 Drift에 직접 보낸 사용량"
        }
        text(tr(AIUsage.detail(key), detail), 44, y - 15, 469, 11)
      }
      button(tr("Local bridge…", "다른 도구 연결…"), 20, 20, 163, #selector(bridge))
      button(tr("How XP works", "XP 획득 방법"), 345, 20, 174, #selector(help))
      refresh()
    default: break
    }
  }
  @objc func start() {
    app.enableGrowth(true)
    show(0)
  }
  @objc func stages() { show(1) }
  @objc func toggle(_ b: NSButton) {
    let state = b.state == .on
    switch b.tag {
    case 0:
      app.enableGrowth(state)
      build()
    case 1:
      app.prefs.set(!state, forKey: "noMarkings")
      app.applyProfile()
    case 2: app.reward { $0.autoEvolve = state }
    case 3: app.prefs.set(state, forKey: "cardTotals")
    case 4: app.prefs.set(state, forKey: "cardTools")
    case 5:
      app.prefs.set(state, forKey: "quietEvolution")
      if state { app.sparkUntil = 0 }
    default:
      let key = AIUsage.providers[b.tag - 10]
      app.setSource(key, state)
    }
  }
  @objc func rename() {
    if let n = name {
      j.rename(n.stringValue)
      n.stringValue = j.whale.name
      app.refreshJourney()
    }
  }
  @objc func currentStage() {
    previewStage = j.whale.stage
    previewRoute = j.whale.route
    build()
  }
  @objc func stage(_ s: NSSegmentedControl) {
    previewStage = s.selectedSegment
    build()
  }
  @objc func route(_ b: NSButton) {
    previewRoute = b.tag
    build()
  }
  @objc func evolve() {
    if j.whale.pending && previewStage == j.whale.nextStage {
      app.reward { $0.evolve(route: self.previewRoute) }
      app.checkEvolution()
    } else {
      j.setRoute(previewRoute)
      app.applyProfile()
    }
    switchPage()
  }
  @objc func selectWhale(_ p: NSPopUpButton) {
    j.select(p.indexOfSelectedItem)
    app.partner = -1
    app.applyProfile()
    build()
  }
  @objc func partner(_ p: NSPopUpButton) {
    app.partner = p.selectedItem?.tag ?? -1
    app.companionImage = nil
  }
  @objc func adopt() {
    guard j.canAdopt else { return }
    j.adopt(adoption?.stringValue ?? "", species: speciesList?.indexOfSelectedItem ?? 0)
    app.partner = -1
    app.applyProfile()
    build()
  }
  @objc func companion(_ b: NSButton) {
    j.toggleCompanion(b.tag)
    app.refreshJourney()
  }
  @objc func toggleAllCompanions() {
    j.setAllCompanions(j.equippedCompanions.count < j.discoveries.count)
    app.refreshJourney()
  }
  @objc func sizeMode(_ p: NSPopUpButton) {
    app.prefs.set(p.indexOfSelectedItem, forKey: "growthMode")
    app.applyProfile()
  }
  @objc func appearance() { app.options() }
  @objc func move(_ p: NSPopUpButton) {
    let i = p.indexOfSelectedItem - 1
    p.selectItem(at: 0)
    guard app.moveList.indices.contains(i) && j.whale.level >= app.moveList[i].level else { return }
    app.performMove(i + 1)
  }
  func message(_ title: String, _ body: String) {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = body
    a.addButton(withTitle: tr("OK", "확인"))
    a.beginSheetModal(for: window)
  }
  @objc func help() {
    message(
      tr("How to earn XP", "XP 획득 방법"),
      tr(
        "Your first AI work each day earns 50 XP. As you use more tokens, you can earn up to 850 extra XP per day. Cached reads don’t count. Every 20,000 new tokens also earn one pearl to spend in the Shop. The pod can share up to three XP snacks a day.\n\nCatching food that drops automatically from the menu bar earns \(Journey.catchXP) XP for each of the first \(Journey.fullBonusCatches) catches of the day, then 1 XP per catch. Choosing Drop food counts as play. Make five catches in a single round of Fish Hunt for 15 XP once a day.\n\nPlay with your whale for 15 XP or finish a focus timer for 40 XP, up to three times each per day across the pod. Each achievement earns 30 XP. Taking a break never costs XP.",
        """
        매일 처음 AI 도구를 쓰면 50 XP를 받아요. 이후 토큰 사용량에 따라 하루에 최대 850 XP를 더 받을 수 있어요. 캐시에서 읽은 토큰은 제외해요. 신규 토큰 20,000개마다 상점에서 쓸 수 있는 진주 1개도 받아요. 경험치 간식은 무리 전체가 하루에 3개까지 먹을 수 있어요.

        메뉴 막대에서 자동으로 떨어지는 먹이를 잡으면 매일 처음 \(Journey.fullBonusCatches)번은 \(Journey.catchXP) XP씩, 이후에는 1 XP씩 받아요. 직접 ‘먹이 떨어뜨리기’를 선택하면 놀이로 계산해요. ‘먹이 사냥’ 한 판에서 먹이 5개를 잡으면 하루 한 번 15 XP를 받아요.

        고래와 놀면 15 XP, 집중 시간을 채우면 40 XP를 받아요. 두 보상은 무리 전체가 각각 하루 3번까지 받을 수 있어요. 업적 하나를 달성하면 30 XP를 받아요. 쉬는 동안에도 XP는 줄지 않아요.
        """)
    )
  }
  @objc func bridge() {
    message(
      tr("Connect another tool", "다른 도구 연결"),
      tr(
        "Enable Other or Cursor first. Have your tool call Drift after each request. For example, to report 100 input tokens, 20 output tokens and 10 cached reads, run this command if Drift is in Applications.\n\n/Applications/Drift.app/Contents/MacOS/Drift --record-usage other run-42 100 20 10\n\nUse a unique request ID each time. Use cursor for Cursor. For OpenCode and Copilot, turn off the automatic reader and use opencode or copilot with Other enabled. Never pass prompts or API keys.",
        """
        먼저 ‘기타’ 또는 ‘Cursor’를 켜고, 요청을 마칠 때마다 도구가 Drift를 실행하도록 설정하세요. Drift가 응용 프로그램 폴더에 있다면 아래 명령으로 입력 토큰 100개, 출력 토큰 20개, 캐시에서 읽은 토큰 10개를 기록할 수 있어요.

        /Applications/Drift.app/Contents/MacOS/Drift --record-usage other run-42 100 20 10

        요청마다 고유한 ID를 사용하세요. Cursor는 cursor를 입력하세요. OpenCode와 Copilot은 자동 감지를 끄고 ‘기타’를 켠 뒤 각각 opencode와 copilot을 입력하세요. 명령에 프롬프트나 API 키를 넣지 마세요.
        """)
    )
  }
  @objc func badges() {
    message(
      tr("Achievements", "업적"),
      j.achievements.isEmpty
        ? tr(
          "Your first badge is waiting. Travel 100 km or finish ten focus sessions to earn one.",
          "100km를 이동하거나 집중 시간을 10번 채우면 첫 배지를 받아요.")
        : j.achievements.map(local).joined(separator: "\n"))
  }
  @objc func exportCard() {
    let save = NSSavePanel()
    save.allowedContentTypes = [.png]
    save.nameFieldStringValue = "Drift.png"
    let card = WhaleCard(
      app, totals: app.prefs.bool(forKey: "cardTotals"), tools: app.prefs.bool(forKey: "cardTools"))
    guard let data = card.png() else {
      message(tr("Couldn’t create the card", "카드를 만들 수 없습니다"), tr("Please try again.", "다시 시도하세요."))
      return
    }
    save.beginSheetModal(for: window) { [weak self] result in
      guard result == .OK, let url = save.url else { return }
      do { try data.write(to: url, options: .atomic) } catch {
        self?.message(tr("Couldn’t save the card", "카드를 저장할 수 없습니다"), error.localizedDescription)
      }
    }
  }
}

extension SwiftWhale {
  func setSource(_ key: String, _ state: Bool) {
    guard AIUsage.providers.contains(key) else { return }
    var selected = sources
    if state { selected.insert(key) } else { selected.remove(key) }
    prefs.set(selected.sorted(), forKey: "sources")
    connectUsage()
    refreshJourney()
  }
}
