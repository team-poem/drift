#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    private func testPointerPass(_ fps: Int) {
      let app = SwiftWhale()
      defer { app.timer?.invalidate() }
      app.sea = CGRect(x: 0, y: 0, width: 1500, height: 700)
      app.displays = [Display(frame: app.sea, safe: app.sea)]
      app.physical = app.displays
      app.windows = [nil]
      app.bait.offscreen = true
      app.direct = true
      app.react = true
      app.speed = 72
      app.load = 0.72
      app.lane = 3
      app.kind = 1
      app.right = true
      app.swimmingPose = Swimming(right: true)
      app.pathU = 0
      app.path = [200, 510, 820, 1130].map { CGPoint(x: $0, y: 350) }
      app.positionNow = app.path[0]
      app.start = now()
      let cursor = CGPoint(x: 496, y: 350), dt = 1 / Double(fps)
      for n in 1...(fps * 7) {
        let time = app.start + Double(n) * dt
        app.lastInput = time  // Typing, with the pointer still on the route.
        app.advance(at: time, dt: dt, pointer: cursor)
        precondition(app.touch.hover == 0 && app.game == 0 && app.party.mask == 0)
        if abs(app.positionNow.x - cursor.x) < 40 {
          precondition(abs(app.positionNow.y - cursor.y) > 30)
        }
      }
      precondition(app.positionNow.x > cursor.x + 100)
    }

    private func testDailySwim() {
      for fps in [15, 30, 60] {
        let dt = 1 / Double(fps)
        var o = OceanSwim()
        o.gain = 1
        func step(_ hour: Int32, _ idle: Double, _ quiet: Bool, reduced: Bool = false,
                  signal: Double = 0) {
          o.frame = OceanFrame()
          oceanRoutine(&o, dt, idle, hour, 90, 1, quiet ? 1 : 0, quiet ? 0 : 1,
                       reduced ? 1 : 0, signal)
        }
        step(8, 0, false)
        for i in 1...fps { step(8, 3 + Double(i) * dt, true) }
        precondition(o.frame.front > 0.25 && o.frame.lift > 3)
        precondition(o.day.stretch > 0.6 && o.frame.pace < -0.28)
        for _ in 1...(fps * 2) { step(8, 0, false) }
        precondition(o.frame.front < 0.001 && o.frame.power < -0.15 && o.day.elapsed == 0)
        step(12, 301, false)
        for _ in 1...(fps * 20) { step(12, 0, false) }
        step(12, 4, true)
        precondition(o.day.elapsed == 0 && o.day.pending == 0)
        step(12, 301, false)
        step(12, 0, false)
        for _ in 1...fps { step(12, 4, true) }
        precondition(o.frame.lift > 3 && o.day.stretch < 0.001)
        for _ in 1...(fps * 5) { step(23, 15, true) }
        precondition(o.frame.beat < -0.1 && o.frame.lift == 0)
        for event: Int32 in [6, 7] {
          var reaction = DriftReaction()
          driftReact(&reaction, event, 42, 1)
          for i in 1...fps {
            let cue = driftGesture(&reaction, 42 + dt * Double(i), 1)
            step(12, 15, true, signal: cue.rise)
          }
          precondition(event == 6 ? o.frame.lift < -4 : o.frame.lift > 4)
          step(23, 0, false, reduced: true)
          precondition(o.frame.lift == 0 && o.frame.front == 0 && o.frame.beat == 0)
        }
      }
      print("Morning, return from rest, interruption and agent cues passed at 15, 30 and 60 fps.")
    }

    private func testPassingRoll() {
      let app = SwiftWhale()
      defer {
        app.timer?.invalidate()
        app.prefs.removePersistentDomain(forName: app.testDomain)
      }
      app.sea = CGRect(x: 0, y: 0, width: 2400, height: 800)
      app.displays = [Display(frame: app.sea, safe: app.sea)]
      app.physical = app.displays
      app.windows = [nil]
      app.bait.offscreen = true
      app.lane = 3
      app.kind = 1
      app.right = true
      app.swimmingPose = Swimming(right: true)
      app.pathU = 0
      app.path = [200, 750, 1300, 1850].map { CGPoint(x: $0, y: 400) }
      app.positionNow = app.path[0]
      app.speed = 45
      app.start = now()
      app.lastInput = app.start
      app.inputIdle = true
      app.idleActions = false
      app.party.seed = 42
      app.lookState.seed = 14
      let dt = 1.0 / 60
      var first = 0
      for n in 1...810 {
        let t = app.start + Double(n) * dt
        let x = app.positionNow.x
        if first > 0 && n >= first + 96 {
          app.inputIdle = false
          app.lastInput = t
        }
        app.advance(at: t, dt: dt, pointer: .zero)
        precondition(app.positionNow.x > x && app.trick == 0 && app.game == 0)
        if first == 0 && app.ocean.gesture.kind != 0 { first = n }
        if first > 0 && n == first + 96 { precondition(app.ocean.frame.roll > 0.8) }
        if first > 0 && n >= first + 145 { precondition(app.ocean.gesture.kind == 0) }
      }
      precondition(first > 180 && first < 660 && app.ocean.gesture.kind == 0)
    }

    private func testCruiseGestures() {
      for kind in Int32(0)...5 {
        var reference = [Int32]()
        for fps in [15, 30, 60] {
          var o = OceanSwim()
          o.kind = kind
          var actions = [Int32]()
          var prior = 0.0, lastEnd = 0
          let dt = 1 / Double(fps)
          for n in 1...(fps * 800) {
            let active = o.gesture.kind != 0
            o.frame = OceanFrame()
            oceanVary(&o, 284, dt, 1, 1)
            let g = o.gesture
            if !active && g.kind != 0 {
              let interval = Double(n - lastEnd) * dt
              precondition(actions.isEmpty ? (3...9.1).contains(interval) : (11.99...28.1).contains(interval))
              precondition(actions.last != g.kind)
              actions.append(g.kind)
            }
            if active && g.kind == 0 { lastEnd = n }
            precondition(o.frame.lift == 0 && o.frame.pace == 0 && o.frame.pitch == 0)
            precondition(abs(o.frame.roll - prior) < 2.9 * dt && abs(o.frame.roll) <= 1.21)
            prior = o.frame.roll
          }
          precondition(Set(actions).count == 4)
          if reference.isEmpty { reference = Array(actions.prefix(24)) }
          precondition(reference == Array(actions.prefix(24)))
          // Input cancels even if the user stops again during the release.
          o.gesture.kind = Int32(OceanBank)
          o.gesture.elapsed = 1.6
          o.gesture.duration = 4
          o.gesture.amount = 1
          for n in 0..<fps {
            o.frame = OceanFrame()
            oceanVary(&o, 284, dt, 1, n == 0 ? 0 : 1)
            if n == 0 { precondition(o.frame.roll > 0.4) }
          }
          precondition(o.gesture.kind == 0 && o.frame.roll == 0)
          o.gesture.wait = 0.01
          for _ in 0..<fps {
            oceanVary(&o, 284, dt, 0, 1)
            oceanVary(&o, 284, dt, 1, 0)
          }
          precondition(o.gesture.kind == 0)
        }
      }
    }

    private func testTurnHeight() {
      for direction in [-1.0, 1.0] {
        for slope in [-0.21, 0.21] {
          var turn = OceanTurn()
          var previous = 0.0
          for n in 0...120 {
            let angle = Double(n) * .pi / 120
            let arc = oceanTurn(&turn, direction * cos(angle), sin(angle), slope, -slope,
                                200, 200, 1, 1)
            if (55...61).contains(n) {
              precondition((arc.lift - previous) * slope > 0 && arc.pitch * slope > 0)
            }
            precondition(abs(arc.lift - previous) < 0.65)
            previous = arc.lift
          }
          precondition(previous == 0 && turn.heading == 0)
          let edge = oceanTurn(&turn, direction, 0.35, slope, -slope, 0, 200, 1, 1)
          precondition(edge.lift < 0)
        }
      }
    }

    private func testRestAndSteering() {
      var course = SwimCourse()
      func visit(_ bond: Int32, local: Int32 = 1, enabled: Int32 = 1,
                 cursor: Int32 = 1, x: Double = 630) -> Int32 {
        course.wait = 0.01
        return coursePlan(&course, 0.05, 5, 240, 350, x, 410, 1440, 900,
                          1, 1, 50, 0, 10, bond, local, enabled, cursor, 0)
      }
      precondition(visit(14) == 0 && visit(100, local: 0) == 0)
      precondition(visit(100, enabled: 0) == 0 && visit(100, cursor: 0) == 0)
      precondition(visit(100, x: 100) == 0 && visit(100, x: 309) == 0)
      precondition(visit(15) == 1 && course.mode == CourseVisit)
      let stop = course.x
      precondition(visit(15, x: 820) == 0 && course.x == stop)
      precondition(visit(15, enabled: 0) == -1 && course.mode == 0)
      precondition(visit(100) == 0 && course.cooldown > 80)
      for k in Int32(0)...5 {
        var h = OceanHelm()
        for _ in 0..<10 {
          let previous = h.duration
          oceanHelm(&h, 81, k, 2, 1, 0, 1)
          precondition(h.active == 1 && h.duration != previous && h.radius <= 1)
          let locked = h
          for i in 1...9 {
            oceanHelm(&h, 23, k, 2, 1 - Double(i) / 5, 0, 1)
            precondition(h.duration == locked.duration && h.radius == locked.radius && h.entry == locked.entry)
          }
          oceanHelm(&h, 81, k, 2, -1, 0, 1)
          precondition(h.active == 0)
        }
        for fps in [15, 60] {
          func breath(_ hour: Int32) -> (start: Int, duration: Int, peak: Double) {
            var o = OceanSwim()
            let dt = 1 / Double(fps)
            var first = 0, peak = 0.0
            for i in 1...fps * 32 {
              oceanStep(&o, 14, k, 2, 0, 0, dt, 0, 0, 0, 1, 1, 1, 0, -1, 0)
              oceanRoutine(&o, dt, 20, hour, 80, 1, 1, 0, 0, 0)
              if o.breathing > 0 && first == 0 { first = i }
              peak = max(peak, o.frame.lift)
              if first > 0 && o.breathing == 0 { return (first, i - first, peak) }
            }
            return (0, 0, 0)
          }
          let day = breath(12), night = breath(23)
          if k >= 4 { precondition(day.start == 0 && night.start == 0) }
          else {
            precondition(day.start > 0 && night.start > day.start && night.duration > day.duration)
            precondition(night.peak < day.peak && night.peak > 15)
          }
        }
      }
    }

    private func testVisitAndTyping(_ fps: Int) {
      let app = SwiftWhale()
      defer {
        app.timer?.invalidate()
        app.prefs.removePersistentDomain(forName: app.testDomain)
      }
      app.sea = CGRect(x: -500, y: -50, width: 1800, height: 800)
      app.displays = [Display(frame: app.sea, safe: app.sea)]
      app.physical = app.displays
      app.windows = [nil]
      app.bait.offscreen = true
      app.growing = true
      app.journey.begin()
      app.journey.setTestBond(85)
      app.inputIdle = true
      app.idleActions = true
      app.lane = 3
      app.kind = 1
      app.right = true
      app.swimmingPose = Swimming(right: true)
      app.pathU = 0
      app.path = [-250, 110, 470, 830].map { CGPoint(x: $0, y: 200) }
      app.positionNow = app.path[0]
      app.start = now()
      app.react = true
      app.load = 0.50
      app.speed = 52
      app.lastInput = app.start - 8
      app.party.idle = 8
      app.course.wait = 0.01
      let dt = 1.0 / Double(fps)
      var tick = app.start
      func frame(_ cursor: CGPoint) {
        tick += dt
        app.advance(at: tick, dt: dt, pointer: cursor)
      }
      var visited = false
      for n in 0..<fps * 14 {
        let cursor = CGPoint(x: 105, y: fps == 15 ? 200 : 382)
        frame(cursor)
        if n == 0 { precondition(app.course.mode == CourseVisit) }
        if app.course.mode == 0 { break }
        precondition(cursor.x - app.positionNow.x > 56 * app.scale + 44 && app.touch.hover == 0)
        if app.course.glance > 0.8 && (fps == 15 || app.positionNow.y > 280) { visited = true }
      }
      precondition(visited && app.course.mode == 0)
      app.inputIdle = false
      app.keyAt = tick
      let far = CGPoint(x: 1200, y: 345)
      for n in 0..<fps * 19 {
        app.lastInput = tick
        app.updateActivity(at: tick, keyIdle: 0, quiet: false)
        frame(far)
        if n < 2 * fps { precondition(app.course.mode == 0) }
        if n > 4 * fps { precondition(app.course.mode == CourseEdge) }
      }
      precondition(min(app.positionNow.y - app.sea.minY, app.sea.maxY - app.positionNow.y) < 112)
      for _ in 0..<fps * 5 {
        app.updateActivity(at: tick, keyIdle: 3, quiet: false)
        frame(far)
      }
      precondition(app.course.mode == 0)
    }

    func testLivingOcean() {
      testRestAndSteering()
      for fps in [15, 60] { testVisitAndTyping(fps) }
      print("Night breathing, turn variation, bonded visits and typing routes passed.")
      testPassingRoll()
      testCruiseGestures()
      testTurnHeight()
      testDailySwim()
      for fps in [24, 30, 60] { testPointerPass(fps) }
      // Pin the mapping for profiles that already exist, including restored ones.
      let seeds: [UInt32] = [2, 1, 14]
      precondition(seeds.map { oceanTemper($0) } == [0, 1, 2])
      for kind in Int32(0)...5 {
        let launch = seeds.map { oceanLaunch($0, kind, 0.55, 0) }
        precondition(launch[0] < launch[1] && launch[1] < launch[2])
        precondition(oceanLaunch(2, kind, 0.55, 1) == 0.55)
        for fps in [24, 30, 60] {
          let dt = 1 / Double(fps)
          var spans = [Double]()
          for seed in seeds {
            var o = OceanSwim()
            var high = 0.0, air = false, prior = 0.0
            for i in 0..<(fps * 27) {
              let sea: Int32 = i < fps * 8 ? 2 : 4
              oceanStep(&o, seed, kind, 2, sea, 4, dt, 0, 0, 0, 1, 1, 1, 0, -1, 0)
              if i == 0 { spans.append(o.duration) }
              let f = o.frame
              precondition((0...4).contains(o.sea) && o.region == sea && f.pace > -1 && f.beat > -1)
              precondition(abs(f.lift - prior) < 30 * dt)
              if f.air > 0 {
                precondition(f.lift > 20)
                air = true
              }
              high = max(f.lift, high)
              prior = f.lift
            }
            precondition(air == (kind < 4) && (high > 30) == (kind < 4) && prior == 0)
            for _ in 0..<(fps * 2) {
              oceanStep(&o, seed, kind, 2, 4, 4, dt, 0, 0, 0, 1, 0, 1, 1, -1, 0)
            }
            precondition(o.frame.lift == 0 && o.frame.front == 0 && o.frame.pace == 0)
          }
          precondition(spans[1] > spans[0] && spans[0] > spans[2])
        }
      }
      for sea in Int32(0)...12 {
        var o = OceanSwim()
        o.kind = 1
        o.seed = 2
        for cycle in 1...6 {
          oceanStartStroke(&o, sea, 12, 2)
          precondition((o.sea == sea) == (cycle % 3 != 0))
        }
      }
      // A stationary pointer ahead gets a smooth detour. A pointer already
      // on the body must still be able to click it.
      for fps in [24, 30, 60] {
        var o = OceanSwim()
        let dt = 1 / Double(fps)
        precondition(oceanAvoid(&o, 32, 0, 150, 150, 1, dt, 1) == 0)
        var last = 0.0
        for i in 0..<(fps * 8) {
          let forward = 190 - 65 * dt * Double(i)
          let lift = oceanAvoid(&o, forward, i % 2 == 0 ? 1 : -1, 150, 150, 1, dt, 1)
          precondition(lift <= 0 && abs(lift - last) <= 68 * dt + 0.02)
          if abs(forward) < 30 { precondition(lift < -50) }
          last = lift
        }
        precondition(abs(last) < 0.01)
      }
      print("Three temperaments, 13 seas, surfacing and pointer clearance passed at 24, 30 and 60 fps.")
    }
  }
#endif
