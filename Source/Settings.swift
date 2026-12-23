import AppKit
import ServiceManagement

let species = ["Humpback", "Orca", "Sperm whale", "Beluga", "Great white", "Whale shark"]
extension SwiftWhale {
  @objc func options() {
    if settings == nil { settings = Settings(self) }
    settings?.show()
  }
}
final class Settings: NSObject, NSWindowDelegate {
  unowned let app: SwiftWhale
  static var freeSwimNote: String { tr("Off in Free swim", "자유 유영 중에는 적용 안 함") }
  private let crossingNote = NSTextField(labelWithString: Settings.freeSwimNote)
  static let choices: [(title: String, key: String, values: [String], tags: [Int])] = [
    ("Species", "species", species, Array(species.indices)),
    ("Color", "skin", ["Natural", "Jade", "Lilac", "Coral", "Glacier"], [0, 1, 2, 3, 4]),
    ("Size", "size", ["75%", "100%", "135%", "160%"], [75, 100, 135, 160]),
    ("Opacity", "alpha", ["55%", "72%", "88%", "100%"], [55, 72, 88, 100]),
    ("Nearby life", "fish", ["While charging", "Always", "Never"], [0, 1, 2]),
    ("Swim path", "lane", ["Bottom", "Near the bottom", "Top", "Free swim"], [0, 1, 2, 3]),
    ("Base speed", "pace", ["Slow  ×0.65", "Normal  ×1", "Fast  ×1.4"], [65, 100, 140]),
    (
      "After crossing", "interval",
      [
        "Turn back", "Rest for 10 seconds", "Rest for a minute", "Rest for 3 minutes",
        "Rest for 10 minutes",
      ], [0, 10, 65, 180, 600]
    ),
    ("While typing", "mode", ["Keep swimming", "Fade", "Dive"], [0, 1, 2]),
  ]
  let window = dialog(tr("Drift  ·  Settings", "Drift  ·  설정"), 488, 662)
  let check = NSButton(title: "", target: nil, action: nil)
  let automatic = NSButton(
    checkboxWithTitle: tr("Automatically check for updates", "업데이트 자동 확인"), target: nil, action: nil
  )
  var updateNote: NSTextField!
  let languagePicker = NSPopUpButton(
    frame: CGRect(x: 239, y: 23, width: 182, height: 29), pullsDown: false)
  let preview = NSImageView(),
    login = NSButton(
      checkboxWithTitle: tr("Open Drift at login", "로그인 시 Drift 열기"), target: nil, action: nil)
  let system = NSButton(title: tr("Open Login Items", "로그인 항목 열기"), target: nil, action: nil)
  var note: NSTextField!
  weak var speciesPicker: NSPopUpButton?
  weak var colorPicker: NSPopUpButton?
  private var previewKind = -1
  weak var numberToggle: NSButton?
  init(_ app: SwiftWhale) {
    self.app = app
    super.init()
    window.delegate = self
    let root = window.contentView!
    let sky = NSView(frame: CGRect(x: 22, y: 504, width: 444, height: 98))
    sky.wantsLayer = true
    sky.layer?.backgroundColor = NSColor(srgbRed: 0.07, green: 0.24, blue: 0.34, alpha: 1).cgColor
    sky.layer?.cornerRadius = 12
    root.addSubview(sky)
    let lang = label(sky, "Language  ·  언어", 244, 55, 174)
    lang.textColor = .white
    lang.font = .systemFont(ofSize: 12, weight: .semibold)
    languagePicker.setAccessibilityLabel(lang.stringValue)
    languagePicker.addItems(withTitles: ["English", "한국어"])
    languagePicker.selectItem(at: DriftLanguage.korean ? 1 : 0)
    languagePicker.target = self
    languagePicker.action = #selector(changeLanguage)
    sky.addSubview(languagePicker)
    preview.imageScaling = .scaleProportionallyUpOrDown
    root.addSubview(preview)
    let rows = Self.choices
    var y = 465.0
    for (title, key, values, tags) in rows {
      label(root, local(title), 29, y + 2, 160)
      let popup = NSPopUpButton(
        frame: CGRect(x: 207, y: y, width: 255, height: 27), pullsDown: false)
      popup.addItems(withTitles: values.map(local))
      for (i, item) in popup.itemArray.enumerated() {
        item.tag = tags[i]
        if key == "species" {
          let image = thumbnail(0, i)
          image.size = CGSize(width: 32, height: 17)
          item.image = image
        }
      }
      if key == "species" { speciesPicker = popup }
      if key == "skin" { colorPicker = popup }
      popup.identifier = NSUserInterfaceItemIdentifier(key)
      if key == "interval" {
        crossingNote.frame = CGRect(x: 214, y: y + 2, width: 245, height: 20)
        crossingNote.textColor = .secondaryLabelColor
        root.addSubview(crossingNote)
      }
      syncPopup(popup, key: key)
      popup.target = self
      popup.action = #selector(change)
      root.addSubview(popup)
      y -= 30
    }
    y = 172
    for (title, key) in [
      (tr("Show the selected system reading in the menu bar", "메뉴 막대에 선택한 시스템 수치 표시"), "number"),
      (tr("Animate the menu bar whale’s tail", "메뉴 막대 고래의 꼬리 움직이기"), "animate"),
      (
        tr(
          "Adjust swim speed to CPU usage and size to memory use",
          "CPU 사용량에 따라 속도, 메모리 사용량에 따라 크기 조절"), "react"
      ),
    ] {
      let b = NSButton(checkboxWithTitle: title, target: self, action: #selector(change))
      b.frame = CGRect(x: 28, y: y, width: 440, height: 23)
      b.identifier = NSUserInterfaceItemIdentifier(key)
      if key == "number" { numberToggle = b }
      b.state = app.prefs.bool(forKey: key) ? .on : .off
      root.addSubview(b)
      y -= 26
    }
    login.frame = CGRect(x: 28, y: 86, width: 270, height: 23)
    login.target = self
    login.action = #selector(changeLogin)
    root.addSubview(login)
    system.frame = CGRect(x: 310, y: 82, width: 154, height: 30)
    system.target = self
    system.action = #selector(openLogin)
    root.addSubview(system)
    note = label(root, "", 29, 61, 440)
    note.font = .systemFont(ofSize: 11)
    note.textColor = .secondaryLabelColor
    for view in root.subviews { view.frame.origin.y += 54 }
    automatic.frame = CGRect(x: 28, y: 81, width: 260, height: 23)
    automatic.target = self
    automatic.action = #selector(changeAutomatic)
    automatic.toolTip = tr(
      "Check at launch and hourly. Opening the dashboard checks again after 10 minutes.",
      "앱을 시작할 때와 이후 1시간마다 확인합니다. 마지막 확인 후 10분이 지나면 요약 화면을 열 때도 확인합니다.")
    root.addSubview(automatic)
    check.frame = CGRect(x: 292, y: 77, width: 172, height: 31)
    check.target = self
    check.action = #selector(updateNow)
    root.addSubview(check)
    updateNote = label(root, "", 29, 56, 436)
    updateNote.font = .systemFont(ofSize: 11)
    refreshUpdates()
    let growth = NSButton(
      title: tr("Journey…", "여정…"), target: app, action: #selector(SwiftWhale.openJourney)
    )
    growth.frame = CGRect(x: 15, y: 13, width: 96, height: 32)
    root.addSubview(growth)
    let bar = NSButton(
      title: tr("Menu bar…", "메뉴 막대…"), target: app,
      action: #selector(SwiftWhale.barOptions))
    bar.frame = CGRect(x: 111, y: 13, width: 109, height: 32)
    let align = NSButton(
      title: tr("Display alignment…", "모니터 연결 높이…"), target: app,
      action: #selector(SwiftWhale.alignDisplays))
    align.frame = CGRect(x: 220, y: 13, width: 158, height: 32)
    root.addSubview(align)
    root.addSubview(bar)
    let done = NSButton(
      title: tr("Done", "완료"), target: window, action: #selector(NSWindow.performClose(_:)))
    done.keyEquivalent = "\r"
    done.frame = CGRect(x: 378, y: 13, width: 91, height: 32)
    root.addSubview(done)
  }
  @objc func changeLanguage() {
    app.changeLanguage(korean: languagePicker.indexOfSelectedItem == 1)
  }
  @objc private func changeAutomatic() {
    app.updates.setAutomatic(automatic.state == .on)
    refreshUpdates()
  }
  @objc private func updateNow() { app.updates.perform() }
  func refreshUpdates() {
    let updates = app.updates
    automatic.state = updates.automatic ? .on : .off
    check.title = updates.buttonTitle
    check.isEnabled = !updates.busy
    updateNote.stringValue = "Drift \(updates.version)  ·  \(updates.status)"
    updateNote.textColor = updates.detail == nil ? .secondaryLabelColor : .systemOrange
    updateNote.toolTip = updates.detail
  }
  func show() {
    refreshUpdates()
    updatePreview()
    refreshLogin()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func updatePreview() {
    if previewKind != app.kind, let colorPicker {
      for item in colorPicker.itemArray where item.tag < 5 {
        let image = thumbnail(item.tag, app.kind)
        image.size = CGSize(width: 32, height: 17)
        item.image = image
      }
      previewKind = app.kind
    }
    if let colorPicker {
      while colorPicker.numberOfItems > 5 { colorPicker.removeItem(at: 5) }
      colorPicker.selectItem(withTag: app.skin)
      if app.growing {
        for (index, dye) in ShopItem.colors.enumerated() where app.journey.owns(dye) {
          colorPicker.addItem(withTitle: local(dye.title) + tr("  ·  Shop", "  ·  상점"))
          let item = colorPicker.lastItem!
          item.tag = 5 + index
          let image = app.shopPreview(hat: nil, dye: dye)
          image.size = CGSize(width: 32, height: 17)
          item.image = image
          if app.journey.equipped(dye) { colorPicker.select(item) }
        }
      }
    }
    speciesPicker?.selectItem(withTag: app.kind)
    numberToggle?.state = app.showNumber ? .on : .off
    preview.image = app.lookState.icon(skin: app.skin, kind: app.kind)
    let k = min(app.base, 1.58)
    preview.frame = CGRect(
      x: 138 - 56 * k, y: 607 - 30 * k, width: 112 * k, height: 60 * k)
  }
  func windowDidBecomeKey(_ notification: Notification) { refreshLogin() }
  func windowWillClose(_ notification: Notification) { app.settings = nil }
  @objc func change(_ c: NSButton) {
    guard let key = c.identifier?.rawValue else { return }
    let value = (c as? NSPopUpButton)?.selectedItem?.tag ?? c.state.rawValue
    app.changeSetting(key, value)
  }
  private func syncPopup(_ popup: NSPopUpButton, key: String) {
    if key == "interval" {
      popup.isEnabled = app.usesFixedPath
      popup.isHidden = !app.usesFixedPath
      crossingNote.isHidden = app.usesFixedPath
    }
    popup.selectItem(withTag: key == "species" ? app.kind : app.prefs.integer(forKey: key))
  }
  func syncChoices() {
    for case let b as NSButton in window.contentView!.subviews {
      guard let key = b.identifier?.rawValue else { continue }
      if let popup = b as? NSPopUpButton {
        syncPopup(popup, key: key)
      } else if ["animate", "react", "number"].contains(key) {
        b.state = app.prefs.bool(forKey: key) ? .on : .off
      }
    }
    updatePreview()
  }
  func refreshLogin() {
    let s = SMAppService.mainApp.status
    login.allowsMixedState = s == .requiresApproval
    login.state = s == .requiresApproval ? .mixed : s == .enabled ? .on : .off
    system.isHidden = s != .requiresApproval && s != .notFound
    switch s {
    case .enabled:
      note.stringValue = tr(
        "Drift will appear in the menu bar next time you log in.", "다음에 로그인하면 메뉴 막대에 Drift가 표시됩니다.")
    case .requiresApproval:
      note.stringValue = tr(
        "Allow Drift in System Settings to open it at login.", "로그인할 때 열려면 시스템 설정에서 Drift를 허용하세요.")
    case .notFound:
      note.stringValue = tr(
        "If this doesn’t work, add Drift in Login Items.", "자동으로 열리지 않으면 로그인 항목에 Drift를 추가하세요.")
    default:
      note.stringValue = tr(
        "Open Drift when you log in to this Mac.", "이 Mac에 로그인할 때 Drift를 실행합니다.")
    }
  }
  @objc func openLogin() { SMAppService.openSystemSettingsLoginItems() }
  @objc func changeLogin() {
    let enable = login.state == .on
    defer { refreshLogin() }
    do {
      if enable {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      if SMAppService.mainApp.status == .requiresApproval { return }
      let alert = NSAlert(error: error)
      alert.addButton(withTitle: tr("OK", "확인"))
      alert.addButton(withTitle: tr("Open Login Items", "로그인 항목 열기"))
      if alert.runModal() == .alertSecondButtonReturn { openLogin() }
    }
  }
}

extension SwiftWhale {
  func changeLanguage(korean: Bool) {
    guard korean != DriftLanguage.korean else { return }
    DriftLanguage.setKorean(korean, prefs: prefs)
    // Rebuild open controls without restarting the simulation or dropping an unfinished name.
    if let book = logbook {
      let new = Logbook(self)
      new.tabs.selectedSegment = book.page
      new.previewRoute = book.previewRoute
      new.previewStage = book.previewStage
      new.build()
      if let name = book.name { new.name?.stringValue = name.stringValue }
      if let adoption = book.adoption { new.adoption?.stringValue = adoption.stringValue }
      if let index = book.speciesList?.indexOfSelectedItem, index >= 0 {
        new.speciesList?.selectItem(at: index)
      }
      new.window.setFrameOrigin(book.window.frame.origin)
      if book.window.isVisible { new.window.orderFront(nil) }
      book.window.delegate = nil
      book.window.close()
      logbook = new
    }
    if let vc = popover?.contentViewController, let old = vc.view as? DriftTabs {
      old.reload()
    }
    if let window = settings?.window {
      let fresh = Settings(self)
      fresh.window.setFrameOrigin(window.frame.origin)
      settings = fresh
      fresh.updatePreview()
      fresh.refreshLogin()
      if window.isVisible { fresh.window.makeKeyAndOrderFront(nil) }
      window.delegate = nil
      window.close()
    }
    updateBar()
  }
  func changeSetting(_ key: String, _ value: Int) {
    if key == "skin" && growing {
      if value >= 5 {
        guard ShopItem.colors.indices.contains(value - 5) else { return }
        let dye = ShopItem.colors[value - 5]
        if journey.owns(dye) && !journey.equipped(dye) { shopUse(dye) }
        return
      }
      let marking = journey.harbor[Int(SeaSkin)]
      if marking > 0 { journey.order(Int32(marking-1)) }
      if let dye = journey.dye { shopUse(dye) }
      if marking > 0 { lookState = growthLook }
    }
    if key == "species" && growing {
      journey.setSpecies(value)
      applyProfile()
    } else {
      prefs.set(value, forKey: key)
    }
    if key == "mode" { prefs.set(value != 0, forKey: "focus") }
    if key == "species" && !growing { cancelPlay() }
    let oldLane = lane
    configure()
    depth = 47 * base + rest * 34
    if swimming && oldLane != lane && !chasing && !aligning {
      game = 0
      queued = 0
      sprayImage = nil
      resume(at: positionNow, time: now())
    }
    settings?.syncChoices()
    if key == "skin" { refreshJourney() }
    if key == "animate" || key == "number" {
      monitor()
      return
    }
    focus = 0
    keyAt = now()
    diving = 0
    if swimming {
      if key == "size" && game == 0 && !holding && !aligning {
        resume(at: positionNow, time: now())
      }
      sample()
      if key == "size" { scale = target }
    } else if !paused {
      first = true
      restart(0.1)
    }
  }
}
