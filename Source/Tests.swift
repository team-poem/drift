#if DRIFT_TEST
  import AppKit
  extension SwiftWhale {
    func exercise() {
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
        precondition(
          hypot(pt.x - prev.x, pt.y - prev.y) < 3
            && displays.contains { $0.frame.insetBy(dx: -1, dy: -1).contains(pt) })
        visited.insert(screen(at: pt))
        prev = pt
      }
      if alignment.side >= 0 { precondition(visited.count == 2) }
      deadline = Date().timeIntervalSince1970 - 1
      recordLoad(true)
      precondition(finished > now() && deadline == 0)
      print(
        "Dashboard, settings, gestures, animation, focus timer and 30000 free-swim samples passed. Displays visited:",
        visited.count)
      exerciseGrowth()
      prefs.removePersistentDomain(forName: testDomain)
      NSApp.terminate(nil)
    }
  }
#endif
