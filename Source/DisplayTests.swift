#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    static func verifyDisplayLinks() {
      let app = SwiftWhale()
      defer { app.prefs.removePersistentDomain(forName: app.testDomain) }
      func display(_ x: Double, _ y: Double, _ w: Double = 1000, _ h: Double = 800) -> Display {
        let r = CGRect(x: x, y: y, width: w, height: h)
        return Display(frame: r, safe: r)
      }
      func use(_ screens: [Display]) {
        app.physical = screens
        app.displays = screens
        app.visits = Array(repeating: 0, count: screens.count)
        app.screenIndex = 0
        app.loadAlignment()
      }

      var burst = ScreenBurst()
      precondition(burst.record(0) == 0.45)
      precondition(burst.record(1.2) < 0.11 && burst.record(1.31) == 0)
      let old = display(0, 0)
      let anchor = SwimAnchor(id: 42, area: old.safe, point: CGPoint(x: 250, y: 400))
      let portrait = display(-800, 100, 800, 1200)
      let (index, moved) = anchor.resolve([old, portrait], ids: [17, 42])
      precondition(index == 1 && moved == CGPoint(x: -600, y: 700))
      let (fallback, point) = anchor.resolve([portrait, display(1000, 0)], ids: [17, 18])
      precondition(fallback == 0 && portrait.safe.contains(point))
      let laneSwimmer = SwiftWhale()
      defer { laneSwimmer.prefs.removePersistentDomain(forName: laneSwimmer.testDomain) }
      laneSwimmer.physical = [old, display(1000, 0)]
      laneSwimmer.displays = laneSwimmer.physical
      laneSwimmer.visits = [0, 0]
      laneSwimmer.lane = 1
      laneSwimmer.loadAlignment()
      laneSwimmer.right = false
      laneSwimmer.resume(at: anchor.point, time: 1, preserveHeading: true)
      precondition(!laneSwimmer.right && laneSwimmer.next == -1 && laneSwimmer.x == 750)

      // An edge split across two neighbors, including a narrow overlap.
      let split = [display(0, 0), display(1000, -120), display(1000, 680)]
      use(split)
      precondition(app.displayLinks.count == 3)
      precondition(app.connection(0, 2)?.vertical == false)
      precondition(app.connection(1, 2)?.vertical == true)
      precondition(app.connection(0, 2)!.limit > 0)
      use([display(0, 0), display(1000, 800), display(-2000, 0)])
      precondition(app.displayLinks.isEmpty && app.alignment.side == -1)
      precondition(app.hop(to: 2) == 0)

      // Four independent corrections around a cycle. The screen in the
      // lower right receives a different transform from each direction.
      let cycle = [display(0, 0), display(1000, 0), display(1000, -800), display(0, -800)]
      use(cycle)
      precondition(app.displayLinks.count == 4)
      let offsets = [22.0, -32, -18, 44]
      let ratios = [88.0, 103, 113, 95]
      for i in app.displayLinks.indices {
        app.selectLink(i)
        app.applyAlignment(offsets[i], ratios[i])
      }
      app.saveLinks()
      let keys = app.displayLinks.map(\.key)
      app.applyAlignment(0, 100)
      app.loadAlignment()  // cancel the pending edit
      precondition(app.displayLinks.map(\.offset) == offsets)
      precondition(app.displayLinks.map(\.ratio) == ratios.map { $0 / 100 })
      precondition(Set(keys).count == 4 && app.displays.map(\.frame) == cycle.map(\.frame))
      app.lane = 0  // Check a fixed lane before exercising the free swim gate below.
      app.depth = 64
      for link in app.displayLinks {
        let atEdge =
          link.vertical
          ? CGPoint(x: link.guide, y: link.edge) : CGPoint(x: link.edge, y: link.guide)
        let mapped = mapPoint(link.alignment, atEdge, true)
        for start in [link.a, link.b] {
          app.screenIndex = start
          app.priorScreen = app.displayLinks.compactMap { $0.other(start) }
            .first { $0 != link.other(start) }!
          app.sea = cycle[start].safe
          app.chooseNext()
          precondition(app.next == link.other(start) && app.pass.calibrated)
          precondition(app.pass.crossingY == link.guide)
          let transform = app.projection(at: atEdge)!
          app.positionNow = atEdge
          app.game = 5
          app.chaseLink = app.transferToChase()
          precondition(app.chaseLink?.from == start)
          precondition(app.projection(at: atEdge)?.ratio == transform.ratio)
          app.chaseLink = nil
          app.game = 0
          let sample = mapPoint(transform, atEdge, true)
          precondition(hypot(mapped.x - sample.x, mapped.y - sample.y) < 0.001)
          let startBox = CGRect(x: atEdge.x - 56, y: atEdge.y - 30, width: 112, height: 60)
          let endBox = mapBox(transform, startBox, true)
          precondition(abs(endBox.width / startBox.width - link.ratio) < 0.001)
          let cursor = CGPoint(
            x: mapped.x + (link.vertical ? 0 : 8), y: mapped.y - (link.vertical ? 8 : 0))
          let local = app.hitPoint(cursor, at: atEdge)
          precondition(abs(hypot(local.x - atEdge.x, local.y - atEdge.y) - 8 / link.ratio) < 0.01)
          let end = cycle[link.b].safe
          precondition(app.projection(at: CGPoint(x: end.midX, y: end.midY)) == nil)
          app.lane = 3
          app.destination = app.next
          app.gateStage = 2
          app.gateDelta = CGPoint(x: 140, y: 140)
          precondition(app.projection(at: atEdge)?.side == Int32(link.b))
          app.lane = 0
          app.gateStage = 0
          app.speed = 125
          var previous: CGPoint?
          var previousSide: Int?
          for _ in 0..<600 {
            let p = app.swim(1 / 30, bob: 0)
            let side = cycle[link.b].frame.contains(p) ? link.b : link.a
            var screenPoint = p
            if let t = app.projection(at: p), t.side == Int32(side) {
              screenPoint = mapPoint(t, p, true)
            }
            precondition(cycle[side].frame.insetBy(dx: -1, dy: -1).contains(screenPoint))
            if let last = previous, previousSide == side {
              precondition(hypot(screenPoint.x - last.x, screenPoint.y - last.y) < 8)
            }
            previous = screenPoint
            previousSide = side
            if app.screenIndex != start { break }
          }
          precondition(app.screenIndex == link.other(start))
        }
        // No jumps or reversals as the scale returns to normal.
        for percent in [50.0, 170] {
          var adjusted = link
          adjusted.adjust(80, percent)
          var previous = -1.0
          for d in 0...320 {
            let p =
              link.vertical
              ? CGPoint(x: adjusted.guide, y: link.edge - Double(d))
              : CGPoint(x: link.edge + Double(d), y: adjusted.guide)
            let q =
              adjusted.projection(at: p, reach: 300, scale: 1).map { mapPoint($0, p, true) } ?? p
            let distance = link.vertical ? link.edge - q.y : q.x - link.edge
            precondition(distance >= previous && distance - previous < 2.1)
            if d >= 300 { precondition(q == p) }
            previous = distance
          }
        }
      }
      // Starting an approach curve near the right edge used to apply
      // almost all of a 100 pt adjustment on its very first frame.
      app.selectLink(app.displayLinks.firstIndex { $0.a == 0 && $0.b == 1 }!)
      app.applyAlignment(100, 100)
      let route = app.displayLinks[app.selectedLink]
      let near = CGPoint(x: route.edge + 90, y: route.guide)
      app.lane = 3
      app.screenIndex = route.b
      app.destination = route.a
      app.gateDelta = CGPoint(x: -app.approachLength(route), y: 0)
      app.gateStage = 1
      precondition(app.projection(at: near) == nil && app.transferToChase() == nil)
      app.gateStage = 2
      let start = CGPoint(x: route.edge - app.gateDelta.x, y: route.guide)
      precondition(app.projection(at: start) == nil)
      let transform = app.projection(at: near)!
      precondition(transform.offset > 80)
      app.positionNow = near
      app.game = 5
      app.chaseLink = app.transferToChase()
      app.lane = 2
      app.loadAlignment()
      precondition(app.projection(at: near)?.offset == transform.offset)
      app.applyAlignment(app.alignment.offset, app.alignment.ratio * 100)
      app.saveLinks()
      app.chaseLink = nil
      app.gateStage = 0
      app.lane = 0
      app.loadAlignment()
      precondition(app.displayLinks.map(\.offset) == offsets)

      // Swim to a drop on the diagonally opposite screen. A catch must
      // still line up in physical coordinates after both calibrated hops.
      app.game = 5
      for from in cycle.indices {
        let goal = (from + 2) % cycle.count
        app.bait.display = goal
        app.bait.destination = CGPoint(x: cycle[goal].safe.midX, y: cycle[goal].safe.midY)
        app.screenIndex = from
        app.sea = cycle[from].safe
        app.chaseX = app.sea.width / 2
        app.chaseY = app.sea.height / 2
        app.pursuit = .zero
        var passed = Set<String>()
        for frame in 0..<480 {
          app.follow(app.bait.destination, age: Double(frame) / 30, dt: 1 / 30)
          app.swimmingPose.steer(
            right: app.right, angle: 0, dt: 1 / 30, chasing: true, leaping: false)
          if let transfer = app.chaseLink { passed.insert(transfer.link.key) }
        }
        precondition(passed.count == 2 && app.screenIndex == goal && app.chaseLink == nil)
        let mouth = app.sea.minX + app.chaseX + app.swimmingPose.heading * 43 * app.scale
        precondition(abs(mouth - app.bait.destination.x) < 1)
        precondition(abs(app.sea.minY + app.chaseY - app.bait.destination.y) < 1)
      }
      app.game = 0
      app.selectLink(2)
      app.applyAlignment(0, 100)
      app.saveLinks()
      app.loadAlignment()
      precondition(app.displayLinks.map(\.offset) == [22, -32, 0, 44])

      // A new primary changes all absolute origins. The original pair may
      // appear in reverse order, alongside a new screen, or disappear.
      let oldKey = "alignment-v1-left-1000x800--120-right-1000x800-0"
      app.prefs.set(["anchor": 92, "percent": 115, "offset": 15], forKey: oldKey)
      func discover(_ screens: [Display], _ names: [String]) -> [DisplayLink] {
        DisplayLink.discover(screens, ids: names, lane: 0, base: 1, prefs: app.prefs)
      }
      let reconnected = [display(0, 120), display(-1000, 0), display(1000, 120)]
      let ids = ["right", "left", "new"]
      let links = discover(reconnected, ids)
      let previous = links[0]
      precondition(previous.a == 1 && previous.b == 0)
      precondition(previous.offset == 15 && previous.ratio == 1.15)
      precondition(!links[1].calibrated && app.prefs.dictionary(forKey: previous.key) != nil)
      let rebooted = discover([display(0, -120), display(1000, 0)], ["left", "right"])[0]
      precondition(rebooted.key == previous.key && rebooted.offset == 15)
      for stale in [display(-1000, -1), display(-1000, 0, 1000, 840)] {
        precondition(!discover([reconnected[0], stale], ["right", "left"])[0].calibrated)
      }
      precondition(!discover(reconnected, ["replaced", "left", "new"])[0].calibrated)
      use([cycle[0]])
      precondition(app.displayLinks.isEmpty && app.pairKey().isEmpty)
      use(cycle)
      precondition(app.displayLinks.map(\.key) == keys)
      let row = (0..<41).map { display(Double($0 * 1000), 0) }
      let repeated = discover(row, Array(repeating: "Virtual screen", count: row.count))
      precondition(Set(repeated.map(\.key)).count == 40)
      use(row)
      precondition(app.displayLinks.count == 40 && app.hop(to: 40) == 1)
      app.screenIndex = 40
      precondition(app.hop(to: 0) == 39)
      print(
        "Display routes passed for split edges, cycles, 41 screens, saved pairs and v1 migration.")
    }
  }
#endif
