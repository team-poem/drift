import AppKit

// Keep the same bottom-left origin as NSScreen, even when the primary display
// is above or to the right of the rest of the desktop.
final class DisplayDiagram: NSView {
  private var screens: [CGRect] = []
  private var points: [CGPoint] = []
  private var scale = 1.0
  private var origin = CGPoint.zero
  private var selected = 0
  private var a = 0, b = 0
  private var vertical = false
  private var guides = [CGPoint]()
  var pick: ((Int) -> Void)?

  private func project(_ point: CGPoint) -> CGPoint {
    CGPoint(x: origin.x + scale * point.x, y: origin.y + scale * point.y)
  }

  func configure(_ displays: [Display], links: [DisplayLink]) {
    let desktop = displays.reduce(CGRect.null) { $0.union($1.frame) }
    guard desktop.width > 0 && desktop.height > 0 else { return }
    scale = min((bounds.width - 32) / desktop.width, (bounds.height - 24) / desktop.height)
    origin = CGPoint(
      x: bounds.midX - desktop.midX * scale, y: bounds.midY - desktop.midY * scale)
    screens = displays.map {
      CGRect(
        origin: project($0.frame.origin),
        size: CGSize(width: $0.frame.width * scale, height: $0.frame.height * scale))
    }
    points = links.map {
      let from = screens[$0.a]
      let to = screens[$0.b]
      if $0.vertical {
        return CGPoint(x: (max(from.minX, to.minX) + min(from.maxX, to.maxX)) / 2, y: from.minY)
      }
      return CGPoint(x: from.maxX, y: (max(from.minY, to.minY) + min(from.maxY, to.maxY)) / 2)
    }
    setAccessibilityElement(false)  // The native pair picker exposes every link by keyboard.
  }

  func highlight(_ index: Int, link: DisplayLink, at anchors: [CGPoint]) {
    selected = index
    a = link.a
    b = link.b
    vertical = link.vertical
    guides = anchors.map(project)
    needsDisplay = true
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    for p in points {
      addCursorRect(CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22), cursor: .pointingHand)
    }
  }

  override func mouseDown(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    func distance(_ i: Int) -> Double { hypot(p.x - points[i].x, p.y - points[i].y) }
    if let i = points.indices.min(by: { distance($0) < distance($1) }), distance(i) <= 14 {
      pick?(i)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    tile(bounds, 12, rgb(dark ? 0x152335 : 0xe8f0f6))
    let gold = rgb(dark ? 0xffd676 : 0xffd05a)
    for (i, r) in screens.enumerated() {
      let active = i == a || i == b
      // For very large layouts the picker still lists every pair, even
      // when the scaled display cannot accommodate an outline or number.
      if min(r.width, r.height) <= 2 {
        tile(r, 0, rgb(active ? 0x5da5af : 0x7897ac))
        continue
      }
      let radius = min(7, min(r.width, r.height) * 0.15)
      tile(r.insetBy(dx: 1, dy: 1), radius, rgb(active ? 0x5da5af : (dark ? 0x455c71 : 0x9db1c2)))
      if min(r.width, r.height) < 6 { continue }
      let fill = active ? (i == b ? 0x1d5365 : 0x163c54) : (dark ? 0x223448 : 0xd7e3ec)
      let inner = r.insetBy(dx: 2, dy: 2)
      tile(inner, max(0, radius - 1), rgb(fill))
      let text = String(i + 1)
      let ink = active ? NSColor.white : rgb(dark ? 0xb2c3d1 : 0x496072)
      let font = NSFont.monospacedDigitSystemFont(
        ofSize: min(16, r.height * 0.42), weight: .semibold)
      let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
      let size = text.size(withAttributes: attributes)
      if size.width <= inner.width && size.height <= inner.height {
        text.draw(
          at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2),
          withAttributes: attributes)
      }
    }
    for (i, p) in points.enumerated() where i != selected {
      tile(CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8), 4, rgb(dark ? 0x7897ac : 0x7192a6))
    }
    for (i, p) in guides.enumerated() {
      let r = screens[i == 0 ? a : b]
      let length = min(36, (vertical ? r.height : r.width) * 0.28)
      let bar =
        vertical
        ? CGRect(x: p.x - 1, y: p.y - (i == 0 ? 0 : length), width: 2, height: length)
        : CGRect(x: p.x - (i == 0 ? length : 0), y: p.y - 1, width: length, height: 2)
      tile(bar, 1, gold)
      tile(CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6), 3, gold)
    }
  }
}
