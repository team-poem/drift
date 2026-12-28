#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    static func verifyFreeSwimRecovery() {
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
