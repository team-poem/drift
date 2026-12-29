#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    func verifyWhaleClick() {
      defer { prefs.removePersistentDomain(forName: testDomain) }
      let area = CGRect(x: 0, y: 0, width: 1024, height: 768)
      displays = [Display(frame: area, safe: area)]
      physical = displays
      windows = [nil]
      bait.offscreen = true
      swimming = true
      direct = true
      school = true
      inputIdle = true
      let panel = panel(at: 0, create: true)!
      let surface = panel.contentView as! Surface
      let tabs = DriftTabs(self)
      let vc = NSViewController()
      vc.view = tabs
      popover = NSPopover()
      popover?.contentViewController = vc
      defer {
        popover?.contentViewController = nil
        popover = nil
      }
      func show(_ factor: Double) {
        let box = CGRect(x: 310, y: 320, width: 112 * factor, height: 60 * factor)
        positionNow = CGPoint(x: box.midX, y: box.midY)
        paint(Breach(), leap: false, age: 3, time: 3, elapsed: 0, mouse: .zero, k: factor)
        render(box, alpha: 0.22)
      }
      // Map a source pixel to the real, tilted layer in the hidden panel.
      func screenPixel(_ x: Int, _ y: Int) -> CGPoint {
        let sprite = surface.sprite
        let col = swimmingPose.facingRight ? 111 - x : x
        let p = CGPoint(
          x: (Double(col) + 0.5) * sprite.bounds.width / 112,
          y: (59.5 - Double(y)) * sprite.bounds.height / 60)
        let local = sprite.convert(p, to: surface.layer)
        return panel.convertPoint(toScreen: surface.convert(local, to: nil))
      }
      func send(
        _ type: NSEvent.EventType, _ point: CGPoint,
        _ flags: NSEvent.ModifierFlags = []
      ) {
        whaleClick(type, at: point, in: panel, modifiers: flags, time: 10)
      }
      func click(_ point: CGPoint, _ flags: NSEvent.ModifierFlags = []) {
        send(.leftMouseDown, point, flags)
        send(.leftMouseUp, point, flags)
      }
      for species in 0...5 {
        kind = species
        for yaw in [0.0, 0.5, 1.0] {
          swimmingPose.yaw = yaw
          pitch = 0.45 - yaw * 0.9
          show(yaw == 1 ? 1.5 : 0.75)
          let center = screenPixel(yaw == 0.5 ? 55 : 31, 30)
          let blank = screenPixel(3, 4)
          precondition(hitsBody(center, in: panel) && !hitsBody(blank, in: panel))
          tabs.open(.play)
          click(blank)
          precondition(tabs.current == .play)
          send(.leftMouseDown, center)
          precondition(tabs.current == .play && !holding && dashboardPress != nil)
          checkDashboardPress(down: false, time: 10.05)
          send(.leftMouseUp, center)
          precondition(tabs.current == .home && dashboardPress == nil && game == 0 && clickDue == 0)
        }
      }
      tabs.open(.play)
      pitch = 0
      swimmingPose = Swimming()
      show(1)
      let body = screenPixel(35, 30)
      // A baitfish is painted in the same bitmap as the shark, outside its body.
      precondition(pixels[47 * 112 + 78] != 0)
      click(screenPixel(78, 47))
      inputIdle = false
      show(1)
      precondition(pixels[47 * 112 + 78] == 0)
      for flags in [NSEvent.ModifierFlags.command, .shift, .control] { click(body, flags) }
      send(.leftMouseDown, body)
      send(.leftMouseDragged, screenPixel(45, 30))
      send(.leftMouseUp, body)
      direct = false
      click(body)
      direct = true
      send(.leftMouseDown, body)
      checkDashboardPress(down: true, time: 11)
      checkDashboardPress(down: false, time: 11.05)
      precondition(dashboardPress != nil)
      checkDashboardPress(down: false, time: 11.4)
      precondition(dashboardPress == nil)
      send(.leftMouseDown, body)
      releasePointer()
      send(.leftMouseUp, body)
      precondition(tabs.current == .play && dashboardPress == nil)
      click(body, .option)
      precondition(tabs.current == .play && clickDue > 10)
      click(body, .option)
      precondition(game == 2 && tabs.current == .play)
      precondition(!panel.isVisible && popover?.isShown == false)
      print(
        "Whale body clicks opened Overview in all six species. Transparent pixels, fish, drags and modified clicks did not."
      )
    }
  }
#endif
