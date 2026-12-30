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
        ? tr("Network unavailable", "네트워크 상태 확인 불가")
        : traffic.count == 0 ? tr("Offline", "오프라인") : tr("Measuring traffic", "네트워크 사용량 측정 중")
    }
    let down = downloadAt(&traffic, i)
    let up = uploadAt(&traffic, i)
    return "↓ " + rateText(down) + "    ↑ " + rateText(up)
  }
  var summaryText: String {
    let state =
      load < 0.15
      ? tr("Idle", "유휴")
      : load < 0.4 ? tr("Light", "여유") : load < 0.7 ? tr("Busy", "높음") : tr("Very busy", "매우 높음")
    return history.isEmpty
      ? tr("Measuring CPU usage", "CPU 사용량 측정 중") : "CPU  " + percent + "  ·  " + state
  }
  var clockTitle: String {
    deadline > 0
      ? tr("Focus   ", "집중   ") + clockText + tr(" left", " 남음")
      : finished > now() ? tr("Focus session complete", "집중 시간 종료") : tr("Focus timer", "집중 타이머")
  }

  func setupStatus() {
    status = NSStatusBar.system.statusItem(withLength: 76)
    let b = status.button!
    b.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    b.imagePosition = .imageLeft
    b.toolTip = tr(
      "Drift · Click for system stats or right-click for the full menu",
      "Drift · 클릭하면 시스템 정보가, 우클릭하면 전체 메뉴가 열립니다.")
    b.target = self
    b.action = #selector(openDashboard)
    b.sendAction(on: [.leftMouseUp, .rightMouseUp])
    hoverCard = BarHover(self, b)
  }
  func buildMarks(refresh:Bool=true) {
    stackedMarks.removeAll()
    stackKey = ""
    marks.removeAll(keepingCapacity: true)
    let badge = updates.noticeVersion != nil
    marksShowUpdate = badge
    let animal = kind
    let shark = animal >= 4
    for i in 0..<12 {
      let dy = 2.6 * sin(Double(i) * Double.pi / 6)
      let icon = NSImage(size: CGSize(width: 24, height: 18), flipped: true) { _ in
        // Keep the badge in the template so it follows menu bar contrast.
        defer {
          if badge {
            let dot = CGRect(x: 0, y: 0, width: 4.5, height: 4.5)
            if let ctx = NSGraphicsContext.current?.cgContext {
              ctx.saveGState()
              ctx.setBlendMode(.clear)
              ctx.fillEllipse(in: dot.insetBy(dx: -1.15, dy: -1.15))
              ctx.restoreGState()
            }
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
          }
        }
        let p = NSBezierPath()
        p.move(to: CGPoint(x: 1, y: 10))
        func curve(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) {
          p.curve(
            to: CGPoint(x: x, y: y), controlPoint1: CGPoint(x: a, y: b),
            controlPoint2: CGPoint(x: c, y: d))
        }
        if shark {
          if animal == 5 {
            curve(10, 5, 1, 4, 3, 4)
          } else {
            curve(9, 6, 3, 8, 6, 6)
          }
          p.line(to: CGPoint(x: animal == 5 ? 14 : 12, y: animal == 5 ? 2 : 1))
          p.line(to: CGPoint(x: 14, y: 6))
          p.line(to: CGPoint(x: 18, y: 8))
          p.line(to: CGPoint(x: 23, y: 3 + dy * 0.55))
          p.line(to: CGPoint(x: 21, y: 9))
          p.line(to: CGPoint(x: 23, y: 14 - dy * 0.55))
          p.line(to: CGPoint(x: 18, y: 10))
          p.line(to: CGPoint(x: 12, y: 12))
          p.line(to: CGPoint(x: 13, y: 16))
          p.line(to: CGPoint(x: 8, y: 12))
          p.close()
          p.appendOval(in: CGRect(x: 4, y: 8, width: 1.55, height: 1.55))
          if animal == 5 {
            for (x, y) in [(6.2, 5.9), (9.2, 6.5), (7.4, 8.7), (11.3, 8.3), (13.8, 7.2)] {
              p.appendOval(in: CGRect(x: x, y: y, width: 1.3, height: 1.3))
            }
          }
          p.windingRule = .evenOdd
          p.fill()
          return true
        }
        switch animal {
        case 1:
          curve(9, 5.6, 1, 7, 4, 5)
          curve(13, 0.7, 10, 3.5, 11, 2)
          curve(14.4, 8, 12.4, 5, 13, 7.4)
        case 2:
          p.line(to: CGPoint(x: 1, y: 5.8))
          curve(8.7, 4.5, 1.1, 4.2, 3, 4.1)
          curve(14, 8, 10, 5.3, 11.4, 8)
        case 3:
          p.line(to: CGPoint(x: 3, y: 8.2))
          curve(9.5, 5.5, 3.2, 4, 6.5, 3.3)
          curve(14, 8, 10.8, 6.5, 12.2, 6.7)
        default: curve(14, 8, 1, 4, 9, 4)
        }
        curve(18, 6 + dy, 16, 9, 18, 8 + dy)
        curve(15, 3 + dy, 15, 6 + dy, 15, 4 + dy)
        p.line(to: CGPoint(x: 19, y: 4 + dy))
        p.line(to: CGPoint(x: 23, y: 3 + dy))
        curve(20, 7 + dy, 23, 5 + dy, 22, 7 + dy)
        if animal == 0 {
          curve(10, 13, 17, 11, 13, 12.5)
          curve(15, 16.8, 11.5, 14.4, 14, 15)
          curve(7, 13.7, 12, 17.1, 9.5, 15.5)
          curve(1, 10, 3, 13.8, 1, 12)
        } else {
          curve(1, 10, 16, 18, 1, 16)
        }
        if animal == 1 {
          p.appendOval(in: CGRect(x: 5.2, y: 7, width: 4, height: 2.2))
        } else {
          p.appendOval(in: CGRect(x: animal == 2 ? 6 : 4, y: 8, width: 1.6, height: 1.6))
        }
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
    status?.button?.image = marks.first
    status?.button?.imagePosition = .imageLeft
    if refresh { updateBar() }
  }
  var remaining: Int { max(0, Int(ceil(deadline - Date().timeIntervalSince1970))) }
  var clockText: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }
  var percent: String { history.last.map { String(format: "%.0f%%", 100 * $0.value) } ?? "–" }
  func recordLoad(_ valid: Bool) {
    let t = now()
    let oldTime = traffic.time
    sampleTraffic(&traffic, t)
    if traffic.ready && traffic.n > 0 {
      let i = traffic.n - 1
      received += downloadAt(&traffic, i) * (t - oldTime)
      sent += uploadAt(&traffic, i) * (t - oldTime)
    }
    lastCPUValid = valid
    if valid {
      if history.count == 60 { history.removeFirst() }
      history.append((t, load))
    }
    if deadline > 0 && remaining == 0 {
      deadline = 0
      finished = t + 12
      reward(source: "Focus") { $0.focus() }
      if swimming && game == 0 { breath = t - start }
    }
    sampleGlance()
    updateBar()
    ambientPlay(t)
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
    if trick == 8 {
      queued = action
      return
    }
    if trick != 0 { cancelPlay() }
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
  @objc func startClock(_ item: NSMenuItem) { setTimer(minutes: item.tag) }
  func setTimer(minutes: Int) {
    finished = 0
    if minutes > 0 { focusMinutes = minutes }
    deadline = minutes == 0 ? 0 : Date().timeIntervalSince1970 + Double(minutes * 60)
    if minutes > 0 { deferAutomaticDrop(at: now()) }
    updateBar()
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
    var group = menu
    @discardableResult func add(_ title: String, _ action: Selector? = nil, _ tag: Int = 0)
      -> NSMenuItem
    {
      let i = group.addItem(withTitle: title, action: action, keyEquivalent: "")
      i.tag = tag
      i.target = self
      return i
    }
    if mode == 5 {
      for i in [5, 15, 25, 50] { add(tr("Start \(i) min", "\(i)분 시작"), #selector(startClock), i) }
      if deadline > 0 { add(tr("Cancel timer", "타이머 취소"), #selector(startClock)) }
      return menu
    }
    if mode == 0 {
      add(tr("Display alignment…", "모니터 연결 높이…"), #selector(alignDisplays))
      menu.addItem(.separator())
      let stats = NSMenu()
      add(MenuPage.system.title).submenu = stats
      group = stats
      add(levelSummary, #selector(openJourney))
      if growing { add(tr("Tokens   ", "토큰   ") + tokenSummary, #selector(connectFromMenu)) }
      group.addItem(.separator())
      summaryItem = add(summaryText)
      let chart = HistoryView(frame: CGRect(x: 0, y: 0, width: 264, height: 74))
      chart.app = self
      self.chart = chart
      add(tr("CPU history", "CPU 사용 기록")).view = chart
      networkItem = add(networkText)
      if let used = memoryUsed() {
        add(
          String(
            format: tr("Memory (est.)   %.1f / %.0f GiB", "메모리(추정)   %.1f / %.0f GiB"),
            used / 1_073_741_824,
            Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824))
      }
      add(freeSpace())
      if let b = battery() {
        add(
          tr("Battery   \(b.level)%", "배터리   \(b.level)%")
            + (b.charging ? tr("   Charging", "   충전 중") : ""))
      }
      add(tr("Open Activity Monitor", "활성 상태 보기 열기"), #selector(activity))
      group = menu
      clockItem = add(clockTitle)
      clockItem?.submenu = self.menu(5)
      add(local(signatureName(kind)), #selector(playItem), 4)
      let playMenu = NSMenu()
      add(MenuPage.play.title).submenu = playMenu
      group = playMenu
      add(tr("Feed", "먹이 주기"), #selector(playItem), 1)
      add(tr("Jump", "점프"), #selector(playItem), 2)
      add(
        game == 3 ? tr("Stop", "하트 놀이 종료") : tr("Collect Hearts  ·  20 seconds", "하트 놀이  ·  20초"),
        #selector(playItem), 3)
    }
    add(tr("Drop food", "먹이 떨어뜨리기"), #selector(playItem), 5)
    add(
      game == 6
        ? tr("Stop Fish Hunt", "먹이 사냥 종료") : tr("Fish Hunt  ·  20 seconds", "먹이 사냥  ·  20초"),
      #selector(playItem), 6)
    add(
      game == 7 ? tr("Stop slalom", "슬라럼 종료") : tr("Bubble slalom · 30 seconds", "버블 슬라럼 · 30초"),
      #selector(playItem), 7)
    let help = NSMenu()
    help.addItem(
      withTitle: tr("Swim through gold centers to build a combo.", "금색 중심을 연속 통과하면 점수가 올라가요."),
      action: nil, keyEquivalent: "")
    for title in [
      tr("Click the swimmer to open Overview", "헤엄치는 고래를 클릭하면 요약이 열립니다."),
      tr("Hover for a second to make eye contact", "포인터를 1초간 올려 두면 고래와 눈을 맞출 수 있어요."),
      tr("Stroke the whale’s back to see hearts", "등을 쓰다듬으면 하트가 떠올라요."),
      tr("Draw a circle for " + signatureName(kind), "원 그리기 · " + local(signatureName(kind))),
      tr("⌥ Click to feed", "⌥ 클릭으로 먹이 주기"),
      tr("⌥ Double-click to jump", "⌥ 이중 클릭으로 점프"), tr("⌥ Drag to move", "⌥ 드래그로 이동"),
      tr("Let the whale catch your pointer to score.", "고래가 포인터를 잡으면 점수를 얻어요."),
      tr("Move at least 80 points for the next heart.", "다음 하트를 얻으려면 80포인트 이상 움직이세요."),
    ] { help.addItem(withTitle: title, action: nil, keyEquivalent: "") }
    add(tr("How to Play", "놀이 방법")).submenu = help
    add(tr("Pointer Gestures", "포인터 제스처"), #selector(toggleDirect)).state = direct ? .on : .off
    let lastScore = prefs.integer(forKey: "lastScore")
    let bestScore = prefs.integer(forKey: "bestScore")
    add(
      tr("Hearts   Last \(lastScore)   Best \(bestScore)", "하트   최근 \(lastScore)   최고 \(bestScore)")
    )
    group = menu
    menu.addItem(.separator())
    if mode == 0 {
      add(
        paused
          ? tr("Show Whale on Desktop", "데스크탑에 고래 표시") : tr("Show in Menu Bar Only", "메뉴 막대에만 표시"),
        #selector(toggle))
    }
    add(tr("Whale Journey…", "고래의 여정…"), #selector(openJourney))
    if mode == 0 {
      add(
        growing
          ? tr("Shop   \(journey.pearls) pearls", "상점   진주 \(journey.pearls)개") : tr("Shop", "상점"),
        #selector(openShop))
    }
    add(tr("Bring Whale Back", "고래 불러오기"), #selector(recall))
    menu.addItem(.separator())
    add(tr("Menu bar & food", "메뉴 막대 및 먹이")).submenu = barMenu()
    add(tr("All settings…", "전체 설정…"), #selector(options)).keyEquivalent = ","
    menu.addItem(.separator())
    if let version = updates.available {
      add(
        tr("Update to \(version) & Relaunch", "\(version) 버전으로 업데이트 후 다시 열기"),
        #selector(installUpdate))
      add(tr("Remind Me Later", "나중에 다시 알림"), #selector(postponeUpdate))
    } else if updates.busy {
      add(updates.status)
    } else {
      add(tr("Check for Updates…", "업데이트 확인…"), #selector(checkUpdates))
    }
    add(tr("Quit Drift", "Drift 종료"), #selector(quit)).keyEquivalent = "q"
    return menu
  }
  @objc func installUpdate() {
    if updates.failedInstall {
      checkUpdates()
      return
    }
    guard updates.available != nil else { return }
    updates.perform()
  }
  @objc func postponeUpdate() { updates.later() }
  @objc func checkUpdates() {
    options()
    if updates.available == nil { updates.perform() }
  }
  @objc func connectFromMenu() { showLog(growing ? 4 : 0) }
  @objc func openDashboard() {
    hoverCard?.hide()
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
    presentDashboard(0)
  }
  @objc func openShop() { presentDashboard(5) }
  func presentDashboard(_ page: Int) {
    hoverCard?.hide()
    guard let button = status.button else { return }
    if page == 0 { updates.dashboardOpened() }
    let p = NSPopover()
    let vc = NSViewController()
    let tabs = DriftTabs(self)
    if page != 0 { tabs.select(page) }
    vc.view = tabs
    p.contentViewController = vc
    p.contentSize = tabs.frame.size
    p.animates = false
    p.behavior = .transient
    p.delegate = self
    popover = p
    p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
  }
  func popoverDidClose(_ notification: Notification) { popover = nil }
}
