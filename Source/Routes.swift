import AppKit

extension SwiftWhale {
  func layoutDisplays() {
    let screens = Array(NSScreen.screens.prefix(32))
    if layout != screens || screenIndex >= screens.count {
      for w in windows { w?.orderOut(nil) }
      layout = screens
      windows = Array(repeating: nil, count: screens.count)
      screenIndex = 0
      priorScreen = -1
      serial = 0
      visits = Array(repeating: 0, count: screens.count)
    }
    physical = screens.map { Display(frame: $0.frame, safe: $0.visibleFrame) }
    displays = physical
    loadAlignment()
  }
  func screen(at p: CGPoint) -> Int { displays.firstIndex { $0.frame.contains(p) } ?? screenIndex }
  func begin() {
    guard !NSScreen.screens.isEmpty && !blocked() else {
      restart(15)
      return
    }
    configure()
    layoutDisplays()
    if first {
      screenIndex = screen(at: pointer())
      var edge = Passage()
      if game == 0 && countScreens == 2 && lane == 0 && linkScreens(displays[0], displays[1], &edge)
        && !edge.vertical && abs(displays[0].safe.minY - displays[1].safe.minY) > 1
      {
        screenIndex = displays[0].safe.minY < displays[1].safe.minY ? 0 : 1
      }
      priorScreen = -1
    }
    sea = displays[screenIndex].safe
    right.toggle()
    start = now()
    last = start
    phase = 0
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
    breath = awake ? 1.8 : Double.random(in: 5...22)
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
      positionNow = CGPoint(
        x: sea.minX + sea.width * Double.random(in: 0.25...0.75),
        y: sea.minY + sea.height * Double.random(in: 0.2...0.8))
      roamFrom(positionNow)
    }
    swimmingPose = Swimming(right: right)
    if game != 0 {
      let initial = game
      game = 0
      trigger(initial)
    }
    quick = game != 0
    setCadence(quick)
    frame(timer)
  }
  func neighbor(excluding: Int) -> (Int, Passage) {
    serial += 1
    visits[screenIndex] = serial
    var best = -1
    var link = Passage()
    for i in displays.indices where i != screenIndex && i != excluding {
      var p = Passage()
      if linkScreens(displays[screenIndex], displays[i], &p)
        && (best < 0 || visits[i] < visits[best])
      {
        best = i
        link = p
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
    if hasAlignment && alignment.side >= 0 {
      pass.calibrated = true
      pass.crossingY = guideY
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
    pitch = pass.vertical ? (right ? 1.0 : -1.0) * pass.dir * 0.72 : pitchForStep(here, ahead, pass)
    travel += speed * dt / max(1, hypot(here.x - ahead.x, here.y - ahead.y))
    if travel >= length {
      priorScreen = screenIndex
      screenIndex = next
      sea = displays[screenIndex].safe
      chooseNext()
    }
    return here
  }
  func roamFrom(_ p: CGPoint) {
    screenIndex = screen(at: p)
    sea = displays[screenIndex].safe
    path[3] = p
    path[2] = CGPoint(x: p.x + (right ? -90 : 90), y: p.y)
    pathU = 1
    gateStage = 0
    localLegs = 0
    roamAngle = 0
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
      if dest >= 0 {
        destination = dest
        var side = limit(
          gate.lo + Double.random(in: 0.18...0.82) * (gate.hi - gate.lo), gate.lo + margin,
          gate.hi - margin)
        if hasAlignment && !gate.vertical { side = guideY }
        let advance = margin * gate.dir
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
    path[3] = CGPoint(x: tx, y: ty)
    path[2] = CGPoint(
      x: tx - dx * min(240, 0.42 * abs(tx - a.x)),
      y: limit(ty + Double.random(in: -95...95), area.minY, area.maxY))
  }
  func roam(_ dt: Double) -> CGPoint {
    if pathU >= 1 { planLeg() }
    var p = onCurve(pathU)
    let cruise = speed * 1.12
    var dist = dt * cruise * (1 - 0.38 * swimmingPose.bank)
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
    // Look along the tangent roughly half a turn ahead. Keep the previous
    // heading through vertical runs instead of flickering on small x changes.
    if game != 2 && game != 4 && dt > 0 {
      let lead = swimmingPose.turnTime * 0.45
      let du = min(0.16, 0.015 * cruise * lead / max(1, hypot(dx, dy)))
      let future = min(0.985, pathU + du)
      let a = onCurve(future)
      let b = onCurve(future + 0.015)
      if abs(b.x - a.x) > max(0.1, abs(b.y - a.y) * 0.04) { right = b.x > a.x }
    }
    let angle = limit(atan2(dy, abs(dx)) * 0.8, -0.8, 0.8)
    roamAngle += (angle - roamAngle) * min(1, dt * 5)
    pitch = (right ? 1.0 : -1.0) * roamAngle
    return p
  }
}
