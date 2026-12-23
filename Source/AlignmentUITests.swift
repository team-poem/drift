#if DRIFT_TEST
  import AppKit

  private final class CalibrationBackdrop: NSView {
    override func draw(_ dirtyRect: NSRect) {
      NSColor.windowBackgroundColor.setFill()
      dirtyRect.fill()
    }
  }

  extension SwiftWhale {
    func testCalibrationUI() {
      let test = SwiftWhale()
      test.paused = true
      let previous = DriftLanguage.korean
      defer {
        DriftLanguage.setKorean(previous, prefs: test.prefs)
        test.prefs.removePersistentDomain(forName: test.testDomain)
      }
      // Staggered row, display below the right end, and enough additional
      // screens for the pop-up picker. No NSScreen or live overlays needed.
      let frames = [
        CGRect(x: -1440, y: -240, width: 1440, height: 900),
        CGRect(x: 0, y: 0, width: 1680, height: 960),
        CGRect(x: 1680, y: -40, width: 1440, height: 900),
        CGRect(x: 1680, y: -840, width: 1320, height: 800),
        CGRect(x: 0, y: -900, width: 1680, height: 900),
        CGRect(x: -1440, y: -1140, width: 1440, height: 900),
      ]
      func open(_ count: Int) -> Calibration {
        test.displays = frames.prefix(count).map { Display(frame: $0, safe: $0) }
        test.physical = test.displays
        test.loadAlignment()
        test.aligning = true
        let c = Calibration(test)
        test.calibration = c
        precondition(
          !c.window.isVisible && c.guides.allSatisfy { !$0.isVisible && $0.ignoresMouseEvents })
        return c
      }
      func capture(_ c: Calibration, _ name: String, _ appearance: NSAppearance.Name) {
        c.window.appearance = NSAppearance(named: appearance)
        let root = c.window.contentView!
        let backdrop = CalibrationBackdrop(frame: root.bounds)
        root.addSubview(backdrop, positioned: .below, relativeTo: nil)
        defer { backdrop.removeFromSuperview() }
        root.layoutSubtreeIfNeeded()
        let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
        root.cacheDisplay(in: root.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "test-\(name)-alignment.png"))
      }
      DriftLanguage.setKorean(true, prefs: test.prefs)
      let first = open(4)
      precondition(test.displayLinks.count == 3)
      let picker = first.window.contentView!.subviews.compactMap { $0 as? NSSegmentedControl }
        .first!
      for (index, link) in test.displayLinks.enumerated() {
        picker.selectedSegment = index
        precondition(picker.sendAction(picker.action, to: picker.target))
        precondition(test.selectedLink == index)
        first.height.doubleValue = Double(12 - index * 10)
        first.size.doubleValue = Double(98 + 3 * index)
        first.refresh()
        for time in [2.0, 6.0] {
          let p = first.sample(time)!.point
          let q = mapPoint(test.alignment, p, true)
          let delta = link.vertical ? q.x - p.x : q.y - p.y
          precondition(abs(delta - first.height.doubleValue) < 0.01)
          for (panel, point) in zip(first.guides, [p, q]) {
            let d = link.vertical ? panel.frame.midX - point.x : panel.frame.midY - point.y
            precondition(abs(d) <= 1)
            precondition((panel.frame.height > panel.frame.width) == link.vertical)
            let bars = panel.contentView!.layer!.sublayers!
            precondition(bars.count == 3)
            let mark = bars[1].frame
            precondition((mark.height > mark.width) == link.vertical)
            let line = link.vertical ? panel.frame.minX + mark.midX : panel.frame.minY + mark.midY
            precondition(abs(line - (link.vertical ? point.x : point.y)) <= 1)
          }
        }
        precondition(frames[link.a].contains(first.sample(1)!.point))
        precondition(frames[link.b].contains(first.sample(5)!.point))
        precondition(frames[link.a].contains(first.sample(7)!.point))
      }
      first.select(0)
      precondition(first.height.doubleValue == 12 && first.size.doubleValue == 98)
      capture(first, "ko", .darkAqua)
      first.preview()
      first.select(2)
      precondition(first.timer == nil && first.size.doubleValue == 104)
      first.save()
      precondition(!test.aligning && test.calibration == nil)
      DriftLanguage.setKorean(false, prefs: test.prefs)
      let second = open(4)
      precondition(test.displayLinks.map(\.offset) == [12, 2, -8])
      second.select(2)
      capture(second, "en", .aqua)
      let reset = second.window.contentView!.subviews.compactMap { $0 as? NSButton }.first {
        $0.title == "Reset pair"
      }!
      precondition(reset.sendAction(reset.action, to: reset.target))
      precondition(test.displayLinks.map(\.offset) == [12, 2, 0])
      second.cancel()
      precondition(test.displayLinks.map(\.offset) == [12, 2, -8])
      let many = open(6)
      let popup = many.window.contentView!.subviews.compactMap { $0 as? NSPopUpButton }.first!
      precondition(popup.numberOfItems == test.displayLinks.count && popup.numberOfItems > 4)
      popup.selectItem(at: popup.numberOfItems - 1)
      precondition(popup.sendAction(popup.action, to: popup.target))
      precondition(test.selectedLink == popup.numberOfItems - 1)
      many.cancel()
      let dual = open(2)
      precondition(dual.height.doubleValue == 12 && dual.size.doubleValue == 98)
      dual.cancel()
      for left in [true, false] {
        let wide = CGRect(x: left ? 1080 : 0, y: 0, width: 1920, height: 1080)
        let tall = CGRect(x: left ? 0 : 1920, y: -840, width: 1080, height: 1920)
        test.displays = (left ? [tall, wide] : [wide, tall]).map { Display(frame: $0, safe: $0) }
        test.physical = test.displays
        test.loadAlignment()
        test.aligning = true
        let c = Calibration(test)
        test.calibration = c
        let center = c.window.contentView!.subviews.compactMap { $0 as? NSButton }.first {
          $0.title == "Center"
        }!
        precondition(!center.isHidden && center.sendAction(center.action, to: center.target))
        precondition(test.alignment.offset == (left ? 420 : -420))
        capture(c, "portrait", .aqua)
        c.save()
        test.loadAlignment()
        precondition(test.alignment.offset == (left ? 420 : -420))
      }
      print("Calibration UI passed for two, four and six displays, both axes, save and cancel.")
    }
  }
#endif
