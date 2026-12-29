import AppKit
import QuartzCore

extension SwiftWhale {
  var usesFixedPath: Bool { lane != 3 }

  var swimRestartDelay: TimeInterval {
    let rest = usesFixedPath ? prefs.double(forKey: "interval") : 0
    return 0.15 + max(diving == 0 ? 0 : 12, rest)
  }

  // Inspect idle intervals only. No event tap, keystrokes or extra timer.
  func inputIsQuiet(keyIdle: Double) -> Bool {
    guard keyIdle > 3, NSEvent.pressedMouseButtons == 0 else { return false }
    func idle(_ event: CGEventType) -> Double {
      CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: event)
    }
    return idle(.mouseMoved) > 1.5 && idle(.scrollWheel) > 2
      && idle(.leftMouseDown) > 2 && idle(.rightMouseDown) > 2 && idle(.otherMouseDown) > 2
  }

  func allowHabitatLife(near: Bool, active: Bool) -> Bool {
    growing && habitatEnabled && inputIdle && !near && !active
      && focus < 1 && deadline == 0 && !paused && !aligning && !bait.isChasing
      && !locked && !sleeping && diving == 0 && journey.equippedCompanions.isEmpty && partner < 0 && escort.opacity == 0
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
    if (watchKeys || growing || school) && t - keyAt >= 0.25 {
      let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
      updateActivity(at: t, keyIdle: idle, quiet: (growing || school) && inputIsQuiet(keyIdle: idle))
    }
    advance(at: t, dt: dt, pointer: pointer())
  }

  func advance(at t: Double, dt: Double, pointer: CGPoint) {
    let age = t - start
    var mouse = pointer
    var step = dt * gestures(mouse, time: t, delta: dt)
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
      if trick == 2 && t - trickStart <= dt + 0.001 { trickStart = t }
    }
    if trick == 2 {
      let u = (t - trickStart) / trickDuration
      step *= 1 - 0.89 * actionBlend(u)
    }
    swimmingPose.beat(age: age, dt: dt, species: kind, load: react ? load : 0)
    phase +=
      dt * ageTempo(lookState.stage) * swimmingPose.cadence * (react ? 1.2 + 7.8 * load : 2)
      * sqrt(rate) * (game == 0 && trick == 0 ? seaCurrent(Int32(habitat), age) : 1)
      * (1 - 0.62 * look)
    if game == 5 { phase += dt * 3.7 * tanh(hypot(pursuit.x, pursuit.y) / 300) }
    let thrust = game == 0 && trick == 0 ? swimmingPose.propulsion(phase) : 1
    speed += (desired() * thrust - speed) * min(1, dt * 3)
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
    pitch = 0
    scale += (target - scale) * dt * 0.5
    let bob = swimmingPose.heave(age, phase) * (1 - pose.weight)
    var p = CGPoint(
      x: right ? sea.minX + x : sea.maxX - x,
      y: laneY(displays[screenIndex], Int32(lane), depth) + bob + rise)
    if !usesFixedPath && !chasing {
      p = roam(step)
      p.y += bob * 0.46
      if gateStage != 2 {
        let room = tanh((sea.midY - p.y) / 120 + 0.72)
        let level = 1 - 0.91 * waterEase(abs(swimmingPose.inclination) / 0.95)
        p.y += 26 * scale * room * swimmingPose.bank * swimmingPose.bank * level
      }
    } else if !chasing && next >= 0 && !entering {
      p = swim(step, bob: bob)
    }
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
      if game == 5 || game == 6 { preyStep(t, elapsed: elapsed) }
      if game == 5 && bait.biteTime < 0 && elapsed < 1.65 {
        // Anticipate the fall rather than swimming all the way to the top.
        let intercept = 0.75 * (1 - smooth(elapsed / 1.65))
        mouse = CGPoint(
          x: bait.point.x + (bait.destination.x - bait.point.x) * intercept,
          y: bait.point.y + (bait.destination.y - bait.point.y) * intercept)
      } else if game == 5 {
        mouse = bait.point
      }
      #if DRIFT_TEST
        if game == 6 { mouse = bait.point }
      #endif
      follow(mouse, age: elapsed, dt: dt)
      p = CGPoint(x: sea.minX + chaseX, y: sea.minY + chaseY)
      let delta = p.y - positionNow.y
      pitch = (right ? 1.0 : -1.0) * limit(delta / max(1, dt * 480), -0.54, 0.54)
    }
    let direction: Double = right ? 1 : -1
    var angle = pitch * direction
    if !leap && !chasing && returnStart == 0 {
      let level = 1 - smooth(abs(angle) / 0.48)
      angle += swimmingPose.trim(age, phase) * level * (lane == 3 ? 0.46 : 1)
      angle += swimmingPose.edgePitch
    }
    swimmingPose.steer(right: right, angle: angle, dt: dt, chasing: chasing, leaping: leap || trick == 2)
    let lean = kind == 1 || kind == 4 ? 0.14 : kind == 2 || kind == 5 ? 0.06 : 0.10
    pitch =
      swimmingPose.heading * swimmingPose.inclination
      + lean * swimmingPose.slip * swimmingPose.bank * (1 - pose.weight)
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
    let fade = active ? 1.0 : near ? 0.22 : dim && focus > 7 ? 0.48 : 1
    attenuation += (fade - attenuation) * min(1, dt * (near ? 8 : 4))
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
    if growing || escort.slot >= 0 { updateCompany(box, t, elapsed, dt) }
    paint(pose, leap: leap, age: age, time: t, elapsed: elapsed, mouse: mouse, k: k)
    present(box, alpha: reveal * opacity * attenuation * smooth(age / 0.85) * (1 - dive))
    updatePointerCapture(at: mouse)
  }
}
