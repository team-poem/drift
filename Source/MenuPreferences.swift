import AppKit
import ServiceManagement

extension MenuSheet {
  func pick(
    _ id: String, _ values: [String], _ selected: Int, available: Int? = nil,
    _ action: (MenuSheet, Int) -> Void
  ) {
    guard let b = controls[id] else { return }
    let menu = NSMenu()
    menu.autoenablesItems = false
    for (i, value) in values.enumerated() {
      let item = menu.addItem(withTitle: value, action: nil, keyEquivalent: "")
      if id == "pin" {
        item.image = AIIcon.image(value.hasPrefix("✓ ") ? String(value.dropFirst(2)) : value)
      }
      item.state = i == selected ? .on : .off
      item.isEnabled = i < (available ?? values.count)
      item.tag = i
    }
    // Let AppKit track the menu so keyboard selection and cancellation work too.
    var picked: Int?
    let target = MenuChoice { picked = $0 }
    for item in menu.items {
      item.target = target
      item.action = #selector(MenuChoice.choose(_:))
    }
    _ = withExtendedLifetime(target) {
      menu.popUp(
        positioning: menu.item(withTag: selected),
        at: CGPoint(x: bounds.width - 203, y: b.frame.midY), in: self)
    }
    if let picked { action(self, picked) }
  }
  private func onOff(_ on: Bool) -> String { on ? tr("On", "켬") : tr("Off", "끔") }
  func settingRow(_ key: String, _ y: Double) {
    guard let choice = Settings.choices.first(where: { $0.key == key }) else { return }
    if key == "interval" && !app.usesFixedPath {
      row(key, local(choice.title), Settings.freeSwimNote, y, 34, arrow: "", enabled: false) { _ in
      }
      return
    }
    var labels = choice.values.map(local)
    var tags = choice.tags
    let value = key == "species" ? app.kind : app.prefs.integer(forKey: key)
    var selected = tags.firstIndex(of: value) ?? 0
    if key == "skin" && app.growing {
      for (i, dye) in ShopItem.colors.enumerated() where j.owns(dye) {
        if j.equipped(dye) { selected = tags.count }
        labels.append(local(dye.title))
        tags.append(i + 5)
      }
    }
    row(key, local(choice.title), labels[selected], y, 34, arrow: "chevron.down") { sheet in
      sheet.pick(key, labels, selected) { $0.app.changeSetting(key, tags[$1]) }
    }
  }
  private func barToggle(_ key: String, _ title: String, _ value: Bool, _ y: Double, _ tag: Int) {
    row(key, title, onOff(value), y, 32, arrow: "") { sheet in
      sheet.app.changeBar(tag)
    }
  }
  func preferenceControls() {
    switch route {
    case .settings:
      let count = NSScreen.screens.count
      let screens = tr(count == 1 ? "1 display" : "\(count) displays", "\(count)대 연결")
      row(
        "align", tr("Display alignment", "모니터 연결 높이"), screens, 79, 40, icon: "display.2",
        highlight: true
      ) {
        $0.app.popover?.close()
        $0.app.alignDisplays()
      }
      let metric =
        app.showNumber && app.pairedReadings
        ? "RAM + CPU"
        : app.showNumber ? ["CPU", tr("Memory", "메모리"), "↓", "↑"][app.metric] : onOff(false)
      let lane = Settings.choices.first(where: { $0.key == "lane" })!
      let path = local(lane.values[lane.tags.firstIndex(of: app.lane) ?? 0])
      let enabled = app.sources.count
      let connections = app.syncSelection.count
      let tools: String
      if !app.monitoringAI {
        tools = tr("Tracking off", "집계 꺼짐")
      } else if connections > 0 {
        tools = tr("\(enabled) local · \(connections) linked", "로컬 \(enabled) · 연동 \(connections)")
      } else {
        tools = tr("\(enabled) enabled", "\(enabled)개 사용 중")
      }
      let options: [(MenuPage, String, String)] = [
        (.motion, "water.waves", path),
        (
          .bar, "menubar.rectangle",
          metric
            + (app.tokenDisplay != 4 && app.levelVisible && app.growing
              ? tr(" · Level", " · 레벨") : "")
        ),
        (.sources, "cpu", tools), (.languages, "globe", DriftLanguage.korean ? "한국어" : "English"),
        (.general, "switch.2", tr("Login · Updates", "로그인 · 업데이트")),
      ]
      for (i, option) in options.enumerated() {
        row(
          String(describing: option.0), option.0.title, option.2, 119 + Double(i) * 36, 36,
          icon: option.1
        ) { $0.open(option.0) }
      }
      control("quit", tr("Quit Drift", "Drift 종료"), 17, 291, 310, 34, .button) { $0.app.quit() }
    case .languages:
      for (i, t) in ["한국어", "English"].enumerated() {
        let chosen = DriftLanguage.korean == (i == 0)
        row("language\(i)", t, "", 78 + 43 * Double(i), 42, arrow: chosen ? "checkmark" : "") {
          sheet in
          guard !chosen else { return }
          sheet.app.changeLanguage(korean: i == 0)
          if sheet.superview != nil { sheet.nav.reload() }
        }
      }
    case .motion:
      for (i, key) in ["lane", "pace", "mode"].enumerated() {
        settingRow(key, 75 + 40.0 * Double(i))
      }
      row("direct", tr("Pointer gestures", "포인터로 놀기"), onOff(app.direct), 195, 36, arrow: "") {
        $0.app.toggleDirect()
      }
      row("guide", MenuPage.guide.title, tr("Friends & nearby life", "동료와 주변 생물"), 240, 40, icon: "fish") {
        $0.open(.guide)
      }
      row("advanced", MenuPage.advanced.title, tr("Idle actions & timing", "쉴 때 동작과 대기 시간"),
          286, 40, icon: "slider.horizontal.3") { $0.open(.advanced) }
      link(tr("Recall", "불러오기")) {
        $0.app.popover?.close()
        $0.app.recall()
      }
    case .advanced:
      settingRow("interval", 77)
      row("react", tr("React to CPU and memory", "CPU와 메모리에 반응"), onOff(app.react),
          120, 40, arrow: "") { $0.app.changeSetting("react", $0.app.react ? 0 : 1) }
      barToggle("ambient", tr("Idle actions", "쉴 때 일상·고유 동작"), app.prefs.bool(forKey: "ambientPlay"), 163, 40)
      row("tail", tr("Animate menu icon", "메뉴 막대 아이콘 움직이기"), onOff(app.animate), 206, 40, arrow: "") {
        $0.app.changeSetting("animate", $0.app.animate ? 0 : 1)
      }
      let git = app.gitActivity
      row("gitFolder", tr("Git reactions", "Git 활동에 반응"),
          git.enabled ? tr("Disconnect", "연결 해제") : tr("Choose folder…", "폴더 선택…"),
          249, 40, arrow: "", highlight: git.enabled) { sheet in
        if !git.enabled {
          sheet.app.popover?.close()
          NSApp.activate(ignoringOtherApps: true)
        }
        git.selectFolder()
      }
    case .bar:
      let pins = app.pins
      let names = pins.map(Allowance.key)
      row(
        "pin", tr("Pin AI tools", "AI 고정"),
        names.isEmpty ? tr("Auto", "자동") : names.joined(separator: ", "), 157, 38,
        arrow: "chevron.down"
      ) { sheet in
        let keys = pins + sheet.app.quotaProviders.filter { !pins.contains($0) }
        let options =
          [tr("Automatic · recent first", "자동 · 최근 사용 순")]
          + keys.map { (pins.contains($0) ? "✓ " : "") + Allowance.key($0) }
        sheet.pick("pin", options, pins.isEmpty ? 0 : -1, available: pins.count == 2 ? 3 : nil) {
          s, i in
          if i == 0 {
            s.app.pins = []
          } else {
            let key = keys[i - 1]
            s.app.pins = pins.contains(key) ? pins.filter { $0 != key } : pins + [key]
          }
          s.app.changeBar(24)
        }
      }
      for (i, group) in app.barGroups.enumerated() {
        let key = ["metric", "usage", "drops"][i]
        let label = [group.name, tr("AI display", "AI 표시"), tr("Auto feed", "자동 먹이")][i]
        row(
          key, label, group.options[group.selected], [75.0, 116, 280][i], 38, arrow: "chevron.down"
        ) { sheet in
          sheet.pick(key, group.options, group.selected) { $0.app.changeBar(group.tag + $1) }
        }
      }
      barToggle(
        "level",
        app.tokenDisplay == 4 ? tr("Level in tooltip", "툴팁에 레벨 표시") : tr("Whale level", "고래 레벨"),
        app.levelVisible, 198, 0)
      barToggle("xp", tr("Show XP above whale", "고래 위에 XP 표시"), app.showGains, 239, 41)
    case .edit: editControls()
    case .general: generalControls()
    case .sources:
      if app.monitoringAI {
        link(tr("Auto limits", "한도 연동")) { sheet in
          let tools = QuotaSource.allCases
          let options =
            tools.map { source in
              (sheet.app.syncSelection.contains(source) ? "✓ " : "") + source.title + " · "
                + sheet.app.quotaSync.description(source)
            } + [
              tr("Refresh now", "지금 새로고침"),
              tr("Use ChatGPT icon for shared Codex plan", "Codex 공유 한도에 ChatGPT 아이콘 사용"),
            ]
          sheet.pick(
            "link", options, sheet.app.prefs.bool(forKey: "sharedChatGPT") ? tools.count + 1 : -1
          ) { s, index in
            if index < tools.count {
              s.app.toggleQuota(tools[index])
            } else if index == tools.count {
              s.app.refreshLimits()
            } else {
              s.app.prefs.set(!s.app.prefs.bool(forKey: "sharedChatGPT"), forKey: "sharedChatGPT")
              s.app.refreshJourney()
            }
          }
        }
      }
      for (i, key) in AIUsage.providers.enumerated() {
        let on = app.sources.contains(key)
        let name = key == "Other" ? tr("Other tools", "기타 도구") : local(key)
        let status = app.usage[key]?.link ?? .checking
        let value: String
        if !app.monitoringAI {
          value = tr("Paused", "일시 정지")
        } else if !on {
          value = onOff(false)
        } else if key == "Claude Code" || key == "Codex" {
          let quota = app.activeQuota(key, on: Date(), synced: app.quotaSync.reports)
          let label: String
          if let window = quota?.live(at: Date()).first {
            label = "\(window.left)%"
          } else if key == "Claude Code" {
            label = app.quotaNotice("Claude")
          } else {
            label = "—"
          }
          value = (status == .connected ? tr("Tokens", "집계 중") : status.title) + " · " + label
        } else {
          value = status.title
        }
        row(
          key, key == "Copilot" ? "Copilot · CLI / VS Code" : name, value, 63.5 + 31 * Double(i), 31,
          arrow: on ? "checkmark" : "", highlight: on && status == .connected, enabled: app.monitoringAI
        ) {
          $0.app.setSource(key, !on)
        }
      }
      control(
        "bridge", tr("Details", "연결 정보"), 17, 270, 100, 28, .button, enabled: app.monitoringAI
      ) { $0.app.showLog(4) }
      let monitor = app.monitorWhilePaused
      control(
        "monitorAI", (monitor ? "✓ " : "") + tr("Track without growth", "성장이 꺼져도 집계"),
        123, 270, 204, 28, monitor ? .accent : .button
      ) { $0.app.monitorWhilePaused = !monitor }
    default: break
    }
  }
  private func editControls() {
    if nameField == nil && app.growing {
      let field = NSTextField(string: w.name)
      field.frame = CGRect(x: 118, y: 59, width: 205, height: 24)
      field.setAccessibilityLabel(tr("Name", "이름"))
      field.lineBreakMode = .byTruncatingTail
      field.target = self
      field.action = #selector(saveName)
      addSubview(field)
      nameField = field
    }
    if !app.growing {
      row("growth", startTitle, "", 71, 34, arrow: "plus") { $0.startGrowth() }
    }
    for (i, key) in ["species", "skin", "size", "alpha"].enumerated() {
      settingRow(key, 105 + 34.0 * Double(i))
    }
    if app.growing {
      row(
        "sizeMode", tr("Growth size", "성장 방식"), local(displayModes[app.growthMode]), 241, 34,
        arrow: "chevron.down"
      ) { sheet in
        sheet.pick("sizeMode", displayModes.map(local), sheet.app.growthMode) {
          $0.app.prefs.set($1, forKey: "growthMode")
          $0.app.applyProfile()
        }
      }
      row("autoEvolve", tr("Auto-evolve", "자동 진화"), onOff(j.autoEvolve), 273, 30, arrow: "") {
        sheet in
        sheet.app.reward { $0.autoEvolve.toggle() }
      }
    }
    link(tr("More", "더 보기")) { sheet in
      sheet.app.showLog(0)
      if let field = sheet.nameField { sheet.app.logbook?.name?.stringValue = field.stringValue }
    }
    control("done", tr("Done", "완료"), 17, 291, 310, 34, .primary) { $0.saveName() }
  }
  @objc private func saveName() {
    if let field = nameField, app.growing {
      j.rename(field.stringValue)
      app.refreshJourney()
    }
    nav.back()
  }
  private func generalControls() {
    let status = SMAppService.mainApp.status
    let pending = status == .requiresApproval
    row(
      "login", tr("Open at login", "로그인 시 열기"),
      pending ? tr("Allow in Settings", "시스템 설정에서 허용") : onOff(status == .enabled), 78, 40,
      arrow: ""
    ) { sheet in
      let panel = sheet.app.settings ?? Settings(sheet.app)
      if pending {
        panel.openLogin()
        return
      }
      panel.login.state = status == .enabled ? .off : .on
      panel.changeLogin()
    }
    let u = app.updates
    row("auto", tr("Check automatically", "업데이트 자동 확인"), onOff(u.automatic), 119, 40, arrow: "") {
      $0.app.updates.setAutomatic(!$0.app.updates.automatic)
    }
    row("version", MenuPage.about.title, u.version, 160) { $0.open(.about) }
    row(
      "updates", u.available ?? tr("Updates", "업데이트 확인"), u.buttonTitle, 201, 40, arrow: "",
      enabled: !u.busy
    ) { $0.app.updates.perform() }
    control(
      "advanced", tr("All settings…", "전체 설정…"), 17, 277, 310, 38, .button,
      symbol: "slider.horizontal.3"
    ) {
      $0.app.popover?.close()
      $0.app.options()
    }
  }
  func drawPreferences() {
    switch route {
    case .settings: divider(286)
    case .languages:
      divider(99)
      hint(tr("Your whale’s name and progress stay the same.", "고래 이름과 진행 기록은 그대로 유지돼요."))
    case .motion: for y in [95.0, 135, 175, 217, 263] { divider(y) }
    case .advanced:
      for y in [98.0, 141, 184, 228] { divider(y) }
      let git = app.gitActivity
      if git.enabled {
        hint(git.available ? git.name : tr("Repository unavailable", "저장소를 찾을 수 없어요"), 287)
      } else {
        hint(tr("Pick a repository for commit and push reactions.",
                "저장소를 고르면 커밋과 푸시에 고래가 반응해요."), 287)
      }
      hint(tr("Idle actions vary by species.", "쉴 때는 종마다 고유한 동작을 보여줘요."), 307)
    case .edit:
      if app.growing { line(tr("Name", "이름"), 21, 71, 13, .medium, ink) }
      for i in 0..<6 { divider(88 + 34 * Double(i)) }
    case .sources:
      for i in 0..<6 { divider(79 + Double(i) * 31) }
      if app.monitoringAI && app.sources.contains("Claude Code") && !app.syncSelection.contains(.claude) {
        let text = app.claudeStatus.state == .unavailable
          ? tr("Claude settings unavailable. Checking local limits.", "Claude 설정에 접근할 수 없어 캐시만 확인해요.")
          : tr("Claude Code reports limits after a reply.", "Claude Code가 응답하면 한도를 자동으로 확인해요.")
        hint(text, 314)
        break
      }
      hint(
        app.monitoringAI
          ? tr("Token activity and remaining limits are separate.", "토큰 집계와 남은 한도는 별도로 확인해요.")
          : tr("Enable tracking to use AI tools without XP.", "집계를 켜면 XP 없이 AI 사용량을 확인할 수 있어요."), 314)
    case .general:
      for i in 0..<4 { divider(99 + 41 * Double(i)) }
      hint(app.updates.status, 244)
    case .bar: for y in [95.0, 136, 177, 218, 259] { divider(y) }
    default: break
    }
  }
}

private final class MenuChoice: NSObject {
  let action: (Int) -> Void
  init(_ action: @escaping (Int) -> Void) { self.action = action }
  @objc func choose(_ sender: NSMenuItem) { action(sender.tag) }
}
