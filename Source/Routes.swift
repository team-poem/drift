import AppKit

extension SwiftWhale {
  // A full-screen transition can hide the Dock or menu bar without changing
  // the displays. Refresh the usable area without tearing down any panels.
  func refreshVisibleFrames(_ screens: [NSScreen]) -> Bool {
    guard !screens.isEmpty, layout.count == screens.count,
      physical.count == screens.count, screens.indices.contains(screenIndex)
    else { return false }
    let number = NSDeviceDescriptionKey("NSScreenNumber")
    for (i, screen) in screens.enumerated() {
      guard let id = screen.deviceDescription[number] as? UInt32,
        id == layout[i].deviceDescription[number] as? UInt32,
        screen.frame == physical[i].frame
      else { return false }
    }
    layout = screens
    if screens.indices.contains(where: { screens[$0].visibleFrame != physical[$0].safe }) {
      physical = screens.map { Display(frame: $0.frame, safe: $0.visibleFrame) }
      displays = physical
      sea = displays[screenIndex].safe
      refreshDisplayGuides()
    }
    return true
  }
  func layoutDisplays(_ screens: [NSScreen] = NSScreen.screens) {
    let geometry = screens.map { Display(frame: $0.frame, safe: $0.visibleFrame) }
    if layout != screens || screenIndex >= screens.count
      || !physical.elementsEqual(geometry, by: { $0.frame == $1.frame && $0.safe == $1.safe })
    {
      for w in windows { w?.orderOut(nil) }
      layout = screens
      windows = Array(repeating: nil, count: screens.count)
      screenIndex = 0
      chaseLink = nil
      priorScreen = -1
      serial = 0
      workArea = WorkArea()
      visits = Array(repeating: 0, count: screens.count)
    }
    physical = geometry
    displays = physical
    loadAlignment()
  }
  func screen(at p: CGPoint) -> Int { displays.firstIndex { $0.frame.contains(p) } ?? screenIndex }
  func begin() {
    let screens = NSScreen.screens
    guard !screens.isEmpty, !blocked(), screens.allSatisfy({ !$0.visibleFrame.isEmpty }) else {
      restart(15, displayInterrupted: true)
      return
    }
    configure()
    layoutDisplays(screens)
    let recovery = lane == 3 && game == 0
      ? interruptedSwim?.resolve(displays, ids: screens.map { $0.driftID }) : nil
    interruptedSwim = nil
    if let recovery {
      screenIndex = recovery.0
    } else if first {
      screenIndex = screen(at: pointer())
      if game == 0 && lane == 0 {
        let startScreen = screenIndex
        for link in displayLinks where !link.vertical {
          if let neighbor = link.other(startScreen),
            displays[neighbor].safe.minY < displays[screenIndex].safe.minY - 1
          {
            screenIndex = neighbor
          }
        }
      }
      priorScreen = -1
    }
    sea = displays[screenIndex].safe
    if recovery == nil { right.toggle() }
    start = now()
    last = start
    if recovery == nil { phase = 0 }
    diving = 0
    focus = 0
    keyAt = start
    inputIdle = false
    readAt = 0
    target = base
    scale = base
    speed = desired()
    attenuation = 1
    chaseX = sea.width / 2
    chaseY = 100
    heartUntil = 0
    score = 0
    x = game != 0 ? sea.width / 2 : first ? sea.width * 0.20 : -112 * base * 0.55
    breath = -100  // Automatic breaths follow the surfacing stroke.
    rest = Double.random(in: 0...1)
    depth = 47 * base + rest * 34
    next = -1
    entering = false
    if countScreens > 1 && game == 0 && lane != 3 {
      priorScreen = -1
      chooseNext()
      if next >= 0 {
        if first {
          let distance = abs(
            pass.edge
              - (pass.vertical ? laneY(displays[screenIndex], Int32(lane), depth) : sea.midX))
          if pass.vertical {
            travel = max(0, distance - min(distance * 0.7, 190 * base))
          } else {
            let gap = abs(
              laneY(displays[next], Int32(lane), depth)
                - laneY(displays[screenIndex], Int32(lane), depth))
            let approach = limit(1.65 * gap, 180 * base, 640 * base) + 112 * base * 0.59 + 10
            travel = max(0, distance - approach - max(145 * base, 2 * speed))
          }
        } else {
          entering = true
          x = -112 * base * 0.55
        }
      }
    }
    awake = false
    first = false
    swimming = true
    positionNow = CGPoint(x: sea.midX, y: laneY(displays[screenIndex], Int32(lane), depth))
    if lane == 3 {
      positionNow = recovery?.1 ?? CGPoint(
        x: sea.minX + sea.width * Double.random(in: 0.25...0.75),
        y: sea.minY + sea.height * Double.random(in: 0.2...0.8))
      roamFrom(positionNow)
    }
    if recovery == nil { swimmingPose = Swimming(right: right) }
    if game != 0 {
      let initial = game
      game = 0
      trigger(initial)
    }
    quick = game != 0
    setCadence(quick)
    frame(timer)
  }
  private func activity(on screen: Int) -> Double {
    guard lane == 3, !quietPod, workArea.started != 0 else { return 0 }
    let frame = displays[screen].frame
    return workActivity(&workArea, frame.minX, frame.minY, frame.width, frame.height)
  }
  func neighbor(excluding: Int) -> (Int, Passage) {
    serial += 1
    visits[screenIndex] = serial
    var best = -1
    var bestScore = Double.infinity
    var link = Passage()
    for candidate in displayLinks {
      guard let i = candidate.other(screenIndex), i != excluding else { continue }
      // A busy display loses a tie but doesn't fall out of the rotation.
      let score = Double(visits[i]) + 2 * activity(on: i)
      if score < bestScore {
        bestScore = score
        best = i
        link = candidate.passage(from: screenIndex)
      }
    }
    return (best, link)
  }
  func chooseNext() {
    (next, pass) = neighbor(excluding: priorScreen)
    travel = 0
    guard next >= 0 else {
      length = sea.width
      x = length / 2
      return
    }
    let a = displays[screenIndex]
    let b = displays[next]
    length = max(
      1,
      pass.vertical
        ? abs(laneY(a, Int32(lane), depth) - laneY(b, Int32(lane), depth))
        : abs(a.safe.midX - b.safe.midX))
    right = pass.vertical ? b.safe.midX >= a.safe.midX : pass.dir > 0
  }
  func swim(_ dt: Double, bob: Double) -> CGPoint {
    let a = displays[screenIndex]
    let b = displays[next]
    let u = travel / length
    let here = crossing(a, b, pass, u, Int32(lane), depth, base, bob)
    let ahead = crossing(a, b, pass, u + 1 / length, Int32(lane), depth, base, bob)
    // Include the local correction in the tangent. A short vertical
    // approach with a large horizontal adjustment can otherwise accelerate.
    var p = here
    var q = ahead
    if pass.calibrated && (pass.vertical ? p.y < pass.edge : p.x > pass.edge) {
      if let t = projection(at: p) { p = mapPoint(t, p, true) }
      if let t = projection(at: q) { q = mapPoint(t, q, true) }
    }
    pitch = pass.vertical ? (right ? 1.0 : -1.0) * pass.dir * 0.72 : pitchForStep(p, q, pass)
    travel += speed * dt / max(1, hypot(p.x - q.x, p.y - q.y))
    if travel >= length {
      priorScreen = screenIndex
      screenIndex = next
      sea = displays[screenIndex].safe
      chooseNext()
    }
    return here
  }
  func roamFrom(_ p: CGPoint) {
    course.mode = 0
    screenIndex = screen(at: p)
    sea = displays[screenIndex].safe
    path[3] = p
    path[2] = CGPoint(x: p.x + (right ? -90 : 90), y: p.y)
    pathU = 1
    gateStage = 0
    localLegs = 0
    roamAngle = 0
    turnDrift = 0
    next = -1
    entering = false
  }
  func onCurve(_ t: Double) -> CGPoint {
    func blend(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
      CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
    let b = blend(path[1], path[2])
    return blend(blend(blend(path[0], path[1]), b), blend(b, blend(path[2], path[3])))
  }
  func planLeg() {
    let a = path[3]
    let vx = a.x - path[2].x
    let vy = a.y - path[2].y
    let margin = 90 * base
    path[0] = a
    pathU = 0
    // A straight leg keeps the entire whale aligned as it crosses the shared edge.
    if gateStage == 1 {
      for i in 1...3 {
        let k = Double(i) * 2 / 3
        path[i] = CGPoint(x: a.x + k * gateDelta.x, y: a.y + k * gateDelta.y)
      }
      gateStage = 2
      return
    }
    if gateStage == 2 {
      screenIndex = destination
      sea = displays[screenIndex].safe
      gateStage = 0
      localLegs = 0
    }
    let area = sea.insetBy(dx: min(margin, sea.width * 0.2), dy: min(margin, sea.height * 0.2))
    let d = max(1, hypot(vx, vy))
    path[1] = CGPoint(
      x: limit(a.x + vx / d * 180, area.minX, area.maxX),
      y: limit(a.y + vy / d * 180, area.minY, area.maxY))
    if localLegs >= 2 {
      let (dest, gate) = neighbor(excluding: -1)
      // When the only way out leads into active work, stay for one more leg.
      if dest >= 0 && (localLegs > 2 || activity(on: dest) - activity(on: screenIndex) < 0.4) {
        destination = dest
        var side = limit(
          gate.lo + Double.random(in: 0.18...0.82) * (gate.hi - gate.lo), gate.lo + margin,
          gate.hi - margin)
        var distance = margin
        if gate.calibrated, let link = connection(screenIndex, dest) {
          side = gate.crossingY
          distance = approachLength(link)
        }
        let advance = distance * gate.dir
        gateDelta = gate.vertical ? CGPoint(x: 0, y: advance) : CGPoint(x: advance, y: 0)
        let edge = gate.vertical ? CGPoint(x: side, y: gate.edge) : CGPoint(x: gate.edge, y: side)
        path[3] = CGPoint(x: edge.x - gateDelta.x, y: edge.y - gateDelta.y)
        path[2] = CGPoint(x: edge.x - 2 * gateDelta.x, y: edge.y - 2 * gateDelta.y)
        gateStage = 1
        return
      }
    }
    localLegs += 1
    let forward = abs(a.x - area.midX) < area.width * 0.25 ? right : a.x < area.midX
    let dx: Double = forward ? 1 : -1
    let tx = limit(a.x + dx * Double.random(in: 460...1220), area.minX, area.maxX)
    let ty =
      area.minY + (a.y > area.midY ? Double.random(in: 0...0.4) : Double.random(in: 0.6...1))
      * area.height
    let bx = tx - dx * min(240, 0.42 * abs(tx - a.x))
    let by = limit(ty + Double.random(in: -95...95), area.minY, area.maxY)
    var end = ty
    if activity(on: screenIndex) > 0 {
      end = workRouteY(&workArea, base, area.minY, area.maxY, a.x, a.y, path[1].x, path[1].y,
                       bx, by, tx, ty)
    }
    path[3] = CGPoint(x: tx, y: end)
    path[2] = CGPoint(x: bx, y: limit(by + (end - ty), area.minY, area.maxY))
  }
  func guideCourse(_ dt: Double, _ pointer: CGPoint, busy: Bool) {
    let local = !usesFixedPath && !quietPod && !busy && !resting && gateStage == 0
      && game == 0 && trick == 0 && returnStart == 0 && diving == 0
    let visit = local && idleActions && growing && inputIdle && focus == 0 && party.idle >= 3
      && ambient.active == 0 && reaction.kind == 0 && reaction.depth == 0
      && ocean.breathing == 0 && !swimmingPose.turning
      && socialSwim.mode == 0 && ocean.day.elapsed == 0 && ocean.detour == 0
      && look < 0.05 && touch.hover == 0 && attenuation > 0.88
    if course.mode == 0 && (!local || (focus < 3 && !visit)) {
      course.cooldown = max(0, course.cooldown - dt)
      if party.idle < 3 { course.wait = 0 }
      return
    }
    var p = onCurve(pathU)
    p.x += turnDrift
    let action = coursePlan(&course, dt, party.seed, p.x - sea.minX, p.y - sea.minY,
                            pointer.x - sea.minX, pointer.y - sea.minY, sea.width, sea.height,
                            scale, swimmingPose.heading, speed * 1.12, focus, party.idle,
                            visit ? Int32(journey.whale.bond) : 0, local ? 1 : 0, visit ? 1 : 0,
                            sea.contains(pointer) ? 1 : 0, pathU >= 1 ? 1 : 0)
    guard action != 0 && gateStage == 0 && !usesFixedPath && !chasing else { return }
    // Restart at the route center, before the breathing and stroke offsets.
    turnDrift = 0
    if action < 0 {
      path[3] = p
      path[2] = CGPoint(x: p.x - swimmingPose.heading * 70, y: p.y - sin(roamAngle) * 70)
      pathU = 1
      return
    }
    let end = CGPoint(x: sea.minX + course.x, y: sea.minY + course.y)
    let dx = (end.x - p.x) / 3
    let lead = min(48, abs(dx)) * sin(roamAngle)
    path[0] = p
    path[1] = CGPoint(x: p.x + dx, y: limit(p.y + lead, min(p.y, end.y), max(p.y, end.y)))
    path[2] = CGPoint(x: end.x - dx, y: end.y)
    path[3] = end
    pathU = 0
  }

  func roam(_ dt: Double) -> CGPoint {
    if pathU >= 1 { planLeg() }
    var p = onCurve(pathU)
    let cruise = speed * 1.12
    // A new leg can double back at a screen edge. Hold its horizontal
    // distance until the body catches up, keeping vertical runs continuous.
    let tangent = onCurve(min(1, pathU + 0.01))
    let tx = tangent.x - p.x, ty = tangent.y - p.y
    let projection = tx * swimmingPose.heading / max(0.001, hypot(tx, ty))
    let horizontal = abs(tx) > max(0.001, abs(ty) * 0.04)
    let reversing = projection < 0 && horizontal
    let natural = !quietPod && game == 0 && trick == 0 && !holding && gateStage == 0 && dt > 0
    oceanHelm(&ocean.helm, party.seed, Int32(kind), Int32(lookState.stage), swimmingPose.heading,
              (horizontal ? tx > 0 : right) ? 1 : 0, natural ? 1 : 0)
    // Keep incoming momentum until the nose reaches the front view.
    // Repay that distance on exit instead of adding it to the path speed.
    let heading = swimmingPose.heading
    let step = dt * cruise
    let vertical = oceanVertical(ty / max(0.001, hypot(tx, ty)))
    var advance = oceanAdvance(vertical, heading, reversing ? 1 : 0)
    if reversing && gateStage != 2 {
      let room = heading > 0 ? sea.maxX - p.x : p.x - sea.minX
      let reach = ocean.helm.active != 0 ? ocean.helm.radius : 1
      let radius = max(0, min(36 * scale * reach, room - 56 * scale))
      let coast = smooth((radius - abs(turnDrift)) / max(1, radius))
      turnDrift += heading * step * coast * (1 - vertical) - advance * step * tx / max(0.001, hypot(tx, ty))
    } else if turnDrift != 0 && step > 0 {
      let unwind = min(abs(turnDrift), step * abs(heading) * 0.74)
      turnDrift += turnDrift > 0 ? -unwind : unwind
      advance = max(0, advance - unwind / step)
    }
    var dist = dt * cruise * advance
    for _ in 0..<12 {
      if dist <= 0 || pathU >= 1 { break }
      let du = min(0.01, 1 - pathU)
      let trial = onCurve(pathU + du)
      let n = hypot(trial.x - p.x, trial.y - p.y)
      pathU += du * min(1, dist / max(0.0001, n))
      dist -= n
      p = onCurve(pathU)
    }
    let ahead = onCurve(min(1, pathU + 0.015))
    let dx = ahead.x - p.x
    let dy = ahead.y - p.y
    // Steering and braking must agree on which side of a bend we are on.
    // Looking farther ahead for steering can reverse the turn on every frame
    // while braking holds the swimmer on the incoming side of the bend.
    if game != 2 && game != 4 && trick != 2 && trick != 3 && dt > 0 && horizontal {
      right = tx > 0
    }
    let angle = cruisePitch(dx, dy)
    roamAngle += (angle - roamAngle) * (1 - exp(-dt * 5))
    pitch = (right ? 1.0 : -1.0) * roamAngle
    p.x += turnDrift
    return p
  }
}
