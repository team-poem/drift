import AppKit
import QuartzCore

extension SwiftWhale {
  var usesFixedPath: Bool { lane != 3 }

  var swimRestartDelay: TimeInterval {
    let rest = usesFixedPath ? prefs.double(forKey: "interval") : 0
    return 0.15 + max(diving == 0 ? 0 : 12, rest)
  }

  // Inspect idle intervals only. No event tap, keystrokes or extra timer.
  func inputAge(keyIdle: Double) -> Double {
    guard NSEvent.pressedMouseButtons == 0 else { return 0 }
    func idle(_ event: CGEventType) -> Double {
      CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: event)
    }
    return min(keyIdle, idle(.mouseMoved), idle(.scrollWheel), idle(.leftMouseDown),
               idle(.rightMouseDown), idle(.otherMouseDown), idle(.flagsChanged))
  }

  func inputIsQuiet(keyIdle: Double) -> Bool {
    inputAge(keyIdle: keyIdle) >= 3
  }

  func allowHabitatLife(near: Bool, active: Bool) -> Bool {
    growing && habitatEnabled && !quietPod && inputIdle && !near && !active
      && focus < 1 && deadline == 0 && !paused && !aligning && !bait.isChasing
      && !locked && !sleeping && diving == 0 && journey.equippedCompanions.isEmpty && partner < 0 && party.mask == 0 && !resting
  }

  func updateActivity(at t: Double, keyIdle: Double, quiet: Bool) {
    inputIdle = quiet
    // Input gates new drops in idleForPlay. A click or scroll during the fall
    // must not cancel a chase already in progress.
    if deadline > 0 { deferAutomaticDrop(at: t) }
    focus = watchKeys ? min(15, max(0, focus + (t - keyAt) * (keyIdle < 2 ? 1 : -4))) : 0
    keyAt = t
  }

  func advance() {
    let t = CACurrentMediaTime()
    let dt = min(0.15, t - last)
    last = t
    if t >= readAt {
      if blocked() {
        restart(10, displayInterrupted: true)
        return
      }
      sample()
      readAt = t + 4
    }
    let mouse = pointer()
    if let previous = lastPointer, previous != mouse {
      inputIdle = false
      lastInput = t
      pointerMovedAt = t
    }
    lastPointer = mouse
    if t - keyAt >= (ocean.breathing > 0 || party.mask != 0 || ambient.active != 0 || ambient.automaticSignature != 0 ? 0.10 : 0.25) {
      let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
      let since = inputAge(keyIdle: idle)
      lastInput = max(lastInput, t - since)
      updateActivity(at: t, keyIdle: idle, quiet: t - lastInput >= 3 && popover == nil)
    }
    advance(at: t, dt: dt, pointer: mouse)
  }

  private func swimRhythm(_ elapsed: Double, _ dt: Double, _ mouse: CGPoint, at t: Double) -> OceanFrame {
    let cruise = game == 0 && trick == 0 && !holding && ambient.active == 0 && !resting
      && returnStart == 0 && gateStage != 2 && look < 0.05 && touch.hover == 0
    let free = cruise && inputIdle && party.idle >= 3 && popover == nil && deadline == 0
      && abs(mouse.x - positionNow.x) + abs(mouse.y - positionNow.y) > 130 * scale
    let canBreathe = idleActions && course.mode == 0 && reaction.depth == 0
      && !swimmingPose.turning && attenuation > 0.88
      && socialSwim.mode == 0 && (ocean.breathing > 0 || positionNow.y < sea.maxY - 71 * scale)
    let meal = game == 5 && bait.isChasing
    // Computing the frontier walks the pod. Refresh it only at a stroke boundary.
    let refresh = ocean.clock + 1.2 * dt >= ocean.duration || ocean.seed != lookState.seed
      || ocean.kind != Int32(kind) || ocean.region != Int32(habitat)
    let open = growing && refresh ? Int32(journey.furthestRegion) : ocean.unlocked
    oceanStep(&ocean, lookState.seed, Int32(kind), Int32(lookState.stage), Int32(habitat), open,
              dt, swimmingPose.inclination, swimmingPose.bank, react ? load : 0,
              cruise ? 1 : 0, free ? 1 : 0, canBreathe ? 1 : 0, quietPod ? 1 : 0,
              meal ? elapsed : -1, bait.destination.y - positionNow.y)
    if growing && refresh { party.anniversary = schoolAnniversary(Int32(clamping: journey.ageInDays)) }
    let calm = free && !quietPod && ocean.breathing == 0 && course.mode == 0
      && focus == 0 && ocean.detour == 0 && !aligning && dashboardPress == nil
    let subtle = calm && !swimmingPose.turning
    let canDive = subtle || (calm && reaction.depth > 0)
    let cue = driftGesture(&reaction, t, canDive ? 1 : 0)
    let hour = oceanHour(&ocean.day, t - start)
    let bond = growing && (ocean.day.pending > 0 || ocean.day.elapsed > 0) ? journey.whale.bond : 0
    oceanRoutine(&ocean, dt, party.idle, hour, Int32(bond), idleActions ? 1 : 0,
                 canDive ? 1 : 0, focus > 0 ? 1 : 0, quietPod ? 1 : 0, cue.rise)
    let unoccupied = subtle && gateStage == 0 && socialSwim.mode == 0
      && reaction.kind == 0 && cue.rise == 0 && attenuation > 0.88
    oceanVary(&ocean, party.seed, dt, !usesFixedPath && !quietPod ? 1 : 0, unoccupied ? 1 : 0)
    courseExpression(&course, &ocean.frame, positionNow.x - sea.minX, positionNow.y - sea.minY,
                     dt, scale, free && !quietPod ? 1 : 0)
    reactionBubble = cue.bubble
    ocean.frame.pace += cue.pace
    ocean.frame.beat += cue.beat
    ocean.frame.fin += cue.fin
    ocean.frame.roll += cue.roll
    ocean.frame.nod += cue.nod
    ocean.frame.curl += cue.curl
    if growing && subtle && reaction.kind == 0 && party.mask == 0 {
      ocean.frame.beat += schoolAnniversaryBeat(party.anniversary, party.idle)
    }
    return ocean.frame
  }

  func advance(at t: Double, dt: Double, pointer: CGPoint) {
    let age = t - start
    var mouse = pointer
    let busy = deadline != 0 || paused || aligning || sleeping || locked || holding
      || popover != nil || dashboardPress != nil
    partyClock(&party, max(0, t - lastInput), busy ? 1 : 0, dt)
    let drift = waterEase(party.rest)
    var step = dt * gestures(mouse, time: t, delta: dt) * (1 - 0.94 * drift)
    var elapsed = max(0, t - playStart)
    if game == 0 && trick == 0 && queued != 0 {
      let action = queued
      queued = 0
      trigger(action)
      elapsed = 0
    }
    var pose = Breach()
    let leap = game == 2 || game == 4
    // Finish the turn before loading a signature. A front-facing sprite
    // cannot show a side-on fluke strike, especially on a steep leg.
    if swimmingPose.turning && trick != 8 {
      if leap && elapsed <= dt + 0.001 {
        playStart = t
        elapsed = 0
        if trick == 5 || trick == 9 { trickStart = t }
      }
      if (trick == 2 || trick == 3) && t - trickStart <= dt + 0.001 { trickStart = t }
    }
    if trick == 2 {
      let u = (t - trickStart) / trickDuration
      step *= 1 - 0.89 * actionBlend(u)
    }
    if ambient.active != 0 {
      if holding {
        ambientStop(&ambient)
      } else {
        let uninterrupted = idleActions && party.idle >= 3 && inputIdle && !quietPod && !swimmingPose.turning
          && game == 0 && trick == 0 && gateStage != 2 && look < 0.05 && attenuation > 0.9
        ambientStep(&ambient, Int32(kind), dt, uninterrupted ? 1 : 0)
      }
    }
    let gesture = ambient.frame
    guideCourse(dt, pointer, busy: busy)
    let rhythm = swimRhythm(elapsed, dt, mouse, at: t)
    step *= (1 + gesture.pace) * (1 + rhythm.pace)
    swimmingPose.beat(age: age, dt: dt, species: kind, load: react ? load : 0,
                      stage: lookState.stage, reduced: quietPod)
    let cruiseRate =
      ageTempo(lookState.stage) * swimmingPose.cadence * (react ? 1.2 + 7.8 * load : 2)
      * sqrt(rate) * (game == 0 && trick == 0 ? seaCurrent(Int32(habitat), age) : 1)
      * (1 - 0.62 * look) * (1 - 0.78 * drift) * (1 + gesture.beat) * (1 + rhythm.beat)
    let feeding = (game == 5 && bait.isChasing) || game == 6
    if feeding || chaseDrive > 0 || chaseReach > 0 {
      let jaw = mouth(positionNow)
      let gap = feeding ? hypot(bait.point.x - jaw.x, bait.point.y - jaw.y) : .infinity
      chaseDrive = feedingEffort(chaseDrive, feeding ? hypot(pursuit.x, pursuit.y) : 0, Int32(kind), dt)
      chaseReach = feedingReach(chaseReach, gap, scale, dt)
    }
    phase += dt * feedingRate(Int32(kind), phase, cruiseRate, chaseDrive, chaseReach, quietPod ? 1 : 0)
    let impulse = swimmingPose.propulsion(phase)
    let thrust = game == 0 && trick == 0 ? impulse : 1
    speed = strokeSpeed(speed, desired() * thrust, Int32(kind), Int32(lookState.stage), dt,
                        game == 0 && trick == 0 && !quietPod ? 1 : 0)
    if game == 1 { step *= 1 - 0.78 * smooth(elapsed / 0.25) * smooth((3 - elapsed) / 0.35) }
    if leap {
      pose = actionPose(kind, elapsed, turnSign, game == 4)
      step *= actionStride(kind, pose, game == 4, speed, base)
      if lane == 3 {
        step *= actionTravel(Int32(kind), game == 4 ? 1 : 0, elapsed / actionDuration(kind, game == 4),
                             swimmingPose.inclination)
      }
    }
    if chasing { step = 0 }
    if returnStart != 0 { step *= smooth((t - returnStart) / 0.8) }
    if usesFixedPath && next < 0 && game != 0 {
      step *= smooth((sea.width - x - 45 * base) / (120 * base))
    }
    var rise = 0.0
    if usesFixedPath && !chasing && (next < 0 || entering) {
      rise = advanceLane(step, dt)
      if entering && x >= sea.width / 2 { entering = false }
    }
    let priorPitch = pitch
    pitch = 0
    scale += (target - scale) * dt * 0.5
    let recover = waterEase((t - bait.biteTime - 0.43) / 0.48)
    let bob = swimmingPose.heave(age - party.slowTime, phase) * (1 - pose.weight) * recover
    var p = CGPoint(
      x: right ? sea.minX + x : sea.maxX - x,
      y: laneY(displays[screenIndex], Int32(lane), depth) + bob + rise)
    if !usesFixedPath && !busy && !quietPod && game == 0 && trick == 0 && !resting {
      workSample(&workArea, t, pointer.x, pointer.y, NSEvent.pressedMouseButtons != 0 ? 1 : 0)
    } else if workArea.started != 0 {
      workArea = WorkArea()
    }
    if !usesFixedPath && !chasing {
      p = roam(step)
      p.y += bob * 0.46
    } else if !chasing && next >= 0 && !entering {
      p = swim(step, bob: bob)
    }
    let freeTurn = !usesFixedPath && !chasing && !holding && gateStage != 2 && !quietPod
    let arc = oceanSteer(&ocean, swimmingPose.heading, swimmingPose.bank, swimmingPose.inclination,
                        roamAngle, sea.maxY - p.y - 40 * scale, p.y - sea.minY - 40 * scale,
                        scale, freeTurn ? 1 : 0)
    p.y += arc.lift
    if returnStart != 0 && !chasing {
      let q = smooth((t - returnStart) / returnDuration)
      p.x = returnFrom.x + (p.x - returnFrom.x) * q
      p.y = returnFrom.y + (p.y - returnFrom.y) * q
      pitch *= q
      if q >= 1 { returnStart = 0 }
    }
    #if DRIFT_TEST
      if game == 3 {
        mouse = CGPoint(x: sea.midX + Double(Int(elapsed) % 2) * 120, y: sea.minY + 140)
      }
    #endif
    if chasing {
      if feeding {
        pitch = priorPitch
        preyStep(t, elapsed: elapsed, dt: dt)
      }
      if game == 5 {
        // Aim at the landing point, not the falling arc above it.
        mouse = elapsed < 1.65 ? bait.destination : bait.point
      }
      #if DRIFT_TEST
        if game == 6 { mouse = bait.point }
      #endif
      if game == 5 && bait.biteTime > 0 {
        let coast = exp(-dt * 10)
        pursuit.x *= coast
        pursuit.y *= coast
        chaseX += pursuit.x * dt
        chaseY += pursuit.y * dt
      } else {
        follow(mouse, age: elapsed, dt: dt)
      }
      p = CGPoint(x: sea.minX + chaseX, y: sea.minY + chaseY)
      let rise = game == 5 || game == 6 ? feedingPitch(pursuit.x, pursuit.y)
        : limit((p.y - positionNow.y) / max(1, dt * 480), -0.54, 0.54)
      pitch = (right ? 1.0 : -1.0) * rise
    }
    if !chasing && !holding {
      let room = 40 * scale
      let up = sea.maxY - p.y - room, down = p.y - sea.minY - room
      let avoid = lane == 3 && gateStage == 0 && !leap && trick == 0 && !quietPod
        && !resting && returnStart == 0 && !swimmingPose.turning && look < 0.05
        && touch.hover == 0 && abs(touch.angleSum) < 0.3 && dashboardPress == nil
      let lead = avoid
        ? workAhead(&workArea, p.x, p.y, swimmingPose.heading, 1, mouse.x, mouse.y, scale,
                    ocean.detour != 0 ? 1 : 0, course.mode == CourseVisit ? 1 : 0)
        : WorkLead()
      let offset = oceanAvoid(&ocean, lead.forward, lead.up, up, down, scale, dt, avoid ? 1 : 0)
      p.y += limitLift(rhythm.lift * scale + offset, up, down)
    }
    let direction: Double = right ? 1 : -1
    var angle = pitch * direction
    angle += (arc.pitch - angle) * arc.blend
    if !leap && !chasing && returnStart == 0 {
      let level = 1 - smooth(abs(angle) / 0.48)
      angle += swimmingPose.trim(age, phase) * level * (lane == 3 ? 0.46 : 1)
      angle += swimmingPose.edgePitch
    }
    if !leap && trick == 0 {
      angle += rhythm.pitch
      if !chasing {
        angle += 0.24 * tanh(ocean.offsetSpeed / 60)
        if party.idle >= 3 && !resting && !quietPod && ambient.active == 0 {
          angle += socialSwim.nod
        }
      }
    }
    swimmingPose.steer(right: right, angle: angle, dt: dt, chasing: chasing,
                       leaping: leap || trick == 2 || trick == 3,
                       timing: freeTurn && ocean.helm.active != 0 ? ocean.helm.duration : 1)
    let lean = kind == 1 || kind == 4 ? 0.14 : kind == 2 || kind == 5 ? 0.06 : 0.10
    pitch =
      swimmingPose.heading * swimmingPose.inclination
      + (freeTurn ? 0 : lean * swimmingPose.slip * swimmingPose.bank * (1 - pose.weight))
    if game == 1 {
      let q = min(1, elapsed / 3)
      let a = q * Double.pi
      p.y += 8 * scale * sin(a * 3) * sin(a)
      pitch += direction * 0.14 * sin(a * 2) * sin(a)
      if q >= 1 { game = 0 }
    } else if leap {
      let area = displays[screen(at: p)].safe
      var lift = pose.lift * jumpHeight
      let slap = game == 4 && kind == 1
      let clearance = (slap ? 38.0 : 56.0) * scale
      let up = max(0, area.maxY - p.y - clearance)
      let down = max(0, p.y - area.minY - clearance)
      let u = elapsed / actionDuration(kind, game == 4)
      var offset = 0.0
      if slap {
        lift -= chestPivot(pose.pitch, scale, u)
      } else if jumpHeight > 0 && up < jumpHeight {
        // Move away from a top edge before surfacing. Keep the animal upright.
        let space = min(down, jumpHeight - up)
        let settle = betweenB(u, 0, 0.28) - betweenB(u, 0.72, 1)
        offset = -settle * space
        lift += offset
      } else if jumpHeight < 0 && down < -jumpHeight {
        lift += min(up, -jumpHeight - down) * (betweenB(u, 0, 0.27) - betweenB(u, 0.6, 1))
      }
      if actionSplash(kind, game == 4) && pose.impact >= -0.055 && !impactSet {
        impactPoint = CGPoint(x: p.x + direction * 12 * scale, y: p.y + offset - 6 * scale)
        impactSet = true
      }
      p.y += limitLift(lift, up, p.y - area.minY - 25 * scale)
      let blend = max(pose.weight, actionBlend(u))
      pitch = pitch * (1 - blend)
        + swimmingPose.heading * (jumpHeight >= 0 ? 1 : -1) * pose.pitch
      if elapsed >= actionDuration(kind, game == 4) {
        game = 0
        pose = Breach()
      }
    } else if chasing {
      if game == 7 {
        if elapsed >= 30 { finishChase(p, time: t) } else { slalom(p, t, elapsed) }
      } else if game != 3 {
        catchPrey(p, time: t, elapsed: elapsed)
      }
      if (game == 3 || game == 6) && elapsed >= 20 { finishChase(p, time: t) }
    }
    if ambient.active != 0 {
      // Pursuit already starts from the lifted center. Still let the fins
      // and body settle into the chase rather than snapping to level.
      if !chasing {
        let room = 40 * scale
        p.y += limitLift(gesture.lift * scale, sea.maxY - p.y - room, p.y - sea.minY - room)
      }
      pitch = pitch * (1 - gesture.level) + swimmingPose.heading * gesture.pitch
      pose.roll += gesture.roll
    }
    if holding {
      p = grabbed
      if dragging {
        p.x += mouse.x - pressed.x
        p.y += mouse.y - pressed.y
      }
      pitch = 0
    }
    if look > 0.001 && game == 0 && !dragging {
      pitch += direction * look * limit((mouse.y - p.y) / 90, -0.22, 0.22)
    }
    var reveal = 1.0
    if trick != 0 { moveStep(t, &p, &pose, mouse, &reveal) }
    positionNow = p
    let localMouse = hitPoint(mouse, at: p)
    let near =
      abs(localMouse.x - p.x) < 56 * scale + 44 && abs(localMouse.y - p.y) < 30 * scale + 26
    let active =
      trick != 0 || game != 0 || look > 0.05 || holding || touch.hover > 0
      || abs(touch.angleSum) > 0.5
    showHabitatLife = allowHabitatLife(near: near, active: active)
    let muted = ambientMute(&ambient, game == 4 ? 1 : 0,
                            inputIdle && party.idle >= 3 && !near && !quietPod ? 1 : 0) != 0
    let fade = muted ? 0.18 : active ? 1.0 : near ? 0.22 : dim && focus > 7 ? 0.48 : 1
    attenuation += (fade - attenuation) * min(1, dt * (near || muted ? 8 : 4))
    if game == 0 && trick == 0 && diving == 0 && !dim && watchKeys && focus > 12 { diving = t }
    let dive = diving == 0 ? 0 : smooth((t - diving) / 0.58)
    if dive >= 1
      || (usesFixedPath && !holding && game == 0 && next < 0 && x > sea.width + 112 * scale * 0.52)
    {
      restart(swimRestartDelay)
      return
    }
    #if DRIFT_TEST
      if bait.offscreen { return }
    #endif
    let k = round(scale * 112) / 112
    let box = CGRect(
      x: p.x - 56 * k, y: p.y - 30 * k - dive * 42, width: 112 * k,
      height: round(60 * k))
    if growing || party.mask != 0 {
      let clear = abs(localMouse.x - p.x) > box.width * 0.87 + 22
        || abs(localMouse.y - p.y) > box.height * 0.92 + 18
      updateCompany(box, t, elapsed, dt, clear: clear && diving == 0)
    }
    paint(pose, leap: leap, age: age, time: t, elapsed: elapsed, mouse: mouse, k: k)
    present(box, alpha: reveal * opacity * attenuation * smooth(age / 0.85) * (1 - dive))
    updatePointerCapture(at: mouse)
  }
}
