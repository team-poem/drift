#if DRIFT_TEST
  import AppKit
  import Sparkle

  extension SwiftWhale {
    func testMenuActions() {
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
          precondition(tabs.frame.size == CGSize(width: 344, height: 332))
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
      click("whale")
      check(.whale)
      click("startGrowth")
      precondition(app.growing && app.sources.isEmpty)
      check(.whale)
      click("back")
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
      let before = app.journey.pearls
      shop.itemButtons[0].performClick(nil)
      precondition(app.journey.pearls == before && !app.journey.owns(.santa))
      shop.applyButton.performClick(nil)
      precondition(
        app.journey.pearls == before - ShopItem.santa.price && app.journey.equipped(.santa))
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
      app.updates.exampleOffer { choices.append($0) }
      tabs.update()
      click("later")
      app.updates.exampleOffer { choices.append($0) }
      tabs.update()
      click("install")
      precondition(choices == [.dismiss, .install])
      precondition(!popover.isShown && app.windows.isEmpty)
      popover.contentViewController = nil
      app.popover = nil
      print(
        "Compact menu actions, language, shop preview, back navigation, focus, update offers and control bounds passed."
      )
    }
  }
#endif
