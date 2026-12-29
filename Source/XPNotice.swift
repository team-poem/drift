import AppKit

/// One award, measured from the saved XP on either side of a transaction.
/// The floating meter stays compact. The menu keeps the tool and amount.
final class XPNotice {
  let leveledUp: Bool
  var size: CGSize {
    leveledUp ? CGSize(width: 82, height: 28) : CGSize(width: 58, height: 9)
  }
  let beforeXP: Int, afterXP: Int, bonus: Bool, source: String, tokens: Int, start: Double
  var amount: Int { afterXP - beforeXP }
  var end: Double { start + (leveledUp ? 3.1 : bonus ? 2.1 : 1.7) }
  private var cachedFrame = -1
  private var cached: CGImage?
  private var below: Bool?

  init(beforeXP: Int, afterXP: Int, bonus: Bool, source: String, tokens: Int, start: Double) {
    self.leveledUp = WhaleProfile.level(at: afterXP) > WhaleProfile.level(at: beforeXP)
    self.beforeXP = beforeXP
    self.afterXP = afterXP
    self.bonus = bonus
    self.source = source
    self.tokens = tokens
    self.start = start
  }

  private func ease(_ t: Double) -> Double {
    let x = min(1, max(0, t))
    return x * x * (3 - 2 * x)
  }
  func opacity(at time: Double) -> Double {
    ease((time - start) / 0.16) * ease((end - time) / 0.42)
  }
  func rise(at time: Double) -> Double {
    (leveledUp ? 6 : 2) * ease((time - start) / 0.7)
  }

  struct Progress {
    let level: Int, current: Int, goal: Int, base: Int
    let fraction: Double
  }

  // Fill the old level before showing the new one, even on an exact level-up.
  func progress(at time: Double) -> Progress {
    let u = ease((time - start - 0.12) / 0.90)
    let xp = Double(beforeXP) + Double(amount) * u
    let level = WhaleProfile.level(at: Int(xp))
    let low = WhaleProfile.threshold(min(99, level))
    let goal = WhaleProfile.threshold(min(100, level + 1)) - low
    return Progress(
      level: level, current: min(goal, Int(xp) - low), goal: goal,
      base: min(goal, max(0, beforeXP - low)),
      fraction: min(1, (xp - Double(low)) / Double(goal)))
  }

  // Only the first second needs new pixels. Core Animation moves and fades the
  // last frame without holding a sequence of bitmaps in memory.
  func image(at time: Double) -> CGImage? {
    guard time >= start, time < end else { return nil }
    let frame = min(25, Int((time - start) * 24))
    if frame == cachedFrame { return cached }
    let meter = progress(at: start + Double(frame) / 24)
    let bounds = CGRect(origin: .zero, size: size)
    guard
      let c = CGContext(
        data: nil, width: Int(bounds.width * 2), height: Int(bounds.height * 2),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.scaleBy(x: 2, y: 2)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    let accent = bonus || leveledUp
      ? NSColor(srgbRed: 1, green: 0.82, blue: 0.37, alpha: 1)
      : NSColor(srgbRed: 0.39, green: 0.98, blue: 0.87, alpha: 1)
    let radius = leveledUp ? 9.0 : 4.5
    let box = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
    NSColor(srgbRed: 0.027, green: 0.096, blue: 0.165, alpha: 0.90).setFill()
    box.fill()
    if leveledUp {
      let label = NSAttributedString(
        string: "↑ Lv. \(WhaleProfile.level(at: afterXP))",
        attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold),
                     .foregroundColor: accent])
      label.draw(at: CGPoint(x: round((size.width - label.size().width) / 2), y: 9))
    }
    let inset = leveledUp ? 9.0 : 3.0
    let track = CGRect(x: inset, y: leveledUp ? 5 : 3, width: size.width - 2 * inset, height: 3)
    let clip = NSBezierPath(roundedRect: track, xRadius: 2.5, yRadius: 2.5)
    clip.addClip()
    NSColor.white.withAlphaComponent(0.19).setFill()
    c.fill(track)
    let filled = track.width * meter.fraction
    accent.withAlphaComponent(0.65).setFill()
    c.fill(CGRect(x: track.minX, y: track.minY, width: filled, height: track.height))
    let previous = track.width * Double(meter.base) / Double(meter.goal)
    if filled > previous {
      let start = max(0, min(filled - 2, previous))
      accent.setFill()
      c.fill(
        CGRect(x: track.minX + start, y: track.minY, width: max(2, filled - start), height: track.height))
    }
    cachedFrame = frame
    cached = c.makeImage()
    return cached
  }
}

extension XPNotice {
  func frame(
    near body: CGRect, safe: CGRect, at time: Double,
    fitsNeighbor: (CGRect) -> Bool = { _ in false }
  ) -> CGRect {
    let offset = body.height * 0.50 + 5
    // Once a side is chosen, keep it until there is no longer room, even
    // when the whale bobs back and forth near the top of the display.
    let space = offset + size.height + 12
    if below == nil || body.midY + space > safe.maxY || body.midY - space < safe.minY {
      below = body.midY + space > safe.maxY
    }
    let y =
      below == true
      ? body.midY - offset - size.height - rise(at: time)
      : body.midY + offset + rise(at: time)
    // Cross a shared edge only when the second display can show the entire overhang.
    var box = CGRect(
      origin: CGPoint(
        x: round(body.midX - size.width / 2),
        y: round(min(max(safe.minY, y), safe.maxY - size.height))), size: size)
    if box.minX < safe.minX {
      let tail = CGRect(x: box.minX, y: box.minY, width: safe.minX - box.minX, height: box.height)
      if !fitsNeighbor(tail) { box.origin.x = safe.minX }
    } else if box.maxX > safe.maxX {
      let tail = CGRect(x: safe.maxX, y: box.minY, width: box.maxX - safe.maxX, height: box.height)
      if !fitsNeighbor(tail) { box.origin.x = safe.maxX - box.width }
    }
    return box
  }
}

// Combine rapid gains and keep one follow-up while a level or a catch is on screen.
struct XPFeedback {
  private var current: XPNotice?
  private var next: XPNotice?

  mutating func visible(at time: Double) -> XPNotice? {
    if let active = current, time >= active.end {
      current = next
      next = nil
      if let current, time >= current.end { self.current = nil }
    }
    return current
  }

  mutating func record(
    before: Int, after: Int, source: String, tokens: Int, bonus: Bool, time: Double
  ) {
    guard after > before else { return }
    let active = visible(at: time)
    let protect = !bonus && (active?.leveledUp == true || active?.bonus == true)
    let queuedAfter = protect ? active?.end : nil
    let prior = queuedAfter == nil ? active : next
    var old: XPNotice?
    if let prior,
      !bonus && !prior.bonus && prior.afterXP == before
        && (prior.tokens == 0) == (tokens == 0) && time - prior.start < 1.1
    {
      old = prior
    }
    let count = (old?.tokens ?? 0).addingReportingOverflow(tokens)
    let sameSource = old == nil || old?.source == source
    let notice = XPNotice(
      beforeXP: old?.beforeXP ?? before, afterXP: after, bonus: bonus,
      source: sameSource ? source : tokens == 0 ? "Activity" : "AI tools",
      tokens: count.overflow ? Int.max : count.partialValue,
      start: old?.start ?? queuedAfter ?? time)
    if queuedAfter != nil {
      next = notice
    } else {
      current = notice
      next = nil
    }
  }
}
