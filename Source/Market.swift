import AppKit

extension MenuSheet {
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
  func marketControls() {
    let c = j.marketContext
    link(tr("\(number(j.pearls)) pearls", "진주 \(number(j.pearls))개")) { $0.open(.tokens) }
    guard let id = marketID else {
      control("prev", "‹", 14, 54, 44, 32) { $0.marketPage = ($0.marketPage + 8) % 9 }
      control("next", "›", 286, 54, 44, 32) { $0.marketPage = ($0.marketPage + 1) % 9 }
      for i in Int32(0)..<4 {
        let n = seaItem(c.day, marketPage, i)
        let title = label(seaProduct(n)) + (seaPolished(j.harbor, n) != 0 ? " ✦" : "")
        row(
          "item\(i)", title, status(n, c), 111 + 44 * Double(i), 42,
          highlight: seaSale(c.day, n) != 0
        ) { $0.marketID = n }
      }
      for (i, p) in [0, 1, 5, 7, 8].enumerated() {
        control(
          "cat\(p)",
          [
            tr("Today", "오늘"), tr("Style", "꾸미기"), tr("Food", "먹이"),
            (j.marketReady ? "● " : "") + tr("Quests", "탐험"), tr("Gear", "장비"),
          ][i], 14 + 64 * Double(i), 282, 60, 35, marketPage == p ? .primary : .button
        ) { $0.marketPage = Int32(p) }
      }
      return
    }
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
    control("list", tr("‹  List", "‹  목록"), 14, 272, 92, 42) { $0.marketID = nil }
    let title =
      cost > c.balance
      ? tr("Need \(Int64(cost)-c.balance) more", "진주 \(Int64(cost)-c.balance)개 부족")
      : String(cString: seaVerb(a, ko))
    let available = app.growing && a <= SeaClaim && cost <= c.balance
    control(
      "order", title, 114, 272, 216, 42, available ? .primary : .button,
      enabled: available
    ) { buy($0, false) }
    if seaOwned(j.harbor, id) != 0 && seaPolished(j.harbor, id) == 0 {
      let price = seaUpgrade(id)
      control(
        "shine",
        id >= 28
          ? String(cString: reefUpgrade(id, ko)) + tr(" · \(price) pearls", " · 진주 \(price)개")
          : tr("Add gold sparks · \(price) pearls", "금빛 반짝임 강화 · 진주 \(price)개"), 14, 227, 316,
        34, enabled: app.growing && price <= c.balance
      ) { buy($0, true) }
    }
  }
  func drawMarket() {
    guard let id = marketID else {
      line(
        String(cString: seaCategory(marketPage, ko)) + "   \(marketPage+1)/9", 172, 70, 14, .bold,
        ink, 0.5, 218)
      divider(271)
      return
    }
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
      reefIcon(id - 20, 172, 95, 66)
    } else {
      drawIcon(look.icon(skin: app.skin, kind: app.kind, preview: id), CGPoint(x: 172, y: 95), 155)
    }
    line(label(p), 172, 151, 17, .bold, ink, 0.5)
    hint(String(cString: ko == 1 ? p.hint : p.info), 178)
    line(status(id, j.marketContext), 172, 205, 13, .semibold, teal, 0.5)
    if id >= 28 {
      if controls["shine"] == nil { hint(String(cString: reefUpgrade(id, ko)), 241) }
    } else if seaPolished(state, id) != 0 {
      hint(tr("✦ Gold sparks", "✦ 금빛 반짝임 강화 완료"), 241)
    }
  }
}
