#if DRIFT_TEST
  import AppKit
  import Sparkle

  extension SwiftWhale {
    private func testXPFeedback() {
      var stream = XPFeedback()
      stream.record(before: 78, after: 78, source: "Codex", tokens: 7, bonus: false, time: 0)
      precondition(stream.visible(at: 0.1) == nil)
      stream.record(before: 78, after: 79, source: "Codex", tokens: 410, bonus: false, time: 1)
      stream.record(
        before: 79, after: 81, source: "Claude Code", tokens: 790, bonus: false, time: 1.1)
      let regular = stream.visible(at: 1.2)!
      precondition(!regular.leveledUp && regular.size.height == 9)
      precondition(regular.amount == 3 && regular.tokens == 1200 && regular.source == "AI tools")
      precondition(regular.progress(at: 1).current == 21 && regular.progress(at: 2.2).current == 24)
      precondition(regular.opacity(at: 1) == 0 && regular.opacity(at: 1.3) == 1)
      precondition(regular.image(at: 2.3) === regular.image(at: 2.5))
      stream.record(before: 81, after: 93, source: "Catch", tokens: 0, bonus: true, time: 3)
      let bonus = stream.visible(at: 3.2)!
      precondition(bonus.bonus && bonus.amount == 12 && bonus.progress(at: 3).level == 3)
      precondition(bonus.leveledUp && bonus.size.height > regular.size.height)
      let result = bonus.progress(at: 4.2)
      precondition(result.level == 4 && result.current == 0 && result.goal == 41)
      for x in [0, 420, 900] {
        for y in [0, 300, 595] {
          let body = CGRect(x: x - 56, y: y - 30, width: 112, height: 60)
          let safe = CGRect(x: 0, y: 0, width: 900, height: 600)
          let badge = bonus.frame(near: body, safe: safe, at: 4.2)
          precondition(safe.contains(badge) && !badge.intersects(body))
        }
      }
      let left = CGRect(x: -1000, y: -200, width: 1000, height: 800)
      let right = CGRect(x: 0, y: 0, width: 900, height: 600)
      for x in -115...115 {
        let body = CGRect(x: x - 56, y: 270, width: 112, height: 60)
        let screen = x < 0 ? left : right
        let badge = bonus.frame(near: body, safe: screen, at: 4.2) { edge in
          left.contains(edge) || right.contains(edge)
        }
        precondition(badge.midX == body.midX)
      }
      let low = CGRect(x: -58, y: -190, width: 112, height: 60)
      let pinned = bonus.frame(near: low, safe: left, at: 4.2) { right.contains($0) }
      precondition(pinned.maxX == left.maxX)
      stream.record(before: 93, after: 101, source: "Codex", tokens: 4200, bonus: false, time: 4)
      stream.record(before: 101, after: 104, source: "Codex", tokens: 1700, bonus: false, time: 5)
      precondition(stream.visible(at: 5.5) === bonus && stream.visible(at: 6.2)?.amount == 11)
      precondition(stream.visible(at: 10) == nil && bonus.image(at: 10) == nil)
      let maxXP = WhaleProfile.threshold(100)
      let max = XPNotice(
        beforeXP: maxXP - 1, afterXP: maxXP + 11, bonus: true, source: "Catch", tokens: 0, start: 0)
      precondition(max.progress(at: 2).fraction == 1 && max.progress(at: 2).level == 100)
      precondition(max.image(at: 2) != nil)
      print("XP feedback passed for bursts, level changes, screen edges and queued gains.")
    }

    func exerciseFeeding() {
      testXPFeedback()
      // Use the isolated test suite. No user preferences or private sessions.
      let suite = testDomain + ".feeds"
      let isolated = UserDefaults(suiteName: suite)!
      defer { isolated.removePersistentDomain(forName: suite) }
      journey = Journey(prefs: isolated)
      var sampleDate = Date().addingTimeInterval(-58)
      pulse = UsagePulse(clock: { sampleDate })
      prefs.set(["Claude Code", "Codex", "Gemini CLI", "Other", "Cursor"], forKey: "sources")
      prefs.set(1, forKey: "dropSetting")
      prefs.set(false, forKey: "direct")
      prefs.set(0, forKey: "lane")
      prefs.set(false, forKey: "react")
      enableGrowth(true)
      let model = Bait()
      model.count(999, total: 999, source: "Codex", threshold: 1000, time: 1)
      model.count(0, total: 999, source: "Codex", threshold: 1000, time: 2)
      precondition(model.pending == nil)
      model.count(1, total: 1000, source: "Codex", threshold: 1000, time: 3)
      precondition(model.pending?.source == "Codex")
      model.count(1_000_000, total: 1_001_000, source: "Other", threshold: 1000, time: 4)
      precondition(model.pending?.source == "Other")
      resultUntil = 0
      finished = 0
      deadline = Date().timeIntervalSince1970 + 300
      receiveUsage("Claude Code", 999, 1000)
      let firstAward = rewards.visible(at: now())!
      precondition(firstAward.amount == 65 && firstAward.source == "Claude Code")
      receiveUsage("Codex", 0, 10000)
      precondition(rewards.visible(at: now()) === firstAward)
      precondition(bait.pending == nil && journey.newToday == 999)
      receiveUsage("OpenCode", 1, 0)
      precondition(rewards.visible(at: now()) === firstAward && journey.tokensUntilXP == 24)
      if feedingEnabled { precondition(bait.pending?.source == "OpenCode" && game != 5) }
      for (i, count) in [320, 850, 420, 1160, 2000].enumerated() {
        sampleDate.addTimeInterval(6)
        receiveUsage("Codex", count, i == 0 ? 640 : 0)
      }
      for count in [460, 1400, 1720, 900, 1130, 350, 1640] {
        sampleDate.addTimeInterval(3)
        receiveUsage("Claude Code", count, 0)
      }
      sampleDate.addTimeInterval(4)
      receiveUsage("Gemini CLI", 875, 190)
      sampleDate = Date()
      prefs.set(0, forKey: "tokenDisplay")
      receiveUsage("Copilot", 264, 50)
      deadline = 0
      precondition(journey.newToday == 14489 && journey.today["OpenCode"] == 1)
      journey.setSpecies(4)
      journey.rename("Fin")
      applyProfile()
      updateBar()
      precondition(
        status.button!.title.contains("Lv.") && status.button!.title.contains("Copilot +264"))
      tokenDisplay = 4
      let reset = Int(Date().timeIntervalSince1970) + 1800
      usage["Codex"]?.allowance = Allowance(
        ["primary": ["used_percent": 12, "window_minutes": 300, "resets_at": reset]], date: Date())
      usage["Claude Code"]?.allowance = Allowance(
        ["five_hour": ["used_percentage": 99, "resets_at": reset]], date: Date(), claude: true)
      updateBar()
      let button = status.button!
      precondition(
        button.imagePosition == .imageOnly && stackedMarks.count == 12 && status.length < 155)
      let cachedFrame = mark(at: 0)
      updateBar()
      precondition(cachedFrame === mark(at: 0) && mark(at: 11).isTemplate)
      buildMarks()
      precondition(cachedFrame !== mark(at: 0) && button.imagePosition == .imageOnly)
      deadline = Date().timeIntervalSince1970 + 90
      updateBar()
      precondition(
        button.imagePosition == .imageLeft && stackedMarks.isEmpty && button.title.contains(":"))
      deadline = 0
      updateBar()
      precondition(stackedMarks.count == 12)
      usage["Claude Code"]?.allowance = nil
      updateBar()
      precondition(stackKey.contains("Codex 88%") && button.imagePosition == .imageOnly)
      usage["Codex"]?.allowance = nil
      tokenDisplay = 0
      updateBar()
      let windowsBefore = windows.count
      let header = DriftTabs(self)
      func grab(_ id: Int, _ name: String, _ dark: Bool, colors: Bool = false) {
        header.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        header.select(id)
        if colors { (header.page as! ShopPage).selectColors(true) }
        header.layoutSubtreeIfNeeded()
        let rep = header.bitmapImageRepForCachingDisplay(in: header.bounds)!
        header.cacheDisplay(in: header.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "test-" + name + ".png"))
      }
      for (i, n) in [(0, "overview"), (1, "level"), (3, "tokens"), (4, "play")] {
        grab(i, n, true)
        grab(i, n + "-light", false)
      }
      // A whole day of work can arrive in a burst. Never queue a line of fish.
      bait.nextDrop = now() + 40
      checkFood(now())
      precondition(game == 0)
      bait.nextDrop = 0
      bait.pending = nil
      var highestStep = 0.0
      func frameAt(_ i: Int) {
        let old = positionNow
        playStart = now() - Double(i) / 30
        last = now() - 1.0 / 30
        start = now() - 3 - Double(i) / 30
        if bait.biteTime > 0 { bait.biteTime -= 1.0 / 30 }
        bait.spawnTime -= 1.0 / 30
        // Test the idle desktop independently of input on the test host.
        keyAt = now()
        lastInput = keyAt - 4
        inputIdle = true
        lastPointer = nil
        frame(nil)
        let delta = hypot(positionNow.x - old.x, positionNow.y - old.y)
        highestStep = max(highestStep, delta)
        precondition(
          delta < 38 && swimming && panel?.isVisible == true,
          "Unexpected step \(delta), kind \(kind), frame \(i)")
      }
      let option = barMenu().items.first { $0.tag == 41 }!
      precondition(option.state == .on)
      barChoice(option)
      precondition(!showGains)
      first = true
      timer?.invalidate()
      begin()
      let baseXP = journey.dailyXP
      startDrop(source: nil)
      for i in 0...425 {
        frameAt(i)
        if game == 0 { break }
      }
      precondition(journey.dailyXP == baseXP + 15 && journey.catchesToday == 0 && bait.biteTime > 0)
      precondition((panel?.contentView as? Surface)?.award.contents == nil)
      barChoice(option)
      precondition(showGains)
      startDrop(source: "Codex")
      cancelPlay()
      precondition(journey.catchesToday == 0 && journey.dailyXP == baseXP + 15)
      for id in 0...5 {
        journey.setSpecies(id)
        applyProfile()
        precondition(kind == id && menu(0).items.contains(where: { $0.title == signatureName(id) }))
        for action in [4, 5] {
          first = true
          timer?.invalidate()
          clearTouch()
          begin()
          speed = 42
          let xp = journey.dailyXP
          let expected = id < 5 ? 25 : 1
          var effect = false
          if action == 5 {
            startDrop(source: "Codex")
            precondition(journey.dailyXP == xp && bait.automatic)
          } else {
            trigger(4)
          }
          for i in 0...425 {
            frameAt(i)
            if let view = panel?.contentView as? Surface {
              if action == 4 && view.signature.contents != nil { effect = true }
              if action == 5 && bait.biteTime > 0 && view.award.contents != nil { effect = true }
            }
            if action == 5 && i == 3 { precondition(bait.showing && bait.clickThrough) }
            if game == 0 { break }
          }
          precondition(game == 0 && !bait.showing)
          if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(effect, "Missing effect for species \(id), action \(action)")
          }
          if action == 5 {
            precondition(bait.biteTime > 0, "Missed drop \(id)")
            precondition(journey.catchesToday == id + 1 && journey.dailyXP == xp + expected)
            let award = rewards.visible(at: now())!
            precondition(award.bonus && award.amount == expected)
            precondition(status.button!.title.contains("+\(expected) bonus XP"))
            inputIdle = false
            frame(nil)
            precondition((panel?.contentView as? Surface)?.award.contents == nil)
            if id == 1 || id == 5 {
              grab(3, "tokens-\(id + 1)", true)
              grab(1, "level-\(id + 1)", true)
            }
          }
        }
      }
      precondition(journey.catchXPToday == 126 && Journey(prefs: isolated).catchesToday == 6)
      precondition(windowsBefore == windows.count)
      first = true
      timer?.invalidate()
      begin()
      trigger(6)
      let before = journey.dailyXP
      for i in 0...610 {
        frameAt(i)
        if game == 0 { break }
      }
      precondition(score >= 5 && journey.huntWon && !bait.showing && journey.dailyXP == before + 15)
      precondition(!journey.completeHunt(10) && Journey(prefs: isolated).huntWon)
      precondition(prefs.integer(forKey: "bestHunt") == score)
      journey.tokens("Codex", 11120, 0)
      journey.fundTest(700)
      journey.setSpecies(0)
      applyProfile()
      let balance = journey.pearls
      grab(5, "shop-new", true)
      let shop = header.page as! ShopPage
      precondition(shop.itemButtons.count == 5 && ShopItem.hats[0] == .santa)
      shop.itemButtons[0].performClick(nil)
      precondition(journey.pearls == balance && !journey.owns(.santa) && shop.applyButton.isEnabled)
      shop.applyButton.performClick(nil)
      precondition(lookState.hat == .santa && lookState.dye == nil)
      shop.selectColors(true)
      precondition(shop.itemButtons.count == 5)
      shop.itemButtons[ShopItem.colors.firstIndex(of: .midnight)!].performClick(nil)
      precondition(journey.pearls == balance - ShopItem.santa.price && lookState.dye == nil)
      shop.applyButton.performClick(nil)
      let cost = ShopItem.santa.price + ShopItem.midnight.price
      precondition(lookState.hat == .santa && lookState.dye == .midnight)
      precondition(journey.pearls == balance - cost)
      grab(5, "shop", true)
      grab(5, "shop-light", false)
      grab(5, "shop-colors", true, colors: true)
      grab(5, "shop-colors-light", false, colors: true)
      grab(0, "outfit", true)
      var choices: [SPUUserUpdateChoice] = []
      updates.showReady { choices.append($0) }
      precondition(choices == [.dismiss])
      updates.exampleOffer { choices.append($0) }
      precondition(choices.count == 1 && updates.available != nil)
      grab(0, "update", true)
      grab(0, "update-light", false)
      (header.page as! MenuSheet).controls["later"]!.performClick(nil)
      precondition(choices == [.dismiss, .dismiss] && updates.available == nil)
      updates.exampleOffer { choices.append($0) }
      let preferencePanel = Settings(self)
      settings = preferencePanel
      preferencePanel.updatePreview()
      let prefsView = preferencePanel.window.contentView!
      prefsView.layoutSubtreeIfNeeded()
      let prefsRep = prefsView.bitmapImageRepForCachingDisplay(in: prefsView.bounds)!
      prefsView.cacheDisplay(in: prefsView.bounds, to: prefsRep)
      try! prefsRep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "test-settings.png"))
      let picker = preferencePanel.colorPicker!
      let colorTag = 5 + ShopItem.colors.firstIndex(of: .midnight)!
      precondition(picker.selectedItem?.tag == colorTag && picker.numberOfItems == 6)
      picker.selectItem(withTag: 0)
      preferencePanel.change(picker)
      precondition(journey.dye == nil)
      picker.selectItem(withTag: colorTag)
      preferencePanel.change(picker)
      precondition(journey.dye == .midnight && journey.pearls == balance - cost)
      header.update()
      (header.page as! MenuSheet).controls["install"]!.performClick(nil)
      updates.perform()
      precondition(
        choices == [.dismiss, .dismiss, .install] && updates.busy
          && !preferencePanel.check.isEnabled)
      updates.showReady { choices.append($0) }
      precondition(choices.last == .install && choices.count == 4)
      updates.dismissUpdateInstallation()
      precondition(!updates.busy && updates.available == nil && preferencePanel.check.isEnabled)
      settings = nil
      print("Update offer, Later, one-click install, duplicate click and relaunch guard passed.")
      let snackXP = journey.whale.xp
      shop.snackButton.performClick(nil)
      precondition(journey.whale.xp == snackXP + ShopItem.snackXP)
      let reload = Journey(prefs: isolated)
      grab(1, "snack", true)
      precondition(reload.snackXPToday == 80)
      precondition(
        reload.pearls == balance - cost - ShopItem.snack.price && reload.hat == .santa
          && reload.dye == .midnight)
      precondition(shopUse(.santa) && lookState.hat == nil && journey.pearls == reload.pearls)
      // Shop colors must remain selectable even if the first few have never been purchased.
      journey.tokens("Codex", 100_000, 0)
      for item in ShopItem.colors where !journey.owns(item) { precondition(shopUse(item)) }
      preferencePanel.updatePreview()
      let remaining = journey.pearls
      precondition(picker.numberOfItems == 10)
      for (index, item) in ShopItem.colors.enumerated() {
        picker.selectItem(withTag: 5 + index)
        preferencePanel.change(picker)
        precondition(journey.dye == item && journey.pearls == remaining)
      }
      print("Shop purchases, XP and saved outfits passed")
      startDrop(source: "Codex")
      frameAt(1)
      precondition(bait.showing)
      enableGrowth(false)
      precondition(!shopUse(.snack) && lookState.dye == nil)
      precondition(!bait.showing && !bait.isChasing && usage.isEmpty && game == 0)
      print(
        "All species fed, drops and hunt tested. Peak step", highestStep, "points. Best hunt",
        prefs.integer(forKey: "bestHunt"))
    }
  }
#endif
