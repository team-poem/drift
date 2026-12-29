import AppKit

extension MenuSheet {
  // Small artwork is shared by all shop views, independently of the preview outfit.
  private static let productIcons: [Int32: NSImage] = {
    var result = [Int32: NSImage]()
    for id: Int32 in [0, 1, 2, 3, 8, 9, 10, 11, 12, 13, 26, 27] {
      var pixels = [UInt32](repeating: 0, count: 112 * 60)
      var slots = [Int64](repeating: 0, count: Int(SeaFields))
      slots[Int(SeaOwned)] = 1 << id
      slots[Int(seaProduct(id).slot)] = Int64(id + 1)
      seaPaint(&pixels, slots, 0, 0, 0, 1, 0, 0)
      let rect: CGRect
      switch Int(seaProduct(id).slot) {
      case SeaHat: rect = CGRect(x: 18, y: 30 - [13, 7, 9, 13][Int(id)], width: 24, height: 16)
      case SeaPet: rect = CGRect(x: 57, y: 46, width: 16, height: 11)
      default: rect = CGRect(x: 92, y: 21, width: 20, height: 20)
      }
      if let crop = bitmap(pixels)?.cropping(to: rect) {
        result[id] = NSImage(cgImage: crop, size: rect.size)
      }
    }
    return result
  }()
  func productIcon(_ id: Int32, at y: Double) {
    if let icon = Self.productIcons[id] {
      drawIcon(icon, .init(x: 21, y: y), 24)
      return
    }
    if id >= 28 {
      reefIcon(id - 20, 21, y, 22)
      return
    }
    let symbols: [Int32: String] = [
      4: "drop.fill", 5: "drop.fill", 6: "drop.fill", 7: "drop.fill", 14: "water.waves",
      15: "snowflake", 16: "fish.fill", 17: "water.waves", 18: "leaf.fill", 19: "bolt.fill",
      20: "heart.fill", 21: "star.fill", 22: "sparkles", 23: "bubbles.and.sparkles",
      24: "sailboat.fill", 25: "checkmark.seal",
    ]
    let colors = [0x279cdb, 0xa676ed, 0x5279d8, 0xe89b24]
    let tint = (4...7).contains(id) ? rgb(colors[Int(id) - 4]) : teal
    glyph(symbols[id] ?? "circle", 21, y, 15, tint, .semibold)
  }
  private var ko: Int32 { DriftLanguage.korean ? 1 : 0 }
  private func label(_ p: SeaProduct) -> String { String(cString: ko == 1 ? p.ko : p.en) }
  private func status(_ id: Int32, _ c: SeaContext) -> String {
    let a = seaAction(j.harbor, c, id)
    if a == SeaAway { return "\((j.harbor[Int(SeaReturn)]-c.now+59)/60)" + tr(" min left", "분 남음") }
    if a == SeaActive { return "\(j.harbor[Int(SeaBoost)]) / 5" }
    if a == SeaClosed { return c.day % 3 == 2 ? tr("Tomorrow", "내일 방문") : tr("In 2 days", "2일 후") }
    if a == SeaNeedGoal {
      return tr(
        "Play \(min(c.plays,2))/2 · Focus \(min(c.focus,1))/1",
        "놀이 \(min(c.plays,2))/2 · 집중 \(min(c.focus,1))/1")
    }
    if a == SeaBuy || a == SeaUse || a == SeaStart {
      return (seaSale(c.day, id) != 0 ? "−25%  " : "")
        + tr("\(seaPrice(c.day,id)) pearls", "진주 \(seaPrice(c.day,id))개")
    }
    return String(cString: seaVerb(a, ko))
  }
  func shopTabs() {
    let page = route == .shop ? -1 : Int(marketPage)
    let current = (1...4).contains(page) ? 1 : page == 6 ? 5 : page == 7 ? 0 : page
    let titles = [
      tr("Basics", "기본"), tr("Style", "꾸미기"), tr("Care", "성장"), tr("Gear", "장비"),
      tr("Today", "오늘") + (j.marketReady ? " •" : ""),
    ]
    let width = floor((self.width - 20) / Double(titles.count))
    for (i, p) in [-1, 1, 5, 8, 0].enumerated() {
      control(
        "cat\(p)", titles[i], 12 + width * Double(i), 53, width, 30, .shopTab, highlight: current == p
      ) { sheet in
        if current == p { return }
        if p == -1 {
          sheet.open(.shop)
          return
        }
        if sheet.route == .shop { sheet.open(.harbor) }
        (sheet.nav.page as? MenuSheet)?.chooseShelf(p == 0 && sheet.j.marketReady ? 7 : Int32(p))
      }
    }
  }
  func chooseShelf(_ page: Int32) {
    marketPage = page
    marketID = nil
    hoveredProduct = nil
    update()
  }
  func marketControls() {
    let c = j.marketContext
    shopTabs()
    pearlBalance()
    let shelves: [(Int32, String)]
    switch marketPage {
    case 1...4:
      shelves = [(1, tr("Hats", "특별 모자")), (2, tr("Patterns", "무늬")),
                 (3, tr("Trails", "물결")), (4, tr("Friends", "친구·계절"))]
    case 5...6:
      shelves = [(5, tr("Food & boosts", "먹이·부스트")), (6, tr("Care & moves", "돌봄·묘기"))]
    case 0, 7:
      shelves = [(0, tr("Deals", "할인")), (7, tr("Quests & trips", "목표와 파견") + (j.marketReady ? " •" : ""))]
    default: shelves = []
    }
    let width = 312.0 / Double(max(1, shelves.count))
    for (i, item) in shelves.enumerated() {
      let (page, name) = item
      control(
        "sub\(page)", name, 16 + width * Double(i), 88, width - 2, 27,
        marketPage == page ? .accent : .segment
      ) { $0.chooseShelf(page) }
    }
    let ids = (0..<4).map { seaItem(c.day, marketPage, Int32($0)) }
    if let marketID, !ids.contains(marketID) { self.marketID = nil }
    if let hoveredProduct, !ids.contains(hoveredProduct) { self.hoveredProduct = nil }
    for (i, n) in ids.enumerated() {
      let b = control(
        "item\(i)", label(seaProduct(n)) + (seaPolished(j.harbor, n) != 0 ? " ✦" : ""),
        14, 207 + 36 * Double(i), 316, 35, .product, detail: status(n, c),
        highlight: marketID == n
      ) { sheet in
        sheet.marketID = n
        sheet.hoveredProduct = nil
      }
      b.productID = n
      b.onHover = { [weak self] inside in
        guard let self else { return }
        let prior = self.hoveredProduct
        if inside {
          self.hoveredProduct = n
        } else if self.hoveredProduct == n {
          self.hoveredProduct = nil
        }
        guard self.hoveredProduct != prior else { return }
        self.update()
      }
    }
    guard let id = marketID, hoveredProduct == nil || hoveredProduct == id else { return }
    let a = seaAction(j.harbor, c, id)
    let cost = a == SeaBuy || a == SeaStart || a == SeaUse ? seaPrice(c.day, id) : 0
    func buy(_ sheet: MenuSheet, _ polish: Bool) {
      guard sheet.j.marketContext.day == c.day, sheet.marketID == id else { return }
      sheet.app.reward(source: tr("Market", "진주 시장")) { $0.order(id, upgrade: polish) }
      if id == 24 && sheet.j.harbor[Int(SeaReturn)] == 0 { sheet.marketID = 27 }
      sheet.app.lookState.market = sheet.j.harbor
      sheet.app.lookState.hat = sheet.j.hat
      sheet.app.lookState.dye = sheet.j.dye
      sheet.app.refreshJourney()
    }
    let available = app.growing && a <= SeaClaim && cost <= c.balance
    let title =
      cost > c.balance
      ? tr("Need \(Int64(cost)-c.balance) more", "진주 \(Int64(cost)-c.balance)개 부족")
      : String(cString: seaVerb(a, ko))
    let upgrade = seaOwned(j.harbor, id) != 0 && seaPolished(j.harbor, id) == 0
    control(
      "order", title, upgrade ? 173 : 14, 358, upgrade ? 157 : 316, 42,
      available ? .primary : .button, enabled: available
    ) { buy($0, false) }
    if upgrade {
      let price = seaUpgrade(id)
      let b = control(
        "shine", tr("Upgrade · \(price)", "강화 · 진주 \(price)개"), 14, 358, 153, 42, .button,
        enabled: app.growing && price <= c.balance
      ) { buy($0, true) }
      b.toolTip =
        id >= 28 ? String(cString: reefUpgrade(id, ko)) : tr("Add gold sparks", "금빛 반짝임 추가")
    }
  }
  func drawMarket() {
    if marketPage == 8 {
      line(String(cString: seaCategory(marketPage, ko)), 18, 102, 14, .bold, ink)
    }
    let id = hoveredProduct ?? marketID ?? seaItem(j.marketContext.day, marketPage, 0)
    tile(.init(x: 14, y: 121, width: 316, height: 79), 12, rgb(dark ? 0x203248 : 0xe4eff8))
    let p = seaProduct(id)
    var state = j.harbor
    if p.slot != 0 {
      state[Int(p.slot)] = Int64(id + 1)
      state[Int(SeaOwned)] |= 1 << id
    }
    var look = app.growthLook
    look.market = state
    if state[Int(SeaHat)] != 0 { look.hat = nil }
    if state[Int(SeaSkin)] != 0 { look.dye = nil }
    if id >= 28 {
      reefIcon(id - 20, 76, 161, 58)
    } else if (16...21).contains(id) || id == 24 || id == 25 {
      let icon =
        id == 24
        ? "sailboat.fill"
        : id == 25
          ? "checkmark.seal"
          : ["fish.fill", "water.waves", "leaf.fill", "bolt.fill", "heart.fill", "star.fill"][
            Int(id - 16)]
      tile(.init(x: 45, y: 132, width: 58, height: 58), 16, teal.withAlphaComponent(0.12))
      glyph(icon, 74, 161, 28, teal)
    } else {
      if let cached = previewCache, cached.0 == look, cached.1 == app.skin, cached.2 == app.kind,
        cached.3 == id
      {
        drawIcon(cached.4, CGPoint(x: 75, y: 160), 121)
      } else {
        let icon = look.icon(skin: app.skin, kind: app.kind, preview: id)
        previewCache = (look, app.skin, app.kind, id, icon)
        drawIcon(icon, CGPoint(x: 75, y: 160), 121)
      }
    }
    line(label(p), 142, 142, 16, .bold, ink, 0, 188)
    let description = String(cString: ko == 1 ? p.hint : p.info)
    if measure(description, 12) > 177 {
      let style = NSMutableParagraphStyle()
      style.lineBreakMode = .byWordWrapping
      description.draw(
        in: .init(x: 142, y: 159, width: 180, height: 34),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: sub,
          .paragraphStyle: style,
        ])
    } else {
      line(description, 142, 170, 12, .medium, sub, 0, 180)
    }
    if controls["order"] == nil {
      hint(tr("Hover to preview. Click to select.", "마우스를 올려 미리 보고 클릭해서 선택하세요."), 379)
    }
  }
}
