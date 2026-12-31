import AppKit

let growthWidths = [68.0, 88, 112, 140, 150, 168]
let displayModes = ["Natural growth", "Compact growth", "Fixed size", "Forever baby"]
func providerColor(_ name: String) -> Int { Int(Journey.colors[name] ?? 0xffe5ac) }

extension WhaleProfile {
  var markSummary: String {
    let p = markingProgress
    if p.remaining == 0 {
      return tr("3/3 markings  ·  Foam, Current, Moonlight", "무늬 3/3  ·  물거품, 물결, 달빛")
    }
    let name = String(cString: seaMarkName(p.count, DriftLanguage.korean ? 1 : 0))
    return tr(
      "\(p.count)/3 markings  ·  \(p.remaining) XP to \(name)",
      "무늬 \(p.count)/3  ·  \(name)까지 \(p.remaining) XP")
  }
}

struct WhaleLook: Equatable {
  var stage = 2, route = 0
  var seed: UInt32 = 0, accent: UInt32 = 0
  var marks: Int32 = 0
  var width = 112.0
  var market: [Int64]?
  var hat: ShopItem?, dye: ShopItem?
  init() {}
  init(_ w: WhaleProfile, mode: Int, accent: UInt32) {
    stage = mode == 3 ? 0 : w.stage
    route = w.route
    seed = w.seed
    marks = w.markingProgress.count
    hat = w.hat
    dye = w.dye
    self.accent = accent
    let lo = Journey.milestones[stage]
    let hi = min(5, stage + 1)
    let fraction = limit(Double(w.level - lo) / Double(max(1, Journey.milestones[hi] - lo)), 0, 1)
    width = growthWidths[stage] + (growthWidths[hi] - growthWidths[stage]) * fraction * 0.65
    if mode == 1 { width = min(100, width * 0.82) }
    if mode == 2 { width = 112 }
    if mode == 3 { width = 68 }
  }
  func icon(skin: Int, kind: Int, phase: Double = -0.65, preview: Int32 = -1) -> NSImage {
    let buffer = UnsafeMutablePointer<Pixel>.allocate(capacity: Int(W * H))
    defer { buffer.deallocate() }
    let style = SwimStyle(front: 0, slip: 0, power: 1, curl: 0, fin: 0, nod: 0, gape: 0, pressure: 0)
    drawLifeWhale(
      buffer, phase, 0, -1, Int32(skin), 0, Int32(kind), Breach(),
      style, Int32(stage), Int32(route),
      seed, accent, marks)
    if let market, market[Int(SeaSkin)] != 0 { seaMark(buffer, Int32(market[Int(SeaSkin)] - 1)) }
    dressSwimmer(
      buffer, kind: kind, stage: stage, style: style, pose: Breach(), hat: hat, dye: dye,
      phase: phase)
    if let market {
      seaPaint(
        buffer, market, phase, 0, 0, seaMonth(), preview == 22 ? 1 : 0, preview == 23 ? 1 : 0)
    }
    return NSImage(cgImage: bitmap(buffer)!, size: CGSize(width: 112, height: 60))
  }
}

extension SwiftWhale {
  func ageTempo(_ stage: Int) -> Double {
    switch stage {
    case 0: return 1.36
    case 1: return 1.16
    case 2: return 1
    default: return 0.82
    }
  }
  var sources: Set<String> {
    Set(prefs.stringArray(forKey: "sources") ?? []).intersection(AIUsage.providers)
  }
  var growthMode: Int { min(3, max(0, prefs.integer(forKey: "growthMode"))) }
  var growthLook: WhaleLook {
    guard growing else { return WhaleLook() }
    var look = WhaleLook(
      journey.whale, mode: growthMode, accent: prefs.bool(forKey: "noMarkings") ? 0 : journey.accent
    )
    look.hat = journey.hat
    look.dye = journey.dye
    look.market = journey.harbor
    return look
  }
  var habitat: Int { growing ? journey.activeRegion : 0 }
  @discardableResult func travel(to index: Int) -> Bool {
    guard growing && journey.travel(to: index) else { return false }
    // Changing water never starts a chase, changes the equipped sea or moves the panel.
    refreshJourney()
    return true
  }
  func shopPreview(hat: ShopItem?, dye: ShopItem?) -> NSImage {
    var look = growthLook
    look.hat = hat
    look.dye = dye
    return look.icon(skin: skin, kind: kind)
  }
  @discardableResult func shopUse(_ item: ShopItem) -> Bool {
    guard growing else { return false }
    if item == .snack {
      var used = false
      reward(source: item.title) { used = $0.use(item) }
      return used
    }
    guard journey.use(item) else { return false }
    // Preserve the current pose, including any evolution still waiting to surface.
    lookState.market = journey.harbor
    lookState.hat = journey.hat
    lookState.dye = journey.dye
    settings?.updatePreview()
    refreshJourney()
    return true
  }
  var syncSelection: Set<QuotaSource> {
    get { Set((prefs.stringArray(forKey: "quotaSync") ?? []).compactMap(QuotaSource.init)) }
    set {
      prefs.set(newValue.map { $0.rawValue }.sorted(), forKey: "quotaSync")
      connectUsage()
      refreshJourney()
    }
  }
  var monitorWhilePaused: Bool {
    get { prefs.bool(forKey: "monitorWhilePaused") }
    set {
      prefs.set(newValue, forKey: "monitorWhilePaused")
      connectUsage()
      refreshJourney()
    }
  }
  var monitoringAI: Bool { growing || monitorWhilePaused }
  func refreshLimits(afterWake: Bool = false) {
    guard monitoringAI else { return }
    for reader in usage.values { reader.refreshLimits() }
    quotaSync.refresh(afterWake: afterWake) { [weak self] in self?.refreshJourney() }
  }
  func connectUsage() {
    quotaSync.configure(monitoringAI && !CommandLine.arguments.contains("--measure") ? syncSelection : []) {
      [weak self] in self?.refreshJourney()
    }
    let enabled: Set<String> =
      monitoringAI && !CommandLine.arguments.contains("--measure") ? sources : []
    claudeStatus.monitor(enabled.contains("Claude Code")) { [weak self] in self?.refreshJourney() }
    // Keep the offsets and pending events of any source that stays connected.
    for key in Set(usage.keys).subtracting(enabled) { usage.removeValue(forKey: key)?.stop() }
    if enabled.isEmpty { bait.pending = nil }
    let names = Set(enabled.map(Allowance.key))
    glance.activity = glance.activity.filter { names.contains($0.key) }
    if !monitoringAI { glance.trends.removeAll() }
    for key in enabled where usage[key] == nil {
      #if DRIFT_TEST
        let reader = AIUsage(home: testHome, environment: [:])
      #else
        let reader = AIUsage()
      #endif
      usage[key] = reader
      reader.onLinkChange = { [weak self] in self?.refreshJourney() }
      reader.start(enabled: [key]) { [weak self, weak reader] source, tokens, cached in
        guard let self, let reader, self.usage[key] === reader, self.monitoringAI else { return }
        // A native reader takes precedence over the shared legacy bridge.
        guard key != "Other" || source == key || self.usage[source] == nil else { return }
        if self.growing {
          self.receiveUsage(source, tokens, cached)
        } else {
          // Monitoring without growth is session-only. Never mutate Journey or drop food.
          self.pulse.record(source, tokens, cached)
          self.refreshJourney()
        }
      }
    }
  }
  func enableGrowth(_ enabled: Bool) {
    if growing != enabled && monitorWhilePaused {
      // Prevent queued or accumulated pre-growth usage from becoming new XP.
      for reader in usage.values { reader.stop() }
      usage.removeAll()
    }
    growing = enabled
    prefs.set(enabled, forKey: "growthEnabled")
    if enabled { journey.begin() }
    if !enabled { bait.pending = nil }
    applyProfile()
    connectUsage()
    refreshJourney()
  }
  func applyProfile() {
    cancelPlay()
    rewards = XPFeedback()
    pendingShow = false
    lookState = growthLook
    companionImage = nil
    resetParty()
    guideSwimmers.removeAll()
    trick = 0
    if growing { kind = journey.whale.species }
    configure()
    sample()
    depth = 47 * base + rest * 34
    if swimming && !holding && game == 0 { resume(at: positionNow, time: now()) }
    settings?.updatePreview()
    refreshJourney()
  }
  func refreshJourney() {
    updateBar()
    (popover?.contentViewController?.view as? DriftTabs)?.update()
    logbook?.refresh()
  }
  func reward(
    source: String = "Play", tokens: Int = 0, bonus: Bool = false, _ work: (Journey) -> Void
  ) {
    guard growing else { return }
    let before = journey.whale
    work(journey)
    let after = journey.whale
    if after.xp > before.xp {
      rewards.record(
        before: before.xp, after: after.xp, source: source, tokens: tokens,
        bonus: bonus, time: now())
    }
    if after.level > before.level && !prefs.bool(forKey: "quietEvolution")
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && focus < 2
    {
      sparkUntil = now() + 2
    }
    if before.stage != after.stage { pendingShow = true }
    if !pendingShow && (trick != 8 || evolutionSurfaced) {
      lookState = growthLook
      updateSize()
      if before.level != after.level || before.markingProgress.count != after.markingProgress.count {
        settings?.updatePreview()
      }
    }
    refreshJourney()
  }
  func updateSize() {
    let old = base
    base = Double(min(160, max(75, prefs.integer(forKey: "size")))) / 100 * lookState.width / 112
    if abs(old - base) > 0.0001 {
      refreshDisplayGuides()
      depth = 47 * base + rest * 34
      sample()
    }
  }
  func checkEvolution() {
    guard growing && pendingShow else { return }
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if swimming && !reduced && !prefs.bool(forKey: "quietEvolution") {
      guard
        game == 0 && !holding && !aligning && !bait.isChasing && !swimmingPose.turning && trick == 0
          && focus < 2 && deadline == 0 && inputIdle && !resting
      else { return }
      evolutionSurfaced = false
      trick = 8
      trickStart = now()
      sparkUntil = trickStart + 3
    } else {
      lookState = growthLook
      updateSize()
      settings?.updatePreview()
    }
    pendingShow = false
  }
  @objc func openJourney() { showLog(0) }
  func showLog(_ page: Int) {
    popover?.close()
    if logbook == nil { logbook = Logbook(self) }
    logbook?.show(page)
  }
}
extension SwiftWhale {
  var partner: Int {
    get {
      guard
        partnerIndex >= 0 && journey.pod.indices.contains(partnerIndex)
          && partnerIndex != journey.active
      else { return -1 }
      return partnerIndex
    }
    set {
      partnerIndex = newValue
      prefs.set(newValue + 1, forKey: "podPartner")
    }
  }
}
