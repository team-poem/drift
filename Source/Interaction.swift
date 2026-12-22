import AppKit

extension SwiftWhale {
  func clearTouch() {
    releasePointer()
    returnStart = 0
    queued = 0
  }
  func releasePointer() {
    touch = Gesture()
    holding = false
    dragging = false
    clickDue = 0
    hoverUntil = 0
    loveUntil = 0
    look = 0
    for w in windows { w?.ignoresMouseEvents = true }
  }
  func resume(at point: CGPoint, time t: Double) {
    swimmingPose.edgeDuration = 0
    chaseLink = nil
    screenIndex = screen(at: point)
    sea = displays[screenIndex].safe
    priorScreen = -1
    focus = 0
    diving = 0
    if lane == 3 {
      roamFrom(point)
      returnStart = 0
      hoverUntil = t + 0.65
      return
    }
    if countScreens > 1 { chooseNext() } else { next = -1 }
    x = right ? point.x - sea.minX : sea.maxX - point.x
    entering = next >= 0
    if next >= 0 && !pass.vertical && x > sea.width / 2 {
      travel = min(length * 0.95, x - sea.width / 2)
      entering = false
    }
    returnFrom = point
    returnStart = t
    returnDuration = limit(
      0.9 + abs(point.y - laneY(displays[screenIndex], Int32(lane), depth)) / 240, 1.2, 5.5)
  }
  func trigger(_ action: Int, manual: Bool = true) {
    if manual && trick == 8 {
      queued = action
      return
    }
    if chasing {
      let stop = action == game && game != 5
      cancelPlay()
      if stop {
        updateBar()
        return
      }
    }
    if game != 0 {
      if action != game { queued = action }
      return
    }
    if action == 5 {
      startDrop(source: nil)
      return
    }
    if manual && trick != 8 { reward { $0.play() } }
    game = action
    playStart = now()
    focus = 0
    diving = 0
    resultUntil = 0
    touch = Gesture()
    hoverUntil = 0
    if chasing {
      startChase()
      if action == 6 {
        bait.prepare(0xffb353, hunt: true, region: habitat)
        placePrey(at: mouth(positionNow), time: playStart)
      }
      updateBar()
    }
    if game == 2 || game == 4 {
      impactSet = false
      jumpHeight = actionHeight(kind, game == 4) * base
      if growing && lookState.stage == 0 { jumpHeight *= 0.76 }
    }
  }
  func handle(_ event: NSEvent) {
    guard swimming && !aligning else { return }
    handleTouch(event.type, pointer(), event.modifierFlags.contains(.option), now())
  }
  func handleTouch(_ type: NSEvent.EventType, _ m: CGPoint, _ option: Bool, _ t: Double) {
    if type == .leftMouseDown {
      guard option && game == 0 && trick == 0 && direct else { return }
      holding = true
      dragging = false
      pressed = m
      grabbed = positionNow
      doubleTap = clickDue > t
      clickDue = 0
    } else if holding {
      if !dragging && hypot(m.x - pressed.x, m.y - pressed.y) > 4 {
        if let transform = projection(at: grabbed),
          physical[Int(transform.side)].frame.contains(pressed)
        {
          grabbed = mapPoint(transform, grabbed, true)
        }
        dragging = true
      }
      if type == .leftMouseUp {
        holding = false
        if dragging {
          dragging = false
          let area = displays[screen(at: m)].safe
          let end = CGPoint(
            x: limit(grabbed.x + m.x - pressed.x, area.minX + 56 * scale, area.maxX - 56 * scale),
            y: limit(grabbed.y + m.y - pressed.y, area.minY + 30 * scale, area.maxY - 30 * scale))
          resume(at: end, time: t)
          if lane != 3 { returnStart = t + 1.1 }
          hoverUntil = t + 1.4
        } else if doubleTap {
          trigger(2)
        } else {
          clickDue = t + NSEvent.doubleClickInterval
        }
      }
    }
  }
  func gestures(_ m: CGPoint, time t: Double, delta dt: Double) -> Double {
    let option = NSEvent.modifierFlags.contains(.option)
    let down = NSEvent.pressedMouseButtons & 1 != 0
    if holding && !down { handleTouch(.leftMouseUp, m, option, t) }
    if clickDue != 0 && t >= clickDue {
      clickDue = 0
      trigger(1)
    }
    let local = hitPoint(m, at: positionNow)
    let dx = (local.x - positionNow.x) / scale
    let dy = (local.y - positionNow.y) / scale
    let armed = trick == 0 && direct && option && abs(dx) < 52 && abs(dy) < 22 && game == 0
    let ignore = !(armed || holding)
    for case let w? in windows where w.ignoresMouseEvents != ignore {
      w.ignoresMouseEvents = ignore
    }
    if direct && !holding && trick == 0 && game == 0 && clickDue == 0 && !down {
      let action = observeGesture(&touch, dx, dy, t, dt)
      if touch.hover >= 0.98 { hoverUntil = t + 0.45 }
      if action == Pat {
        reward { $0.play() }
        loveUntil = t + 1.35
        hoverUntil = t + 0.7
      }
      if action == Spin {
        turnSign = touch.spinDirection
        trigger(4)
      }
    } else {
      touch = Gesture()
    }
    let stopped = holding || armed || clickDue != 0 || hoverUntil > t
    let engaged = stopped || loveUntil > t
    look += ((engaged && game == 0 ? 1 : 0) - look) * min(1, dt * 8)
    if engaged || game != 0 || trick != 0 {
      focus = 0
      diving = 0
    }
    let fast =
      trick != 0 || swimmingPose.turning || abs(swimmingPose.slope) > 0.22 || game != 0 || holding
      || loveUntil > t || returnStart != 0 || abs(touch.angleSum) > 1
    if fast != quick || needsHighCadence != highCadence {
      quick = fast
      setCadence(fast)
    }
    return stopped ? 0 : touch.hover > 0 ? 0.02 : abs(touch.angleSum) > 1 ? 0.15 : 1
  }
  func hop(to goal: Int) -> Int {
    if goal == screenIndex { return goal }
    var queue = [screenIndex]
    var parents = [screenIndex: screenIndex]
    var i = 0
    while i < queue.count {
      let a = queue[i]
      i += 1
      for link in displayLinks {
        guard let b = link.other(a), parents[b] == nil else { continue }
        parents[b] = a
        queue.append(b)
        if b == goal {
          var node = b
          while let parent = parents[node], parent != screenIndex { node = parent }
          return node
        }
      }
    }
    return screenIndex
  }
  func follow(_ m: CGPoint, age: Double, dt: Double) {
    var p = CGPoint(x: sea.minX + chaseX, y: sea.minY + chaseY)
    var target = m
    let goal = screen(at: m)
    let mx = 56 * scale
    let my = 30 * scale
    // Finish crossing the active pair before turning toward a new goal.
    // This keeps a fast-moving cursor from selecting a different edge while
    // the whale still spans two screens.
    if let chase = chaseLink {
      let edge = chase.link.passage(from: chase.from)
      let progress = ((edge.vertical ? p.y : p.x) - edge.edge) * edge.dir
      if progress >= chase.reach { chaseLink = nil }
    }
    let dest = chaseLink.flatMap { $0.link.other($0.from) } ?? hop(to: goal)
    let route = chaseLink?.link ?? (dest == screenIndex ? nil : connection(screenIndex, dest))
    if let link = route {
      let edge = link.passage(from: chaseLink?.from ?? screenIndex)
      let distance = abs((edge.vertical ? p.y : p.x) - edge.edge)
      let across = edge.vertical ? p.x : p.y
      let margin = edge.vertical ? mx : my
      let through =
        edge.calibrated
        ? edge.crossingY : limit(across, edge.lo + margin, edge.hi - margin)
      var toward = edge.edge + edge.dir * 28
      if edge.calibrated {
        let run = chaseLink?.reach ?? approachLength(link)
        if chaseLink == nil && abs(across - through) < 2 && distance >= run - 1 {
          chaseLink = DisplayTransfer(from: screenIndex, link: link, reach: run)
        }
        if chaseLink != nil {
          toward += edge.dir * run
        } else {
          toward = edge.edge - edge.dir * run
        }
      } else if abs(across - through) > 1 && distance > 1 {
        toward = edge.edge - edge.dir * (edge.vertical ? my : mx)
      }
      target = edge.vertical ? CGPoint(x: through, y: toward) : CGPoint(x: toward, y: through)
    } else {
      target.x = limit(m.x, sea.minX + 20 * scale, sea.maxX - 20 * scale)
      target.y = limit(m.y, sea.minY + my, sea.maxY - my)
    }
    if abs(target.x - p.x) > mx { right = target.x > p.x }
    let nose = swimmingPose.heading * (game == 3 ? 36 : kind >= 4 ? 46 : 43) * scale
    if route == nil { target.x = limit(target.x - nose, sea.minX + mx, sea.maxX - mx) }
    let dx = target.x - p.x
    let dy = target.y - p.y
    let approach = game == 5 ? smooth(age / 0.52) : 1
    let top = game == 5 ? (dest == screenIndex ? Bait.approachSpeed : 545.0) : 640
    let step = approach * min(dt * 5, dt * top / max(1, hypot(dx, dy)))
    p.x += dx * step
    p.y += dy * step
    if dest != screenIndex && displays[dest].frame.contains(p) {
      screenIndex = dest
      sea = displays[dest].safe
      if game == 5 { setChaseLimit(from: p, elapsed: age) }
    }
    chaseX = p.x - sea.minX
    chaseY = p.y - sea.minY
    if game == 3 && route == nil && hypot(m.x - p.x - nose, m.y - p.y) < 32 * scale
      && age > heartUntil
      && (score == 0 || hypot(m.x - lastCatch.x, m.y - lastCatch.y) >= 80)
    {
      lastCatch = m
      score += 1
      heartUntil = age + 0.72
    }
  }
}
