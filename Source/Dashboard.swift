import AppKit

func freeSpace() -> String {
  let url = URL(fileURLWithPath: NSHomeDirectory())
  guard
    let free = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
      .volumeAvailableCapacity
  else { return tr("Disk  –", "디스크  –") }
  return String(format: tr("%.1f GB free", "여유 공간 %.1f GB"), Double(free) / 1e9)
}
func rgb(_ c: Int) -> NSColor {
  NSColor(
    srgbRed: Double(c >> 16) / 255, green: Double((c >> 8) & 255) / 255,
    blue: Double(c & 255) / 255, alpha: 1)
}
func tile(_ r: CGRect, _ radius: Double, _ color: NSColor) {
  color.setFill()
  NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
}
func caption(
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
func plot(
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
        format: tr("%d samples   Avg %.0f%%   Peak %.0f%%", "측정 %d회   평균 %.0f%%   최대 %.0f%%"),
        samples.count,
        samples.reduce(0, +) * 100 / Double(samples.count), (samples.max() ?? 0) * 100), 15, 51, 11,
      .medium, .labelColor)
  }
}
final class Dashboard: NSView {
  unowned let app: SwiftWhale
  var wired = 0.0, compressed = 0.0
  var cursor = CGPoint.zero, hardwareAt = 0.0, disk = "", power = "", memory = 0.0
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    super.init(frame: CGRect(x: 0, y: 0, width: 344, height: 284))
    addTrackingArea(
      NSTrackingArea(
        rect: bounds,
        options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil))
    addToolTip(CGRect(x: 4, y: 152, width: 336, height: 100), owner: self, userData: nil)
    addToolTip(CGRect(x: 4, y: 79, width: 336, height: 66), owner: self, userData: nil)
    addToolTip(CGRect(x: 4, y: 7, width: 336, height: 72), owner: self, userData: nil)
    update()
  }
  @objc func view(
    _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
    userData: UnsafeMutableRawPointer?
  ) -> String {
    if point.y >= 152 {
      return
        tr(
          "Active en interfaces. Both charts use the same scale. Totals include local traffic measured since launch.",
          "활성 en 인터페이스의 전송량입니다. 두 그래프의 눈금은 같으며 실행 후 로컬 통신도 합계에 포함됩니다.")
    }
    if point.y >= 79 {
      return tr(
        "Estimated active, wired and compressed memory. 1 GiB = 1,024 MiB.",
        "활성 메모리, 고정 메모리, 압축 메모리의 추정치입니다. 1GiB는 1,024MiB입니다.")
    }
    return
      tr(
        "Average and peak cover the displayed samples. Move across the chart to check an earlier reading.",
        "표시된 구간의 평균과 최고 사용량입니다. 그래프에 포인터를 올리면 이전 수치를 볼 수 있습니다.")
  }
  func update() {
    let reading = memoryReading()
    memory = (reading?.used ?? 0) / 1_073_741_824
    wired = (reading?.wired ?? 0) / 1_073_741_824
    compressed = (reading?.compressed ?? 0) / 1_073_741_824
    if now() > hardwareAt {
      hardwareAt = now() + 5
      disk = freeSpace()
      power =
        battery().map {
          ($0.charging ? tr("Charging", "충전 중") : tr("Battery", "배터리")) + "  \($0.level)%"
        } ?? ""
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
    tile(CGRect(x: 4, y: 8, width: 336, height: 136), 13, card)
    let samples = app.history.map { $0.value }
    caption("CPU", 17, 19, 13, .bold, text)
    if !samples.isEmpty {
      caption(
        String(
          format: tr("Avg %.0f%%   Peak %.0f%%", "평균 %.0f%%   최대 %.0f%%"),
          100 * samples.reduce(0, +) / Double(samples.count),
          100 * (samples.max() ?? 0)), 60, 20, 11, .medium, sub)
    }
    caption(app.lastCPUValid ? app.percent : "–", 326, 13, 21, .bold, text, true)
    let index = hover(CGRect(x: 18, y: 37, width: 307, height: 34), samples.count)
    for y in [42, 66] { tile(CGRect(x: 18, y: y, width: 308, height: 1), 0, line) }
    plot(samples, CGRect(x: 18, y: 40, width: 307, height: 26), 1, teal, index)
    if let i = index {
      caption(
        String(
          format: tr("%.0f s ago   ·   %.1f%%", "%.0f초 전   ·   %.1f%%"),
          now() - app.history[i].time, 100 * samples[i]),
        18, 69, 11, .semibold, teal)
    } else if app.lastCPUValid {
      caption(
        String(
          format: tr(
            "User %.0f%%    System %.0f%%    Idle %.0f%%", "사용자 %.0f%%    시스템 %.0f%%    유휴 %.0f%%"),
          100 * app.userLoad,
          100 * app.systemLoad, 100 * (1 - app.load)), 18, 69, 11, .medium, sub)
    }
    if let first = app.history.first {
      caption(
        String(format: tr("%.0f s", "%.0f초"), now() - first.time), 326, 69, 10, .medium, sub, true)
    }
    let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    caption(tr("Memory", "메모리"), 17, 90, 13, .bold, text)
    caption(
      memory > 0
        ? String(
          format: "~%.1f / %.0f GiB    %.0f%%", memory, total, min(100, 100 * memory / total))
        : "–", 326, 90, 13, .semibold, text, true)
    meterBar(CGRect(x: 18, y: 110, width: 308, height: 5), memory / total, blue)
    caption(
      String(
        format: tr("Wired %.1f GiB     Compressed %.1f GiB", "고정 %.1f GiB     압축 %.1f GiB"), wired,
        compressed), 18, 121, 11,
      .medium, sub)
    tile(CGRect(x: 4, y: 152, width: 336, height: 99), 13, card)
    let n = Int(app.traffic.n)
    let ni =
      hover(CGRect(x: 18, y: 187, width: 136, height: 45), n)
      ?? hover(CGRect(x: 188, y: 187, width: 136, height: 45), n)
    let down = (0..<n).map { downloadAt(&app.traffic, Int32($0)) }
    let up = (0..<n).map { uploadAt(&app.traffic, Int32($0)) }
    let ceiling = max(1024, down.max() ?? 0, up.max() ?? 0)
    tile(CGRect(x: 172, y: 165, width: 1, height: 74), 0, line)
    let unknown =
      app.traffic.failed
      ? tr("Unavailable", "사용 불가")
      : app.traffic.count == 0 ? tr("Offline", "오프라인") : tr("Measuring", "측정 중")
    for j in 0...1 {
      let x = j == 0 ? 18.0 : 188.0
      let values = j == 0 ? down : up
      let hue = j == 0 ? blue : purple
      caption(
        j == 0 ? tr("↓  Download", "↓  다운로드") : tr("↑  Upload", "↑  업로드"), x, 162, 12, .semibold,
        hue)
      caption(
        app.traffic.ready && n > 0 ? rateText(values[ni ?? n - 1]) : unknown, x, 179, 16, .bold,
        text)
      plot(values, CGRect(x: x, y: 202, width: 136, height: 23), ceiling, hue, ni)
      let bytes = Int64(j == 0 ? app.received : app.sent)
      let sum =
        bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal)
      let detail =
        ni.map {
          String(format: tr("%.0f s ago", "%.0f초 전"), now() - timeAt(&app.traffic, Int32($0)))
        } ?? sum
        + tr(" since launch", " (실행 후)")
      caption(detail, x, 229, 10, .medium, sub)
    }
    caption(disk, 12, 259, 12, .medium, sub)
    caption(power, 332, 259, 12, .medium, sub, true)
  }
}
