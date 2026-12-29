import Foundation

/// The route owns the destination. The body takes time to follow it.
struct Swimming {
  var yaw = 0.0
  var inclination = 0.0
  var slope = 0.0
  var trailingSlope = 0.0
  var stroke = 1.0
  var slip = 0.0
  var cadence = 1.0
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
  mutating func steer(right: Bool, angle: Double, dt: Double, chasing: Bool, leaping: Bool) {
    let duration = chasing ? 0.87 + 0.12 * (turnTime - 1.6) : turnTime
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
    let lag = 1 - exp(-dt * 5)
    let drive = limit(angularSpeed * duration, -1, 1)
    slip += (drive - slip) * (1 - exp(-dt * (chasing ? 7 : 4.5)))
    inclination += (angle - inclination) * (1 - exp(-dt * 6.5))
    depth = depthStroke(depth, Int32(kind), inclination, dt)
    slope += (limit(inclination * 1.85, -1, 1) - slope) * lag
    trailingSlope += (slope - trailingSlope) * (1 - exp(-dt * 2.9))
  }

  // Changes in effort happen more slowly than a single tail beat. Keep the
  // stroke clock running through glides, so the tail never restarts mid-kick.
  private var coast = 0.0
  private var surge = 0.0
  private var nod = 0.0

  mutating func beat(age: Double, dt: Double, species: Int, load: Double) {
    kind = species
    let climb = max(0, slope)
    let descent = max(0, -slope)
    let tempo: Double
    let rest: Double
    let reach: Double
    var drive = 0.0
    var head = 0.0
    switch kind {
    case 1:
      // Short runs of quick strokes separated by a brief coast.
      let run = 1.41 * age + 0.32 * sin(age * 0.58)
      drive = smooth((sin(run) + 0.20) / 1.17)
      rest = smooth((-sin(run - 0.46) - 0.28) / 0.71)
      tempo = 1.09 + 0.25 * drive
      reach = 0.91 + 0.17 * drive
    case 2:
      // Keep a steady beat on the descent. Let the body carry its momentum
      // further between strokes on the way up.
      let cycle = 0.78 * age + 0.21 * sin(age * 0.36)
      rest = smooth((sin(cycle - 1.42) + 0.24 + 0.4 * climb) / 0.96) * (1 - descent)
      tempo = 0.85 + 0.10 * descent
      reach = 1.06
    case 3:
      let look = sin(age * 0.91 + 0.50 * sin(age * 0.47))
      head = 0.97 * smooth((look - 0.05) / 0.94) + 0.38 * min(0, look) + 0.52 * slope
      rest = smooth((sin(age * 1.16 + sin(age * 0.64)) - 0.50) / 0.50)
      tempo = 1.08 + 0.11 * sin(age * 1.79)
      reach = 0.94
    case 4:
      // Both sharks keep sweeping the tail. The white shark holds a
      // narrower, quicker beat while the whale shark rolls through it.
      rest = 0.13 * smooth(sin(age * 1.21))
      tempo = 1.21 + 0.04 * sin(age * 1.47)
      reach = 0.91
    case 5:
      rest = 0.17 * smooth(sin(age * 0.70))
      tempo = 0.74 + 0.035 * sin(age * 0.89)
      reach = 1.06
    default:
      rest = smooth((sin(age * 0.99 + 0.54 * sin(age * 0.47)) - 0.33) / 0.67)
      tempo = 0.96
      reach = 1.06
    }
    let blend = 1 - exp(-dt * 4.5)
    let pause = rest * (1 - 0.72 * load) * (kind == 2 ? 1 : 1 - climb)
    coast += (pause - coast) * blend
    surge += (drive - surge) * blend
    nod += (head - nod) * blend
    let slowing = kind == 2 ? 0.58 : 0.34
    let downhill = kind == 2 ? 0 : 0.20 * descent
    cadence = tempo * (1 + 0.19 * climb - downhill - slowing * coast + 0.12 * bank)
    let drift = kind == 2 ? 0.76 : 0.45
    let fall = kind == 2 ? 0.08 : 0.37
    let amplitude = reach + 0.17 * climb - fall * descent - drift * coast - 0.32 * bank
    stroke += (limit(amplitude, 0.16, 1.25) - stroke) * blend
  }

  // Both halves of a beat produce thrust. Motion smooths the resulting
  // speed before advancing any route, including a display crossing.
  func propulsion(_ phase: Double) -> Double {
    let push = cos(2 * phase - 0.42) * stroke
    switch kind {
    case 1: return 0.99 + 0.13 * surge - 0.13 * coast + 0.075 * push
    case 2: return 1.035 - 0.13 * coast + 0.05 * push
    case 3: return 1.018 - 0.085 * coast + 0.055 * push
    case 4: return 1.005 - 0.04 * coast + 0.026 * push
    case 5: return 1.005 - 0.05 * coast + 0.042 * push
    default: return 1.025 - 0.105 * coast + 0.06 * push
    }
  }

  func heave(_ age: Double, _ phase: Double) -> Double {
    switch kind {
    case 1: return 5.2 * sin(age * 0.39) + 1.32 * stroke * sin(phase - 0.46)
    case 2: return 5.7 * sin(age * 0.23) + 0.97 * stroke * sin(phase - 1.28)
    case 3: return 8 * sin(age * 0.33) + 2.6 * sin(age * 0.91) + 2.05 * stroke * sin(phase - 0.2)
    case 4: return 3.4 * sin(age * 0.32) + 0.31 * stroke * sin(2 * phase)
    case 5: return 4.7 * sin(age * 0.24) + 0.67 * stroke * sin(phase - 0.3)
    default: return 8.3 * sin(age * 0.32) + 2.45 * stroke * sin(phase - 0.80)
    }
  }

  // Nose angle follows the long arc. A smaller counter-rotation at the
  // shoulders steadies the head as the tail moves.
  func trim(_ age: Double, _ phase: Double) -> Double {
    switch kind {
    case 1: return 0.047 * cos(age * 0.39) - 0.023 * stroke * sin(phase - 0.3)
    case 2: return 0.033 * cos(age * 0.23) - 0.017 * stroke * sin(phase - 1.11)
    case 3: return 0.063 * cos(age * 0.33) + 0.046 * cos(age * 0.91) - 0.029 * stroke * sin(phase)
    case 4: return 0.024 * cos(age * 0.32) - 0.005 * sin(2 * phase)
    case 5: return 0.031 * cos(age * 0.24) - 0.011 * sin(phase - 0.06)
    default: return 0.070 * cos(age * 0.32) - 0.038 * stroke * sin(phase - 0.65)
    }
  }

  func style(_ phase: Double, _ pose: Breach) -> SwimStyle {
    let free = 1 - pose.weight
    let curl = depth.bend + 0.18 * (slope - trailingSlope)
    let paddle: Double
    switch kind {
    case 1: paddle = 0.12 * stroke * sin(phase - 0.68) - 0.26 * surge + 0.15 * coast
    case 2: paddle = 0.095 * stroke * sin(phase - 1.51) - 0.22 * coast
    case 3: paddle = 0.29 * stroke * sin(phase - 0.74) + nod * 0.32
    case 4: paddle = 0.045 * sin(phase - 1.28)
    case 5: paddle = 0.125 * sin(phase - 0.90)
    default: paddle = 0.43 * stroke * sin(phase - 1.92) - 0.27 * coast
    }
    // The inside fin catches water before the tail stock swings through.
    let bend = bank * (kind >= 4 ? 0.43 : 0.31)
    let fin = depth.fin + paddle + 0.62 * bank
    return SwimStyle(
      front: bank, slip: slip * bank * (facingRight ? -1 : 1),
      power: 1 + (min(1.32, stroke * depth.stroke) - 1) * free, curl: (curl + bend * heading * slip) * free, fin: fin * free,
      nod: nod * free, gape: 0)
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
