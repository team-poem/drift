import AppKit

final class ShopPage: DeckPage {
  private let category = NSSegmentedControl(
    labels: [tr("Hats", "모자"), tr("Colors", "색상")], trackingMode: .selectOne, target: nil,
    action: nil)
  private var items = ShopItem.hats + [.snack]
  private(set) var itemButtons: [NSButton] = []
  let snackButton = NSButton(title: tr("Buy snack", "간식 주기"), target: nil, action: nil)
  private var connect: NSButton!
  private var hovered: ShopItem?
  private var selected: ShopItem?
  private var preview: ShopItem? { hovered ?? selected }
  private var receipt: String?
  private var receiptID = 0

  required init?(coder: NSCoder) { nil }

  override init(_ app: SwiftWhale) {
    super.init(app)
    category.frame = CGRect(x: 12, y: 127, width: 336, height: 28)
    category.segmentDistribution = .fillEqually
    category.selectedSegment = 0
    category.font = .systemFont(ofSize: 12, weight: .semibold)
    category.target = self
    category.action = #selector(changeCategory)
    category.setAccessibilityLabel(tr("Shop category", "상점 분류"))
    addSubview(category)
    for i in items.indices {
      let area = row(i)
      if items[i] == .snack {
        snackButton.tag = i
        snackButton.target = self
        snackButton.action = #selector(useItem(_:))
        snackButton.font = .systemFont(ofSize: 12, weight: .medium)
        snackButton.frame = CGRect(x: 222, y: area.midY - 16, width: 118, height: 33)
        addSubview(snackButton)
      } else {
        itemButtons.append(button("", #selector(useItem(_:)), 222, area.midY - 16, 118, i))
      }
      addTrackingArea(
        NSTrackingArea(
          rect: area, options: [.activeAlways, .mouseEnteredAndExited],
          owner: self, userInfo: ["item": i]))
    }
    connect = button("", #selector(connectTools), 223, 461, 122)
    update()
  }

  private func row(_ i: Int) -> CGRect {
    if items[i] == .snack { return CGRect(x: 18, y: 403, width: 324, height: 46) }
    return CGRect(x: 18, y: 166 + i * 44, width: 324, height: 44)
  }

  @objc private func changeCategory() {
    selectColors(category.selectedSegment == 1)
  }

  func selectColors(_ colors: Bool) {
    category.selectedSegment = colors ? 1 : 0
    items = (colors ? ShopItem.colors : ShopItem.hats) + [.snack]
    hovered = nil
    selected = nil
    update()
  }

  // Trying on a new hat keeps the current color, and vice versa. Only
  // the separate action button can spend pearls or change the swimmer.
  override func mouseEntered(with event: NSEvent) {
    guard let i = event.trackingArea?.userInfo?["item"] as? Int else { return }
    hovered = items[i]
    needsDisplay = true
  }

  override func mouseExited(with event: NSEvent) {
    guard let i = event.trackingArea?.userInfo?["item"] as? Int, hovered == items[i] else { return }
    hovered = nil
    needsDisplay = true
  }

  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    let choice = items.indices.first { row($0).contains(point) }.map { items[$0] }
    selected = choice == selected ? nil : choice
    hovered = nil
    needsDisplay = true
  }

  @objc private func connectTools() {
    if app.growing {
      app.showLog(4)
    } else {
      app.enableGrowth(true)
      update()
    }
  }

  @objc private func useItem(_ sender: NSButton) {
    guard app.growing, items.indices.contains(sender.tag) else { return }
    let item = items[sender.tag]
    let active = app.journey.equipped(item)
    guard app.shopUse(item) else {
      confirm(tr("Not enough pearls.", "진주가 부족해요."))
      return
    }
    selected = nil
    hovered = nil
    if item == .snack {
      confirm(tr("Snack eaten   +\(ShopItem.snackXP) XP", "간식을 먹었어요   +\(ShopItem.snackXP) XP"))
    } else {
      confirm(
        tr(
          item.title + (active ? " removed." : item.isHat ? " equipped." : " applied."),
          local(item.title) + (active ? " 해제" : item.isHat ? " 착용" : " 적용")))
    }
  }

  private func confirm(_ message: String) {
    receipt = message
    receiptID += 1
    let id = receiptID
    update()
    NSAccessibility.post(
      element: self, notification: .announcementRequested,
      userInfo: [
        .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
      ])
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
      guard let self, self.receiptID == id else { return }
      self.receipt = nil
      self.needsDisplay = true
    }
  }

  private func detail(_ item: ShopItem) -> String {
    let j = app.journey
    if j.equipped(item) { return tr("✓ Equipped", "✓ 착용 중") }
    if j.owns(item) { return tr("Owned", "보유 중") }
    let price = tr("\(item.price) pearls", "진주 \(item.price)개")
    if item == .snack {
      return price
        + "  ·  +\(ShopItem.snackXP) XP  ·  \(app.journey.snacksLeft)/\(Journey.dailySnacks)"
    }
    return price
  }

  override func update() {
    let j = app.journey
    for (i, item) in items.enumerated() {
      let b = item == .snack ? snackButton : itemButtons[i]
      let short = j.owns(item) ? 0 : max(0, item.price - j.pearls)
      if j.equipped(item) {
        b.title = tr("Remove", "해제")
      } else if j.owns(item) {
        b.title = item.isHat ? tr("Wear", "착용") : tr("Apply", "적용")
      } else if app.growing && short > 0 {
        b.title = tr("Need \(short) more", "진주 \(short)개 부족")
      } else {
        b.title =
          item.isHat
          ? tr("Buy & wear", "구매 후 착용")
          : item.isColor ? tr("Buy & apply", "구매 후 적용") : tr("Buy snack", "간식 주기")
      }
      let full = item == .snack && j.snacksLeft == 0
      if full { b.title = tr("Back tomorrow", "내일 다시") }
      b.isEnabled = app.growing && short == 0 && !full
      b.setAccessibilityLabel("\(b.title), \(local(item.title)), \(detail(item))")
      b.toolTip =
        !app.growing
        ? tr("Enable growth to use the shop.", "성장을 켜면 상점을 쓸 수 있어요.")
        : item == .snack
          ? tr(
            "Each snack earns \(ShopItem.snackXP) XP. Your pod can share up to 3 a day.",
            "간식을 먹으면 바로 \(ShopItem.snackXP) XP를 얻습니다. 하루에 무리 전체가 3개까지 먹을 수 있어요.")
          : tr("Hats and colors are shared across your pod.", "구매한 모자와 색상은 모든 고래가 함께 씁니다.")
    }
    connect.title =
      app.growing
      ? tr("AI tools…", "AI 도구…")
      : j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작")
    connect.setAccessibilityHelp(
      tr("\(number(j.pearls)) pearls. \(progressText)", "진주 \(number(j.pearls))개. \(progressText)"))
    needsDisplay = true
  }

  private var progressText: String {
    let count = app.journey.tokensToPearl
    return tr(
      "\(number(count)) \(count == 1 ? "token" : "tokens") to go", "토큰 \(number(count))개 남음")
  }

  override func draw(_ dirtyRect: NSRect) {
    tile(bounds, 0, bg)
    drawBalance()
    tile(CGRect(x: 12, y: 161, width: 336, height: 230), 14, card)
    tile(CGRect(x: 12, y: 399, width: 336, height: 54), 14, card)
    for (i, item) in items.enumerated() {
      let area = row(i)
      let y = area.midY
      if i > 0 && item != .snack {
        tile(CGRect(x: 68, y: area.minY, width: 264, height: 0.5), 0, sub.withAlphaComponent(0.22))
      }
      if item == preview {
        tile(area.insetBy(dx: 0, dy: 2), 10, teal.withAlphaComponent(dark ? 0.15 : 0.08))
      }
      let art = ShopArt.icon(item)
      tile(
        CGRect(x: 24, y: y - 17, width: 34, height: 34), 9,
        art.tint.withAlphaComponent(dark ? 0.22 : 0.13))
      drawIcon(art.image, CGPoint(x: 41, y: y), 28)
      caption(local(item.title), 69, y - 16, 13, .semibold, ink)
      caption(detail(item), 69, y + 1, 11, .medium, app.journey.equipped(item) ? teal : sub)
    }
    let hint: String
    if !app.growing {
      hint = tr("Enable growth to use the shop.", "성장을 켜면 상점을 쓸 수 있어요.")
    } else if preview == .snack && app.journey.snacksLeft == 0 {
      hint = tr("Daily limit reached.", "오늘 간식을 모두 먹었어요.")
    } else if let receipt {
      hint = receipt
    } else if let item = preview, !app.journey.owns(item), item.price > app.journey.pearls {
      let short = item.price - app.journey.pearls
      hint = tr(
        "You need \(short) more \(short == 1 ? "pearl" : "pearls").", "진주 \(short)개가 더 필요해요.")
    } else if app.sources.isEmpty {
      hint = tr("Connect an AI tool to earn pearls.", "AI 도구를 연결해 진주를 모으세요.")
    } else if preview == .snack {
      hint = tr(
        "+\(ShopItem.snackXP) XP per snack · Up to 3 a day", "간식 1개당 \(ShopItem.snackXP) XP · 하루 3개"
      )
    } else if preview != nil {
      hint = tr("Your whole pod can use this item.", "무리 전체가 함께 쓸 수 있어요.")
    } else {
      hint = tr("Hover to preview hats and colors.", "포인터를 올려 미리 입혀보세요.")
    }
    caption(hint, 18, 470, 11, .medium, receipt == nil ? sub : teal)
  }

  private func drawBalance() {
    let j = app.journey
    let mint = rgb(0x89f3dc)
    sky(
      CGRect(x: 0, y: 0, width: 360, height: 120), route: app.lookState.route,
      region: app.growing ? app.habitat : nil)
    caption(tr("PEARLS", "보유 진주"), 19, 9, 11, .bold, mint)
    let full = number(j.pearls)
    let balance = full.count > 12 ? j.pearls.formatted(.number.notation(.compactName)) : full
    let size = balance.count <= 7 ? 28.0 : balance.count <= 10 ? 20.0 : 15.0
    drawIcon(ShopArt.pearl, CGPoint(x: 33, y: 41), 28)
    headline(
      balance, CGRect(x: 55, y: 40 - size * 0.62, width: 129, height: 36),
      size, .white)
    caption(
      tr(
        "1 pearl per \(number(Journey.tokensPerPearl)) new tokens",
        "새 토큰 \(number(Journey.tokensPerPearl))개마다 진주 1개"), 19, 64, 11, .medium, .white)

    let hat = preview?.isHat == true ? preview : j.hat
    let dye = preview?.isColor == true ? preview : j.dye
    let image = app.shopPreview(hat: hat, dye: dye)
    drawIcon(image, CGPoint(x: 263, y: 36), 130)
    let label: String
    if preview == .snack {
      label = tr("Snack   +\(ShopItem.snackXP) XP", "간식   +\(ShopItem.snackXP) XP")
    } else if let item = preview, !j.equipped(item) {
      label = tr("Preview  ·  ", "미리보기  ·  ") + local(item.title)
    } else {
      label = app.growing ? tr("Current look", "현재 모습") : tr("Shop preview", "미리보기")
    }
    headline(label, CGRect(x: 179, y: 68, width: 168, height: 16), 11, .white, .center)

    meterBar(
      CGRect(x: 20, y: 87, width: 320, height: 6),
      1 - Double(j.tokensToPearl) / Double(Journey.tokensPerPearl), mint)
    caption(tr("Next pearl", "다음 진주"), 19, 98, 11, .semibold, .white)
    caption(progressText, 341, 98, 11, .semibold, .white, true)
  }
}

// Small pixel illustrations use the same hard edges as the swimmer. Render
// each one lazily and reuse it across redraws and popover openings.
private struct ShopArt {
  let image: NSImage
  let tint: NSColor

  private init(_ palette: [Int], _ rows: [String]) {
    tint = rgb(palette[2])
    let colors = palette.map(rgb)
    image = NSImage(size: NSSize(width: 14, height: 14), flipped: true) { _ in
      let top = (14 - rows.count) / 2
      for (y, row) in rows.enumerated() {
        for (x, digit) in row.utf8.enumerated() where digit != 46 {
          colors[Int(digit - 49)].setFill()
          NSRect(x: x, y: y + top, width: 1, height: 1).fill()
        }
      }
      return true
    }
  }

  static func icon(_ item: ShopItem) -> ShopArt {
    switch item {
    case .santa: return santa
    case .sailor: return cap
    case .beanie: return beanie
    case .crown: return crown
    case .straw: return straw
    case .lagoon: return lagoon
    case .sunset: return sunset
    case .aurora: return aurora
    case .honey: return honey
    case .midnight: return midnight
    case .snack: return fish
    }
  }

  static let pearl = ShopArt(
    [0x82a2d6, 0xbbc0f7, 0xbce9fd, 0xf8e9f4, 0xffffff],
    [
      ".....1111.....", "...11444411...", "..1445555441..", ".145555544441.", ".145554444441.",
      "14555444444431", "14554444444431", "14444444444331", "13444444443321", ".134444443321.",
      ".133333333221.", "..1233333221..", "...11222211...", ".....1111.....",
    ]
  ).image
  private static let santa = ShopArt(
    [0x77213b, 0xae1b32, 0xf23636, 0xff7c5c, 0xfffffb, 0xc2def0],
    [
      "......1111....", ".....144331...", "....14333321..", "...1433332221.",
      "..14333321111.", "..13333321.551", ".143333321.561", ".1333333221661",
      ".132222222111.", "115555555551..", "1555555555561.", "1666666666661.",
      ".11111111111..",
    ])
  private static let cap = ShopArt(
    [0x143456, 0x205993, 0x64a2d2, 0xc3e8ff, 0xffffff, 0xffc553],
    [
      "....111111....", "..1155555511..", ".155555555551.", ".155555555541.", ".145556655541.",
      "..1444664441..", "..1222222221..", "..1333333331..", "..1111111111..", ".1222221......",
      "..11111.......",
    ])
  private static let beanie = ShopArt(
    [0x6d243d, 0xa33850, 0xf35f66, 0xff8980, 0xffcdc0],
    [
      ".....1111.....", ".....1551.....", ".....1411.....", "....113311....", "...14443421...",
      "..1443433321..", "..1443433321..", "..1433433321..", ".111111111111.", ".144444444421.",
      ".143333355321.", ".133333355221.", ".111111111111.",
    ])
  private static let crown = ShopArt(
    [0x854311, 0xd78818, 0xffca36, 0xfff595, 0xf34569, 0x28c5da],
    [
      "......11......", ".....1441.....", ".11..1331..11.", "14311333311331",
      "14333344333321", ".133345543321.", ".132335533321.", ".136333333621.",
      ".122222222221.", ".144443333321.", "..1111111111..",
    ])
  private static let straw = ShopArt(
    [0x84431c, 0xc68535, 0xf5b64e, 0xffdf85, 0xe64037, 0xb51f26],
    [
      ".....1111.....", "...11444411...", "..1443433431..", "..1434343321..",
      "..1555555561..", "..1666666661..", ".144444443331.", "14343434343221",
      "12222222222221", ".111111111111.",
    ])
  private static let drop = [
    "......11......", ".....1331.....", ".....1341.....", "....133341....", "...13333441...",
    "..1334444441..", ".134455555521.", ".144555544421.", ".155544444221.", ".145444422221.",
    "..1444222221..", "...12222221...", "....111111....",
  ]
  private static let lagoon = ShopArt([0x0e4457, 0x197589, 0x26cbbb, 0x56e2d1, 0xd5fff7], drop)
  private static let sunset = ShopArt([0x6a325c, 0xbf476c, 0xf78754, 0xffbd67, 0xffede1], drop)
  private static let aurora = ShopArt([0x402369, 0x6c44b6, 0x9e66ee, 0x49d6cf, 0xc5fff2], drop)
  private static let honey = ShopArt([0x884304, 0xce7813, 0xf4a416, 0xffcf3f, 0xfff2a2], drop)
  private static let midnight = ShopArt(
    [0x101a3c, 0x202957, 0x3753a6, 0x759aff, 0xd9efff],
    [
      "......11......", ".....1331.....", ".....1341.....", "....133341....", "...13222231...",
      "..1342222231..", ".132222252231.", ".132222454221.", ".132224555421.", ".132222454221.",
      "..1232225221..", "...12222221...", "....111111....",
    ])
  private static let fish = ShopArt(
    [0x70402a, 0xdf7431, 0xffac3d, 0xffd679, 0xfff1c4],
    [
      ".....111......", "...1133311..11", "..144444441131", ".1444414442131", "14515414433331",
      "14455414433331", ".1555545522131", "..155552221131", "...1111111..11",
    ])
}
