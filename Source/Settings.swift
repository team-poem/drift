import AppKit
import ServiceManagement

let species = ["Humpback", "Orca", "Sperm whale", "Beluga"]
extension SwiftWhale {
  @objc func options() {
    if settings == nil { settings = Settings(self) }
    settings?.show()
  }
}
final class Settings: NSObject, NSWindowDelegate {
  unowned let app: SwiftWhale
  let window = dialog("Drift  ·  Whale Settings", 488, 608)
  let preview = NSImageView(),
    login = NSButton(checkboxWithTitle: "Open Drift at login", target: nil, action: nil)
  let system = NSButton(title: "Open Login Items", target: nil, action: nil)
  var note: NSTextField!
  weak var speciesPicker: NSPopUpButton?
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
    preview.imageScaling = .scaleProportionallyUpOrDown
    root.addSubview(preview)
    let rows: [(String, String, [String], [Int])] = [
      ("Species", "species", species, [0, 1, 2, 3]),
      ("Color", "skin", ["Deep blue", "Jade", "Lilac", "Coral", "Glacier"], [0, 1, 2, 3, 4]),
      ("Size", "size", ["75%", "100%", "135%", "160%"], [75, 100, 135, 160]),
      ("Opacity", "alpha", ["55%", "72%", "88%", "100%"], [55, 72, 88, 100]),
      ("Little fish", "fish", ["While charging", "Always", "Never"], [0, 1, 2]),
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
    var y = 465.0
    for (title, key, values, tags) in rows {
      label(root, title, 29, y + 2, 160)
      let popup = NSPopUpButton(
        frame: CGRect(x: 207, y: y, width: 255, height: 27), pullsDown: false)
      popup.addItems(withTitles: values)
      for (i, item) in popup.itemArray.enumerated() {
        item.tag = tags[i]
        if key == "species" || key == "skin" {
          let image = thumbnail(key == "skin" ? i : 0, key == "species" ? i : 0)
          image.size = CGSize(width: 32, height: 17)
          item.image = image
        }
      }
      if key == "species" { speciesPicker = popup }
      popup.identifier = NSUserInterfaceItemIdentifier(key)
      popup.selectItem(withTag: key == "species" ? app.kind : app.prefs.integer(forKey: key))
      popup.target = self
      popup.action = #selector(change)
      root.addSubview(popup)
      y -= 30
    }
    y = 172
    for (title, key) in [
      ("Show CPU usage in the menu bar", "number"),
      ("Animate the menu bar whale’s tail", "animate"),
      ("Adjust swim speed to CPU usage and size to memory use", "react"),
    ] {
      let b = NSButton(checkboxWithTitle: title, target: self, action: #selector(change))
      b.frame = CGRect(x: 28, y: y, width: 440, height: 23)
      b.identifier = NSUserInterfaceItemIdentifier(key)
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
    let growth = NSButton(
      title: "Whale Journey…", target: app, action: #selector(SwiftWhale.openJourney))
    growth.frame = CGRect(x: 22, y: 13, width: 160, height: 32)
    root.addSubview(growth)
    let done = NSButton(title: "Done", target: window, action: #selector(NSWindow.performClose(_:)))
    done.keyEquivalent = "\r"
    done.frame = CGRect(x: 369, y: 13, width: 94, height: 32)
    root.addSubview(done)
  }
  func show() {
    updatePreview()
    refreshLogin()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func updatePreview() {
    speciesPicker?.selectItem(withTag: app.kind)
    preview.image = app.lookState.icon(skin: app.skin, kind: app.kind)
    let k = min(app.base, 1.58)
    preview.frame = CGRect(
      x: 244 - 56 * k, y: 553 - 30 * k, width: 112 * k, height: 60 * k)
  }
  func windowDidBecomeKey(_ notification: Notification) { refreshLogin() }
  func windowWillClose(_ notification: Notification) { app.settings = nil }
  @objc func change(_ c: NSButton) {
    guard let key = c.identifier?.rawValue else { return }
    let value = (c as? NSPopUpButton)?.selectedItem?.tag ?? c.state.rawValue
    if key == "species" && app.growing {
      app.journey.setSpecies(value)
      app.applyProfile()
    } else {
      app.prefs.set(value, forKey: key)
    }
    if key == "mode" { app.prefs.set(value != 0, forKey: "focus") }
    let lane = app.lane
    app.configure()
    app.depth = 47 * app.base + app.rest * 34
    if app.swimming && lane != app.lane && app.game != 3 {
      app.game = 0
      app.queued = 0
      app.sprayImage = nil
      app.resume(at: app.positionNow, time: now())
    }
    updatePreview()
    if key == "skin" { app.refreshJourney() }
    if key == "animate" || key == "number" {
      app.monitor()
      return
    }
    app.focus = 0
    app.keyAt = now()
    app.diving = 0
    if app.swimming {
      app.sample()
      if key == "size" { app.scale = app.target }
    } else if !app.paused {
      app.first = true
      app.restart(0.1)
    }
  }
  func refreshLogin() {
    let s = SMAppService.mainApp.status
    login.allowsMixedState = s == .requiresApproval
    login.state = s == .requiresApproval ? .mixed : s == .enabled ? .on : .off
    system.isHidden = s != .requiresApproval && s != .notFound
    switch s {
    case .enabled: note.stringValue = "Drift will appear in the menu bar next time you log in."
    case .requiresApproval: note.stringValue = "Allow Drift in System Settings to open it at login."
    case .notFound: note.stringValue = "If this doesn’t work, add Drift in Login Items."
    default: note.stringValue = "Open Drift when you log in to this Mac."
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
      alert.addButton(withTitle: "OK")
      alert.addButton(withTitle: "Open Login Items")
      if alert.runModal() == .alertSecondButtonReturn { openLogin() }
    }
  }
}
