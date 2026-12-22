import AppKit

final class MapPage: DeckPage {
  let travelButton = NSButton(title: "", target: nil, action: nil)
  private let back = NSButton(), forward = NSButton()
  private var stops = [MapStop]()
  private var selected: Int
  private var lastOpen = -1
  private var chart: NSImage?
  private var localFood: NSImage?
  private var wildlife: NSImage?

  required init?(coder: NSCoder) { nil }
  override init(_ app: SwiftWhale) {
    selected = app.journey.activeRegion
    super.init(app)
    for (i, point) in SeaAtlas.ports.enumerated() {
      let stop = MapStop(
        frame: CGRect(x: point.x * 2 - 39, y: point.y * 2 - 31, width: 78, height: 76))
      stop.tag = i
      stop.isBordered = false
      stop.target = self
      stop.action = #selector(inspect(_:))
      stops.append(stop)
      addSubview(stop)
    }
    travelButton.frame = CGRect(x: 63, y: 454, width: 234, height: 36)
    travelButton.font = .systemFont(ofSize: 13, weight: .semibold)
    travelButton.target = self
    travelButton.action = #selector(travel)
    addSubview(travelButton)
    for b in [back, forward] {
      let previous = b === back
      b.frame = CGRect(x: previous ? 11 : 302, y: 454, width: 47, height: 36)
      b.bezelStyle = .rounded
      b.image = NSImage(
        systemSymbolName: previous ? "chevron.left" : "chevron.right", accessibilityDescription: nil
      )
      b.target = self
      b.action = #selector(step(_:))
      b.keyEquivalent = String(
        UnicodeScalar(previous ? NSLeftArrowFunctionKey : NSRightArrowFunctionKey)!)
      b.keyEquivalentModifierMask = []
      addSubview(b)
    }
    update()
  }

  // The selection is local to this popover. Inspecting a locked habitat
  // must not move the swimmer or change its next meal.
  func preview(_ index: Int) {
    guard stops.indices.contains(index) else { return }
    selected = index
    localFood = nil
    wildlife = nil
    update()
    announceSelection()
  }

  @objc private func inspect(_ sender: NSButton) { preview(sender.tag) }
  @objc private func step(_ sender: NSButton) { preview(selected + (sender === back ? -1 : 1)) }
  @objc private func travel() {
    if !app.growing {
      app.enableGrowth(true)
    } else if canTravel {
      _ = app.travel(to: selected)
    }
    update()
    announceSelection()
  }

  private func announceSelection() {
    guard window != nil else { return }
    NSAccessibility.post(
      element: self, notification: .announcementRequested,
      userInfo: [
        .announcement: details, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
      ])
  }

  private var canTravel: Bool {
    selected <= app.journey.furthestRegion && selected != app.journey.activeRegion
  }

  private var creature: Int { Journey.discoveryOrder[selected] }
  private var foodName: String { habitatFoodName(selected) }

  private var scene: String {
    switch selected {
    case 0: return tr("Sunlight ripples across warm sand.", "따뜻한 모래 위로 햇살이 일렁여요.")
    case 1: return tr("Tiny fish dart between the coral branches.", "작은 물고기들이 산호 사이를 누벼요.")
    case 2: return tr("Whitecaps roll out to the horizon.", "수평선까지 하얀 파도가 이어져요.")
    case 3: return tr("Pale blue icebergs drift with the current.", "옅푸른 빙산이 물결을 따라 흘러가요.")
    case 4: return tr("Small lights flicker in the deep.", "깊은 바다에서 작은 불빛이 깜박여요.")
    case 5: return tr("Hot water rises from cracks in the seafloor.", "해저 바위 틈에서 뜨거운 물이 솟아요.")
    default: return tr("Stars shimmer on a violet sea.", "보랏빛 바다 위에 별빛이 반짝여요.")
    }
  }

  private func state(_ index: Int) -> String {
    if index == app.journey.activeRegion {
      if app.growing { return tr("You’re here", "현재 위치") }
      return app.journey.hasStarted ? tr("Last stop", "지난 위치") : tr("Start", "출발지")
    }
    return index <= app.journey.furthestRegion ? tr("Open", "이동 가능") : tr("Locked", "잠김")
  }

  private var progress: [(String, String, Double)] {
    let j = app.journey
    let lv = Journey.regionLevels[selected]
    let km = Journey.regionKM[selected]
    let distance = j.distanceKM.formatted(.number.precision(.fractionLength(0...3)))
    // Existing players keep the seas they reached before levels were required.
    let retained = selected <= j.furthestRegion && j.bestLevel < lv
    let goal = tr("Goal", "목표")
    let levelText =
      retained
      ? "\(j.bestLevel)  ·  " + tr("Already open", "기존에 열림") : "\(j.bestLevel)  ·  \(goal) \(lv)"
    let kmText = km > 0 ? "\(distance) km  ·  \(goal) \(number(km)) km" : "\(distance) km"
    return [
      (
        tr("Best level", "최고 레벨"), levelText,
        retained || lv == 0 ? 1 : Double(j.bestLevel) / Double(lv)
      ),
      (tr("Distance", "누적 거리"), kmText, km == 0 ? 1 : j.distanceKM / Double(km)),
    ]
  }

  private var details: String {
    let readings = progress.map { $0.0 + " " + $0.1 }.joined(separator: ", ")
    return [
      regionName(selected), state(selected), scene, tr("Food", "먹이") + " " + foodName,
      tr("Wildlife", "해양 생물") + " " + creatureName(creature), readings,
    ].joined(separator: ", ")
  }

  override func update() {
    let j = app.journey
    if lastOpen != j.furthestRegion {
      lastOpen = j.furthestRegion
      chart = SeaAtlas.image(openThrough: lastOpen)
    }
    if localFood == nil { localFood = habitatBaitIcon(selected) }
    if wildlife == nil { wildlife = buddyIcon(creature) }
    let names = [
      tr("Shallows", "얕은 바다"), tr("Reef", "산호초"), tr("Open sea", "대양"),
      tr("Ice", "빙해"), tr("Midnight", "심해"), tr("Vents", "열수구"), tr("Astral", "별빛 바다"),
    ]
    for (i, stop) in stops.enumerated() {
      stop.name = names[i]
      stop.current = i == j.activeRegion
      stop.locked = i > lastOpen
      stop.chosen = i == selected
      stop.toolTip = regionName(i) + "  ·  " + state(i)
      stop.setAccessibilityLabel(regionName(i) + ", " + state(i))
      stop.setAccessibilityValue(stop.chosen ? tr("Selected", "선택됨") : "")
      stop.setAccessibilityHelp(stop.chosen ? details : tr("Preview this sea.", "이 바다를 미리 봅니다."))
      stop.needsDisplay = true
    }
    back.isEnabled = selected > 0
    forward.isEnabled = selected < stops.count - 1
    back.setAccessibilityLabel(tr("Previous sea", "이전 바다"))
    forward.setAccessibilityLabel(tr("Next sea", "다음 바다"))
    if !app.growing {
      travelButton.title =
        j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작")
    } else if canTravel {
      travelButton.title = tr("Travel to \(regionName(selected))", "이곳으로 이동")
    } else {
      travelButton.title =
        selected == j.activeRegion ? tr("Current location", "현재 위치") : tr("Locked", "잠김")
    }
    travelButton.isEnabled = !app.growing || canTravel
    setAccessibilityLabel(tr("Sea map", "항로 지도"))
    needsDisplay = true
  }

  override func draw(_ rect: NSRect) {
    let j = app.journey
    tile(bounds, 0, bg)
    if let chart { drawIcon(chart, CGPoint(x: 180, y: 131), 360) }
    let whereNow = app.growing ? regionName(j.activeRegion) : tr("Growth off", "성장 꺼짐")
    tile(CGRect(x: 15, y: 16, width: 7, height: 7), 3.5, rgb(0x79ffe0))
    caption(whereNow, 29, 11, 12, .semibold, .white)
    let count = "\(lastOpen+1) / \(stops.count)"
    caption(tr("\(count) open", "\(count) 열림"), 342, 11, 12, .semibold, rgb(0xadfbed), true)

    tile(CGRect(x: 12, y: 250, width: 336, height: 194), 14, card)
    headline(regionName(selected), CGRect(x: 26, y: 261, width: 224, height: 25), 18, ink)
    let tone = selected > lastOpen ? sub : teal
    let badge = CGRect(x: 254, y: 262, width: 79, height: 21)
    tile(badge, 10, tone.withAlphaComponent(0.11))
    headline(state(selected), CGRect(x: 254, y: 265, width: 79, height: 16), 11, tone, .center)
    caption(scene, 26, 288, 12, .medium, sub)
    for i in 0...1 {
      let x = 26.0 + Double(i) * 156
      tile(CGRect(x: x, y: 315, width: 37, height: 34), 9, teal.withAlphaComponent(0.09))
      if let icon = i == 0 ? localFood : wildlife {
        drawIcon(icon, CGPoint(x: x + 18.5, y: 332), i == 0 ? 27 : 36)
      }
      caption(i == 0 ? tr("Food", "먹이") : tr("Wildlife", "해양 생물"), x + 45, 315, 10.5, .medium, sub)
      caption(i == 0 ? foodName : creatureName(creature), x + 45, 330, 12, .semibold, ink)
    }
    tile(CGRect(x: 26, y: 360, width: 307, height: 0.5), 0, sub.withAlphaComponent(0.27))
    for (i, line) in progress.enumerated() {
      let y = 368.0 + 35 * Double(i)
      caption(line.0, 26, y, 12, .medium, ink)
      caption(
        (line.2 >= 1 ? "✓  " : "") + line.1, 333, y, 12, .semibold, line.2 >= 1 ? teal : ink, true)
      meterBar(CGRect(x: 26, y: y + 20, width: 307, height: 5), max(0, line.2), teal)
    }
  }
}

private final class MapStop: NSButton {
  var name = "", current = false, chosen = false, locked = false
  override var isFlipped: Bool { true }
  override func draw(_ rect: NSRect) {
    let amber = rgb(0xffdc86)
    let mint = rgb(0x74f1d4)
    let blue = rgb(0x09213c)
    let border = chosen && !current ? amber : mint
    if chosen || isHighlighted {
      for x in [4.0, 72.0] {
        for y in [2.0, 50.0] {
          tile(CGRect(x: x, y: y == 2 ? 2 : 44, width: 2, height: 8), 0, border)
          tile(CGRect(x: x == 4 ? 4 : 66, y: y, width: 8, height: 2), 0, border)
        }
      }
    }
    let fill = current ? mint : chosen ? amber : blue.withAlphaComponent(0.88)
    let text: NSColor = chosen || current ? blue : .white
    let width = min(
      76,
      ceil(
        name.size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold)]).width)
        + Double(locked ? 26 : current ? 24 : 15))
    let left = (78 - width) / 2
    tile(CGRect(x: left, y: 55, width: width, height: 19), 8, fill)
    if locked {
      let x = left + 7
      tile(CGRect(x: x + 1, y: 60, width: 6, height: 7), 3, text)
      tile(CGRect(x: x + 2.5, y: 61.5, width: 3, height: 4), 1, fill)
      tile(CGRect(x: x, y: 64, width: 8, height: 6), 1, text)
    } else if current {
      tile(CGRect(x: left + 6, y: 61, width: 7, height: 7), 3.5, text)
    }
    caption(name, left + Double(locked ? 19 : current ? 17 : 7), 57, 11, .semibold, text)
  }
}

// One chart pixel occupies two points. The entire chart is cached until a
// new sea opens. Selection, focus and language changes only redraw the labels.
private final class SeaAtlas {
  static let ports: [CGPoint] = [
    CGPoint(x: 24, y: 95), CGPoint(x: 69, y: 85), CGPoint(x: 116, y: 99), CGPoint(x: 155, y: 72),
    CGPoint(x: 121, y: 36), CGPoint(x: 73, y: 43), CGPoint(x: 25, y: 33),
  ]
  private typealias Color = UInt32
  private var pixels = [Color](repeating: 0, count: 180 * 131)
  private let foam: Color = 0xd2ffff, night: Color = 0x0c2348

  static func image(openThrough: Int) -> NSImage? {
    let atlas = SeaAtlas()
    atlas.ocean()
    atlas.course(openThrough)
    for (i, port) in ports.enumerated() {
      let x = Int(port.x)
      let y = Int(port.y)
      switch i {
      case 0: atlas.shallows(x, y)
      case 1: atlas.reef(x, y)
      case 2: atlas.wave(x, y)
      case 3: atlas.ice(x, y)
      case 4: atlas.midnight(x, y)
      case 5: atlas.vents(x, y)
      default: atlas.astral(x, y)
      }
    }
    let data = atlas.pixels.withUnsafeBytes { Data($0) }
    guard let source = CGDataProvider(data: data as CFData),
      let image = CGImage(
        width: 180, height: 131, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 180 * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: [
          .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
        ],
        provider: source, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { return nil }
    return NSImage(cgImage: image, size: CGSize(width: 360, height: 262))
  }

  private func dot(_ x: Int, _ y: Int, _ c: Color) {
    guard (0..<180).contains(x), (0..<131).contains(y) else { return }
    pixels[y * 180 + x] = 0xff00_0000 | c
  }

  private func bar(_ x: Int, _ y: Int, _ n: Int, _ c: Color) {
    for j in 0..<n { dot(x + j, y, c) }
  }

  private func oval(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: Color) {
    for j in -h...h {
      let extent = Int((Double(w) * sqrt(1 - pow(Double(j) / Double(h), 2))).rounded())
      bar(x - extent, y + j, extent * 2 + 1, c)
    }
  }

  private func line(_ x: Int, _ y: Int, _ u: Int, _ v: Int, _ c: Color) {
    let n = max(1, abs(u - x), abs(v - y))
    for i in 0...n {
      let q = Double(i) / Double(n)
      dot(x + Int((q * Double(u - x)).rounded()), y + Int((q * Double(v - y)).rounded()), c)
    }
  }

  private func spark(_ x: Int, _ y: Int, _ c: Color) {
    bar(x - 1, y, 3, c)
    line(x, y - 2, x, y + 2, c)
    dot(x, y, 0xffffff)
  }

  private func mix(_ a: Color, _ b: Color, _ q: Double) -> Color {
    let fraction = Color(max(0, min(1, q)) * 256)
    func channel(_ shift: Int) -> Color {
      let x = (a >> shift) & 255
      let y = (b >> shift) & 255
      return ((x * (256 - fraction) + y * fraction) >> 8) << shift
    }
    return channel(16) | channel(8) | channel(0)
  }

  private func ocean() {
    for y in 0..<131 {
      for x in 0..<180 {
        let t = Double(y) + 4 * sin(Double(x) / 12) + 3 * sin(Double(x + y) / 8)
        let shade =
          t < 44 ? mix(0x071b38, 0x1a3e73, t / 44) : mix(0x1a3e73, 0x007c90, (t - 44) / 84)
        dot(x, y, shade)
      }
    }
    // Nested, uneven contour bands give the islands a common coastline.
    let shelves: [Color] = [0x20d1bc, 0x17acb0, 0x247ec0, 0x50bfda, 0x333176, 0x535482, 0x704bab]
    for (i, p) in Self.ports.enumerated() {
      let x = Int(p.x)
      let y = Int(p.y) + 5
      for v in -15...15 {
        for u in -23...23 {
          let r =
            hypot(Double(u), Double(v) * 1.7) + 1.4 * sin(Double(u + 2 * v + i) * 0.45)
            + cos(Double(u - v) * 0.7)
          guard r < 22 else { continue }
          let alpha: Double = r < 12 ? 0.85 : r < 16 ? 0.60 : r < 19 ? 0.39 : 0.18
          let c = mix(pixels[(y + v) * 180 + x + u], shelves[i], alpha)
          dot(x + u, y + v, c)
        }
      }
    }
    for i in 0..<224 {
      let x = (73 * i + 11 * i * i + 9) % 178
      let y = 17 + (23 * i + 17 * i * i + 3) % 110
      let color = mix(pixels[180 * y + x], 0x82e9ff, i % 7 == 0 ? 0.46 : 0.19)
      bar(x, y, 1 + i % 4, color)
      if i % 6 == 0 { bar(x + 2, y - 1, 2, color) }
    }
    for (x, y) in [(9, 68), (47, 57), (94, 27), (137, 92), (32, 118), (163, 27), (89, 112)] {
      spark(x, y, 0x59c2ce)
    }
    // A small school in the channel between the two arms of the route.
    for (x, y) in [(97, 65), (105, 69), (89, 68), (101, 60)] {
      bar(x, y, 4, 0x62c4d8)
      bar(x + 1, y - 1, 2, 0x94e3eb)
      dot(x + 4, y - 1, 0x76cfdb)
      dot(x + 4, y + 1, 0x76cfdb)
    }
  }

  private func course(_ unlocked: Int) {
    let bends = [(40, 66), (96, 76), (149, 103), (159, 36), (95, 54), (52, 19)]
    for i in bends.indices {
      let p = Self.ports[i]
      let q = Self.ports[i + 1]
      let (x, y) = bends[i]
      let lit = i < unlocked
      var points = [(Int, Int)]()
      for j in 0...110 {
        let a = Double(j) / 110
        let b = 1 - a
        let px = p.x * b * b + Double(x) * 2 * a * b + q.x * a * a
        let py = p.y * b * b + Double(y) * 2 * a * b + q.y * a * a
        let u = Int(px.rounded())
        let v = Int(py.rounded())
        if points.last?.0 != u || points.last?.1 != v { points.append((u, v)) }
      }
      for (j, p) in points.enumerated() where lit || j % 6 < 3 { oval(p.0, p.1, 1, 1, 0x0b3154) }
      for (j, p) in points.enumerated() where lit || j % 6 < 3 {
        dot(p.0, p.1, lit ? 0x89fbe2 : 0x94aeca)
        if lit && j % 9 == 4 { oval(p.0, p.1, 1, 1, 0xffe59b) }
      }
    }
  }

  private func surf(_ x: Int, _ y: Int, _ tint: Color) {
    oval(x, y + 8, 16, 3, tint)
    bar(x - 11, y + 11, 10, foam)
    bar(x + 5, y + 10, 8, foam)
    bar(x + 13, y + 8, 5, tint)
    bar(x - 19, y + 7, 5, foam)
  }

  private func shallows(_ x: Int, _ y: Int) {
    surf(x, y, 0x7bf4e8)
    oval(x, y + 6, 14, 4, 0xdf9951)
    oval(x - 1, y + 5, 13, 4, 0xffdc89)
    oval(x - 1, y + 4, 10, 3, 0xffefb0)
    for j in 0...11 {
      let u = x - 4 - j * j / 28
      bar(u, y + 4 - j, 3, 0x904834)
      bar(u, y + 4 - j, 2, j % 3 == 0 ? 0xd67d39 : 0xf4aa4d)
    }
    for side in [-1, 1] {
      for (length, lift) in [(9, 0), (6, 4), (5, -4)] {
        for j in 0...length {
          let u = x - 7 + side * j
          let v = y - 8 + (lift * j) / length - ((length - j) * j) / 6
          line(u, v, u, v + 2, 0x126449)
          dot(u, v + 1, 0x1cc27c)
          dot(u, v, 0x9bed79)
        }
      }
    }
    oval(x - 6, y - 6, 1, 1, 0x92522b)
    for u in [3, 7, 10] {
      oval(x + u, y + 2, 3, 2, 0x1f8158)
      oval(x + u - 1, y + 1, 2, 1, 0x77ce51)
    }
    bar(x - 1, y + 7, 3, 0xf3a561)
    dot(x + 9, y + 6, 0xf18650)
  }

  private func reef(_ x: Int, _ y: Int) {
    surf(x, y, 0x5bd8d2)
    oval(x, y + 5, 13, 4, 0x465095)
    oval(x - 3, y + 4, 10, 3, 0x8067a7)
    for i in 0..<7 {
      let u = x + 8 + i
      line(u, y + 5, x + 6 + 2 * i, y - 2 - i % 4, 0x2ed689)
      dot(x + 6 + 2 * i, y - 2 - i % 4, 0xacfb99)
    }
    for (u, v, scale) in [(-9, 5, 1), (0, 4, 2)] {
      let a = x + u
      let b = y + v
      let tint: Color = scale == 1 ? 0xffab54 : 0xff647c
      for (dx, dy, ex, ey) in [
        (0, 0, 0, -7), (0, -3, -3, -4), (-3, -4, -3, -6), (0, -2, 3, -3), (3, -3, 3, -5),
        (0, -5, 2, -6), (2, -6, 2, -7),
      ] {
        let ax = a + dx * scale
        let ay = b + dy * scale
        let bx = a + ex * scale
        let by = b + ey * scale
        line(ax - 1, ay + 1, bx - 1, by + 1, 0xbb4167)
        line(ax, ay, bx, by, tint)
        line(ax + 1, ay, bx + 1, by, tint)
        if ex == dx { bar(bx, by, 2, 0xffdfb2) }
      }
    }
    for i in 0..<4 {
      let u = x + 2 + i * 2
      oval(u, y + 6 - i % 2, 2, 2, 0xa855bf)
      bar(u - 1, y + 4 - i % 2, 3, 0xf1a4ed)
      dot(u, y + 4 - i % 2, 0x643994)
    }
    spark(x + 9, y - 6, 0x9efbea)
  }

  private func wave(_ x: Int, _ y: Int) {
    surf(x, y, 0x4abeda)
    for j in 0..<13 {
      let width = Int(sqrt(Double(j + 1)) * 2.5)
      bar(x - width, y - 11 + j, width, 0xe5faff)
      bar(x + 2, y - 10 + j, max(1, j / 2), 0xffd675)
      dot(x - 1, y - 11 + j, 0x91d1e6)
    }
    line(x, y - 13, x, y + 4, night)
    bar(x, y - 13, 6, 0xff5d51)
    bar(x, y - 12, 4, 0xfe8d67)
    for j in 0...4 {
      bar(x - 11 + j, y + 2 + j, 22 - 2 * j, j == 0 ? 0xffcb74 : j < 3 ? 0xbf583c : 0x5a385c)
    }
    for j in -14...14 {
      let v = y + 7 + Int((1.4 * sin(Double(j) * 0.42)).rounded())
      dot(x + j, v, foam)
      dot(x + j, v + 1, 0x12d9de)
    }
    for i in [8, 12] {
      dot(x + i, y - 8, foam)
      dot(x + i + 1, y - 7, foam)
      dot(x + i + 2, y - 8, foam)
    }
  }

  private func ice(_ x: Int, _ y: Int) {
    surf(x, y, 0x82e6ed)
    for (a, h) in [(-8, 12), (7, 16), (-1, 21)] {
      for j in 0...h {
        let width = j / 3 + 1
        let offset = x + a - j / 8
        bar(offset - width, y + 6 - h + j, width, j < 6 ? foam : 0xa0edf9)
        bar(offset, y + 6 - h + j, width + 1, j < 4 ? 0xbcf3fe : 0x4c9fdc)
        if j > 7 { dot(offset + width, y + 6 - h + j, 0x246ab4) }
        if j % 5 == 0 { dot(offset - 1, y + 6 - h + j, foam) }
      }
    }
    bar(x - 14, y + 7, 25, foam)
    bar(x - 4, y + 8, 9, 0x56b7ee)
    bar(x - 15, y + 3, 5, foam)
    spark(x - 11, y - 9, foam)
  }

  private func midnight(_ x: Int, _ y: Int) {
    surf(x, y, 0x5268bf)
    oval(x, y + 5, 14, 5, 0x584dab)
    oval(x, y + 4, 13, 4, 0x191945)
    oval(x, y + 3, 9, 3, 0x090b30)
    for (dx, h) in [(-10, 7), (-6, 11), (9, 8), (5, 15)] {
      let u = x + dx
      line(u, y + 4, u, y + 4 - h, 0x6551c2)
      line(u + 1, y + 4, u + 1, y + 4 - h, 0x8f9afd)
      oval(u, y + 4 - h, 2, 2, 0x217ed3)
      oval(u, y + 4 - h, 1, 1, 0x7ef9fc)
      dot(u, y + 4 - h, foam)
    }
    oval(x - 1, y - 6, 5, 5, 0xdabfff)
    oval(x + 1, y - 8, 4, 4, 0x383479)
    dot(x + 1, y - 9, foam)
    spark(x - 10, y - 10, 0xbdadff)
  }

  private func vents(_ x: Int, _ y: Int) {
    surf(x, y, 0x7771bd)
    oval(x, y + 6, 13, 4, 0x343865)
    for (dx, h) in [(-8, 8), (1, 14), (8, 7)] {
      let u = x + dx
      let v = y + 6 - h
      for i in 0...h {
        let w = 2 + (i * i) / (h * 3)
        bar(u - w, v + i, w * 2 + 1, 0x22213e)
        bar(u - w, v + i, w, i % 4 == 0 ? 0x7d5275 : 0x604763)
        dot(u - w, v + i, 0xcf6456)
        if i < h - 1 { dot(u + (i / 2) % 2, v + i, 0xff7146) }
      }
      oval(u, v, 3, 1, 0xff543a)
      bar(u - 2, v - 1, 5, 0xffae42)
      bar(u - 1, v - 1, 3, 0xffed86)
      for j in 0..<4 {
        let px = u + (j % 2 == 0 ? 1 : -1)
        oval(px, v - 3 - j * 2, 1, 1, j < 2 ? 0xff8248 : 0xbb7d8a)
        dot(px, v - 4 - j * 2, j == 0 ? 0xffea8c : 0xffbb8f)
      }
    }
    dot(x - 5, y + 6, 0xffb044)
    bar(x + 2, y + 8, 3, 0xff6747)
  }

  private func astral(_ x: Int, _ y: Int) {
    oval(x, y + 7, 13, 3, 0x533897)
    oval(x, y - 2, 9, 9, 0x553190)
    oval(x - 1, y - 3, 8, 8, 0xa965eb)
    oval(x - 3, y - 5, 6, 5, 0xff99c6)
    for i in 0..<112 {
      let a = Double(i) * Double.pi / 56
      let dx = Int((15 * cos(a)).rounded())
      if sin(a) < 0 && abs(dx) < 9 { continue }
      let dy = Int((4 * sin(a)).rounded()) - dx / 3
      dot(x + dx, y - 1 + dy, 0xffae70)
      dot(x + dx, y - 2 + dy, 0xffefab)
    }
    bar(x - 5, y - 8, 5, 0xffd3ca)
    spark(x - 13, y - 7, 0xffedab)
    spark(x + 11, y + 6, foam)
    spark(x + 8, y - 12, 0x7affeb)
  }
}
