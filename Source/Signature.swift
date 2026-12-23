import Foundation

// Heights use the same sign as the lane's vertical axis. A dive goes nose down.
func signatureName(_ kind: Int) -> String {
  switch kind {
  case 1: return "Tail smash"
  case 2: return "Fluke dive"
  case 3: return "Bubble roll"
  case 4: return "Ambush leap"
  case 5: return "Filter sweep"
  default: return "Breach"
  }
}
func signatureHeight(_ kind: Int) -> Double {
  switch kind {
  case 1: return 108
  case 2: return -135
  case 3: return 84
  case 4: return 152
  case 5: return 76
  default: return 164
  }
}
func signatureDuration(_ kind: Int) -> Double {
  switch kind {
  case 1: return 3.30
  case 2: return 4.36
  case 3: return 3.72
  case 4: return 2.60
  case 5: return 5.40
  default: return breachDuration(1)
  }
}
func signatureSplash(_ kind: Int) -> Bool { kind == 0 || kind == 4 }

func actionHeight(_ kind: Int, _ signature: Bool) -> Double {
  if signature { return signatureHeight(kind) }
  switch kind {
  case 4: return 74
  case 5: return 28
  default: return 109
  }
}
func actionDuration(_ kind: Int, _ signature: Bool) -> Double {
  if signature { return signatureDuration(kind) }
  switch kind {
  case 4: return 1.96
  case 5: return 2.45
  default: return breachDuration(0)
  }
}
func actionSplash(_ kind: Int, _ signature: Bool) -> Bool {
  signature ? signatureSplash(kind) : kind != 5
}

// Blend changes of speed into path traversal, so the animal never teleports
// when its move ends. The orca slows down to anchor its chest.
func actionStride(
  _ kind: Int, _ pose: Breach, _ signature: Bool, _ speed: Double, _ base: Double
) -> Double {
  let cruise = max(1, speed)
  let ratio: Double
  switch kind {
  case 1 where signature: ratio = min(0.42, 12 * base / cruise)
  case 2 where signature: ratio = min(2.1, 46 * base / cruise)
  case 3 where signature: ratio = min(3, 59 * base / cruise)
  case 4: ratio = min(6.5, max(1.05, (signature ? 134 : 82) * base / cruise))
  case 5: ratio = min(1.8, (signature ? 43 : 34) * base / cruise)
  default: ratio = min(3, max(0.55, 67 * base / cruise))
  }
  return 1 + pose.drive * (ratio - 1)
}

func actionPose(_ kind: Int, _ elapsed: Double, _ sign: Double, _ signature: Bool) -> Breach {
  if signature { return signaturePose(kind, elapsed, sign) }
  switch kind {
  case 4: return sharkLeap(elapsed)
  case 5: return sweepPose(elapsed, sign: sign)
  default: return breachPose(elapsed, 0, 1)
  }
}

func signaturePose(_ kind: Int, _ elapsed: Double, _ sign: Double) -> Breach {
  var pose = signatureB(Int32(kind), elapsed, sign)
  // Motion applies the signed jump height to both lift and pitch.
  if kind == 2 { pose.pitch = -pose.pitch }
  return pose
}

// Reuse the whale's continuous takeoff and landing curves with a shorter flight,
// a straighter spine and a nose angle that follows the tangent of the arc.
private func sharkLeap(_ elapsed: Double) -> Breach {
  let launch = 0.34
  let flight = 0.76
  let u = (elapsed - launch) / flight
  let water = betweenB(u, -launch / flight, 0) - betweenB(u, 1, 1.44)
  let lift = flightLift(u, launch / flight)
  let amplitude = 1.94
  let nose = atan(amplitude * (1 - 2 * u)) * water
  return Breach(
    lift: lift,
    pitch: nose - 0.11 * pulseB(u, -0.44, -0.31, -0.15)
      + 0.16 * pulseB(u, 1.33, 1.50, 1.72),
    roll: 0.07 * pulseB(u, 0.05, 0.53, 0.96),
    flex: -0.18 * pulseB(u, 0.05, 0.52, 0.90),
    sweep: -0.3 * water,
    kick: pulseB(u, -0.41, -0.08, 0.17) - 0.45 * pulseB(u, 0.98, 1.16, 1.52),
    weight: water, impact: elapsed - launch - flight,
    drive: betweenB(u, -launch / flight, 0.02) - betweenB(u, 0.94, 1.6), entry: u)
}

private func sweepPose(_ elapsed: Double, sign: Double) -> Breach {
  let u = min(1, max(0, elapsed / actionDuration(5, false)))
  let bank = sign < 0 ? -1.0 : 1.0
  let drift = pulseB(u, 0, 0.53, 1)
  let tip = pulseB(u, 0, 0.23, 0.51) - pulseB(u, 0.50, 0.73, 1)
  return Breach(
    lift: drift, pitch: 0.34 * tip, roll: bank * 0.33 * tip,
    flex: 0.2 * tip, sweep: 0.59 * drift, kick: 0.16 * tip, weight: 0.36 * drift,
    impact: -1, drive: 0.79 * drift, entry: u)
}

// The ring's near rim crosses the body. Convert it back into sprite
// coordinates before Renderer applies pitch and the horizontal mirror.
func signatureEffects(_ pixels: UnsafeMutablePointer<Pixel>, _ kind: Int, _ elapsed: Double) {
  if kind == 3 {
    let angle = signaturePose(kind, elapsed, 1).pitch
    let c = cos(angle)
    let s = sin(angle)
    BubbleRing(elapsed / signatureDuration(kind)).trace { x, y, color, alpha, near in
      guard near else { return }
      let i = Int((55.5 + c * x + s * y).rounded())
      let j = Int((29.5 - s * x + c * y).rounded())
      guard i >= 0, i < Int(W), j >= 0, j < Int(H) else { return }
      let index = j * Int(W) + i
      let old = pixels[index]
      if old != 0 {
        pixels[index] = 0xff00_0000 | whaleMix(old, color, Int32(alpha * 84))
      }
    }
  } else if kind == 4 {
    sharkBite(pixels, 4, pulseB(elapsed, 0.36, 0.77, 1.04))
  } else if kind == 5 {
    let gulp = betweenB(elapsed, 0.26, 0.83) - betweenB(elapsed, 4.56, 5.18)
    sharkBite(pixels, 5, gulp * (0.80 - 0.16 * cos(5.4 * elapsed)))
  }
}

#if DRIFT_TEST
  func testSignatures() {
    var names = Set<String>()
    for kind in 0..<6 {
      names.insert(signatureName(kind))
      for signature in [false, true] {
        let duration = actionDuration(kind, signature)
        let frames = Int(ceil(duration * 60))
        var maximum = 0.0
        var impact = false
        var previous = Breach()
        for frame in 0...frames {
          let t = duration * Double(frame) / Double(frames)
          let pose = actionPose(kind, t, 1, signature)
          let reverse = actionPose(kind, t, -1, signature)
          precondition(reverse.pitch == pose.pitch && reverse.lift == pose.lift)
          maximum = max(maximum, pose.lift)
          impact = impact || pose.impact >= 0
          precondition((0...1).contains(pose.weight) && (0...1).contains(pose.drive))
          precondition(actionStride(kind, pose, signature, 30, 1) > 0)
          precondition(abs(pose.lift - previous.lift) < 0.10)
          precondition(abs(pose.pitch - previous.pitch) < 0.13)
          precondition(abs(pose.roll - previous.roll) < 0.10)
          if frame == 0 || frame == frames {
            precondition(abs(pose.lift) + abs(pose.pitch) < 1e-6)
            precondition(abs(cos(pose.roll) - 1) < 1e-6 && abs(sin(pose.roll)) < 1e-6)
            precondition(abs(pose.flex) + abs(pose.kick) + abs(pose.sweep) < 1e-6)
            precondition(pose.drive + pose.weight < 1e-6)
          }
          previous = pose
        }
        precondition(impact == actionSplash(kind, signature))
        precondition((0.99...1.001).contains(maximum))
      }
    }
    precondition(names.count == 6)
    for kind in 0..<6 {
      let duration = signatureDuration(kind)
      precondition(signatureArt(kind, 0, 0) == nil && signatureArt(kind, duration, 0) == nil)
      let stamp = [0.59, 2.23, 1.91, 1.72, 0.58, 2.55][kind]
      let art = signatureArt(kind, stamp, 1.7)
      precondition(art?.width == 224 && art?.height == 160)
      guard let data = art?.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else {
        preconditionFailure("No pixels for " + signatureName(kind))
      }
      var count = 0
      for i in stride(from: 0, to: CFDataGetLength(data), by: 4) {
        let alpha = bytes[i + 3]
        precondition(max(bytes[i], bytes[i + 1], bytes[i + 2]) <= alpha)
        if alpha > 0 { count += 1 }
      }
      precondition(count > 30)
      // Keep the spray inside the transparent layer even at full extension.
      for frame in 0..<Int(duration * 60) {
        let t = Double(frame) / 60
        guard let art = signatureArt(kind, t, 4 * t), let raw = art.dataProvider?.data,
          let rgba = CFDataGetBytePtr(raw)
        else { continue }
        for y in 0..<art.height {
          let row = y * art.bytesPerRow
          let step = y == 0 || y == art.height - 1 ? 1 : art.width - 1
          for x in stride(from: 0, to: art.width, by: step) {
            precondition(rgba[row + 4 * x + 3] == 0)
          }
        }
      }
    }
    let coil = signaturePose(1, 1.42, 1)
    let slap = signaturePose(1, 1.98, 1)
    precondition(coil.pitch < -0.58 && slap.pitch > 0.28 && slap.pitch < 0.40 && slap.kick > 1)
    precondition(coil.flex < -1 && slap.flex > 0.9)
    precondition(signatureHeight(2) < 0 && signaturePose(2, 1.65, 1).pitch > 1.40)
    precondition(
      sin(signaturePose(3, 1.18, 1).roll) > 0.7 && sin(signaturePose(3, 2.24, 1).roll) < -0.7)
    precondition(cos(signaturePose(3, 1.71, 1).roll) < -0.98)
    precondition(signaturePose(5, 4.27, 1).lift < -0.35)
    precondition(actionStride(4, signaturePose(4, 0.69, 1), true, 30, 1) > 3)
    precondition(signatureDuration(5) > signatureDuration(4) * 2)
    print("All six signature moves and short jumps returned to a level, continuous swim.")
  }
#endif
