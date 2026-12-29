import AppKit

extension MenuSheet {
  var xp: String {
    w.level == 100 ? tr("Max level", "최고 레벨") : "\(number(w.levelXP)) / \(number(w.nextXP)) XP"
  }
  var cpuText: String { app.lastCPUValid ? app.percent : "–" }
  var ramText: String { memory.map { String(format: "%.0f%%", min(100, $0 * 100)) } ?? "–" }
  var memFraction: Double? {
    memoryUsed().map { $0 / Double(ProcessInfo.processInfo.physicalMemory) }
  }
  var profileX: Double { width - 90 }
  func homeControls() {
    memory = memFraction
    let name = app.growing ? w.name : speciesName(app.kind)
    control(
      "whale", tr("View profile", "프로필 보기"), 0, 0, width, 102, .profile,
      detail: name + " · " + app.levelSummary, symbol: "chevron.right"
    ) { $0.open(.whale) }
    control("metric0", "CPU  " + cpuText, 10, 105, 160, 71, .hit) { $0.open(.system) }
    control("metric1", "RAM  " + ramText, 174, 105, 160, 71, .hit) { $0.open(.system) }
    let limits = app.tokenDisplay == 4 ? app.quotas : []
    let details = limits.map { $0.0 + " " + String($0.1[0].left) + "%" }.joined(separator: ", ")
    control("tokens", MenuPage.tokens.title, 10, 178, 324, 53, .hit,
            detail: details.isEmpty ? app.tokenSummary : details) {
      $0.nav.showLimits =
        $0.app.tokenDisplay == 4 && (!$0.app.quotas.isEmpty || $0.app.quotaSync.balance != nil)
      $0.nav.limitPage = 0
      if !$0.app.growing && $0.app.monitoringAI { $0.nav.period = 2 }
      $0.open(.tokens)
    }
    control("metric2", app.networkText, 10, 233, 324, 41, .hit) { $0.open(.system) }
    let show = app.paused ? tr("Show", "보이기") : tr("Hide", "숨기기")
    var items: [(String, String, MenuPage?)] = [
      ("gamecontroller", MenuPage.play.title, .play), ("map", MenuPage.map.title, .map),
      ("timer", app.deadline > 0 ? app.clockText : MenuPage.focus.title, .focus),
      (app.paused ? "eye" : "eye.slash", show, nil),
      ("gearshape", MenuPage.settings.title, .settings),
    ]
    if app.growing { items.insert(("bag", MenuPage.shop.title, .shop), at: 2) }
    let stride = app.growing ? 55.0 : 64.5
    for (i, item) in items.enumerated() {
      let target = item.2
      control(
        target.map { String(describing: $0) } ?? "visibility", item.1,
        (app.growing ? 7 : 11) + stride * Double(i), 276,
        floor(stride), 54, .footer, symbol: item.0, highlight: target == .focus && app.deadline > 0
      ) { sheet in
        if let target {
          sheet.open(target)
        } else {
          sheet.app.popover?.close()
          sheet.app.toggle()
        }
      }
    }
    let updates = app.updates
    setFrameSize(.init(width: 344, height: updates.showInOverview ? 383 : 332))
    if updates.showInOverview {
      let enabled = updates.noticeVersion != nil || updates.failedInstall
      let manual = updates.manualVersion != nil
      let title = manual ? tr("View on GitHub", "GitHub에서 보기") : updates.buttonTitle
      let action = updates.noticeVersion.map { "\($0) · " + title } ?? title
      let icon = manual ? "arrow.up.right" : (updates.available == nil ? "" : "arrow.down.to.line")
      control(
        "install", action, 14, 335, enabled ? 231 : 316, 35,
        enabled ? .primary : .accent, symbol: icon, enabled: enabled
      ) {
        if manual {
          NSWorkspace.shared.open(PublishedRelease.page)
        } else {
          $0.app.installUpdate()
        }
      }
      if enabled {
        control("later", tr("Later", "나중에"), 251, 335, 79, 35) { $0.app.postponeUpdate() }
      }
    }
  }
  func drawHome() {
    reef(102)
    let name = app.growing ? w.name : speciesName(app.kind)
    let lead = 21.0
    let labelWidth = 156.0
    drawSwimmerName(
      name, CGRect(x: 20, y: app.growing ? 4 : 13, width: 170, height: 35), 20, .white)
    if app.growing {
      let level = "Lv. \(w.level)"
      let badgeWidth = ceil(measure(level, 12)) + 16
      tile(.init(x: lead, y: 40, width: badgeWidth, height: 20), 10, rgb(0x0c2b46))
      line(level, lead + badgeWidth / 2, 50, 12, .bold, mint, 0.5, badgeWidth)
      let reward = app.rewards.visible(at: now())
      line(xp, lead + badgeWidth + 8, 50, 12, .medium, .white, 0, labelWidth - badgeWidth - 8)
      levelMeter(.init(x: lead, y: 68, width: labelWidth, height: 5), w, reward)
      if let reward {
        line("+\(reward.amount) XP", lead, 85, 11, .bold, mint, 0, 140)
      } else if w.pending {
        line(tr("Ready to evolve", "진화 가능"), lead, 85, 11, .semibold, mint)
      }
    } else {
      line(tr("Growth off", "성장 꺼짐"), lead, 60, 13, .medium, rgb(0xcbe7f7))
    }
    drawIcon(whale, CGPoint(x: profileX, y: 34), 111)
    let limits = app.tokenDisplay == 4 ? app.quotas : []
    for (i, label) in ["CPU", "RAM"].enumerated() {
      let x = lead + 164 * Double(i)
      line(label, x, 126, 13, .semibold, ink)
      line(i == 0 ? cpuText : ramText, x + 119, 126, 18, .semibold, ink, 1)
      glyph("chevron.right", x + 135, 126, 10, sub, .bold)
    }
    tile(.init(x: 172, y: 115, width: 0.65, height: 50), 0, rule)
    plot(app.history.map(\.value), .init(x: lead, y: 144, width: 138, height: 19), 1, teal)
    meterBar(.init(x: 185, y: 151, width: 138, height: 6), memory ?? 0, blue)
    divider(177)
    let label = limits.isEmpty
      ? (!app.growing && app.monitoringAI ? tr("Session", "실행 후") : tr("Tokens today", "오늘 쓴 토큰"))
      : tr("AI left", "남은 한도")
    line(label, lead, 204, 13, .semibold, ink)
    glyph("chevron.right", 320, 204, 10, sub, .bold)
    divider(232)
    line(tr("Network", "네트워크"), lead, 253, 12, .medium, sub)
    glyph("chevron.right", 320, 253, 10, sub, .bold)
    if let rates {
      for (i, rate) in [rates.0, rates.1].enumerated() {
        let x = 103 + 103.0 * Double(i)
        glyph(
          i == 0 ? "arrow.down" : "arrow.up", x, 253, 11,
          i == 0 ? blue : rgb(dark ? 0xb8a4f5 : 0x7952ad), .bold)
        line(rateText(rate), x + 10, 253, 12, .medium, sub, 0, 88)
      }
    } else {
      line(app.networkText, 298, 253, 12, .medium, sub, 1, 190)
    }
    if !limits.isEmpty {
      var end = limits.count > 2 ? 272.0 : 298.0
      let available = end - lead - measure(tr("AI left", "남은 한도"), 13) - 14
      let slot = (available - 8) / Double(min(limits.count, 2))
      for (name, windows) in limits.prefix(2).reversed() {
        let value = "\(windows[0].left)%"
        let label = name + " " + value
        let text = measure(label, 12) + 22 <= slot ? label : value
        let width = ceil(measure(text, 12)) + 2
        line(text, end, 204, 12, .semibold, teal, 1, width)
        AIIcon.draw(
          app.quotaDisplayName(name),
          in: CGRect(x: end - width - 17, y: 197, width: 14, height: 14), tint: ink)
        end -= width + 26
      }
      if limits.count > 2 { line("+\(limits.count-2)", 306, 204, 12, .bold, teal, 1, 27) }
    } else if app.monitoringAI && (!app.sources.isEmpty || j.newToday > 0) {
      let raw = app.pulse.history
      let series = stride(from: 0, to: raw.count, by: 2).map {
        Double(raw[$0]) + Double(raw[$0 + 1])
      }
      let maxValue = max(1, series.max() ?? 1)
      let amount = UsagePulse.compact(app.growing ? j.newToday : app.pulse.session)
      let span = max(0, min(100, 179 - measure(amount, 16)))
      if let latest = app.pulse.latest, latest.fresh > 0, latest.age < 3, span > 58 {
        line("+" + UsagePulse.compact(latest.fresh), 115, 204, 12, .bold, teal, 0, span)
      } else if span > 58 {
        for (i, v) in series.enumerated() {
          let h = max(2, 18 * v / maxValue)
          tile(
            .init(x: 112 + span * Double(i) / 30, y: 213 - h, width: span / 44, height: h), 1,
            teal.withAlphaComponent(v == 0 ? 0.24 : 0.84))
        }
      }
      line(amount, 298, 204, 16, .semibold, ink, 1, 182)
    } else {
      line(MenuPage.sources.title, 298, 204, 13, .semibold, teal, 1, 179)
    }
    divider(275, 0)
  }
  private var rates: (Double, Double)? {
    let index = app.traffic.n - 1
    guard app.traffic.ready, index >= 0 else { return nil }
    return (downloadAt(&app.traffic, index), uploadAt(&app.traffic, index))
  }
  func readingControls() {
    if route == .system {
      memory = memFraction
      link(tr("Details", "상세 보기")) { $0.open(.diagnostics) }
      control(
        "activityMonitor", tr("Open Activity Monitor", "활성 상태 보기 열기"), 17, 280, 310, 36, .button,
        symbol: "waveform.path.ecg.rectangle"
      ) {
        $0.app.popover?.close()
        $0.app.activity()
      }
      control("chart", app.summaryText, 12, 49, 320, 89, .hit) { $0.open(.diagnostics) }
      control("ram", tr("Memory", "메모리") + " " + ramText, 12, 139, 320, 58, .hit) {
        $0.open(.diagnostics)
      }
      control("network", app.networkText, 12, 198, 320, 78, .hit) { $0.open(.diagnostics) }
    } else {
      link(tr("Details", "상세 보기")) { $0.open(.activity) }
      for (i, t) in [
        tr("Today", "오늘"), tr("Last 60s", "최근 60초"), tr("Session", "실행 후"), tr("Limits", "한도"),
      ]
      .enumerated() {
        control(
          "period\(i)", t, 22 + 75 * Double(i), 59, 75, 28, .segment,
          highlight: nav.showLimits ? i == 3 : nav.period == i
        ) {
          $0.nav.showLimits = i == 3
          $0.nav.limitPage = 0
          if i < 3 { $0.nav.period = i }
        }
      }
      let count = nav.showLimits ? quotaRows.count : 0
      let pages = max(1, (count + 7) / 8)
      nav.limitPage = min(nav.limitPage, pages - 1)
      let extra = max(0, min(count, 8) - 4) * 30 + (pages > 1 ? 34 : 0)
      if pages > 1 {
        for (id, title, x, delta) in [
          ("prevLimit", tr("Previous", "이전"), 17.0, -1), ("nextLimit", tr("Next", "다음"), 231.0, 1),
        ] {
          control(
            id, title, x, 217 + Double(extra), 96, 28, .button,
            enabled: (0..<pages).contains(nav.limitPage + delta)
          ) {
            $0.nav.limitPage += delta
          }
        }
      }
      setFrameSize(.init(width: 344, height: 332 + extra))
      if !nav.showLimits {
        control(
          "tokenDetail", tr("Token activity", "토큰 기록"), 14, 92, 316, 181, .hit,
          detail: app.tokenSummary
        ) { $0.open(.activity) }
      }
      let canRefresh = nav.showLimits && app.monitoringAI
      if canRefresh {
        control("refreshQuota", tr("Refresh", "새로고침"), 209, 280 + Double(extra), 118, 36,
                .button, symbol: "arrow.clockwise") { $0.app.refreshLimits() }
      }
      control(
        "sources", MenuPage.sources.title, 17, 280 + Double(extra), canRefresh ? 185 : 310,
        36, .button,
        symbol: "link"
      ) {
        $0.open(.sources)
      }
    }
  }
  func drawReadings() {
    guard route == .system else {
      drawTokens()
      return
    }
    line("CPU", 21, 70, 15, .bold, ink)
    line(tr("Last 60 samples", "최근 60회"), 70, 70, 11, .medium, sub)
    line(cpuText, 323, 70, 19, .bold, teal, 1)
    plot(app.history.map(\.value), .init(x: 21, y: 85, width: 302, height: 25), 1, teal)
    if app.lastCPUValid {
      let fmt = tr(
        "User %.0f%%     System %.0f%%     Idle %.0f%%", "사용자 %.0f%%     시스템 %.0f%%     유휴 %.0f%%")
      line(
        String(format: fmt, 100 * app.userLoad, 100 * app.systemLoad, 100 * (1 - app.load)), 21,
        125, 12, .medium, sub)
    }
    divider(143)
    line(tr("Memory", "메모리"), 21, 165, 14, .bold, ink)
    let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    if let memory {
      line(
        String(format: "≈ %.1f / %.0f GiB", memory * total, total), 263, 165, 12, .medium, sub, 1)
    }
    line(ramText, 323, 165, 14, .bold, ink, 1)
    meterBar(.init(x: 21, y: 182, width: 302, height: 5), memory ?? 0, blue)
    divider(207)
    for (i, label) in [tr("Download", "다운로드"), tr("Upload", "업로드")].enumerated() {
      let x = 26 + 163.0 * Double(i)
      glyph(i == 0 ? "arrow.down" : "arrow.up", x, 226, 11, i == 0 ? blue : rgb(0xab84dd), .bold)
      line(label, x + 11, 226, 12, .medium, sub)
      if let rates { line(rateText(i == 0 ? rates.0 : rates.1), x - 5, 250, 17, .semibold, ink) }
    }
    if rates == nil { hint(app.networkText, 251) }
  }
  var quotaRows: [(String, Allowance.Window?)] { quotaRows(synced: app.quotaSync.reports) }
  private func quotaRows(synced: [String: Allowance]) -> [(String, Allowance.Window?)] {
    let reports = app.quotas(synced: synced)
    let values = Dictionary(uniqueKeysWithValues: reports)
    var rows = [(String, Allowance.Window?)]()
    let linked = Set(app.syncSelection.map(\.tool))
    let sources = app.sources
    let extra = linked.filter { AIIcon.additional.contains($0) }.sorted()
    for key in AIUsage.providers
    where app.monitoringAI
      && (sources.contains(key) || synced[key] != nil || linked.contains(key)
        || (key == "Other" && (!extra.isEmpty || synced.keys.contains(where: { AIIcon.additional.contains($0) }))))
    {
      let name = Allowance.key(key)
      if key == "Other" {
        let named = reports.filter { AIIcon.additional.contains($0.0) }
        for (brand, windows) in named {
          for w in windows { rows.append((brand, w)) }
        }
        for brand in extra where values[brand] == nil { rows.append((brand, nil)) }
        if (!named.isEmpty || !extra.isEmpty) && values[name] == nil { continue }
      }
      if let windows = values[name] {
        for w in windows { rows.append((name, w)) }
      } else {
        rows.append((name, nil))
      }
    }
    return rows
  }
  private func drawTokens() {
    tile(.init(x: 20, y: 57, width: 304, height: 32), 9, rule)
    if nav.showLimits {
      line(tr("Tool / window", "도구 / 기간"), 20, 110, 12, .semibold, ink)
      line(tr("Updated", "최근 갱신"), 163, 110, 11, .medium, sub, 0.5)
      line(tr("Left", "잔여율"), 235, 110, 12, .medium, sub, 1)
      line(tr("Resets", "초기화"), 323, 110, 12, .medium, sub, 1)
      var y = 140.0
      let date = DateFormatter()
      date.dateFormat = "M/d HH:mm"
      let clock = DateFormatter()
      clock.dateFormat = "HH:mm"
      let synced = app.quotaSync.reports
      let rows = quotaRows(synced: synced)
      if rows.count > 8 {
        line(
          "\(nav.limitPage + 1) / \((rows.count + 7) / 8)", 172, bounds.height - 101, 12, .medium,
          sub, 0.5)
      }
      let linked = Set(app.syncSelection.map { Allowance.key($0.tool) })
      var suggestLink = false
      for (name, window) in rows.dropFirst(nav.limitPage * 8).prefix(8) {
        AIIcon.draw(
          app.quotaDisplayName(name), in: CGRect(x: 20, y: y - 7, width: 14, height: 14), tint: ink)
        let stamp = app.quotaTimestamp(name, synced: synced)
        if let stamp {
          let today = Calendar.current.isDateInToday(stamp)
          line((today ? clock : date).string(from: stamp), 163, y, today ? 11 : 10, .medium, sub, 0.5, 64)
        }
        if let w = window {
          let text =
            name == "Codex" && app.codexSharesPlan ? "GPT/Codex  " + w.label : name + "  " + w.label
          line(text, 39, y, measure(text, 12) > 92 ? 10 : 12, .medium, ink, 0, 92)
          meterBar(.init(x: 201, y: y + 8, width: 34, height: 3), Double(w.left) / 100, teal)
          line("\(w.left)%", 235, y - 2, 12, .semibold, teal, 1)
          line(date.string(from: w.reset), 323, y, 11, .medium, sub, 1)
        } else {
          line(name, 39, y, 12, .medium, ink, 0, 92)
          let reason = app.quotaNotice(name)
          if (name == "Claude" || name == "Codex") && !linked.contains(name) {
            suggestLink = true
          }
          line(reason, 323, y, stamp == nil ? 12 : 11, .medium, sub, 1, stamp == nil ? 188 : 126)
        }
        y += 30
      }
      if rows.isEmpty {
        hint(tr("No recent limits available.", "최근에 받은 한도 정보가 없어요."), 171)
        hint(
          tr(
            "Choose AI tools → Auto limits.", "AI 도구 연결 → 한도 연동을 선택하세요."),
          196)
      }
      let separateBalance = rows.contains { $0.0 == "DeepSeek" && $0.1 != nil }
      if separateBalance, let balance = app.quotaSync.balance {
        hint(tr("DeepSeek balance · ", "DeepSeek 잔액 · ") + balance, bounds.height - 68)
      } else if suggestLink {
        hint(tr("Connect an account in AI tools → Auto limits.", "AI 도구 연결 → 한도 연동에서 계정을 연결하세요."), bounds.height - 68)
      } else {
        hint(tr("Only limits reported in the last hour appear.", "최근 1시간 안에 도구가 알려 준 한도만 표시해요."), bounds.height - 68)
      }
      return
    }
    let flow = app.pulse
    let data =
      nav.period == 0 ? j.today : nav.period == 1 ? flow.minuteByProvider : flow.sessionByProvider
    let total = [j.newToday, flow.minute, flow.session][nav.period]
    line(UsagePulse.compact(total), 21, 119, 26, .bold, ink, 0, 189)
    line(tr("Cache excluded", "캐시 읽기 제외"), 323, 120, 11.5, .medium, sub, 1, 110)
    let keys = AIUsage.allProviders.filter {
      data[$0, default: 0] > 0 || (app.monitoringAI && app.sources.contains($0))
    }.sorted { data[$0, default: 0] > data[$1, default: 0] }
    if keys.isEmpty {
      hint(
        app.monitoringAI
          ? tr("Connect a tool to track tokens on this Mac.", "AI 도구를 연결하면 사용량이 여기에 표시돼요.")
          : tr("Choose AI tools to start tracking.", "AI 도구 연결에서 집계를 켤 수 있어요."), 197)
    }
    var x = 21.0
    tile(.init(x: x, y: 144, width: 302, height: 8), 3, rule)
    for key in keys {
      let share = 302 * Double(data[key] ?? 0) / Double(max(1, total))
      if share > 0 {
        tile(
          .init(x: x, y: 144, width: share, height: 8), min(2, share / 2), rgb(providerColor(key)))
      }
      x += share
    }
    let lines = keys.count > 4 ? 3 : 4
    for (i, key) in keys.prefix(lines).enumerated() {
      let y = 175.0 + Double(i) * (keys.count < 4 ? 34 : 28)
      tile(.init(x: 22, y: y - 4, width: 8, height: 8), 4, rgb(providerColor(key)))
      line(local(key), 40, y, 13, .medium, ink)
      let missing =
        app.usage[AIUsage.source(for: key, enabled: app.sources)]?.isWatching != true
        && data[key] == nil
      line(
        missing ? tr("Unavailable", "사용 불가") : UsagePulse.compact(data[key] ?? 0), 323, y, 13,
        .semibold,
        missing ? sub : ink, 1, 158)
    }
    if keys.count > 4 { line(tr("Show all tools  ›", "도구 전체 보기  ›"), 21, 259, 12, .semibold, teal) }
  }
}
