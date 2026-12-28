import AppKit
import OSLog

private let screenLog = Logger(subsystem: "com.team-poem.drift", category: "Displays")

// Keep a bound on the delay even when a dock sends notifications continuously.
struct ScreenBurst {
  var count = 0
  var began = 0.0
  mutating func record(_ time: Double) -> Double {
    if count == 0 { began = time }
    count += 1
    return max(0, min(0.45, began + 1.3 - time))
  }
}

extension NSScreen {
  var driftID: UInt32? {
    deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
  }
}

struct SwimAnchor {
  let id: UInt32?
  let area: CGRect
  let point: CGPoint

  // Desktop coordinates can jump when the primary display changes. Prefer
  // the same physical panel, then the nearest usable point on a survivor.
  func resolve(_ screens: [Display], ids: [UInt32?]) -> (Int, CGPoint) {
    if let id, let i = ids.firstIndex(of: id), screens.indices.contains(i) {
      let safe = screens[i].safe
      if safe == area && safe.contains(point) { return (i, point) }
      let u = (point.x - area.minX) / max(1, area.width)
      let v = (point.y - area.minY) / max(1, area.height)
      return (i, CGPoint(x: safe.minX + safe.width * limit(u, 0.01, 0.99),
                         y: safe.minY + safe.height * limit(v, 0.01, 0.99)))
    }
    var best = (0, point)
    var distance = CGFloat.infinity
    for (i, screen) in screens.enumerated() {
      let safe = screen.safe
      let box = safe.insetBy(dx: min(60, safe.width / 4), dy: min(32, safe.height / 4))
      let p = CGPoint(x: limit(point.x, box.minX, box.maxX), y: limit(point.y, box.minY, box.maxY))
      let d = hypot(p.x - point.x, p.y - point.y)
      if d < distance { best = (i, p); distance = d }
    }
    return best
  }
}

extension SwiftWhale {
  func currentAnchor() -> SwimAnchor {
    let old = physical.firstIndex { $0.frame.contains(positionNow) } ?? screenIndex
    let id = layout.indices.contains(old) ? layout[old].driftID : nil
    return SwimAnchor(id: id, area: physical.indices.contains(old) ? physical[old].safe : sea,
                      point: positionNow)
  }

  // Preserve progress through a bend even if the desktop origin or resolution changes.
  // A crossing depends on two displays and must be planned again.
  func remapCruise(from anchor: SwimAnchor, to point: CGPoint) -> Bool {
    guard lane == 3, gateStage == 0, !holding, game == 0, trick == 0,
      !anchor.area.isEmpty, !sea.isEmpty, anchor.area.contains(anchor.point) else { return false }
    let sx = sea.width / anchor.area.width
    let sy = sea.height / anchor.area.height
    if sea != anchor.area {
      for i in path.indices {
        path[i] = CGPoint(x: sea.minX + (path[i].x - anchor.area.minX) * sx,
                          y: sea.minY + (path[i].y - anchor.area.minY) * sy)
      }
      turnDrift *= sx
    }
    positionNow = point
    return true
  }

  func queueScreenChange() {
    let delay = screenBurst.record(now())
    if delay == 0 {
      settleScreens()
      return
    }
    screenTimer?.invalidate()
    screenTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
      self?.settleScreens()
    }
  }

  func settleScreens() {
    screenTimer?.invalidate()
    screenTimer = nil
    let count = screenBurst.count
    screenBurst = ScreenBurst()
    guard count > 0 else { return }
    let screens = NSScreen.screens
    let before = physical.count
    var event = "idle"
    defer {
      screenLog.notice("notifications=\(count) displays=\(before)->\(screens.count) action=\(event, privacy: .public)")
    }
    guard !paused, !locked, !sleeping, !aligning else { return }
    guard !screens.isEmpty, !blocked(), screens.allSatisfy({ !$0.visibleFrame.isEmpty }) else {
      event = "unavailable"
      if swimming { restart(1.3, displayInterrupted: true) }
      return
    }
    guard swimming else { return } // Keep the existing wake or rest timer.
    if refreshVisibleFrames(screens) {
      event = "unchanged"
      return
    }

    let anchor = currentAnchor()
    layoutDisplays(screens)
    let ids = screens.map { $0.driftID }
    let (index, point) = anchor.resolve(displays, ids: ids)
    screenIndex = index
    sea = displays[index].safe
    priorScreen = -1
    destination = -1
    chaseLink = nil
    guideSwimmers.removeAll()
    if let id = anchor.id, ids[index] == id, remapCruise(from: anchor, to: point) {
      event = "kept-curve"
      return
    }
    event = "resume"
    // Discard actions tied to the old screen edges without restarting the
    // animation clock, flipping the swimmer or granting a catch.
    clearTouch()
    bait.clear()
    if trick == 8 { lookState = growthLook }
    game = 0
    trick = 0
    sprayImage = nil
    signatureImage = nil
    companionImage = nil
    positionNow = point
    resume(at: point, time: now(), preserveHeading: true)
  }
}
