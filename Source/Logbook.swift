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
    let title = demo ? Journey.stages[stage] : w.name
    caption(
      demo
        ? "PREVIEW   /   LV. \(Journey.milestones[stage])"
        : "LV. \(w.level)   /   " + Journey.stages[w.stage].uppercased(), 24, 19, 11, .bold,
      rgb(0x80eeda))
    headline(title, CGRect(x: 22, y: 38, width: 258, height: 36), 26, .white)
    caption(Journey.routes[route] + "  ·  " + species[kind], 24, 76, 13, .medium, rgb(0xd4efff))
    if demo {
      caption("\(Int(growthWidths[stage])) pt at default size", 24, 104, 12, .medium, .white)
    } else {
      meterBar(
        CGRect(x: 24, y: 102, width: 206, height: 6), Double(w.levelXP) / Double(w.nextXP),
        rgb(0x73efd5))
      caption(
        w.pending
          ? "Ready to evolve" : w.level == 100 ? "Max level" : "\(w.levelXP) / \(w.nextXP) XP", 24,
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
  let window = dialog("Drift  ·  Whale Journey", 540, 586)
  let tabs = NSSegmentedControl(
    labels: ["My whale", "Evolution", "Field guide", "Pod", "AI tools"], trackingMode: .selectOne,
    target: nil, action: nil)
  let scene: LifeScene
  let root = NSView(frame: CGRect(x: 0, y: 0, width: 540, height: 390))
  var previewStage = 0, previewRoute = 0
  var name: NSTextField?, adoption: NSTextField?, speciesList: NSPopUpButton?
  var amount: NSTextField?, bond: NSTextField?, distance: NSTextField?
  var distanceText: String {
    String(format: "%.1f km  ·  %d of 7 found", Double(j.totalTokens) / 1000, j.discoveries.count)
  }
  var bondText: String { "Bond   \(j.whale.bond)%     ·     \(j.daysTogether)" }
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
    return
      "\(j.active)-\(w.level)-\(w.stage)-\(w.route)-\(w.species)-\(j.discoveries.count)-\(j.achievements.count)-\(app.growing)"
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
    if revision != key && !(window.firstResponder is NSTextView) {
      switchPage()
      return
    }
    if page == 4 {
      let today = j.today
      for (i, l) in counters.enumerated() {
        let source = AIUsage.providers[i]
        let count = today[source] ?? 0
        if app.sources.contains(source) {
          l.stringValue =
            app.usage[source]?.isWatching == true
            ? (count == 0 ? "Waiting for usage" : number(count)) : "Monitor unavailable"
        } else {
          l.stringValue = count > 0 ? number(count) + " · Off" : "Off"
        }
      }
      amount?.stringValue = number(today.values.reduce(0, +)) + " tokens today"
    }
  }
  func build() {
    revision = key
    root.subviews.forEach { $0.removeFromSuperview() }
    amount = nil
    bond = nil
    distance = nil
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
    if !app.growing && page != 1 {
      text("Grow with your whale", 24, 341, 480, 17, true)
      text("Earn XP by playing, finishing a focus timer or using a connected AI tool.", 24, 301)
      text("Connections are optional. You choose which local files Drift can read.", 24, 275)
      text("You can pause growth at any time without losing your progress.", 24, 249)
      button(j.hasStarted ? "Resume growth" : "Start growing", 20, 185, 160, #selector(start))
      button("Preview stages", 187, 185, 150, #selector(stages))
      return
    }
    switch page {
    case 0:
      let growth = check("Enable growth", app.growing, 354, 0)
      growth.frame.size.width = 175
      _ = check(
        "Skip level-up and evolution effects", app.prefs.bool(forKey: "quietEvolution"), 354, 5, 212
      )
      text("Name", 24, 315, 90)
      name = field(w.name, 129, 314, 270)
      name?.target = self
      name?.action = #selector(rename)
      button("Save", 404, 310, 115, #selector(rename))
      text("Growth", 24, 276, 100)
      _ = popup(displayModes, app.growthMode, 125, 273, 237, #selector(sizeMode))
      button("Appearance…", 363, 270, 156, #selector(appearance))
      _ = check(
        "Tint markings with my last 30 days of AI use", !app.prefs.bool(forKey: "noMarkings"), 238,
        1)
      _ = check("Evolve automatically except when choosing a sea", j.autoEvolve, 210, 2)
      divider(194)
      text("Moves", 24, 161, 150, 14, true)
      bond = text(bondText, 184, 161, 330, 12)
      bond?.alignment = .right
      let actions = learnedMoves.map { "Lv. \($0.level)   " + $0.name }
      let moves = popup(["Choose a move…"] + actions, 0, 20, 124, 321, #selector(move))
      for (i, m) in learnedMoves.enumerated() {
        moves.item(at: i + 1)?.isEnabled = w.level >= m.level
      }
      moves.menu?.autoenablesItems = false
      button("How XP works", 350, 121, 169, #selector(help))
      text("The whale song plays only when you choose it.", 24, 98, 476, 11)
      divider(85)
      text("Profile card", 24, 52, 130, 14, true)
      let totals = check("Include token total", app.prefs.bool(forKey: "cardTotals"), 22, 3)
      totals.frame.size.width = 168
      let tools = check("Include AI mix", app.prefs.bool(forKey: "cardTools"), 22, 4, 204)
      tools.frame.size.width = 138
      button("Save PNG…", 354, 23, 165, #selector(exportCard))
    case 1:
      text("Life stages", 24, 355, 300, 15, true)
      text("Preview any stage or sea without spending XP.", 24, 330, 480, 12)
      let stages = NSSegmentedControl(
        labels: Journey.milestones.map { "Lv. " + String($0) }, trackingMode: .selectOne,
        target: self, action: #selector(stage))
      stages.selectedSegment = previewStage
      stages.segmentDistribution = .fillEqually
      stages.frame = CGRect(x: 20, y: 289, width: 500, height: 32)
      root.addSubview(stages)
      text("Choose a sea", 24, 244, 230, 15, true)
      text("Available from level 20", 268, 244, 244, 12).alignment = .right
      for (i, s) in Journey.routes.enumerated() {
        let b = button(
          s, Double(19 + 168 * (i % 3)), Double(198 - 44 * (i / 3)), 164, #selector(route), i)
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
        ? "Your next stage is " + Journey.stages[w.nextStage] + "."
        : w.stage == 5
          ? "Your whale has reached Leviathan."
          : "Next stage at level \(Journey.milestones[w.nextStage])  ·  "
            + Journey.stages[w.nextStage]
      text(subtitle, 24, 92, 480, 14, true)
      text("Each sea has its own markings. You can change seas later.", 24, 68, 490, 12)
      button("Current stage", 20, 18, 165, #selector(currentStage))
      if !app.growing {
        button(j.hasStarted ? "Resume growth" : "Start growing", 300, 18, 218, #selector(start))
      } else {
        let ready = w.pending && previewStage == w.nextStage
        let b = button(
          ready ? "Evolve into " + Journey.stages[w.nextStage] : "Apply sea", 289, 18, 230,
          #selector(evolve))
        b.isEnabled = ready || (w.stage >= 2 && previewStage == w.stage && previewRoute != w.route)
      }
    case 2:
      text(j.region, 24, 355, 300, 16, true)
      distance = text(distanceText, 255, 355, 256, 12)
      distance?.alignment = .right
      text("Your whole pod explores together. Pick a friend to swim beside you.", 24, 329, 490, 12)
      for (i, index) in Journey.discoveryOrder.enumerated() {
        let y = 284.0 - 34 * Double(i)
        let found = j.discoveries.contains(index)
        let v = NSImageView(frame: CGRect(x: 24, y: y - 2, width: 36, height: 25))
        v.image = buddyIcon(index)
        v.alphaValue = found ? 1 : 0.35
        root.addSubview(v)
        text(Journey.creatures[index], 71, y, 144, 13, true)
        text(Journey.regions[i], 214, y, 172, 12)
        if found {
          button(
            w.companion == index && app.partner < 0 ? "Dismiss" : "Swim", 390, y - 7, 128,
            #selector(companion), index)
        } else {
          text(String(format: "%.0f km", Journey.discoveryKm[i]), 394, y, 113, 12).alignment =
            .right
        }
      }
      divider(58)
      button("Achievements (\(j.achievements.count))", 20, 14, 193, #selector(badges))
      text("1,000 new tokens = 1 km", 247, 21, 264, 12).alignment = .right
    case 3:
      text("Your pod", 24, 350, 450, 16, true)
      text("The active whale earns XP. Each whale keeps its own level and sea.", 24, 322, 490, 12)
      _ = popup(
        j.pod.enumerated().map {
          "\($0.offset+1).  \($0.element.name)   ·   Lv. \($0.element.level)   ·   "
            + species[$0.element.species]
        }, j.active, 20, 279, 500, #selector(selectWhale))
      text("Swim together", 24, 239, 140)
      var labels = ["Swim alone"]
      var ids = [-1]
      for (i, p) in j.pod.enumerated() where i != j.active {
        labels.append(p.name + " · " + species[p.species])
        ids.append(i)
      }
      if w.companion >= 0 && app.partner < 0 {
        labels[0] = Journey.creatures[w.companion] + " · Field guide"
      }
      let follower = popup(
        labels, ids.firstIndex(of: app.partner) ?? 0, 171, 235, 348, #selector(partner))
      for (i, id) in ids.enumerated() { follower.item(at: i)?.tag = id }
      text("A pod member takes the place of your field guide companion.", 24, 205, 490, 12)
      divider(180)
      text("Adopt a calf", 24, 140, 400, 16, true)
      text(
        j.canAdopt
          ? "Welcome a new calf and make it your active whale."
          : "Reach level 50 with any whale to adopt a calf.", 24, 111, 480, 12)
      adoption = field("", 24, 64, 235)
      adoption?.placeholderString = "Name your calf"
      adoption?.isEnabled = j.canAdopt
      speciesList = popup(species, 0, 267, 62, 252, nil)
      speciesList?.isEnabled = j.canAdopt
      button("Adopt", 350, 16, 169, #selector(adopt)).isEnabled = j.canAdopt
    case 4:
      text("AI connections", 24, 355, 253, 16, true)
      amount = text("", 260, 355, 252, 13, true)
      amount?.alignment = .right
      text("Drift reads new records in the local files you select while it runs.", 24, 327, 493, 12)
      text(
        "It saves daily counts on this Mac. It never uploads or stores chat text.", 24, 307, 493, 12
      )
      for (i, key) in AIUsage.providers.enumerated() {
        let y = 264.0 - 44 * Double(i)
        let c = check(key, app.sources.contains(key), y, 10 + i)
        c.frame.size.width = 259
        let count = text("", 291, y, 219, 13, true)
        count.alignment = .right
        counters.append(count)
        text(AIUsage.detail(key), 44, y - 18, 469, 11)
      }
      button("Local bridge…", 20, 20, 163, #selector(bridge))
      button("How XP works", 345, 20, 174, #selector(help))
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
      var selected = app.sources
      if state { selected.insert(key) } else { selected.remove(key) }
      app.prefs.set(selected.sorted(), forKey: "sources")
      app.connectUsage()
      refresh()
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
    if app.partner >= 0 { j.setCompanion(-1) }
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
    let dismiss = app.partner < 0 && j.whale.companion == b.tag
    app.partner = -1
    j.setCompanion(dismiss ? -1 : b.tag)
    app.companionImage = nil
    build()
  }
  @objc func sizeMode(_ p: NSPopUpButton) {
    app.prefs.set(p.indexOfSelectedItem, forKey: "growthMode")
    app.applyProfile()
  }
  @objc func appearance() { app.options() }
  @objc func move(_ p: NSPopUpButton) {
    let i = p.indexOfSelectedItem - 1
    p.selectItem(at: 0)
    guard learnedMoves.indices.contains(i) && j.whale.level >= learnedMoves[i].level else { return }
    app.performMove(i + 1)
  }
  func message(_ title: String, _ body: String) {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = body
    a.beginSheetModal(for: window)
  }
  @objc func help() {
    message(
      "How to earn XP",
      "Your first AI work each day earns 50 XP. As you use more tokens, you can earn up to 320 extra XP per day. Cached reads don’t count.\n\nPlay with your whale for 5 XP or finish a focus timer for 20 XP, up to three times each per day across the pod. Each achievement earns 30 XP. Taking a break never costs XP."
    )
  }
  @objc func bridge() {
    message(
      "Connect another tool",
      "Enable Other or Cursor first. Have your tool call Drift after each request. For example, to report 100 input tokens, 20 output tokens and 10 cached reads, run this command if Drift is in Applications.\n\n/Applications/Drift.app/Contents/MacOS/Drift --record-usage other run-42 100 20 10\n\nUse a unique request ID each time. Replace other with cursor for Cursor. Never pass prompts or API keys."
    )
  }
  @objc func badges() {
    message(
      "Achievements",
      j.achievements.isEmpty
        ? "Your first badge is waiting. Travel 100 km or finish ten focus sessions to earn one."
        : j.achievements.joined(separator: "\n"))
  }
  @objc func exportCard() {
    let save = NSSavePanel()
    save.allowedContentTypes = [.png]
    save.nameFieldStringValue = "Drift.png"
    let card = WhaleCard(
      app, totals: app.prefs.bool(forKey: "cardTotals"), tools: app.prefs.bool(forKey: "cardTools"))
    guard let data = card.png() else {
      message("Couldn’t create the card", "Please try again.")
      return
    }
    save.beginSheetModal(for: window) { [weak self] result in
      guard result == .OK, let url = save.url else { return }
      do { try data.write(to: url, options: .atomic) } catch {
        self?.message("Couldn’t save the card", error.localizedDescription)
      }
    }
  }
}
