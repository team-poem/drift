import AppKit

// Display coordinates stay in AppKit points. Two edges of one display can
// have different corrections, even in layouts with more than one route home.
struct DisplayLink {
  let a, b: Int  // left then right, or upper then lower
  let key: String
  let center, limit: Double
  private let edgeInfo: Passage
  private let origin, clearance: Double
  private let targetLow, targetHigh: Double
  let portraitPair: Bool
  // Only the reference point must lie in the shared interval. Its transformed
  // counterpart can use the entire safe height of the portrait display.
  var offsetBounds: ClosedRange<Double> {
    guard portraitPair else { return -limit...limit }
    let low = ceil(targetLow - center - (edgeInfo.hi - clearance - center) * ratio)
    let high = floor(targetHigh - center - (edgeInfo.lo + clearance - center) * ratio)
    return min(0, low)...max(0, high)
  }
  private(set) var guide: Double
  private(set) var offset = 0.0, ratio = 1.0
  private(set) var edited = false
  var vertical: Bool { edgeInfo.vertical }
  var edge: Double { edgeInfo.edge }
  var calibrated: Bool { offset != 0 || ratio != 1 }
  var alignment: Alignment {
    Alignment(
      side: Int32(b), edge: edge, center: center, offset: offset, ratio: ratio, vertical: vertical)
  }

  func other(_ screen: Int) -> Int? { screen == a ? b : screen == b ? a : nil }

  func passage(from screen: Int) -> Passage {
    var result = edgeInfo
    let forward = vertical ? -1.0 : 1.0
    result.dir = screen == a ? forward : -forward
    result.calibrated = calibrated
    result.crossingY = guide
    return result
  }

  private init(
    a: Int, b: Int, edge: Passage, frames: [Display], ids: [String], lane: Int, base: Double,
    prefs: UserDefaults
  ) {
    self.a = a
    self.b = b
    edgeInfo = edge
    let first = frames[a].frame
    let second = frames[b].frame
    let span = edge.hi - edge.lo
    let inset = min(92 * max(1, base), span / 2)
    let middle = (edge.lo + edge.hi) / 2
    let anchor = edge.vertical || lane == 1 ? middle : lane == 2 ? edge.hi - inset : edge.lo + inset
    center = min(edge.hi, max(edge.lo, round(anchor)))
    guide = center
    origin = edge.vertical ? first.minX : first.minY
    portraitPair = !edge.vertical && (first.height > first.width || second.height > second.width)
    limit =
      portraitPair ? max(first.height, second.height) : min(300, span / 2 - min(105, span / 4))
    clearance = min(span / 4, max(65, (edge.vertical ? 66 : 36) * base + 10))

    let target = frames[b].safe
    targetLow = portraitPair ? min(edge.lo, target.minY) + clearance : edge.lo + clearance
    targetHigh = portraitPair ? max(edge.hi, target.maxY) - clearance : edge.hi - clearance
    func part(_ i: Int, _ frame: CGRect) -> String {
      String(format: "-%@-%.0fx%.0f", ids[i], frame.width, frame.height)
    }
    let left = part(a, first)
    let right = part(b, second)
    let delta = (edge.vertical ? second.minX : second.minY) - origin
    key =
      "alignment-v2-" + (edge.vertical ? "V" : "H") + left + right + String(format: "-%.0f", delta)
    if let stored = prefs.dictionary(forKey: key) as? [String: Double] {
      restore(stored, origin: origin)
    } else if !edge.vertical {
      // v1 measured both heights from the primary display. Either member of
      // the old pair could have been primary before another screen was added.
      for primary in [first.minY, second.minY] {
        let legacy =
          "alignment-v1" + left + String(format: "-%.0f", first.minY - primary)
          + right + String(format: "-%.0f", second.minY - primary)
        if let stored = prefs.dictionary(forKey: legacy) as? [String: Double] {
          restore(stored, origin: primary)
          save(to: prefs)
          break
        }
      }
    }
  }

  static func discover(
    _ frames: [Display], ids: [String], lane: Int, base: Double, prefs: UserDefaults
  ) -> [DisplayLink] {
    guard ids.count == frames.count else { return [] }
    // Some virtual displays supply only the same model name. Give each
    // one a stable position in the arrangement, independent of array order.
    var names = ids
    if Set(ids).count != ids.count {
      let groups = Dictionary(grouping: frames.indices, by: { ids[$0] })
      for indices in groups.values where indices.count > 1 {
        let ordered = indices.sorted {
          let a = frames[$0].frame
          let b = frames[$1].frame
          return a.minX == b.minX ? a.maxY > b.maxY : a.minX < b.minX
        }
        for (rank, i) in ordered.enumerated() { names[i] += "#\(rank)" }
      }
    }
    var links = [DisplayLink]()
    for i in frames.indices {
      for j in (i + 1)..<frames.endIndex {
        var p = Passage()
        guard linkScreens(frames[i], frames[j], &p) else { continue }
        let firstIsAnchor = p.vertical ? p.dir < 0 : p.dir > 0
        let (a, b) = firstIsAnchor ? (i, j) : (j, i)
        links.append(
          DisplayLink(
            a: a, b: b, edge: p, frames: frames, ids: names, lane: lane, base: base, prefs: prefs))
      }
    }
    return links.sorted {
      let x = frames[$0.a].frame
      let y = frames[$1.a].frame
      if x.minX != y.minX { return x.minX < y.minX }
      if x.maxY != y.maxY { return x.maxY > y.maxY }
      if $0.vertical != $1.vertical { return !$0.vertical }
      return $0.vertical ? $0.center < $1.center : $0.center > $1.center
    }
  }

  private mutating func restore(_ stored: [String: Double], origin: Double) {
    let percent = stored["percent"] ?? 100
    let anchor = stored["anchor"].map { $0 + origin } ?? (edgeInfo.lo + edgeInfo.hi) / 2
    let amount = (stored["offset"] ?? 0) + (center - anchor) * (percent / 100 - 1)
    guard amount.isFinite, percent.isFinite else { return }
    adjust(amount, percent)
    edited = false
  }

  mutating func adjust(_ amount: Double, _ percent: Double) {
    let initialOffset = offset
    let initialRatio = ratio
    ratio = min(170, max(50, round(percent))) / 100
    offset = min(offsetBounds.upperBound, max(offsetBounds.lowerBound, round(amount)))
    let low = edgeInfo.lo + clearance
    let high = edgeInfo.hi - clearance
    // Keep each guide visible on its own display.
    let lo = max(low, center + (targetLow - center - offset) / ratio)
    let hi = min(high, center + (targetHigh - center - offset) / ratio)
    guide = min(hi, max(lo, center))
    edited = edited || offset != initialOffset || ratio != initialRatio
  }

  func save(to prefs: UserDefaults) {
    // An explicit zero overrides any retained v1 preference after a reset.
    prefs.set(
      ["anchor": center - origin, "offset": offset, "percent": round(ratio * 100)], forKey: key)
  }
}

extension SwiftWhale {
  func pointer() -> CGPoint { NSEvent.mouseLocation }

  func pairKey() -> String {
    displayLinks.indices.contains(selectedLink) ? displayLinks[selectedLink].key : ""
  }

  func selectLink(_ index: Int) {
    guard displayLinks.indices.contains(index) else {
      selectedLink = 0
      alignment = Alignment(side: -1, edge: 0, center: 0, offset: 0, ratio: 1, vertical: false)
      guideY = 0
      range = 0
      hasAlignment = false
      return
    }
    selectedLink = index
    let link = displayLinks[index]
    alignment = link.alignment
    hasAlignment = link.calibrated
    guideY = link.guide
    range = link.limit
  }

  func applyAlignment(_ offset: Double, _ percent: Double) {
    guard displayLinks.indices.contains(selectedLink) else { return }
    displayLinks[selectedLink].adjust(offset, percent)
    selectLink(selectedLink)
  }

  func saveLinks() {
    for link in displayLinks where link.edited { link.save(to: prefs) }
  }

  func loadAlignment() {
    let previous = pairKey()
    let ids = physical.indices.map { index -> String in
      guard layout.indices.contains(index) else { return "test-display-\(index)" }
      let screen = layout[index]
      if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
        let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
      {
        return CFUUIDCreateString(nil, uuid) as String
      }
      return screen.localizedName
    }
    displayLinks = DisplayLink.discover(physical, ids: ids, lane: lane, base: base, prefs: prefs)
    // Settings may refresh a lane or size mid-chase. Finish the current
    // crossing using its original anchor unless the pair has disappeared.
    if let chase = chaseLink, connection(chase.link.a, chase.link.b)?.key != chase.link.key {
      chaseLink = nil
    }
    selectLink(displayLinks.firstIndex { $0.key == previous } ?? 0)
  }
}

extension DisplayLink {
  // At the edge the two pieces use the exact calibration. Ease back into
  // desktop coordinates before the next route begins, so offsets and scale
  // factors never accumulate around a cycle.
  func projection(
    at p: CGPoint, reach: Double, scale: Double, strength: Double = 1
  ) -> Alignment? {
    let d = vertical ? edge - p.y : p.x - edge
    guard calibrated, d < reach, strength > 0 else { return nil }
    let flat = min(0.2 * reach, (vertical ? 39 : 68) * scale)
    let blend = smooth((d - flat) / max(1, reach - flat))
    var result = alignment
    let tangent = vertical ? p.x : p.y
    result.center = guide + (tangent - guide) * blend
    let amount = (1 - blend) * strength
    result.offset = (offset + (guide - center) * (ratio - 1)) * amount
    result.ratio = 1 + (ratio - 1) * amount
    return result
  }
}

struct DisplayTransfer {
  let from: Int
  let link: DisplayLink
  let reach: Double
}

extension SwiftWhale {
  func connection(_ i: Int, _ j: Int) -> DisplayLink? {
    displayLinks.first { $0.other(i) == j }
  }

  // Straight approaches for roaming and chases extend past the entire body.
  func approachLength(_ link: DisplayLink) -> Double {
    let a = physical[link.a].frame
    let b = physical[link.b].frame
    let room = link.vertical ? min(a.height, b.height) : min(a.width, b.width)
    let cruise = max(130 * max(base, scale), abs(link.offset) * 1.4 + 100)
    return min(room * 0.42, cruise)
  }

  private func activeTransfer() -> DisplayTransfer? {
    guard !displayLinks.isEmpty else { return nil }
    let link: DisplayLink
    if aligning {
      guard displayLinks.indices.contains(selectedLink) else { return nil }
      link = displayLinks[selectedLink]
    } else if lane == 3 {
      // The approach curve can start near any edge. Only its following
      // straight segment runs from one side of this crossing to the other.
      guard gateStage == 2, let active = connection(screenIndex, destination), active.calibrated
      else { return nil }
      return DisplayTransfer(
        from: screenIndex, link: active, reach: abs(active.vertical ? gateDelta.y : gateDelta.x))
    } else {
      guard next >= 0, !entering, pass.calibrated,
        let active = connection(screenIndex, next)
      else { return nil }
      link = active
    }
    let screen = displays[link.b]
    let laneDepth = aligning ? 47 * base + 17 : depth
    let end = link.vertical ? laneY(screen, Int32(lane), laneDepth) : screen.safe.midX
    let reach = min(abs(link.edge - end) * 0.8, max(300 * base, 1.7 * abs(link.offset)))
    return DisplayTransfer(from: screenIndex, link: link, reach: reach)
  }

  // A drop or a game can begin while the whale spans both displays.
  func transferToChase() -> DisplayTransfer? {
    guard let transfer = activeTransfer() else { return nil }
    let link = transfer.link
    let distance = link.vertical ? link.edge - positionNow.y : positionNow.x - link.edge
    guard distance > -68 * scale, distance < transfer.reach else { return nil }
    return transfer
  }

  func projection(at p: CGPoint) -> Alignment? {
    guard !dragging || aligning,
      let transfer = (chasing && !aligning ? chaseLink : activeTransfer())
    else { return nil }
    // The drag and its release point are already in desktop coordinates.
    let strength =
      returnStart == 0 || aligning || chasing
      ? 1 : smooth((last - returnStart) / returnDuration)
    return transfer.link.projection(
      at: p, reach: transfer.reach, scale: scale, strength: strength)
  }

  func hitPoint(_ mouse: CGPoint, at center: CGPoint) -> CGPoint {
    guard let transform = projection(at: center),
      physical[Int(transform.side)].frame.contains(mouse)
    else { return mouse }
    return mapPoint(transform, mouse, false)
  }
}
