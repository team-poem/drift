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
  var edgeTime = 0.0
  var edgeDuration = 0.0
  var edgeRise = 0.0

  var turning: Bool { yaw > 0 && yaw < 1 }
  var facingRight: Bool { yaw > 0.5 }
  var heading: Double { -cos(.pi * smooth(yaw)) }
  var bank: Double { turning ? sin(.pi * smooth(yaw)) : 0 }

  init(right: Bool = false) { yaw = right ? 1 : 0 }

  // Use nose-relative inclination, so the pitch passes through level at a frontal view.
  mutating func steer(right: Bool, angle: Double, dt: Double, chasing: Bool, leaping: Bool) {
    let before = yaw
    let delta = min(dt, 0.065) / (chasing ? 0.65 : 1.28)
    if !leaping || turning {
      yaw = max(0, min(1, yaw + (right ? delta : -delta)))
    }
    let lag = 1 - exp(-dt * 5)
    slip += ((yaw == before ? 0 : yaw > before ? 1.0 : -1.0) - slip) * lag
    inclination += (angle - inclination) * (1 - exp(-dt * 6.5))
    slope += (limit(inclination * 1.85, -1, 1) - slope) * lag
    trailingSlope += (slope - trailingSlope) * (1 - exp(-dt * 2.9))
  }

  mutating func beat(age: Double, dt: Double, species: Int, load: Double) {
    let climb = max(0, slope)
    let descent = max(0, -slope)
    // Alternate propulsion and gliding. Keep the CPU signal visible under load.
    let glide = smooth((sin(age * 1.19 + 0.65 * sin(age * 0.53)) - 0.25) / 0.74)
    let effort = glide * (1 - 0.72 * load) * (1 - climb)
    let tempo: Double
    switch species {
    case 1: tempo = 1.14
    case 2: tempo = 0.86
    case 3: tempo = 1.07
    default: tempo = 1
    }
    cadence = tempo * (1 + 0.19 * climb - 0.20 * descent - 0.35 * effort + 0.12 * bank)
    let amplitude = 1 + 0.17 * climb - 0.37 * descent - 0.42 * effort - 0.32 * bank
    stroke += (amplitude - stroke) * (1 - exp(-dt * 4))
  }

  func style(_ phase: Double, _ pose: Breach) -> SwimStyle {
    let free = 1 - pose.weight
    let curl = 0.46 * (slope - trailingSlope) + 0.12 * slope
    let fin = 0.48 * slope + 0.23 * sin(phase - 1.2) + 0.37 * bank
    return SwimStyle(
      front: bank, slip: slip * bank * (facingRight ? -1 : 1),
      power: 1 + (stroke - 1) * free, curl: curl * free, fin: fin * free)
  }
}

extension SwiftWhale {
  // Turn inside the visible lane when there is no scheduled rest. Use a smooth
  // deceleration and its reverse, without restarting the window or the tail phase.
  func advanceLane(_ step: Double, _ dt: Double) -> Double {
    if swimmingPose.edgeDuration > 0 {
      swimmingPose.edgeTime += dt
      let u = min(1, swimmingPose.edgeTime / swimmingPose.edgeDuration)
      x += step * speed * smooth(u)
      let rise = swimmingPose.edgeRise * (1 - smooth(u))
      if u >= 1 { swimmingPose.edgeDuration = 0 }
      return rise
    }
    guard next < 0, game == 0, !holding, returnStart == 0,
      turnAtEdge
    else {
      x += step * speed
      return 0
    }
    let margin = min(62 * base, sea.width * 0.27)
    let distance = sea.width - margin - x
    let braking = min(sea.width * 0.18, max(10, speed * 0.42))
    let fraction = limit(distance / braking, 0, 1)
    x += step * speed * sqrt(fraction)
    let rise = (lane == 2 ? -1.0 : 1.0) * 14 * base * smooth(1 - fraction)
    if distance <= max(0.3, speed * step * 0.12) && step > 0 {
      x = sea.width - x
      right.toggle()
      swimmingPose.edgeDuration = 1.25
      swimmingPose.edgeTime = 0
      swimmingPose.edgeRise = rise
      if countScreens > 1 {
        priorScreen = -1
        let localX = x
        let outgoing = right
        chooseNext()
        x = localX
        entering = next >= 0
        right = outgoing
      }
    }
    return rise
  }
}
