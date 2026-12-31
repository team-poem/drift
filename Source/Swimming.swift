import Foundation

/// The route owns the destination. The body takes time to follow it.
struct Swimming {
  var yaw = 0.0
  var inclination = 0.0
  private var cycle = StrokeCycle()
  private var interval = 0.0
  private var intensity = 1.0
  var slope: Double { cycle.slope }
  var stroke: Double { cycle.amplitude }
  var cadence: Double { cycle.cadence }
  var slip = 0.0
  private var kind = 0
  private var depth = DepthStroke()
  private var angularSpeed = 0.0
  var turnTime: Double {
    switch kind {
    case 1: return 1.65
    case 2: return 2.08
    case 3: return 1.60
    case 4: return 1.72
    case 5: return 2.16
    default: return 1.90
    }
  }
  var edgeTime = 0.0
  var edgeDuration = 0.0
  fileprivate var edgeRadius = 0.0
  fileprivate var edgeHeight = 0.0
  fileprivate var edgeSign = 1.0
  private var edgeProgress: Double { edgeDuration > 0 ? min(1, edgeTime / edgeDuration) : 0 }

  // Crest just after facing the viewer. At the outermost point the swimmer
  // still has vertical velocity, even though its horizontal velocity is zero.
  fileprivate var edgeLift: Double {
    let a = Double.pi * edgeProgress
    return edgeHeight * sin(a) * sin(a) * (1 - 0.52 * cos(a))
  }
  var edgePitch: Double {
    let a = Double.pi * edgeProgress
    return edgeSign * 0.16 * sin(2 * a) * (1 - 0.52 * cos(a))
  }
  var turning: Bool { edgeDuration > 0 || (yaw > 0 && yaw < 1) }
  var facingRight: Bool { yaw > 0.5 }

  // Integrate a smooth velocity ramp at either end of a steady rotation.
  static func sweep(_ fraction: Double) -> Double {
    let ramp = 0.18
    let progress = max(0, min(fraction, 1 - fraction))
    let u = min(1, progress / ramp)
    let area = ramp * u * u * u * (1 - u * 0.5) + max(0, progress - ramp)
    let value = area / (1 - ramp)
    return fraction <= 0.5 ? value : 1 - value
  }
  // Compensate for foreshortening so the projected head travels in a single
  // sweep through the front view.
  private var angleAround: Double {
    let angle = Double.pi * Self.sweep(yaw)
    return angle + 0.052 * sin(2 * angle)
  }
  var heading: Double { -cos(angleAround) }
  var bank: Double { turning ? sin(angleAround) : 0 }

  init(right: Bool = false) { yaw = right ? 1 : 0 }

  // Use nose-relative inclination, so the pitch passes through level at a frontal view.
  mutating func steer(right: Bool, angle: Double, dt: Double, chasing: Bool, leaping: Bool,
                      timing: Double = 1) {
    let duration = chasing ? 0.87 + 0.12 * (turnTime - 1.6) : turnTime * timing
    let step = min(dt, 0.065)
    let target = (right ? 1.0 : -1.0) / duration
    if edgeDuration > 0 {
      // The lane and orientation share one clock, including the first short frame.
      yaw = right ? edgeProgress : 1 - edgeProgress
      angularSpeed = target
    } else if !leaping || turning {
      // A change of target brakes the existing turn before it reverses.
      angularSpeed += (target - angularSpeed) * (1 - exp(-step * (chasing ? 14 : 10)))
      yaw = limit(yaw + angularSpeed * step, 0, 1)
    }
    if !turning { angularSpeed = 0 }
    let drive = limit(angularSpeed * duration, -1, 1)
    slip += (drive - slip) * (1 - exp(-dt * (chasing ? 7 : 4.5)))
    inclination += (angle - inclination) * (1 - exp(-dt * 6.5))
    follow(angle: inclination, dt: dt)
  }

  mutating func follow(angle: Double, dt: Double) {
    depth = depthStroke(depth, Int32(kind), angle, dt)
    let frontal = bank
    strokeFollow(&cycle, angle, frontal, dt)
  }

  mutating func beat(age: Double, dt: Double, species: Int, load: Double,
                     stage: Int = 2, reduced: Bool = false) {
    kind = species
    interval = dt
    intensity = reduced ? 0 : 1
    let frontal = bank
    strokeBeat(&cycle, Int32(kind), Int32(stage), age, dt, load, frontal)
  }

  mutating func propulsion(_ phase: Double) -> Double {
    strokeThrust(&cycle, phase, interval, intensity)
  }

  func heave(_ age: Double, _ phase: Double) -> Double {
    var state = cycle
    return strokeHeave(&state, age, phase)
  }

  func trim(_ age: Double, _ phase: Double) -> Double {
    var state = cycle
    return strokeTrim(&state, age, phase)
  }

  func articulatedStyle(_ phase: Double, _ pose: inout Breach) -> SwimStyle {
    var state = cycle
    let f = strokePose(&state, depth, phase, bank, heading, slip, 1 - pose.weight, intensity)
    pose.roll += f.roll
    pose.flex += f.flex
    pose.kick += f.kick
    pose.sweep += f.sweep
    return SwimStyle(
      front: bank, slip: slip * bank * (facingRight ? -1 : 1),
      power: f.power, curl: f.curl, fin: f.fin, nod: f.nod, gape: 0, pressure: f.pressure)
  }

  func style(_ phase: Double, _ pose: Breach) -> SwimStyle {
    var preview = pose
    return articulatedStyle(phase, &preview)
  }
}

extension SwiftWhale {
  // Start one radius before the limit. The center travels a continuous arc
  // with the incoming speed at entry and the outgoing speed at exit.
  func advanceLane(_ step: Double, _ dt: Double) -> Double {
    var elapsed = dt
    if swimmingPose.edgeDuration == 0 {
      guard next < 0, game == 0, !holding, returnStart == 0, turnAtEdge, step > 0 else {
        x += step * speed
        return 0
      }
      let duration = swimmingPose.turnTime
      let margin = min(62 * base, sea.width * 0.27)
      let space = max(0, sea.width - margin - x)
      let radius = min(sea.width * 0.19, speed * duration / .pi)
      // Coast up to the boundary without starting a yaw mid-roll.
      if trick == 3 {
        x += min(space, speed * step * smooth(space / max(1, radius)))
        return 0
      }
      let approach = max(0, space - radius)
      guard approach < speed * step else {
        x += step * speed
        return 0
      }
      elapsed = dt * (1 - approach / (speed * step))
      x = sea.width - (x + approach)
      right.toggle()
      swimmingPose.edgeTime = 0
      swimmingPose.edgeDuration = duration
      swimmingPose.edgeRadius = min(space, radius)
      swimmingPose.edgeSign = lane == 2 ? -1 : 1
      swimmingPose.edgeHeight = swimmingPose.edgeSign * min(17 * base, sea.height * 0.08)
    }
    let duration = swimmingPose.edgeDuration
    let start = swimmingPose.edgeTime
    let stop = min(duration, start + elapsed)
    let mid = (start + stop) / (2 * duration)
    // Ease into any new CPU-dependent speed on the outgoing half.
    let oldSpeed = swimmingPose.edgeRadius * .pi / duration
    let blend = smooth(2 * mid - 1)
    let velocity = oldSpeed + (speed - oldSpeed) * blend
    let distance = sin(.pi * start / duration) - sin(.pi * stop / duration)
    x += velocity * duration / .pi * distance
    swimmingPose.edgeTime = stop
    if stop < duration { return swimmingPose.edgeLift }
    x += speed * (start + elapsed - stop)
    swimmingPose.yaw = right ? 1 : 0
    swimmingPose.edgeDuration = 0
    if countScreens > 1 {
      priorScreen = -1
      let localX = x
      let outgoing = right
      chooseNext()
      x = localX
      entering = next >= 0
      right = outgoing
    }
    return 0
  }
}
