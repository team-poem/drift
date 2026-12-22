import Foundation

/// Apply after the swimmer has been shaded and before adding food, hearts or effects.
func dressSwimmer(
  _ pixels: UnsafeMutablePointer<Pixel>, kind: Int, stage: Int, style: SwimStyle,
  pose: Breach, hat: ShopItem?, dye: ShopItem?, phase: Double = 0
) {
  guard hat != nil || dye != nil else { return }
  if let dye {
    switch dye {
    case .lagoon: dyeSwimmer(pixels, kind, Dye.lagoon)
    case .sunset: dyeSwimmer(pixels, kind, Dye.sunset)
    case .aurora: dyeSwimmer(pixels, kind, Dye.aurora)
    case .honey: dyeSwimmer(pixels, kind, Dye.honey)
    case .midnight: dyeSwimmer(pixels, kind, Dye.midnight)
    default: break
    }
  }
  if let hat, hat.isHat {
    Headwear(item: hat).paint(pixels, kind, stage, style, pose, phase)
  }
}

// One ramp per dye. Reuse the original luminance for shading, including fins and gills.
private enum Dye {
  static let lagoon = ramp([
    0x041225, 0x063b50, 0x006770, 0x039288, 0x19bda5,
    0x52d9c1, 0x8aebd6, 0xc3f9ec, 0xeffffa,
  ])
  static let sunset = ramp([
    0x140e29, 0x47204d, 0x8d3559, 0xd45150, 0xf67d49,
    0xffa653, 0xffca77, 0xffe7b5, 0xfff7e1,
  ])
  static let aurora = ramp([
    0x160e32, 0x3b2265, 0x6939ae, 0x9554de, 0xb385f8,
    0x6fc4eb, 0x44e5cd, 0x9bf8dd, 0xeffff9,
  ])
  static let honey = ramp([
    0x24132a, 0x5b2b21, 0x99501a, 0xd8861b, 0xf9b423,
    0xffd24b, 0xffe68b, 0xffefba, 0xfffae9,
  ])
  static let midnight = ramp([
    0x040920, 0x11183b, 0x182e61, 0x254b96, 0x4378cc,
    0x6aa8ff, 0x9bd6ff, 0xcce8ff, 0xf2f6ff,
  ])
  private static func ramp(_ stops: [Pixel]) -> [Pixel] {
    (0..<256).map { index in
      let i = index >> 5
      return whaleMix(stops[i], stops[i + 1], Int32((index & 31) * 100 / 32))
    }
  }
}

private func eyeColor(_ rgb: Pixel) -> Bool {
  switch rgb {
  case 0x050c15, 0x09151e, 0x091936, 0x172b4d, 0x63727a, 0x283748, 0xecece3, 0xf4fff8:
    return true
  default: return false
  }
}

private func dyeSwimmer(_ pixels: UnsafeMutablePointer<Pixel>, _ kind: Int, _ ramp: [Pixel]) {
  for i in 0..<Int(W * H) {
    let raw = pixels[i]
    let alpha = raw >> 24
    // The Spectral sea draws the body at 79% opacity. Leave the translucent outline intact.
    guard alpha == 255 || alpha == 202 else { continue }
    let rgb = raw & 0xffffff
    if eyeColor(rgb) { continue }
    switch rgb {
    case 0x225573, 0x6ce4d6, 0xffedaf, 0xfffef5, 0xfffef6, 0xffedbc, 0xe1e6df,
      0xe7edeb, 0xe3e2c6, 0xf9fcfb, 0xffffff:
      continue
    default: break
    }
    let r = rgb >> 16
    let g = (rgb >> 8) & 255
    let b = rgb & 255
    // Keep the bright markings earned from a sea or AI provider.
    if max(r, g, b) > 206 && max(r, g, b) - min(r, g, b) > 91 { continue }
    var luma = Int((54 * r + 183 * g + 19 * b) >> 8)
    if alpha < 255 { luma = min(255, luma * 255 / 202) }
    if luma < 10 || (kind != 3 && luma >= 217) { continue }
    if kind == 1 && luma < 64 { luma += (64 - luma) / 5 }
    let shade = ramp[luma]
    pixels[i] = alpha == 255 ? 0xff00_0000 | shade : 0xca00_0000 | whaleMix(0, shade, 79)
  }
}

private struct Headwear {
  let item: ShopItem
  // Horizontal slices, starting at the brim. The last five rows of the beanie form the pom.
  static let sailor = [10, 12, 11, 10, 10, 10, 11, 12, 12, 12, 11, 10, 8, 5]
  static let beanie = [9, 10, 10, 10, 10, 9, 9, 9, 8, 7, 6, 4, 2, 3, 3, 3, 2]

  static let crown = [9, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11, 3, 2, 1]
  static let straw = [14, 16, 16, 15, 10, 10, 10, 10, 9, 9, 8, 7, 6, 5]
  // Cone, folded stocking, then the white pom. The last two parts double back down.
  static let santa = [
    11, 12, 12, 12, 11, 10, 10, 9, 9, 8, 8, 7, 7, 6, 5, 4, 3, 2,
    3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 3, 3, 3, 3, 2, 2, 2, 2,
    2, 3, 4, 4, 4, 3, 2,
  ]

  func paint(
    _ pixels: UnsafeMutablePointer<Pixel>, _ kind: Int, _ stage: Int, _ swim: SwimStyle,
    _ pose: Breach, _ phase: Double
  ) {
    let side = sqrt(max(0, 1 - swim.front * swim.front))
    let youth = stage == 0 ? 1.0 : stage == 1 ? 0.43 : 0
    let age = Double(max(0, stage - 2)) / 3
    let tilt = cos(pose.roll)
    let bank = sin(pose.roll)
    // The forehead stays put even when a crest or spray rises above it.
    let forehead: Double
    let radius: Double
    switch kind {
    case 1: (forehead, radius) = (22, 12.2)
    case 2: (forehead, radius) = (19, 14.6)
    case 3: (forehead, radius) = (22, 14.4)
    case 4: (forehead, radius) = (20, 10.3)
    case 5: (forehead, radius) = (21, 12.6)
    default: (forehead, radius) = (23, 11.3)
    }
    let neck = kind == 3 ? belugaNeck(forehead, side, swim.nod) : 0
    let center = 30.5 + neck - (kind == 2 ? 1.8 : kind == 3 ? 1.4 : 0) * tilt
    let skull = radius * (1 + 0.19 * youth + 0.09 * age)
    let turn = 1.6 * swim.slip
    let x0 = 55.5 + (forehead - 55.5) * side + turn
    let mount = min(skull - 0.8, (skull - 2 + 9 * bank * bank) * abs(tilt))
    let y0 = center - (tilt >= 0 ? mount : -mount)
    let rows: [Int]
    switch item {
    case .santa: rows = Self.santa
    case .crown: rows = Self.crown
    case .straw: rows = Self.straw
    case .beanie: rows = Self.beanie
    case .sailor: rows = Self.sailor
    default: return
    }
    let length = item == .santa ? 17.0 : Double(rows.count - 1)
    let scale = min(1, (min(y0, Double(H - 1) - y0) - 1.5) / length)
    let width = 1 + 0.07 * youth - 0.07 * swim.front
    let slope = side * tilt * (kind == 4 ? -0.18 : kind == 2 ? -0.03 : -0.09)
    // The circular crown fills the space between the brim and the top as
    // they turn edge-on. The badge shifts to the far side as the animal rolls over.
    let overhead = bank * bank * bank * bank
    let depth = overhead * 0.52
    let badgeSide = side * tilt
    let blend = Int32((100 * overhead).rounded())
    // Turn with the head first. The loose end follows the stroke with a delay
    // and swings around the same side of the face when the renderer mirrors it.
    let tip = item == .santa ? (7.2 + 0.72 * sin(phase - 0.42)) * side + turn : 0
    let trail = item == .santa ? (9.4 + 0.83 * sin(phase - 1.14)) * side + 7 * swim.slip : 0
    let bob = item == .santa ? 1.22 * swim.power * sin(phase - 1.64) - 0.6 * pose.sweep : 0
    for j in rows.indices {
      let spread = Double(rows[j]) * width
      var height = Double(j) * scale
      let lean: Double
      switch item {
      case .beanie:
        lean = 2.8 * Double(j) / length * side
      case .sailor:
        lean = (j < 3 ? -2.6 : 0.6) * side
      case .santa where j < 18:
        let u = Double(j) / length
        lean = tip * u * u
      case .santa where j < 36:
        let u = Double(j - 17) / 18
        lean = tip + trail * u * (2 - u)
        height = (length - (8.5 - bob) * u * u) * scale
      case .santa:
        lean = tip + trail
        height = (7 + bob) * scale + Double(j - 39)
      default:
        lean = 0
      }
      let cx = x0 + lean
      let cy = y0 - height * tilt
      let left = max(0, Int(ceil(cx - spread)))
      let right = min(Int(W) - 1, Int(floor(cx + spread)))
      guard left <= right else { continue }
      for x in left...right {
        let dx = Double(x) - cx
        let section = depth * sqrt(max(0, spread * spread - dx * dx))
        let y = cy + slope * (item == .santa ? dx : Double(x) - x0)
        let first = max(0, Int((y - section).rounded()))
        let last = min(Int(H) - 1, Int((y + section).rounded()))
        guard first <= last else { continue }
        let edge = spread - abs(dx)
        let paint: Pixel
        let fabric: Pixel
        switch item {
        case .sailor:
          paint = sailor(j, dx, edge, badgeSide)
          fabric = j < 7 ? 0x162342 : j < 10 ? 0xbcd2e1 : 0xfffdf4
        case .beanie:
          paint = coral(j, dx, edge, badgeSide)
          fabric = j >= 12 ? 0xffefd1 : j <= 5 ? 0xa5324b : 0xf7675c
        case .santa:
          paint = santa(j, dx, edge, badgeSide)
          fabric = j <= 4 || j >= 36 ? 0xfffbeb : 0xe82939
        case .crown:
          paint = crown(j, dx / width, badgeSide)
          if paint == 0 { continue }
          fabric = j < 6 ? 0xffc637 : 0xcc7220
        case .straw:
          paint = straw(j, dx, edge, badgeSide)
          fabric = j < 4 ? 0xf3bb56 : j < 7 ? 0xca2431 : 0xffd377
        default: continue
        }
        let color = blend > 0 ? whaleMix(paint, fabric, blend) : paint
        for row in first...last {
          let index = row * Int(W) + x
          // On the far side of a roll the eye passes in front of the brim.
          if eyeColor(pixels[index] & 0xffffff) { continue }
          pixels[index] = 0xff00_0000 | color
        }
      }
    }
  }

  private func sailor(_ row: Int, _ x: Double, _ edge: Double, _ side: Double) -> Pixel {
    if edge < 1 || row == 0 || row == 13 { return 0x0d1931 }
    let light = x * side
    if row <= 2 {
      if row == 1 && edge > 2 { return 0xffc354 }
      return light < -5 ? 0x36547b : 0x152744
    }
    if row <= 6 {
      // Gold anchor and the two buttons that secure the chin strap.
      let badge = Int(abs(x + 4.5 * side).rounded())
      if badge == 0 || (row == 5 && badge == 1) || (row == 4 && badge == 2)
        || (row == 3 && badge == 1) || (row == 5 && edge < 2.1)
      {
        return row > 4 ? 0xffed99 : 0xfdb43e
      }
      return row == 6 ? 0x364978 : 0x162342
    }
    if row == 7 { return light < -1 ? 0xd1e4eb : 0x9ab1c9 }
    if edge < 2 || light > 6 { return 0xbcd2e1 }
    if row == 8 || light > 3 { return 0xdfeef2 }
    return 0xfffdf4
  }

  private func coral(_ row: Int, _ x: Double, _ edge: Double, _ side: Double) -> Pixel {
    if edge < 1 || row == 0 || row == 16 { return 0x591f3b }
    let light = x * side
    if row >= 12 {
      if row == 12 || light > 0.8 { return 0xffb48b }
      return row == 14 && light < 0 ? 0xffffff : 0xffefd1
    }
    let rib = Int(abs(x + 1.5 * side).rounded()) % 3 == 0
    if row < 5 {
      if abs(x + 4.5 * side) < 2 && row <= 3 { return row == 2 ? 0xffcb72 : 0xffefcc }
      if row == 4 { return 0xff9b78 }
      return rib || light > 6 ? 0xbc3752 : 0xff635b
    }
    if row == 5 { return 0x982a50 }
    if edge < 2 || light > 4 { return 0xc53952 }
    if rib { return 0xe94d56 }
    if row % 2 == 0 && Int(abs(x).rounded()) % 3 == 0 { return 0xffb185 }
    return row > 8 || light < -2 ? 0xff9a75 : 0xff775e
  }

  private func santa(_ row: Int, _ x: Double, _ edge: Double, _ side: Double) -> Pixel {
    let light = x * side
    if row <= 4 || row >= 36 {
      if edge < 1 || row == 0 || row == 36 || row == 42 { return 0x42182d }
      if edge < 1.8 || row == 1 || row == 37 { return 0xb5cadb }
      let tuft = Int(abs(x + 1.4 * side).rounded()) % 5
      if (row == 4 && tuft == 0) || (row == 2 && tuft == 2) || light > 6 {
        return 0xe0e9ee
      }
      return 0xfffdf1
    }
    if edge < 1 || row == 17 { return 0x69102e }
    if row == 5 || light > 3.2 || (row > 17 && light < -0.5) { return 0xaf172f }
    if light < -1.5 && edge < 3.2 { return 0xff6652 }
    return row > 17 ? 0xcd1b32 : 0xed2639
  }

  private func crown(_ row: Int, _ x: Double, _ side: Double) -> Pixel {
    let dx = abs(x)
    let height = 15 - min(dx * 1.62, 3 + abs(dx - 9.4) * 1.55)
    if Double(row) > height { return 0 }
    if row == 0 || dx > 9.7 || height - Double(row) < 1 { return 0x633326 }
    if row == 1 || row == 6 { return 0xffe781 }
    let gem = abs(x + 1.6 * side)
    if gem + abs(Double(row - 4)) < 2.65 {
      return row == 5 ? 0xffaf98 : row == 3 ? 0xae153b : 0xf33154
    }
    if abs(gem - 6.7) + abs(Double(row - 4)) < 1.7 {
      return row >= 4 ? 0x77fbee : 0x058994
    }
    if row == 2 || height - Double(row) < 2 { return 0xcf6c1a }
    if dx < 1.5 || (row >= 7 && dx > 7.8) { return 0xfff6be }
    return x * side > 3 ? 0xf1a41b : 0xffca29
  }

  private func straw(_ row: Int, _ x: Double, _ edge: Double, _ side: Double) -> Pixel {
    if row == 0 || edge < 1 || row == 13 { return 0x633028 }
    if row >= 4 && row <= 6 {
      return row == 4 ? 0x911c27 : x * side > 4 ? 0xc52b2c : 0xf54930
    }
    if row == 1 || row == 7 { return 0xb96427 }
    let stitch = Int(abs(x + side * 1.8).rounded()) + row * 2
    if stitch % 4 == 0 || x * side > 6 { return 0xe69739 }
    return row == 3 || stitch % 4 == 1 ? 0xffe496 : 0xffc455
  }
}
