import AppKit

enum MenuPage: CaseIterable {
  case home, whale, growth, tokens, play, shop, map
  case settings, motion, bar, sources, languages, general, about, edit, focus, system, pod, guide
  case harbor, diagnostics, activity, techniques, milestones, journal, moreGames, advanced

  var title: String {
    switch self {
    case .home: return tr("Overview", "요약")
    case .whale: return tr("My whale", "내 고래")
    case .growth: return tr("Growth", "성장 기록")
    case .tokens: return tr("AI usage", "AI 사용량")
    case .play: return tr("Play", "놀이")
    case .moreGames: return tr("More games", "놀이 더 보기")
    case .harbor: return tr("Shop", "상점")
    case .shop: return tr("Shop", "상점")
    case .map: return tr("Map", "지도")
    case .settings: return tr("Settings", "설정")
    case .motion: return tr("Swimming", "유영과 동작")
    case .advanced: return tr("Advanced", "고급")
    case .bar: return tr("Menu bar", "메뉴 막대")
    case .sources: return tr("AI tools", "AI 도구 연결")
    case .languages: return tr("Language", "언어")
    case .general: return tr("General", "일반")
    case .about: return tr("About Drift", "Drift 소개")
    case .edit: return tr("Edit whale", "고래 편집")
    case .focus: return tr("Focus", "집중")
    case .system: return tr("System", "시스템 정보")
    case .pod: return tr("Pod", "무리 관리")
    case .guide: return tr("Field guide", "도감")
    case .diagnostics: return tr("System details", "시스템 상세")
    case .activity: return tr("Token activity", "토큰 기록")
    case .techniques: return tr("Play details", "놀이 기록")
    case .milestones: return tr("XP details", "경험치 상세")
    case .journal: return tr("Journey", "여정")
    }
  }
}

// Keep the route when the user changes language. Only the visible page owns views.
final class DriftTabs: NSView {
  unowned let app: SwiftWhale
  private(set) var path: [MenuPage] = [.home]
  var current: MenuPage { path.last ?? .home }
  var previous: MenuPage { path.dropLast().last ?? .home }
  private(set) var page: NSView?
  private var header: MenuSheet?
  var period = 0, minutes = 25
  var showLimits = false
  var limitPage = 0
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { nil }
  init(_ app: SwiftWhale) {
    self.app = app
    minutes = app.focusMinutes
    super.init(frame: CGRect(x: 0, y: 0, width: 344, height: 332))
    reload()
  }
  func open(_ target: MenuPage) {
    if (target == .harbor && current == .shop) || (target == .shop && current == .harbor) {
      path.removeLast()
    }
    if let index = path.firstIndex(of: target) {
      path.removeSubrange((index + 1)...)
    } else {
      path.append(target)
    }
    reload()
  }
  func back() {
    guard path.count > 1 else { return }
    path.removeLast()
    reload()
  }
  func select(_ i: Int) {
    let pages: [MenuPage] = [.home, .whale, .growth, .tokens, .play, .shop, .map]
    guard pages.indices.contains(i) else { return }
    path = [.home]
    if i == 5 || i == 2 { path.append(.whale) }
    open(pages[i])
  }
  func reload() {
    page?.removeFromSuperview()
    header?.removeFromSuperview()
    header = nil
    let content: NSView
    switch current {
    case .shop: content = ShopPage(app)
    case .map: content = MapPage(app)
    case .activity:
      let view = TokenPage(app)
      view.period.selectedSegment = period
      content = view
    case .diagnostics: content = Dashboard(app)
    case .techniques: content = PlayPage(app)
    case .milestones, .journal: content = WhalePage(app, history: current == .journal)
    default: content = MenuSheet(self)
    }
    if !(content is MenuSheet) {
      header = MenuSheet(self, headerWidth: content.frame.width)
      addSubview(header!)
      content.setFrameOrigin(.init(x: 0, y: header!.frame.height))
    }
    addSubview(content)
    page = content
    resizeToFit()
  }
  private func resizeToFit() {
    guard let page else { return }
    let size = CGSize(width: page.frame.width, height: page.frame.maxY)
    // A visible popover reads its size from the view. Resizing the view first
    // can make the window skip its resize and clip the top of the next page.
    if let p = app.popover, p.contentViewController?.view === self, p.contentSize != size {
      p.contentViewController?.preferredContentSize = size
      p.contentSize = size
    }
    if frame.size != size { setFrameSize(size) }
  }
  func update() {
    header?.update()
    (page as? DeckPage)?.update()
    (page as? Dashboard)?.update()
    (page as? WhalePage)?.update()
    resizeToFit()
  }
}

final class MenuControl: NSButton {
  enum Style {
    case shopTab, product, hit, profile, waterLink, row, button, primary, accent, footer, link,
      back, segment
  }
  // The custom art owns both sides of each color pair, even inside a vibrant popover.
  override var allowsVibrancy: Bool { false }
  var style: Style = .hit
  var detail = "", symbol = "", trailing = "", emphasized = false
  var onTap: ((MenuSheet) -> Void)?
  var productID: Int32 = 0
  var onHover: ((Bool) -> Void)?
  var tracking: NSTrackingArea?
  private var hovering = false
  private static let guideIcons = Dictionary(
    uniqueKeysWithValues: Journey.creatures.indices.map { ("buddy:\($0)", buddyIcon($0)) }
  )
  override var isFlipped: Bool { true }
  override func resetCursorRects() {
    if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    tracking = NSTrackingArea(
      rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    addTrackingArea(tracking!)
  }
  override func mouseEntered(with event: NSEvent) {
    hovering = true
    onHover?(true)
    needsDisplay = true
  }
  override func mouseExited(with event: NSEvent) {
    hovering = false
    onHover?(false)
    needsDisplay = true
  }
  // The full banner stays clickable. Give its action and the reef navigation
  // their own solid backgrounds so bright rays cannot obscure the labels.
  private func drawWaterButton(_ sheet: MenuSheet) {
    let profile = style == .profile
    let h = profile ? 24.0 : 26.0
    let w = profile ? ceil(sheet.measure(title, 12)) + 40 : bounds.width - 8
    let center =
      profile
      ? CGPoint(x: sheet.profileX, y: 73)
      : CGPoint(x: bounds.midX, y: bounds.midY)
    let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    let active = hovering || isHighlighted
    let ink = rgb(0x102f45)
    let bg =
      profile
      ? (isHighlighted ? rgb(0x56d6be) : hovering ? .white : sheet.mint)
      : (active ? rgb(0x225173) : rgb(0x0c2b46))
    let fg = profile ? ink : NSColor.white
    tile(rect, h / 2, bg)
    let iconX = profile ? rect.maxX - 14 : rect.minX + 14
    sheet.glyph(symbol, iconX, center.y, symbol == "pencil" ? 12 : 10, fg, .bold)
    sheet.line(title, center.x + (profile ? -7 : 7), center.y, 12, .semibold, fg, 0.5, w - 32)
  }
  override func draw(_ dirtyRect: NSRect) {
    guard let sheet = superview as? MenuSheet else { return }
    let w = bounds.width
    let y = bounds.midY
    let text = sheet.ink
    let sub = sheet.sub
    let mint = sheet.teal
    let accent = rgb(sheet.dark ? 0x284055 : 0xdce8f2)
    switch style {
    case .shopTab:
      if hovering { tile(bounds, 7, accent) }
      sheet.line(
        title, w / 2, y - 1, 12.5, emphasized ? .bold : .medium, emphasized ? mint : sub, 0.5, w - 2
      )
      if emphasized { tile(.init(x: 7, y: bounds.height - 3, width: w - 14, height: 2.5), 1, mint) }
    case .product:
      let active = hovering || isHighlighted || emphasized
      if active { tile(bounds, 8, mint.withAlphaComponent(emphasized ? 0.16 : 0.09)) }
      if emphasized { tile(.init(x: 0, y: 7, width: 3, height: 21), 1.5, mint) }
      sheet.productIcon(productID, at: y)
      let end = w - 10
      let valueWidth = min(153, sheet.measure(detail, 12.5) + 3)
      sheet.line(title, 42, y, 13.5, .semibold, text, 0, end - valueWidth - 49)
      sheet.line(
        detail, end, y, 12.5, .semibold, active || detail.contains("−") ? mint : sub, 1, valueWidth)
    case .hit: break
    case .profile, .waterLink:
      drawWaterButton(sheet)
      return
    case .back:
      sheet.glyph("chevron.left", 16, y, 12, mint, .bold)
      sheet.line(title, 27, y, 12, .medium, mint, 0, w - 29)
    case .link:
      sheet.line(title, w - 11, y, 12, .semibold, isEnabled ? mint : sub, 1, w - 13)
    case .footer:
      sheet.glyph(symbol, w / 2, 19, 15, emphasized ? mint : text)
      sheet.line(title, w / 2, 39, 11, .medium, emphasized ? mint : text, 0.5, w - 3)
    case .primary, .button, .accent, .segment:
      let primary = style == .primary
      let strong = style == .accent
      let bg = primary ? rgb(0x7df4db) : strong ? mint.withAlphaComponent(0.14) : accent
      if style != .segment || emphasized { tile(bounds, style == .segment ? 7 : 10, bg) }
      let fg =
        primary ? rgb(0x113636) : strong ? mint : style == .segment && !emphasized ? sub : text
      let size: Double = style == .segment ? 12 : 13
      let offset: Double = symbol.isEmpty ? 0 : 11
      if !symbol.isEmpty {
        sheet.glyph(symbol, max(16, w / 2 - sheet.measure(title, size) / 2 - 10), y, 14, fg)
      }
      sheet.line(title, w / 2 + offset, y, size, .semibold, fg, 0.5, w - 12 - 2 * offset)
    case .row:
      if emphasized { tile(bounds, 9, mint.withAlphaComponent(0.12)) }
      let lead: Double = symbol.isEmpty ? 9 : 40
      if symbol == "food" {
        drawIcon(sheet.food, CGPoint(x: 19, y: y), 28)
      } else if symbol.hasPrefix("buddy:"), let icon = Self.guideIcons[symbol] {
        drawIcon(icon, CGPoint(x: 19, y: y), 33)
      } else if !symbol.isEmpty {
        sheet.glyph(
          symbol, 19, y, 14, emphasized ? mint : symbol == "heart.fill" ? rgb(0xf3829a) : sub)
      }
      if !trailing.isEmpty {
        let iconSize: Double = symbol.hasPrefix("buddy:") ? 15 : 10
        sheet.glyph(
          trailing, w - 13, y, iconSize, trailing == "chevron.right" ? sub : mint, .semibold)
      }
      let end = w - (trailing.isEmpty ? 9 : 30)
      let nameWidth = min(
        sheet.measure(title, 13) + 4, detail.isEmpty ? end - lead : (end - lead) * 0.65)
      sheet.line(title, lead, y, 13, .medium, emphasized ? mint : text, 0, nameWidth)
      sheet.line(
        detail, end, y, 12, .medium, isEnabled && trailing != "chevron.right" ? mint : sub, 1,
        end - lead - nameWidth - 6)
    }
    if isEnabled && (hovering || isHighlighted) {
      tile(bounds.insetBy(dx: 1, dy: 1), 8, text.withAlphaComponent(isHighlighted ? 0.15 : 0.07))
    }
  }
}
