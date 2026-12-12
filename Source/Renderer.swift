import AppKit
import QuartzCore

extension SwiftWhale {
  func paint(
    _ pose: Breach, leap: Bool, age: Double, time: Double, elapsed: Double, mouse: CGPoint,
    k: Double
  ) {

    drawLifeWhale(
      pixels, phase, school && pose.weight < 0.16 ? 1 : 0, leap ? -1 : (age - breath) / 1.45,
      Int32(skin), react && !leap ? load : 0, Int32(kind), pose, swimmingPose.style(phase, pose),
      Int32(lookState.stage), Int32(lookState.route), lookState.seed, lookState.accent)
    sprayImage = nil
    if leap && game != 0 && impactSet && pose.impact < 0.80 {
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
    if game == 1 { treat(pixels, (elapsed - 0.25) / 0.95) }
    if game == 3 && heartUntil > elapsed {
      heart(pixels, 18, Int32(6 + 6 * (heartUntil - elapsed)))
    }
    if loveUntil > time {
      heart(pixels, Int32(27 + 3 * sin(time * 6)), Int32(6 + 6 * (loveUntil - time)))
    }
    if growing { effects(time) }
    if lookState.stage >= 2 && look > 0.25 && game == 0 && !swimmingPose.turning {
      let eye: Int32 = kind == 2 ? 32 : 22
      let dx = (mouse.x - positionNow.x) * (right ? -1.0 : 1.0)
      let ex = Int32(round(limit(dx / (18 * scale) + 1, -1, 1)))
      let ey = Int32(round(limit((positionNow.y - mouse.y) / (10 * scale), -1, 1)))
      for j in -2...2 {
        for i in -2...2 where i * i + j * j <= 5 {
          dot(pixels, eye + Int32(i), 30 + Int32(j), 0xfff1c9)
        }
      }
      dot(pixels, eye + ex, 30 + ey, 0x122039)
      dot(pixels, eye + ex, 31 + ey, 0x122039)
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
    if sprayImage != nil { box = box.union(sprayRect) }
    if companionImage != nil { box = box.union(companionBox) }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    for i in 0..<countScreens {
      let visible = displays[i].frame.intersects(box)
      guard let window = panel(at: i, create: visible) else { continue }
      if !visible {
        if window.isVisible { window.orderOut(nil) }
        continue
      }
      let calibrated = i == Int(alignment.side)
      let body = calibrated ? mapBox(alignment, image, true) : image
      var rect = calibrated ? mapBox(alignment, box, true).integral : box
      rect.origin.x = round(rect.origin.x)
      rect.origin.y = round(rect.origin.y)
      let r = physical[i].frame
      rect.origin.x = limit(rect.minX, r.minX, r.maxX - rect.width)
      rect.origin.y = limit(rect.minY, r.minY, r.maxY - rect.height)
      if rect.size != window.frame.size {
        window.setFrame(rect, display: false)
      } else if rect.origin != window.frame.origin {
        window.setFrameOrigin(rect.origin)
      }
      guard let root = window.contentView?.layer, let layers = root.sublayers, layers.count >= 2
      else { continue }
      let sprite = layers[0]
      let water = layers[1]
      sprite.bounds = CGRect(origin: .zero, size: body.size)
      sprite.position = CGPoint(x: body.midX - rect.minX, y: body.midY - rect.minY)
      sprite.setAffineTransform(
        CGAffineTransform(rotationAngle: root.isGeometryFlipped ? -pitch : pitch))
      sprite.contents = spriteImage
      water.contents = sprayImage
      if sprayImage != nil {
        let mist = calibrated ? mapBox(alignment, sprayRect, true) : sprayRect
        water.frame = mist.offsetBy(dx: -rect.minX, dy: -rect.minY)
      }
      if companionImage != nil || layers.count > 2 {
        let follower: CALayer
        if layers.count > 2 {
          follower = layers[2]
        } else {
          follower = CALayer()
          follower.magnificationFilter = .nearest
          follower.minificationFilter = .nearest
          root.addSublayer(follower)
        }
        follower.contents = companionImage
        if companionImage != nil {
          let world = calibrated ? mapBox(alignment, companionBox, true) : companionBox
          follower.frame = world.offsetBy(dx: -rect.minX, dy: -rect.minY)
        }
      }
      if abs(window.alphaValue - alpha) > 0.001 { window.alphaValue = alpha }
      if !window.isVisible { window.orderFrontRegardless() }
      panel = window
    }
  }
}
