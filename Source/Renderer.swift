import AppKit
import QuartzCore

extension SwiftWhale {
  func paint(
    _ pose: Breach, leap: Bool, age: Double, time: Double, elapsed: Double, mouse: CGPoint,
    k: Double
  ) {

    var pose = pose
    let phase = strokePhase(Int32(kind), self.phase, quietPod ? 0 : 1 - pose.weight)
    var style = swimmingPose.articulatedStyle(phase, &pose)
    let gesture = ambient.frame
    let rhythm = ocean.frame
    var air = rhythm.air > 0 ? rhythm.air : (age - breath) / 1.45
    if !leap && trick == 0 {
      style.front += (1 - style.front) * rhythm.front
      style.fin += rhythm.fin
      style.curl += rhythm.curl
      style.nod += rhythm.nod
      style.power *= 1 + rhythm.power
      pose.roll += rhythm.roll
      pose.kick += rhythm.kick
      pose.sweep += rhythm.sweep
    }
    if ambient.active != 0 {
      style.front += (1 - style.front) * gesture.front
      style.slip += gesture.slip
      style.fin += gesture.fin
      style.power *= 1 + gesture.power
      style.curl += gesture.curl
      style.nod += gesture.nod
      air = gesture.breath > 0 ? gesture.breath : -1
    }
    let afterBite = time - bait.biteTime
    let bitten = afterBite >= 0 && afterBite < 0.52
    if !leap && trick == 0 && (chaseDrive > 0 || chaseReach > 0 || bitten) {
      let stroke = feedingStroke(
        Int32(kind), phase, chaseDrive, chaseReach, afterBite, style.front, style.power,
        quietPod ? 1 : 0)
      style.power += stroke.power
      style.curl += stroke.curl
      style.fin += stroke.fin
      style.nod += stroke.nod
      style.gape = stroke.gape
      pose.roll += stroke.roll
      pose.flex += stroke.flex
      pose.sweep += stroke.sweep
      pose.kick += stroke.kick
      if chasing || bitten { air = -1 }
    }
    if trick == 3 {
      let roll = bellyRoll(Int32(kind), (time - trickStart) / trickDuration, quietPod ? 1 : 0)
      applyBellyRoll(roll, &pose.roll, &pose.sweep, &style.pressure, &style.power, &style.fin)
    }
    drawMaskedWhale(
      pixels, phase, !growing && school && inputIdle && !quietPod && focus < 1 && deadline == 0 && pose.weight < 0.16 ? 1 : 0,
      leap || resting || kind >= 4 || !inputIdle || deadline != 0 || quietPod ? -1 : air,
      Int32(skin), react && !leap && !resting ? load : 0, Int32(kind), pose, style,
      Int32(lookState.stage), Int32(lookState.route), lookState.seed, lookState.accent, lookState.marks, &bodyMask)
    if growing, let state = lookState.market, state[Int(SeaSkin)] != 0 {
      seaMark(pixels, Int32(state[Int(SeaSkin)] - 1))
    }
    dressSwimmer(
      pixels, kind: kind, stage: lookState.stage, style: style, pose: pose,
      hat: lookState.hat, dye: lookState.dye, phase: phase)
    if growing, let state = lookState.market, state[Int(SeaOwned)] != 0 {
      seaPaintScene(
        pixels, state, quietPod ? 0 : phase, style.front, pose.roll,
        state[Int(SeaWater)] == 16 ? seaMonth() : 1,
        game == 4 && !quietPod ? 1 : 0,
        (game == 1 || time - bait.biteTime < 0.55) && !quietPod ? 1 : 0,
        deadline != 0 || !inputIdle ? 1 : 0, party.mask != 0 || showHabitatLife ? 1 : 0)
    }
    if showHabitatLife {
      drawVisitors(pixels, time: age, front: style.front)
    }
    sprayImage = nil
    if leap && game != 0 && ambient.muted == 0 && actionSplash(kind, game == 4)
      && impactSet && pose.impact < 0.80 {
      let w = Int(SW)
      let h = Int(SH)
      var data = Data(count: w * h * 4)
      let big: Int32 = game == 4 ? 1 : 0
      data.withUnsafeMutableBytes { raw in
        splash(raw.bindMemory(to: Pixel.self).baseAddress, pose.impact + 0.055, big)
      }
      if let provider = CGDataProvider(data: data as CFData) {
        sprayImage = CGImage(
          width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: [
            .byteOrder32Little,
            CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
          ], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
      }
      sprayRect =
        CGRect(
          x: impactPoint.x - Double(w) * k / 2, y: impactPoint.y - Double(h - 70) * k,
          width: Double(w) * k, height: Double(h) * k
        ).integral
    }
    if game == 1 {
      drawHabitatTreat(pixels, region: habitat, progress: (elapsed - 0.25) / 0.95)
    }
    signatureImage = nil
    if game == 4 && ambient.muted == 0 && !swimmingPose.turning
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      signatureImage = signatureArt(kind, elapsed, phase)
      signatureEffects(pixels, kind, elapsed)
    }
    if kind >= 4 {
      let amount = max(gesture.mouth, game == 1 ? pulseB(elapsed, 0.42, 0.89, 1.2) : 0)
      if amount > 0 && !swimmingPose.turning { sharkBite(pixels, Int32(kind), amount) }
    }
    if reactionBubble > 0 { feedingBubbles(pixels, reactionBubble) }
    if resting && !quietPod && style.front < 0.45 {
      restingBubbles(pixels, party.idle)
    }
    if bitten && !quietPod && !swimmingPose.turning {
      feedingBubbles(pixels, afterBite / 0.52)
    }
    if game == 3 && heartUntil > elapsed {
      heart(pixels, 18, Int32(6 + 6 * (heartUntil - elapsed)))
    }
    if loveUntil > time {
      heart(pixels, Int32(27 + 3 * sin(time * 6)), Int32(6 + 6 * (loveUntil - time)))
    }
    if growing { effects(time) }
    if lookState.stage >= 2 && look > 0.25 && game == 0 && !swimmingPose.turning {
      let eye: Int32 = [22, 22, 32, 22, 18, 14][kind]
      let eyeY: Int32 =
        kind == 3 ? Int32(round(30 + belugaNeck(22, 1, style.nod))) : kind >= 4 ? 28 : 30
      let dx = (mouse.x - positionNow.x) * (right ? -1.0 : 1.0)
      let ex = Int32(round(limit(dx / (18 * scale) + 1, -1, 1)))
      let ey = Int32(round(limit((positionNow.y - mouse.y) / (10 * scale), -1, 1)))
      // Move the catchlight instead of replacing the eye with a white disc.
      for j in -1...1 {
        for i in -1...1 {
          dot(pixels, eye + Int32(i), eyeY + Int32(j), 0x0a111b)
        }
      }
      dot(pixels, eye + ex, eyeY + ey, 0xf5f9fa)
    }
    if swimmingPose.facingRight {
      for y in 0..<Int(H) {
        let row = pixels.advanced(by: y * Int(W))
        for i in 0..<(Int(W) / 2) {
          let j = Int(W) - 1 - i
          let tmp = row[i]
          row[i] = row[j]
          row[j] = tmp
        }
      }
    }
    spriteImage = bitmap(pixels)
  }

  // Clip the same sprite to each display, including calibrated display pairs.
  func render(_ image: CGRect, alpha: Double) {
    var box = image
    if game == 4 || game == 2 {
      box = image.insetBy(dx: -ceil(image.width * 0.08), dy: -ceil(image.height * 0.59))
    } else if abs(pitch) > 0.001 {
      // Grow in steps so a small head movement doesn't resize the panel every frame.
      let tilt = min(1, ceil(abs(pitch) * 4) / 4)
      box = image.insetBy(dx: -ceil(image.width * 0.075), dy: -ceil(image.width * tilt * 0.5))
    }
    var accent = CGRect.zero
    if let art = signatureImage {
      let k = image.width / 112
      let w = Double(art.width) * k
      let h = Double(art.height) * k
      accent = CGRect(x: image.midX - w / 2, y: image.midY - h / 2, width: w, height: h)
      box = box.union(accent)
    }
    let t = now()
    var badge = CGRect.zero
    var awardImage: CGImage?
    var awardOpacity: Float = 0
    if let award = rewards.visible(at: t),
      showGains && growing && swimming && !aligning
        && !paused && deadline == 0 && inputIdle && !resting && popover == nil
        && focus < 7 && game != 4 && game != 2 && !holding
        && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      let safe = displays[screen(at: positionNow)].safe
      badge = award.frame(near: image, safe: safe, at: t) { tail in
        displays.contains { $0.safe.insetBy(dx: -0.5, dy: 0).contains(tail) }
      }
      awardImage = award.image(at: t)
      awardOpacity = Float(award.opacity(at: t))
      box = box.union(badge)
    }
    if sprayImage != nil { box = box.union(sprayRect) }
    if companionImage != nil { box = box.union(swimmerBounds(companionBox, companionPitch)) }
    for friend in guideSwimmers { box = box.union(swimmerBounds(friend.frame, friend.pitch)) }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let transform = projection(at: CGPoint(x: image.midX, y: image.midY))
    let preview =
      aligning && displayLinks.indices.contains(selectedLink)
      ? displayLinks[selectedLink] : nil
    for i in 0..<countScreens {
      let calibrated = transform?.side == Int32(i)
      let alignment = transform ?? Alignment()
      let content = calibrated ? mapBox(alignment, box, true) : box
      let visible =
        (preview == nil || preview?.other(i) != nil)
        && physical[i].frame.intersects(content)
      guard let window = panel(at: i, create: visible) else { continue }
      if !visible {
        if window.isVisible {
          window.orderOut(nil)
          (window.contentView as? Surface)?.clearEffects()
        }
        continue
      }
      let body = calibrated ? mapBox(alignment, image, true) : image
      // Let the layer travel inside a small window. Moving an NSPanel for
      // every pixel costs a round trip to the window server. Keep each panel
      // within its own display so adjacent screens can use different scales.
      let screen = physical[i].frame
      let old = window.frame
      let visiblePart = content.intersection(screen)
      let size = CGSize(
        width: min(screen.width, ceil((content.width + 36) / 16) * 16),
        height: min(screen.height, ceil((content.height + 16) / 16) * 16))
      var rect = old
      if !old.contains(visiblePart) || !screen.contains(old)
        || old.width > size.width + 32 || old.height > size.height + 32
      {
        rect = CGRect(
          x: limit(round(content.midX - size.width / 2), screen.minX, screen.maxX - size.width),
          y: limit(round(content.midY - size.height / 2), screen.minY, screen.maxY - size.height),
          width: size.width, height: size.height)
        if rect.size != old.size {
          window.setFrame(rect, display: false)
        } else if rect.origin != old.origin {
          window.setFrameOrigin(rect.origin)
        }
      }
      guard let view = window.contentView as? Surface, view.layer != nil else { continue }
      let sprite = view.sprite
      let water = view.water
      view.signature.contents = signatureImage
      if signatureImage != nil {
        let r = calibrated ? mapBox(alignment, accent, true) : accent
        view.signature.bounds = CGRect(origin: .zero, size: r.size)
        view.signature.position = CGPoint(x: r.midX - rect.minX, y: r.midY - rect.minY)
        view.signature.setAffineTransform(
          CGAffineTransform(scaleX: swimmingPose.facingRight ? -1 : 1, y: 1))
      }
      view.award.contents = awardImage
      if awardImage != nil {
        let r = calibrated ? mapBox(alignment, badge, true) : badge
        view.award.frame = r.offsetBy(dx: -rect.minX, dy: -rect.minY)
        view.award.opacity = awardOpacity
      }
      view.position(sprite, body, in: rect, pitch: pitch)
      sprite.contents = spriteImage
      water.contents = sprayImage
      if sprayImage != nil {
        let mist = calibrated ? mapBox(alignment, sprayRect, true) : sprayRect
        water.frame = mist.offsetBy(dx: -rect.minX, dy: -rect.minY)
      }
      view.displayFriends(guideSwimmers, in: rect, transform: calibrated ? alignment : nil)
      for (i, friend) in guideSwimmers.enumerated() {
        view.friends[i].opacity = Float(partyOpacity(&party, friend.slot))
      }
      view.follower.opacity = Float(partyOpacity(&party, 7))
      view.follower.contents = companionImage
      if companionImage != nil {
        let world = calibrated ? mapBox(alignment, companionBox, true) : companionBox
        view.position(view.follower, world, in: rect, pitch: companionPitch)
      }
      if abs(window.alphaValue - alpha) > 0.001 { window.alphaValue = alpha }
      #if DRIFT_TEST
        if bait.offscreen { continue }
      #endif
      if !window.isVisible { window.orderFrontRegardless() }
      panel = window
    }
  }
}
