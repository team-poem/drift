import AppKit

final class MapPage: DeckPage {
  let travelButton: NSButton = MapControl()
  private let back = MapControl(), forward = MapControl()
  private var stops = [MapStop]()
  private(set) var selected: Int {
    didSet {
      if oldValue != selected {
        localFood = nil
        wildlife = nil
      }
    }
  }
  private var lastRegion: Int
  private var lastOpen = -1, chartStart = -1
  private var first: Int { selected < Int(SeaCoast) ? 0 : Int(SeaCoast) }
  private var chart: NSImage?
  private var localFood: NSImage?
  private var wildlife: NSImage?
  private let chartOrigin = CGPoint(x: -8, y: -28)

  required init?(coder: NSCoder) { nil }
  override init(_ app: SwiftWhale) {
    selected = app.journey.activeRegion
    lastRegion = selected
    super.init(app)
    setFrameSize(CGSize(width: 344, height: 284))
    for (i, point) in SeaAtlas.ports.enumerated() {
      let stop = MapStop(
        frame: CGRect(
          x: chartOrigin.x + point.x * 2 - 42, y: chartOrigin.y + point.y * 2 - 32, width: 84,
          height: 78))
      stop.tag = i
      stop.isBordered = false
      stop.target = self
      stop.action = #selector(inspect(_:))
      stops.append(stop)
      addSubview(stop)
    }
    travelButton.frame = CGRect(x: 242, y: 227, width: 86, height: 35)
    travelButton.isBordered = false
    travelButton.font = .systemFont(ofSize: 13, weight: .semibold)
    travelButton.target = self
    travelButton.action = #selector(travel)
    addSubview(travelButton)
    for b in [back, forward] {
      let previous = b === back
      b.frame = CGRect(x: previous ? 260 : 311, y: 9, width: 25, height: 27)
      b.isBordered = false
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
    guard Journey.regions.indices.contains(index) else { return }
    selected = index
    update()
    announceSelection()
  }

  @objc private func inspect(_ sender: NSButton) { preview(sender.tag) }
  @objc private func step(_ sender: NSButton) {
    let start = sender === back ? 0 : Int(SeaCoast)
    let current = app.journey.activeRegion
    preview((start..<(start + stops.count)).contains(current) ? current : start)
  }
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

  private var creature: Int? {
    Journey.discoveryOrder.indices.contains(selected) ? Journey.discoveryOrder[selected] : nil
  }
  private var foodName: String { habitatFoodName(selected) }

  private var scene: String {
    switch selected {
    case 0: return tr("Sunlight ripples across warm sand.", "따뜻한 모래 위로 햇살이 일렁여요.")
    case 1: return tr("Tiny fish dart between the coral branches.", "작은 물고기들이 산호 사이를 누벼요.")
    case 2: return tr("Whitecaps roll out to the horizon.", "수평선까지 하얀 파도가 이어져요.")
    case 3: return tr("Pale blue icebergs drift with the current.", "옅푸른 빙산이 물결을 따라 흘러가요.")
    case 4: return tr("Small lights flicker in the deep.", "깊은 바다에서 작은 불빛이 깜박여요.")
    case 5: return tr("Hot water rises from cracks in the seafloor.", "해저 바위 틈에서 뜨거운 물이 솟아요.")
    case 6: return tr("Stars shimmer on a violet sea.", "보랏빛 바다 위에 별빛이 반짝여요.")
    default: return tr("Swim rhythm", "유영 리듬") + " " + regionStroke(selected)
    }
  }

  private func state(_ index: Int) -> String {
    if index == app.journey.activeRegion {
      if app.growing { return tr("You’re here", "현재 위치") }
      return app.journey.hasStarted ? tr("Last stop", "지난 위치") : tr("Start", "출발지")
    }
    return index <= app.journey.furthestRegion ? tr("Open", "이동 가능") : tr("Locked", "잠김")
  }

  private var progress: String {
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
    return tr("Best level ", "최고 레벨 ") + levelText + ", " + tr("Distance ", "누적 거리 ") + kmText
  }

  private var details: String {
    let count = "\(app.journey.furthestRegion + 1) / \(Journey.regions.count)"
    var fields = [regionName(selected), state(selected), scene, tr("Food", "먹이") + " " + foodName]
    if let creature {
      fields.append(tr("Wildlife", "해양 생물") + " " + creatureName(creature))
      fields.append(tr("Swim rhythm", "유영 리듬") + " " + regionStroke(selected))
    }
    if let sighting = app.journey.sighting(in: selected) {
      fields.append(tr("Seen here", "여기서 발견") + " " + sighting)
    }
    return (fields + [progress, tr("\(count) open", "\(count) 열림")]).joined(separator: ", ")
  }

  override func update() {
    let j = app.journey
    if lastRegion != j.activeRegion {
      // Follow the swimmer on a new unlock unless the user is inspecting another destination.
      if selected == lastRegion { selected = j.activeRegion }
      lastRegion = j.activeRegion
    }
    if lastOpen != j.furthestRegion || chartStart != first {
      lastOpen = j.furthestRegion
      chartStart = first
      chart = SeaAtlas.image(first: first, openThrough: lastOpen)
    }
    if localFood == nil { localFood = habitatBaitIcon(selected) }
    if wildlife == nil, let creature { wildlife = buddyIcon(creature) }
    let names = [
      tr("Shallows", "얕은 바다"), tr("Reef", "산호초"), tr("Open sea", "대양"),
      tr("Ice", "빙해"), tr("Midnight", "심해"), tr("Vents", "열수구"), tr("Astral", "별빛 바다"),
      tr("Bones", "고래 무덤"), tr("Trench", "해구"), tr("City", "도시"),
      tr("Glow", "발광 심해"), tr("Primal", "태초"), tr("Haven", "성역"),
    ]
    let summary = details
    for (slot, stop) in stops.enumerated() {
      let i = first + slot
      stop.isHidden = !Journey.regions.indices.contains(i)
      if stop.isHidden { continue }
      stop.tag = i
      stop.name = names[i]
      stop.current = i == j.activeRegion
      stop.locked = i > lastOpen
      stop.chosen = i == selected
      stop.toolTip = stop.chosen ? summary : regionName(i) + "  ·  " + state(i)
      stop.setAccessibilityLabel(regionName(i) + ", " + state(i))
      stop.setAccessibilityValue(stop.chosen ? tr("Selected", "선택됨") : "")
      stop.setAccessibilityHelp(stop.chosen ? summary : tr("Preview this sea.", "이 바다를 미리 봅니다."))
      stop.needsDisplay = true
    }
    back.isEnabled = first > 0
    forward.isEnabled = first == 0
    back.setAccessibilityLabel(tr("Previous chart", "이전 지도"))
    forward.setAccessibilityLabel(tr("Next chart", "다음 지도"))
    back.toolTip = tr("Previous chart (←)", "이전 지도 (←)")
    forward.toolTip = tr("Next chart (→)", "다음 지도 (→)")
    if !app.growing {
      travelButton.title =
        j.hasStarted ? tr("Resume", "성장 재개") : tr("Start", "키우기 시작")
      travelButton.setAccessibilityLabel(
        j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작"))
    } else if canTravel {
      travelButton.title = tr("Travel", "이동")
      travelButton.setAccessibilityLabel(
        tr("Travel to \(regionName(selected))", "이동, \(regionName(selected))"))
    } else {
      travelButton.title =
        selected == j.activeRegion ? tr("You’re here", "현재 위치") : tr("Locked", "잠김")
      travelButton.setAccessibilityLabel(state(selected))
    }
    travelButton.isEnabled = !app.growing || canTravel
    travelButton.toolTip = summary
    toolTip = summary
    setAccessibilityLabel(tr("Sea map", "항로 지도"))
    needsDisplay = true
  }

  override func draw(_ rect: NSRect) {
    let j = app.journey
    tile(bounds, 0, rgb(dark ? 0x15202f : 0xf5f9fc))
    if let chart {
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(rect: CGRect(x: 0, y: 0, width: bounds.width, height: 205)).addClip()
      // A two-point grid keeps every pixel the same size on both 1× and Retina displays.
      drawIcon(
        chart,
        CGPoint(x: chartOrigin.x + chart.size.width / 2, y: chartOrigin.y + chart.size.height / 2),
        chart.size.width)
      NSGraphicsContext.restoreGraphicsState()
    }
    let page = first == 0 ? "1/2" : "2/2"
    tile(CGRect(x: 285, y: 13, width: 26, height: 20), 4, rgb(0x092542))
    caption(page, 289, 16, 12, .semibold, .white)
    let locked = selected > lastOpen
    let title = regionName(selected)
    let titleSize = 16.0
    let titleWidth = title.size(withAttributes: [.font: NSFont.boldSystemFont(ofSize: titleSize)])
      .width
    let sighting = j.sighting(in: selected)
    let compact = locked || sighting != nil
    let titleY = compact ? 209.0 : 216.0
    headline(title, CGRect(x: 18, y: titleY, width: 214, height: 21), titleSize, ink)
    if locked {
      let goal = Journey.regionKM[selected]
      let level = Journey.regionLevels[selected]
      let distance = Int(j.distanceKM)
      let levelText = tr("Lv. \(j.bestLevel) / \(level)", "레벨 \(j.bestLevel) / \(level)")
      caption(levelText, 18, 230, 11, .medium, j.bestLevel >= level ? teal : sub)
      let km = number(distance) + " / " + number(goal) + " km"
      let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
      let distanceText =
        km.size(withAttributes: [.font: font]).width <= 112 ? km : "✓ " + number(goal) + " km"
      caption(
        distanceText, 226, 230, 11, .medium,
        j.distanceKM >= Double(goal) ? teal : sub, true)
      meterBar(
        CGRect(x: 18, y: 247, width: 86, height: 2), Double(j.bestLevel) / Double(level), teal)
      meterBar(CGRect(x: 114, y: 247, width: 112, height: 2), j.distanceKM / Double(goal), teal)
    } else {
      let origin = regionName(j.activeRegion)
      let from = app.growing ? tr("From \(origin)", "\(origin)에서 출발") : tr("Growth off", "성장 꺼짐")
      if canTravel || !app.growing {
        let status =
          from.size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]).width
            + titleWidth < 200
          ? from : state(selected)
        caption(status, 29 + titleWidth, titleY + 4, 11, .medium, teal)
      }
    }
    if !locked, let sighting {
      caption(tr("Seen here", "여기서 발견") + "  ·  " + sighting, 18, 231, 11, .medium, teal)
    }
    let y = compact ? 266.0 : 257.0
    if let creature, let wildlife {
      drawIcon(wildlife, CGPoint(x: 32, y: y), 34)
      caption(creatureName(creature), 50, y - 7, 12, .medium, ink)
    } else {
      caption(regionStroke(selected), 18, y - 7, 12, .semibold, teal)
    }
    if let localFood { drawIcon(localFood, CGPoint(x: 134, y: y), 27) }
    caption(foodName, 150, y - 7, 12, .medium, ink)
  }
}

private class MapControl: NSButton {
  override var isFlipped: Bool { true }
  // Draw the same solid inks inside the popover as in a plain window.
  override var allowsVibrancy: Bool { false }
  override func resetCursorRects() {
    if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
  }
  override func draw(_ rect: NSRect) {
    guard let page = superview as? MapPage else { return }
    if let image {
      tile(bounds, 9, rgb(0x54789a))
      tile(bounds.insetBy(dx: 1, dy: 1), 8, rgb(isHighlighted ? 0x185266 : 0x092542))
      let tint = isEnabled ? NSColor.white : rgb(0x8ba0b4)
      let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .bold).applying(
        .init(hierarchicalColor: tint))
      if let arrow = image.withSymbolConfiguration(config) {
        drawIcon(arrow, CGPoint(x: bounds.midX, y: bounds.midY), arrow.size.width)
      }
    } else {
      let active = rgb(isHighlighted ? 0x4cdabe : 0x7df4db)
      tile(bounds, 10, isEnabled ? active : rgb(page.dark ? 0x29394d : 0xe2ebf1))
      headline(
        title, CGRect(x: 1, y: 9, width: bounds.width - 2, height: 19), 13,
        isEnabled ? rgb(0x113636) : page.ink, .center)
    }
  }
}

private final class MapStop: MapControl {
  var name = "", current = false, chosen = false, locked = false
  override func draw(_ rect: NSRect) {
    let deep = rgb(0x081e38)
    let fill = current ? rgb(0x74f1d4) : chosen || isHighlighted ? rgb(0xffdc86) : deep
    let emphasized = current || chosen || isHighlighted
    let text: NSColor = emphasized ? deep : .white
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    let width = ceil(name.size(withAttributes: [.font: font]).width)
    let mark = locked || current ? 13.0 : 0.0
    let badgeWidth = min(bounds.width, width + mark + 16)
    let badge = CGRect(
      x: floor((bounds.width - badgeWidth) / 2), y: 54, width: badgeWidth, height: 22)
    let left = floor(badge.midX - (width + mark) / 2)
    tile(badge, 10, emphasized ? deep : rgb(0x4e7899))
    tile(badge.insetBy(dx: 1, dy: 1), 9, fill)
    if locked {
      tile(CGRect(x: left + 1, y: 59, width: 6, height: 7), 3, text)
      tile(CGRect(x: left + 2.5, y: 60.5, width: 3, height: 4), 1, fill)
      tile(CGRect(x: left, y: 63, width: 8, height: 6), 1, text)
    } else if current {
      tile(CGRect(x: left, y: 61, width: 8, height: 8), 4, text)
    }
    caption(name, left + mark, 57, 12, .semibold, text)
  }
}

// Cache the chart until a new sea opens. Selection changes only redraw the labels.
private final class SeaAtlas {
  static let ports: [CGPoint] = [
    CGPoint(x: 26, y: 89), CGPoint(x: 69, y: 84), CGPoint(x: 112, y: 91), CGPoint(x: 155, y: 67),
    CGPoint(x: 112, y: 31), CGPoint(x: 69, y: 37), CGPoint(x: 26, y: 32),
  ]
  private typealias Color = UInt32
  private var pixels = [Color](repeating: 0, count: 180 * 131)
  private let foam: Color = 0xd2ffff, night: Color = 0x0c2348

  static func image(first: Int, openThrough: Int) -> NSImage? {
    let atlas = SeaAtlas()
    let count = min(ports.count, Journey.regions.count - first)
    atlas.ocean(first, count)
    atlas.course(openThrough - first, count)
    for (i, port) in ports.prefix(count).enumerated() {
      let x = Int(port.x)
      let y = Int(port.y)
      switch first + i {
      case 0: atlas.shallows(x, y)
      case 1: atlas.reef(x, y)
      case 2: atlas.wave(x, y)
      case 3: atlas.ice(x, y)
      case 4: atlas.midnight(x, y)
      case 5: atlas.vents(x, y)
      case 6: atlas.astral(x, y)
      default: atlas.depths(x, y, first + i)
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

  private func ocean(_ first: Int, _ count: Int) {
    for y in 0..<131 {
      for x in 0..<180 {
        let t = Double(y) + 4 * sin(Double(x) / 12) + 3 * sin(Double(x + y) / 8)
        let shade =
          t < 44 ? mix(0x071b38, 0x1a3e73, t / 44) : mix(0x1a3e73, 0x007c90, (t - 44) / 84)
        dot(x, y, first == 0 ? shade : mix(shade, 0x3c1e63, 0.36))
      }
    }
    // Nested, uneven contour bands give the islands a common coastline.
    let shelves: [Color] = [0x20d1bc, 0x17acb0, 0x247ec0, 0x50bfda, 0x333176, 0x535482, 0x704bab]
    for (i, p) in Self.ports.prefix(count).enumerated() {
      let x = Int(p.x)
      let y = Int(p.y) + 5
      for v in -15...15 {
        for u in -23...23 {
          let r =
            hypot(Double(u), Double(v) * 1.7) + 1.4 * sin(Double(u + 2 * v + i) * 0.45)
            + cos(Double(u - v) * 0.7)
          guard r < 22 else { continue }
          let alpha: Double = r < 12 ? 0.85 : r < 16 ? 0.60 : r < 19 ? 0.39 : 0.18
          let shelf = first == 0 ? shelves[i] : Journey.seas[first + i].water
          let c = mix(pixels[(y + v) * 180 + x + u], shelf, alpha)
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

  private func course(_ unlocked: Int, _ count: Int) {
    let bends = [(41, 64), (94, 73), (142, 91), (148, 33), (91, 46), (47, 21)]
    for i in 0..<(count - 1) {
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

  private func depths(_ x: Int, _ y: Int, _ region: Int) {
    let water = Journey.seas[region].water
    surf(x, y, mix(water, foam, 0.4))
    let glow = mix(water, foam, 0.75)
    switch region {
    case 7:  // Whale ribs along a sandbar.
      oval(x, y + 5, 15, 3, 0x445875)
      for i in 0..<5 {
        let a = x - 11 + 5 * i
        let h = 9 + min(i, 4 - i) * 3
        for j in 0...h {
          let u = a + j * j / 30
          bar(u, y + 5 - j, 3, 0xbfa38a)
          bar(u, y + 5 - j, 2, 0xffefca)
        }
      }
      bar(x - 13, y + 5, 25, 0xdcc7ab)
      spark(x + 9, y - 9, glow)
    case 8:  // Steep trench with a lit descending submersible.
      for j in 0..<12 {
        let w = 16 - j
        bar(x - w, y - 5 + j, 2 * w, j < 2 ? 0x4385ce : 0x121845)
        bar(x - w, y - 5 + j, 3, 0x36a4f8)
        bar(x + w - 3, y - 5 + j, 3, 0x2755a8)
      }
      line(x - 1, y - 13, x - 1, y - 3, glow)
      oval(x - 1, y - 3, 5, 3, 0xff993e)
      bar(x - 4, y - 5, 7, 0xffd850)
      oval(x + 1, y - 3, 2, 2, 0x0f578f)
      dot(x, y - 4, foam)
      spark(x + 6, y + 1, 0xffe57b)
    case 9:  // A broken colonnade.
      bar(x - 15, y + 6, 30, 0x50c4ac)
      for (dx, h) in [(-11, 14), (-4, 14), (4, 6), (11, 10)] {
        let top = y + 5 - h
        for j in top...(y + 5) {
          bar(x + dx - 1, j, 4, 0x428991)
          bar(x + dx - 1, j, 2, 0xa3e5db)
        }
        bar(x + dx - 2, top, 6, 0xffe39d)
        bar(x + dx - 2, y + 5, 6, 0x9fc7af)
      }
      bar(x - 14, y - 10, 14, 0xffefc2)
      spark(x + 4, y - 9, 0x8bf5cc)
    case 10:  // Bioluminescent jellyfish.
      for (dx, dy, r) in [(-8, 1, 5), (4, -5, 8), (13, 1, 3)] {
        for i in -1...1 {
          for j in 0..<r + 3 {
            let u = x + dx + 2 * i + Int((sin(Double(j + i)) * 1.3).rounded())
            dot(u, y + dy + j, i == 0 ? 0x82fff4 : 0xb4a2ff)
          }
        }
        oval(x + dx, y + dy, r, r / 2, 0xb672ff)
        oval(x + dx, y + dy - 1, r - 1, r / 3, 0x76ecf6)
        bar(x + dx - 2, y + dy - 2, 3, foam)
      }
      spark(x - 12, y - 7, glow)
    case 11:  // Opening volcanic caldera.
      for j in 0...13 {
        let w = 4 + j * 2 / 3
        bar(x - w, y - 8 + j, 2 * w, 0x582b49)
        bar(x - w, y - 8 + j, 2 + j / 3, 0xae4864)
        dot(x - j / 3, y - 8 + j, 0xff7f36)
        dot(x + j / 2, y - 8 + j, 0xffb74c)
      }
      oval(x, y - 8, 5, 2, 0xff7a3d)
      bar(x - 4, y - 9, 9, 0xffe386)
      for (dx, dy) in [(-5, -12), (2, -14), (8, -11), (-11, -6)] {
        spark(x + dx, y + dy, 0xffb039)
      }
    default:  // Twin flukes at sunset.
      oval(x, y, 11, 10, 0xff9b8e)
      oval(x, y + 2, 10, 8, 0xffd693)
      for sign in [-1, 1] {
        for j in 0...14 {
          let u = x + sign * j
          let v = y - 2 - j / 2
          let base = y + 5 - j * j / 15
          line(u, v, u, base, 0x183961)
          dot(u, v, 0x88ffff)
        }
      }
      bar(x - 4, y + 6, 9, 0x17385b)
      spark(x - 15, y - 2, foam)
      spark(x + 8, y - 12, 0xffeda5)
    }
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
