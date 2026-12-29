import AppKit

extension SwiftWhale {
  @objc func alignDisplays() {
    if let c = calibration {
      c.window.makeKeyAndOrderFront(nil)
      return
    }
    layoutDisplays()
    guard
      !displayLinks.isEmpty && !blocked()
        && !NSApp.currentSystemPresentationOptions.contains(.fullScreen)
    else {
      let a = NSAlert()
      a.messageText = tr("Check your display layout", "디스플레이 배치를 확인하세요")
      a.informativeText =
        tr(
          "Exit full screen and turn off mirroring. In System Settings → Displays, arrange the extended displays so their edges touch.",
          "전체 화면과 화면 미러링을 끄세요. 시스템 설정 → 디스플레이에서 화면을 확장하고, 양쪽 화면의 가장자리가 맞닿게 배치하세요.")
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
  let window = dialog(tr("Drift  ·  Display alignment", "Drift  ·  모니터 연결 높이"), 480, 460)
  let guides = [floatingPanel(.guide), floatingPanel(.guide)]
  let height = NSSlider(), size = NSSlider()
  let diagram = DisplayDiagram(frame: CGRect(x: 20, y: 290, width: 440, height: 150))
  private let names = NSTextField(labelWithString: "")
  private let hint = NSTextField(labelWithString: "")
  private var segments: NSSegmentedControl?
  private var menu: NSPopUpButton?
  private var titles = [NSTextField](), values = [NSTextField](), arrows = [NSButton]()
  private var replay: NSButton!
  private var presets: [NSButton] = []
  private var note: NSTextField!
  private var showing = false
  var timer: Timer?, start = 0.0

  init(_ app: SwiftWhale) {
    self.app = app
    super.init()
    window.delegate = self
    let root = window.contentView!
    diagram.configure(app.physical, links: app.displayLinks)
    diagram.pick = { [weak self] in self?.select($0) }
    root.addSubview(diagram)
    let pairs = app.displayLinks.map { "\($0.a + 1) " + ($0.vertical ? "↕" : "↔") + " \($0.b + 1)" }
    let pickerLabel = tr("Display pair", "모니터 연결 지점")
    if pairs.count > 4 {
      let control = NSPopUpButton(frame: CGRect(x: 16, y: 249, width: 448, height: 30))
      control.addItems(withTitles: app.displayLinks.map(namesForPair))
      control.setAccessibilityLabel(pickerLabel)
      control.target = self
      control.action = #selector(pickPair)
      root.addSubview(control)
      menu = control
    } else if pairs.count > 1 {
      let control = NSSegmentedControl(
        labels: pairs, trackingMode: .selectOne, target: self, action: #selector(pickPair))
      control.frame = CGRect(x: 18, y: 249, width: 444, height: 30)
      control.segmentDistribution = .fillEqually
      control.setAccessibilityLabel(pickerLabel)
      for (i, link) in app.displayLinks.enumerated() {
        control.setToolTip(namesForPair(link), forSegment: i)
      }
      root.addSubview(control)
      segments = control
    }
    for (field, y) in [
      (names, pairs.count == 1 ? 247.0 : 222.0), (hint, pairs.count == 1 ? 219.0 : 198.0),
    ] {
      field.frame = CGRect(x: 20, y: y, width: 440, height: 21)
      field.alignment = .center
      field.font =
        field === names ? .systemFont(ofSize: 13, weight: .semibold) : .systemFont(ofSize: 12)
      field.textColor = field === names ? .labelColor : .secondaryLabelColor
      field.lineBreakMode = .byTruncatingMiddle
      root.addSubview(field)
    }
    @discardableResult func button(
      _ title: String, _ x: Double, _ y: Double, _ width: Double, _ action: Selector
    ) -> NSButton {
      let b = NSButton(title: title, target: self, action: action)
      b.bezelStyle = .rounded
      b.frame = CGRect(x: x, y: y, width: width, height: 32)
      root.addSubview(b)
      return b
    }
    for (i, slider) in [height, size].enumerated() {
      let y = 156.0 - 42 * Double(i)
      let title = label(root, "", 20, y, 119)
      title.font = .systemFont(ofSize: 13, weight: .medium)
      titles.append(title)
      let less = button("−", 139, y - 5, 40, #selector(nudge))
      less.tag = -(i + 1)
      let more = button("+", 351, y - 5, 40, #selector(nudge))
      more.tag = i + 1
      if i == 0 {
        arrows = [less, more]
      } else {
        less.setAccessibilityLabel(tr("Decrease size", "크기 줄이기"))
        more.setAccessibilityLabel(tr("Increase size", "크기 키우기"))
      }
      slider.frame = CGRect(x: 184, y: y, width: 162, height: 22)
      slider.target = self
      slider.action = #selector(refresh)
      slider.isContinuous = true
      root.addSubview(slider)
      let value = label(root, "", 390, y, 70)
      value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
      value.textColor = NSColor(name: nil) { appearance in
        rgb(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0x72e7d4 : 0x006d67)
      }
      value.alignment = .right
      values.append(value)
    }
    size.minValue = 50
    size.maxValue = 170
    for (index, title) in [
      tr("Align tops", "위 맞춤"), tr("Center", "중앙 맞춤"), tr("Align bottoms", "아래 맞춤"),
    ].enumerated() {
      let b = button(title, 18 + Double(index) * 149, 68, 145, #selector(preset))
      b.tag = index
      presets.append(b)
    }
    note = label(
      root,
      tr(
        "These adjustments only affect Drift. Save to apply all pairs.",
        "저장하면 모든 연결 지점의 보정값이 Drift에만 적용됩니다."), 20,
      73, 440)
    note.alignment = .center
    note.textColor = .secondaryLabelColor
    note.font = .systemFont(ofSize: 12)
    let line = NSBox(frame: CGRect(x: 20, y: 61, width: 440, height: 1))
    line.boxType = .separator
    root.addSubview(line)
    button(tr("Reset pair", "이 연결 초기화"), 20, 15, 103, #selector(nudge)).tag = 0
    replay = button(tr("Preview both ways", "왕복 미리보기"), 131, 15, 152, #selector(preview))
    button(tr("Cancel", "취소"), 298, 15, 77, #selector(cancel)).keyEquivalent = "\u{1b}"
    button(tr("Save", "저장"), 383, 15, 77, #selector(save)).keyEquivalent = "\r"
    for panel in guides {
      let view = NSView(frame: .zero)
      view.wantsLayer = true
      panel.contentView = view
      for j in 0...2 {
        let bar = CALayer()
        bar.backgroundColor = (j == 1 ? NSColor.systemYellow : NSColor.cyan).cgColor
        bar.shadowOpacity = 1
        bar.shadowRadius = 2
        bar.shadowOffset = .zero
        view.layer?.addSublayer(bar)
      }
    }
    select(app.displayLinks.indices.contains(app.selectedLink) ? app.selectedLink : 0)
  }

  private func namesForPair(_ pair: DisplayLink) -> String {
    func name(_ i: Int) -> String {
      guard app.layout.indices.contains(i) else { return tr("Display \(i + 1)", "모니터 \(i + 1)") }
      let title = app.layout[i].localizedName
      let frame = app.physical[i].frame
      return "\(i + 1)  \(title)" + (frame.height > frame.width ? tr(" (portrait)", " (세로)") : "")
    }
    return name(pair.a) + (pair.vertical ? "   ↕   " : "   ↔   ") + name(pair.b)
  }

  func show() {
    showing = true
    updateGuides()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  @objc private func pickPair() {
    select(segments?.selectedSegment ?? menu?.indexOfSelectedItem ?? -1)
  }

  func select(_ index: Int) {
    guard app.displayLinks.indices.contains(index) else { return }
    app.selectLink(index)
    let pair = app.displayLinks[index]
    segments?.selectedSegment = index
    menu?.selectItem(at: index)
    names.stringValue = namesForPair(pair)
    names.toolTip = names.stringValue
    let n = pair.b + 1
    hint.stringValue =
      pair.vertical
      ? tr(
        "Move the yellow line on display \(n) left or right to match the other line.",
        "\(n)번 화면의 노란 선을 좌우로 움직여 위쪽 화면과 맞추세요.")
      : tr(
        "Move the yellow line on display \(n) up or down to match the other line.",
        "\(n)번 화면의 노란 선을 위아래로 움직여 왼쪽 화면과 맞추세요.")
    titles[0].stringValue =
      pair.vertical
      ? tr("\(n) · Left / right", "\(n)번 가로 위치") : tr("\(n) · Height", "\(n)번 통과 높이")
    titles[1].stringValue = tr("\(n) · Whale size", "\(n)번 고래 크기")
    arrows[0].title = pair.vertical ? "←" : "↓"
    arrows[1].title = pair.vertical ? "→" : "↑"
    arrows[0].setAccessibilityLabel(
      pair.vertical ? tr("Move left", "왼쪽으로 이동") : tr("Move down", "아래로 이동"))
    arrows[1].setAccessibilityLabel(
      pair.vertical ? tr("Move right", "오른쪽으로 이동") : tr("Move up", "위로 이동"))
    height.setAccessibilityLabel(titles[0].stringValue)
    size.setAccessibilityLabel(titles[1].stringValue)
    note.isHidden = pair.portraitPair
    for b in presets { b.isHidden = !pair.portraitPair }
    height.minValue = pair.offsetBounds.lowerBound
    height.maxValue = pair.offsetBounds.upperBound
    height.doubleValue = app.alignment.offset
    size.doubleValue = round(app.alignment.ratio * 100)
    updateGuides()
  }

  @objc func preset(_ sender: NSButton) {
    let pair = app.displayLinks[app.selectedLink]
    let a = app.physical[pair.a].frame
    let b = app.physical[pair.b].frame
    let f = 1 - Double(sender.tag) * 0.5
    let source = a.minY + f * a.height
    let target = b.minY + f * b.height
    height.doubleValue = target - pair.center - (source - pair.center) * pair.ratio
    refresh()
  }
  @objc func nudge(_ b: NSButton) {
    switch abs(b.tag) {
    case 1: height.doubleValue += Double(b.tag)
    case 2: size.doubleValue += Double(b.tag / 2)
    default:
      height.doubleValue = 0
      size.doubleValue = 100
    }
    refresh()
  }

  @objc func refresh() {
    app.applyAlignment(height.doubleValue, size.doubleValue)
    updateGuides()
  }

  // The two guide panels use physical screen points. The whale uses the
  // shared route, then the renderer applies each side's correction once.
  private func updateGuides() {
    timer?.invalidate()
    timer = nil
    replay.title = tr("Preview both ways", "왕복 미리보기")
    guard app.displayLinks.indices.contains(app.selectedLink) else { return }
    let link = app.displayLinks[app.selectedLink]
    let a = app.alignment
    height.minValue = link.offsetBounds.lowerBound
    height.maxValue = link.offsetBounds.upperBound
    height.doubleValue = a.offset
    size.doubleValue = round(a.ratio * 100)
    values[0].stringValue = a.offset == 0 ? "0 pt" : String(format: "%+.0f pt", a.offset)
    values[1].stringValue = String(format: "%.0f%%", a.ratio * 100)
    height.isEnabled = app.range > 0
    arrows[0].isEnabled = a.offset > height.minValue
    arrows[1].isEnabled = a.offset < height.maxValue
    let vertical = link.vertical
    let center = vertical ? CGPoint(x: app.guideY, y: a.edge) : CGPoint(x: a.edge, y: app.guideY)
    let anchors = [center, mapPoint(a, center, true)]
    diagram.highlight(app.selectedLink, link: link, at: anchors)
    if showing {
      app.pitch = 0
      draw(center, 2, -0.65, 0)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    for (i, panel) in guides.enumerated() {
      let p = anchors[i]
      let second = i == 1
      let box =
        vertical
        ? CGRect(x: round(p.x) - 60, y: p.y - (second ? 210 : 0), width: 120, height: 210)
        : CGRect(x: p.x - (second ? 0 : 210), y: round(p.y) - 60, width: 210, height: 120)
      let screen = app.physical[second ? link.b : link.a].frame
      let visible = box.intersection(screen)
      guard !visible.isEmpty else {
        panel.orderOut(nil)
        continue
      }
      panel.setFrame(visible, display: false)
      let gap = 32 * (second ? a.ratio : 1)
      for (j, bar) in (panel.contentView?.layer?.sublayers ?? []).enumerated() {
        let position = 59 + round(Double(j - 1) * gap)
        bar.frame =
          vertical
          ? CGRect(x: position + box.minX - visible.minX, y: 0, width: 2, height: visible.height)
          : CGRect(x: 0, y: position + box.minY - visible.minY, width: visible.width, height: 2)
      }
      if showing { panel.orderFrontRegardless() }
    }
  }

  private func draw(_ p: CGPoint, _ k: Double, _ phase: Double, _ yaw: Double) {
    var swimmer = Swimming()
    swimmer.yaw = yaw
    swimmer.beat(age: phase * 0.5, dt: 0.05, species: app.kind, load: 0)
    let pose = Breach()
    let style = swimmer.style(phase, pose)
    let look = app.lookState
    drawLifeWhale(
      app.pixels, phase, 0, -1, Int32(app.skin), 0, Int32(app.kind), pose, style,
      Int32(look.stage), Int32(look.route), look.seed, look.accent, look.marks)
    dressSwimmer(
      app.pixels, kind: app.kind, stage: look.stage, style: style, pose: pose,
      hat: look.hat, dye: look.dye, phase: phase)
    if swimmer.facingRight {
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
      updateGuides()
      return
    }
    for panel in guides { panel.orderOut(nil) }
    start = now()
    replay.title = tr("Show guides", "안내선 보기")
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
      self?.step()
    }
  }

  // Follow the same crossing in reverse for the second pass. The cosine
  // brings the swimmer to rest at the far end as its body turns around.
  func sample(_ time: Double) -> (point: CGPoint, pitch: Double, yaw: Double)? {
    guard time < 8 && app.displayLinks.indices.contains(app.selectedLink) else { return nil }
    let pair = app.displayLinks[app.selectedLink]
    guard app.displays.indices.contains(pair.a), app.displays.indices.contains(pair.b) else {
      return nil
    }
    let a = app.displays[pair.a]
    let b = app.displays[pair.b]
    var edge = Passage()
    guard linkScreens(a, b, &edge) else { return nil }
    edge.calibrated = true
    edge.crossingY = app.guideY
    let depth = 47 * app.base + 17
    let lane = Int32(app.lane)
    let from = edge.vertical ? laneY(a, lane, depth) : a.safe.midX
    let to = edge.vertical ? laneY(b, lane, depth) : b.safe.midX
    guard abs(to - from) > 1 else { return nil }
    let radius = min(170 * app.base, abs(from - edge.edge), abs(to - edge.edge))
    let distance = -cos(time * .pi / 4) * radius
    func point(_ d: Double) -> CGPoint {
      let u = (edge.edge + edge.dir * d - from) / (to - from)
      return crossing(a, b, edge, u, lane, depth, app.base, 0)
    }
    let yaw = limit((4.9 - time) / 1.8, 0, 1)
    let pitch =
      edge.vertical
      ? -0.52 * abs(2 * yaw - 1) : pitchForStep(point(distance), point(distance + 1), edge)
    return (point(distance), pitch, yaw)
  }

  func step() {
    let time = now() - start
    guard let frame = sample(time) else {
      updateGuides()
      return
    }
    if showing {
      app.pitch = frame.pitch
      draw(frame.point, app.base, time * 2, frame.yaw)
    }
  }

  @objc func cancel() { window.close() }
  @objc func save() {
    app.saveLinks()
    window.close()
  }

  func windowWillClose(_ notification: Notification) {
    timer?.invalidate()
    timer = nil
    for panel in guides { panel.orderOut(nil) }
    showing = false
    app.aligning = false
    app.loadAlignment()
    app.first = true
    app.restart(0.25)
    app.calibration = nil
  }
}
