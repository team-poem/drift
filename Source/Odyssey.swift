import AppKit
import UniformTypeIdentifiers

let waters = [0x196f88, 0x293984, 0x317eaf, 0xb55969, 0x554293, 0x436079]

func discoveryRequirement(_ i: Int) -> String {
  i == 0 ? "1 km" : "Lv. \(Journey.regionLevels[i])  ·  \(number(Journey.regionKM[i])) km"
}
func number(_ value: Int) -> String { value.formatted(.number) }
// Menu backgrounds follow the selected habitat. The evolution preview keeps its own palette.
let habitatColors = Journey.seas.map { Int($0.water) }
func sky(_ rect: CGRect, route: Int, seed: UInt32 = 0, region: Int? = nil) {
  NSGraphicsContext.saveGraphicsState()
  NSBezierPath(rect: rect).addClip()
  let horizon = region.map { habitatColors[$0] } ?? waters[route]
  NSGradient(starting: rgb(0x0a203e), ending: rgb(horizon))?.draw(in: rect, angle: 330)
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
    if region == 6 || region == 4 {
      rgb(region == 6 ? 0xffe9a3 : 0x6dffef).withAlphaComponent(0.46).setFill()
      CGRect(x: x, y: y - r, width: 1, height: 2 * r + 1).fill()
      CGRect(x: x - r, y: y, width: 2 * r + 1, height: 1).fill()
    } else {
      NSColor.white.withAlphaComponent(0.32).setStroke()
      NSBezierPath(ovalIn: CGRect(x: x, y: y, width: r, height: r)).stroke()
    }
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
// The bright tip marks the part of this level earned by the latest award.
func levelMeter(_ rect: CGRect, _ whale: WhaleProfile, _ gain: XPNotice?) {
  let aqua = rgb(0x72f0d4)
  let value = Double(whale.levelXP) / Double(whale.nextXP)
  meterBar(rect, value, gain == nil ? aqua : aqua.withAlphaComponent(0.55))
  guard let gain, whale.level < 100 && whale.levelXP > 0 else { return }
  let earned = min(whale.levelXP, gain.amount)
  let width = max(rect.height, rect.width * Double(earned) / Double(whale.nextXP))
  let end = rect.minX + max(rect.height, rect.width * value)
  tile(
    CGRect(x: end - width, y: rect.minY, width: width, height: rect.height),
    rect.height / 2, gain.bonus ? rgb(0xffd168) : .white)
}
// A name can contain 24 graphemes. Keep short names large and give long
// names a second line before reducing the type further.
func swimmerNameLayout(_ name: String, in box: CGSize, size: CGFloat) -> ([String], NSFont) {
  let whole = [name]
  let middle = name.index(name.startIndex, offsetBy: name.count / 2)
  let halves = [String(name[..<middle]), String(name[middle...])]
  var size = size
  while size >= 8 {
    let font = NSFont.systemFont(ofSize: size, weight: .bold)
    func fits(_ lines: [String]) -> Bool {
      let sizes = lines.map { $0.size(withAttributes: [.font: font]) }
      return sizes.allSatisfy { ceil($0.width) <= box.width }
        && sizes.reduce(0) { $0 + ceil($1.height) } <= box.height
    }
    if fits(whole) { return (whole, font) }
    if size <= 14 && fits(halves) { return (halves, font) }
    size -= 1
  }
  return (halves, NSFont.systemFont(ofSize: 8, weight: .bold))
}

func drawSwimmerName(
  _ name: String, _ rect: CGRect, _ size: CGFloat, _ color: NSColor, centered: Bool = false
) {
  let (lines, font) = swimmerNameLayout(name, in: rect.size, size: size)
  let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
  let heights = lines.map { ceil($0.size(withAttributes: attrs).height) }
  var y = floor(rect.midY - heights.reduce(0, +) / 2)
  for (line, height) in zip(lines, heights) {
    let x = centered ? rect.midX - line.size(withAttributes: attrs).width / 2 : rect.minX
    line.draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
    y += height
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
      primary.title =
        app.journey.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작")
      secondary.title = tr("Preview stages", "성장 미리보기")
    } else if history {
      primary.title = tr("Field guide", "생물 도감")
      secondary.title = tr("Manage pod", "무리 관리")
    } else {
      primary.title = app.journey.whale.pending ? tr("Evolve…", "진화…") : tr("My whale", "내 고래")
      secondary.title = tr("Connect AI…", "AI 도구 연결…")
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
    sky(
      CGRect(x: 0, y: 0, width: 360, height: 163), route: state.route, seed: w.seed,
      region: app.growing ? app.habitat : nil)
    caption(
      app.growing
        ? "LV. \(w.level)   /   " + stageName(w.stage, w.species).uppercased() : tr("WHALE ODYSSEY", "고래의 여정"),
      20, 19,
      11, .bold, rgb(0x8df2df))
    drawSwimmerName(
      app.growing || paused ? w.name : tr("Meet your calf", "아기 고래와 첫 만남"),
      CGRect(x: 19, y: 38, width: 188, height: 37), 24,
      .white)
    caption(
      app.growing
        ? speciesName(w.species) + " · " + tr("\(seaName(w.route)) theme", "\(seaName(w.route)) 테마")
        : paused ? tr("Growth paused", "성장 일시 정지") : tr("Grow at your own pace", "내 속도에 맞춰 키워보세요"),
      20, 77, 12, .medium, rgb(0xd6ebff))
    drawIcon(
      state.icon(skin: app.skin, kind: w.species), CGPoint(x: 272, y: 62),
      min(152, state.width * 1.28))
    let gain = app.rewards.visible(at: now())
    levelMeter(CGRect(x: 20, y: 109, width: 320, height: 9), w, gain)
    caption(
      w.level == 100 ? tr("Max level", "최고 레벨") : "\(number(w.levelXP)) / \(number(w.nextXP)) XP",
      20, 124, 11,
      .semibold, .white)
    let recent = gain.map { "\(local($0.source))   +\($0.amount) XP" }
    caption(
      recent
        ?? (w.pending
          ? tr("Ready to evolve", "진화 준비 완료")
          : "+" + number(j.dailyXP) + tr(" XP today", " XP (오늘)")),
      340, 124, 11, .semibold, gain?.bonus == true ? rgb(0xffd168) : .white, true)
    tile(CGRect(x: 12, y: 153, width: 336, height: 286), 14, card)
    if !app.growing {
      caption(tr("A lifetime of swims", "함께 떠나는 바다 여행"), 27, 172, 16, .bold, ink)
      for (i, row) in [
        (
          "01", tr("Name your whale", "이름 지어주기"),
          tr("Start small and grow through six stages.", "아기 고래부터 여섯 단계로 자라요.")
        ),
        (
          "02", tr("Earn XP", "경험치 모으기"),
          tr("Play, finish a focus timer or connect AI.", "놀이, 집중 타이머, AI 도구로 XP를 얻어요.")
        ),
        (
          "03", tr("Pick a theme", "외형 테마 정하기"),
          tr("Choose your markings at level 20.", "레벨 20에서 외형을 바꿀 바다 테마를 골라요.")
        ),
      ].enumerated() {
        let y = 209 + Double(i) * 64
        caption(row.0, 28, y, 12, .bold, accent)
        caption(row.1, 60, y, 13, .semibold, ink)
        caption(row.2, 60, y + 20, 12, .regular, sub)
      }
      let trackingHint: String
      if app.monitorWhilePaused {
        trackingHint = tr("AI tracking is on without growth.", "성장을 꺼도 AI 사용량은 집계해요.")
      } else if paused {
        trackingHint = tr("Resume to reconnect your selected tools.", "성장을 재개하면 선택한 도구를 다시 연결해요.")
      } else {
        trackingHint = tr("AI connections are off by default.", "처음에는 AI 도구가 연결되어 있지 않아요.")
      }
      caption(trackingHint, 27, 404, 12, .medium, accent)
    } else if !history {
      caption(tr("Level \(w.level)", "레벨 \(w.level)"), 27, 169, 19, .bold, ink)
      caption(
        w.level == 100
          ? tr("Max level", "최고 레벨")
          : tr(
            "\(w.nextXP - w.levelXP) XP to level \(w.level+1)",
            "레벨 \(w.level+1)까지 \(w.nextXP - w.levelXP) XP"), 333, 174,
        12, .semibold, accent, true)
      caption(
        w.pending
          ? tr("Ready for ", "다음 진화   ·   ") + stageName(w.nextStage, w.species)
          : w.stage == 5
            ? tr("All stages unlocked", "모든 성장 단계 달성")
            : tr(
              "Next stage   ·   \(stageName(w.nextStage, w.species)) at level \(Journey.milestones[w.nextStage])",
              "다음 진화   ·   레벨 \(Journey.milestones[w.nextStage]) \(stageName(w.nextStage, w.species))"),
        27, 200, 12, .medium, sub)
      let next = app.moveList.first { $0.level > w.level }
      caption(
        next.map {
          tr(
            "Next move   ·   \($0.name) at level \($0.level)",
            "다음 동작   ·   레벨 \($0.level) \(local($0.name))")
        }
          ?? tr("All eight moves unlocked", "여덟 가지 동작을 모두 배웠어요"), 27, 220, 12, .medium, sub)
      tile(CGRect(x: 27, y: 249, width: 305, height: 1), 0, sub.withAlphaComponent(0.2))
      caption(tr("Today", "오늘"), 27, 262, 15, .semibold, ink)
      caption("+\(number(j.dailyXP)) XP", 333, 263, 13, .semibold, accent, true)
      var breakdown = [
        (
          tr("AI tools", "AI 도구"),
          tr(
            "\(UsagePulse.compact(j.newToday)) tokens   ·   +\(j.tokenXPToday) XP",
            "토큰 \(UsagePulse.compact(j.newToday))개   ·   +\(j.tokenXPToday) XP")
        ),
        (
          tr("Auto catches", "자동 먹이"),
          tr(
            "\(j.catchesToday) today   ·   +\(j.catchXPToday) XP",
            "오늘 \(j.catchesToday)회   ·   +\(j.catchXPToday) XP")
        ),
        (tr("Play", "놀이"), "\(j.playsToday) / 3   ·   +\(j.playXP) XP"),
        (tr("Focus sessions", "집중 타이머"), "\(j.focusToday) / 3   ·   +\(j.focusXP) XP"),
        (
          tr("Fish Hunt", "먹이 사냥"),
          j.huntWon
            ? tr("Complete   ·   +15 XP", "완료   ·   +15 XP")
            : tr("Catch 5 for +15 XP", "5개 잡으면 +15 XP")
        ),
      ]
      if j.shopXP > 0 {
        breakdown.append((tr("Shop & quests", "상점과 탐험"), "+\(number(j.shopXP)) XP"))
      }
      for (i, row) in breakdown.enumerated() {
        let y = 285 + Double(i) * (breakdown.count > 5 ? 17 : 20)
        caption(row.0, 27, y, 12, .medium, sub)
        caption(row.1, 332, y, 12, .semibold, ink, true)
      }
      tile(CGRect(x: 27, y: 390, width: 305, height: 1), 0, sub.withAlphaComponent(0.2))
      caption(tr("Bond   \(w.bond)%", "친밀도   \(w.bond)%"), 27, 405, 12, .semibold, accent)
      caption(j.daysTogether, 332, 405, 12, .medium, sub, true)
    } else {
      caption(regionName(j.activeRegion), 27, 169, 16, .bold, ink)
      caption(
        String(format: "%.1f km", Double(j.totalTokens) / 1000), 332, 171, 13, .semibold, accent,
        true)
      for i in Journey.discoveryOrder.indices {
        let y = 207.0 + Double(i) * 26
        let discovered = j.discoveries.contains(Journey.discoveryOrder[i])
        tile(
          CGRect(x: 28, y: y + 4, width: 8, height: 8), 4,
          discovered ? accent : sub.withAlphaComponent(0.32))
        caption(regionName(i), 46, y, 12, .medium, discovered ? ink : sub)
        caption(
          discovered ? tr("Found", "발견") : discoveryRequirement(i), 331, y, 12,
          .medium, discovered ? accent : sub, true)
      }
      caption(
        tr("\(j.discoveries.count)/7 discoveries", "생물 \(j.discoveries.count)/7종 발견"), 27, 403, 12,
        .semibold, accent)
      caption(
        tr(
          j.achievements.count == 1 ? "1 achievement" : "\(j.achievements.count) achievements",
          "업적 \(j.achievements.count)개"), 332, 403, 12, .medium, sub, true)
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
    let friends = j.equippedCompanions
    let partner = app.partner
    let paired = j.pod.indices.contains(partner)
    let y = friends.isEmpty ? 151.0 : 124.0
    let width = min(paired ? 250 : 310, appearance.width * 2.3)
    drawIcon(
      appearance.icon(skin: app.skin, kind: w.species), CGPoint(x: paired ? 164 : 240, y: y), width)
    if paired {
      let other = j.pod[partner]
      let look = WhaleLook(other, mode: 0, accent: 0)
      drawIcon(
        look.icon(skin: app.skin, kind: other.species), CGPoint(x: 363, y: y - 5),
        min(144, look.width * 1.55))
    }
    for (i, id) in friends.enumerated() {
      let offset = Double(i) - Double(friends.count - 1) * 0.5
      drawIcon(buddyIcon(id), CGPoint(x: 240 + 54 * offset, y: 207 + 4 * sin(1.4 * offset)), 44)
    }
    drawSwimmerName(w.name, CGRect(x: 24, y: 232, width: 432, height: 48), 34, .white, centered: true)
    headline(
      "Lv. \(w.level)  ·  \(stageName(w.stage, w.species))  ·  \(seaName(w.route)) \(speciesName(w.species))",
      CGRect(x: 10, y: 280, width: 460, height: 32), 16, rgb(0x87f2df), .center)
    tile(CGRect(x: 28, y: 332, width: 424, height: 1), 0, NSColor.white.withAlphaComponent(0.32))
    headline(
      totals
        ? j.daysTogether + String(format: "     ·     %.1f km", w.km)
        : tr(
          "\(j.daysTogether)     ·     Bond \(w.bond)%",
          "\(j.daysTogether)     ·     친밀도 \(w.bond)%"),
      CGRect(x: 24, y: 354, width: 432, height: 34), 19, .white, .center)
    if totals {
      headline(
        UsagePulse.compact(w.totalTokens) + tr(" tokens", " 토큰"), CGRect(x: 20, y: 391, width: 440, height: 25),
        15,
        .white, .center)
    }
    if tools {
      let mix = j.mix
      let total = max(1, mix.values.reduce(0, +))
      let list = AIUsage.allProviders.compactMap { key -> String? in
        guard let n = mix[key], n > 0 else { return nil }
        return local(key) + " " + String(Int(round(100 * Double(n) / Double(total)))) + "%"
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
