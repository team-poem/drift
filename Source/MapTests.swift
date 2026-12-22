#if DRIFT_TEST
  import AppKit

  private final class TestBackdrop: NSView {
    override func draw(_ dirtyRect: NSRect) {
      NSColor.windowBackgroundColor.setFill()
      dirtyRect.fill()
    }
  }
  extension SwiftWhale {
    private func verifyNearbyLife() {
      for mode in 0...2 {
        companions = mode
        for power in [true, false, nil] {
          let state = power.map { ($0, 50, $0) }
          setNearbyLife(power: state, lowPower: false, reduceMotion: false)
          precondition(school == (mode == 1 || (mode == 0 && power == true)))
          precondition(habitatEnabled == (mode == 1 || (mode == 0 && power != false)))
          setNearbyLife(power: state, lowPower: true, reduceMotion: false)
          precondition(!school && !habitatEnabled)
          setNearbyLife(power: state, lowPower: false, reduceMotion: true)
          precondition(!school && !habitatEnabled)
        }
      }
      companions = 0
      setNearbyLife(power: (false, 100, true), lowPower: false, reduceMotion: false)
      precondition(!school && habitatEnabled)
      precondition(!inputIsQuiet(keyIdle: 0.5))
      inputIdle = true
      func visible() -> Bool { allowHabitatLife(near: false, active: false) }
      precondition(visible() && !allowHabitatLife(near: true, active: false))
      precondition(!allowHabitatLife(near: false, active: true))
      let meal = Bait.Drop(source: "Codex", queued: now())
      let area = CGRect(x: 0, y: 0, width: 1440, height: 900)
      displays = [Display(frame: area, safe: area)]
      positionNow = CGPoint(x: 350, y: 470)
      swimming = true
      game = 5
      bait.automatic = true
      bait.scheduled = meal
      deferAutomaticDrop(at: meal.queued + 1)
      precondition(game == 0 && bait.pending?.queued == meal.queued && bait.scheduled == nil)
      precondition(returnFrom == positionNow && returnStart != 0)
      swimming = false
      returnStart = 0
      bait.pending = nil
      game = 5
      deferAutomaticDrop(at: meal.queued + 2)
      precondition(game == 5 && bait.pending == nil)
      game = 0
      deadline = now() + 60
      precondition(!visible())
      deadline = 0
      journey.setCompanion(Journey.discoveryOrder[0])
      precondition(!visible())
      journey.setCompanion(-1)
      precondition(visible())
      inputIdle = false
      precondition(!visible())
      print("Nearby life respects power, motion, focus, input, proximity and existing companions.")
    }

    // Use synthetic readings for the graphs, with no live file or network subscriptions.
    private func sampleReadings() {
      let t = now()
      var counter = Counter(index: 1, received: 0, sent: 0)
      for s in 0...60 {
        let u = Double(s)
        let x = t - 60 + u
        if s > 0 {
          let wave = sin(u * 0.36) + cos(u * 0.9)
          load = 0.31 + 0.12 * wave + 0.08 * sin(u * 2.1)
          history.append((x, load))
          counter.received += UInt64(900_000 + 410_000 * wave)
          counter.sent += UInt64(140_000 + 90_000 * sin(u * 0.64) + 45_000 * cos(u * 2.4))
        }
        rates(&traffic, &counter, 1, x)
      }
      received = Double(counter.received)
      sent = Double(counter.sent)
      lastCPUValid = true
      systemLoad = load * 0.2
      userLoad = load - systemLoad
      prefs.set(["Codex", "Claude Code", "Gemini CLI"], forKey: "sources")
      for key in sources { usage[key] = AIUsage(home: testHome, environment: [:]) }
      var time = Date().addingTimeInterval(-54)
      pulse = UsagePulse(clock: { time })
      for (i, value) in [
        986, 544, 320, 1650, 2040, 1264, 2120, 440, 740, 982, 813, 1920, 356, 1098,
      ].enumerated() {
        pulse.record(["Codex", "Claude Code", "Gemini CLI"][i % 3], value, 0)
        time.addTimeInterval(4)
      }
      time = Date()
    }
    // No visible windows, network, account access, or real preferences.
    func verifyMap() {
      defer { prefs.removePersistentDomain(forName: testDomain) }
      DriftLanguage.load(prefs)
      testSwimming()
      Journey.selfTest()
      AIUsage.selfTest()
      var day = Date()
      journey = Journey(prefs: prefs, clock: { day })
      journey.begin()
      growing = true
      journey.rename("Focus")
      journey.tokens("Codex", 410_000, 19)
      verifyNearbyLife()
      kind = 0
      lookState = growthLook
      precondition(shopUse(.santa) && shopUse(.midnight))
      let header = DriftTabs(self)
      header.select(6)
      let map = header.page as! MapPage
      let initial = positionNow
      precondition(journey.furthestRegion >= 1 && journey.furthestRegion < 3)
      map.preview(6)
      precondition(!map.travelButton.isEnabled && !travel(to: 6) && habitat == 0)
      map.preview(1)
      precondition(habitat == 0 && map.travelButton.isEnabled)
      map.travelButton.performClick(nil)
      precondition(habitat == 1 && Journey(prefs: prefs).activeRegion == 1)
      precondition(positionNow == initial && !bait.showing && game == 0 && trick == 0)
      let old = journey.whale
      precondition(travel(to: 0) && travel(to: 1) && journey.whale.route == old.route)
      precondition(journey.whale.xp == old.xp && journey.whale.name == "Focus")
      func capture(_ view: NSView, _ name: String) {
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "test-" + name + ".png"))
      }
      for _ in 0..<4 {
        day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        journey.tokens("Codex", 72_410, 6210)
        journey.tokens("Claude Code", 41_700, 4102)
        journey.tokens("Gemini CLI", 10_890, 523)
      }
      sampleReadings()
      lookState = growthLook
      precondition(habitat == 1 && journey.furthestRegion >= 3)
      let panel = Settings(self)
      panel.updatePreview()
      settings = panel
      let book = Logbook(self)
      book.tabs.selectedSegment = 0
      book.switchPage()
      book.name?.stringValue = "Draft"
      logbook = book
      for language in ["ko", "en"] {
        let current = settings!
        current.languagePicker.selectItem(at: language == "ko" ? 1 : 0)
        current.changeLanguage()
        DriftLanguage.load(prefs)
        precondition(DriftLanguage.korean == (language == "ko"))
        precondition(logbook?.name?.stringValue == "Draft" && journey.whale.name == "Focus")
        precondition(!settings!.window.isVisible && !logbook!.window.isVisible)
        precondition(journey.hat == .santa && journey.dye == .midnight && habitat == 1)
        journey.rename("Mochi")
        let tabs = DriftTabs(self)
        precondition(tabs.tabs.label(forSegment: 6) == (language == "ko" ? "지도" : "Map"))
        tabs.appearance = NSAppearance(named: .darkAqua)
        for i in 0...6 {
          tabs.select(i)
          tabs.update()
          capture(tabs, "\(language)-\(i)")
          if i == 0 {
            tabs.appearance = NSAppearance(named: .aqua)
            capture(tabs, "\(language)-overview-light")
            tabs.appearance = NSAppearance(named: .darkAqua)
          }
          if let shop = tabs.page as? ShopPage {
            shop.selectColors(true)
            capture(tabs, "\(language)-colors")
          }
          if let page = tabs.page as? MapPage {
            page.preview(6)
            precondition(!page.travelButton.isEnabled)
            capture(tabs, "\(language)-locked")
            tabs.appearance = NSAppearance(named: .aqua)
            page.preview(2)
            capture(tabs, "\(language)-light")
          }
        }
        let root = settings!.window.contentView!
        let backdrop = TestBackdrop(frame: root.bounds)
        root.addSubview(backdrop, positioned: .below, relativeTo: nil)
        capture(root, "\(language)-settings")
        backdrop.removeFromSuperview()
        for i in 0..<5 {
          let log = logbook!
          log.tabs.selectedSegment = i
          log.switchPage()
          if i == 2 {
            let key = log.key
            precondition(travel(to: 0) && log.key != key)
            let fields = log.root.subviews.compactMap { $0 as? NSTextField }
            precondition(
              fields.contains { $0.stringValue == regionName(0) && $0.frame.minY == 355 })
            precondition(fields.contains { $0.stringValue == discoveryRequirement(6) })
            precondition(travel(to: 1))
          }
          capture(log.window.contentView!, "\(language)-book-\(i)")
        }
        journey.rename("Focus")
        logbook!.tabs.selectedSegment = 0
        logbook!.switchPage()
        logbook!.name?.stringValue = "Draft"
      }
      for _ in 0..<14 {
        day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        journey.tokens("Codex", 1_500_000, 0)
      }
      precondition(journey.furthestRegion == 6 && habitat == 1)
      var icons = Set<Data>()
      let play = PlayPage(self)
      for region in 0...6 {
        map.preview(region)
        map.travelButton.performClick(nil)
        precondition(habitat == region && Journey(prefs: prefs).activeRegion == region)
        icons.insert(habitatBaitIcon(region).tiffRepresentation!)
        play.update()
        precondition(play.drop.title.contains(habitatFoodName(region).lowercased()))
        capture(play, "water-\(region)")
      }
      precondition(icons.count == 7 && windows.isEmpty)
      growing = false
      precondition(!travel(to: 0) && journey.activeRegion == 6)
      print(
        "Map preview, travel, persistence, seven foods, both languages and draft preservation passed."
      )
    }
  }
#endif
