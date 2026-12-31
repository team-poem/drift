#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    static func verifyWorkArea() {
      let swim = SwiftWhale()
      defer { swim.prefs.removePersistentDomain(forName: swim.testDomain) }
      swim.lane = 3
      swim.base = 1
      swim.scale = 1
      swim.displays = [0, -1280, 1280].map {
        let frame = CGRect(x: $0, y: 0, width: 1280, height: 800)
        return Display(frame: frame, safe: frame)
      }
      swim.physical = swim.displays
      swim.sea = swim.displays[0].safe
      swim.visits = [0, 0, 0]
      swim.displayLinks = DisplayLink.discover(
        swim.physical, ids: ["center", "left", "right"], lane: 3, base: 1, prefs: swim.prefs)
      precondition(swim.neighbor(excluding: -1).0 == 1)
      // A short drag on the left display ends before the next regular sample.
      workSample(&swim.workArea, 1, -780, 400, 1)
      workSample(&swim.workArea, 1.06, -500, 400, 0)
      precondition(swim.neighbor(excluding: -1).0 == 2)
      swim.lane = 0
      precondition(swim.neighbor(excluding: -1).0 == 1)
      swim.lane = 3
      swim.quietPod = true
      precondition(swim.neighbor(excluding: -1).0 == 1)
      swim.quietPod = false
      // With a single exit, allow one extra local leg, then use the same guide.
      swim.displayLinks.removeLast()
      swim.displayLinks[0].adjust(65, 115)
      swim.roamFrom(CGPoint(x: 720, y: 400))
      swim.localLegs = 2
      swim.planLeg()
      precondition(swim.gateStage == 0 && swim.localLegs == 3)
      swim.planLeg()
      precondition(swim.gateStage == 1 && swim.destination == 1)
      swim.planLeg()
      precondition(swim.gateStage == 2 && swim.path.allSatisfy { $0.y == swim.displayLinks[0].guide })
      let depth = workRouteY(&swim.workArea, 1, 100, 700, -1100, 400, -900, 400,
                             -350, 400, -120, 400)
      precondition(abs(depth - 400) > 100)
      workSample(&swim.workArea, 24, -500, 400, 0)
      precondition(workRouteY(&swim.workArea, 1, 100, 700, -1100, 400, -900, 400,
                              -350, 400, -120, 400) == 400)

      // Repeated motion marks one part of the route. Move the cursor away
      // before the swimmer gets there and check the actual rendered path.
      swim.windows = [nil, nil, nil]
      swim.gateStage = 0
      swim.bait.offscreen = true
      swim.direct = true
      swim.react = true
      swim.load = 0.72
      swim.speed = 72
      swim.kind = 1
      swim.right = true
      swim.swimmingPose = Swimming(right: true)
      swim.pathU = 0
      swim.path = [200, 510, 820, 1130].map { CGPoint(x: $0, y: 408) }
      swim.positionNow = swim.path[0]
      swim.start = now()
      var passed = false
      for i in 0..<420 {
        let t = swim.start + Double(i) / 60
        let cursor = i < 64 ? CGPoint(x: 492 + (i / 8) % 2 * 22, y: 408) : CGPoint(x: 1250, y: 700)
        swim.lastInput = t
        swim.advance(at: t, dt: 1.0 / 60, pointer: cursor)
        if (475...535).contains(swim.positionNow.x) {
          precondition(abs(swim.positionNow.y - 408) > 25)
          passed = true
        }
      }
      precondition(passed && swim.touch.hover == 0 && swim.game == 0)
    }

    static func verifySlap() {
      let swim = SwiftWhale()
      defer { swim.prefs.removePersistentDomain(forName: swim.testDomain) }
      let area = CGRect(x: 0, y: 0, width: 1280, height: 960)
      swim.displays = [Display(frame: area, safe: area)]
      swim.physical = swim.displays
      swim.windows = [nil]
      swim.sea = area
      swim.lane = 3
      swim.kind = 1
      swim.swimming = true
      swim.bait.offscreen = true
      swim.react = false
      swim.direct = false
      for dx in [-1.0, 1.0] {
        for dy in [-1.0, 1.0] {
          swim.path = (0...3).map { i in
            CGPoint(x: 640 + dx * 68 * Double(i), y: 480 + dy * 132 * Double(i))
          }
          swim.speed = 23
          swim.pathU = 0
          swim.right = dx > 0
          swim.swimmingPose = Swimming(right: swim.right)
          swim.positionNow = swim.path[0]
          swim.roamAngle = 0
          swim.pitch = 0
          swim.start = 0
          swim.game = 0
          swim.phase = 0
          let dt = 1.0 / 60
          var coil = 0.0, strike = 0.0, height = 0.0
          for i in 0..<420 {
            let t = Double(i) * dt
            if i == 96 {
              swim.game = 4
              swim.playStart = t
              swim.jumpHeight = signatureHeight(1)
            }
            let previous = swim.positionNow
            let pitch = swim.pitch
            swim.advance(at: t, dt: dt, pointer: .zero)
            let p = swim.positionNow
            precondition(hypot(p.x - previous.x, p.y - previous.y) < 5)
            precondition(abs(swim.pitch - pitch) < 0.11)
            if i == 96 { height = p.y }
            if i == 181 {
              coil = dx * swim.pitch
              precondition(p.y > height && p.y < height + 60)
            }
            if i == 215 { strike = dx * swim.pitch }
          }
          precondition(coil < -0.60 && strike > 0.28)
          precondition(swim.game == 0 && swim.pitch * dx * dy > 0.55)
          swim.trick = 2
          swim.trickStart = 7
          for i in 0...130 {
            swim.advance(at: 7 + dt * Double(i), dt: dt, pointer: .zero)
            if i == 43 { precondition(dx * swim.pitch < -0.4) }
            if i == 67 { precondition(dx * swim.pitch > 0.2) }
          }
          precondition(swim.trick == 0 && swim.pitch * dx * dy > 0.55)
        }
      }
      print("Orca tail strikes on four steep paths returned to their original inclinations.")
    }

    static func verifyFreeSwimRecovery() {
      verifyWorkArea()
      verifySlap()
      let swim = SwiftWhale()
      defer {
        swim.timer?.invalidate()
        swim.prefs.removePersistentDomain(forName: swim.testDomain)
      }
      let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
      let screen = Display(frame: area, safe: area)
      swim.physical = [screen]
      swim.displays = [screen]
      swim.sea = area
      swim.lane = 3
      swim.base = 1.6
      swim.scale = swim.base
      swim.swimming = true
      // One horizontal extremum. The old look-ahead and movement directions
      // disagreed here, producing five changes of facing for a single bend.
      for species in 0..<6 {
        swim.kind = species
        for fps in [30, 60, 75] {
          let dt = 1.0 / Double(fps)
          for initial in [true, false] {
            swim.right = initial
            swim.swimmingPose = Swimming(right: initial)
            swim.swimmingPose.beat(age: 0, dt: dt, species: species, load: 0)
            swim.speed = 24
            swim.pathU = 0
            swim.turnDrift = 0
            swim.path = [CGPoint(x: 1696, y: 200), CGPoint(x: 1776, y: 200),
                         CGPoint(x: 1429.2, y: 850), CGPoint(x: 1236, y: 850)].map {
              initial ? $0 : CGPoint(x: area.width - $0.x, y: $0.y)
            }
            swim.positionNow = swim.path[0]
            var turns = 0
            for frame in 0..<(12 * fps) {
              if frame % (fps / 2) == 0 {
                let anchor = swim.currentAnchor()
                swim.sea.origin.x = swim.sea.origin.x == 0 ? -120 : 0
                let point = CGPoint(x: anchor.point.x + swim.sea.minX - anchor.area.minX,
                                    y: anchor.point.y)
                precondition(swim.remapCruise(from: anchor, to: point))
                swim.physical[0].safe = swim.sea
              }
              let old = swim.swimmingPose.facingRight
              swim.positionNow = swim.roam(dt)
              swim.swimmingPose.steer(right: swim.right, angle: swim.roamAngle, dt: dt,
                                      chasing: false, leaping: false)
              if old != swim.swimmingPose.facingRight { turns += 1 }
            }
            precondition(turns == 1 && swim.pathU > 0.35)
            swim.sea = area
            swim.physical = [screen]
          }
        }
      }
      swim.kind = 4
      swim.positionNow = CGPoint(x: 960, y: 540)
      for i in 0..<24 {
        let t = Double(i) * 0.5
        swim.clearTouch()
        swim.resume(at: swim.positionNow, time: t, preserveHeading: true)
        precondition(swim.hoverUntil <= t)
      }
      swim.resume(at: swim.positionNow, time: 15)
      precondition(swim.hoverUntil > 15)
      swim.restart(1.3, displayInterrupted: true)
      swim.restart(15, displayInterrupted: true)
      precondition(swim.interruptedSwim?.point == swim.positionNow)
      swim.restart(0.25)
      precondition(swim.interruptedSwim == nil)
      print("Single free-swim turns, display changes and interrupted swims passed.")
    }
  }
#endif
