#if DRIFT_TEST
  import AppKit
  extension SwiftWhale {
    private func testTurns() {
      // Run a single isolated lane. At the farthest point the head faces us
      // and the center is still rising. Check both sides and both frame rates.
      let laneApp = SwiftWhale()
      laneApp.sea = CGRect(x: 0, y: 0, width: 1024, height: 720)
      for kind in species.indices {
        for right in [true, false] {
          for rate in [30.0, 60.0] {
            laneApp.right = right
            laneApp.lane = right ? 0 : 2
            laneApp.swimmingPose = Swimming(right: right)
            laneApp.speed = kind.isMultiple(of: 2) ? 33 : 92
            laneApp.x = 850
            let dt = 1 / rate
            var lastX = laneApp.x
            var oldLift = 0.0
            var oldHeading = 1.0
            var changes = 0
            var finished = false
            var slowest = Double.infinity
            var fastest = 0.0
            for i in 0..<Int(rate * 8) {
              let lift = laneApp.advanceLane(dt, dt)
              laneApp.swimmingPose.beat(age: Double(i) * dt, dt: dt, species: kind, load: 0.4)
              let pitch = laneApp.swimmingPose.edgePitch
              laneApp.swimmingPose.steer(
                right: laneApp.right, angle: pitch, dt: dt, chasing: false, leaping: false)
              let state = laneApp.swimmingPose
              let heading = right ? state.heading : -state.heading
              let x = laneApp.right == right ? laneApp.x : laneApp.sea.width - laneApp.x
              precondition(x <= 962.01 && abs(x - lastX) <= laneApp.speed * dt + 0.01)
              precondition(heading <= oldHeading + 1e-6)
              if abs(heading) < 0.58 {
                let velocity = abs(heading - oldHeading) / dt
                slowest = min(slowest, velocity)
                fastest = max(fastest, velocity)
              }
              if oldHeading > 0 && heading <= 0 {
                changes += 1
                precondition(x > 961.5 && abs(lift - oldLift) > dt * 3)
              }
              oldHeading = heading
              oldLift = lift
              lastX = x
              if laneApp.right != right && !state.turning {
                finished = true
                break
              }
            }
            precondition(finished && changes == 1 && slowest > 0.8 * fastest)
          }
        }
      }
      print("All 24 lane turns passed at 30 and 60 fps.")
    }
    // Compare equal lengths of time. A lower frame rate shouldn't change
    // which species coasts, or how much a CPU sample affects the swim.
    private func testCruise() {
      func sample(_ kind: Int, fps: Int, load: Double) -> (phase: Double, thrust: Double) {
        var body = Swimming()
        var phase = 0.0
        var thrust = 0.0
        body.beat(age: 0, dt: 0, species: kind, load: load)
        var lastY = body.heave(0, 0)
        let dt = 1 / Double(fps)
        for frame in 1...(fps * 24) {
          let age = Double(frame) * dt
          body.beat(age: age, dt: dt, species: kind, load: load)
          phase += dt * body.cadence * (1.2 + 7.8 * load)
          let drive = body.propulsion(phase)
          thrust += drive * dt
          let y = body.heave(age, phase)
          let target = body.trim(age, phase)
          body.steer(right: false, angle: target, dt: dt, chasing: false, leaping: false)
          let style = body.style(phase, Breach())
          precondition((0.16...1.25).contains(style.power) && (0.7...1.3).contains(drive))
          precondition(abs(target) < 0.15 && abs(y) < 14 && abs(y - lastY) < 36 * dt)
          precondition(kind == 3 || style.nod == 0)
          lastY = y
        }
        return (phase, thrust / 24)
      }
      var cycles = [Double]()
      for id in species.indices {
        let normal = sample(id, fps: 60, load: 0.28)
        let low = sample(id, fps: 18, load: 0.28)
        precondition(abs(normal.phase - low.phase) < 0.25)
        precondition(abs(normal.thrust - low.thrust) < 0.01)
        precondition((0.94...1.06).contains(normal.thrust))
        precondition(sample(id, fps: 30, load: 0.94).phase > normal.phase * 2)
        precondition(sample(id, fps: 10, load: 0.02).phase < normal.phase * 0.55)
        cycles.append(normal.phase)
      }
      precondition(cycles[1] > cycles[0] && cycles[0] > cycles[2])
      precondition(cycles[4] > cycles[5] * 1.4)
      print("Six cruising rhythms passed at low, normal and high CPU loads.")
    }

    // Sample the same run at both power settings. The mouth should coast
    // into the target without a final position snap or a rebound.
    private func testApproach() {
      let swim = SwiftWhale()
      let rect = CGRect(x: 0, y: 0, width: 1280, height: 720)
      swim.displays = [Display(frame: rect, safe: rect)]
      swim.sea = rect
      swim.game = 5
      swim.kind = 1
      swim.right = true
      swim.swimmingPose = Swimming(right: true)
      swim.speed = 36
      precondition(swim.needsHighCadence)
      let target = CGPoint(x: 944, y: 490)
      var arrivals = [Double]()
      for fps in [30, 60] {
        swim.positionNow = CGPoint(x: 192, y: 180)
        swim.startChase()
        let dt = 1 / Double(fps)
        var peak = 0.0
        var last = swim.pursuit
        var arrived = false
        for i in 1...(fps * 5) {
          let age = Double(i) * dt
          swim.follow(target, age: age, dt: dt)
          let v = swim.pursuit
          peak = max(peak, hypot(v.x, v.y))
          precondition(hypot(v.x - last.x, v.y - last.y) < 1500 * dt)
          precondition(swim.chaseX <= target.x - 43 + 0.5 && swim.chaseY <= target.y + 0.5)
          if !arrived && hypot(swim.chaseX + 43 - target.x, swim.chaseY - target.y) < 20 {
            arrivals.append(age)
            arrived = true
          }
          last = v
        }
        precondition(arrived && peak > 340 && peak <= Bait.approachSpeed && hypot(last.x, last.y) < 1)
      }
      precondition(abs(arrivals[0] - arrivals[1]) < 0.06)
      for kind in 0..<6 {
        for initial in [true, false] {
          swim.kind = kind
          swim.right = initial
          swim.swimmingPose = Swimming(right: initial)
          swim.positionNow = CGPoint(x: initial ? 1040 : 240, y: 280)
          swim.startChase()
          let food = CGPoint(x: initial ? 240 : 1040, y: 490)
          var arc = 0.0
          for frame in 0..<300 {
            let dt = 1.0 / 60
            let prior = swim.chaseX
            let heading = swim.swimmingPose.heading
            swim.swimmingPose.beat(age: Double(frame) * dt, dt: dt, species: kind, load: 0.3)
            swim.follow(food, age: Double(frame) * dt, dt: dt)
            if abs(food.x - prior) > 60 {
              precondition((swim.chaseX - prior) * heading >= -0.0001)
            }
            if abs(heading) < 0.12 { arc = max(arc, abs(swim.chaseY - 280)) }
            swim.swimmingPose.steer(right: swim.right, angle: 0, dt: dt, chasing: true, leaping: false)
          }
          precondition(arc > 5 && abs(swim.chaseX + swim.swimmingPose.heading * (kind >= 4 ? 46 : 43) - food.x) < 1)
        }
      }
      print("Bait acceleration, braking and arrival timing passed at 30 and 60 fps.")
    }

    // Exercise the actual falling-food path including the frame after the
    // bite. A meal just over the jaw needs no turn, one above the back
    // needs a single bank. Neither should cause a sudden vertical lunge.
    private func testFeedingTurns() {
      let swim = SwiftWhale()
      defer {
        swim.timer?.invalidate()
        swim.prefs.removePersistentDomain(forName: swim.testDomain)
      }
      let sea = CGRect(x: 0, y: 0, width: 1600, height: 1100)
      swim.displays = [Display(frame: sea, safe: sea)]
      swim.physical = swim.displays
      swim.sea = sea
      swim.lane = 3
      swim.swimming = true
      swim.react = false
      swim.bait.offscreen = true
      for kind in species.indices {
        for side in [-1.0, 1.0] {
          for fps in [24.0, 60.0] {
            for high in [false, true] {
              let dt = 1 / fps
              let scale = high ? 1.6 : 0.75
              swim.kind = kind
              swim.base = scale
              swim.scale = scale
              swim.target = scale
              swim.right = side > 0
              swim.swimmingPose = Swimming(right: swim.right)
              swim.positionNow = CGPoint(x: 800, y: 400)
              swim.speed = 38
              swim.pitch = 0
              swim.startDrop(source: nil)
              let jaw = swim.mouth(swim.positionNow)
              swim.bait.origin = CGPoint(x: jaw.x - side * 140, y: 1080)
              swim.bait.destination = CGPoint(x: jaw.x, y: jaw.y + scale * (high ? 130 : 26))
              swim.start = swim.playStart - 3
              var turns = 0
              var facing = swim.right
              var touched = false
              for frame in 1...Int(5 * fps) {
                let before = swim.pitch
                let t = swim.playStart + Double(frame) * dt
                swim.advance(at: t, dt: dt, pointer: .zero)
                if swim.right != facing {
                  turns += 1
                  facing = swim.right
                }
                precondition(abs(swim.pitch - before) < 4.5 * dt && abs(swim.pitch) < 0.8)
                if !touched && swim.bait.biteTime > 0 {
                  let m = swim.mouth(swim.positionNow)
                  precondition(hypot(m.x - swim.bait.point.x, m.y - swim.bait.point.y) < 6)
                  precondition(swim.chaseReach > 0.55)
                  touched = true
                }
                if swim.game == 0 { break }
              }
              precondition(touched && swim.game == 0 && turns == (high ? 1 : 0))
            }
          }
        }
      }
      print("All six swimmers met falling food at the jaw at 24 and 60 fps, facing both ways.")
    }

    private func testFreeArc() {
      for initial in [true, false] {
        let swim = SwiftWhale()
        swim.sea = CGRect(x: 0, y: 0, width: 1200, height: 700)
        swim.right = initial
        swim.swimmingPose = Swimming(right: initial)
        swim.speed = 60
        swim.pathU = 0
        let sign = initial ? 1.0 : -1.0
        swim.path = [0.0, 120, 240, 360].map { CGPoint(x: 600 - sign * $0, y: 350) }
        var p = swim.path[0]
        var radius = 0.0
        for _ in 0..<240 {
          let q = swim.roam(1.0 / 60)
          let dx = q.x - p.x
          precondition(dx * swim.swimmingPose.heading >= -0.0001 && abs(dx) <= 1.13)
          radius = max(radius, (q.x - 600) * sign)
          swim.swimmingPose.steer(right: swim.right, angle: 0, dt: 1.0 / 60, chasing: false, leaping: false)
          p = q
        }
        precondition(radius > 12 && radius <= 36 && swim.turnDrift == 0 && swim.pathU > 0.2)
      }
    }

    private func testIdleActions() {
      for kind in Int32(0)...5 {
        var cycle = AmbientCycle()
        precondition(ambientDue(&cycle, 44) == 0 && ambientDue(&cycle, 60) != 0)
        precondition(ambientDue(&cycle, 300) == 0)
        for fps in [24.0, 30, 60] {
          let dt = 1 / fps
          precondition(ambientBegin(&cycle, kind, 1, 1) == 0)
          var peak = 0.0
          for _ in 0...Int(ambientDuration(kind) * fps) {
            let last = cycle.frame
            ambientStep(&cycle, kind, dt, 1)
            let pose = cycle.frame
            precondition(abs(pose.pitch - last.pitch) < 1.6 * dt)
            precondition(abs(pose.lift - last.lift) < 30 * dt)
            precondition(pose.pace > -1 && pose.beat > -1 && pose.power > -1)
            let feature = [pose.breath, pose.roll, pose.pitch, pose.play, pose.front, pose.mouth]
            peak = max(peak, feature[Int(kind)])
          }
          precondition(peak > 0.8 && cycle.active == 0 && cycle.frame.pitch == 0)
        }
        precondition(ambientBegin(&cycle, kind, 1, 0) != 0 && cycle.active == 0)
        precondition(ambientBegin(&cycle, kind, -1, 0) == 0)
        ambientStep(&cycle, kind, 0.5 * ambientDuration(kind), 1)
        let lift = cycle.frame.lift
        precondition(cycle.frame.play == 0)
        ambientStep(&cycle, kind, 1 / 60, 0)
        precondition(abs(lift - cycle.frame.lift) < 1)
        for _ in 0..<60 { ambientStep(&cycle, kind, 1 / 60, 1) }
        precondition(cycle.active == 0 && cycle.frame.lift == 0)
      }
      print("Six idle actions returned to cruise at 24, 30 and 60 fps, including interrupted visits.")
    }

    func testSwimming() {
      testLivingOcean()
      testIdleActions()
      testFreeArc()
      SwiftWhale.verifyFreeSwimRecovery()
      testApproach()
      testFeedingTurns()
      for language in 0...1 {
        var names = Set<String>()
        for kind in 0..<6 {
          for stage in Journey.milestones.indices {
            let name = String(cString: growthTitle(Int32(kind), Int32(stage), Int32(language)))
            precondition(!name.isEmpty && names.insert(name).inserted)
          }
        }
      }
      testCruise()
      testSignatures()
      testTurns()
    }

    func exercise() {
      testSwimming()
      precondition(swimming && !history.isEmpty && panel?.isVisible == true)
      precondition(traffic.n > 0 || !traffic.ready)
      precondition(rateText(1_500_000) == "1.50 MB/s")
      let testMenu = menu(0)
      precondition(testMenu.items.contains { $0.title == "Quit Drift" })
      let d = Dashboard(self)
      d.cursor = CGPoint(x: 140, y: 344)
      precondition(d.hover(CGRect(x: 26, y: 327, width: 136, height: 41), 2) == 1)
      d.cursor = .zero
      for (name, style) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        d.appearance = NSAppearance(named: style)
        let rep = d.bitmapImageRepForCachingDisplay(in: d.bounds)!
        d.cacheDisplay(in: d.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "test-" + name + ".png"))
      }
      openDashboard()
      precondition(popover?.isShown == true)
      popover?.close()
      options()
      precondition(settings?.window.isVisible == true)
      settings?.window.close()
      if alignment.side >= 0 {
        let key = pairKey()
        let original = prefs.dictionary(forKey: key)
        alignDisplays()
        precondition(aligning && calibration?.guides.allSatisfy { $0.isVisible } == true)
        let c = calibration!
        c.height.doubleValue = min(range, 8)
        c.size.doubleValue = 85
        c.refresh()
        let p = CGPoint(x: alignment.edge + 10, y: guideY)
        let mapped = mapPoint(alignment, mapPoint(alignment, p, true), false)
        precondition(hypot(mapped.x - p.x, mapped.y - p.y) < 0.01)
        c.preview()
        for t in [2.0, 6.0] {
          c.start = now() - t
          c.step()
          precondition(windows.compactMap { $0 }.filter { $0.isVisible }.count == 2)
        }
        c.cancel()
        precondition(
          !aligning
            && (prefs.dictionary(forKey: key) as NSDictionary?) == (original as NSDictionary?))
        timer?.invalidate()
        begin()
      }
      let t = now()
      direct = true
      for i in 0...25 { _ = gestures(positionNow, time: t + Double(i) / 20, delta: 0.05) }
      precondition(look > 0.2)
      clearTouch()
      for dx in [-35.0, 0, 35, 0, -35] {
        _ = gestures(CGPoint(x: positionNow.x + dx * scale, y: positionNow.y), time: t, delta: 0.05)
      }
      precondition(loveUntil > t)
      clearTouch()
      for i in 0...48 {
        let a = Double(i) * Double.pi / 24
        _ = gestures(
          CGPoint(x: positionNow.x + 75 * scale * cos(a), y: positionNow.y + 75 * scale * sin(a)),
          time: t + Double(i) / 30, delta: 1.0 / 30)
      }
      precondition(game == 4)
      game = 0
      clearTouch()
      let p = positionNow
      handleTouch(.leftMouseDown, p, false, t)
      precondition(!holding)
      handleTouch(.leftMouseDown, p, true, t)
      handleTouch(.leftMouseUp, p, true, t)
      precondition(clickDue > 0)
      handleTouch(.leftMouseDown, p, true, t + 0.1)
      handleTouch(.leftMouseUp, p, true, t + 0.1)
      precondition(game == 2)
      game = 0
      clearTouch()
      handleTouch(.leftMouseDown, p, true, t)
      let drop = CGPoint(x: sea.midX, y: sea.midY)
      handleTouch(.leftMouseDragged, drop, true, t)
      handleTouch(.leftMouseUp, drop, true, t)
      frame(nil)
      precondition(hypot(positionNow.x - drop.x, positionNow.y - drop.y) < 1)
      for action in 1...4 {
        clearTouch()
        game = 0
        first = true
        timer?.invalidate()
        begin()
        trigger(action)
        var water = false
        var delta = 0.0
        for i in 0...650 {
          let old = positionNow
          playStart = now() - Double(i) / 30
          last = now() - 1.0 / 30
          frame(nil)
          delta = max(delta, hypot(positionNow.x - old.x, positionNow.y - old.y))
          water = water || sprayImage != nil
          precondition(panel?.isVisible == true && swimming)
          if game == 0 { break }
        }
        print("Action", action, "max step", delta)
        precondition(game == 0 && delta < 32)
        if action == 2 || action == 4 { precondition(water) }
        if action == 3 { precondition(score > 2) }
      }
      // The two directions meet in a frontal pose, including interrupted turns.
      var testPose = Swimming(right: false)
      var peak = 0.0
      for i in 0..<120 {
        let prior = testPose.heading
        testPose.steer(
          right: i < 45 || i >= 55, angle: 0.58, dt: 1.0 / 30, chasing: false, leaping: false)
        testPose.beat(age: 1, dt: 1.0 / 30, species: 0, load: 0.5)
        peak = max(peak, testPose.bank)
        precondition(abs(testPose.heading - prior) < 0.14)
      }
      precondition(peak > 0.99 && testPose.heading > 0.99)
      let up = testPose.stroke
      for _ in 0..<90 {
        testPose.steer(right: true, angle: -0.58, dt: 1.0 / 30, chasing: false, leaping: false)
        testPose.beat(age: 1, dt: 1.0 / 30, species: 0, load: 0.5)
      }
      precondition(up > testPose.stroke + 0.35)
      right = true
      next = -1
      turnAtEdge = true
      lane = 0
      speed = 65
      game = 0
      clearTouch()
      swimmingPose = Swimming(right: true)
      x = sea.width - 95 * base
      var oldX = x
      for _ in 0..<95 {
        _ = advanceLane(1.0 / 30, 1.0 / 30)
        let localX = right ? x : sea.width - x
        precondition(abs(localX - oldX) < 2.3)
        oldX = localX
      }
      precondition(!right && swimming && swimmingPose.edgeDuration == 0)
      print("Reversals, edge continuity and stroke contrast passed")
      var visited = Set<Int>()
      lane = 3
      speed = 50
      roamFrom(CGPoint(x: sea.midX, y: sea.midY))
      var prev = path[3]
      for _ in 0..<30000 {
        let pt = roam(1.0 / 30)
        swimmingPose.steer(right: right, angle: roamAngle, dt: 1 / 30, chasing: false, leaping: false)
        precondition(
          hypot(pt.x - prev.x, pt.y - prev.y) < 3
            && displays.contains { $0.frame.insetBy(dx: -1, dy: -1).contains(pt) })
        visited.insert(screen(at: pt))
        prev = pt
      }
      if countScreens == 2 && alignment.side >= 0 { precondition(visited.count == 2) }
      deadline = Date().timeIntervalSince1970 - 1
      recordLoad(true)
      precondition(finished > now() && deadline == 0)
      print(
        "Dashboard, settings, gestures, animation, focus timer and 30000 free-swim samples passed. Displays visited:",
        visited.count)
      exerciseGrowth()
      exerciseFeeding()
      try? FileManager.default.removeItem(at: testHome)
      prefs.removePersistentDomain(forName: testDomain)
      NSApp.terminate(nil)
    }
  }
#endif
