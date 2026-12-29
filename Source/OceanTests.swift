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

    func testLivingOcean() {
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
