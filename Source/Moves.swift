import AppKit

let learnedMoves: [(level: Int, name: String)] = [
  (3, "Bubble ring"), (7, "Tail slap"), (12, "Belly roll"), (18, "Orbit pointer"),
  (25, "Twisting breach"), (30, "Fish parade"), (40, "Whale song ♫"), (50, "Calf duet"),
]

func buddySprite(_ index: Int, phase: Double, right: Bool) -> CGImage {
  let width = Int(BuddyWidth)
  let height = Int(BuddyHeight)
  var buf = [Pixel](repeating: 0, count: width * height)
  drawBuddy(&buf, Int32(index), phase)
  if right {
    for y in 0..<height {
      for x in 0..<width / 2 { buf.swapAt(y * width + x, y * width + width - 1 - x) }
    }
  }
  let data = buf.withUnsafeBytes { Data($0) }
  return CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: [
      .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
    ], provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false,
    intent: .defaultIntent)!
}
func buddyIcon(_ index: Int) -> NSImage {
  NSImage(cgImage: buddySprite(index, phase: 0, right: false), size: CGSize(width: 40, height: 28))
}

extension SwiftWhale {
  func performMove(_ number: Int) {
    guard
      growing && (1...learnedMoves.count).contains(number)
        && journey.whale.level >= learnedMoves[number - 1].level
    else { return }
    if number == 7 { sing() }
    if !swimming {
      recall()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
        if let self = self, self.swimming && self.growing { self.startMove(number) }
      }
    } else {
      startMove(number)
    }
  }
  private func startMove(_ number: Int) {
    guard trick != 8 && !holding else { return }
    if game == 3 { trigger(3) }
    if game != 0 { return }
    trick = number == 8 ? 9 : number
    orbitTarget = positionNow
    trickStart = now()
    if number == 5 || number == 8 {
      turnSign = -1
      trigger(4)
    } else {
      reward { $0.play() }
    }
  }
  func moveStep(
    _ t: Double, _ p: inout CGPoint, _ pose: inout Breach, _ mouse: CGPoint, _ opacity: inout Double
  ) {
    let age = t - trickStart
    let duration = [0.0, 2.7, 1.8, 2.4, 4.2, 3.0, 6.0, 3.0, 4.2, 4.2][trick]
    let u = min(1, age / duration)
    let q = sin(.pi * u)
    let sign = swimmingPose.heading
    let area = displays[screen(at: p)].safe
    switch trick {
    case 1, 7:
      pitch += sign * q * 0.34
      p.y += 8 * q
    case 2:
      let slap = pulseB(u, 0.06, 0.37, 0.56)
      pose.flex -= 0.69 * slap
      pitch -= sign * 0.44 * slap
      pose.kick += pulseB(u, 0.41, 0.56, 0.75)
    case 3:
      pose.roll = sin(2 * .pi * smooth(u)) * 0.83
      pose.sweep = q
      pitch += sign * 0.15 * sin(2 * .pi * u)
    case 4:
      if area.contains(mouse) {
        let dx = mouse.x - orbitTarget.x
        let dy = mouse.y - orbitTarget.y
        let weight = min(1, 15 / max(1, hypot(dx, dy)))
        orbitTarget.x += weight * dx
        orbitTarget.y += weight * dy
      }
      let theta = 2 * Double.pi * smooth(u)
      let x = limit(orbitTarget.x + 82 * cos(theta), area.minX + 56 * scale, area.maxX - 56 * scale)
      let y = limit(orbitTarget.y + 63 * sin(theta), area.minY + 37 * scale, area.maxY - 37 * scale)
      let blend = smooth(u / 0.28) * smooth((1 - u) / 0.28)
      p.x += (x - p.x) * blend
      p.y += (y - p.y) * blend
      pitch += 0.4 * sign * cos(theta) * blend
    case 5:
      pose.roll += 0.32 * q * sin(4 * .pi * u)
    case 8:
      // Switch silhouettes at the lowest point, then surface with a breach.
      let dive = pulseB(age, 0, 0.8, 1.48)
      p.y -= dive * min(40 * scale, max(0, p.y - area.minY - 20 * scale))
      opacity *= 1 - dive * 0.96
      if age >= 0.8 && !evolutionSurfaced {
        evolutionSurfaced = true
        lookState = growthLook
        updateSize()
        settings?.updatePreview()
        sample()
        scale = target
        turnSign = 1
        trigger(4)
      }
    default: break
    }
    if u >= 1 { trick = 0 }
  }

  // A short two-note call synthesized on demand. No audio device access during idle swimming.
  func sing() {
    let rate = 22050
    let n = rate * 3
    var data = Data()
    func word<T: FixedWidthInteger>(_ value: T) {
      var v = value.littleEndian
      withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }
    data.append(contentsOf: "RIFF".utf8)
    word(UInt32(n * 2 + 36))
    data.append(contentsOf: "WAVEfmt ".utf8)
    word(UInt32(16))
    word(UInt16(1))
    word(UInt16(1))
    word(UInt32(rate))
    word(UInt32(2 * rate))
    word(UInt16(2))
    word(UInt16(16))
    data.append(contentsOf: "data".utf8)
    word(UInt32(n * 2))
    var a = 0.0
    for i in 0..<n {
      let t = Double(i) / Double(rate)
      let u = t.truncatingRemainder(dividingBy: 1.5) / 1.5
      let hz = (t < 1.5 ? 205.0 : 147.0) + 76 * sin(u * 3.7) + 4 * sin(32 * t)
      a += 2 * Double.pi * hz / Double(rate)
      let amp = pow(sin(.pi * u), 2)
      word(Int16(5200 * amp * (sin(a) + 0.26 * sin(2 * a) + 0.09 * sin(3 * a))))
    }
    song?.stop()
    song = NSSound(data: data)
    song?.play()
  }

  func effects(_ t: Double) {
    let age = t - trickStart
    if t < sparkUntil {
      for i in 0..<10 {
        let a = Double(i) * 2.4
        let r = 13 + 24 * (1 - (sparkUntil - t) / 3)
        let x = Int32(46 + r * cos(a))
        let y = Int32(28 + 0.65 * r * sin(a))
        dot(pixels, x, y, 0xffefb4)
        if sin(t * 8 + a) > 0 {
          dot(pixels, x - 1, y, 0xa5fff9)
          dot(pixels, x + 1, y, 0xa5fff9)
          dot(pixels, x, y - 1, 0xa5fff9)
          dot(pixels, x, y + 1, 0xa5fff9)
        }
      }
    }
    if [1, 2, 7, 8].contains(trick) {
      let u = trick == 2 ? (age - 0.85) * 1.8 : age * 0.49
      guard u >= 0 else { return }
      for i in 0..<22 {
        let angle = 2 * Double.pi * Double(i) / 22
        let radius = 4 + 11 * u
        let offset = trick == 2 ? 85.0 : 27.0
        let x = Int32(offset + radius * cos(angle))
        let y = Int32(23 - 23 * u + 0.54 * radius * sin(angle))
        dot(pixels, x, y, 0xcaffff)
        if i % 3 == 0 { dot(pixels, x + 1, y, 0x6ecede) }
      }
    }
    if trick == 6 {
      for i in 0...4 { fish(pixels, Int32(9 + 18 * i), Int32(10 + 4 * sin(t * 5 + Double(i)))) }
    }
  }
  func updateBuddy(_ image: CGRect, _ t: Double, _ elapsed: Double) {
    guard growing else {
      companionImage = nil
      return
    }
    let other = partner
    let family = other >= 0 || trick == 9
    let index = journey.whale.companion
    guard family || index >= 0 else {
      companionImage = nil
      return
    }
    let right = swimmingPose.facingRight
    if companionImage == nil || t >= companionTimer || right != companionFacing {
      companionTimer = t + 0.11
      companionFacing = right
      if family {
        let w = other >= 0 ? journey.pod[other] : journey.whale
        let buffer = UnsafeMutablePointer<Pixel>.allocate(capacity: 112 * 60)
        defer { buffer.deallocate() }
        let stage = other < 0 ? 0 : w.stage
        drawLifeWhale(
          buffer, phase * 1.5 - 1.3, 0, -1, Int32(skin), 0, Int32(w.species), Breach(),
          SwimStyle(front: 0, slip: 0, power: 0.9, curl: 0, fin: 0), Int32(stage), Int32(w.route),
          w.seed, 0)
        if right {
          for y in 0..<60 {
            let row = UnsafeMutableBufferPointer(start: buffer.advanced(by: y * 112), count: 112)
            for i in 0..<56 { row.swapAt(i, 111 - i) }
          }
        }
        companionImage = bitmap(buffer)
      } else {
        companionImage = buddySprite(index, phase: t * 4, right: right)
      }
    }
    let w = family ? min(82, max(49, image.width * 0.54)) : 36
    let shift = (image.width * 0.48 + w * 0.40) * swimmingPose.heading
    var y = image.midY + 22 + sin(t * 2.2) * 4
    if family && (game == 4 || game == 2) {
      let main = breachPose(elapsed, game == 4 ? 1 : 0, turnSign)
      let follower = breachPose(max(0, elapsed - 0.38), game == 4 ? 1 : 0, turnSign)
      y += jumpHeight * (0.5 * follower.lift - main.lift)
    }
    let area = displays[screen(at: CGPoint(x: image.midX - shift, y: y))].safe
    y = limit(y, area.minY + 16, area.maxY - 20)
    let h = w * (family ? 60.0 / 112 : 0.7)
    companionBox = CGRect(x: image.midX - shift - w / 2, y: y - h / 2, width: w, height: h)
  }
}
