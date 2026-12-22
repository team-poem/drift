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
        format: tr("%d samples   Avg %.0f%%   Peak %.0f%%", "측정 %d회   평균 %.0f%%   최대 %.0f%%"),
        samples.count,
        samples.reduce(0, +) * 100 / Double(samples.count), (samples.max() ?? 0) * 100), 15, 51, 11,
      .medium, .labelColor)
  }
}
final class Dashboard: NSView {
  unowned let app: SwiftWhale
  var icon: NSImage, iconKey = ""
  let install = NSButton(title: "", target: nil, action: nil)
  let later = NSButton(title: tr("Later", "나중에"), target: nil, action: nil)
  var wired = 0.0, compressed = 0.0
  var cursor = CGPoint.zero, hardwareAt = 0.0, disk = "", power = "", memory = 0.0
  var buttons = [Int: NSButton]()
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    icon = app.lookState.icon(skin: app.skin, kind: app.kind)
    super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 507))
    let items: [(String, String, Double, Double)] = [
      (tr("Feed", "먹이"), "fish", 12, 76), (tr("Jump", "점프"), "water.waves", 92, 76),
      (tr("Play", "놀이"), "gamecontroller", 172, 108),
      ("", "ellipsis", 286, 62), (tr("Focus", "집중"), "timer", 10, 78),
      (app.paused ? tr("Show", "표시") : tr("Hide", "숨기기"), app.paused ? "eye" : "eye.slash", 92, 76),
      (tr("Settings", "설정"), "gearshape", 172, 90),
      (tr("Monitor", "활성 상태"), "waveform.path.ecg", 265, 86),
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
    install.frame = CGRect(x: 208, y: 25, width: 145, height: 32)
    install.target = app
    install.action = #selector(SwiftWhale.installUpdate)
    install.font = .systemFont(ofSize: 11.5, weight: .semibold)
    install.bezelColor = rgb(0x087d75)
    addSubview(install)
    later.target = app
    later.action = #selector(SwiftWhale.postponeUpdate)
    later.frame = CGRect(x: 240, y: 58, width: 80, height: 22)
    later.isBordered = false
    later.attributedTitle = NSAttributedString(
      string: tr("Later", "나중에"),
      attributes: [
        .font: NSFont.systemFont(ofSize: 11.5, weight: .medium), .foregroundColor: NSColor.white,
      ])
    addSubview(later)
    buttons[3]?.target = self
    buttons[3]?.action = #selector(playTab)
    buttons[3]?.toolTip = tr(
      "Signature move, Fish Hunt, Hearts and unlocked moves", "고유 동작, 먹이 사냥, 하트 놀이, 배운 동작")
    buttons[4]?.setAccessibilityLabel(tr("More", "더 보기"))
    buttons[4]?.toolTip = tr("More actions, display alignment, and quit", "추가 동작, 화면 정렬 및 종료")
    buttons[5]?.toolTip = tr("Focus timer", "집중 타이머")
    buttons[8]?.toolTip = tr("Open Activity Monitor", "활성 상태 보기 열기")
    addTrackingArea(
      NSTrackingArea(
        rect: bounds,
        options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil))
    addToolTip(CGRect(x: 12, y: 284, width: 336, height: 100), owner: self, userData: nil)
    addToolTip(CGRect(x: 12, y: 211, width: 336, height: 66), owner: self, userData: nil)
    addToolTip(CGRect(x: 12, y: 139, width: 336, height: 72), owner: self, userData: nil)
    update()
  }
  @objc func view(
    _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
    userData: UnsafeMutableRawPointer?
  ) -> String {
    if point.y >= 284 {
      return
        tr(
          "Active en interfaces. Both charts use the same scale. Totals include local traffic measured since launch.",
          "활성 en 인터페이스의 전송량입니다. 두 그래프의 눈금은 같으며 실행 후 로컬 통신도 합계에 포함됩니다.")
    }
    if point.y >= 211 {
      return tr(
        "Estimated active, wired and compressed memory. 1 GiB = 1,024 MiB.",
        "활성 메모리, 고정 메모리, 압축 메모리의 추정치입니다. 1GiB는 1,024MiB입니다.")
    }
    return
      tr(
        "Average and peak cover the displayed samples. Move across the chart to check an earlier reading.",
        "표시된 구간의 평균과 최고 사용량입니다. 그래프에 포인터를 올리면 이전 수치를 볼 수 있습니다.")
  }
  @objc func playTab() { (superview as? DriftTabs)?.select(4) }
  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    if point.y < 91 {
      (superview as? DriftTabs)?.select(1)
    } else if point.y < 137 {
      (superview as? DriftTabs)?.select(3)
    }
  }
  override func resetCursorRects() {
    super.resetCursorRects()
    addCursorRect(CGRect(x: 0, y: 0, width: 360, height: 137), cursor: .pointingHand)
  }
  func update() {
    let key =
      "\(app.kind).\(app.skin).\(app.lookState.stage).\(app.lookState.route).\(app.lookState.accent)."
      + (app.lookState.hat?.rawValue ?? "") + "." + (app.lookState.dye?.rawValue ?? "")
    if key != iconKey {
      icon = app.lookState.icon(skin: app.skin, kind: app.kind)
      iconKey = key
    }
    install.isHidden = !app.updates.showInOverview
    install.isEnabled = app.updates.available != nil || app.updates.failedInstall
    install.toolTip = app.updates.detail
    later.isHidden = !install.isEnabled
    if !install.isHidden { install.title = app.updates.buttonTitle }
    buttons[5]?.title = app.deadline > 0 ? app.clockText : tr("Focus", "집중")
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
    let aqua = rgb(0x8af4df)
    sky(
      CGRect(x: 0, y: 0, width: 360, height: 109), route: app.lookState.route,
      region: app.growing ? app.habitat : nil)
    if app.growing {
      let w = app.journey.whale
      caption("Lv. \(w.level)", 18, 8, 23, .bold, aqua)
      headline(
        w.name,
        CGRect(
          x: w.level == 100 ? 107 : w.level >= 10 ? 93 : 81, y: 11,
          width: w.level == 100 ? 105 : 120, height: 24), 17, .white)
      let info = stageName(w.stage) + "  ·  " + speciesName(app.kind)
      caption(info, 19, 38, 12, .medium, .white)
      let gain = app.rewards.visible(at: now())
      levelMeter(CGRect(x: 19, y: 57, width: 183, height: 7), w, gain)
      let xp = w.level == 100 ? tr("Max level", "최고 레벨") : "\(w.levelXP) / \(w.nextXP) XP"
      let recent = gain.map {
        $0.bonus ? tr("+\($0.amount) bonus XP", "보너스 +\($0.amount) XP") : "+\($0.amount) XP"
      }
      let next =
        recent
        ?? (w.pending
          ? tr("Evolve ›", "진화 ›")
          : tr("+\(app.journey.dailyXP) XP today", "오늘 +\(app.journey.dailyXP) XP"))
      caption(xp, 19, 68, 11, .semibold, .white)
      caption(next, 202, 68, 11, .semibold, gain?.bonus == true ? rgb(0xffd168) : aqua, true)
    } else {
      caption("Drift", 18, 10, 22, .bold, .white)
      caption(
        speciesName(app.kind) + "  ·  "
          + (app.paused ? tr("Menu bar only", "메뉴 막대만") : tr("On screen", "화면에 표시")), 19, 40, 12,
        .medium, .white)
      let j = app.journey
      caption(
        j.hasStarted
          ? tr("Lv. \(j.whale.level)  ·  Resume growth ›", "Lv. \(j.whale.level)  ·  성장 재개 ›")
          : tr("Growth off  ·  Start growing ›", "성장 꺼짐  ·  키우기 시작 ›"), 19, 62,
        12, .semibold, aqua)
    }
    if install.isHidden {
      drawIcon(icon, CGPoint(x: 280, y: app.growing ? 37 : 44), 132)
      if app.growing {
        headline(
          regionName(app.habitat), CGRect(x: 212, y: 68, width: 139, height: 15),
          11, .white, .center)
      }
    } else {
      let label =
        app.updates.available.map { "Drift \($0)" }
        ?? (app.updates.failedInstall
          ? tr("Update failed", "업데이트 실패") : tr("Updating Drift", "업데이트 중"))
      let width = (label as NSString).size(withAttributes: [
        .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
      ]).width
      caption(label, 280 - width / 2, 8, 12, .semibold, aqua)
    }
    tile(CGRect(x: 12, y: 92, width: 336, height: 40), 11, card)
    let flow = app.pulse
    let isLive = app.growing && !app.usage.isEmpty
    let recent = isLive && (flow.latest?.age ?? 999) < 5
    tile(
      CGRect(x: 24, y: 108, width: 8, height: 8), 4,
      recent ? rgb(providerColor(flow.latest!.provider)) : teal)
    caption(tr("Tokens", "토큰"), 39, 103, 13, .semibold, text)
    if isLive {
      let today = UsagePulse.compact(app.journey.newToday)
      let current =
        recent
        ? "+" + UsagePulse.compact(flow.latest!.fresh)
        : UsagePulse.compact(flow.minute) + tr(" / min", " / 분")
      caption(today + tr(" today", " (오늘)"), 108, 104, 12, .medium, sub)
      caption(current + "  ›", 333, 103, 13, .semibold, teal, true)
    } else {
      caption(tr("Connect AI tools  ›", "AI 도구 연결  ›"), 333, 103, 12, .semibold, teal, true)
    }
    tile(CGRect(x: 12, y: 140, width: 336, height: 136), 13, card)
    let samples = app.history.map { $0.value }
    caption("CPU", 25, 151, 13, .bold, text)
    if !samples.isEmpty {
      caption(
        String(
          format: tr("Avg %.0f%%   Peak %.0f%%", "평균 %.0f%%   최대 %.0f%%"),
          100 * samples.reduce(0, +) / Double(samples.count),
          100 * (samples.max() ?? 0)), 68, 152, 11, .medium, sub)
    }
    caption(app.lastCPUValid ? app.percent : "–", 334, 145, 21, .bold, text, true)
    let index = hover(CGRect(x: 26, y: 169, width: 307, height: 34), samples.count)
    for y in [174, 198] { tile(CGRect(x: 26, y: y, width: 308, height: 1), 0, line) }
    plot(samples, CGRect(x: 26, y: 172, width: 307, height: 26), 1, teal, index)
    if let i = index {
      caption(
        String(
          format: tr("%.0f s ago   ·   %.1f%%", "%.0f초 전   ·   %.1f%%"),
          now() - app.history[i].time, 100 * samples[i]),
        26, 201, 11, .semibold, teal)
    } else if app.lastCPUValid {
      caption(
        String(
          format: tr(
            "User %.0f%%    System %.0f%%    Idle %.0f%%", "사용자 %.0f%%    시스템 %.0f%%    유휴 %.0f%%"),
          100 * app.userLoad,
          100 * app.systemLoad, 100 * (1 - app.load)), 26, 201, 11, .medium, sub)
    }
    if let first = app.history.first {
      caption(
        String(format: tr("%.0f s", "%.0f초"), now() - first.time), 334, 201, 10, .medium, sub, true)
    }
    let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    caption(tr("Memory", "메모리"), 25, 222, 13, .bold, text)
    caption(
      memory > 0
        ? String(
          format: "~%.1f / %.0f GiB    %.0f%%", memory, total, min(100, 100 * memory / total))
        : "–", 334, 222, 13, .semibold, text, true)
    meterBar(CGRect(x: 26, y: 242, width: 308, height: 5), memory / total, blue)
    caption(
      String(
        format: tr("Wired %.1f GiB     Compressed %.1f GiB", "고정 %.1f GiB     압축 %.1f GiB"), wired,
        compressed), 26, 253, 11,
      .medium, sub)
    tile(CGRect(x: 12, y: 284, width: 336, height: 99), 13, card)
    let n = Int(app.traffic.n)
    let ni =
      hover(CGRect(x: 26, y: 319, width: 136, height: 45), n)
      ?? hover(CGRect(x: 196, y: 319, width: 136, height: 45), n)
    let down = (0..<n).map { downloadAt(&app.traffic, Int32($0)) }
    let up = (0..<n).map { uploadAt(&app.traffic, Int32($0)) }
    let ceiling = max(1024, down.max() ?? 0, up.max() ?? 0)
    tile(CGRect(x: 180, y: 297, width: 1, height: 74), 0, line)
    let unknown =
      app.traffic.failed
      ? tr("Unavailable", "사용 불가")
      : app.traffic.count == 0 ? tr("Offline", "오프라인") : tr("Measuring", "측정 중")
    for j in 0...1 {
      let x = j == 0 ? 26.0 : 196.0
      let values = j == 0 ? down : up
      let hue = j == 0 ? blue : purple
      caption(
        j == 0 ? tr("↓  Download", "↓  다운로드") : tr("↑  Upload", "↑  업로드"), x, 294, 12, .semibold,
        hue)
      caption(
        app.traffic.ready && n > 0 ? rateText(values[ni ?? n - 1]) : unknown, x, 311, 16, .bold,
        text)
      plot(values, CGRect(x: x, y: 334, width: 136, height: 23), ceiling, hue, ni)
      let bytes = Int64(j == 0 ? app.received : app.sent)
      let sum =
        bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal)
      let detail =
        ni.map {
          String(format: tr("%.0f s ago", "%.0f초 전"), now() - timeAt(&app.traffic, Int32($0)))
        } ?? sum
        + tr(" since launch", " (실행 후)")
      caption(detail, x, 361, 10, .medium, sub)
    }
    caption(disk, 20, 391, 12, .medium, sub)
    caption(power, 340, 391, 12, .medium, sub, true)
    tile(CGRect(x: 14, y: 459, width: 332, height: 1), 0, line)
  }
}
