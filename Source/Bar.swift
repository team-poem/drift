import AppKit

// Keep the same width across percentage changes. The template follows menu bar contrast.
struct QuotaStack {
  let rows: [(String, String)]
  let readings: [(String, String)]
  var signals: [Int] = []
  var badge = 0
  static func narrow(_ font: NSFont) -> NSFont {
    NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(.condensed), size: font.pointSize)
      ?? font
  }
  static let label = narrow(NSFont.systemFont(ofSize: 9, weight: .semibold))
  static let number = narrow(NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .bold))
  static let quota = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold)
  static func size(_ text: String, _ font: NSFont) -> CGFloat {
    ceil(text.size(withAttributes: [.font: font]).width)
  }
  static let slot = max(12 + size("100%", quota), size("RAM", label) + 2 + size("100%", number))
  var columns: Int { rows.isEmpty ? 1 : max(rows.count, readings.count) }
  var badgeOnly: Bool { rows.isEmpty && readings.isEmpty }
  var width: CGFloat { badgeOnly ? 24 : 27 + Self.slot * CGFloat(columns) + (columns == 2 ? 5 : 0) }

  func frame(_ whale: NSImage) -> NSImage {
    let image = NSImage(size: .init(width: width, height: 20), flipped: true) { _ in
      whale.draw(
        in: .init(x: 0, y: 1, width: 24, height: 18), from: .zero, operation: .sourceOver,
        fraction: 1, respectFlipped: true, hints: nil)
      func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: NSFont) {
        text.draw(
          at: .init(x: x, y: y), withAttributes: [.font: font, .foregroundColor: NSColor.black])
      }
      func center(_ i: Int, _ count: Int) -> CGFloat {
        count == 1 ? (27 + width) / 2 : 27 + Self.slot / 2 + CGFloat(i) * (Self.slot + 5)
      }
      func mark(_ value: Int, _ x: CGFloat, _ y: CGFloat) {
        guard value > 0 else { return }
        NSColor.black.setFill()
        if value == 3 {
          NSBezierPath(roundedRect: .init(x: x + 1.25, y: y - 0.5, width: 2.5, height: 5),
                       xRadius: 0.8, yRadius: 0.8).fill()
          NSBezierPath(ovalIn: .init(x: x + 1.25, y: y + 5.25, width: 2.5, height: 2.5)).fill()
          return
        }
        for j in 0..<7 {
          let bits = driftGlyph(Int32(value), Int32(j))
          for i in 0..<5 where bits & (16 >> i) != 0 {
            NSRect(x: x + CGFloat(i), y: y + CGFloat(j), width: 1, height: 1).fill()
          }
        }
      }
      if badge > 0 {
        NSGraphicsContext.current?.cgContext.clear(CGRect(x: 17, y: 10, width: 9, height: 10))
        mark(badge, 19, 12)
      }
      for (i, row) in rows.enumerated() {
        let state = i < signals.count ? signals[i] : 0
        let font = Self.size(row.1, Self.quota) + 19 > Self.slot ? Self.narrow(Self.quota) : Self.quota
        let x = floor(center(i, rows.count) - (17 + Self.size(row.1, font)) / 2)
        let y: CGFloat = readings.isEmpty ? 5 : 0
        AIIcon.draw(row.0, in: CGRect(x: x - 0.5, y: y, width: 11, height: 11))
        draw(row.1, x + 12, y - 1, font)
        mark(state, x + 14 + Self.size(row.1, font), y + 2)
      }
      for (i, item) in readings.enumerated() {
        let stacked = rows.isEmpty && readings.count == 2
        let mid = center(i, stacked ? 1 : readings.count)
        let y: CGFloat = stacked ? CGFloat(i * 10) : rows.isEmpty ? 5 : 10
        let labelWidth = Self.size(item.0, Self.label)
        let x = floor(mid - (labelWidth + 2 + Self.size(item.1, Self.number)) / 2)
        draw(item.0, x, y, Self.label)
        draw(item.1, x + labelWidth + 2, y - 0.5, Self.number)
      }
      return true
    }
    image.isTemplate = true
    return image
  }
}
extension SwiftWhale {
  var tokenSummary: String {
    guard monitoringAI else { return tr("Tracking off", "집계 꺼짐") }
    if !growing { return tr("\(UsagePulse.compact(pulse.session)) this session", "실행 후 \(UsagePulse.compact(pulse.session))개") }
    let today = UsagePulse.compact(journey.newToday)
    let minute = UsagePulse.compact(pulse.minute)
    return tr("\(today) today   ·   \(minute) in 60s", "오늘 \(today)개   ·   최근 60초 \(minute)개")
  }
  var levelSummary: String {
    guard growing else {
      return tr(
        "Growth is off · Select your whale to get started", "성장 꺼짐 · 첫 화면에서 고래를 눌러 키우기를 시작하세요")
    }
    let w = journey.whale
    let progress = w.level == 100 ? tr("Max level", "최고 레벨") : "\(w.levelXP)/\(w.nextXP) XP"
    return "Lv. \(w.level)   ·   \(stageName(w.stage, w.species))   ·   " + progress
      + (w.pending ? tr("   ·   Ready to evolve", "   ·   진화 가능") : "")
  }
  func updateBar() {
    guard let b = status?.button else { return }
    if marksShowUpdate != (updates.noticeVersion != nil) {
      buildMarks(refresh: false)
    }
    let label = barLabel(font: b.font ?? NSFont.systemFont(ofSize: 12))
    if abs(status.length - label.length) > 0.5 { status.length = label.length }
    if let stack = label.stack {
      let key = stack.badgeOnly ? "badge-\(stack.badge)"
        : label.title + String(describing: stack.signals) + String(stack.badge)
      if stackKey != key {
        stackedMarks = marks.map { stack.frame($0) }
        stackKey = key
        b.imagePosition = stack.badgeOnly ? .imageLeft : .imageOnly
        b.image = stackedMarks.first
      }
      let caption = stack.badgeOnly ? label.title : ""
      if b.title != caption { b.title = caption }
    } else {
      if !stackedMarks.isEmpty {
        stackedMarks.removeAll()
        stackKey = ""
        b.imagePosition = .imageLeft
        b.image = marks.first
      }
      if b.title != label.title { b.title = label.title }
    }
    let hover = tokenDisplay == 4 && hoverCard != nil
    let tip: String? = hover ? nil : label.hint
    if b.toolTip != tip { b.toolTip = tip }
    let description = "Drift. " + label.hint
    if b.accessibilityLabel() != description { b.setAccessibilityLabel(description) }
    hoverCard?.refresh()
  }

  func barLabel(font: NSFont) -> (title: String, length: Double, hint: String, stack: QuotaStack?) {
    var stack: QuotaStack?
    let t = now()
    let date = Date(), synced = quotaSync.reports
    let limits = quotas(synced: synced, on: date)
    let hasTokens = monitoringAI && tokenDisplay < 3 && !usage.isEmpty
    let compact = tokenDisplay == 4
    let cpu = lastCPUValid ? percent : "–"
    var parts = [String]()
    var width = 31.0
    var hint = ""
    if growing && levelVisible {
      if !compact { parts.append("Lv.\(journey.whale.level)") }
      width += 48
      hint = levelSummary + "\n"
      if let gain = rewards.visible(at: t) {
        hint += "\(local(gain.source))   +\(gain.amount) XP\n"
      }
    }
    if swimming && (game == 3 || game == 6 || game == 7) {
      let remaining = Int(max(0, ceil((game == 7 ? 30 : 20) - t + playStart)))
      parts.append(
        String(
          format: game == 7
            ? tr("◎ %d  %02ds", "◎ %d  %02d초")
            : game == 3 ? tr("♥ %d  %02ds", "♥ %d  %02d초") : tr("◈ %d  %02ds", "◈ %d  %02d초"),
          score, remaining))
      if t < bonusUntil && game == 6 {
        parts.append("+15 XP")
        width += 54
      }
      width += 78
    } else if t < resultUntil && deadline == 0 {
      let lastScore = prefs.integer(
        forKey: resultWasRing ? "lastSlalom" : resultWasHunt ? "lastHunt" : "lastScore")
      parts.append(
        resultWasRing
          ? "◎ \(lastScore)"
          : resultWasHunt ? tr("Catch \(lastScore)", "먹이 \(lastScore)개") : "♥ \(lastScore)")
      width += 65
    } else {
      if deadline > 0 || finished > t {
        parts.append(deadline > 0 ? clockText : "✓")
        width += 48
      } else if compact && (!limits.isEmpty || (showNumber && metric <= 1)) {
        let pair = orderedPair(limits)
        let rows = pair.map { (quotaDisplayName($0.0), "\($0.1[0].left)%") }
        var readings = [(String, String)]()
        if showNumber && metric <= 1 {
          if pairedReadings || metric == 1 {
            let ram = memoryUsed().map { 100 * $0 / Double(ProcessInfo.processInfo.physicalMemory) }
            readings.append(("RAM", ram.map { String(format: "%.0f%%", min(100, $0)) } ?? "–"))
          }
          if pairedReadings || metric == 0 { readings.append(("CPU", cpu)) }
        }
        let signals = pair.map { name, windows in
          glance.activity[name] ?? (windows.contains { $0.left <= 10 || glance.forecast(name, $0, date) > 0 } ? 11 : 0)
        }
        stack = QuotaStack(rows: rows, readings: readings, signals: signals,
                           badge: glance.badge(excluding: pair.map { $0.0 }))
        parts = (rows + readings).map { $0.0 + " " + $0.1 }
      } else if showNumber {
        switch metric {
        case 1:
          let used = memoryUsed().map { 100 * $0 / Double(ProcessInfo.processInfo.physicalMemory) }
          parts.append(used.map { String(format: "RAM %.0f%%", min(100, $0)) } ?? "RAM –")
          width += 72
        case 2, 3:
          let i = traffic.n - 1
          let value =
            !traffic.ready || i < 0
            ? "–" : rateText(metric == 2 ? downloadAt(&traffic, i) : uploadAt(&traffic, i))
          parts.append((metric == 2 ? "↓" : "↑") + value)
          width += 100
        default:
          // A percentage is clear by itself. Label it next to a level or a token count.
          let labeled = !parts.isEmpty || hasTokens
          parts.append((labeled ? "CPU " : "") + (lastCPUValid ? percent : "–"))
          width += labeled ? 68 : 44
        }
      }
      if hasTokens {
        let latest = pulse.latest
        let short = UsagePulse.compact
        if tokenDisplay == 0, levelVisible, let gain = rewards.visible(at: t),
          gain.bonus || (gain.tokens > 0 && t - gain.start > 1.1)
        {
          parts.append(
            gain.bonus
              ? tr("+\(gain.amount) bonus XP", "보너스 +\(gain.amount) XP") : "+\(gain.amount) XP")
        } else if let latest, latest.age < 2.6 && latest.fresh > 0 && tokenDisplay == 0 {
          let key =
            ["Claude Code": "Claude", "Gemini CLI": "Gemini"][latest.provider] ?? latest.provider
          parts.append("\(local(key)) +\(short(latest.fresh))")
        } else {
          switch tokenDisplay {
          case 1: parts.append(short(pulse.minute) + tr("/m", "/분"))
          case 2: parts.append(short(pulse.session) + tr(" tok", " 토큰"))
          default: parts.append(short(growing ? journey.newToday : pulse.session) + tr(" tok", " 토큰"))
          }
        }
        width += 81
      }
    }
    if hasTokens {
      hint += tr("Tokens   ", "토큰   ") + tokenSummary + "\n"
      if let e = pulse.latest {
        let fresh = UsagePulse.compact(e.fresh)
        let cached = UsagePulse.compact(e.cached)
        hint += tr(
          "\(e.provider)   +\(fresh) new   ·   \(cached) cached\n",
          "\(local(e.provider))   신규 +\(fresh)개   ·   캐시 \(cached)개\n")
      }
    }
    for (name, windows) in limits {
      hint +=
        (name == "Codex" && codexSharesPlan ? "ChatGPT / Codex" : name) + "   "
        + windows.map { w in
          let time = DateFormatter.localizedString(
            from: w.reset, dateStyle: .short, timeStyle: .short)
          return w.label + " " + String(w.left) + tr("% · resets ", "% · 초기화 ") + time
        }.joined(separator: "   ")
      if let stamp = quotaTimestamp(name, synced: synced, on: date) {
        hint += " · " + quotaTimeText(stamp, on: date).text
      }
      hint += "\n"
    }
    if compact && monitoringAI {
      for (name, key) in [("Claude", "Claude Code"), ("Codex", "Codex")] {
        guard sources.contains(key) || syncSelection.contains(where: { $0.tool == key }) else { continue }
        if !limits.contains(where: { $0.0 == name }) { hint += name + " · " + quotaNotice(name) + "\n" }
      }
    }
    if monitoringAI && tokenDisplay != 3 {
      let details = activityDetails(at: date)
      for name in Set(glance.activity.keys).union(details.keys).sorted() {
        let status = activityText(glance.activity[name] ?? Int(details[name]?.state ?? 0), details[name])
        let parts = [name, status, activityDetail(details[name])]
        hint += parts.filter { !$0.isEmpty }.joined(separator: " · ") + "\n"
      }
      for (name, windows) in limits {
        for window in windows {
          let seconds = glance.forecast(name, window, date)
          guard seconds > 0 else { continue }
          let time = glanceTime(seconds)
          hint += name + " " + window.label + tr(" · May run out in \(time)\n", " · 약 \(time) 후 소진 예상\n")
        }
      }
      if !tokenComparison.isEmpty { hint += tokenComparison + "\n" }
    }
    if glance.gitEvent > 0 { hint += gitEventText(glance.gitEvent) + "\n" }
    if let balance = quotaSync.balance { hint += "DeepSeek   " + balance + "\n" }
    if let version = updates.noticeVersion {
      if updates.manualVersion != nil {
        hint = tr("Drift \(version) available on GitHub\n", "GitHub에 Drift \(version) 출시\n") + hint
      } else {
        hint =
          tr(
            "Drift \(version) available · Open Overview to update\n",
            "Drift \(version) 출시 · ‘요약’에서 업데이트하세요.\n") + hint
      }
    }
    if growing { hint += tr("Shop   \(journey.pearls) pearls\n", "상점   진주 \(journey.pearls)개\n") }
    hint += "CPU  \(lastCPUValid ? percent : "–")   ·   " + networkText
    let title = parts.isEmpty ? "" : " " + parts.joined(separator: "   ")
    if let stack { return (title, stack.width + 10, hint, stack) }
    // Reserve the icon and insets even for a live count wider than the usual slot.
    let measured = ceil(title.size(withAttributes: [.font: font]).width) + 36
    let padding = title.split(separator: "%", omittingEmptySubsequences: false).dropLast().reduce(0)
    { $0 + max(0, 3 - $1.reversed().prefix(while: { $0.isNumber }).count) }
    let reserved = measured + ceil(Double(padding) * "0".size(withAttributes: [.font: font]).width)
    // A commit or a tool with no quota can arrive while only the whale or a text metric is visible.
    let badge = glance.badge(excluding: [])
    let icon = badge == 0 ? nil : QuotaStack(rows: [], readings: [], badge: badge)
    return (title, parts.isEmpty ? 29 : max(hasTokens ? width : reserved, measured), hint, icon)
  }
  @objc func barOptions() {
    hoverCard?.hide()
    let m = barMenu()
    popover?.close()
    m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
  }
  var pairedReadings: Bool {
    tokenDisplay == 4 && metric <= 1 && !prefs.bool(forKey: "singleReading")
  }
  var barGroups: [(name: String, tag: Int, options: [String], selected: Int)] {
    [
      (
        tr("System reading", "시스템 정보"), 10,
        [
          tr("CPU usage", "CPU 사용량"), tr("Memory usage", "메모리 사용량"), tr("Download rate", "다운로드 속도"),
          tr("Upload rate", "업로드 속도"), tr("Off", "끔"),
        ] + (tokenDisplay == 4 ? ["RAM + CPU"] : []), showNumber ? (pairedReadings ? 5 : metric) : 4
      ),
      (
        tr("AI in the menu bar", "메뉴 막대의 AI 정보"), 20,
        [
          tr("Today with live updates", "오늘 누적 및 실시간 사용량"), tr("Last 60 seconds", "최근 60초"),
          tr("Since launch", "앱 실행 후 누적"), tr("Off", "끔"), tr("Limits left", "남은 한도"),
        ], tokenDisplay
      ),
      (
        tr("Drop food", "먹이 떨어뜨리기"), 30,
        [
          tr("Every 5K tokens", "5K토큰마다"), tr("Every 1K tokens", "1K토큰마다"),
          tr("Every 20K tokens", "20K토큰마다"), tr("Off", "끔"),
        ], dropSetting
      ),
    ]
  }
  func barMenu() -> NSMenu {
    let m = NSMenu()
    func choice(_ name: String, _ tag: Int, _ on: Bool) {
      let i = m.addItem(withTitle: name, action: #selector(barChoice(_:)), keyEquivalent: "")
      i.target = self
      i.tag = tag
      i.state = on ? .on : .off
    }
    choice(
      tokenDisplay == 4
        ? tr("Level in tooltip", "툴팁에 레벨 표시") : tr("Show level while growing", "성장 중 레벨 표시"), 0,
      levelVisible)
    choice(tr("Show XP above swimmer", "고래 위에 XP 표시"), 41, showGains)
    func group(_ s: String) {
      m.addItem(.separator())
      if #available(macOS 14.0, *) {
        m.addItem(NSMenuItem.sectionHeader(title: s))
      } else {
        m.addItem(withTitle: s, action: nil, keyEquivalent: "")
      }
    }
    for entry in barGroups {
      group(entry.name)
      for (i, title) in entry.options.enumerated() {
        choice(title, entry.tag + i, entry.selected == i)
      }
    }
    m.addItem(.separator())
    choice(
      tr("Idle actions", "쉴 때 일상·고유 동작"), 40,
      prefs.bool(forKey: "ambientPlay"))
    return m
  }
  @objc func barChoice(_ sender: NSMenuItem) {
    changeBar(sender.tag)
  }
  func changeBar(_ n: Int) {
    switch n {
    case 0: prefs.set(levelVisible, forKey: "hideLevel")
    case 15:
      prefs.set(true, forKey: "number")
      prefs.set(false, forKey: "singleReading")
      if metric > 1 { prefs.set(0, forKey: "metric") }
    case 10...14:
      if tokenDisplay == 4 && n <= 11 { prefs.set(true, forKey: "singleReading") }
      prefs.set(n != 14, forKey: "number")
      if n != 14 { prefs.set(n - 10, forKey: "metric") }
    case 20...24: prefs.set(n - 20, forKey: "tokenDisplay")
    case 30...33:
      prefs.set(n - 30, forKey: "dropSetting")
      bait.pending = nil
      if n == 33 && bait.automatic { cancelPlay() }
    case 41: prefs.set(showGains, forKey: "hideXP")
    case 40:
      idleActions = !prefs.bool(forKey: "ambientPlay")
      prefs.set(idleActions, forKey: "ambientPlay")
      nextIdlePlay = now() + 60
    default: return
    }
    if n == 23 { glance.activity.removeAll() }
    configure()
    settings?.updatePreview()
    refreshJourney()
  }
}
