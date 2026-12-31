import AppKit

extension SwiftWhale {
  func drawVisitors(_ pixels: UnsafeMutablePointer<Pixel>, time: Double, front: Double) {
    guard showHabitatLife else { return }
    let visit = encounterTime(party.idle, party.seed, Int32(habitat))
    if visit < 0 {
      let opacity = encounterVisitorOpacity(party.idle, party.seed, Int32(habitat))
      drawHabitatLife(pixels, region: habitat, kind: kind, time: time, front: front, fade: opacity)
    } else if ambient.active == 0 && !bait.isChasing {
      let bit = paintEncounter(pixels, Int32(habitat), Int32(kind), visit, front)
      if bit != 0 { journey.recordSighting(bit) }
    }
  }
}

// Use the same small pixel drawings for the map, falling food and hand feeding.
// Visitors paint only empty pixels, behind the swimmer, clothing and spray.
private struct MarineArt {
  let pixels: UnsafeMutablePointer<Pixel>
  let width: Int, height: Int
  let x: Int, y: Int
  let opacity: Pixel

  func put(_ u: Int, _ v: Int, _ color: Pixel) {
    let i = x + u
    let j = y + v
    guard i >= 0, i < width, j >= 0, j < height else { return }
    let index = j * width + i
    if opacity == 255 {
      pixels[index] = color | 0xff00_0000
    } else if pixels[index] == 0 {
      let rb = (((color & 0xff00ff) * opacity) >> 8) & 0xff00ff
      let g = (((color & 0x00ff00) * opacity) >> 8) & 0x00ff00
      pixels[index] = (opacity << 24) | rb | g
    }
  }

  // # is the outline, + a glint. The four local colors run from shadow to light.
  func stamp(
    _ u: Int, _ v: Int, _ art: StaticString, _ a: Pixel, _ b: Pixel, _ c: Pixel, _ d: Pixel
  ) {
    var i = u
    var j = v
    art.withUTF8Buffer { bytes in
      for key in bytes {
        switch key {
        case 10:
          i = u
          j += 1
          continue
        case 35: put(i, j, 0x10243b)
        case 43: put(i, j, 0xfffce9)
        case 97: put(i, j, a)
        case 98: put(i, j, b)
        case 99: put(i, j, c)
        case 100: put(i, j, d)
        default: break
        }
        i += 1
      }
    }
  }

  func sparkle(_ x: Int, _ y: Int, _ color: Pixel) {
    put(x, y, 0xfffce9)
    for i in [-1, 1] {
      put(x + i, y, color)
      put(x, y + i, color)
    }
  }

  func food(_ region: Int, _ phase: Double, _ tint: Pixel? = nil) {
    let beat = Int(sin(phase).rounded())
    let sway = Int(cos(phase).rounded())
    switch region {
    case 1:  // Kelp. The fronds bend above a fixed holdfast.
      for j in 0...9 {
        let bend = Int((sin(phase + Double(j) * 0.39) * Double(j) * 0.22).rounded())
        let spread = j / 2 + 1
        let y = 5 - j
        for side in -1...1 {
          let x = side * spread + bend
          let row = y - (side == 0 ? 2 : 0)
          put(x - 1, row, 0x124e52)
          put(x, row, side == 0 ? tint ?? 0xbfee58 : 0x44d989)
          if j > 1 && j < 9 { put(x + 1, row, side == 0 ? 0x63cf41 : 0x238e63) }
        }
      }
      stamp(
        -3, 3,
        """
        ..accba
        .adccba
        aabbbba
        """, 0x124852, 0x31876b, 0x70dd55, 0xfff390)
    case 2:  // Sardine
      stamp(
        4 + sway, -3 + beat,
        """
        ..aa
        .abc
        abb.
        ab..
        abb.
        .abc
        ..aa
        """, 0x205985, 0x54b6fc, 0xd9fdff, 0)
      stamp(
        -8, -4,
        """
        ......aa
        ....aaba
        ..aaacccbbaa
        .ac+++++cccbba
        a+#cddddddddba
        .acc+++++++ba
        ...aabccaaa
        ......aa
        """, 0x163c67, 0x3a93d9, 0xc9f6ff, tint ?? 0x6ce1ef)
    case 3:  // Krill
      for i in 0..<5 {
        let x = i * 2 - 4
        let y = 1 + i / 2
        put(x, y, 0xfc8fa4)
        put(x + 1, y + 1, 0xffceb6)
        put(x + 1 + beat, y + 2, 0xffad99)
      }
      stamp(
        -8, -5,
        """
        ...b....a
        ....b..a....
        .a.aaaaa....
        ..a+#cdcaa..
        acccbddccbaa
        ...aaaabbddbaa
        .......aaaaccca
        ...........aabb
        """, 0x84395d, 0xff6481, 0xffe2ac, tint ?? 0xff94ba)
      put(-6, -6, 0xffa58d)
      put(-7, -6 + sway, 0xffd4bb)
      stamp(5, beat, ".bc\nbba\nbc.\n.bb", 0xb2446f, 0xf5618c, 0xffc5b7, 0)
    case 4:  // Luminous squid
      for side in -1...1 {
        for i in 0...4 {
          let bend = Int((1.4 * sin(phase - Double(i) * 0.9)).rounded())
          put(bend + 2 * side, 3 + i, i == 4 ? 0xa4fff6 : 0x50bbff)
        }
      }
      stamp(
        -5, -7,
        """
        .....c
        ....cdc
        ...cdddc
        ..c+dccbc
        .ac+dccbbc
        aabdddcbbaa
        ..accdbca
        ..acbbbba
        ..c+#b#+c
        ...accba
        ....cdc
        """, 0x374798, 0x588fee, 0x84fff6, tint ?? 0x29dbeb)
    case 5:  // Red crab
      for side in [-1, 1] {
        for i in 0...2 {
          put(side * (4 + i), 3 - i, 0xe05037)
          put(side * (5 + i), 4 - i, 0xff8c38)
        }
        let lift = side * beat
        stamp(
          side * 6 - 2, -5 + lift,
          """
          .b..b
          bc..b
          bcccb
          .abb.
          ..a..
          """, 0x962943, 0xf85033, 0xffad47, 0)
        put(side * 6 + sway, -5 + lift, 0xffb541)
        for j in -2...1 { put(side * 5, j, 0xe64a2f) }
      }
      stamp(
        -5, -4,
        """
        ..##...##
        ..+#...+#
        .abbbbbbbba
        abcdccddcba
        abcddddddba
        .abbbbbbbba
        ..aacccaa
        """, 0x89223b, 0xf6452c, 0xffef91, tint ?? 0xff9b36)
    case 6:  // Star candy
      stamp(
        -7, -7 + beat,
        """
        ......aa
        .....acca
        .....c+da
        ....acdda
        .aaaacdddaaaa
        accc++dddddcca
        .accdddddddba
        ..acddbddbba
        ...acddddba
        ...acdcccba
        ..acccaabbba
        ..acba..abba
        ..aba....aba
        ...a......a
        """, 0x953f87, 0xf78384, 0xffed91, tint ?? 0xffc84c)
      sparkle(2 * sway, beat - 1, 0xfff1af)
    case 7...12:
      let id = Int32(region)
      for row in 0..<13 {
        for col in 0..<13 {
          let color = seaMorsel(id, Int32(col), Int32(row))
          if color != 0 {
            let shift = row < 4 ? sway : row > 8 ? -sway : 0
            put(col - 6 + shift, row - 6 + beat, color)
          }
        }
      }
      sparkle(6 * sway, -6 + beat, tint ?? 0xc6feff)
    default:  // Shrimp
      stamp(
        -7, -6,
        """
        ..b.aaaaaa
        ...bc+cbccaa
        ..ac+ddbddcba
        .ac#dddbddcba
        acccaaaaabcca
        ...acbc..abca
        ....b.b.acbba
        .......adcca
        ......aacba
        """, 0x9c3850, 0xf66446, 0xffedb6, tint ?? 0xffac78)
      put(-6, -6 + sway, 0xffb77b)
      put(-7, -6 + sway, 0xffdc92)
      stamp(
        -5, 1 + beat,
        """
        .bacba
        bbccba
        .abcca
        bbbaaa
        .aa
        """, 0x9c3850, 0xff6756, 0xffb382, 0)
    }
  }
}

func habitatBaitSprite(_ region: Int, phase: Int, hunt: Bool, accent: Int? = nil) -> CGImage {
  var buffer = [Pixel](repeating: 0, count: 24 * 24)
  let angle = Double(phase) * .pi / 4
  buffer.withUnsafeMutableBufferPointer { p in
    let art = MarineArt(pixels: p.baseAddress!, width: 24, height: 24, x: 12, y: 12, opacity: 255)
    if hunt {
      for i in 0..<32 where i % 8 < 5 {
        let a = (Double(i) + Double(phase)) * .pi / 16
        let r = 10.2 + 0.45 * sin(angle)
        art.put(Int((cos(a) * r).rounded()), Int((sin(a) * r).rounded()), 0x57e5d9)
      }
    }
    let color = accent.map { Pixel(truncatingIfNeeded: $0) & 0xffffff }
    art.food(region, angle, color)
    if let color {
      let x = phase < 4 ? 7 : -7
      art.sparkle(x, -7, color)
      for i in 0..<3 { art.put(8 - (i * 5 + phase) % 12, -8 - (phase + i * 3) % 4, color) }
    }
  }
  let bytes = buffer.withUnsafeBytes { Data($0) }
  return CGImage(
    width: 24, height: 24, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 96,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: [
      .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
    ], provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: false,
    intent: .defaultIntent)!
}

func habitatBaitIcon(_ region: Int) -> NSImage {
  NSImage(
    cgImage: habitatBaitSprite(region, phase: 0, hunt: false), size: CGSize(width: 24, height: 24))
}

func drawHabitatTreat(_ pixels: UnsafeMutablePointer<Pixel>, region: Int, progress: Double) {
  guard progress >= 0, progress < 1 else {
    treat(pixels, progress)  // Keep the original heart after the bite.
    return
  }
  let x = 11 + Int((3 * sin(4 * progress)).rounded())
  let y = 8 + Int((25 * progress * progress).rounded())
  let art = MarineArt(pixels: pixels, width: Int(W), height: Int(H), x: x, y: y, opacity: 255)
  art.food(region, progress * 7)
}

// Each visitor has its own stroke and path. Fade behind the swimmer during
// turns, before the sprite flips. Age is independent of CPU-driven swim speed.
private func drawHabitatLife(
  _ pixels: UnsafeMutablePointer<Pixel>, region: Int, kind: Int, time: Double, front: Double,
  fade: Double
) {
  guard region < Int(SeaCoast) else { return }
  let opacity = Pixel(215 * fade * (1 - smooth((front - 0.25) / 0.55)))
  guard opacity > 0 else { return }
  // Keep clear of long humpback flippers and vertical shark tails.
  func visitor(_ dx: Double, _ dy: Double) -> MarineArt {
    let trailing = kind == 0
    let ahead = kind >= 4
    let x = ahead ? 16 : trailing ? 92 : 78
    let y = ahead ? (dy < -0.80 ? 52 : 53) : 52 + Int(dy.rounded())
    let drift = trailing ? dx * 0.48 : dx
    return MarineArt(
      pixels: pixels, width: Int(W), height: Int(H), x: x + Int(drift.rounded()),
      y: y, opacity: opacity)
  }
  switch region {
  case 1:  // Turtle. Pull, sweep the flippers back, coast.
    let stroke = sin(time * 2.45 + 0.35 * cos(time * 2.45))
    let art = visitor(4 * cos(time * 1.1) + stroke, sin(time * 1.3))
    art.stamp(
      -8, -4,
      """
      ......aaaaaa
      ....aaddccbcaa
      .aaaacdcbdbbcba
      acbcacbaabaabba
      a#+bccbccbcccaab
      .abacddddddda.bb
      .....aaaaaaa...a
      """, 0x17594d, 0x36b479, 0xafe15a, 0xffdf77)
    for i in 0...4 {
      let x = -3 + Int((Double(i) * (0.45 + 0.70 * stroke)).rounded())
      let y = i - Int(stroke.rounded())
      art.put(x, y, 0x38b67d)
      art.put(x - 1, y, 0xbbe86f)
      art.put(x, -y + 1, 0x248966)
    }
    art.put(11, -2, 0xffd779)
    art.put(12, -3, 0xa9d653)
  case 2:  // Manta. A wave travels out along the wings.
    let a = time * 1.85
    let art = visitor(5 * cos(0.87 * time), sin(a))
    art.stamp(
      -8, -2,
      """
      cb..aaaaaaa
      .abb+accbbba
      abbbbdccbbccccc
      .acdddddaaa
      cb.aaaaa
      """, 0x142657, 0x306ad0, 0x55cfff, 0xb0f7ff)
    var last = 0
    for i in 0...5 {
      let n = Int((Double(i) * sin(a - 0.25 * Double(i))).rounded())
      for row in min(last, n)...max(last, n) {
        for x in 0...(6 - i) {
          art.put(x + i - 4, row, x == 0 ? 0x95edff : 0x4079dd)
          art.put(x + i - 4, -row, x == 0 ? 0x406ca1 : 0x234275)
        }
      }
      last = n
      let y = Int(sin(a + Double(i) * 0.55).rounded())
      art.put(6 + i, y, 0x72d9ff)
      if i % 2 == 0 { art.put(12 + i, y - 2, 0x78c7ef) }
    }
  case 3:  // Jellyfish. Squeeze the bell, rise, relax.
    let a = time * 2.2
    let squeeze = max(0, sin(a))
    let art = visitor(3 * cos(time * 0.83), 1.4 * cos(a - 0.2))
    let pinch = Int((squeeze * 2).rounded())
    for y in 0...5 {
      let r = min(5, 2 + y) - pinch * y / 5
      for x in -r...r {
        let rim = abs(x) == r || y == 0
        let c: Pixel = rim ? 0x8bffff : y == 5 ? 0xff9fcf : 0x9088f0
        art.put(x, y - 5, (x == -2 && y == 2) || (x == -1 && y == 1) ? 0xffffff : c)
      }
    }
    for strand in -1...1 {
      for y in 1...(strand == 0 ? 5 : 4) {
        let bend = Int(sin(a - Double(y) * 0.64 + Double(strand)).rounded())
        art.put(strand * (4 - pinch) + bend, y, y % 2 == 0 ? 0xffccff : 0x77eaff)
      }
    }
    art.sparkle(9, Int((3 * sin(time)).rounded()), 0x96edff)
  case 4:  // Anglerfish. The lure pulses at the end of a swaying stalk.
    let a = time * 2.6
    let art = visitor(2 * sin(a * 0.32), 1.4 * cos(a * 0.66))
    art.stamp(
      -7, -3,
      """
      .....aaaaa
      ...aacccbbbba
      ..ad+#bcbbbba
      .ab##abbbbbaa
      ac+c+c+abbaaa
      .a#####aaaaa
      ab+c+cacbaa
      ..bbbbbaa
      """, 0x391e61, 0x7432a7, 0xcb76e2, 0xffb630)
    art.stamp(6, Int(sin(a * 1.5).rounded()) - 1, "..c\nbbb\nbbc\n..b", 0, 0x9c44c2, 0xff9df1, 0)
    let tip = -8 + Int(sin(a).rounded())
    for i in tip...(-1) { art.put(i, i == -1 ? -4 : -5, 0x9b72dc) }
    art.sparkle(tip, -4, cos(a) > 0 ? 0x50ffe2 : 0x279996)
    if cos(a) > 0.45 { art.put(tip - 3, -2, 0x7cfffd) }
  case 5:  // Giant squid. Short jets followed by trailing arms and hot flecks.
    let a = time * 3
    let art = visitor(3.3 * cos(a * 0.5) - 1.4 * sin(a), 1.1 * sin(a * 0.5))
    art.stamp(
      -10, -4,
      """
      ....ab
      ..aabcca
      .adccccbbaaa
      accddddbb+#ba
      .accbbbbb##ba
      ..aabbaaabba
      ....ba
      """, 0x8f2243, 0xeb4038, 0xff963d, 0xffdc77)
    for strand in -1...1 {
      for i in 0...(strand == 0 ? 9 : 6) {
        let wave = sin(a - Double(i) * 0.57 + Double(strand))
        let y = min(2, i) * strand + Int((1.2 * wave).rounded())
        art.put(2 + i, y, i % 3 == 2 ? 0xffb45b : 0xff6047)
      }
    }
    for i in 0...2 {
      let y = 4 - (Int(4 * time) + 3 * i) % 9
      art.put(12 + i * 2, y, y < 0 ? 0xb74a3d : 0xffc045)
    }
  case 6:  // Nautilus. Slow bob and curled feelers under a spiral shell.
    let a = time * 1.65
    let art = visitor(3 * sin(a * 0.55) + 1.1 * cos(a), 0.65 + 0.75 * sin(a))
    art.stamp(
      -6, -5,
      """
      .....aaaaaaa
      ....addbccdba
      ...adbcaaabcca
      ...abcadddacca
      ...acdabbdaaba
      ...abdadbaacda
      ..aacdaaaacdba
      .ad+#bdddcaba
      .abbbbaaaaaa
      ..aaa
      """, 0x693886, 0xdb6b9c, 0xffb680, 0xffebc5)
    for i in 0...4 {
      let y = Int(sin(a * 2.0 - Double(i) * 0.69).rounded())
      art.put(-5 - i, 2 + y, 0xffc893)
      art.put(-4 - i, 4 + y, 0xe889bc)
    }
    art.sparkle(11, -2, cos(a) > 0 ? 0xf9cb76 : 0x868cf6)
    art.put(14, 3, 0xe9c8ff)
  default:  // Clownfish. Quick darts with a beating fan tail and bubbles.
    let a = time * 3.6
    let art = visitor(4 * sin(a * 0.52) + 1.1 * sin(a), 1.65 * sin(a + 0.8))
    art.stamp(
      -7, -4,
      """
      .....#####
      ...##bb+bb#
      ..#cc#+#cb#+#
      .#b+#++#bb#+#
      #c#b#++#cb#+b#
      .#bb#+#abb#+#
      ..#a#+#aa#+#
      ...########
      """, 0xe54826, 0xff7725, 0xffc855, 0)
    art.stamp(
      5, -2 + Int(sin(3 * a).rounded()), "..##\n.#cb#\n#bbb#\n.#bb#\n..##", 0, 0xff7014, 0xffbd40, 0
    )
    let y = 1 - Int(time * 5) % 6
    art.put(13, y, 0xb1fbff)
    art.put(14, y + 1, 0x56a9d6)
    art.put(14, y + 3, 0x88def8)
  }
}
