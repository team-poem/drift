import AppKit

let learnedMoves: [(level: Int, name: String)] = [
  (3, "Bubble ring"), (7, "Tail slap"), (12, "Belly roll"), (18, "Orbit pointer"),
  (25, "Twisting breach"), (30, "Fish parade"), (40, "Whale song ♫"), (50, "Calf duet"),
]

func buddySprite(_ index: Int, phase: Double, right: Bool) -> CGImage {
  buddySprite(index, phase: phase, heading: right ? 1 : -1)
}

func buddySprite(_ index: Int, phase: Double, heading: Double) -> CGImage {
  let width = Int(BuddyWidth)
  let height = Int(BuddyHeight)
  var buf = [Pixel](repeating: 0, count: width * height)
  drawTurningBuddy(&buf, Int32(index), phase, heading)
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
  var moveList: [(level: Int, name: String)] {
    var list = learnedMoves
    if kind != 0 { list[4].name = signatureName(kind) + " · Encore" }
    if kind >= 4 {
      list[6].name = "Bubble trail"
      list[7].name = "Pup duet"
    }
    return list
  }
  func performMove(_ number: Int) {
    guard
      growing && (1...learnedMoves.count).contains(number)
        && journey.whale.level >= learnedMoves[number - 1].level
    else { return }
    if number == 7 && kind < 4 { sing() }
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
    guard trick != 8 && trick != 3 && !holding else { return }
    if chasing { cancelPlay() }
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
  var trickDuration: Double {
    [
      0.0, 2.7, 1.8, bellyRollDuration(Int32(kind)), 4.2, max(3, signatureDuration(kind)), 6.0, 3.0,
      max(4.2, 0.8 + signatureDuration(kind)), max(4.2, signatureDuration(kind) + 0.38),
    ][trick]
  }

  func moveStep(
    _ t: Double, _ p: inout CGPoint, _ pose: inout Breach, _ mouse: CGPoint, _ opacity: inout Double
  ) {
    let age = t - trickStart
    let duration = trickDuration
    let u = min(1, age / duration)
    let q = sin(.pi * u)
    let sign = swimmingPose.heading
    let area = displays[screen(at: p)].safe
    switch trick {
    case 1, 7:
      pitch += sign * q * 0.34
      p.y += 8 * q
    case 2:
      let beat = tailBeat(Int32(kind), u)
      pose.weight = beat.weight
      pose.roll = beat.roll
      pose.flex = beat.flex
      pose.kick = beat.kick
      pose.sweep = beat.sweep
      pitch = pitch * (1 - beat.weight) + sign * beat.pitch
      p.y += limitLift(-chestPivot(beat.pitch, scale, u),
                       area.maxY - p.y - 36 * scale, p.y - area.minY - 30 * scale)
    case 3:
      pitch += sign * bellyRoll(Int32(kind), u, quietPod ? 1 : 0).pitch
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
        trigger(4, manual: false)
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
    if t < sparkUntil && deadline == 0 && inputIdle && !resting {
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
      let u = trick == 2 ? (age - 1.07) * 1.8 : age * 0.49
      guard u >= 0 else { return }
      for i in 0..<22 {
        let angle = 2 * Double.pi * Double(i) / 22
        let radius = 4 + 11 * u
        let offset = trick == 2 ? 85.0 : 27.0
        let x = Int32(offset + radius * cos(angle))
        let y = Int32((trick == 2 ? 44.0 : 23.0) - 23 * u + 0.54 * radius * sin(angle))
        dot(pixels, x, y, 0xcaffff)
        if i % 3 == 0 { dot(pixels, x + 1, y, 0x6ecede) }
      }
    }
    if trick == 6 {
      for i in 0...4 { fish(pixels, Int32(9 + 18 * i), Int32(10 + 4 * sin(t * 5 + Double(i)))) }
    }
  }
  func updateCompany(_ image: CGRect, _ t: Double, _ elapsed: Double, _ dt: Double, clear: Bool = true) {
    let duet = growing && trick == 9
    var invited: Int32 = growing && (partner >= 0 || duet) ? 128 : 0
    if growing && invited == 0 {
      for (slot, id) in Journey.discoveryOrder.enumerated() where journey.equippedCompanions.contains(id) {
        invited |= 1 << slot
      }
    }
    let available = clear && inputIdle && deadline == 0
    partyGather(&party, invited, available ? 1 : 0, duet && deadline == 0 ? 1 : 0, dt)
    let arrivals = schoolArrivals(&party, available && !duet ? invited : 0)
    if arrivals != 0 {
      journey.rememberSwim(arrivals, partner: partner)
      for slot in 0...7 where arrivals & (1 << slot) != 0 {
        schoolVisit(&party, Int32(slot), Int32(clamping: journey.visitDays(slot, partner: partner)))
      }
    }
    let cruise = available && !quietPod && game == 0 && trick == 0 && !holding
      && ambient.active == 0 && ocean.breathing == 0 && look < 0.05
    schoolStep(&socialSwim, &party, oceanTemper(lookState.seed), swimmingPose.heading, dt, cruise ? 1 : 0)
    if growing && partner >= 0 && party.mask & 128 != 0 {
      let other = journey.pod[partner]
      let leads = other.stage == journey.whale.stage ? partner < journey.active : other.stage > journey.whale.stage
      schoolLesson(&socialSwim, &party, leads ? 1 : 0, cruise && !swimmingPose.turning ? 1 : 0)
    }
    guard growing, party.mask != 0 else {
      if companionImage != nil { companionImage = nil }
      if !guideSwimmers.isEmpty { guideSwimmers.removeAll() }
      return
    }
    let visitors = party.mask & 127
    // Reuse the list for every frame between arrivals.
    if visitors != visibleSlots {
      visibleSlots = visitors
      visitingFriends = Journey.discoveryOrder.enumerated().compactMap {
        visitors & (1 << $0.offset) != 0 ? $0.element : nil
      }
    }
    updateBuddy(image, t, elapsed, ids: visitingFriends, includePartner: party.mask & invited & 128 != 0)
  }

  func updateBuddy(_ image: CGRect, _ t: Double, _ elapsed: Double, ids: [Int]? = nil,
                   includePartner: Bool = true) {
    guard growing else {
      companionImage = nil
      guideSwimmers.removeAll()
      return
    }
    let move = SchoolMove(self, at: t, elapsed: elapsed)
    if includePartner && (partner >= 0 || trick == 9) {
      updatePartner(image, at: t, move: move, other: partner)
    } else {
      companionImage = nil
    }
    updateGuideSwimmers(image, at: t, move: move, ids: ids ?? journey.equippedCompanions)
  }

  private func updatePartner(_ image: CGRect, at t: Double, move: SchoolMove, other: Int) {
    let w = other >= 0 ? journey.pod[other] : journey.whale
    let first = companionImage == nil || t < companionTime || t - companionTime > 0.45
    let dt = first ? 0 : t - companionTime
    companionTime = t
    if first {
      companionPose = swimmingPose
      companionPhase = -1.3
    }
    let blend = 1 - exp(-dt * 7)
    companionPose.yaw += (swimmingPose.yaw - companionPose.yaw) * blend
    companionPose.slip = swimmingPose.slip
    let right = companionPose.facingRight
    let leap = !quietPod && (game == 4 || game == 2)
    var echo = Breach()
    if leap {
      let progress = move.echo(after: 0.065)
      echo = actionPose(
        w.species, progress * actionDuration(w.species, game == 4), turnSign, game == 4)
    }
    let response = move.response(after: 0.09)
    let heading = companionPose.heading
    var aim = 0.72 * limit(pitch, -0.6, 0.6)
    if leap {
      let up = actionHeight(w.species, game == 4) >= 0 ? 1.0 : -1.0
      aim = aim * (1 - echo.weight) + heading * up * echo.pitch
    } else if !quietPod {
      aim += (0.4 * response.tilt + socialSwim.echoTilt) * heading
    }
    companionPitch += (aim - companionPitch) * (first ? 1 : 1 - exp(-dt * 16))
    let age = t - start + 1.7 - party.slowTime
    let active = leap || trick == 3 || swimmingPose.turning || companionPose.bank > 0.01
    let interval = quietPod ? 0.11 : active || game == 5 ? 0.015 : 0.032
    if first || t - companionAt >= interval || right != companionFacing {
      let dt = first ? 0 : limit(t - companionAt, 0, 0.20)
      companionAt = t
      companionFacing = right
      let stage = other < 0 ? 0 : w.stage
      companionPose.beat(age: age, dt: dt, species: w.species, load: react ? load : 0,
                         stage: stage, reduced: quietPod)
      companionPose.follow(angle: swimmingPose.inclination, dt: dt)
      let frequency =
        ageTempo(stage) * companionPose.cadence * (react ? 1.2 + 7.8 * load : 2) * sqrt(rate)
      // Hold at least eight samples per cycle at the companion's lower refresh rate.
      companionPhase += min(.pi / 4, dt * frequency * (1 - 0.78 * waterEase(party.rest)))
      let buffer = UnsafeMutablePointer<Pixel>.allocate(capacity: Int(W * H))
      defer { buffer.deallocate() }
      let stroke = strokePhase(Int32(w.species), companionPhase + socialSwim.echoBeat,
                               quietPod ? 0 : 1 - echo.weight)
      var style = companionPose.articulatedStyle(stroke, &echo)
      if !leap && trick == 3 && !quietPod {
        let roll = bellyRoll(Int32(w.species), move.echo(after: 0.08), 0)
        applyBellyRoll(roll, &echo.roll, &echo.sweep, &style.pressure, &style.power, &style.fin)
      }
      drawLifeWhale(
        buffer, stroke, 0, -1, Int32(skin), 0, Int32(w.species), echo,
        style, Int32(stage), Int32(w.route), w.seed, 0, w.markingProgress.count)
      if other >= 0 {
        dressSwimmer(
          buffer, kind: w.species, stage: stage, style: style, pose: echo,
          hat: w.hat, dye: w.dye, phase: stroke)
      }
      if right {
        for y in 0..<60 {
          let row = UnsafeMutableBufferPointer(start: buffer.advanced(by: y * 112), count: 112)
          for i in 0..<56 { row.swapAt(i, 111 - i) }
        }
      }
      companionImage = bitmap(buffer)
    }
    let width = limit(image.width * 0.54, 42, 82)
    let height = width * 60 / 112
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    let beat = quietPod ? 0 : 0.46 * companionPose.heave(age, companionPhase)
    let arc = quietPod ? 0 : 0.16 * sin(age * 0.83) + 0.30 * response.arc
    let trail = -(0.32 + arc) * image.width * heading
    let gap = 0.38 * (image.height + height) + 5 - beat
    let lean = quietPod ? 0 : limit(pitch, -1.4, 1.4)
    let x = image.midX + trail * cos(lean) + gap * sin(lean)
    let y = image.midY + trail * sin(lean) - gap * cos(lean)
    let center = nearWhale(
      CGPoint(x: x, y: y), body: image,
      size: swimmerBounds(rect, companionPitch).size)
    companionBox = rect.offsetBy(dx: center.x - width / 2, dy: center.y - height / 2)
  }
}
