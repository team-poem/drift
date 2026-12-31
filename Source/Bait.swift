import AppKit
import QuartzCore

// Keep the food in its own tiny, click-through window. A single surface covering
// both the menu bar and the swimmer would be as large as the display.
final class Bait {
  static let thresholds = [5000, 1000, 20000, 0]
  static let approachSpeed = 385.0
  struct Drop {
    let source: String
    let queued: Double
  }
  var gate = BubbleGate()
  private var diameter = 48.0
  private var gold = false
  var pending: Drop?, scheduled: Drop?
  var nextDrop = 0.0, origin = CGPoint.zero, destination = CGPoint.zero, point = CGPoint.zero
  var biteTime = -100.0, spawnTime = 0.0, phase = 0.0
  var run = FeedingRun()
  var chaseLimit = 14.0
  var isChasing = false, automatic = false
  var color = 0xffc95c, display = 0, lastDirection = 1.0
  private var panel: NSPanel?
  private var layer: CALayer?
  private var lastPhase = -1
  private var frames = [CGImage]()
  #if DRIFT_TEST
    var testPanel: NSPanel? { panel }
    var offscreen = false
    var rendered: Bool { layer?.contents != nil && (panel?.alphaValue ?? 0) > 0 }
  #endif

  func count(_ fresh: Int, total: Int, source: String, threshold: Int, time: Double) {
    guard threshold > 0 && fresh > 0 && total / threshold > max(0, total - fresh) / threshold else {
      return
    }
    // Collapse a burst of writes, including a single very large response, into one meal.
    pending = Drop(source: source, queued: time)
  }
  func clear() {
    isChasing = false
    automatic = false
    scheduled = nil
    panel?.orderOut(nil)
    layer?.contents = nil
    frames.removeAll()
    lastPhase = -1
  }
  func prepare(_ tint: Int, hunt: Bool, region: Int, ring: Bool = false) {
    if panel == nil {
      let w = floatingPanel(.food)
      w.setContentSize(NSSize(width: 48, height: 48))
      let v = NSView(frame: NSRect(x: 0, y: 0, width: 48, height: 48))
      let l = CALayer()
      l.magnificationFilter = .nearest
      l.minificationFilter = .nearest
      v.layer = l
      v.wantsLayer = true
      w.contentView = v
      panel = w
      layer = l
    }
    diameter = ring ? 80 : 48
    panel?.setContentSize(.init(width: diameter, height: diameter))
    color = tint
    if ring {
      gate = BubbleGate()
      makeRing(false)
      return
    }
    lastPhase = -1
    frames = (0..<8).map {
      habitatBaitSprite(region, phase: $0, hunt: hunt, accent: automatic ? tint : nil)
    }
  }
  func makeRing(_ bright: Bool) {
    if bright == gold && lastPhase >= 0 && frames.first?.width == 80 { return }
    gold = bright
    lastPhase = -1
    frames = (0..<8).map { index in
      var pixels = [UInt32](repeating: 0, count: 6400)
      bubbleArt(&pixels, Int32(index), bright ? 1 : 0)
      return reefBitmap(pixels, 80)
    }
  }
  func draw(at position: CGPoint, time: Double, fade: Double) {
    guard let panel, let layer, !frames.isEmpty else { return }
    let k = Int(max(0, time) * 10) % frames.count
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    if k != lastPhase {
      layer.contents = frames[k]
      lastPhase = k
    }
    let alpha = limit(fade, 0, 1)
    if abs(panel.alphaValue - alpha) > 0.005 { panel.alphaValue = alpha }
    panel.setFrameOrigin(
      CGPoint(x: round(position.x) - diameter / 2, y: round(position.y) - diameter / 2))
    #if DRIFT_TEST
      if offscreen { return }
    #endif
    if !panel.isVisible { panel.orderFrontRegardless() }
  }
  var showing: Bool { panel?.isVisible == true }
  var clickThrough: Bool { panel?.ignoresMouseEvents == true }
}

extension SwiftWhale {
  var chasing: Bool { game == 3 || game == 5 || game == 6 || game == 7 }
  var threshold: Int { Bait.thresholds[dropSetting] }
  var feedingEnabled: Bool {
    growing && threshold > 0 && !paused && !locked && !sleeping && !aligning
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }
  func receiveUsage(_ source: String, _ fresh: Int, _ cached: Int) {
    guard growing else { return }
    pulse.record(source, fresh, cached)
    reward(source: source, tokens: fresh) { $0.tokens(source, fresh, cached) }
    if feedingEnabled && !blocked() {
      bait.count(fresh, total: journey.newToday, source: source, threshold: threshold, time: now())
      checkFood(now())
    }
  }
  @objc func newDay() {
    bait.pending = nil
    rewards = XPFeedback()
    guard growing else { return }
    if !pendingShow && trick != 8 { lookState = growthLook }
    refreshJourney()
  }
  func checkFood(_ t: Double) {
    guard let drop = bait.pending else { return }
    guard
      feedingEnabled && sources.contains(AIUsage.source(for: drop.source, enabled: sources))
        && t - drop.queued < 150
    else {
      bait.pending = nil
      return
    }
    guard party.idle < 300 && ambient.active == 0 && t >= bait.nextDrop && idleForPlay && !pendingShow else { return }
    bait.pending = nil
    bait.nextDrop = t + 45
    startDrop(source: drop.source)
    bait.scheduled = drop
  }
  // Only a focus timer puts a live drop back in the queue. Keep the original
  // expiry and never replace a newer meal or interrupt a manual game.
  func deferAutomaticDrop(at t: Double) {
    guard game == 5, let meal = bait.scheduled, bait.automatic else { return }
    if bait.pending == nil && t - meal.queued < 150 { bait.pending = meal }
    cancelPlay()
  }
  var idleForPlay: Bool {
    guard
      swimming && !paused && !aligning && !locked && !sleeping && game == 0 && trick == 0
        && queued == 0 && now() >= resultUntil
        && !holding && !swimmingPose.turning && look < 0.05 && clickDue == 0 && diving == 0
        && focus < 2 && popover == nil && deadline == 0 && !blocked() && now() - start > 1
        && (panel?.isOnActiveSpace ?? false)
    else { return false }
    return inputIsQuiet(
      keyIdle: CGEventSource.secondsSinceLastEventType(
        .combinedSessionState, eventType: .keyDown))
  }
  func ambientPlay(_ t: Double) {
    if bait.pending != nil { checkFood(t) }
    guard t >= nextIdlePlay && swimming && prefs.bool(forKey: "ambientPlay") else { return }
    guard ambientDue(&ambient, party.idle) != 0, idleForPlay, !pendingShow, ocean.breathing == 0,
      gateStage != 2, course.mode == 0, reaction.depth == 0, returnStart == 0, attenuation > 0.95,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    else {
      nextIdlePlay = t + 3
      return
    }
    var side = positionNow.y < sea.midY ? 1.0 : -1.0
    if kind == 3, let friend = guideSwimmers.first {
      side = friend.frame.midY > positionNow.y ? 1 : -1
    }
    if ambientBegin(&ambient, Int32(kind), side, party.mask) != 0 {
      turnSign = 1
      trigger(4, manual: false)
      ambient.automaticSignature = 1
    }
    nextIdlePlay = t + Double.random(in: 78...110)
  }
  func cancelPlay() {
    if game != 0 || trick != 0 {
      game = 0
      queued = 0
      trick = 0
      sprayImage = nil
      bait.clear()
      if swimming && !holding { resume(at: positionNow, time: now()) }
    }
  }
  func startDrop(source: String?, barFrame: CGRect? = nil) {
    guard swimming && !holding else { return }
    let t = now()
    game = 5
    playStart = t
    focus = 0
    diving = 0
    bait.run = FeedingRun()
    bait.isChasing = true
    bait.automatic = source != nil
    bait.biteTime = -100
    bait.phase = Double.random(in: 0...6.28)
    startChase()
    let bar = barFrame ?? status?.button?.window?.frame
    var screen = screenIndex
    var launchX = sea.midX
    if let frame = bar,
      let index = displays.firstIndex(where: {
        $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
      }),
      index == screenIndex || hop(to: index) != screenIndex
    {
      screen = index
      launchX = frame.midX
    }
    let area = displays[screen].safe
    let bounds = feedingArea(area)
    bait.display = screen
    bait.origin = CGPoint(x: limit(launchX, area.minX + 20, area.maxX - 20), y: area.maxY - 11)
    let spread = min(300, area.width * 0.28)
    let side = bait.origin.x > area.midX ? -1.0 : 1.0
    let offset = Double.random(in: 0.42...1) * spread * side
    bait.destination = CGPoint(
      x: limit(bait.origin.x + offset, bounds.minX, bounds.maxX),
      y: limit(area.minY + area.height * Double.random(in: 0.25...0.53), bounds.minY, bounds.maxY))
    setChaseLimit(from: positionNow, elapsed: 0)
    bait.point = bait.origin
    bait.prepare(source.map(providerColor) ?? 0xffb94b, hunt: false, region: habitat)
    if source == nil { reward { $0.play() } }
  }
  func setChaseLimit(from p: CGPoint, elapsed: Double) {
    // Each hop can cross a full display. Allow time to turn and catch the drifting fish.
    let distance =
      screenIndex == bait.display
      ? hypot(bait.destination.x - p.x, bait.destination.y - p.y)
      : hypot(sea.width, sea.height)
    bait.chaseLimit = max(14, elapsed + distance / (feedingSpeed(Int32(kind)) * 0.92) + 5)
  }
  func startChase() {
    // positionNow already includes all free-swim offsets.
    ocean.offset = 0
    ocean.offsetSpeed = 0
    ocean.detour = 0
    pursuit = CGPoint(x: speed * swimmingPose.heading, y: speed * sin(swimmingPose.inclination))
    chaseLink = transferToChase()
    screenIndex = screen(at: positionNow)
    sea = displays[screenIndex].safe
    chaseX = positionNow.x - sea.minX
    chaseY = positionNow.y - sea.minY
    score = 0
    heartUntil = 0
    returnStart = 0
    hoverUntil = 0
    touch = Gesture()
    swimmingPose.edgeDuration = 0
  }
  private func feedingArea(_ area: CGRect) -> CGRect {
    // Leave room for the mouth, the rest of the body and the drifting food.
    let size = max(1, scale)
    return area.insetBy(
      dx: min(area.width * 0.42, 120 * size), dy: min(area.height * 0.42, 70 * size))
  }
  func placePrey(at p: CGPoint, time t: Double) {
    bait.display = screenIndex
    if game == 7 && bait.gate.cleared > 0 && bait.gate.cleared % 4 == 0 {
      let adjacent = displayLinks.compactMap { $0.other(screenIndex) }
      if let next = adjacent.randomElement() { bait.display = next }
    }
    let area = displays[bait.display].safe
    let radius = min(255, 0.31 * min(area.width, area.height))
    let bounds = feedingArea(area)
    var best = CGPoint(x: area.midX, y: area.midY)
    var bestDistance = -1.0
    let phase = Double.random(in: 0...6.28)
    for i in 0..<9 {
      let angle = phase + 2 * .pi * Double(i) / 9
      let x = limit(p.x + radius * cos(angle), bounds.minX, bounds.maxX)
      let y = limit(p.y + radius * sin(angle), bounds.minY, bounds.maxY)
      let distance = hypot(x - p.x, y - p.y)
      if distance > bestDistance {
        bestDistance = distance
        best = CGPoint(x: x, y: y)
      }
      if distance > radius * 0.83 { break }
    }
    bait.destination = best
    bait.point = best
    bait.spawnTime = t
  }
  func slalom(_ p: CGPoint, _ t: Double, _ elapsed: Double) {
    let m = mouth(p)
    if screenIndex == bait.display && chaseLink == nil && elapsed < 30 {
      let points = bubblePass(&bait.gate, m.x - bait.point.x, m.y - bait.point.y)
      if points > 0 {
        score += Int(points)
        placePrey(at: m, time: t)
        updateBar()
      }
    } else {
      bait.gate.armed = 0
      bait.gate.inside = 0
    }
    bait.makeRing(bait.gate.inside != 0 || bait.gate.combo > 0)
    bait.draw(at: bait.point, time: quietPod ? 0 : elapsed, fade: 1)
  }
  func preyStep(_ t: Double, elapsed: Double, dt: Double = 0) {
    let u = limit(elapsed / 1.65, 0, 1)
    var alpha = smooth(elapsed / 0.18)
    if game == 5 {
      let v = smooth(u)
      let arc = 22 * sin(.pi * u) * sin(.pi * u * 2)
      bait.point.x = bait.origin.x + (bait.destination.x - bait.origin.x) * smooth(u) + arc
      bait.point.y = bait.origin.y + (bait.destination.y - bait.origin.y) * v
      if t >= bait.biteTime && bait.biteTime > 0 { return }
    } else {
      alpha = smooth((t - bait.spawnTime) / 0.19)
      bait.point = bait.destination
    }
    let drift = game == 6 ? t - bait.spawnTime : max(0, elapsed - 1.65)
    let bob = game == 6 ? 1 : smooth(drift / 0.32)
    bait.point.x += 14 * bob * sin(drift * 1.6)
    bait.point.y += 6 * bob * sin(drift * 3)
    if game == 5 && screenIndex == bait.display && chaseLink == nil {
      let jaw = mouth(positionNow)
      let dx = jaw.x - bait.point.x, dy = jaw.y - bait.point.y
      let draw = feedingDraw(&bait.run, dx, dy, pitch, scale, elapsed, swimmingPose.bank, dt)
      bait.point.x += draw.x
      bait.point.y += draw.y
    }
    bait.draw(at: bait.point, time: elapsed, fade: alpha)
  }
  func mouth(_ p: CGPoint) -> CGPoint {
    if game == 5 || game == 6 {
      let jaw = feedingJaw(Int32(kind), scale, swimmingPose.heading, pitch)
      return CGPoint(x: p.x + jaw.x, y: p.y + jaw.y)
    }
    let half = (kind >= 4 ? 46.0 : 43.0) * scale * swimmingPose.heading
    return CGPoint(x: p.x + half * cos(pitch), y: p.y + half * sin(pitch) - 3 * scale)
  }
  func catchPrey(_ p: CGPoint, time t: Double, elapsed: Double) {
    let m = mouth(p)
    let caught =
      screenIndex == bait.display && chaseLink == nil && swimmingPose.bank < 0.35
      && hypot(m.x - bait.point.x, m.y - bait.point.y) < (game == 5 ? 6 : 10)
    if game == 5 {
      if caught && elapsed > 0.24 && bait.biteTime < 0 {
        let automatic = bait.automatic
        bait.biteTime = t
        bait.clear()
        if automatic {
          reward(source: "Catch", bonus: true) { $0.catchTokenFish() }
        }
      }
      if (bait.biteTime > 0 && t - bait.biteTime > 0.43) || elapsed >= bait.chaseLimit {
        game = 0
        bait.clear()
        resume(at: p, time: t)
      }
    } else if game == 6 {
      if caught && t - bait.spawnTime > 0.24 && elapsed < 20 {
        score += 1
        heartUntil = elapsed + 0.6
        bait.biteTime = t
        if score == 5 && growing {
          reward(source: "Fish Hunt") { if $0.completeHunt(score) { self.bonusUntil = t + 3 } }
        }
        placePrey(at: m, time: t)
        updateBar()
      }
    }
  }
  func finishChase(_ p: CGPoint, time t: Double) {
    resultWasHunt = game == 6
    resultWasRing = game == 7
    let key = resultWasRing ? "Slalom" : resultWasHunt ? "Hunt" : "Score"
    prefs.set(score, forKey: "last" + key)
    prefs.set(max(score, prefs.integer(forKey: "best" + key)), forKey: "best" + key)
    resultUntil = t + 5
    game = 0
    bait.clear()
    resume(at: p, time: t)
    updateBar()
  }
}
