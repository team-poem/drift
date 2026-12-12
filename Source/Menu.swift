import AppKit

func rateText(_ rate: Double) -> String {
  if rate < 1000 { return String(format: "%.0f B/s", rate) }
  if rate < 1e6 { return String(format: "%.1f KB/s", rate / 1000) }
  if rate < 1e9 { return String(format: "%.2f MB/s", rate / 1e6) }
  return String(format: "%.2f GB/s", rate / 1e9)
}
extension SwiftWhale {
  var networkText: String {
    let i = traffic.n - 1
    guard traffic.ready && i >= 0 else {
      return traffic.failed
        ? "Network unavailable" : traffic.count == 0 ? "Offline" : "Measuring traffic"
    }
    let down = downloadAt(&traffic, i)
    let up = uploadAt(&traffic, i)
    return "↓ " + rateText(down) + "    ↑ " + rateText(up)
  }
  var summaryText: String {
    let state = load < 0.15 ? "Idle" : load < 0.4 ? "Light" : load < 0.7 ? "Busy" : "Very busy"
    return history.isEmpty ? "Measuring CPU usage" : "CPU  " + percent + "  ·  " + state
  }
  var clockTitle: String {
    deadline > 0
      ? "Focus   " + clockText + " left"
      : finished > now() ? "Focus session complete" : "Focus timer"
  }

  func setupStatus() {
    status = NSStatusBar.system.statusItem(withLength: 76)
    let b = status.button!
    b.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    b.imagePosition = .imageLeft
    b.toolTip = "Drift · Click for system stats or right-click for the full menu"
    b.target = self
    b.action = #selector(openDashboard)
    b.sendAction(on: [.leftMouseUp, .rightMouseUp])
    for i in 0..<12 {
      let dy = 2.6 * sin(Double(i) * Double.pi / 6)
      let icon = NSImage(size: CGSize(width: 24, height: 18), flipped: true) { _ in
        let p = NSBezierPath()
        p.move(to: CGPoint(x: 1, y: 10))
        func curve(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) {
          p.curve(
            to: CGPoint(x: x, y: y), controlPoint1: CGPoint(x: a, y: b),
            controlPoint2: CGPoint(x: c, y: d))
        }
        curve(14, 8, 1, 4, 9, 4)
        curve(18, 6 + dy, 16, 9, 18, 8 + dy)
        curve(15, 3 + dy, 15, 6 + dy, 15, 4 + dy)
        p.line(to: CGPoint(x: 19, y: 4 + dy))
        p.line(to: CGPoint(x: 23, y: 3 + dy))
        curve(20, 7 + dy, 23, 5 + dy, 22, 7 + dy)
        curve(1, 10, 16, 18, 1, 16)
        p.appendOval(in: CGRect(x: 4, y: 8, width: 2, height: 2))
        p.windingRule = .evenOdd
        p.fill()
        return true
      }
      var r = CGRect(x: 0, y: 0, width: 48, height: 36)
      let image =
        icon.cgImage(forProposedRect: &r, context: nil, hints: nil).map {
          NSImage(cgImage: $0, size: icon.size)
        } ?? icon
      image.isTemplate = true
      marks.append(image)
    }
  }
  var remaining: Int { max(0, Int(ceil(deadline - Date().timeIntervalSince1970))) }
  var clockText: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }
  var percent: String { history.last.map { String(format: "%.0f%%", 100 * $0.value) } ?? "–" }
  func recordLoad(_ valid: Bool) {
    let t = now()
    sampleTraffic(&traffic, t)
    if valid {
      if history.count == 60 { history.removeFirst() }
      history.append((t, load))
    }
    if deadline > 0 && remaining == 0 {
      deadline = 0
      finished = t + 12
      reward { $0.focus() }
      if swimming && game == 0 { breath = t - start }
    }
    var title = showNumber ? " " + (valid ? percent : "–") : ""
    if deadline > 0 { title = " " + clockText } else if finished > t { title = " ✓" }
    let playing = game == 3 && swimming
    if playing {
      title = String(format: " ♥%d  %02ds", score, Int(max(0, ceil(20 - t + playStart))))
    } else if resultUntil > t && deadline == 0 {
      title = " ♥ \(score)"
    }
    let width: CGFloat =
      playing ? 100 : deadline > 0 ? 80 : showNumber || finished > t || resultUntil > t ? 74 : 28
    if status.length != width { status.length = width }
    if status.button?.title != title { status.button?.title = title }
    summaryItem?.title = summaryText
    networkItem?.title = networkText
    clockItem?.title = clockTitle
    chart?.needsDisplay = true
    checkEvolution()
    (popover?.contentViewController?.view as? DriftTabs)?.update()
  }
  @objc func toggle() {
    game = 0
    calibration?.window.close()
    paused.toggle()
    prefs.set(paused, forKey: "paused")
    first = true
    restart(0.2)
  }
  @objc func recall() {
    paused = true
    awake = true
    toggle()
  }
  @objc func toggleDirect() {
    direct.toggle()
    prefs.set(direct, forKey: "direct")
    clearTouch()
  }
  @objc func playItem(_ item: NSMenuItem) { play(item.tag) }
  func play(_ action: Int) {
    calibration?.window.close()
    if action == 4 { turnSign = 1 }
    clickDue = 0
    if swimming {
      trigger(action)
      return
    }
    game = action
    if paused {
      paused = false
      prefs.set(false, forKey: "paused")
    }
    first = true
    restart(0.08)
  }
  @objc func startClock(_ item: NSMenuItem) {
    finished = 0
    deadline = item.tag == 0 ? 0 : Date().timeIntervalSince1970 + Double(item.tag * 60)
  }
  @objc func activity() {
    if let url = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.ActivityMonitor")
    {
      NSWorkspace.shared.open(url)
    }
  }
  @objc func quit() { NSApp.terminate(nil) }
  func menu(_ mode: Int) -> NSMenu {
    let menu = NSMenu()
    @discardableResult func add(_ title: String, _ action: Selector? = nil, _ tag: Int = 0)
      -> NSMenuItem
    {
      let i = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      i.tag = tag
      i.target = self
      return i
    }
    if mode == 5 {
      for i in [5, 15, 25, 50] { add("Start \(i) min", #selector(startClock), i) }
      if deadline > 0 { add("Cancel timer", #selector(startClock)) }
      return menu
    }
    if mode == 0 {
      summaryItem = add(summaryText)
      let chart = HistoryView(frame: CGRect(x: 0, y: 0, width: 264, height: 74))
      chart.app = self
      self.chart = chart
      add("CPU history").view = chart
      networkItem = add(networkText)
      if let used = memoryUsed() {
        add(
          String(
            format: "Memory (est.)   %.1f / %.0f GiB", used / 1_073_741_824,
            Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824))
      }
      add(freeSpace())
      if let b = battery() { add("Battery   \(b.level)%" + (b.charging ? "   Charging" : "")) }
      add("Open Activity Monitor", #selector(activity))
      clockItem = add(clockTitle)
      clockItem?.submenu = self.menu(5)
      menu.addItem(.separator())
      add("Feed", #selector(playItem), 1)
      add("Jump", #selector(playItem), 2)
      add(game == 3 ? "Stop" : "Collect Hearts  ·  20 seconds", #selector(playItem), 3)
    }
    add("Breach", #selector(playItem), 4)
    let help = NSMenu()
    for title in [
      "Hover for a second to make eye contact", "Stroke the whale’s back to see hearts",
      "Draw a circle around the whale to see it breach", "⌥ Click to feed",
      "⌥ Double-click to jump", "⌥ Drag to move", "Let the whale catch your pointer to score.",
      "Move at least 80 points for the next heart.",
    ] { help.addItem(withTitle: title, action: nil, keyEquivalent: "") }
    add("How to Play").submenu = help
    add("Play with Your Whale", #selector(toggleDirect)).state = direct ? .on : .off
    add(
      "Hearts   Last \(prefs.integer(forKey:"lastScore"))   Best \(prefs.integer(forKey:"bestScore"))"
    )
    menu.addItem(.separator())
    if mode == 0 {
      add(paused ? "Show Whale on Desktop" : "Show in Menu Bar Only", #selector(toggle))
    }
    add("Whale Journey…", #selector(openJourney))
    add("Bring Whale Back", #selector(recall))
    add("Align Displays…", #selector(alignDisplays))
    if mode == 0 { add("Whale Settings…", #selector(options)).keyEquivalent = "," }
    menu.addItem(.separator())
    add("Quit Drift", #selector(quit)).keyEquivalent = "q"
    return menu
  }
  @objc func openDashboard() {
    guard let button = status.button else { return }
    if let popover {
      popover.close()
      return
    }
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      menu(0).popUp(positioning: nil, at: .zero, in: button)
      return
    }
    let p = NSPopover()
    let vc = NSViewController()
    vc.view = DriftTabs(self)
    p.contentViewController = vc
    p.animates = false
    p.behavior = .transient
    p.delegate = self
    popover = p
    p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
  }
  func popoverDidClose(_ notification: Notification) { popover = nil }
  @objc func dashboardAction(_ b: NSButton) {
    let tag = b.tag
    if tag == 4 || tag == 5 {
      menu(tag).popUp(positioning: nil, at: CGPoint(x: 0, y: b.bounds.maxY), in: b)
    }
    popover?.close()
    switch tag {
    case 1...3: play(tag)
    case 6: toggle()
    case 7: options()
    case 8: activity()
    default: break
    }
  }
}
