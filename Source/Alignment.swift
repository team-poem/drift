import AppKit

extension SwiftWhale {
  func pointer() -> CGPoint {
    let m = NSEvent.mouseLocation
    let i = Int(alignment.side)
    return i >= 0 && physical[i].frame.contains(m) ? mapPoint(alignment, m, false) : m
  }
  func pairKey() -> String {
    var key = "alignment-v1"
    for i in [1 - Int(alignment.side), Int(alignment.side)] {
      let s = layout[i]
      var name = s.localizedName
      if let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
        let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
      {
        name = CFUUIDCreateString(nil, uuid) as String
      }
      key += String(
        format: "-%@-%.0fx%.0f-%.0f", name, s.frame.width, s.frame.height,
        s.frame.minY - physical[0].frame.minY)
    }
    return key
  }
  func applyAlignment(_ offset: Double, _ percent: Double) {
    let i = Int(alignment.side)
    guard i >= 0 else { return }
    hasAlignment = true
    alignment.offset = limit(round(offset), -range, range)
    alignment.ratio = limit(round(percent), 50, 170) / 100
    displays[i] = Display(
      frame: mapBox(alignment, physical[i].frame, false),
      safe: mapBox(alignment, physical[i].safe, false))
    var edge = Passage()
    if linkScreens(displays[0], displays[1], &edge) {
      let clearance = max(65, 36 * base + 10)
      guideY = round(limit(alignment.center, edge.lo + clearance, edge.hi - clearance))
    }
  }
  func loadAlignment() {
    alignment = Alignment(side: -1, edge: 0, center: 0, offset: 0, ratio: 1)
    hasAlignment = false
    var edge = Passage()
    guard sideBySide(&physical, Int32(countScreens), &edge) else { return }
    alignment.side = edge.dir > 0 ? 1 : 0
    alignment.edge = edge.edge
    let inset = min(92 * max(1, base), (edge.hi - edge.lo) / 2)
    alignment.center = round(
      lane == 2 ? edge.hi - inset : lane == 1 ? (edge.lo + edge.hi) / 2 : edge.lo + inset)
    range = floor(min(300, (edge.hi - edge.lo) / 2 - 105))
    let d = prefs.dictionary(forKey: pairKey()) as? [String: Double]
    let anchor = d?["anchor"] ?? round((edge.lo + edge.hi) / 2)
    let percent = d?["percent"] ?? 100
    applyAlignment((d?["offset"] ?? 0) + (alignment.center - anchor) * (percent / 100 - 1), percent)
    hasAlignment = d != nil
  }
  @objc func alignDisplays() {
    if let c = calibration {
      c.window.makeKeyAndOrderFront(nil)
      return
    }
    layoutDisplays()
    guard alignment.side >= 0 && !blocked() else {
      let a = NSAlert()
      a.messageText = tr("Check your display layout", "디스플레이 배치를 확인하세요")
      a.informativeText =
        tr(
          "Extend your desktop across two side-by-side displays with at least 240 points of vertical overlap. Exit full screen first.",
          "전체 화면을 종료하고 두 디스플레이를 확장 모드로 설정하세요. 좌우로 나란히 놓고 세로로 240포인트 이상 겹치게 배치하세요.")
      a.addButton(withTitle: tr("OK", "확인"))
      a.runModal()
      return
    }
    aligning = true
    game = 0
    restart(0)
    calibration = Calibration(self)
    calibration?.show()
  }
}
func dialog(_ title: String, _ width: Double, _ height: Double) -> NSWindow {
  let w = NSWindow(
    contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .closable],
    backing: .buffered, defer: false)
  w.title = title
  w.isReleasedWhenClosed = false
  w.center()
  w.level = .floating
  return w
}
@discardableResult func label(
  _ parent: NSView, _ text: String, _ x: Double, _ y: Double, _ width: Double
) -> NSTextField {
  let l = NSTextField(labelWithString: text)
  l.frame = CGRect(x: x, y: y, width: width, height: 20)
  parent.addSubview(l)
  return l
}
final class Calibration: NSObject, NSWindowDelegate {
  unowned let app: SwiftWhale
  let window = dialog(tr("Drift  ·  Align Displays", "Drift  ·  디스플레이 정렬"), 460, 300)
  let guides = [floatingPanel(), floatingPanel()]
  let height = NSSlider(), size = NSSlider()
  var timer: Timer?, start = 0.0
  var replay: NSButton!, heightValue: NSTextField!, sizeValue: NSTextField!
  init(_ app: SwiftWhale) {
    self.app = app
    super.init()
  }
  func show() {
    let root = window.contentView!
    let side = Int(app.alignment.side)
    window.delegate = self
    label(
      root, tr("Right display  ·  ", "오른쪽 디스플레이  ·  ") + app.layout[side].localizedName, 22, 256,
      420
    ).font =
      .boldSystemFont(ofSize: 14)
    label(
      root,
      tr(
        "If the whale sits lower on the right, press ↑. If higher, press ↓.",
        "오른쪽에서 고래가 더 낮게 보이면 ↑, 더 높게 보이면 ↓를 누르세요."), 22, 228, 420)
    label(
      root,
      tr(
        "Line up the yellow guides, then preview both directions.",
        "노란 안내선을 맞춘 뒤 미리보기로 양쪽 방향을 확인하세요."), 22, 206, 420)
    label(root, tr("Only Drift uses these adjustments.", "이 설정은 Drift에만 적용됩니다."), 22, 70, 420)
    @discardableResult func button(
      _ title: String, _ x: Double, _ y: Double, _ w: Double, _ action: Selector
    ) -> NSButton {
      let b = NSButton(title: title, target: self, action: action)
      b.frame = CGRect(x: x, y: y, width: w, height: 30)
      root.addSubview(b)
      return b
    }
    for (i, slider) in [height, size].enumerated() {
      let y = 162.0 - 44 * Double(i)
      let first = i == 0
      label(root, first ? tr("Height", "높이") : tr("Size", "크기"), 22, y, 48)
      let less = button(first ? "↓" : "−", 65, y - 5, 40, #selector(nudge))
      less.tag = -(i + 1)
      less.setAccessibilityLabel(first ? tr("Move down", "아래로 이동") : tr("Decrease size", "크기 줄이기"))
      let more = button(first ? "↑" : "+", 314, y - 5, 40, #selector(nudge))
      more.tag = i + 1
      more.setAccessibilityLabel(first ? tr("Move up", "위로 이동") : tr("Increase size", "크기 키우기"))
      slider.setAccessibilityLabel(first ? tr("Height", "높이") : tr("Size", "크기"))
      slider.frame = CGRect(x: 113, y: y, width: 195, height: 22)
      slider.minValue = first ? -app.range : 50
      slider.maxValue = first ? app.range : 170
      slider.doubleValue = first ? app.alignment.offset : 100 * app.alignment.ratio
      slider.target = self
      slider.action = #selector(refresh)
      root.addSubview(slider)
      let text = label(root, "", 364, y, 80)
      if first { heightValue = text } else { sizeValue = text }
      let view = NSView(frame: CGRect(x: 0, y: 0, width: 210, height: 120))
      view.wantsLayer = true
      guides[i].contentView = view
      for j in 0...2 {
        let bar = CALayer()
        bar.backgroundColor = (j == 1 ? NSColor.systemYellow : NSColor.cyan).cgColor
        bar.shadowOpacity = 1
        bar.shadowRadius = 2
        bar.shadowOffset = .zero
        view.layer?.addSublayer(bar)
      }
    }
    button(tr("Reset", "초기화"), 16, 17, 90, #selector(nudge))
    replay = button(tr("Preview", "미리보기"), 110, 17, 145, #selector(preview))
    button(tr("Cancel", "취소"), 270, 17, 80, #selector(cancel)).keyEquivalent = "\u{1b}"
    button(tr("Save", "저장"), 354, 17, 90, #selector(save)).keyEquivalent = "\r"
    refresh()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  @objc func nudge(_ b: NSButton) {
    if b.tag == 0 {
      height.doubleValue = 0
      size.doubleValue = 100
    } else if abs(b.tag) == 1 {
      height.doubleValue += Double(b.tag)
    } else {
      size.doubleValue += Double(b.tag / 2)
    }
    refresh()
  }
  @objc func refresh() {
    timer?.invalidate()
    timer = nil
    replay.title = tr("Preview", "미리보기")
    app.applyAlignment(height.doubleValue, size.doubleValue)
    let a = app.alignment
    height.doubleValue = a.offset
    size.doubleValue = round(a.ratio * 100)
    heightValue.stringValue = String(format: "%+.0f pt", a.offset)
    sizeValue.stringValue = String(format: "%.0f%%", a.ratio * 100)
    app.pitch = 0
    draw(CGPoint(x: a.edge, y: app.guideY), 2, -0.65, false)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (i, g) in guides.enumerated() {
      let right = i == Int(a.side)
      let mid = right ? mapPoint(a, CGPoint(x: a.edge, y: app.guideY), true).y : app.guideY
      let gap = 32 * (right ? a.ratio : 1)
      g.setFrame(
        CGRect(x: a.edge + (right ? 0 : -210), y: round(mid) - 60, width: 210, height: 120),
        display: false)
      for (j, bar) in (g.contentView?.layer?.sublayers ?? []).enumerated() {
        bar.frame = CGRect(x: 0, y: 59 + round(Double(j - 1) * gap), width: 210, height: 2)
      }
      g.orderFrontRegardless()
    }
    CATransaction.commit()
  }
  func draw(_ p: CGPoint, _ k: Double, _ phase: Double, _ mirror: Bool) {
    whale(app.pixels, phase, 0, -1, Int32(app.skin), 0, Int32(app.kind))
    if mirror {
      for j in 0..<60 {
        let row = UnsafeMutableBufferPointer(start: app.pixels.advanced(by: j * 112), count: 112)
        for i in 0..<56 { row.swapAt(i, 111 - i) }
      }
    }
    app.spriteImage = bitmap(app.pixels)
    app.present(
      CGRect(x: round(p.x) - 56 * k, y: round(p.y) - 30 * k, width: 112 * k, height: 60 * k),
      alpha: 1)
  }
  @objc func preview() {
    if timer != nil {
      refresh()
      return
    }
    guides.forEach { $0.orderOut(nil) }
    start = now()
    replay.title = tr("Show guides", "안내선 보기")
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 18, repeats: true) { [weak self] _ in
      self?.step()
    }
  }
  func step() {
    let t = now() - start
    let i = t < 4 ? 1 - Int(app.alignment.side) : Int(app.alignment.side)
    let a = app.displays[i]
    let b = app.displays[1 - i]
    var edge = Passage()
    guard t < 8 && linkScreens(a, b, &edge) else {
      refresh()
      return
    }
    edge.calibrated = true
    edge.crossingY = app.guideY
    let distance = (t.truncatingRemainder(dividingBy: 4) - 2) * 85 * app.base
    let len = b.safe.midX - a.safe.midX
    let u = (edge.edge + edge.dir * distance - a.safe.midX) / len
    func point(_ u: Double) -> CGPoint {
      crossing(a, b, edge, u, Int32(app.lane), 47 * app.base + 17, app.base, 0)
    }
    app.pitch = pitchForStep(point(u), point(u + 1 / abs(len)), edge)
    draw(point(u), app.base, t * 2, edge.dir > 0)
  }
  @objc func cancel() { window.close() }
  @objc func save() {
    let a = app.alignment
    if a.offset == 0 && a.ratio == 1 {
      app.prefs.removeObject(forKey: app.pairKey())
    } else {
      app.prefs.set(
        ["anchor": a.center, "offset": a.offset, "percent": round(a.ratio * 100)],
        forKey: app.pairKey())
    }
    window.close()
  }
  func windowWillClose(_ notification: Notification) {
    timer?.invalidate()
    guides.forEach { $0.orderOut(nil) }
    app.aligning = false
    app.first = true
    app.restart(0.25)
    app.calibration = nil
  }
}
