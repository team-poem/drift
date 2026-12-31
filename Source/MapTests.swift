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
      let swim = SwiftWhale()
      defer { swim.prefs.removePersistentDomain(forName: swim.testDomain) }
      let meal = Bait.Drop(source: "Codex", queued: now())
      let area = CGRect(x: -1440, y: 210, width: 1440, height: 900)
      swim.displays = [Display(frame: area, safe: area)]
      swim.physical = swim.displays
      swim.positionNow = CGPoint(x: -350, y: 470)
      swim.swimming = true
      swim.growing = true
      swim.journey.begin()
      swim.journey.tokens("Codex", 5_000, 0)
      let food = swim.bait
      food.offscreen = true
      swim.sea = area
      swim.trigger(7, manual: false)
      let origin = swim.mouth(.zero)
      for n in 1...4 {
        let target = food.point
        for dx in [-50.0, 50.0] {
          swim.slalom(
            CGPoint(x: target.x - origin.x + dx, y: target.y - origin.y), meal.queued, Double(n))
        }
        precondition(
          food.gate.cleared == n && food.clickThrough && food.rendered
            && food.testPanel?.frame.width == 80)
      }
      swim.finishChase(swim.positionNow, time: meal.queued)
      precondition(swim.prefs.integer(forKey: "bestSlalom") == 13 && !food.rendered)
      swim.startDrop(source: meal.source)
      precondition(food.testPanel?.frame.width == 48)
      food.scheduled = meal
      precondition(area.insetBy(dx: 120, dy: 70).contains(food.destination))
      let xp = swim.journey.dailyXP
      for frame in 1...8 {
        let dt = Double(frame) / 4
        let t = meal.queued + dt
        // Mouse activity, then typing. Both must leave the live drop alone.
        swim.updateActivity(at: t, keyIdle: frame < 6 ? 10 : 0, quiet: false)
        swim.preyStep(t, elapsed: dt)
        if frame == 3 || frame == 5 {
          swim.change(Notification(name: NSWorkspace.activeSpaceDidChangeNotification))
          precondition(swim.swimming && food.scheduled?.queued == meal.queued)
        }
        precondition(swim.game == 5 && food.pending == nil && food.isChasing && !swim.inputIdle)
        precondition(
          food.clickThrough && food.rendered && !food.showing && area.contains(food.point))
      }
      food.point = swim.mouth(swim.positionNow)
      for dt in [2.1, 2.2, 2.6] {
        swim.catchPrey(swim.positionNow, time: meal.queued + dt, elapsed: dt)
      }
      precondition(swim.journey.catchesToday == 1 && swim.journey.dailyXP == xp + 25)
      precondition(swim.game == 0 && !food.rendered && !food.isChasing && food.scheduled == nil)
      precondition(swim.lane == 3 && swim.returnStart == 0 && swim.path[3] == swim.positionNow)
      swim.lane = 0  // A fixed route returns to its lane if focus interrupts the chase.
      swim.startDrop(source: meal.source)
      food.scheduled = meal
      swim.deadline = now() + 60
      swim.updateActivity(at: meal.queued + 3, keyIdle: 10, quiet: true)
      precondition(swim.game == 0 && food.pending?.queued == meal.queued && food.scheduled == nil)
      precondition(swim.returnFrom == swim.positionNow && swim.returnStart != 0)
      swim.startDrop(source: nil)
      swim.updateActivity(at: meal.queued + 4, keyIdle: 0, quiet: false)
      precondition(swim.game == 5 && !food.automatic && food.pending?.queued == meal.queued)
      swim.cancelPlay()
      print("Input kept falling food visible. Focus deferred a drop. The catch earned XP once.")
      SwiftWhale().verifyFeedingRoutes()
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
      SwiftWhale().verifyWhaleClick()
      SwiftWhale().verifyOverlays(orderWindows: false)
      SwiftWhale.verifyDisplayLinks()
      testCalibrationUI()
      testMenuActions()
      Journey.selfTest()
      AIUsage.selfTest()
      var day = Date()
      journey = Journey(prefs: prefs, clock: { day })
      journey.begin()
      growing = true
      journey.rename("Focus")
      let following = MapPage(self)
      let browsing = MapPage(self)
      browsing.preview(6)
      journey.tokens("Codex", 110_000, 19)
      journey.fundTest(300)
      following.update()
      browsing.update()
      precondition(habitat == 1 && following.selected == 1 && !following.travelButton.isEnabled)
      precondition(browsing.selected == 6 && !browsing.travelButton.isEnabled)
      let controls = following.subviews.compactMap { $0 as? NSButton }
      precondition(controls.count == 10)
      for (i, button) in controls.enumerated() {
        precondition(!button.allowsVibrancy && following.bounds.contains(button.frame))
        precondition(!controls.prefix(i).contains { $0.frame.intersects(button.frame) })
      }
      let arrows = controls.filter { $0.image != nil }
      precondition(arrows.count == 2 && !arrows[0].isEnabled && arrows[1].isEnabled)
      arrows[1].performClick(nil)
      precondition(following.selected == 7 && !following.travelButton.isEnabled && habitat == 1)
      precondition(controls.filter { $0.isHidden }.count == 1)
      arrows[0].performClick(nil)
      precondition(following.selected == 1 && !controls.contains { $0.isHidden })
      precondition(journey.equippedCompanions.isEmpty)
      journey.setAllCompanions(false)
      verifyNearbyLife()
      journey.setAllCompanions(true)
      precondition(travel(to: 0))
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
      buildMarks()
      let reset = Int(Date().addingTimeInterval(7200).timeIntervalSince1970)
      usage["Codex"]?.allowance = Allowance(
        [
          "primary": ["used_percent": 32, "window_minutes": 300, "resets_at": reset],
          "secondary": ["used_percent": 19, "window_minutes": 10080, "resets_at": reset + 86400],
        ], date: Date())
      usage["Claude Code"]?.allowance = Allowance(
        [
          "five_hour": ["used_percentage": 58, "resets_at": reset + 600],
          "seven_day": ["used_percentage": 8, "resets_at": reset + 120000],
        ], date: Date(), claude: true)
      prefs.register(defaults: ["size": 100, "alpha": 88, "mode": 1, "pace": 100, "lane": 3])
      lane = 3
      lookState = growthLook
      precondition(habitat == 3 && journey.furthestRegion == 3)
      precondition(travel(to: 1))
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
        precondition(MenuPage.map.title == (language == "ko" ? "지도" : "Map"))
        // Popovers can use a vibrant appearance even when the desktop is in light mode.
        tabs.appearance = NSAppearance(named: .vibrantLight)
        tabs.open(.whale)
        capture(tabs, "\(language)-popover-whale")
        tabs.back()
        tabs.appearance = NSAppearance(named: .darkAqua)
        for i in 0...6 {
          tabs.select(i)
          tabs.update()
          capture(tabs, "\(language)-\(i)")
          if i == 0 {
            tabs.appearance = NSAppearance(named: .aqua)
            capture(tabs, "\(language)-overview-light")
            updates.exampleOffer { _ in }
            tabs.update()
            capture(tabs, "\(language)-update-light")
            tabs.appearance = NSAppearance(named: .darkAqua)
            capture(tabs, "\(language)-update-dark")
            updates.later()
            tabs.update()
          }
          if let shop = tabs.page as? ShopPage {
            shop.selectColors(true)
            capture(tabs, "\(language)-colors")
          }
          if let page = tabs.page as? MapPage {
            page.preview(6)
            precondition(!page.travelButton.isEnabled)
            capture(tabs, "\(language)-locked")
            page.preview(Journey.regions.count - 1)
            precondition(!page.travelButton.isEnabled && !travel(to: 12))
            capture(tabs, "\(language)-deep")
            tabs.appearance = NSAppearance(named: .aqua)
            page.preview(2)
            capture(tabs, "\(language)-light")
          }
        }
        for route in MenuPage.allCases {
          tabs.select(0)
          switch route {
          case .about:
            tabs.open(.settings)
            tabs.open(.general)
          case .motion, .bar, .languages, .general, .sources: tabs.open(.settings)
          case .advanced: tabs.open(.motion)
          case .pod, .growth, .edit, .shop: tabs.open(.whale)
          case .harbor:
            tabs.open(.whale)
            tabs.open(.shop)
          case .guide: tabs.open(.map)
          case .activity: tabs.open(.tokens)
          case .diagnostics: tabs.open(.system)
          case .techniques, .moreGames: tabs.open(.play)
          case .milestones, .journal: tabs.open(.growth)
          default: break
          }
          tabs.open(route)
          for mode in ["dark", "light"] {
            tabs.appearance = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua)
            tabs.update()
            capture(tabs, "\(language)-\(mode)-\(route)")
            if route == .sources, let sheet = tabs.page as? MenuSheet, let claude = usage["Claude Code"] {
              let saved = claude.allowance
              claude.allowance = nil
              tabs.update()
              precondition(sheet.controls["Claude Code"]!.detail.contains(tr("Awaiting limits", "한도 대기")))
              precondition(sheet.controls["Codex"]!.detail.contains("68%"))
              capture(tabs, "\(language)-\(mode)-claude-waiting")
              claude.allowance = saved
              tabs.update()
              precondition(sheet.controls["Claude Code"]!.detail.contains("42%"))
            }
            if route == .home {
              let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
              let bar = barLabel(font: font)
              let preview = TestBackdrop(
                frame: .init(x: 0, y: 0, width: bar.length + 10, height: 28))
              preview.appearance = tabs.appearance
              let button = NSButton(frame: preview.bounds.insetBy(dx: 7, dy: 0))
              button.isBordered = false
              button.title = bar.stack == nil ? bar.title : ""
              button.font = font
              button.image = bar.stack?.frame(marks[0]) ?? marks.first
              button.imagePosition = bar.stack == nil ? .imageLeft : .imageOnly
              preview.addSubview(button)
              capture(preview, "\(language)-\(mode)-bar-preview")
              let maximum = QuotaStack(
                rows: [("Claude", "100%"), ("Codex", "100%")],
                readings: [("RAM", "100%"), ("CPU", "100%")])
              precondition(maximum.width + 10 == bar.length)
              button.image = maximum.frame(marks[0])
              capture(preview, "\(language)-\(mode)-bar-maximum")
              let active = QuotaStack(rows: [("Claude", "42%"), ("Codex", "8%")],
                                      readings: [("RAM", "68%"), ("CPU", "17%")], signals: [2, 3])
              precondition(active.width == maximum.width)
              button.image = active.frame(marks[0])
              capture(preview, "\(language)-\(mode)-bar-activity")
              var busy = maximum
              busy.signals = [4, 5]
              busy.badge = 7
              button.image = busy.frame(marks[0])
              capture(preview, "\(language)-\(mode)-bar-signals")
              let hover = GlanceView()
              hover.appearance = tabs.appearance
              hover.content = GlanceContent(rows: [
                .init(name: "Claude", signal: 2, left: 42,
                      timing: tr("5h · Resets in 1h 24m", "5시간 · 1시간 24분 후 초기화"),
                      forecast: tr("7d 66%", "7일 66%")),
                .init(name: "Codex", signal: 3, left: 8,
                      timing: tr("5h · Resets in 2h 10m", "5시간 · 2시간 10분 후 초기화"),
                      forecast: tr("Runs out in ~18m", "약 18분 후 소진 예상"))
              ], notes: [tr("Today 246K   ·   Yesterday 310K tokens", "오늘 246K   ·   어제 310K 토큰"),
                         tr("Lv. 37   ·   26 days together", "Lv. 37   ·   함께한 지 26일"),
                         "CPU  17%    ·    ↓ 1.2 MB/s    ↑ 48 KB/s"])
              capture(hover, "\(language)-\(mode)-glance")
              let view = TestBackdrop(frame: .init(x: 0, y: 0, width: 344, height: hover.frame.height + 48))
              view.appearance = tabs.appearance
              let icon = NSImageView(image: active.frame(marks[0]))
              icon.contentTintColor = .labelColor
              icon.frame = NSRect(x: floor((344 - active.width) / 2), y: view.bounds.height - 25,
                                  width: active.width, height: 20)
              view.addSubview(icon)
              hover.setFrameOrigin(.init(x: 14, y: 13))
              view.addSubview(hover)
              capture(view, "\(language)-\(mode)-menu-hover")
              hover.removeFromSuperview()
              hover.content = glanceContent()
              capture(hover, "\(language)-\(mode)-glance-data")
              if language == "ko" {
                let names = ["Claude", "ChatGPT", "Gemini", "DeepSeek", "Grok", "Qwen"]
                let all = names + AIIcon.files.keys.sorted().filter { !names.contains($0) }
                for i in stride(from: 0, to: all.count, by: 2) {
                  let rows = all[i..<min(i + 2, all.count)].map { name in
                    precondition(AIIcon.image(name) != nil, "Missing icon: " + name)
                    return (name, "86%")
                  }
                  button.image = QuotaStack(rows: rows, readings: [("RAM", "68%"), ("CPU", "23%")]).frame(marks[0])
                  capture(preview, "icons-\(mode)-\(i)")
                }
              }
            }
            if route == .tokens {
              tabs.showLimits = true
              tabs.update()
              capture(tabs, "\(language)-\(mode)-limits")
              if language == "ko" && mode == "dark" {
                let saved = sources
                prefs.set(Array(saved.union(["Other"])), forKey: "sources")
                let other = AIUsage(home: testHome, environment: [:])
                usage["Other"] = other
                for name in AIIcon.additional {
                  other.reports[name] = Allowance(
                    ["primary": ["used_percent": 12, "window_minutes": 300, "resets_at": reset]], date: Date())
                }
                let savedPins = pins
                pins = ["DeepSeek", "Qwen"]
                precondition(quotas.prefix(2).map { $0.0 } == pins)
                tabs.update()
                let sheet = tabs.page as! MenuSheet
                precondition(sheet.quotaRows.count == 5 + AIIcon.additional.count)
                capture(tabs, "brand-limits")
                tabs.limitPage = 3
                tabs.update()
                precondition(sheet.controls["nextLimit"]?.isEnabled == false)
                capture(tabs, "brand-limits-last")
                tabs.limitPage = 0
                pins = savedPins
                usage["Other"] = nil
                prefs.set(Array(saved), forKey: "sources")
              }
              tabs.showLimits = false
              tabs.update()
            }
            if route == .moreGames, let sheet = tabs.page as? MenuSheet {
              for game: Int32 in [1, 2] {
                sheet.startReef(game)
                tabs.update()
                capture(tabs, "\(language)-\(mode)-game-\(game)")
              }
              sheet.reefGame = ReefRound()
            }
            if route == .harbor, let sheet = tabs.page as? MenuSheet {
              sheet.chooseShelf(0)
              capture(tabs, "\(language)-\(mode)-market-deals")
              for id: Int32 in [0, 2, 6, 10, 13, 21, 24, 25, 27, 28, 31] {
                sheet.chooseShelf(id / 4 + 1)
                sheet.marketID = id
                tabs.update()
                capture(tabs, "\(language)-\(mode)-market-\(id)")
              }
              sheet.marketID = nil
            }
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
      // Thirty days at the token XP cap reaches level 100.
      for _ in 0..<30 {
        day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        journey.tokens("Codex", 3_000_000, 0)
      }
      precondition(journey.furthestRegion == 12 && habitat == 12)
      precondition(journey.equippedCompanions == [3, 1])
      verifyGuideSwimmers()
      var icons = Set<Data>()
      let play = PlayPage(self)
      let xpBeforeSightings = journey.whale.xp
      precondition(journey.sightingCount == 0)
      journey.setAllCompanions(false)
      inputIdle = true
      habitatEnabled = true
      for region in Journey.regions.indices {
        map.preview(region)
        map.travelButton.performClick(nil)
        precondition(habitat == region && Journey(prefs: prefs).activeRegion == region)
        let start = encounterStart(party.seed, Int32(region))
        party.idle = start + 4
        let count = Int(W * H)
        showHabitatLife = false
        pixels.update(repeating: 0, count: count)
        drawVisitors(pixels, time: 0, front: 0)
        precondition(journey.sighting(in: region) == nil)
        showHabitatLife = true
        drawVisitors(pixels, time: 0, front: 1)
        precondition(journey.sighting(in: region) == nil)
        drawVisitors(pixels, time: 0, front: 0)
        precondition(journey.sighting(in: region) != nil && journey.sightingCount == region + 1)
        precondition(Journey(prefs: prefs).sighting(in: region) == journey.sighting(in: region))
        precondition(journey.whale.xp == xpBeforeSightings)
        icons.insert(habitatBaitIcon(region).tiffRepresentation!)
        play.update()
        precondition(play.drop.title.contains(habitatFoodName(region).lowercased()))
        capture(play, "water-\(region)")
      }
      precondition(icons.count == Journey.regions.count && windows.isEmpty)
      growing = false
      precondition(!travel(to: 0) && journey.activeRegion == 12)
      print(
        "Map preview, travel, persistence, thirteen foods, both languages and draft preservation passed."
      )
    }
  }
#endif
