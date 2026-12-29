import AppKit

final class MenuSheet: DeckPage {
  unowned let nav: DriftTabs
  let route: MenuPage
  let headerOnly: Bool
  private(set) var controls = [String: MenuControl]()
  private var active = Set<String>()
  #if DRIFT_TEST
    var lastAboutURL: URL?
  #endif
  var reefGame = ReefRound()
  var marketPage: Int32 = 0, marketID: Int32?, hoveredProduct: Int32?
  var previewCache: (WhaleLook, Int, Int, Int32, NSImage)?
  var nameField: NSTextField?
  var memory: Double?
  private var sprite: NSImage?
  private var lastLook: WhaleLook?, lastSkin = -1, lastKind = -1, foodIndex = -1
  private var meal: NSImage?
  var food: NSImage {
    if let meal, foodIndex == app.habitat { return meal }
    foodIndex = app.habitat
    meal = habitatBaitIcon(foodIndex)
    return meal!
  }
  var whale: NSImage {
    if let sprite, lastLook == app.lookState, lastSkin == app.skin, lastKind == app.kind {
      return sprite
    }
    lastLook = app.lookState
    lastSkin = app.skin
    lastKind = app.kind
    sprite = app.lookState.icon(skin: app.skin, kind: app.kind)
    return sprite!
  }
  var j: Journey { app.journey }
  var w: WhaleProfile { j.whale }
  var rule: NSColor { sub.withAlphaComponent(0.22) }
  var blue: NSColor { rgb(dark ? 0x80bbff : 0x2272bc) }
  var mint: NSColor { rgb(0x7df4db) }
  var width: Double { bounds.width }
  var onWater: Bool { route == .whale || route == .about }
  required init?(coder: NSCoder) { nil }
  init(_ nav: DriftTabs, headerWidth: Double? = nil) {
    self.nav = nav
    route = nav.current
    headerOnly = headerWidth != nil
    super.init(nav.app)
    setFrameSize(
      .init(
        width: headerWidth ?? 344,
        height: route == .shop ? 86 : route == .harbor ? 410 : route == .guide ? 384 : headerOnly ? 48 : 332))
    update()
  }
  func measure(_ s: String, _ size: Double) -> Double {
    s.size(withAttributes: [
      .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    ]).width
  }
  func line(
    _ text: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight,
    _ color: NSColor, _ align: Double = 0, _ maxWidth: Double = 320
  ) {
    guard !text.isEmpty, maxWidth > 0 else { return }
    let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = align == 0 ? .left : align == 1 ? .right : .center
    let h = ceil(font.ascender - font.descender + font.leading) + 2
    text.draw(
      in: CGRect(x: x - maxWidth * align, y: (y - h / 2 + 1).rounded(), width: maxWidth, height: h),
      withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
  }
  func glyph(
    _ symbol: String, _ x: Double, _ y: Double, _ size: Double, _ tint: NSColor,
    _ weight: NSFont.Weight = .medium
  ) {
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(
      .init(paletteColors: [tint]))
    guard
      let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(cfg)
    else { return }
    image.draw(
      in: .init(
        x: x - image.size.width / 2, y: y - image.size.height / 2, width: image.size.width,
        height: image.size.height), from: .zero, operation: .sourceOver, fraction: 1,
      respectFlipped: true, hints: nil)
  }
  func divider(_ y: Double, _ x: Double = 21) {
    tile(.init(x: x, y: y, width: width - x * 2, height: 0.65), 0, rule)
  }
  func hint(_ text: String, _ y: Double = 302) {
    line(text, width / 2, y, 11.5, .medium, sub, 0.5, width - 26)
  }
  // Refresh values in place so that a meter tick never takes a button away mid-click.
  @discardableResult func control(
    _ id: String, _ title: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double,
    _ style: MenuControl.Style = .button, detail: String = "", symbol: String = "",
    trailing: String = "", highlight: Bool = false, enabled: Bool = true,
    _ action: @escaping (MenuSheet) -> Void
  ) -> MenuControl {
    active.insert(id)
    let b: MenuControl
    if let old = controls[id] {
      b = old
    } else {
      b = MenuControl()
      b.isBordered = false
      b.identifier = NSUserInterfaceItemIdentifier(id)
      b.target = self
      b.action = #selector(press(_:))
      controls[id] = b
      addSubview(b)
    }
    b.frame = .init(x: x, y: y, width: width, height: height)
    b.style = style
    b.detail = detail
    b.symbol = symbol
    b.emphasized = highlight
    b.trailing = trailing
    b.title = title
    b.isEnabled = enabled
    b.onTap = action
    let description = detail.isEmpty ? title : title + " · " + detail
    b.setAccessibilityLabel(description)
    b.toolTip = description
    b.needsDisplay = true
    return b
  }
  @objc func press(_ b: MenuControl) {
    guard b.isEnabled else { return }
    b.onTap?(self)
    if superview != nil { nav.update() }
  }
  @discardableResult func row(
    _ id: String, _ title: String, _ value: String, _ y: Double, _ h: Double = 40,
    icon: String = "", arrow: String = "chevron.right", highlight: Bool = false,
    enabled: Bool = true, _ action: @escaping (MenuSheet) -> Void
  ) -> MenuControl {
    control(
      id, title, 12, y - h / 2, width - 24, h, .row, detail: value, symbol: icon, trailing: arrow,
      highlight: highlight, enabled: enabled, action)
  }
  func pearlBalance() {
    let n = number(j.pearls)
    let label = tr("\(n) pearls", "진주 \(n)개")
    let width = 125.0
    let title = measure(label, 12) <= width - 14 ? label : "◉ " + n
    let button = control("pearls", title, self.width - width - 8, 2, width, 43, .link) {
      $0.open(.tokens)
    }
    button.toolTip = label
    button.setAccessibilityLabel(label)
  }
  func link(_ text: String, _ action: @escaping (MenuSheet) -> Void) {
    if onWater {
      let w = ceil(measure(text, 12)) + 48
      control("link", text, width - 10 - w, 2, w, 43, .waterLink, symbol: "pencil", action)
    } else {
      control("link", text, width - 109, 2, 99, 43, .link, action)
    }
  }
  func open(_ page: MenuPage) { nav.open(page) }
  func play(_ game: Int) {
    app.popover?.close()
    app.play(game)
  }
  func startGrowth() { app.enableGrowth(true) }
  var startTitle: String {
    j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작")
  }
  override func update() {
    active.removeAll(keepingCapacity: true)
    if route != .home {
      let title = reefGame.mode != 0 ? route.title : nav.previous.title
      let w = onWater ? ceil(measure(title, 12)) + 48 : 102
      control(
        "back", title, onWater ? 10 : 5, 2, w, 43, onWater ? .waterLink : .back,
        symbol: "chevron.left"
      ) { if $0.reefGame.mode != 0 { $0.reefGame = ReefRound() } else { $0.nav.back() } }
    }
    switch route {
    case .moreGames where reefGame.mode != 0: reefControls()
    case .home: homeControls()
    case .about: aboutControls()
    case .system, .tokens: readingControls()
    case .settings, .edit, .motion, .advanced, .bar, .languages, .sources, .general: preferenceControls()
    case .map: link(tr("Guide", "도감") + "  \(j.discoveries.count) / 7  ›") { $0.open(.guide) }
    case .harbor: marketControls()
    case .shop:
      shopTabs()
      pearlBalance()
    case .whale, .growth, .pod, .play, .moreGames, .focus, .guide: lifeControls()
    default: break
    }
    for id in Set(controls.keys).subtracting(active) {
      controls.removeValue(forKey: id)?.removeFromSuperview()
    }
    needsDisplay = true
  }
  override func draw(_ rect: NSRect) {
    tile(bounds, 0, rgb(dark ? 0x15202f : 0xf5f9fc))
    if onWater { reef(route == .about ? 163 : 150) }
    if route != .home {
      line(route.title, width / 2, 24, 15, .bold, onWater ? .white : ink, 0.5, width - 211)
      if !onWater { divider(47, 0) }
    }
    if headerOnly { return }
    switch route {
    case .harbor: drawMarket()
    case .moreGames where reefGame.mode != 0: drawReef()
    case .home: drawHome()
    case .about: drawAbout()
    case .system, .tokens: drawReadings()
    case .whale, .growth, .pod, .play, .moreGames, .focus, .guide: drawLife()
    default: drawPreferences()
    }
  }

  private var c: CGContext { NSGraphicsContext.current!.cgContext }
  private func col(_ n: Int, _ a: Double = 1) -> NSColor { rgb(n).withAlphaComponent(a) }
  private func box(
    _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ n: Int, _ r: Double = 0, _ a: Double = 1
  ) {
    tile(.init(x: x, y: y, width: w, height: h), r, col(n, a))
  }

  func reef(_ h: Double) {
    let bg = dark ? 0x15202f : 0xf5f9fc
    c.saveGState()
    c.clip(to: CGRect(x: 0, y: 0, width: width, height: h))
    NSGradient(colors: [
      col(0x133054), col(0x134365),
      col(habitatColors[app.habitat]),
    ])!.draw(in: CGRect(x: 0, y: 0, width: width, height: h), angle: 331)
    for (n, x) in [173, 197, 214, 268, 293, 311, 338].enumerated() {
      let q = Double(x)
      let w = Double([7, 11, 2, 16, 5, 8, 21][n])
      let p = NSBezierPath()
      p.move(to: .init(x: q, y: 0))
      p.line(to: .init(x: q + w, y: 0))
      p.line(to: .init(x: q + w - 45, y: h))
      p.line(to: .init(x: q - 67, y: h))
      p.close()
      NSGradient(starting: col(0x90fff7, n % 2 == 0 ? 0.11 : 0.05), ending: col(0x9cfaef, 0))!.draw(
        in: p, angle: 90)
    }
    for i in 0...45 {
      let x = Double((i * 61 + 7) % 344)
      let y = Double((i * i * 7 + i * 17 + 13) % Int(h))
      if x < 156 && y < h - 13 { continue }
      let r = Double(1 + i % 3)
      box(x, y, r + (i % 4 == 0 ? 5 : 0), i % 3 == 0 ? 2 : 1, 0xc1faff, 0, i % 3 == 0 ? 0.4 : 0.23)
    }
    for l in 0..<3 {
      for i in stride(from: 0, to: 346, by: 4) {
        let x = Double(i)
        let j = Double(l)
        let dy = 13.0 - 4.0 * j + 3.0 * sin(x * 0.056 + j) + 2 * cos(x * 0.14 + j)
        box(
          x, h - dy.rounded(), 4, 20, l == 0 ? 0x477f9a : l == 1 ? 0x123f60 : bg, 0,
          l == 0 ? 0.5 : l == 1 ? 0.84 : 1)
      }
    }
    for (x, y, u) in [
      (331, 26, 0x173752), (321, 16, 0x23617a), (339, 18, 0x1a435f), (307, 10, 0x214867),
      (170, 9, 0x164b67), (7, 13, 0x163450),
    ] {
      for i in 0..<(y / 2) {
        let off = (i / 3) % 3
        box(Double(x + 2 * off), h - Double(i * 2) - 5, 3, 4, u)
      }
    }
    if h < 120 {
      for (x, y, s) in [(162, 50, 4), (173, 41, 3), (170, 29, 2), (306, 75, 3), (310, 67, 2)] {
        col(0xabf6ff, 0.59).setStroke()
        let b = NSBezierPath(ovalIn: CGRect(x: x, y: y, width: s, height: s))
        b.lineWidth = 1
        b.stroke()
      }
    }
    c.restoreGState()
  }
}
