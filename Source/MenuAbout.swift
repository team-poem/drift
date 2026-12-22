import AppKit

extension MenuSheet {
  private static let repository = URL(string: "https://github.com/team-poem/drift")!
  private static let license =
    Bundle.main.url(forResource: "Drift-LICENSE", withExtension: "txt")
    ?? repository.appendingPathComponent("blob/main/LICENSE")

  private var aboutCopy: (String, String) {
    let pace =
      app.kind >= 4
      ? tr("Your shark swims faster as CPU usage rises.", "CPU 사용량이 늘면 상어가 더 빨리 헤엄쳐요.")
      : tr("Your whale swims faster as CPU usage rises.", "CPU 사용량이 늘면 고래가 더 빨리 헤엄쳐요.")
    return (
      pace, tr("Tokens from connected AI tools help it grow.", "연결한 AI 도구에서 토큰을 쓸 때마다 조금씩 자라요.")
    )
  }

  func aboutControls() {
    let copy = aboutCopy
    setAccessibilityLabel("Drift \(app.updates.version). \(copy.0) \(copy.1) © 2026 Team Poem")
    control("github", "GitHub", 20, 252, 146, 35, .accent, symbol: "arrow.up.right") {
      $0.openAboutLink(Self.repository)
    }
    let button = control("license", "Apache 2.0", 178, 252, 146, 35, .button, symbol: "doc.text") {
      $0.openAboutLink(Self.license)
    }
    let title = tr("Apache License 2.0", "Apache 2.0 라이선스")
    button.setAccessibilityLabel(title)
    button.toolTip = title
  }

  private func openAboutLink(_ url: URL) {
    #if DRIFT_TEST
      lastAboutURL = url
    #else
      NSWorkspace.shared.open(url)
    #endif
  }

  func drawAbout() {
    let mid = width / 2
    drawIcon(Self.fan, CGPoint(x: 29, y: 128), 48)
    drawIcon(Self.kelp, CGPoint(x: 57, y: 136), 32)
    drawIcon(Self.fan, CGPoint(x: 287, y: 139), 32)
    drawIcon(Self.kelp, CGPoint(x: 317, y: 126), 48)
    drawIcon(Self.clownfish, CGPoint(x: 295, y: 78), 36)
    drawIcon(food, CGPoint(x: 60, y: 92), 31)
    drawIcon(whale, CGPoint(x: mid, y: 94), 194)

    let tag = app.updates.version
    let textWidth = measure("Drift", 23)
    let tagWidth = min(142, ceil(measure(tag, 12)) + 18)
    let left = mid - (textWidth + tagWidth + 10) / 2
    let badge = left + textWidth + 10
    line("Drift", left, 181, 23, .bold, ink)
    tile(CGRect(x: badge, y: 171, width: tagWidth, height: 21), 10.5, teal.withAlphaComponent(0.13))
    line(tag, badge + tagWidth / 2, 181, 12, .semibold, teal, 0.5, tagWidth - 8)
    let copy = aboutCopy
    line(copy.0, mid, 211, 13, .regular, ink, 0.5, width - 30)
    line(copy.1, mid, 230, 13, .regular, ink, 0.5, width - 30)
    hint("© 2026 Team Poem", 309)
  }

  private static let clownfish = buddyIcon(3)
  private static let fan = coral([0x9c325f, 0xe34f72, 0xff856c, 0xffdf9c])
  private static let kelp = coral([0x105976, 0x128a90, 0x41d6b0, 0xb7ef9e], mirrored: true)

  private static func coral(_ palette: [Int], mirrored: Bool = false) -> NSImage {
    let rows = [
      "......44........", "..4...32..4.....", "..3...32..3.....", "..32.432.32..44.",
      "..332232232..32.", "...1133221...32.", ".....321...4332.", ".44..321...321..",
      ".32..332..321...", ".332.1322331..4.", "..332.2321...32.", "...133232..2331.",
      ".....13222331...", "......33211.....", ".....23321......", "...12222111.....",
    ]
    let colors = palette.map(rgb)
    return NSImage(size: CGSize(width: 16, height: 16), flipped: true) { _ in
      for (y, row) in rows.enumerated() {
        for (x, code) in row.utf8.enumerated() where code != 46 {
          colors[Int(code - 49)].setFill()
          CGRect(x: mirrored ? 15 - x : x, y: y, width: 1, height: 1).fill()
        }
      }
      return true
    }
  }
}
