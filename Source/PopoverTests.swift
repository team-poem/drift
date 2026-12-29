#if DRIFT_TEST
  import AppKit

  extension SwiftWhale {
    // A detached view can have the right size while the actual popover is still
    // showing the previous page's viewport. Check both after AppKit lays it out.
    func verifyPopoverLayout() {
      defer { prefs.removePersistentDomain(forName: testDomain) }
      for name in ["Atlantic Whale Family", String(repeating: "W", count: 24),
                   String(repeating: "고래", count: 12), String(repeating: "🐋", count: 24)] {
        for (width, height, size) in [(170, 35, 20), (164, 30, 21), (170, 35, 16), (188, 37, 24)] {
          let box = CGSize(width: width, height: height)
          let (lines, font) = swimmerNameLayout(name, in: box, size: CGFloat(size))
          let sizes = lines.map { $0.size(withAttributes: [.font: font]) }
          precondition(lines.joined() == name && lines.count <= 2)
          precondition(sizes.allSatisfy { ceil($0.width) <= box.width })
          precondition(sizes.reduce(0) { $0 + ceil($1.height) } <= box.height)
        }
      }
      growing = true
      journey.begin()
      journey.tokens("Codex", 2_469_120_000, 0)
      prefs.set(AIUsage.providers, forKey: "sources")
      let reset = Int(Date().timeIntervalSince1970) + 3600
      for source in AIUsage.providers {
        let agent = AIUsage(home: testHome, environment: [:])
        agent.allowance = Allowance(
          ["primary": ["used_percent": 0, "window_minutes": 300, "resets_at": reset]],
          date: Date())
        usage[source] = agent
      }
      pins = ["OpenCode", "Copilot"]
      let anchor = NSPanel(
        contentRect: NSRect(x: 200, y: 190, width: 360, height: 600),
        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
      anchor.alphaValue = 0
      anchor.ignoresMouseEvents = true
      anchor.orderFrontRegardless()
      defer { anchor.orderOut(nil) }
      for korean in [true, false] {
        DriftLanguage.setKorean(korean, prefs: prefs)
        journey.rename(tr("AtlanticWhaleFamily", "푸른바다를헤엄치는아기고래"))
        let tabs = DriftTabs(self)
        tabs.appearance = NSAppearance(named: korean ? .darkAqua : .aqua)
        let p = NSPopover()
        let vc = NSViewController()
        vc.view = tabs
        p.contentViewController = vc
        p.contentSize = tabs.frame.size
        p.animates = false
        p.behavior = .transient
        popover = p
        p.show(
          relativeTo: NSRect(x: 120, y: 560, width: 65, height: 20), of: anchor.contentView!,
          preferredEdge: .minY)
        tabs.window?.alphaValue = 0
        tabs.window?.ignoresMouseEvents = true
        defer { p.close(); popover = nil }
        func check(_ name: String) {
          tabs.update()
          RunLoop.current.run(until: Date().addingTimeInterval(0.12))
          let box = tabs.page!.frame
          let size = CGSize(width: box.width, height: box.maxY)
          precondition(p.isShown && p.contentSize == size && tabs.frame.size == size, name)
          precondition(tabs.visibleRect.contains(CGRect(origin: .zero, size: size)), name)
          if CommandLine.arguments.contains("--snapshots") {
            let rep = tabs.bitmapImageRepForCachingDisplay(in: tabs.bounds)!
            tabs.cacheDisplay(in: tabs.bounds, to: rep)
            let file = "test-live-" + (korean ? "ko-" : "en-") + name + ".png"
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
          }
          for sheet in tabs.subviews.compactMap({ $0 as? MenuSheet }) {
            if let balance = sheet.controls["pearls"] {
              precondition(sheet.measure(balance.title, 12) <= balance.frame.width - 13)
            }
          }
        }
        for route in [
          MenuPage.home, .shop, .harbor, .home, .whale, .shop, .home, .tokens, .activity,
          .tokens, .pod, .home, .play, .techniques, .home, .whale, .growth, .journal, .growth,
          .milestones, .home, .map, .guide, .home, .system, .diagnostics, .home,
          .settings, .motion, .advanced, .home, .play, .moreGames, .home,
        ] {
          tabs.showLimits = route == .tokens
          tabs.open(route)
          check(String(describing: route))
          if route == .tokens {
            tabs.showLimits = false
            check("counts")
          }
        }
        updates.exampleOffer { _ in }
        check("update")
        updates.later()
        check("later")
      }
      print("Live popover transitions, growing and shrinking pages, and pearl balances passed.")
    }
  }
#endif
