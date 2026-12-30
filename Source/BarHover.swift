import AppKit

struct GlanceRow {
  let name: String
  let signal: Int
  let left: Int?
  let timing: String
  let forecast: String
  var height: CGFloat { left == nil ? 34 : 64 }
}

struct GlanceContent {
  var rows: [GlanceRow] = []
  var notes: [String] = []
  var size: CGSize {
    CGSize(width: 316, height: 18 + rows.reduce(0) { $0 + $1.height }
      + CGFloat(notes.count) * 18 + (notes.isEmpty || rows.isEmpty ? 0 : 12))
  }
}

extension SwiftWhale {
  func glanceContent() -> GlanceContent {
    let date = Date(), limits = quotas
    let pair = orderedPair(limits)
    var names = pair.map { $0.0 }
    let extra = glance.activity.keys.filter { !names.contains($0) }.sorted {
      let a = driftSignalPriority(Int32(glance.activity[$0] ?? 0))
      let b = driftSignalPriority(Int32(glance.activity[$1] ?? 0))
      return a == b ? $0 < $1 : a > b
    }
    names += extra
    names += limits.dropFirst(2).map { $0.0 }.filter { !names.contains($0) }
    var content = GlanceContent()
    for name in names.prefix(4) {
      let state = glance.activity[name] ?? 0
      let display = name == "Codex" && codexSharesPlan ? "ChatGPT / Codex" : name
      guard let windows = limits.first(where: { $0.0 == name })?.1, let w = windows.first else {
        content.rows.append(.init(name: display, signal: state, left: nil, timing: "", forecast: ""))
        continue
      }
      let eta = glance.forecast(name, w, date)
      let time = glanceTime(Int(w.reset.timeIntervalSince(date)))
      let timing = w.label + tr(" · Resets in \(time)", " · \(time) 후 초기화")
      let note = eta > 0 ? tr("Runs out in ~\(glanceTime(eta))", "약 \(glanceTime(eta)) 후 소진 예상")
        : windows.dropFirst().prefix(2).map { "\($0.label) \($0.left)%" }.joined(separator: "  ")
      content.rows.append(.init(name: display, signal: state, left: w.left, timing: timing, forecast: note))
    }
    if names.count > 4 { content.notes.append(tr("+\(names.count - 4) more tools", "외 \(names.count - 4)개 도구")) }
    if glance.gitEvent > 0 { content.notes.append("Git   ·   " + gitEventText(glance.gitEvent)) }
    if monitoringAI {
      for key in ["Claude Code", "Codex"] where sources.contains(key) {
        let name = Allowance.key(key)
        if !names.contains(name) { content.notes.append(name + "   ·   " + quotaNotice(name)) }
      }
    }
    if let version = updates.noticeVersion {
      content.notes.append(tr("Drift \(version) available", "Drift \(version) 업데이트 가능"))
    }
    if let balance = quotaSync.balance { content.notes.append("DeepSeek   " + balance) }
    if growing {
      content.notes.append(tokenComparison)
    } else if monitoringAI {
      content.notes.append(tokenSummary)
    }
    if growing && levelVisible {
      content.notes.append("Lv. \(journey.whale.level)   ·   " + journey.memorySummary)
    }
    content.notes.append("CPU  \(lastCPUValid ? percent : "–")    ·    " + networkText)
    return content
  }
}

// Draw only on deliberate hover. There are no controls or click targets here.
final class GlanceView: NSView {
  override var isFlipped: Bool { true }
  var content = GlanceContent() {
    didSet { setFrameSize(content.size); needsDisplay = true }
  }
  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    func ink(_ day: Int, _ night: Int) -> NSColor {
      let rgb = dark ? night : day
      return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                     blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    let text = ink(0x102b43, 0xf3f8ff), muted = ink(0x455f74, 0xb0c7d9)
    let ocean = ink(0x006f69, 0x72e6d5), amber = ink(0x9a4e00, 0xffcb82)
    let edge = ink(0xd5e1e9, 0x32495e)
    let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
    ink(0xf8fcff, 0x132638).setFill()
    shape.fill()
    edge.setStroke()
    shape.stroke()
    func label(_ title: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat,
               _ font: NSFont, _ color: NSColor, right: Bool = false) {
      let style = NSMutableParagraphStyle()
      style.alignment = right ? .right : .left
      style.lineBreakMode = .byTruncatingTail
      title.draw(in: NSRect(x: x, y: y, width: width, height: 20),
                 withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }
    let detail = NSFont.systemFont(ofSize: 11, weight: .medium)
    var y: CGFloat = 9
    for row in content.rows {
      let warning = row.signal == 3 || row.signal == 5
      let color = row.left.map { $0 <= 10 } == true ? amber : ocean
      let logo = row.name == "ChatGPT / Codex" ? "ChatGPT" : row.name
      AIIcon.draw(logo, in: NSRect(x: 15, y: y + 7, width: 16, height: 16), tint: text)
      label(row.name, 38, y + 6, 115, .systemFont(ofSize: 13, weight: .semibold), text)
      let state = activityText(row.signal)
      if !state.isEmpty {
        let hue = warning ? amber : row.signal == 1 ? muted : ocean
        let width = ceil(state.size(withAttributes: [.font: detail]).width) + 14
        let x = (row.left == nil ? 300 : 246) - width
        hue.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: .init(x: x, y: y + 5, width: width, height: 19),
                     xRadius: 6, yRadius: 6).fill()
        label(state, x + 7, y + 7, width - 12, detail, hue)
      }
      if let left = row.left {
        label("\(left)%", 249, y + 4, 52, .monospacedDigitSystemFont(ofSize: 15, weight: .bold),
              left <= 10 ? amber : text, right: true)
        let track = NSRect(x: 15, y: y + 31, width: bounds.width - 30, height: 4)
        edge.setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        if left > 0 {
          var fill = track
          fill.size.width *= CGFloat(left) / 100
          color.setFill()
          NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
        }
        label(row.timing, 15, y + 41, 159, detail, muted)
        label(row.forecast, 175, y + 41, 126, detail, row.forecast.contains("%") ? muted : amber, right: true)
      }
      y += row.height
    }
    if !content.rows.isEmpty && !content.notes.isEmpty {
      edge.setFill()
      NSRect(x: 15, y: y + 2, width: bounds.width - 30, height: 1).fill()
      y += 12
    }
    for line in content.notes {
      label(line, 15, y, bounds.width - 30, detail, muted)
      y += 18
    }
  }
}

final class BarHover: NSObject {
  private weak var app: SwiftWhale?
  private weak var button: NSStatusBarButton?
  private var pending: DispatchWorkItem?
  private var panel: NSPanel?
  private var expires = 0.0

  init(_ app: SwiftWhale, _ button: NSStatusBarButton) {
    self.app = app
    self.button = button
    super.init()
    button.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                            owner: self, userInfo: nil))
  }
  @objc func mouseEntered(with event: NSEvent) {
    hide()
    guard app?.tokenDisplay == 4, NSEvent.pressedMouseButtons == 0 else { return }
    let work = DispatchWorkItem { [weak self] in
      self?.expires = now() + 9
      self?.refresh()
    }
    pending = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
  }
  @objc func mouseExited(with event: NSEvent) { hide() }

  func hide() {
    pending?.cancel()
    pending = nil
    expires = 0
    panel?.orderOut(nil)
    panel = nil
  }
  func refresh() {
    guard expires > 0 else { return }
    guard let app, app.tokenDisplay == 4, !app.sleeping, !app.locked, app.popover == nil,
          now() < expires, NSEvent.pressedMouseButtons == 0,
          CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) >= 0.65,
          let button, let window = button.window, window.isVisible, let screen = window.screen else {
      hide()
      return
    }
    let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
    guard anchor.contains(NSEvent.mouseLocation) else { hide(); return }
    let content = app.glanceContent()
    let size = content.size
    let x = min(screen.frame.maxX - size.width - 6, max(screen.frame.minX + 6, anchor.midX - size.width / 2))
    let rect = NSRect(x: round(x), y: anchor.minY - size.height - 5, width: size.width, height: size.height)
    if panel == nil {
      let card = NSPanel(contentRect: rect, styleMask: [.nonactivatingPanel, .borderless],
                         backing: .buffered, defer: true)
      card.isOpaque = false
      card.backgroundColor = .clear
      card.hidesOnDeactivate = false
      card.hasShadow = true
      card.ignoresMouseEvents = true
      card.level = .statusBar
      card.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
      card.contentView = GlanceView(frame: NSRect(origin: .zero, size: size))
      panel = card
    }
    if panel?.frame != rect { panel?.setFrame(rect, display: false) }
    (panel?.contentView as? GlanceView)?.content = content
    if panel?.isVisible == false { panel?.orderFrontRegardless() }
  }
}
