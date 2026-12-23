import CoreGraphics
import Foundation

// The sprite faces left. Keep these pixels upright while the body pitches.
// Coordinates are relative to the swimmer's centre, with positive y down.
private struct Water {
  static let width = 224, height = 160
  let pixels: UnsafeMutableBufferPointer<Pixel>
  static let shine: Pixel = 0xedffff
  static let foam: Pixel = 0x9deafa
  static let blue: Pixel = 0x4abadd
  static let mint: Pixel = 0x71ebd9

  func mark(_ x: Double, _ y: Double, _ color: Pixel, _ opacity: Double) {
    guard opacity > 0.01 else { return }
    let i = Int(x.rounded()) + Self.width / 2
    let j = Int(y.rounded()) + Self.height / 2
    guard i >= 0, i < Self.width, j >= 0, j < Self.height else { return }
    let index = j * Self.width + i
    let a = Pixel(min(1, opacity) * 255)
    guard a >= pixels[index] >> 24 else { return }
    let r = ((color >> 16) & 255) * a / 255
    let g = ((color >> 8) & 255) * a / 255
    let b = (color & 255) * a / 255
    pixels[index] = (a << 24) | (r << 16) | (g << 8) | b
  }

  func bead(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double) {
    guard alpha > 0 else { return }
    if radius < 1 {
      mark(x, y, Self.shine, alpha)
      return
    }
    let steps = Int(radius * 7)
    for i in 0..<steps {
      let a = 2 * Double.pi * Double(i) / Double(steps)
      let c = sin(a) + cos(a)
      mark(
        x + radius * cos(a), y + radius * sin(a),
        c < -0.72 ? Self.shine : c > 0 ? Self.blue : Self.foam, alpha * (0.82 - 0.16 * c))
    }
    if radius > 2.2 { mark(x - 1, y - 1, Self.shine, 0.8 * alpha) }
  }

  func glint(_ x: Double, _ y: Double, _ color: Pixel, _ a: Double) {
    mark(x, y, Self.shine, a)
    for sign in [-1.0, 1.0] {
      mark(x + sign, y, color, 0.85 * a)
      mark(x, y + sign, color, a)
      mark(x, y + 2 * sign, color, 0.47 * a)
    }
  }

  // Two travelling crests fed by the same stroke, with detached beads at
  // the top of each arc. Narrower crests follow a breaching whale's tail.
  func spray(_ t: Double, x: Double, y: Double, size: Double, ripples: Bool = true) {
    guard t >= 0 && t <= 1.04 else { return }
    for side in [-1.0, 1.0] {
      // Successive sheets leave the same spot with decreasing pressure.
      // Each jet breaks into droplets after gravity bends it back down.
      for band in 0..<4 {
        let power = 228 - 24 * Double(band)
        for i in 0..<147 {
          let q = Double(i) * 0.0045
          let emitted = t - q - 0.023 * Double(band)
          guard emitted >= 0 && emitted <= 0.47 else { continue }
          let h = (power - 101 * emitted - 307 * q) * q
          guard h > 0 else { continue }
          let px = x + side * (q * (73 + 19 * Double(band)) + Double(band) * 3) * size
          let py = y - h * size
          let a = (1 - betweenB(emitted, 0.12, 0.47)) * (1 - betweenB(q, 0.16, 0.49))
          mark(px, py, band % 2 == 0 ? Self.foam : Self.blue, a)
          if i % 9 < 7 { mark(px - side, py, Self.shine, a * 0.83) }
          mark(px + side, py, Self.blue, a * 0.58)
        }
      }
      for i in 0..<36 {
        let age = t - 0.015 * Double(i % 9)
        guard age > 0 else { continue }
        let band = Double(i / 9)
        let lift = 265 - 29 * band + 13 * sin(Double(i) * 5.61 + side)
        let speed = 64 + 19 * band + 11 * cos(Double(i) * 2.4 + side)
        for j in 0..<6 {
          let q = age - Double(j) * 0.014
          let h = q * (lift - 307 * q)
          guard q > 0 && h >= 0 else { break }
          let dx = (speed * q + 0.75 * Double(i % 9)) * size
          let px = x + side * dx
          let py = y - h * size
          let a = (1 - betweenB(t, 0.43, 1.03)) * (1 - Double(j) * 0.14)
          let tint = j == 0 ? Self.shine : i % 2 == 0 ? Self.foam : Self.blue
          mark(px, py, tint, a)
          if i % 3 != 0 && j < 4 { mark(px + side, py, tint, a * 0.73) }
        }
      }
    }
    guard ripples else { return }
    for row in 0..<3 {
      let q = t - Double(row) * 0.088
      guard q > 0 else { continue }
      let radius = size * (10 + 86 * q)
      let fade = (1 - betweenB(q, 0.28, 0.87)) * (1 - betweenB(t, 0.82, 1.04))
      for i in 0..<160 {
        let angle = Double(i) * Double.pi / 80
        if sin(angle * 7 + Double(row)) < -0.52 { continue }
        let dx = radius * cos(angle)
        let dy = 0.115 * radius * sin(angle)
        mark(x + dx, y + dy + Double(row) * 1.7, row == 0 ? Self.shine : Self.blue, fade * 0.91)
      }
    }
  }

  // As the flukes disappear, the outer arcs spread and the inner ones
  // tighten. A trail of air peels off the diving tail.
  func vortex(_ u: Double, _ phase: Double) {
    let strength = betweenB(u, 0.17, 0.35) - betweenB(u, 0.51, 0.77)
    guard strength > 0 else { return }
    let sink = betweenB(u, 0.25, 0.57)
    let x = 11 + 24 * sink
    let y = 30 - 79 * sink
    for arm in 0..<4 {
      for i in 0..<220 {
        let q = Double(i) / 219
        let a = q * 4.18 - 19 * u + Double(arm) * Double.pi / 2
        let radius = (10 + 50 * q) * (0.45 + 0.73 * strength)
        let px = x + radius * cos(a)
        let py = y + 0.235 * radius * sin(a) + 28 * (1 - q) * (1 - q)
        let alpha = strength * (0.56 + 0.41 * sin(.pi * q))
        let c = arm.isMultiple(of: 2) ? Self.foam : Self.blue
        mark(px, py, c, alpha)
        if i % 41 == 0 { bead(px, py, 1.55, alpha) }
        mark(px + 1, py + 1, Self.blue, 0.45 * alpha)
        if sin(17 * q + Double(arm)) > 0.42 {
          mark(px, py - 1, Self.shine, alpha * 0.85)
        }
      }
    }
    for i in 0..<28 {
      let q = (u - 0.20 - Double(i) * 0.012) / 0.26
      guard q > 0 && q < 1 else { continue }
      let a = 2 * Double(i) + 7 * q
      let r = 28 + 28 * q
      bead(
        x * 0.6 + r * cos(a), 14 - 68 * q + 6 * sin(a + sin(phase) * 0.15),
        0.77 + Double(i % 4) * 0.68, strength * sin(.pi * q))
    }
  }

  func bubbles(_ u: Double) {
    let ring = BubbleRing(u)
    ring.trace { x, y, c, a, _ in self.mark(x, y, c, a) }
    for i in 0..<36 {
      let q = (u - 0.12 - Double(i) * 0.015) / 0.30
      guard q > 0 && q < 1 else { continue }
      let theta = Double(i) * 2.4 + 4 * q
      let x = ring.x + 17 * cos(theta) + q * 5
      let y = ring.y + 33 * sin(theta - 4 * q) - 16 * q
      bead(x, y, 1.08 + Double(i % 5) * 0.8, 0.92 * sin(.pi * q))
    }
  }

  // Small baitfish scatter in different directions. The central fish
  // reaches the open jaw while the other two escape past the dorsal fin.
  func hunt(_ t: Double, _ pitch: Double) {
    let gather = betweenB(t, 0.06, 0.36)
    guard gather > 0 && t < 1.69 else { return }
    let jawX = -48 * cos(pitch) - 4 * sin(pitch)
    let jawY = -48 * sin(pitch) + 4 * cos(pitch)
    for fish in -1...1 {
      let main = fish == 0
      let turn = betweenB(t, 0.44, 1.17)
      let trail = 1 - betweenB(t, main ? 0.79 : 1.05, main ? 0.88 : 1.50)
      guard trail > 0 else { continue }
      let rush = betweenB(t, 0.23, 0.85)
      let sx = -91 + 6 * Double(fish)
      let sy = -41 + 14 * Double(fish)
      let x = main ? sx + (jawX - sx) * rush : sx + turn * (118 + 36 * Double(fish))
      let y =
        main ? sy + (jawY - sy) * rush : sy + turn * (53 + 31 * Double(fish)) - 13 * sin(.pi * turn)
      let alpha = gather * trail
      for j in -8...9 {
        let n = Double(j)
        let h = [0, 1, 2, 3, 3, 3, 4, 4, 3, 3, 2, 2, 1, 0, 1, 2, 3, 4][j + 8]
        let offset = j > 3 ? sin(t * 20 + Double(fish)) * Double(j - 3) * 0.45 : 0
        for row in -h...h {
          if j == 9 && abs(row) < 2 { continue }
          let light = row < 0 ? Pixel(0xf99254) : 0xffd679
          let silver = row < 0 ? Self.blue : Self.foam
          let c = row == 0 ? Self.shine : main ? light : silver
          mark(x + n, y + Double(row) + offset, c, alpha)
        }
      }
      mark(x - 4, y - 1, 0x0c2034, alpha)
      mark(x - 5, y - 1, 0x0c2034, alpha)
      mark(x - 4, y, 0x0c2034, alpha)
    }
    let snap = pulseB(t, 0.78, 0.91, 1.21)
    for i in 0..<10 {
      let a = Double(i) * Double.pi / 5
      let d = 10 + 25 * betweenB(t, 0.79, 1.27)
      let x = jawX + d * cos(a)
      let y = jawY + d * sin(a)
      if i % 3 == 0 { glint(x, y, 0xffd18a, snap) } else { mark(x, y, Self.foam, snap) }
    }
    // The wake trails the thrust, following the tangent of the launch.
    let fade = pulseB(t, 0.47, 0.64, 1.04)
    for i in 0..<26 {
      let distance = 39 + Double((i * 31) % 28)
      let spread = Double((i * 7) % 32) - 16
      for j in 0..<8 {
        let d = distance + Double(j) * 1.5
        mark(
          d * cos(pitch) - spread * sin(pitch), d * sin(pitch) + spread * cos(pitch),
          i % 2 == 0 ? Self.blue : Self.foam, fade * (0.86 - Double(j) * 0.1))
      }
    }
  }

  func filter(_ u: Double, _ pitch: Double, _ phase: Double) {
    let strength = betweenB(u, 0.02, 0.20) - betweenB(u, 0.79, 0.98)
    guard strength > 0 else { return }
    // Two ribbons trail behind the gills. The leading edge of each passes
    // under the body and reappears beyond the tip of the caudal fin.
    for stream in 0..<4 {
      let sign = stream % 2 == 0 ? -1.0 : 1.0
      for i in 0..<131 {
        let q = Double(i) / 130
        let wave = 7.2 * q - phase + Double(stream)
        let x = -34 + q * 137
        let y = sign * (20 + Double(stream / 2) * 6) + 6 * sin(wave) - pitch * 22
        let a = strength * sin(.pi * q) * (0.62 + 0.26 * cos(wave * 1.6))
        if sin(wave * 2.3) > 0.04 { mark(x, y, stream < 2 ? Self.mint : Self.blue, a) }
        if i % 19 == 0 { bead(x, y, 1.37, a) }
      }
    }
    // Interleave three bands of plankton. They converge on the open mouth,
    // with the last few pixels hidden inside the silhouette.
    let px = -50 * cos(pitch) - 4 * sin(pitch)
    let py = -50 * sin(pitch) + 4 * cos(pitch)
    for i in 0..<105 {
      let age = (u - 0.05 - Double(i) * 0.00665) / 0.21
      guard age > 0 && age < 1 else { continue }
      let q = 1 - age * age
      let across = Double((i * 43) % 83) - 41
      let offset = sin(7 * age + Double(i)) * 6 * q
      let x = px + (-104 - px) * q + offset
      let y = py + (across - py) * q + offset
      let c: Pixel = i % 3 == 0 ? 0xffcd70 : i % 3 == 1 ? Self.mint : 0xfda47d
      let alpha = strength * betweenB(age, 0, 0.18) * (0.83 + 0.16 * sin(phase * 2 + Double(i)))
      if i % 5 == 0 {
        glint(x, y, c, alpha)
      } else {
        mark(x, y, c, alpha)
        mark(x + 1, y, c, alpha)
        mark(x, y - 1, Self.shine, alpha * 0.73)
      }
    }
  }
}

// Project a vertical ring as an ellipse. Its near rim also crosses the body
// in the 112×60 sprite, so the swimmer visibly passes through the opening.
struct BubbleRing {
  let x: Double, y: Double, radius: Double, alpha: Double, time: Double
  init(_ u: Double) {
    x = -72 + 154 * Swimming.sweep((u - 0.11) / 0.73)
    y = -18 + 24 * betweenB(u, 0.14, 0.4) - 29 * betweenB(u, 0.46, 0.84)
    radius = 13 + 24 * betweenB(u, 0.03, 0.33) + 7 * betweenB(u, 0.55, 0.84)
    alpha = betweenB(u, 0.025, 0.21) - betweenB(u, 0.66, 0.9)
    time = u
  }
  func trace(_ draw: (Double, Double, Pixel, Double, Bool) -> Void) {
    guard alpha > 0 else { return }
    for i in 0..<196 {
      let a = Double(i) * Double.pi / 98
      let ripple = sin(6 * a - 14 * time)
      let px = x + radius * (0.47 * cos(a) - 0.17 * sin(a)) + ripple
      let py = y + (radius + ripple) * sin(a)
      let c: Pixel = cos(a * 7 + 11 * time) > 0 ? 0xefffff : 0x83deff
      let near = cos(a) > 0
      draw(px, py, c, alpha, near)
      if i % 11 < 7 { draw(px + 1, py - 1, 0x79d6f4, alpha * 0.69, near) }
    }
  }
}

func signatureArt(_ kind: Int, _ elapsed: Double, _ phase: Double) -> CGImage? {
  guard (0..<6).contains(kind), elapsed > 0, elapsed < signatureDuration(kind) else { return nil }
  let u = elapsed / signatureDuration(kind)
  switch kind {
  case 0: guard elapsed > 0.41 && u < 0.69 else { return nil }
  case 1:
    guard elapsed > 0.13 && elapsed < 2.91 else {
      return nil
    }
  case 2: guard u > 0.17 && u < 0.77 else { return nil }
  case 3: guard u > 0.025 && u < 0.95 else { return nil }
  case 4: guard elapsed > 0.06 && elapsed < 1.70 else { return nil }
  default: guard u > 0.02 && u < 0.98 else { return nil }
  }
  let width = Water.width
  let height = Water.height
  let pose = signaturePose(kind, elapsed, 1)
  var data = Data(count: width * height * 4)
  data.withUnsafeMutableBytes { raw in
    let water = Water(pixels: raw.bindMemory(to: Pixel.self))
    signatureWake(water.pixels.baseAddress, Int32(kind), u, kind == 2 ? -pose.pitch : pose.pitch)
    switch kind {
    case 0:
      water.spray(elapsed - 0.41, x: 23, y: 36 + 24 * max(0, pose.lift), size: 0.64, ripples: false)
    case 1:
      water.spray(elapsed - 0.13, x: 21, y: 30 + 30 * max(0, pose.lift), size: 0.52, ripples: false)
      water.spray(elapsed - 1.87, x: 22, y: 28 + 52 * pose.lift, size: 1.00)
    case 2: water.vortex(u, phase)
    case 3: water.bubbles(u)
    case 4: water.hunt(elapsed, pose.pitch)
    default: water.filter(u, pose.pitch, phase)
    }
  }
  guard let provider = CGDataProvider(data: data as CFData) else { return nil }
  return CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: [
      .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
    ],
    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
}
