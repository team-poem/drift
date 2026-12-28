import AppKit

// A single template keeps the status item legible over both light and dark backgrounds.
// Reuse the twelve tail frames until a reading or the swimmer changes.
struct QuotaStack {
  let level: String
  let rows: [(String, String)]
  let start: CGFloat
  let extra: Int
  let width: CGFloat
  static let nameFont = NSFont.systemFont(ofSize: 10, weight: .medium)
  static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold)
  static let levelFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
  init(level: String, rows: [(String, String)], extra: Int = 0) {
    self.extra = extra
    self.level = level
    self.rows = rows
    start =
      level.isEmpty ? 28 : 35 + ceil(level.size(withAttributes: [.font: Self.levelFont]).width)
    let names = rows.map { $0.0.size(withAttributes: [.font: Self.nameFont]).width }.max() ?? 0
    width =
      (extra > 0 ? 21 : 0) + start + ceil(names) + 5
      + ceil("100%".size(withAttributes: [.font: Self.valueFont]).width)
  }
  func frame(_ whale: NSImage) -> NSImage {
    let image = NSImage(size: .init(width: width, height: 20), flipped: true) { _ in
      whale.draw(
        in: .init(x: 0, y: 1, width: 24, height: 18), from: .zero, operation: .sourceOver,
        fraction: 1, respectFlipped: true, hints: nil)
      func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: NSFont, right: Bool = false) {
        let attributes: [NSAttributedString.Key: Any] = [
          .font: font, .foregroundColor: NSColor.black,
        ]
        let left = right ? floor(x - text.size(withAttributes: attributes).width) : x
        text.draw(at: .init(x: left, y: y), withAttributes: attributes)
      }
      draw(level, 27, 2, Self.levelFont)
      for (index, row) in rows.enumerated() {
        let top = CGFloat(index * 10) - 1
        draw(row.0, start, top, Self.nameFont)
        draw(row.1, width - (extra > 0 ? 21 : 0), top, Self.valueFont, right: true)
      }
      if extra > 0 { draw("+\(extra)", width, 3, Self.levelFont, right: true) }
      return true
    }
    image.isTemplate = true
    return image
  }
}
extension SwiftWhale {
  var tokenSummary: String {
    guard growing else { return tr("Growth is off", "성장 꺼짐") }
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
      if stackKey != label.title {
        stackedMarks = marks.map { stack.frame($0) }
        stackKey = label.title
        b.title = ""
        b.imagePosition = .imageOnly
        b.image = stackedMarks.first
      }
    } else {
      if !stackedMarks.isEmpty {
        stackedMarks.removeAll()
        stackKey = ""
        b.imagePosition = .imageLeft
        b.image = marks.first
      }
      if b.title != label.title { b.title = label.title }
    }
    if b.toolTip != label.hint {
      b.toolTip = label.hint
      b.setAccessibilityLabel("Drift. " + label.hint)
    }
  }

  func barLabel(font: NSFont) -> (title: String, length: Double, hint: String, stack: QuotaStack?) {
    var stack: QuotaStack?
    let t = now()
    let limits = quotas
    let hasTokens = growing && tokenDisplay < 3 && !usage.isEmpty
    let showLimits = tokenDisplay == 4 && !limits.isEmpty
    var parts = [String]()
    var width = 31.0
    var hint = ""
    if growing && levelVisible {
      parts.append("Lv.\(journey.whale.level)")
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
      } else if showLimits {
        let rows = limits.prefix(2).map { name, windows in
          let w = windows[0]
          return (name + (w.minutes == 300 ? "" : " " + w.label), "\(w.left)%")
        }
        if rows.count == 2 {
          stack = QuotaStack(level: parts.first ?? "", rows: rows, extra: max(0, limits.count - 2))
        }
        parts += rows.map { $0.0 + " " + $0.1 }
        if limits.count > 2 { parts.append("+\(limits.count-2)") }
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
          default: parts.append(short(journey.newToday) + tr(" tok", " 토큰"))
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
        name + "   "
        + windows.map { w in
          let time = DateFormatter.localizedString(
            from: w.reset, dateStyle: .short, timeStyle: .short)
          return w.label + " " + String(w.left) + tr("% · resets ", "% · 초기화 ") + time
        }.joined(separator: "   ") + "\n"
    }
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
    return (title, parts.isEmpty ? 29 : max(hasTokens ? width : reserved, measured), hint, nil)
  }
  @objc func barOptions() {
    let m = barMenu()
    popover?.close()
    m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
  }
  var barGroups: [(name: String, tag: Int, options: [String], selected: Int)] {
    [
      (
        tr("System reading", "시스템 정보"), 10,
        [
          tr("CPU usage", "CPU 사용량"), tr("Memory usage", "메모리 사용량"), tr("Download rate", "다운로드 속도"),
          tr("Upload rate", "업로드 속도"), tr("Off", "끔"),
        ], showNumber ? metric : 4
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
    choice(tr("Show level while growing", "성장 중 레벨 표시"), 0, levelVisible)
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
      tr("Occasional moves while idle", "쉬는 동안 가끔 고유 동작 보여주기"), 40,
      prefs.bool(forKey: "ambientPlay"))
    return m
  }
  @objc func barChoice(_ sender: NSMenuItem) {
    changeBar(sender.tag)
  }
  func changeBar(_ n: Int) {
    switch n {
    case 0: prefs.set(levelVisible, forKey: "hideLevel")
    case 10...14:
      prefs.set(n != 14, forKey: "number")
      if n != 14 { prefs.set(n - 10, forKey: "metric") }
    case 20...24: prefs.set(n - 20, forKey: "tokenDisplay")
    case 30...33:
      prefs.set(n - 30, forKey: "dropSetting")
      bait.pending = nil
      if n == 33 && bait.automatic { cancelPlay() }
    case 41: prefs.set(showGains, forKey: "hideXP")
    case 40:
      prefs.set(!prefs.bool(forKey: "ambientPlay"), forKey: "ambientPlay")
      nextIdlePlay = now() + Double.random(in: 80...150)
    default: return
    }
    configure()
    settings?.updatePreview()
    refreshJourney()
  }
}
