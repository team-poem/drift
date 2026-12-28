import AppKit

private final class ShopButton: NSButton {
  override var allowsVibrancy: Bool { false }
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    (superview as? ShopPage)?.drawButton(self)
  }
  override func resetCursorRects() {
    if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
  }
}

final class ShopPage: DeckPage {
  private let hats = ShopButton(), colors = ShopButton()
  private var items = ShopItem.hats
  private(set) var itemButtons = [NSButton]()
  let applyButton: NSButton = ShopButton()
  let snackButton: NSButton = ShopButton()
  let connect: NSButton = ShopButton()
  private var hovered: ShopItem?
  private var selected: ShopItem?
  private var preview: ShopItem? { hovered ?? selected }
  private var receipt: String?
  private var receiptID = 0
  private var lastLook: WhaleLook?, lastSkin = -1, lastKind = -1
  private var sprite: NSImage?

  required init?(coder: NSCoder) { nil }

  override init(_ app: SwiftWhale) {
    super.init(app)
    setFrameSize(CGSize(width: 344, height: 324))
    func add(_ b: NSButton, _ frame: CGRect, _ action: Selector) {
      b.isBordered = false
      b.target = self
      b.action = action
      b.frame = frame
      addSubview(b)
    }
    add(applyButton, CGRect(x: 224, y: 61, width: 102, height: 34), #selector(useItem(_:)))
    hats.title = tr("Hats", "모자")
    colors.title = tr("Colors", "색상")
    for (i, segment) in [hats, colors].enumerated() {
      segment.setAccessibilityRole(.radioButton)
      add(
        segment, CGRect(x: 20 + i * 152, y: 4, width: 152, height: 27),
        #selector(changeCategory(_:)))
    }
    for i in items.indices {
      let b = ShopButton()
      b.tag = i
      let rect = CGRect(x: 18 + 63.5 * Double(i), y: 126, width: 54, height: 72)
      add(b, rect, #selector(tryOn(_:)))
      itemButtons.append(b)
      addTrackingArea(
        NSTrackingArea(
          rect: rect, options: [.activeAlways, .mouseEnteredAndExited],
          owner: self, userInfo: ["item": i]))
    }
    add(snackButton, CGRect(x: 201, y: 222, width: 125, height: 34), #selector(useItem(_:)))
    add(connect, CGRect(x: 213, y: 274, width: 113, height: 34), #selector(connectTools))
    selectColors(false)
  }

  @objc private func changeCategory(_ sender: NSButton) {
    selectColors(sender === colors)
  }

  func selectColors(_ colors: Bool) {
    hats.state = colors ? .off : .on
    self.colors.state = colors ? .on : .off
    items = colors ? ShopItem.colors : ShopItem.hats
    hovered = nil
    selected = colors ? app.journey.dye : app.journey.hat
    receipt = nil
    update()
  }

  // Hovering is temporary. A click pins the preview, but never spends pearls.
  override func mouseEntered(with event: NSEvent) {
    guard let i = event.trackingArea?.userInfo?["item"] as? Int else { return }
    hovered = items[i]
    update()
  }
  override func mouseExited(with event: NSEvent) {
    guard let i = event.trackingArea?.userInfo?["item"] as? Int, hovered == items[i] else { return }
    hovered = nil
    update()
  }
  @objc private func tryOn(_ sender: NSButton) {
    selected = items[sender.tag]
    hovered = nil
    receipt = nil
    update()
  }
  @objc private func connectTools() {
    if !app.growing {
      app.enableGrowth(true)
      update()
    } else if let nav = superview as? DriftTabs {
      nav.open(.tokens)
    } else {
      app.showLog(4)
    }
  }

  @objc private func useItem(_ sender: NSButton) {
    guard app.growing, sender.isEnabled else { return }
    let item: ShopItem
    if sender === snackButton {
      item = .snack
    } else {
      guard sender === applyButton, let selected, selected == preview else { return }
      item = selected
    }
    let active = app.journey.equipped(item)
    guard app.shopUse(item) else {
      update()
      return
    }
    if item == .snack {
      confirm(tr("Snack eaten   +\(ShopItem.snackXP) XP", "간식을 먹었어요   +\(ShopItem.snackXP) XP"))
    } else {
      if active { selected = nil }
      hovered = nil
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
    if window?.isVisible == true {
      NSAccessibility.post(
        element: self, notification: .announcementRequested,
        userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
      guard let self, self.receiptID == id else { return }
      self.receipt = nil
      self.needsDisplay = true
    }
  }

  private func detail(_ item: ShopItem) -> String {
    if app.journey.equipped(item) { return tr("Equipped", item.isHat ? "착용 중" : "적용 중") }
    if app.journey.owns(item) { return tr("Owned", "보유 중") }
    return tr("\(item.price) pearls", "진주 \(item.price)개")
  }

  override func update() {
    let j = app.journey
    for (i, item) in items.enumerated() {
      let b = itemButtons[i]
      let name = local(item.title)
      b.setAccessibilityLabel(tr("Preview \(name), ", "\(name) 미리보기, ") + detail(item))
      b.setAccessibilityValue(item == selected)
      b.toolTip = name + " · " + detail(item)
    }
    applyButton.isHidden = preview == nil
    if let item = preview {
      let owned = j.owns(item)
      if j.equipped(item) {
        applyButton.title = tr("Remove", "해제")
      } else if owned {
        applyButton.title = item.isHat ? tr("Wear", "착용") : tr("Apply", "적용")
      } else {
        applyButton.title = item.isHat ? tr("Buy & wear", "구매 후 착용") : tr("Buy & apply", "구매 후 적용")
      }
      applyButton.isEnabled = app.growing && selected == item && (owned || j.pearls >= item.price)
      applyButton.setAccessibilityLabel(
        "\(applyButton.title), \(local(item.title)), \(detail(item))")
      applyButton.toolTip = tr("Your whole pod can use this item.", "무리 전체가 함께 쓸 수 있어요.")
    }
    let price = ShopItem.snack.price
    let short = price - j.pearls
    if j.snacksLeft == 0 {
      snackButton.title = tr("Back tomorrow", "내일 다시")
    } else if app.growing && short > 0 {
      snackButton.title = tr("Need \(short) more", "진주 \(short)개 부족")
    } else {
      snackButton.title = tr("Feed · \(price) pearls", "진주 \(price)개로 주기")
    }
    snackButton.isEnabled = j.whale.level < 100 && app.growing && short <= 0 && j.snacksLeft > 0
    snackButton.setAccessibilityLabel(
      "\(snackButton.title), \(local(ShopItem.snack.title)), \(snackInfo)")
    snackButton.toolTip = tr(
      "Your pod can share up to \(Journey.dailySnacks) snacks a day.",
      "하루에 무리 전체가 간식 \(Journey.dailySnacks)개까지 먹을 수 있어요.")
    connect.title =
      app.growing
      ? tr("Tokens  ›", "토큰 기록  ›")
      : j.hasStarted ? tr("Resume growth", "성장 재개") : tr("Start growing", "키우기 시작")
    let needed = UsagePulse.compact(j.tokensToPearl)
    let help = tr(
      "\(needed) more \(j.tokensToPearl == 1 ? "token" : "tokens") for your next pearl.",
      "다음 진주까지 토큰 \(needed)개 남았어요.")
    connect.toolTip =
      app.growing ? tr("Token activity", "토큰 기록") : help
    connect.setAccessibilityHelp(help)
    for case let b as ShopButton in subviews { b.needsDisplay = true }
    needsDisplay = true
  }

  private var snackInfo: String {
    let n = app.journey.snacksLeft
    return "+\(ShopItem.snackXP) XP  ·  " + tr("\(n) left today", "오늘 \(n)개 남음")
  }

  fileprivate func drawButton(_ b: NSButton) {
    let surface = rgb(dark ? 0x243449 : 0xe0eaf3)
    let rect = b.bounds
    if b === connect && app.growing {
      tile(rect, 9, teal.withAlphaComponent(0.14))
      headline(b.title, CGRect(x: 1, y: 9, width: rect.width - 2, height: 19), 12.5, teal, .center)
    } else if b === hats || b === colors {
      if b.state == .on { tile(rect, 7, surface) }
      headline(
        b.title, CGRect(x: 0, y: 6, width: rect.width, height: 18), 12,
        b.state == .on ? ink : sub, .center)
    } else if b === applyButton || b === snackButton || b === connect {
      let confirm = b === applyButton && b.isEnabled
      tile(rect, 10, confirm ? rgb(0x7df4db) : surface.withAlphaComponent(b.isEnabled ? 1 : 0.5))
      headline(
        b.title, CGRect(x: 2, y: 9, width: rect.width - 4, height: 19), 12.5,
        confirm ? rgb(0x113636) : b.isEnabled ? ink : sub, .center)
    } else {
      let item = items[b.tag]
      let chosen = item == selected
      if chosen { tile(rect, 10, teal) }
      let fill = item == preview || chosen ? rgb(dark ? 0x214844 : 0xcceee9) : surface
      tile(rect.insetBy(dx: 1, dy: 1), 9, fill)
      drawIcon(ShopArt.icon(item).image, CGPoint(x: rect.midX, y: 24), 34)
      let name =
        !app.journey.owns(item)
        ? "◉  " + String(item.price)
        : app.journey.equipped(item) ? tr("On", detail(item)) : detail(item)
      headline(
        name, CGRect(x: 1, y: 48, width: 52, height: 18), 11.5,
        app.journey.equipped(item) ? teal : ink, .center)
    }
    if b.isHighlighted && b.isEnabled { tile(rect, 10, ink.withAlphaComponent(0.1)) }
  }

  private var swimmer: NSImage {
    var look = app.growthLook
    look.hat = preview?.isHat == true ? preview : app.journey.hat
    look.dye = preview?.isColor == true ? preview : app.journey.dye
    if preview?.isHat == true { look.market?[Int(SeaHat)] = 0 }
    if preview?.isColor == true { look.market?[Int(SeaSkin)] = 0 }
    if let sprite, lastLook == look, lastKind == app.kind, lastSkin == app.skin { return sprite }
    let image = look.icon(skin: app.skin, kind: app.kind)
    lastLook = look
    lastKind = app.kind
    lastSkin = app.skin
    sprite = image
    return image
  }

  override func draw(_ dirtyRect: NSRect) {
    tile(bounds, 0, rgb(dark ? 0x15202f : 0xf5f9fc))
    let j = app.journey
    let image = swimmer
    tile(.init(x: 14, y: 35, width: 316, height: 79), 12, rgb(dark ? 0x203248 : 0xe4eff8))
    drawIcon(image, CGPoint(x: 70, y: 75), 108)
    if let item = preview {
      headline(local(item.title), CGRect(x: 126, y: 53, width: 97, height: 22), 14, ink)
      let short = item.price - j.pearls
      let status =
        !j.owns(item) && short > 0 && app.growing
        ? tr("Need \(short) more", "진주 \(short)개 부족") : detail(item)
      headline(
        status, CGRect(x: 126, y: 79, width: 97, height: 20), 11.5, j.equipped(item) ? teal : sub)
    } else {
      caption(tr("Current look", "현재 모습"), 135, 53, 16, .bold, ink)
      caption(
        hats.state == .on
          ? tr("Pick a hat to try it on.", "모자를 눌러 씌워 보세요.")
          : tr("Pick a color to preview it.", "색상을 눌러 미리 보세요."), 135, 79, 12, .medium, sub)
    }
    tile(CGRect(x: 18, y: 2, width: 308, height: 31), 9, rgb(dark ? 0x0e1926 : 0xeef2f6))
    tile(CGRect(x: 20, y: 210, width: 304, height: 0.7), 0, sub.withAlphaComponent(0.22))
    drawIcon(ShopArt.icon(.snack).image, CGPoint(x: 35, y: 238), 28)
    caption(local(ShopItem.snack.title), 60, 219, 14, .semibold, ink)
    caption(snackInfo, 60, 240, 12, .medium, sub)
    if !app.growing {
      caption(tr("Enable growth to shop.", "성장을 켜면 상점을 쓸 수 있어요."), 19, 282, 12, .medium, sub)
    } else if let receipt {
      headline(receipt, CGRect(x: 19, y: 282, width: 184, height: 19), 11.5, teal)
    } else {
      let rate = Journey.tokensPerPearl
      let earned = rate - j.tokensToPearl
      // Keep partial progress below 20K until a pearl is earned.
      let progress = earned >= 1000 ? earned / 100 * 100 : earned
      let amount = "\(UsagePulse.compact(progress)) / \(UsagePulse.compact(rate))"
      caption(
        tr("Next pearl  ·  \(amount)", "다음 진주  ·  \(amount)"),
        19, 274, 12, .medium, sub)
      meterBar(CGRect(x: 19, y: 295, width: 184, height: 4), Double(earned) / Double(rate), teal)
    }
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
