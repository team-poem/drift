import AppKit
import UniformTypeIdentifiers

let waters = [0x196f88, 0x293984, 0x317eaf, 0xb55969, 0x554293, 0x436079]

func number(_ value: Int) -> String { value.formatted(.number) }
func sky(_ rect: CGRect, route: Int, seed: UInt32 = 0) {
  NSGraphicsContext.saveGraphicsState()
  NSBezierPath(rect: rect).addClip()
  NSGradient(starting: rgb(0x0a203e), ending: rgb(waters[route]))?.draw(in: rect, angle: 330)
  for k in 0...2 {
    let p = NSBezierPath()
    p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
    for x in stride(from: rect.minX, through: rect.maxX + 3, by: 3) {
      let y = rect.maxY - 14 - Double(k) * 10 + 7 * sin(x * 0.021 + Double(k) * 2)
      p.line(to: CGPoint(x: x, y: y))
    }
    p.line(to: CGPoint(x: rect.maxX, y: rect.maxY))
    p.close()
    rgb(k == 0 ? 0x091730 : 0x95faf7).withAlphaComponent(k == 0 ? 0.35 : 0.11).setFill()
    p.fill()
  }
  for i in 0..<Int(rect.width * rect.height / 2050) {
    let x = rect.minX + Double((i * 97 + Int(seed)) % Int(rect.width))
    let y = rect.minY + Double((i * i * 7 + i * 43 + 47) % Int(rect.height))
    let r = Double(i % 3 + 1)
    NSColor.white.withAlphaComponent(0.32).setStroke()
    NSBezierPath(ovalIn: CGRect(x: x, y: y, width: r, height: r)).stroke()
  }
  NSGraphicsContext.restoreGraphicsState()
}
func drawIcon(_ image: NSImage, _ center: CGPoint, _ width: Double) {
  NSGraphicsContext.current?.imageInterpolation = .none
  let height = width * image.size.height / image.size.width
  image.draw(
    in: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height),
    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}
func meterBar(_ rect: CGRect, _ value: Double, _ color: NSColor) {
  tile(rect, rect.height / 2, color.withAlphaComponent(0.18))
  if value > 0 {
    tile(
      CGRect(
        x: rect.minX, y: rect.minY, width: max(rect.height, rect.width * min(1, value)),
        height: rect.height), rect.height / 2, color)
  }
}
func headline(
  _ string: String, _ rect: CGRect, _ size: Double, _ color: NSColor,
  _ align: NSTextAlignment = .left
) {
  let para = NSMutableParagraphStyle()
  para.alignment = align
  para.lineBreakMode = .byTruncatingTail
  string.draw(
    in: rect,
    withAttributes: [
      .foregroundColor: color, .font: NSFont.systemFont(ofSize: size, weight: .bold),
      .paragraphStyle: para,
    ])
}

final class DriftTabs: NSView {
  unowned let app: SwiftWhale
  let tabs = NSSegmentedControl(
    labels: ["Overview", "Whale", "Journey"], trackingMode: .selectOne, target: nil, action: nil)
  var page: NSView?
  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    tile(bounds, 0, rgb(dark ? 0x111d2b : 0xeef3f7))
  }
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 548))
    tabs.frame = CGRect(x: 10, y: 6, width: 340, height: 30)
    tabs.segmentDistribution = .fillEqually
    tabs.target = self
    tabs.action = #selector(switchPage)
    tabs.selectedSegment = 0
    addSubview(tabs)
    switchPage()
  }
  @objc func switchPage() {
    page?.removeFromSuperview()
    let v: NSView
    if tabs.selectedSegment == 0 {
      v = Dashboard(app)
    } else {
      v = WhalePage(app, history: tabs.selectedSegment == 2)
    }
    v.setFrameOrigin(CGPoint(x: 0, y: 41))
    addSubview(v)
    page = v
  }
  func update() {
    (page as? Dashboard)?.update()
    (page as? WhalePage)?.update()
  }
}

final class WhalePage: NSView {
  unowned let app: SwiftWhale
  let history: Bool
  let primary = NSButton(), secondary = NSButton()
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale, history: Bool) {
    self.app = app
    self.history = history
    super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 507))
    for (i, b) in [primary, secondary].enumerated() {
      b.frame = CGRect(x: 12 + 168 * i, y: 457, width: 166, height: 35)
      b.bezelStyle = .rounded
      b.target = self
      b.action = #selector(action(_:))
      addSubview(b)
    }
    update()
  }
  func update() {
    if !app.growing {
      primary.title = app.journey.hasStarted ? "Resume growth" : "Start growing"
      secondary.title = "Preview stages"
    } else if history {
      primary.title = "Field guide"
      secondary.title = "Manage pod"
    } else {
      primary.title = app.journey.whale.pending ? "Evolve…" : "My whale"
      secondary.title = "Connect AI…"
    }
    needsDisplay = true
  }
  @objc func action(_ sender: NSButton) {
    if !app.growing {
      if sender === primary {
        app.enableGrowth(true)
        app.showLog(0)
      } else {
        app.showLog(1)
      }
    } else if history {
      app.showLog(sender === primary ? 2 : 3)
    } else {
      app.showLog(sender === primary ? (app.journey.whale.pending ? 1 : 0) : 4)
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    let ink = rgb(dark ? 0xf1f8ff : 0x142b43)
    let sub = rgb(dark ? 0xb7cde3 : 0x52687e)
    let accent = rgb(dark ? 0x62e2d2 : 0x00796e)
    let card = rgb(dark ? 0x1d2c3e : 0xffffff)
    tile(bounds, 0, rgb(dark ? 0x111d2b : 0xeef3f7))
    let j = app.journey
    let w = j.whale
    let paused = !app.growing && j.hasStarted
    let state = app.growing ? app.growthLook : WhaleLook(w, mode: 0, accent: 0)
    sky(CGRect(x: 0, y: 0, width: 360, height: 163), route: state.route, seed: w.seed)
    caption(
      app.growing
        ? "LV. \(w.level)   /   " + Journey.stages[w.stage].uppercased() : "WHALE ODYSSEY", 20, 19,
      11, .bold, rgb(0x8df2df))
    headline(
      app.growing || paused ? w.name : "Meet your calf",
      CGRect(x: 19, y: 38, width: 188, height: 37), 24,
      .white)
    caption(
      app.growing
        ? Journey.routes[w.route] + " · " + species[w.species]
        : paused ? "Growth paused" : "Grow at your own pace",
      20, 77, 12, .medium, rgb(0xd6ebff))
    drawIcon(
      state.icon(skin: app.skin, kind: w.species), CGPoint(x: 272, y: 62),
      min(152, state.width * 1.28))
    meterBar(
      CGRect(x: 20, y: 111, width: 320, height: 7),
      w.level == 100 ? 1 : Double(w.levelXP) / Double(max(1, w.nextXP)), rgb(0x72f0d4))
    caption(
      w.level == 100 ? "Max level" : "\(number(w.levelXP)) / \(number(w.nextXP)) XP", 20, 124, 11,
      .semibold, .white)
    caption(
      w.pending ? "Ready to evolve" : "+" + number(j.dailyXP) + " XP today", 340, 124, 11, .medium,
      .white, true)
    tile(CGRect(x: 12, y: 153, width: 336, height: 286), 14, card)
    if !app.growing {
      caption("A lifetime of swims", 27, 172, 16, .bold, ink)
      for (i, row) in [
        ("01", "Name your whale", "Start small and grow through six stages."),
        ("02", "Earn XP", "Play, finish a focus timer or connect AI."),
        ("03", "Choose a path", "At level 20, choose a sea to call home."),
      ].enumerated() {
        let y = 209 + Double(i) * 64
        caption(row.0, 28, y, 12, .bold, accent)
        caption(row.1, 60, y, 13, .semibold, ink)
        caption(row.2, 60, y + 20, 12, .regular, sub)
      }
      caption(
        paused ? "Resume to reconnect your selected tools." : "AI connections are off by default.",
        27, 404, 12, .medium, accent)
    } else if !history {
      caption("Today", 27, 170, 16, .bold, ink)
      caption(
        number(j.today.values.reduce(0, +)) + " tokens", 333, 171, 14, .semibold, accent, true)
      let enabled = app.sources
      let today = j.today
      for (i, key) in AIUsage.providers.enumerated() {
        let y = 209.0 + Double(i) * 30
        tile(CGRect(x: 28, y: y + 4, width: 8, height: 8), 4, rgb(providerColors[i]))
        caption(key, 46, y, 13, .medium, ink)
        let count = today[key] ?? 0
        caption(
          enabled.contains(key) || count > 0 ? number(count) : "Off", 332, y, 13, .medium, sub, true
        )
      }
      caption(number(j.cachedToday) + " cached tokens excluded", 27, 365, 11, .regular, sub)
      tile(CGRect(x: 27, y: 392, width: 305, height: 1), 0, sub.withAlphaComponent(0.2))
      caption("Bond   \(w.bond)%", 27, 405, 12, .semibold, accent)
      caption(j.daysTogether, 332, 405, 12, .medium, sub, true)
    } else {
      caption(j.region, 27, 169, 16, .bold, ink)
      caption(
        String(format: "%.1f km", Double(j.totalTokens) / 1000), 332, 171, 13, .semibold, accent,
        true)
      for i in 0..<Journey.regions.count {
        let y = 207.0 + Double(i) * 26
        let discovered = j.discoveries.contains(Journey.discoveryOrder[i])
        tile(
          CGRect(x: 28, y: y + 4, width: 8, height: 8), 4,
          discovered ? accent : sub.withAlphaComponent(0.32))
        caption(Journey.regions[i], 46, y, 12, .medium, discovered ? ink : sub)
        caption(
          discovered ? "Found" : String(format: "%.0f km", Journey.discoveryKm[i]), 331, y, 12,
          .medium, discovered ? accent : sub, true)
      }
      caption("\(j.discoveries.count)/7 discoveries", 27, 403, 12, .semibold, accent)
      caption("\(j.achievements.count) achievements", 332, 403, 12, .medium, sub, true)
    }
  }
}

// Render a static card only on request. Token counts and provider names are opt-in.
final class WhaleCard: NSView {
  unowned let app: SwiftWhale
  let totals: Bool, tools: Bool
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale, totals: Bool, tools: Bool) {
    self.app = app
    self.totals = totals
    self.tools = tools
    super.init(frame: CGRect(x: 0, y: 0, width: 480, height: 500))
  }
  override func draw(_ rect: NSRect) {
    let j = app.journey
    let w = j.whale
    sky(bounds, route: w.route, seed: w.seed)
    caption("Drift", 28, 22, 21, .bold, .white)
    caption(String(format: "#DW-%08X", w.seed), 452, 30, 12, .semibold, rgb(0xbde9ef), true)
    let appearance = WhaleLook(w, mode: 0, accent: tools ? app.lookState.accent : 0)
    drawIcon(
      appearance.icon(skin: app.skin, kind: w.species), CGPoint(x: 240, y: 151),
      min(310, appearance.width * 2.3))
    headline(w.name, CGRect(x: 24, y: 232, width: 432, height: 48), 34, .white, .center)
    headline(
      "Lv. \(w.level)  ·  \(Journey.stages[w.stage])  ·  \(Journey.routes[w.route]) \(species[w.species])",
      CGRect(x: 10, y: 280, width: 460, height: 32), 16, rgb(0x87f2df), .center)
    tile(CGRect(x: 28, y: 332, width: 424, height: 1), 0, NSColor.white.withAlphaComponent(0.32))
    headline(
      totals
        ? j.daysTogether + String(format: "     ·     %.1f km", w.km)
        : "\(j.daysTogether)     ·     Bond \(w.bond)%",
      CGRect(x: 24, y: 354, width: 432, height: 34), 19, .white, .center)
    if totals {
      headline(
        number(w.totalTokens) + " tokens", CGRect(x: 20, y: 391, width: 440, height: 25), 15,
        .white, .center)
    }
    if tools {
      let mix = j.mix
      let total = max(1, mix.values.reduce(0, +))
      let list = AIUsage.providers.compactMap { key -> String? in
        guard let n = mix[key], n > 0 else { return nil }
        return key + " " + String(Int(round(100 * Double(n) / Double(total)))) + "%"
      }
      headline(
        list.prefix(3).joined(separator: "  ·  "), CGRect(x: 12, y: 420, width: 456, height: 21),
        12, .white, .center)
      headline(
        list.dropFirst(3).joined(separator: "  ·  "), CGRect(x: 12, y: 440, width: 456, height: 21),
        12, .white, .center)
    }
  }
  func png() -> Data? {
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 1000, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    rep.size = bounds.size
    cacheDisplay(in: bounds, to: rep)
    return rep.representation(using: .png, properties: [:])
  }
}
