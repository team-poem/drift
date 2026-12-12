import AppKit

func freeSpace() -> String {
  let url = URL(fileURLWithPath: NSHomeDirectory())
  guard
    let free = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
      .volumeAvailableCapacity
  else { return "Disk  –" }
  return String(format: "%.1f GB free", Double(free) / 1e9)
}
private func rgb(_ c: Int) -> NSColor {
  NSColor(
    srgbRed: Double(c >> 16) / 255, green: Double((c >> 8) & 255) / 255,
    blue: Double(c & 255) / 255, alpha: 1)
}
private func tile(_ r: CGRect, _ radius: Double, _ color: NSColor) {
  color.setFill()
  NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
}
private func caption(
  _ s: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight, _ color: NSColor,
  _ trailing: Bool = false
) {
  let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color,
  ]
  s.draw(
    at: CGPoint(x: trailing ? x - s.size(withAttributes: attrs).width : x, y: y),
    withAttributes: attrs)
}
private func plot(
  _ values: [Double], _ box: CGRect, _ ceiling: Double, _ color: NSColor, _ hover: Int? = nil
) {
  guard !values.isEmpty else { return }
  let line = NSBezierPath()
  func point(_ i: Int) -> CGPoint {
    CGPoint(
      x: values.count == 1 ? box.maxX : box.minX + Double(i) * box.width / Double(values.count - 1),
      y: box.maxY - box.height * min(1, values[i] / ceiling))
  }
  line.move(to: point(0))
  for i in 1..<values.count { line.line(to: point(i)) }
  let last = line.currentPoint
  let area = line.copy() as! NSBezierPath
  area.line(to: CGPoint(x: last.x, y: box.maxY))
  area.line(to: CGPoint(x: box.minX, y: box.maxY))
  area.close()
  color.withAlphaComponent(0.10).setFill()
  area.fill()
  color.setStroke()
  line.lineWidth = 1.5
  line.stroke()
  let p = hover.map(point) ?? last
  let r = hover == nil ? 2.5 : 3.5
  if hover != nil {
    tile(
      CGRect(x: p.x - 0.5, y: box.minY, width: 1, height: box.height), 0,
      color.withAlphaComponent(0.6))
  }
  tile(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r), r, color)
}
final class HistoryView: NSView {
  weak var app: SwiftWhale?
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    guard let samples = app?.history.map({ $0.value }), !samples.isEmpty else { return }
    plot(samples, CGRect(x: 15, y: 4, width: 234, height: 42), 1, .systemTeal)
    caption(
      String(
        format: "%d samples   Avg %.0f%%   Peak %.0f%%", samples.count,
        samples.reduce(0, +) * 100 / Double(samples.count), (samples.max() ?? 0) * 100), 15, 51, 11,
      .medium, .labelColor)
  }
}
final class Dashboard: NSView {
  unowned let app: SwiftWhale
  let icon: NSImage
  var cursor = CGPoint.zero, hardwareAt = 0.0, disk = "", power = "", memory = 0.0
  var buttons = [Int: NSButton]()
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    icon = thumbnail(app.skin, app.kind)
    super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 507))
    let items: [(String, String, Double, Double)] = [
      ("Feed", "fish", 12, 76), ("Jump", "water.waves", 92, 76), ("Hearts", "heart", 172, 108),
      ("", "ellipsis", 286, 62), ("Focus", "timer", 10, 78),
      (app.paused ? "Show" : "Hide", app.paused ? "eye" : "eye.slash", 92, 76),
      ("Settings", "gearshape", 172, 90), ("Monitor", "waveform.path.ecg", 265, 86),
    ]
    for (i, item) in items.enumerated() {
      let (title, symbol, x, w) = item
      let b = NSButton(title: title, target: app, action: #selector(SwiftWhale.dashboardAction))
      b.tag = i + 1
      b.frame = CGRect(x: x, y: i < 4 ? 414 : 466, width: w, height: 34)
      b.bezelStyle = .rounded
      b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      b.imagePosition = title.isEmpty ? .imageOnly : .imageLeft
      b.font = .systemFont(ofSize: 12, weight: .medium)
      addSubview(b)
      buttons[b.tag] = b
    }
    buttons[4]?.setAccessibilityLabel("More")
    buttons[4]?.toolTip = "More actions, display alignment, and quit"
    buttons[5]?.toolTip = "Focus timer"
    buttons[8]?.toolTip = "Open Activity Monitor"
    addTrackingArea(
      NSTrackingArea(
        rect: bounds,
        options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil))
    addToolTip(CGRect(x: 12, y: 255, width: 336, height: 37), owner: self, userData: nil)
    update()
  }
  @objc func view(
    _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
    userData: UnsafeMutableRawPointer?
  ) -> String { "Total traffic across active en interfaces. Both charts use the same scale." }
  func update() {
    buttons[3]?.title = app.game == 3 ? "Stop" : "Hearts"
    buttons[5]?.title = app.deadline > 0 ? app.clockText : "Focus"
    memory = (memoryUsed() ?? 0) / 1_073_741_824
    if now() > hardwareAt {
      hardwareAt = now() + 5
      disk = freeSpace()
      power = battery().map { ($0.charging ? "Charging" : "Battery") + "  \($0.level)%" } ?? ""
    }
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
  func hover(_ r: CGRect, _ n: Int) -> Int? {
    guard n > 1 && r.contains(cursor) else { return nil }
    return Int(round((cursor.x - r.minX) * Double(n - 1) / r.width))
  }
  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let bg = rgb(dark ? 0x111d2b : 0xeef3f7)
    let card = rgb(dark ? 0x1d2c3e : 0xffffff)
    let text = rgb(dark ? 0xf5f9ff : 0x162d43)
    let sub = rgb(dark ? 0xacbfd2 : 0x52687e)
    let line = rgb(dark ? 0x334356 : 0xe4ebf0)
    let teal = rgb(dark ? 0x56e3cf : 0x008578)
    let blue = rgb(dark ? 0x79bdff : 0x246cce)
    let purple = rgb(dark ? 0xc8a4ff : 0x8553ce)
    tile(bounds, 0, bg)
    NSGradient(starting: rgb(0x10304e), ending: rgb(0x257989))?.draw(
      in: CGRect(x: 0, y: 0, width: 360, height: 86), angle: 8)
    for k in 0...1 {
      let p = NSBezierPath()
      p.move(to: CGPoint(x: 0, y: 86))
      for x in stride(from: 0.0, through: 360.0, by: 3) {
        let y = Double(65 + 9 * k) + 8 * sin(x * 0.021 + Double(k * 2))
        p.line(to: CGPoint(x: x, y: y))
      }
      p.line(to: CGPoint(x: 360, y: 86))
      p.close()
      rgb(k == 1 ? 0x062a47 : 0x69eee2).withAlphaComponent(0.24).setFill()
      p.fill()
    }
    NSColor.white.withAlphaComponent(0.36).setStroke()
    for j in 0..<7 {
      let r = 2 + j % 4
      NSBezierPath(
        ovalIn: CGRect(x: 172 + (j * 47) % 163, y: 10 + (j * 29) % 47, width: r, height: r)
      ).stroke()
    }
    caption("Drift", 19, 12, 22, .bold, .white)
    caption(
      species[app.kind] + "  ·  " + (app.paused ? "Menu bar only" : "On screen"), 20, 44, 12,
      .medium, rgb(0xc2f5f2))
    NSGraphicsContext.current?.imageInterpolation = .none
    icon.draw(
      in: CGRect(x: 211, y: -2, width: 139, height: 75), from: .zero, operation: .sourceOver,
      fraction: 1, respectFlipped: true, hints: nil)
    tile(CGRect(x: 12, y: 76, width: 336, height: 170), 14, card)
    caption("CPU", 26, 90, 13, .semibold, text)
    let samples = app.history.map { $0.value }
    if !samples.isEmpty {
      caption(
        String(
          format: "Avg %.0f%%   Peak %.0f%%", 100 * samples.reduce(0, +) / Double(samples.count),
          100 * (samples.max() ?? 0)), 71, 92, 11, .regular, sub)
    }
    caption(app.percent, 334, 84, 21, .bold, text, true)
    for i in 0...2 { tile(CGRect(x: 26, y: 120 + 20 * i, width: 308, height: 1), 0, line) }
    let index = hover(CGRect(x: 26, y: 113, width: 307, height: 51), samples.count)
    plot(samples, CGRect(x: 26, y: 119, width: 307, height: 41), 1, teal, index)
    caption("\(samples.count) samples", 26, 164, 10, .regular, sub)
    if let i = index {
      caption(
        String(format: "%.0f s ago   %.0f%%", now() - app.history[i].time, 100 * samples[i]), 334,
        164, 11, .semibold, teal, true)
    } else {
      caption("Now", 334, 164, 10, .regular, sub, true)
    }
    caption("Memory", 26, 188, 13, .semibold, text)
    let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    caption(
      memory > 0 ? String(format: "~%.1f / %.0f GiB", memory, total) : "–", 334, 188, 13, .medium,
      text, true)
    tile(CGRect(x: 26, y: 214, width: 308, height: 8), 4, line)
    tile(CGRect(x: 26, y: 214, width: 308 * min(1, memory / total), height: 8), 4, blue)
    tile(CGRect(x: 12, y: 255, width: 336, height: 119), 14, card)
    caption("Network", 26, 266, 13, .semibold, text)
    let n = Int(app.traffic.n)
    let ni =
      hover(CGRect(x: 26, y: 327, width: 136, height: 41), n)
      ?? hover(CGRect(x: 196, y: 327, width: 136, height: 41), n)
    var hint =
      app.traffic.failed
      ? "Unavailable"
      : app.traffic.count == 0 ? "Offline" : app.traffic.ready ? "Transfer rate" : "Measuring"
    if let i = ni { hint = String(format: "%.0f s ago", now() - timeAt(&app.traffic, Int32(i))) }
    caption(hint, 334, 267, 11, .regular, sub, true)
    let down = (0..<n).map { downloadAt(&app.traffic, Int32($0)) }
    let up = (0..<n).map { uploadAt(&app.traffic, Int32($0)) }
    let ceiling = max(1024, down.max() ?? 0, up.max() ?? 0)
    tile(CGRect(x: 180, y: 294, width: 1, height: 66), 0, line)
    for j in 0...1 {
      let x = j == 1 ? 196.0 : 26.0
      let values = j == 1 ? up : down
      let tint = j == 1 ? purple : blue
      caption(j == 1 ? "↑  Upload" : "↓  Download", x, 291, 11, .semibold, tint)
      caption(
        app.traffic.ready && n > 0 ? rateText(values[ni ?? (n - 1)]) : "–", x, 307, 17, .semibold,
        text)
      tile(CGRect(x: x, y: 361, width: 137, height: 1), 0, line)
      plot(values, CGRect(x: x, y: 336, width: 136, height: 24), ceiling, tint, ni)
    }
    caption(disk, 20, 385, 12, .medium, sub)
    caption(power, 340, 385, 12, .medium, sub, true)
    tile(CGRect(x: 14, y: 459, width: 332, height: 1), 0, line)
  }
}
