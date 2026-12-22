#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    // Three screens across the top, then a turn down and another turn right.
    // The status item is at the opposite end of the route from the swimmer.
    func verifyFeedingRoutes() {
      defer {
        timer?.invalidate()
        prefs.removePersistentDomain(forName: testDomain)
      }
      let frames = [
        CGRect(x: -1000, y: 180, width: 1000, height: 820),
        CGRect(x: 0, y: 0, width: 1120, height: 1060),
        CGRect(x: 1120, y: 0, width: 1200, height: 970),
        CGRect(x: 1120, y: -850, width: 1410, height: 850),
        CGRect(x: 2530, y: -850, width: 930, height: 940),
      ]
      displays = frames.map { Display(frame: $0, safe: $0) }
      physical = displays
      visits = Array(repeating: 0, count: countScreens)
      loadAlignment()
      precondition(displayLinks.count == 4)
      for i in displayLinks.indices {
        selectLink(i)
        applyAlignment([18, -80, 85, -30][i], [90, 115, 80, 135][i])
      }
      prefs.set(["Codex"], forKey: "sources")
      prefs.set(100, forKey: "size")
      react = false
      growing = true
      journey.begin()
      journey.tokens("Codex", 5000, 0)
      swimming = true
      bait.offscreen = true
      for forward in [true, false] {
        for id in species.indices {
          screenIndex = forward ? 0 : 4
          let goal = forward ? 4 : 0
          let origin = frames[screenIndex]
          let end = frames[goal]
          let bar = CGRect(x: end.midX - 40, y: end.maxY - 22, width: 80, height: 22)
          positionNow = CGPoint(x: origin.midX, y: origin.midY)
          scale = [0.6, 1.0, 2.3][id % 3]
          base = scale
          target = scale
          kind = id
          right = forward
          next = -1
          entering = false
          swimmingPose = Swimming(right: right)
          startDrop(source: "Codex", barFrame: bar)
          precondition(bait.display == goal && bait.origin.x == bar.midX)
          bait.scheduled = Bait.Drop(source: "Codex", queued: playStart)
          start = playStart - 3
          keyAt = playStart
          let count = journey.catchesToday
          var visited = Set<Int>()
          for frame in 1...1400 {
            let dt = 1.0 / 30
            let t = playStart + Double(frame) * dt
            last = t
            if t - keyAt >= 0.25 { updateActivity(at: t, keyIdle: 10, quiet: false) }
            let cursor = CGPoint(x: (frame * 17) % 1600, y: 350)
            advance(at: t, dt: dt, pointer: cursor)
            if frame == 12 {
              change(Notification(name: NSWorkspace.activeSpaceDidChangeNotification))
              precondition(swimming && bait.isChasing && bait.scheduled != nil)
            }
            visited.insert(screenIndex)
            if bait.biteTime < 0 {
              precondition(bait.rendered && !bait.showing && bait.clickThrough && game == 5)
            }
            if game == 0 { break }
          }
          precondition(visited.count == frames.count && screenIndex == goal && game == 0)
          precondition(!bait.rendered && !bait.isChasing && bait.biteTime > 0 && windows.isEmpty)
          precondition(journey.catchesToday == count + 1 && bait.pending == nil)
        }
      }
      print("All six swimmers caught food in both directions across five calibrated displays.")
    }
  }
#endif
