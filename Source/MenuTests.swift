#if DRIFT_TEST
  import AppKit
  import Sparkle

  extension SwiftWhale {
    // Run the menu bar formatter and actual profile controls without creating a status item.
    private func testProfileNavigation() {
      let app = SwiftWhale()
      let old = DriftLanguage.korean
      defer {
        DriftLanguage.setKorean(old, prefs: app.prefs)
        app.prefs.removePersistentDomain(forName: app.testDomain)
      }
      app.kind = 4
      app.history = [(now(), 0.21)]
      app.lastCPUValid = true
      let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
      precondition(app.barLabel(font: font).stack?.readings.map { $0.0 } == ["RAM", "CPU"])
      let tabs = DriftTabs(app)
      for growing in [false, true] {
        app.growing = growing
        if growing {
          app.journey.begin()
          app.journey.tokens("Codex", 507_000, 0)
          app.usage["Codex"] = AIUsage(home: app.testHome, environment: [:])
        }
        for korean in [false, true] {
          DriftLanguage.setKorean(korean, prefs: app.prefs)
          if growing {
            app.journey.rename(tr("WhalesOverTheWideOceans", "산호초에서 수영하는 신나는 고래 한 마리"))
            let bar = app.barLabel(font: font)
            precondition(bar.title.hasSuffix("CPU 21%") && !bar.title.contains("Lv."))
            let reset = Int(Date().addingTimeInterval(1200).timeIntervalSince1970)
            app.usage["Codex"]?.allowance = Allowance(
              ["primary": ["used_percent": 32, "window_minutes": 300, "resets_at": reset]],
              date: Date())
            let remaining = app.barLabel(font: font)
            precondition(
              remaining.title.contains("Codex 68%") && remaining.title.contains("CPU")
                && remaining.hint.contains("CPU"), remaining.title)
            precondition(
              remaining.stack?.rows.count == 1 && !remaining.title.contains("남음")
                && !remaining.title.contains("left"))
            app.prefs.set(true, forKey: "sharedChatGPT")
            let shared = app.barLabel(font: font)
            precondition(shared.stack?.rows.count == 1 && shared.title.contains("ChatGPT 68%"))
            app.prefs.removeObject(forKey: "sharedChatGPT")
            app.usage["Claude Code"] = AIUsage(home: app.testHome, environment: [:])
            app.usage["Claude Code"]?.allowance = Allowance(
              ["five_hour": ["used_percentage": 0, "resets_at": reset]], date: Date(), claude: true)
            let pair = app.barLabel(font: font)
            precondition(
              pair.stack?.rows.count == 2 && pair.length <= 135
                && pair.stack?.rows.contains(where: { $0.1 == "100%" }) == true
                && pair.length == remaining.length, "\(pair.title) \(pair.length)")
            app.levelVisible = false
            let compact = app.barLabel(font: font)
            precondition(compact.length == pair.length && !compact.hint.contains("Lv."))
            app.levelVisible = true
            app.usage["Cursor"] = AIUsage(home: app.testHome, environment: [:])
            app.usage["Cursor"]?.allowance = Allowance(
              ["primary": ["used_percent": 99, "window_minutes": 300, "resets_at": reset]],
              date: Date())
            var tick = Date().addingTimeInterval(1)
            app.pulse = UsagePulse(clock: { tick })
            app.pulse.record("Claude Code", 1, 0)
            tick.addTimeInterval(1)
            app.pulse.record("Codex", 1, 0)
            let trio = app.barLabel(font: font)
            precondition(
              trio.stack?.rows.map { $0.0 } == ["Codex", "Claude"] && trio.length == pair.length
                && !trio.title.contains("Cursor") && trio.hint.contains("Cursor"))
            app.pins = ["Claude Code", "Codex", "Cursor"]
            precondition(
              app.pins.count == 2 && app.quotas.prefix(2).map { $0.0 } == ["Claude", "Codex"])
            app.pins = []
            app.usage["Cursor"] = nil
            app.usage["Claude Code"] = nil
            app.usage["Codex"]?.allowance = nil
            app.pulse = UsagePulse()
            app.tokenDisplay = 0
            let fields = app.barLabel(font: font).title.components(separatedBy: "   ")
            app.tokenDisplay = 4
            precondition(
              fields == [
                " Lv.\(app.journey.whale.level)", "CPU 21%", tr("507K tok", "507K 토큰"),
              ])
            precondition(bar.length < pair.length)
          }
          for mode in [NSAppearance.Name.aqua, .darkAqua, .vibrantLight, .vibrantDark] {
            tabs.appearance = NSAppearance(named: mode)
            tabs.select(0)
            let home = tabs.page as! MenuSheet
            let profile = home.controls["whale"]!
            precondition(profile.style == .profile && profile.title == tr("View profile", "프로필 보기"))
            precondition(profile.detail.contains(growing ? app.journey.whale.name : speciesName(4)))
            for point in [
              CGPoint(x: 24, y: 27), CGPoint(x: home.profileX, y: 36),
              CGPoint(x: home.profileX, y: 73),
            ] {
              precondition(home.hitTest(point) === profile)
            }
            precondition(profile.sendAction(profile.action, to: profile.target))
            precondition(tabs.current == .whale)
            let page = tabs.page as! MenuSheet
            let edit = page.controls["link"]!
            let back = page.controls["back"]!
            for b in [edit, back] {
              precondition(
                b.style == .waterLink && !b.allowsVibrancy && page.bounds.contains(b.frame))
              precondition(b.frame.width >= page.measure(b.title, 12) + 40)
            }
            precondition(edit.title == tr("Edit", "편집") && edit.symbol == "pencil")
            precondition(edit.sendAction(edit.action, to: edit.target) && tabs.current == .edit)
            tabs.back()
            tabs.back()
          }
        }
      }
      print(
        "Profile and Edit buttons passed in both languages and appearances, with and without growth."
      )
    }

    private func testGlance() {
      let app = SwiftWhale()
      let reader = AIUsage(home: app.testHome, environment: [:])
      defer {
        reader.stop()
        try? FileManager.default.removeItem(at: app.testHome)
        app.prefs.removePersistentDomain(forName: app.testDomain)
      }
      app.prefs.set(["Codex"], forKey: "sources")
      app.prefs.set(true, forKey: "monitorWhilePaused")
      app.usage["Codex"] = reader
      reader.start(enabled: ["Codex"]) { _, _, _ in preconditionFailure("Activity is not usage") }
      try! AIUsage.recordActivity(["codex", "approval"], home: app.testHome)
      let deadline = now() + 5
      while reader.activity == 0 && now() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.04))
      }
      app.sampleGlance()
      let font = NSFont.systemFont(ofSize: 12)
      let bar = app.barLabel(font: font)
      precondition(bar.stack?.badge == 3 && bar.hint.contains(activityText(3)))
      precondition(app.glanceContent().rows.first?.left == nil && app.popover == nil)
      app.showNumber = false
      let approval = app.barLabel(font: font)
      precondition(approval.stack?.badge == 3 && approval.length == 29)
      let saved = app.glance
      app.glance = GlanceState(gitEvent: 1)
      let commit = app.barLabel(font: font)
      precondition(commit.stack?.badge == 6 && commit.stack?.width == 24 && commit.length == 29)
      app.showNumber = true
      app.metric = 2
      let withBadge = app.barLabel(font: font)
      app.glance.gitEvent = 0
      let withoutBadge = app.barLabel(font: font)
      precondition(withBadge.stack?.badge == 6 && withoutBadge.stack == nil)
      precondition(!withBadge.title.isEmpty && withBadge.title == withoutBadge.title
        && withBadge.length == withoutBadge.length)
      app.metric = 0
      app.glance = saved
      let date = Date()
      let reset = date.addingTimeInterval(3600)
      func measure(_ age: Double, _ left: Int) {
        reader.allowance = Allowance(recorded: date.addingTimeInterval(-age),
          windows: [.init(minutes: 300, left: left, reset: reset)])
        app.sampleGlance()
      }
      measure(360, 60)
      measure(180, 50)
      precondition(app.glanceContent().rows[0].forecast.isEmpty)
      measure(0, 40)
      let live = app.barLabel(font: font)
      precondition(live.stack?.signals == [3] && live.stack?.badge == 0)
      precondition(live.stack?.readings.map { $0.0 } == ["RAM", "CPU"])
      precondition(app.glanceContent().rows[0].forecast.contains("12"))
      precondition(app.glanceContent().rows[0].signal == 3)
      let weeklyReset = date.addingTimeInterval(3 * 86400)
      for (age, left) in [(360.0, 60), (180.0, 50), (0.0, 40)] {
        reader.allowance = Allowance(recorded: date.addingTimeInterval(-age), windows: [
          .init(minutes: 300, left: 75, reset: reset),
          .init(minutes: 10080, left: left, reset: weeklyReset)
        ])
        app.sampleGlance()
      }
      let weekly = app.glanceContent().rows[0]
      precondition(weekly.forecast.isEmpty && weekly.secondary.first?.forecast.contains("12") == true)
      precondition(!weekly.updated.isEmpty && !weekly.stale)
      let fullCard = GlanceContent(rows: Array(repeating: weekly, count: 4), notes: ["Git", "CPU"])
      let smallCard = fullCard.fitting(height: 262)
      precondition(smallCard.rows.count == 2 && smallCard.size.height <= 262)
      precondition(smallCard.rows[0].secondary.count == 1 && smallCard.rows[0].signal == 3)
      precondition(app.barLabel(font: font).stack?.signals == [3])
      app.glance.activity.removeAll()
      let warning = app.barLabel(font: font)
      precondition(warning.stack?.signals == [11] && warning.length == live.length)
      reader.allowance = Allowance(recorded: date, windows: [
        .init(minutes: 300, left: 75, reset: date.addingTimeInterval(-1)),
        .init(minutes: 10080, left: 40, reset: weeklyReset)
      ])
      app.sampleGlance()
      precondition(app.glanceContent().rows[0].forecast.contains("12"))
      measure(610, 90)
      let stale = app.glanceContent().rows[0]
      precondition(stale.stale && stale.forecast.isEmpty && stale.secondary.isEmpty)
      measure(3601, 90)
      precondition(app.glanceContent().rows[0].left == nil)
      precondition(app.pulse.session == 0 && !app.journey.hasStarted)
      try! AIUsage.recordActivity(["codex", "working"], home: app.testHome)
      let workingDeadline = now() + 5
      while reader.activity != 2 && now() < workingDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.04))
      }
      app.sampleGlance()
      precondition(app.reaction.working == 1 && app.glance.activity["Codex"] == 2)
      app.tokenDisplay = 3
      app.sampleGlance()
      precondition(app.glance.trends.isEmpty && app.glance.activity.isEmpty && app.reaction.working == 0)
      var reaction = DriftReaction()
      driftReact(&reaction, 1, 1, 0)
      precondition(reaction.kind == 0)
      driftReact(&reaction, 1, 2, 1)
      precondition(driftGesture(&reaction, 2.4, 1).bubble > 0)
      precondition(driftGesture(&reaction, 2.5, 0).bubble == 0 && reaction.kind == 0)
      precondition(driftGesture(&reaction, 2.6, 1).bubble == 0)
      print("Menu activity with and without limits, forecasts, opt-out and idle interruptions passed.")
    }

    private func testSwimPathPreferences() {
      func check(current: Int? = nil, legacy: Int? = nil, imported: Bool = false, saved: Int?) {
        let app = SwiftWhale()
        let old = app.testDomain + ".legacy"
        defer {
          app.prefs.removePersistentDomain(forName: old)
          app.prefs.removePersistentDomain(forName: app.testDomain)
        }
        if let current { app.prefs.set(current, forKey: "lane") }
        if let legacy { app.prefs.setPersistentDomain(["lane": legacy], forName: old) }
        if imported { app.prefs.set(true, forKey: "importedLocalPreferences") }
        app.registerPreferences(migration: (old, app.testDomain))
        app.configure()
        let expected = saved ?? 3
        precondition(app.lane == expected)
        let stored = app.prefs.persistentDomain(forName: app.testDomain)?["lane"] as? Int
        precondition(stored == saved)

        let tabs = DriftTabs(app)
        let label = local(["Bottom", "Near the bottom", "Top", "Free swim"][expected])
        tabs.open(.settings)
        precondition((tabs.page as! MenuSheet).controls["motion"]?.detail == label)
        tabs.open(.motion)
        precondition((tabs.page as! MenuSheet).controls["lane"]?.detail == label)
      }
      check(saved: nil)
      check(legacy: 0, imported: true, saved: nil)
      for lane in 0...3 {
        check(legacy: lane, saved: lane)
        check(current: lane, legacy: (lane + 1) % 4, saved: lane)
      }
    }

    private func testCrossingRest() {
      let app = SwiftWhale()
      defer { app.prefs.removePersistentDomain(forName: app.testDomain) }
      app.paused = true
      app.prefs.set(600, forKey: "interval")
      app.registerPreferences()
      app.configure()
      let panel = Settings(app)
      app.settings = panel
      let views = panel.window.contentView!.subviews
      let picker = views.first { $0.identifier?.rawValue == "interval" } as! NSPopUpButton
      let note = views.compactMap { $0 as? NSTextField }.first {
        $0.stringValue == Settings.freeSwimNote
      }!
      let tabs = DriftTabs(app)
      tabs.open(.motion)
      tabs.open(.advanced)
      let row = (tabs.page as! MenuSheet).controls["interval"]!
      for lane in [3, 0, 3, 2] {
        if app.lane != lane { app.changeSetting("lane", lane) }
        tabs.update()
        let fixed = lane != 3
        precondition(
          picker.isEnabled == fixed && picker.isHidden != fixed && note.isHidden == fixed)
        precondition(
          picker.selectedItem?.tag == 600 && app.prefs.integer(forKey: "interval") == 600)
        precondition(row.isEnabled == fixed)
        precondition(row.detail == (fixed ? local("Rest for 10 minutes") : Settings.freeSwimNote))
        app.diving = 1
        precondition(app.swimRestartDelay == (fixed ? 600.15 : 12.15))
      }
    }

    func testMenuActions() {
      QuotaResult.testImports()
      testSwimPathPreferences()
      testCrossingRest()
      testProfileNavigation()
      testGlance()
      let app = SwiftWhale()
      let old = DriftLanguage.korean
      defer {
        DriftLanguage.setKorean(old, prefs: app.prefs)
        app.prefs.removePersistentDomain(forName: app.testDomain)
      }
      app.paused = true
      app.growing = true
      app.displays = [0.0, 1200].map {
        let f = CGRect(x: $0, y: 0, width: 1200, height: 900)
        return Display(frame: f, safe: f)
      }
      app.physical = app.displays
      app.lane = 0
      app.loadAlignment()
      app.applyAlignment(12, 100)
      app.saveLinks()
      let low = app.guideY
      app.changeSetting("lane", 2)
      precondition(app.guideY > low + 300 && app.displayLinks.first?.offset == 12)
      app.changeSetting("lane", 0)
      precondition(app.guideY == low)
      let menu = app.menu(0)
      precondition(menu.items.first?.action == #selector(SwiftWhale.alignDisplays))
      precondition(menu.items.contains { $0.title == local(signatureName(app.kind)) })
      precondition(
        menu.items.contains {
          $0.submenu?.items.contains(where: {
            $0.tag == 6 && $0.action == #selector(SwiftWhale.playItem(_:))
          }) == true
        })

      app.journey.begin()
      app.journey.tokens("Codex", 60_000, 500)
      let tabs = DriftTabs(app)
      let vc = NSViewController()
      let popover = NSPopover()
      vc.view = tabs
      popover.contentViewController = vc
      app.popover = popover
      func click(_ id: String) {
        let sheet = tabs.page as! MenuSheet
        guard let button = sheet.controls[id], button.isEnabled else { preconditionFailure(id) }
        precondition(button.sendAction(button.action, to: button.target))
      }
      func check(_ target: MenuPage) {
        precondition(tabs.current == target)
        let page = tabs.page!
        if let sheet = page as? MenuSheet {
          let height = target == .harbor ? 410.0 : target == .guide ? 384 : 332
          precondition(tabs.frame.size == CGSize(width: 344, height: height))
          let controls = Array(sheet.controls.values)
          for (i, b) in controls.enumerated() {
            precondition(sheet.bounds.contains(b.frame))
            for other in controls.prefix(i) {
              precondition(
                !b.frame.intersects(other.frame), "\(target) · \(b.title) overlaps \(other.title)")
            }
          }
        }
      }
      check(.home)
      app.growing = false
      tabs.update()
      click("settings")
      click("sources")
      check(.sources)
      precondition(!app.monitoringAI)
      click("monitorAI")
      check(.sources)
      click("Codex")
      precondition(!app.growing && app.usage["Codex"] != nil)
      click("Codex")
      click("monitorAI")
      precondition(!app.monitoringAI && app.sources.isEmpty)
      click("back")
      click("back")
      click("whale")
      check(.whale)
      click("startGrowth")
      precondition(app.growing && app.sources.isEmpty)
      check(.whale)
      click("back")
      click("shop")
      check(.shop)
      tabs.back()
      check(.home)
      for key in ["metric0", "metric1", "metric2"] {
        click(key)
        check(.system)
        click("link")
        check(.diagnostics)
        tabs.back()
        click("back")
      }
      click("settings")
      check(.settings)
      let align = (tabs.page as! MenuSheet).controls["align"]!
      precondition(align.frame.minY < 62 && align.isEnabled)
      for (id, route) in [
        ("motion", MenuPage.motion), ("bar", .bar), ("sources", .sources), ("general", .general),
      ] {
        click(id)
        check(route)
        if route == .motion {
          click("guide")
          check(.guide)
          precondition((tabs.page as! MenuSheet).controls["fish"]?.isEnabled == true)
          click("back")
          click("advanced")
          check(.advanced)
          let drops = app.prefs.integer(forKey: "dropSetting")
          let active = app.prefs.bool(forKey: "ambientPlay")
          click("ambient")
          precondition(app.prefs.bool(forKey: "ambientPlay") != active)
          precondition(app.prefs.integer(forKey: "dropSetting") == drops)
          click("ambient")
          click("back")
          check(.motion)
        }
        if route == .general {
          let version = (tabs.page as! MenuSheet).controls["version"]!
          precondition(
            version.title == MenuPage.about.title && version.detail == app.updates.version)
          click("version")
          check(.about)
          let about = tabs.page as! MenuSheet
          precondition(tabs.previous == .general && about.whale.isValid)
          click("github")
          precondition(about.lastAboutURL?.absoluteString == "https://github.com/team-poem/drift")
          click("license")
          let bundled = Bundle.main.url(forResource: "Drift-LICENSE", withExtension: "txt")
          precondition(
            about.lastAboutURL == bundled
              ?? URL(string: "https://github.com/team-poem/drift/blob/main/LICENSE"))
          click("back")
          check(.general)
        }
        if route == .bar {
          let controls = (tabs.page as! MenuSheet).controls
          precondition(
            controls["metric"] != nil && controls["usage"] != nil && controls["drops"] != nil)
          let before = app.levelVisible
          click("level")
          precondition(before != app.levelVisible)
          click("level")
        }
        click("back")
      }
      click("languages")
      check(.languages)
      click("language0")
      precondition(DriftLanguage.korean)
      check(.languages)
      click("language1")
      precondition(!DriftLanguage.korean && app.settings == nil)
      click("back")
      click("back")
      click("tokens")
      check(.tokens)
      click("period2")
      precondition(tabs.period == 2)
      click("sources")
      check(.sources)
      for key in ["OpenCode", "Copilot", "Cursor"] {
        click(key)
        check(.sources)
        precondition(app.sources.contains(key) && app.usage[key] != nil)
        click(key)
        precondition(!app.sources.contains(key) && app.usage[key] == nil)
      }
      click("back")
      check(.tokens)
      click("link")
      check(.activity)
      tabs.back()
      click("back")
      click("whale")
      check(.whale)
      click("link")
      check(.edit)
      let field = (tabs.page as! MenuSheet).nameField!
      field.stringValue = "Maru"
      tabs.update()
      precondition(field.stringValue == "Maru")
      click("done")
      check(.whale)
      precondition(app.journey.whale.name == "Maru")
      click("shop")
      check(.shop)
      let shop = tabs.page as! ShopPage
      app.journey.fundTest(1000)
      let before = app.journey.pearls
      shop.itemButtons[0].performClick(nil)
      precondition(app.journey.pearls == before && !app.journey.owns(.santa))
      shop.applyButton.performClick(nil)
      precondition(
        app.journey.pearls == before - ShopItem.santa.price && app.journey.equipped(.santa))
      let header = tabs.subviews.compactMap { $0 as? MenuSheet }.first!
      header.controls["cat1"]!.performClick(nil)
      check(.harbor)
      click("cat1")
      let store = tabs.page as! MenuSheet
      let balance = app.journey.pearls
      for i in 0..<4 {
        let item = store.controls["item\(i)"]!
        item.onHover?(true)
        precondition(store.hoveredProduct == Int32(i) && store.controls["order"] == nil)
        item.onHover?(false)
      }
      precondition(balance == app.journey.pearls && app.journey.equipped(.santa))
      click("item0")
      click("order")
      precondition(app.journey.hat == nil && app.journey.owns(.santa))
      click("shine")
      precondition(seaPolished(app.journey.harbor, 0) != 0)
      click("cat8")
      click("item0")
      click("order")
      click("shine")
      precondition(app.journey.harbor[Int(SeaDiveGear)] == 29)
      click("cat0")
      check(.harbor)
      click("sub0")
      precondition(store.marketPage == 0 && store.marketID == nil)
      click("sub7")
      click("item1")
      precondition(store.marketID == 25)
      tabs.back()
      click("pod")
      check(.pod)
      click("friends")
      check(.map)
      tabs.open(.guide)
      check(.guide)
      tabs.select(0)
      click("whale")
      click("growth")
      check(.growth)
      click("play")
      check(.play)
      click("moreGames")
      check(.moreGames)
      click("dive")
      let gameSheet = tabs.page as! MenuSheet
      let wallet = app.journey.pearls
      for attempt in 1...2 {
        precondition(gameSheet.reefGame.lives == 4)
        for _ in 0..<12 {
          let tile = (Int32(0)..<5).first {
            reefCan(&gameSheet.reefGame, $0) != 0 && reefTile(&gameSheet.reefGame, $0) != 3
          }!
          click("tile\(tile)")
        }
        precondition(gameSheet.reefGame.won == 1 && app.journey.pearls == wallet + 6)
        if attempt == 1 { click("replay") }
      }
      click("back")
      click("pairs")
      click("tile0")
      precondition(gameSheet.reefGame.first == 0)
      click("back")
      check(.moreGames)
      click("back")
      check(.play)
      click("back")
      check(.growth)
      click("back")
      click("back")
      click("focus")
      check(.focus)
      click("minutes15")
      click("startTimer")
      precondition((899...900).contains(app.remaining))
      precondition((tabs.page as! MenuSheet).controls["minutes5"]?.isEnabled == false)
      click("back")
      click("focus")
      precondition(tabs.minutes == 15)
      click("startTimer")
      precondition(app.deadline == 0)
      click("back")
      check(.home)
      var choices = [SPUUserUpdateChoice]()
      let u = app.updates
      precondition(u.responds(to: NSSelectorFromString("updater:mayPerformUpdateCheck:error:")))
      let start = Date()
      u.simulateCheck(at: start, enabled: false)
      precondition(!u.dashboardCheckDue(at: start.addingTimeInterval(3601)))
      u.simulateCheck(at: start, enabled: true)
      precondition(!u.dashboardCheckDue(at: start.addingTimeInterval(599)))
      precondition(u.dashboardCheckDue(at: start.addingTimeInterval(600)))
      app.buildMarks()
      let plain = app.marks[0].tiffRepresentation!
      u.changed = { [weak tabs, weak app] in
        app?.buildMarks()
        tabs?.update()
      }
      func parseRelease(
        _ tag: String, extraAsset: String = "", draft: Bool = false,
        prerelease: Bool = false, state: String = "uploaded"
      ) -> String? {
        let json = """
          {"tag_name":"v\(tag)","draft":\(draft),"prerelease":\(prerelease),
           "assets":[{"name":"Drift-\(tag).zip","state":"\(state)"}\(extraAsset)]}
          """
        return PublishedRelease.manualVersion(in: Data(json.utf8))
      }
      precondition(parseRelease("0.3.10") == "0.3.10")
      precondition(
        parseRelease("0.3.10", extraAsset: #",{"name":"appcast.xml","state":"uploaded"}"#) == nil)
      precondition(parseRelease("0.3.10", draft: true) == nil)
      precondition(parseRelease("0.3.10", prerelease: true) == nil)
      precondition(parseRelease("0.3.10", state: "open") == nil)
      for tag in ["0.3.3-beta", "0.3", "0.3.+5", "0.03.4", "0.4.0/abc", "0..4"] {
        precondition(parseRelease(tag) == nil)
      }
      u.exampleManualRelease("0.0.0")
      precondition(!u.showInOverview)
      u.exampleManualRelease("0.3.10")
      let manualButton = (tabs.page as! MenuSheet).controls["install"]!
      precondition(u.available == nil && u.manualVersion == "0.3.10")
      precondition(manualButton.title.contains("GitHub"))
      precondition(app.marksShowUpdate && app.marks[0].tiffRepresentation! != plain)
      precondition(!u.dashboardCheckDue(at: start.addingTimeInterval(7200)))
      click("later")
      precondition(u.noticeVersion == nil && !u.showInOverview)
      precondition(!app.marksShowUpdate && app.marks[0].tiffRepresentation! == plain)
      precondition(!u.dashboardCheckDue(at: start.addingTimeInterval(601)))
      u.showReady { choices.append($0) }
      precondition(choices == [.dismiss])
      u.exampleOffer { choices.append($0) }
      let overview = tabs.page as! MenuSheet
      let install = overview.controls["install"]!
      precondition(install.title.contains(u.available!) && install.style == .primary)
      precondition(overview.bounds.contains(install.frame) && install.isEnabled)
      precondition(!install.frame.intersects(overview.controls["later"]!.frame))
      precondition(app.marksShowUpdate && app.marks[0].tiffRepresentation! != plain)
      precondition(!u.dashboardCheckDue(at: start.addingTimeInterval(7200)))
      precondition(popover.contentSize.height == 383)
      click("later")
      precondition(u.available == nil && overview.controls["install"] == nil)
      precondition(popover.contentSize.height == 332)
      u.exampleOffer { choices.append($0) }
      click("install")
      u.perform()
      precondition(choices == [.dismiss, .dismiss, .install])
      precondition(u.busy && overview.controls["install"]?.isEnabled == false)
      precondition(overview.controls["later"] == nil)
      u.showReady { choices.append($0) }
      precondition(choices == [.dismiss, .dismiss, .install, .install])
      u.dismissUpdateInstallation()
      precondition(!u.busy && !u.showInOverview && overview.controls["install"] == nil)
      print("Update badge, banner, Later, one-click install and relaunch guard passed.")
      precondition(!popover.isShown && app.windows.isEmpty)
      popover.contentViewController = nil
      app.popover = nil
      print(
        "Compact menu actions, language, shop preview, back navigation, focus, update offers and control bounds passed."
      )
    }
  }
#endif
