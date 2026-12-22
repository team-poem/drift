import AppKit

/// One award, measured from the saved XP on either side of a transaction.
/// The amount is in XP. The smaller count beside a tool is in tokens.
final class XPNotice {
  static let size = CGSize(width: 190, height: 48)
  let beforeXP: Int, afterXP: Int, bonus: Bool, source: String, tokens: Int, start: Double
  var amount: Int { afterXP - beforeXP }
  var end: Double { start + (bonus ? 3.1 : 2.6) }
  private var cachedFrame = -1
  private var cachedKorean = false
  private var cached: CGImage?
  private var below: Bool?

  init(beforeXP: Int, afterXP: Int, bonus: Bool, source: String, tokens: Int, start: Double) {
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
    7 * ease((time - start) / 0.55) + 5 * ease((time - start) / (end - start))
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
    if frame == cachedFrame && cachedKorean == DriftLanguage.korean { return cached }
    let meter = progress(at: start + Double(frame) / 24)
    let bounds = CGRect(origin: .zero, size: Self.size)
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
    let accent =
      bonus
      ? NSColor(srgbRed: 1, green: 0.82, blue: 0.37, alpha: 1)
      : NSColor(srgbRed: 0.39, green: 0.98, blue: 0.87, alpha: 1)
    let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
    NSColor(srgbRed: 0.027, green: 0.096, blue: 0.165, alpha: 0.96).setFill()
    box.fill()
    accent.withAlphaComponent(0.65).setStroke()
    box.lineWidth = 1
    box.stroke()
    func label(
      _ s: String, _ x: Double, _ y: Double, _ size: Double, _ color: NSColor,
      right: Bool = false
    ) -> Double {
      let a = NSAttributedString(
        string: s,
        attributes: [
          .font: NSFont.monospacedDigitSystemFont(
            ofSize: size, weight: size > 11 ? .bold : .semibold), .foregroundColor: color,
        ])
      let rect = a.size()
      let left = right ? x - rect.width : x
      a.draw(at: CGPoint(x: left, y: y - rect.height / 2))
      return right ? left : x + rect.width
    }
    // A pixel glint echoes the fish sprite.
    accent.setFill()
    for i in -3...3 {
      let w = abs(i) == 0 ? 4 : abs(i) == 1 ? 2 : 1
      c.fill(CGRect(x: 15 - w, y: 30 + i, width: w * 2, height: 1))
    }
    let title = bonus ? tr("+\(amount) BONUS XP", "보너스 +\(amount) XP") : "+\(amount) XP"
    _ = label(title, 24, 31.5, 12.5, accent)
    let up = meter.level > WhaleProfile.level(at: beforeXP)
    let tool = ["Claude Code": "Claude", "Gemini CLI": "Gemini"][source] ?? local(source)
    let detail = tokens > 0 ? "\(tool) · \(UsagePulse.compact(tokens))" : local(source)
    _ = label(
      up ? tr("LEVEL UP", "레벨 업") : detail, Self.size.width - 11, 31, 10, .white, right: true)
    let left = ceil(label("Lv.\(meter.level)", 11, 14, 10.5, .white)) + 6
    _ = label(
      meter.level == 100 ? tr("MAX", "최고") : "\(meter.current) / \(meter.goal)",
      Self.size.width - 11, 14, 10, .white, right: true)
    // Keep the scale fixed when the counter goes from 9 to 10 or 99 to 100.
    let right = Self.size.width - (meter.goal >= 100 ? 71 : 60)
    let track = CGRect(x: left, y: 11.5, width: right - left, height: 5)
    let clip = NSBezierPath(roundedRect: track, xRadius: 2.5, yRadius: 2.5)
    clip.addClip()
    NSColor.white.withAlphaComponent(0.19).setFill()
    c.fill(track)
    let filled = track.width * meter.fraction
    accent.withAlphaComponent(0.65).setFill()
    c.fill(CGRect(x: left, y: track.minY, width: filled, height: track.height))
    let previous = track.width * Double(meter.base) / Double(meter.goal)
    if filled > previous {
      let start = max(0, min(filled - 2, previous))
      accent.setFill()
      c.fill(
        CGRect(x: left + start, y: track.minY, width: max(2, filled - start), height: track.height))
    }
    cachedFrame = frame
    cachedKorean = DriftLanguage.korean
    cached = c.makeImage()
    return cached
  }
}

extension XPNotice {
  func frame(
    near body: CGRect, safe: CGRect, at time: Double,
    fitsNeighbor: (CGRect) -> Bool = { _ in false }
  ) -> CGRect {
    let size = Self.size
    let offset = body.height * 0.42 + 4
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

// Combine rapid writes and keep a single follow-up while a catch is on screen.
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
    let queuedAfter = !bonus && active?.bonus == true ? active?.end : nil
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
