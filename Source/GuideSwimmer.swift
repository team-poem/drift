import AppKit

// The route moves the entire pod. Only angles and distances relative to the
// whale change here, so even a sudden chase or a dive can't strand a friend.
struct SchoolMove {
  enum Motion { case cruise, leap, slap, dive, roll, pounce, sweep, ripple, parade }
  let motion: Motion
  let progress: Double
  let sign: Double

  init(_ whale: SwiftWhale, at t: Double, elapsed: Double) {
    sign = whale.turnSign
    if whale.game == 4 || whale.game == 2 {
      progress = elapsed / actionDuration(whale.kind, whale.game == 4)
      switch whale.kind {
      case 1 where whale.game == 4: motion = .slap
      case 2 where whale.game == 4: motion = .dive
      case 3 where whale.game == 4: motion = .roll
      case 4: motion = .pounce
      case 5: motion = .sweep
      default: motion = .leap
      }
    } else if whale.trick != 0 {
      progress = (t - whale.trickStart) / whale.trickDuration
      switch whale.trick {
      case 2: motion = .slap
      case 3: motion = .roll
      case 4: motion = .sweep
      case 6: motion = .parade
      case 1, 7: motion = .ripple
      default: motion = .cruise
      }
    } else {
      progress = elapsed / 3
      motion = whale.game == 1 ? .ripple : .cruise
    }
  }

  // Stagger the response, but finish on the same beat as the lead whale.
  func echo(after delay: Double) -> Double {
    limit((progress - delay) / (1 - delay), 0, 1)
  }

  func response(after delay: Double) -> (arc: Double, spread: Double, tilt: Double) {
    guard motion != .cruise else { return (0, 0, 0) }
    let u = echo(after: delay)
    let crest = pulseB(u, 0, 0.46, 1)
    let wave = sin(2 * .pi * u) * sin(.pi * u)
    switch motion {
    case .leap:
      let splash = pulseB(u, 0.50, 0.69, 0.91)
      return (-0.38 * wave, 0.11 * crest + 0.22 * splash, 0.78 * wave)
    case .slap:
      let kick = pulseB(u, 0.38, 0.58, 0.85)
      return (0.27 * crest - 0.53 * kick, 0.32 * kick - 0.07 * crest, kick * 0.6 - 0.32 * crest)
    case .dive:
      return (0.55 * wave, 0.26 * crest, -0.62 * wave)
    case .roll:
      return (sign * 0.84 * crest, 0.12 * wave, sign * 0.48 * wave)
    case .pounce:
      let burst = pulseB(u, 0.19, 0.40, 0.70)
      return (0.45 * burst - 0.18 * crest, 0.29 * burst, 0.59 * wave)
    case .sweep:
      let sway = sin(3 * .pi * u) * crest
      return (sign * 0.40 * sway, 0.13 * wave, 0.35 * sway)
    case .ripple, .parade:
      let bounce = sin((motion == .parade ? 6 : 3) * .pi * u) * crest
      return (0.16 * bounce, 0.15 * bounce, 0.24 * bounce)
    case .cruise: return (0, 0, 0)
    }
  }
}

// Each animal keeps its place when a different friend joins or leaves.
// Bearings are measured around the whale, in screen space. This lets the
// school bank through a turn without folding everyone onto one vertical line.
struct GuideSwimmer {
  let id: Int
  private(set) var sprite: CGImage
  private(set) var frame = CGRect.zero
  private(set) var pitch = 0.0
  private(set) var yaw: Double
  private var lastTime: Double
  private var nextBeat: Double
  private var lastHeading: Double
  private var offset = CGPoint.zero
  private var blend = 1.0
  private var stride = Double.infinity

  private struct Gait {
    let bearing, radius, size, beat, lag: Double
    init(_ bearing: Double, _ radius: Double, _ size: Double, _ beat: Double, _ lag: Double) {
      self.bearing = bearing
      self.radius = radius
      self.size = size
      self.beat = beat
      self.lag = lag
    }
  }

  private static let gaits = [
    Gait(3.08, 1.03, 0.95, 2.18, 0.24),  // Moon jelly
    Gait(-2.39, 0.98, 1.06, 3.14, 0.17),  // Sea turtle
    Gait(1.40, 1.08, 1.17, 2.60, 0.13),  // Manta
    Gait(2.22, 0.90, 0.88, 6.14, 0.06),  // Clownfish
    Gait(-0.58, 1.10, 1.12, 3.73, 0.10),  // Squid
    Gait(-1.50, 1.00, 0.94, 3.39, 0.20),  // Anglerfish
    Gait(0.39, 0.96, 0.92, 2.46, 0.27),  // Nautilus
  ]

  init(id: Int, at t: Double, pose: Swimming) {
    self.id = id
    yaw = pose.yaw
    lastHeading = pose.heading
    lastTime = t
    nextBeat = t + 0.08 + Double(id) * 0.01
    sprite = buddySprite(id, phase: t * Self.gaits[id].beat + Double(id), heading: pose.heading)
  }

  // Small local paths, in fractions of the body's radii. A stroke translates
  // into a different motion for a bell, a pair of wings, or a tail.
  private func path(_ t: Double, _ phase: Double) -> (arc: Double, reach: Double, tilt: Double) {
    switch id {
    case 0:  // Rise on a bell contraction, then sink slowly.
      return (-0.12 * sin(phase) + 0.10 * cos(t), 0.08 * sin(0.92 * t), 0.09 * cos(t))
    case 1:
      let paddle = sin(phase) + 0.26 * sin(2 * phase)
      return (0.15 * sin(0.86 * t) + 0.04 * paddle, 0.09 * cos(1.27 * t), 0.11 * paddle)
    case 2:
      return (0.27 * sin(0.74 * t), 0.16 * cos(1.17 * t), 0.16 * sin(1.17 * t))
    case 3:
      let dart = pow(0.5 + 0.5 * sin(1.56 * t), 4)
      return (0.15 * sin(1.12 * t) - 0.21 * dart, 0.16 * dart, 0.16 * cos(2.1 * t))
    case 4:
      let jet = pow(0.5 + 0.5 * cos(1.37 * t), 3)
      return (0.22 * jet - 0.11 * sin(0.89 * t), -0.16 * jet, -0.17 * sin(1.37 * t))
    case 5:
      return (0.20 * cos(0.79 * t), 0.13 * sin(1.21 * t), 0.13 * cos(1.21 * t))
    default:
      return (0.16 * cos(1.13 * t), 0.12 * sin(1.13 * t), 0.15 * sin(1.13 * t))
    }
  }

  mutating func swim(
    with whale: SwiftWhale, body: CGRect, at t: Double, move: SchoolMove, family: Bool
  ) {
    let gait = Self.gaits[id]
    let dt = t - lastTime
    let reset = frame.isEmpty || dt < 0 || dt > 0.45
    lastTime = t
    blend = reset ? 1 : 1 - exp(-dt * 10)
    // The limit is local to the pod. It never delays a screen crossing or
    // a leap. A large correction after a near miss can span several frames.
    stride = reset ? .infinity : dt * max(74, body.width * 1.08)
    let pose = whale.swimmingPose
    yaw += (pose.yaw - yaw) * (reset ? 1 : 1 - exp(-dt / gait.lag))
    let angle = Double.pi * Swimming.sweep(yaw)
    let heading = -cos(angle)
    let bank = sin(angle)
    let phase = t * gait.beat + Double(id)
    let motion = whale.quietPod ? 0.0 : 1.0
    let local = path(t + Double(id) * 2.3, phase)
    let action = move.response(after: gait.lag * 0.48)
    let scale = limit(body.width * 0.25, 19, 32)
    let size = scale * gait.size
    let height = size * Double(BuddyHeight) / Double(BuddyWidth)
    let rx = 0.43 * body.width + 0.78 * scale
    let ry = 0.34 * body.height + 0.82 * scale

    // Leave a wider opening below the belly for a second whale or calf.
    var bearing = gait.bearing
    if family { bearing += [0.0, -0.36, 0.0, 0.0, 0.36, 0.65, 0.45][id] }
    let lean = limit(whale.pitch, -0.40, 0.40)
    bearing += 0.44 * heading + motion * (local.arc + action.arc * heading + 0.44 * lean)
    var reach = gait.radius + motion * (local.reach + action.spread)
    // The clownfish cuts in underneath the ray, then falls back. The two
    // arcs share a clock so they take different depths when they pass.
    if !whale.quietPod && (id == 2 || id == 3) {
      let pass = 0.5 + 0.5 * cos(t * 0.58)
      bearing += (id == 3 ? -1.04 : 0.51) * pass
      let opening = sin(.pi * pass)
      reach += (id == 3 ? -0.14 : 0.38) * opening
    }
    let goal = CGPoint(
      x: rx * cos(bearing) * reach - 0.04 * body.width * heading,
      y: ry * sin(bearing) * reach + motion * bank * 0.12 * ry * sin(gait.bearing))
    let nod = (local.tilt + action.tilt) * heading + 0.56 * lean
    let tilt = id == 0 ? nod * 0.36 : nod
    pitch += (motion * (tilt + bank * pose.slip * 0.17) - pitch) * blend
    frame = CGRect(
      x: body.midX + goal.x - size / 2, y: body.midY + goal.y - height / 2,
      width: size, height: height)

    let turning = abs(heading - lastHeading) > 0.035
    if t >= nextBeat || turning || dt < 0 {
      nextBeat = t + (whale.quietPod ? 0.20 : 0.10)
      lastHeading = heading
      sprite = buddySprite(id, phase: phase + motion * action.tilt, heading: heading)
    }
  }

  // Resolve the target first, then glide towards it. A maneuver can change
  // which neighbor is nearest, but never the path we return to afterwards.
  mutating func approach(_ body: CGRect) {
    let x = frame.midX - body.midX - offset.x
    let y = frame.midY - body.midY - offset.y
    let fraction = min(blend, stride / max(0.0001, hypot(x, y)))
    let target = CGPoint(
      x: body.midX + offset.x + x * fraction,
      y: body.midY + offset.y + y * fraction)
    place(at: target)
  }

  mutating func finishStroke(_ body: CGRect, with whale: SwiftWhale) {
    let here = CGPoint(x: frame.midX, y: frame.midY)
    let center = whale.nearWhale(here, body: body, size: swimmerBounds(frame, pitch).size)
    offset = CGPoint(x: center.x - body.midX, y: center.y - body.midY)
    place(at: center)
  }

  mutating func place(at p: CGPoint) {
    frame.origin = CGPoint(x: p.x - frame.width / 2, y: p.y - frame.height / 2)
  }
}

// A rotated layer's frame cannot be used to set its position. Reserve its
// bounding box in the panel and position the unrotated artwork about its center.
func swimmerBounds(_ rect: CGRect, _ pitch: Double) -> CGRect {
  let s = abs(sin(pitch))
  let c = abs(cos(pitch))
  let w = rect.width * c + rect.height * s
  let h = rect.width * s + rect.height * c
  return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
}

extension SwiftWhale {
  // A shared display edge is open water, including on a vertically stacked pair.
  func nearWhale(_ point: CGPoint, body: CGRect, size: CGSize) -> CGPoint {
    let leader = CGPoint(x: body.midX, y: body.midY)
    let dx = point.x - leader.x
    let dy = point.y - leader.y
    let unit = limit(body.width * 0.25, 19, 32)
    let rangeX = 0.52 * body.width + 1.08 * unit
    let rangeY = max(
      0.49 * body.height + 1.06 * unit, 0.48 * body.width * abs(sin(pitch)) + 0.72 * unit)
    let distance = max(1, hypot(dx / rangeX, dy / rangeY))
    var p = CGPoint(x: leader.x + dx / distance, y: leader.y + dy / distance)
    let home = displays[screen(at: leader)]
    // Let the group enter and leave together on a one-way crossing.
    guard home.frame.contains(leader) else { return p }
    let area = displays.first { $0.frame.contains(p) } ?? home
    let x = size.width * 0.5 + 1
    let y = size.height * 0.5 + 1
    func neighbor(_ a: CGPoint, _ b: CGPoint) -> Bool {
      displays.count > 1
        && displays.contains {
          $0.frame != area.frame && $0.frame.contains(a) && $0.frame.contains(b)
        }
    }
    let cx = limit(p.x, area.safe.minX + x, area.safe.maxX - x)
    let cy = limit(p.y, area.safe.minY + y, area.safe.maxY - y)
    if cx != p.x {
      let side = cx > p.x ? area.frame.minX - 0.1 : area.frame.maxX + 0.1
      if !neighbor(CGPoint(x: side, y: p.y - y), CGPoint(x: side, y: p.y + y)) { p.x = cx }
    }
    if cy != p.y {
      let side = cy > p.y ? area.frame.minY - 0.1 : area.frame.maxY + 0.1
      if !neighbor(CGPoint(x: p.x - x, y: side), CGPoint(x: p.x + x, y: side)) { p.y = cy }
    }
    return p
  }

  func updateGuideSwimmers(_ body: CGRect, at t: Double, move: SchoolMove) {
    let ids = journey.equippedCompanions
    if guideSwimmers.count != ids.count
      || !guideSwimmers.indices.allSatisfy({ guideSwimmers[$0].id == ids[$0] })
    {
      guideSwimmers = ids.map { id in
        guideSwimmers.first { $0.id == id } ?? GuideSwimmer(id: id, at: t, pose: swimmingPose)
      }
    }
    for i in guideSwimmers.indices {
      guideSwimmers[i].swim(
        with: self, body: body, at: t, move: move, family: companionImage != nil)
    }

    // Nudge targets apart before moving any swimmer.
    guard !guideSwimmers.isEmpty else { return }
    let c = cos(pitch)
    let s = sin(pitch)
    let length = body.width * (0.48 - 0.21 * swimmingPose.bank)
    let depth = body.height * 0.37
    for _ in 0..<3 {
      var crowded = false
      for i in guideSwimmers.indices {
        let a = guideSwimmers[i].frame
        var p = CGPoint(x: a.midX, y: a.midY)
        func separate(_ b: CGRect, fraction: Double) -> CGPoint {
          let dx = p.x - b.midX
          let dy = p.y - b.midY
          let overlapX = (a.width + b.width) * 0.5 + 1 - abs(dx)
          let overlapY = (a.height + b.height) * 0.5 + 1 - abs(dy)
          guard min(overlapX, overlapY) > 0 else { return .zero }
          crowded = true
          if overlapX < overlapY {
            return CGPoint(x: (dx < 0 ? -1 : 1) * overlapX * fraction, y: 0)
          }
          return CGPoint(x: 0, y: (dy < 0 ? -1 : 1) * overlapY * fraction)
        }
        if companionImage != nil {
          let delta = separate(companionBox, fraction: 1)
          p.x += delta.x
          p.y += delta.y
        }
        for j in guideSwimmers.indices where i != j {
          let delta = separate(guideSwimmers[j].frame, fraction: 0.6)
          p.x += delta.x
          p.y += delta.y
        }
        // Keep the center clear of the head and flukes as the whale tilts.
        let x = p.x - body.midX
        let y = p.y - body.midY
        let clearance = hypot(
          (x * c + y * s) / (length + a.width * 0.60),
          (y * c - x * s) / (depth + a.height * 0.60))
        if clearance > 0 && clearance < 1 {
          p.x = body.midX + x / clearance
          p.y = body.midY + y / clearance
        }
        let bounds = swimmerBounds(a, guideSwimmers[i].pitch)
        let center = nearWhale(p, body: body, size: bounds.size)
        guideSwimmers[i].place(at: center)
        if center != p { crowded = true }
      }
      if !crowded { break }
    }
    for i in guideSwimmers.indices {
      guideSwimmers[i].approach(body)
      // Even when destinations are clear, the paths between them can cross.
      // Use round shoulders here so the two animals slide past one another.
      for j in 0..<i {
        let a = guideSwimmers[i].frame
        let b = guideSwimmers[j].frame
        let x = a.midX - b.midX
        let y = a.midY - b.midY
        let gap = hypot(2 * x / (a.width + b.width), 2 * y / (a.height + b.height))
        guard gap > 0 && gap < 1 else { continue }
        let weight = (1 / gap - 1) * 0.5
        guideSwimmers[i].place(at: CGPoint(x: a.midX + x * weight, y: a.midY + y * weight))
        guideSwimmers[j].place(at: CGPoint(x: b.midX - x * weight, y: b.midY - y * weight))
      }
    }
    for i in guideSwimmers.indices { guideSwimmers[i].finishStroke(body, with: self) }
  }
}
