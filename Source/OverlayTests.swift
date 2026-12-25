#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    // The optional WindowServer check orders only empty, transparent panels.
    // The default suite runs the same assertions without showing any windows.
    func verifyOverlays(orderWindows: Bool) {
      defer { prefs.removePersistentDomain(forName: testDomain) }
      if orderWindows { layoutDisplays() }
      windows = Array(repeating: nil, count: max(2, layout.count))
      let first = panel(at: 0, create: true)!
      bait.prepare(0x66ccdd, hunt: false, region: 1)
      let meal = bait.testPanel!
      let second = panel(at: 1, create: true)!
      let guide = floatingPanel(.guide)
      defer {
        [guide, first, meal, second].forEach { $0.orderOut(nil) }
        bait.clear()
      }
      let flags: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle,
      ]
      for window in [first, second, meal] {
        precondition(window.sharingType == .readOnly)
        precondition(window.collectionBehavior.contains(flags))
        precondition(!window.collectionBehavior.contains(.moveToActiveSpace))
        precondition(!window.collectionBehavior.contains(.fullScreenNone))
        precondition(!window.hidesOnDeactivate && window.ignoresMouseEvents)
        precondition(window.styleMask.contains(.nonactivatingPanel))
        precondition(window.level.rawValue > NSWindow.Level.screenSaver.rawValue)
        precondition(window.level.rawValue < Int(CGWindowLevelForKey(.cursorWindow)))
      }
      precondition(
        guide.level == .floating && !guide.collectionBehavior.contains(.canJoinAllSpaces))
      precondition(first.level == second.level && meal.level.rawValue > first.level.rawValue)
      first.ignoresMouseEvents = false
      clickDue = now() + 0.2
      queued = 4
      returnStart = 10
      change(Notification(name: NSWorkspace.activeSpaceDidChangeNotification))
      precondition(clickDue == 0 && queued == 4 && returnStart == 10)
      precondition(first.ignoresMouseEvents && meal.ignoresMouseEvents)
      if orderWindows {
        func layer(_ w: NSWindow) -> Int {
          let list =
            CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(w.windowNumber))
            as? [NSDictionary]
          guard let own = list?.first, let n = own[kCGWindowLayer as String] as? NSNumber else {
            preconditionFailure("No layer for test panel")
          }
          if w !== guide {
            precondition((own[kCGWindowSharingState as String] as? NSNumber)?.intValue == 1)
          }
          return n.intValue
        }
        guard !layout.isEmpty else { preconditionFailure("A macOS login session is required.") }
        let point = layout[0].visibleFrame.origin
        for window in [first, meal, second, guide] {
          window.setFrameOrigin(point)
          window.orderFrontRegardless()
          window.displayIfNeeded()
          precondition(!window.isKeyWindow && !window.isMainWindow)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        let readings = [guide, first, second, meal].map(layer)
        print("WindowServer layers (floating, swimmer, new swimmer, food): \(readings)")
        precondition(
          readings[0] < readings[1] && readings[1] == readings[2] && readings[2] < readings[3])
        precondition(readings[1] > NSWindow.Level.screenSaver.rawValue)
        swimming = true
        physical[0].safe.origin.y += 20
        let changeScreen = Notification(name: NSApplication.didChangeScreenParametersNotification)
        lane = 3
        kind = 4
        base = 1.6
        right = false
        phase = 2.5
        positionNow = CGPoint(x: layout[0].frame.midX, y: layout[0].frame.midY)
        let original = positionNow
        for _ in 0..<30 { change(changeScreen) }
        precondition(screenBurst.count == 30 && swimming && timer == nil)
        settleScreens()
        precondition(screenBurst.count == 0 && screenTimer == nil && timer == nil)
        precondition(positionNow == original && !right && phase == 2.5)
        precondition(swimming && physical[0].safe == layout[0].visibleFrame)

        // Simulate a removed neighbour while crossing its edge.
        physical.append(physical[0])
        gateStage = 2
        destination = physical.count - 1
        for _ in 0..<10 { change(changeScreen) }
        settleScreens()
        precondition(positionNow == original && path[3] == original && !right && phase == 2.5)
        precondition(gateStage == 0 && destination == -1 && timer == nil)
        print("Screen bursts preserved shark position, phase and heading across a removed crossing.")
        precondition(swimming && physical[0].safe == layout[0].visibleFrame)
      }
      print("Overlay levels, capture sharing, Space behavior, and click-through passed.")
    }
  }
#endif
