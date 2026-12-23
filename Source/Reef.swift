import AppKit

func reefBitmap(_ pixels: [UInt32], _ side: Int) -> CGImage {
  let data = pixels.withUnsafeBytes { Data($0) }
  return CGImage(
    width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: [
      .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
    ], provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false,
    intent: .defaultIntent)!
}
extension MenuSheet {
  private static let reefIcons: [NSImage] = (0..<12).map { i in
    var pixels = [UInt32](repeating: 0, count: 144)
    reefSprite(&pixels, Int32(i))
    let image = reefBitmap(pixels, 12)
    return NSImage(cgImage: image, size: .init(width: 12, height: 12))
  }
  func reefIcon(_ i: Int32, _ x: Double, _ y: Double, _ size: Double) {
    drawIcon(Self.reefIcons[Int(i)], CGPoint(x: x, y: y), size)
  }
  func startReef(_ mode: Int32) {
    reefGame = reefBegin(
      mode, UInt32.random(in: 1...UInt32.max),
      app.growing ? j.harbor : [Int64](repeating: 0, count: Int(SeaFields)))
  }
  func reefControls() {
    let dive = reefGame.mode == 1
    if app.growing
      && (reefGame.step == 0 && reefGame.first < 0 && reefGame.second < 0
        && reefGame.tries == reefBegin(reefGame.mode, 1, j.harbor).tries || reefGame.ended != 0)
    {
      link(tr("Gear ›", "놀이 장비 ›")) { sheet in
        sheet.open(.harbor)
        (sheet.nav.page as? MenuSheet)?.marketPage = 8
      }
    }
    if reefGame.ended != 0 {
      control("replay", tr("Play again", "다시 하기"), 16, 269, 312, 43, .primary) {
        $0.startReef($0.reefGame.mode)
      }
      return
    }
    for i in Int32(0)..<(dive ? 5 : 12) where reefCan(&reefGame, i) != 0 {
      let x = dive ? 21 + 61 * Double(i) : 20 + 77 * Double(i % 4)
      let y = dive ? 141.0 : 99 + 48 * Double(i / 4)
      let names = [tr("Water", "빈칸"), tr("Pearl", "진주"), tr("Star", "별"), tr("Urchin", "성게")]
      let title = dive ? names[Int(reefTile(&reefGame, i))] : tr("Shell", "조개")
      control("tile\(i)", title + " \(i+1)", x, y, dive ? 58 : 73, dive ? 40 : 44, .hit) { sheet in
        guard reefTurn(&sheet.reefGame, i) != 0 else { return }
        if sheet.reefGame.ended != 0 && sheet.app.growing {
          sheet.app.reward(source: tr("Play", "놀이")) { $0.finishArcade(&sheet.reefGame) }
        }
      }
    }
  }
  func drawReef() {
    let g = reefGame
    let dive = g.mode == 1
    let title = dive ? tr("Deep dive", "심해 잠수") : tr("Shell pairs", "조개 짝맞추기")
    let best = j.harbor[Int(dive ? SeaDiveBest : SeaPairBest)]
    line(title, 18, 72, 16, .bold, ink)
    line(
      tr("\(g.score) pts", "\(g.score)점") + "   ·   " + tr("Best \(best)", "최고 \(best)점"), 326, 72,
      13, .semibold, teal, 1)
    tile(.init(x: 12, y: 94, width: 320, height: 182), 13, rgb(0x0b2945))
    if g.ended != 0 {
      drawIcon(whale, .init(x: 172, y: 135), 116)
      line(
        g.won != 0 ? tr("Cleared!", "성공!") : tr("Round over", "도전 종료"), 172, 178, 19, .bold, mint,
        0.5)
      let points = g.record != 0 ? tr("New best!", "최고 기록!") : tr("Score", "점수")
      line("\(points)  \(g.score)", 172, 205, 14, .semibold, .white, 0.5)
      let prize =
        g.prize > 0
        ? tr("First win today · +6 pearls", "오늘 첫 성공 · 진주 +6개")
        : g.won != 0
          ? tr("Great swim!", "멋진 유영이었어요!")
          : tr("Try a different route or change gear.", "다시 도전하거나 장비를 바꿔 보세요.")
      line(prize, 172, 235, 12, .medium, .white, 0.5)
      return
    }
    if dive {
      drawIcon(whale, .init(x: 50 + Double(g.lane) * 61, y: 118), 61)
      for i in Int32(0)..<15 where g.step + i / 5 < 12 {
        let x = 21 + Double(i % 5) * 61
        let y = 141 + Double(i / 5) * 42
        let active = reefCan(&reefGame, i) != 0
        tile(.init(x: x, y: y, width: 58, height: 39), 7, rgb(active ? 0x358a99 : 0x143b5a))
        reefIcon(reefTile(&reefGame, i), x + 29, y + 19, active ? 30 : 24)
      }
    } else {
      for i in Int32(0)..<12 {
        let x = 20 + Double(i % 4) * 77
        let y = 99 + Double(i / 4) * 48
        let matched = g.matched & (1 << i) != 0
        let color =
          matched
          ? 0x14615e
          : i == g.first || i == g.second ? (g.second < 0 ? 0x2a789a : 0x784058) : 0x17466c
        tile(.init(x: x, y: y, width: 73, height: 44), 8, rgb(color))
        reefIcon(reefTile(&reefGame, i), x + 36, y + 22, 36)
      }
    }
    let stat =
      dive
      ? "\(g.step)/12   ♥ \(g.lives)"
      : tr("\(g.pairs)/6 pairs · \(g.tries) tries", "\(g.pairs)/6쌍 · 기회 \(g.tries)번")
    let combo = g.streak > 1 ? tr("\(g.streak) streak", "\(g.streak)연속") : ""
    let bonus = g.gain > 0 ? "  +\(g.gain)" : ""
    line(stat + "    " + combo + bonus, 172, dive ? 291 : 258, 13, .bold, dive ? ink : mint, 0.5)
    if g.gear >= 28 { reefIcon(g.gear - 20, 32, dive ? 291 : 258, 22) }
    let guide =
      dive
      ? tr("Pick a teal tile. Grab stars. Avoid red urchins.", "청록색 칸을 골라 별을 모으고 빨간 성게를 피하세요.")
      : tr("Flip two shells. Find six pairs before turns run out.", "조개를 두 개씩 뒤집어 여섯 쌍을 찾으세요.")
    hint(guide, dive ? 314 : 303)
  }
}
