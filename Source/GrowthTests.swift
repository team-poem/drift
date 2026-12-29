#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    func exerciseGrowth() {
      Journey.selfTest()
      AIUsage.selfTest()
      precondition(!growing && sources.isEmpty && usage.isEmpty)
      func capture(_ view: NSView, _ name: String) {
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "test-" + name + ".png"))
      }
      clearTouch()
      game = 0
      first = true
      timer?.invalidate()
      begin()
      var date = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
      journey = Journey(prefs: prefs, clock: { date })
      let tabs = DriftTabs(self)
      func viewTab(_ i: Int, _ name: String) {
        tabs.select(i)
        capture(tabs, name)
      }
      viewTab(1, "welcome")
      enableGrowth(true)
      precondition(growthLook.stage == 0 && base < 0.7)
      reward { $0.tokens("Claude Code", 1200, 250) }
      reward { $0.play() }
      deadline = Date().timeIntervalSince1970 - 1
      recordLoad(true)
      precondition(journey.dailyXP == 122)
      viewTab(1, "whale")
      showLog(0)
      let log = logbook!
      log.name!.stringValue = "Lumi"
      log.rename()
      precondition(journey.whale.name == "Lumi")
      for i in 0...4 {
        log.show(i)
        if i == 1 {
          log.previewStage = 4
          log.previewRoute = 4
          log.build()
        }
        capture(log.window.contentView!, "log-\(i)")
      }
      // Simulate work over several days, including the pause to pick a sea.
      func nextDay() {
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        reward { $0.tokens("Codex", 1_100_000, 100) }
      }
      nextDay()
      precondition(pendingShow && journey.whale.stage == 1)
      pendingShow = false
      trick = 8
      reward { $0.tokens("Claude Code", 1234, 0) }
      precondition(lookState.stage == 0)
      evolutionSurfaced = false
      trickStart = now() - 0.85
      frame(nil)
      precondition(evolutionSurfaced && lookState.stage == 1 && game == 4)
      game = 0
      trick = 0
      for _ in 0..<5 { nextDay() }
      precondition(journey.whale.pending && journey.whale.stage == 1)
      log.show(1)
      log.previewRoute = 4
      log.evolve()
      precondition(journey.whale.stage == 2 && journey.whale.route == 4)
      applyProfile()
      for _ in 0..<70 { nextDay() }
      applyProfile()
      precondition(journey.whale.level == 100 && journey.whale.stage == 5)
      log.show(1)
      precondition(growthLook.marks == 3 && log.markHint?.stringValue == journey.whale.markSummary)
      capture(log.window.contentView!, "markings")
      viewTab(1, "leviathan")
      viewTab(2, "journey")
      let card = WhaleCard(self, totals: false, tools: false)
      let png = card.png()!
      let rep = NSBitmapImageRep(data: png)!
      precondition(rep.pixelsWide == 960 && rep.pixelsHigh == 1000 && png.count > 10000)
      try! png.write(to: URL(fileURLWithPath: "test-card.png"))
      for mode in 0...3 {
        prefs.set(mode, forKey: "growthMode")
        applyProfile()
        precondition(lookState.width == [168.0, 100, 112, 68][mode])
      }
      prefs.set(0, forKey: "growthMode")
      log.show(3)
      log.adoption!.stringValue = "Dodo"
      log.speciesList!.selectItem(at: 3)
      log.adopt()
      precondition(journey.whale.name == "Dodo" && lookState.stage == 0 && kind == 3)
      precondition(growthLook.marks == 0 && journey.pod[0].markingProgress.count == 3)
      journey.select(0)
      partner = 1
      applyProfile()
      func idleFrame() {
        inputIdle = true
        keyAt = now()
        lastInput = keyAt - 4
        party.idle = 4
        last = keyAt - 0.033
        advance(at: keyAt, dt: 0.033, pointer: CGPoint(x: -10000, y: -10000))
      }
      idleFrame()
      precondition(companionImage != nil && partner == 1)
      let followerPhase = companionPhase
      updateBuddy(
        CGRect(x: positionNow.x - 56, y: positionNow.y - 30, width: 112, height: 60),
        companionAt + 0.14, 0)
      var calf = Swimming()
      calf.beat(age: 0, dt: 0, species: journey.pod[partner].species, load: 0)
      precondition(companionPhase > followerPhase && companionPose.turnTime == calf.turnTime)
      partner = -1
      journey.setCompanion(1)
      applyProfile()
      idleFrame()
      precondition(companionImage == nil && guideSwimmers.map(\.id) == [1])
      precondition(guideSwimmers[0].sprite.width == BuddyWidth)
      log.show(2)
      capture(log.window.contentView!, "guide")
      for n in 1...learnedMoves.count where n != 7 {
        game = 0
        performMove(n)
        precondition(trick == (n == 8 ? 9 : n))
        for i in 0...185 {
          trickStart = now() - Double(i) / 30
          playStart = trickStart
          last = now() - 1.0 / 30
          frame(nil)
          precondition(positionNow.x.isFinite && positionNow.y.isFinite && swimming)
          if trick == 0 { break }
        }
        precondition(trick == 0)
      }
      log.window.close()
      nextDay()
      trigger(2)
      let playingXP = journey.dailyXP
      restart(10)
      timer?.invalidate()
      first = true
      begin()
      precondition(game == 0 && journey.dailyXP == playingXP)
      enableGrowth(false)
      precondition(
        lookState.width == 112 && companionImage == nil && guideSwimmers.isEmpty && usage.isEmpty)
      journey = Journey(prefs: prefs, clock: { date })
      enableGrowth(true)
      precondition(journey.pod.count == 2 && journey.whale.name == "Lumi" && lookState.stage == 5)
      // Toggle a second source while a bridge write is still waiting for an FSEvents callback.

      prefs.set(["Other"], forKey: "sources")
      connectUsage()
      let originalReader = usage["Other"]!
      precondition(originalReader.isWatching)
      try! UsageBridge.append(["other", "bridge-1", "500", "30", "10"], home: testHome)
      prefs.set(["Cursor", "Other"], forKey: "sources")
      connectUsage()
      precondition(originalReader === usage["Other"])
      try! UsageBridge.append(["cursor", "bridge-2", "300", "60", "60"], home: testHome)
      let until = Date(timeIntervalSinceNow: 7)
      while (journey.today["Other"] == nil || journey.today["Cursor"] == nil) && Date() < until {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
      }
      precondition(
        journey.today["Other"] == 520 && journey.today["Cursor"] == 300, "Received \(journey.today)"
      )
      enableGrowth(false)
      precondition(usage.isEmpty && !originalReader.isWatching)
      print("Live bridge events retained across source changes. Monitoring stopped on pause.")
      print(
        "Growth, evolution, local AI counts, moves, companions, adoption, card and restore passed")
    }
  }
#endif
