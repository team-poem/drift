import AppKit
import IOKit.ps
import QuartzCore

func now() -> Double { CACurrentMediaTime() }

func bitmap(_ pixels: UnsafePointer<Pixel>) -> CGImage? {
  let bytes = Data(bytes: pixels, count: Int(W * H) * 4)
  guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
  return CGImage(
    width: Int(W), height: Int(H), bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Int(W) * 4,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: [
      .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
    ], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
}
func thumbnail(_ skin: Int, _ kind: Int) -> NSImage {
  let buffer = UnsafeMutablePointer<Pixel>.allocate(capacity: Int(W * H))
  defer { buffer.deallocate() }
  whale(buffer, -0.65, 0, -1, Int32(skin), 0, Int32(kind))
  return NSImage(cgImage: bitmap(buffer)!, size: CGSize(width: 112, height: 60))
}
func battery() -> (charging: Bool, level: Int, pluggedIn: Bool)? {
  guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
    let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
  else { return nil }
  for source in sources {
    guard
      let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
      d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
      let cap = d[kIOPSMaxCapacityKey] as? Double, cap > 0,
      let current = d[kIOPSCurrentCapacityKey] as? Double
    else { continue }
    let charging = d[kIOPSIsChargingKey] as? Bool ?? false
    let pluggedIn = charging || d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
    return (charging, Int(round(100 * current / cap)), pluggedIn)
  }
  return nil
}
struct MemoryReading {
  let used, wired, compressed: Double
}
func memoryUsed() -> Double? { memoryReading()?.used }
func memoryReading() -> MemoryReading? {
  let host = mach_host_self()
  defer { mach_port_deallocate(mach_task_self_, host) }
  var vm = vm_statistics64()
  var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
  let n = Int(count)
  let result = withUnsafeMutablePointer(to: &vm) { p in
    p.withMemoryRebound(to: integer_t.self, capacity: n) {
      host_statistics64(host, HOST_VM_INFO64, $0, &count)
    }
  }
  guard result == KERN_SUCCESS else { return nil }
  let page = Double(vm_kernel_page_size)
  let wired = Double(vm.wire_count) * page
  let compressed = Double(vm.compressor_page_count) * page
  return MemoryReading(
    used: Double(vm.active_count) * page + wired + compressed, wired: wired, compressed: compressed)
}
final class Surface: NSView {
  weak var app: SwiftWhale?
  let sprite = CALayer(), water = CALayer(), signature = CALayer(), follower = CALayer()
  let award = CALayer()
  private(set) var friends = [CALayer]()

  func position(_ item: CALayer, _ world: CGRect, in rect: CGRect, pitch: Double) {
    item.bounds = CGRect(origin: .zero, size: world.size)
    item.position = CGPoint(x: world.midX - rect.minX, y: world.midY - rect.minY)
    item.setAffineTransform(
      CGAffineTransform(rotationAngle: layer?.isGeometryFlipped == true ? -pitch : pitch))
  }

  func displayFriends(_ school: [GuideSwimmer], in rect: CGRect, transform: Alignment?) {
    while friends.count < school.count {
      let fish = CALayer()
      fish.magnificationFilter = .nearest
      fish.minificationFilter = .nearest
      layer?.insertSublayer(fish, below: sprite)
      friends.append(fish)
    }
    while friends.count > school.count { friends.removeLast().removeFromSuperlayer() }
    for (i, swimmer) in school.enumerated() {
      let world = transform.map { mapBox($0, swimmer.frame, true) } ?? swimmer.frame
      let fish = friends[i]
      position(fish, world, in: rect, pitch: swimmer.pitch)
      fish.contents = swimmer.sprite
    }
  }

  func clearEffects() {
    for effect in [signature, water, follower, award] { effect.contents = nil }
    for fish in friends { fish.contents = nil }
  }
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with e: NSEvent) { app?.handle(e) }
  override func mouseUp(with e: NSEvent) { app?.handle(e) }
  override func mouseDragged(with e: NSEvent) { app?.handle(e) }
}
enum OverlayRole {
  case swimmer, food, guide

  // Keep the cursor unobstructed. Reserve the two levels directly below it
  // so a new swimmer panel on a second display cannot cover a falling meal.
  var level: NSWindow.Level {
    let cursor = Int(CGWindowLevelForKey(.cursorWindow))
    switch self {
    case .swimmer: return NSWindow.Level(rawValue: cursor - 2)
    case .food: return NSWindow.Level(rawValue: cursor - 1)
    case .guide: return .floating
    }
  }
}

func floatingPanel(_ role: OverlayRole) -> NSPanel {
  let w = NSPanel(
    contentRect: CGRect(x: 0, y: 0, width: 112, height: 60),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
  w.isOpaque = false
  w.backgroundColor = .clear
  w.hasShadow = false
  w.ignoresMouseEvents = true
  w.hidesOnDeactivate = false
  w.level = role.level
  w.animationBehavior = .none
  // Screen and region captures should include the same artwork as the desktop.
  // Only the temporary display alignment guides are private.
  w.sharingType = role == .guide ? .none : .readOnly
  w.collectionBehavior =
    role == .guide
    ? [.moveToActiveSpace, .fullScreenNone, .ignoresCycle, .transient]
    : [
      .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
  w.becomesKeyOnlyIfNeeded = true
  return w
}
extension SwiftWhale {
  func panel(at i: Int, create: Bool) -> NSPanel? {
    if windows[i] == nil && create {
      let w = floatingPanel(.swimmer)
      let v = Surface(frame: w.contentView!.bounds)
      v.app = self
      v.layer = CALayer()
      v.wantsLayer = true
      v.layer?.masksToBounds = true
      for layer in [v.signature, v.sprite, v.water, v.follower] {
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        v.layer?.addSublayer(layer)
      }
      v.layer?.addSublayer(v.award)
      w.contentView = v
      windows[i] = w
    }
    return windows[i]
  }
  func registerPreferences(migration: (from: String, to: String)? = nil) {
    let keys = [
      "size", "alpha", "interval", "mode", "number", "animate", "pace", "focus", "direct", "react",
      "species", "skin", "fish", "lane", "paused", "bestScore", "lastScore",
    ]
    if let migration, !prefs.bool(forKey: "importedLocalPreferences") {
      let old = prefs.persistentDomain(forName: migration.from) ?? [:]
      let existing = prefs.persistentDomain(forName: migration.to) ?? [:]
      for (key, value) in old
      where existing[key] == nil
        && (keys.contains(key) || key.hasPrefix("alignment-v1-") || key.hasPrefix("alignment-v2-"))
      {
        prefs.set(value, forKey: key)
      }
      prefs.set(true, forKey: "importedLocalPreferences")
    }
    prefs.register(defaults: [
      "size": 100, "alpha": 88, "fish": 2, "interval": 0, "lane": Self.defaultLane,
      "mode": (prefs.object(forKey: "focus") as? Bool == false ? 0 : 1), "number": true,
      "animate": true, "pace": 100, "focus": true, "direct": true, "react": true,
    ])
  }
  func applicationWillTerminate(_ note: Notification) {
    claudeStatus.shutdown()
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    if let id = Bundle.main.bundleIdentifier, id == "com.team-poem.drift",
      !CommandLine.arguments.contains("--measure")
    {
      registerPreferences(migration: ("local.drift.pixelwhale", id))
    } else {
      registerPreferences()
    }
    DriftLanguage.load(prefs)
    growing = prefs.bool(forKey: "growthEnabled")
    partnerIndex = prefs.integer(forKey: "podPartner") - 1
    lookState = growthLook
    setupStatus()
    connectUsage()
    updates.changed = { [weak self] in
      guard let self else { return }
      self.settings?.refreshUpdates()
      self.updateBar()
      (self.popover?.contentViewController?.view as? DriftTabs)?.update()
    }
    #if !DRIFT_TEST
      if !CommandLine.arguments.contains("--measure") { updates.start() }
    #endif
    let ws = NSWorkspace.shared.notificationCenter
    for n in [
      NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.screensDidWakeNotification, NSWorkspace.willSleepNotification,
      NSWorkspace.didWakeNotification, NSWorkspace.sessionDidResignActiveNotification,
      NSWorkspace.sessionDidBecomeActiveNotification,
      NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
    ] { ws.addObserver(self, selector: #selector(change), name: n, object: nil) }
    NotificationCenter.default.addObserver(
      self, selector: #selector(change), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
      DistributedNotificationCenter.default().addObserver(
        self, selector: #selector(change), name: Notification.Name(name), object: nil)
    }
    paused = prefs.bool(forKey: "paused")
    monitor()
    restart(0.25)
    NotificationCenter.default.addObserver(
      self, selector: #selector(newDay), name: .NSCalendarDayChanged, object: nil)
    if CommandLine.arguments.contains("--align") { alignDisplays() }
    if CommandLine.arguments.contains("--measure") {
      Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.measure() }
    }
    #if DRIFT_TEST
      Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { _ in self.exercise() }
    #endif
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    recall()
    return false
  }
  @objc func change(_ n: Notification) {
    hoverCard?.hide()
    if n.name == NSWorkspace.activeSpaceDidChangeNotification {
      // Switching desktops is not a new swim. Never reset an in-flight meal,
      // the pending queue, or the sampling history just because focus moved.
      if aligning {
        calibration?.window.close()
        return
      }
      let wasDragging = dragging
      releasePointer()
      if wasDragging && swimming && !displays.isEmpty { resume(at: positionNow, time: now()) }
      return
    }
    if n.name == NSApplication.didChangeScreenParametersNotification && !aligning {
      queueScreenChange()
      return
    }
    calibration?.window.close()
    switch n.name {
    case NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification: sleeping = true
    case NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification:
      sleeping = false
      awake = true
    case Notification.Name("com.apple.screenIsLocked"),
      NSWorkspace.sessionDidResignActiveNotification:
      locked = true
    case Notification.Name("com.apple.screenIsUnlocked"),
      NSWorkspace.sessionDidBecomeActiveNotification:
      locked = false
    default: break
    }
    if sleeping || locked {
      glance = GlanceState()
      reaction = DriftReaction()
      reactionBubble = 0
    }
    if monitoringAI && !sleeping && !locked && [
      NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
      NSWorkspace.sessionDidBecomeActiveNotification, Notification.Name("com.apple.screenIsUnlocked"),
    ].contains(n.name) {
      quotaSync.afterWake { [weak self] in
        guard let self, !self.sleeping && !self.locked else { return }
        self.refreshLimits(afterWake: true)
      }
    }
    monitor()
    game = 0
    first = true
    restart(1.3)
  }
  func blocked() -> Bool {
    return NSScreen.screens.contains { screen in
      let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
      return CGDisplayIsInMirrorSet(id ?? CGMainDisplayID()) != 0
    }
  }
  func restart(_ delay: Double, displayInterrupted: Bool = false) {
    if displayInterrupted {
      if swimming && lane == 3 { interruptedSwim = currentAnchor() }
    } else {
      interruptedSwim = nil
    }
    // A hidden whale can have a new request queued. Never replay an interrupted game for XP.
    if swimming { game = 0 }
    bait.clear()
    ambientStop(&ambient)
    if nextIdlePlay == 0 { nextIdlePlay = now() + 60 }
    sprayImage = nil
    signatureImage = nil
    companionImage = nil
    if displayInterrupted || paused || sleeping || locked || aligning { resetParty() }
    ambientStop(&ambient)
    guideSwimmers.removeAll()
    if trick == 8 { lookState = growthLook }
    trick = 0
    clearTouch()
    timer?.invalidate()
    timer = nil
    for case let w? in windows where w.isVisible {
      w.orderOut(nil)
      (w.contentView as? Surface)?.clearEffects()
    }
    swimming = false
    guard !aligning && !paused && !sleeping && !locked else { return }
    timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
      self?.begin()
    }
    timer?.tolerance = min(delay * 0.1, 4)
  }
  // Lane and size affect the crossing anchor, even when no screen changed.
  // Never reload over edits being previewed in the calibration window.
  func refreshDisplayGuides() {
    guard !aligning, !displayLinks.isEmpty else { return }
    loadAlignment()
    if !chasing, let link = connection(screenIndex, next) { pass = link.passage(from: screenIndex) }
  }
  func configure() {
    let oldLane = lane
    let oldBase = base
    func int(_ key: String, _ allowed: ClosedRange<Int>) -> Int {
      min(allowed.upperBound, max(allowed.lowerBound, prefs.integer(forKey: key)))
    }
    showNumber = prefs.bool(forKey: "number")
    animate =
      prefs.bool(forKey: "animate") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    levelVisible = !prefs.bool(forKey: "hideLevel")
    showGains = !prefs.bool(forKey: "hideXP")
    tokenDisplay = prefs.object(forKey:"tokenDisplay")==nil ? 4 : int("tokenDisplay", 0...4)
    dropSetting = int("dropSetting", 0...3)
    metric = int("metric", 0...3)
    direct = prefs.bool(forKey: "direct")
    react = prefs.bool(forKey: "react")
    rate = Double(int("pace", 65...140)) / 100
    kind = growing ? journey.whale.species : int("species", 0...5)
    if kind != lastKind {
      buildMarks()
      lastKind = kind
    }
    skin = int("skin", 0...4)
    companions = int("fish", 0...2)
    lane = int("lane", 0...3)
    turnAtEdge = usesFixedPath && prefs.integer(forKey: "interval") == 0
    watchKeys = prefs.bool(forKey: "focus") && prefs.integer(forKey: "mode") != 0
    dim = prefs.integer(forKey: "mode") == 1
    base = Double(int("size", 75...160)) / 100 * lookState.width / 112
    opacity = Double(int("alpha", 1...100)) / 100
    if oldLane != lane || oldBase != base { refreshDisplayGuides() }
  }
  func desired() -> Double {
    let pace = react ? 12 + 92 * load : 23
    return rate * (lane == 3 ? max(26 / 1.12, pace) : pace)
  }
  func setNearbyLife(
    power: (charging: Bool, level: Int, pluggedIn: Bool)?, lowPower: Bool, reduceMotion: Bool
  ) {
    // Keep the original charging rule outside Growth. Desktop Macs can explore on mains.
    quietPod = reduceMotion
    let available = !lowPower && !reduceMotion
    school = available && (companions == 1 || (companions == 0 && power?.charging == true))
    habitatEnabled =
      available && (companions == 1 || (companions == 0 && power?.pluggedIn != false))
  }
  func sample() {
    setNearbyLife(
      power: battery(), lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
      reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    target = base
    if react, let bytes = memoryUsed() {
      let fraction = min(1, bytes / Double(ProcessInfo.processInfo.physicalMemory))
      if growing {
        if growthMode != 2 { target = base * (0.96 + 0.08 * fraction) }
      } else {
        target = base * (0.92 + 0.24 * fraction)
      }
    }
  }
}
struct Measurement { var index = 0, previous = 0.0, stamp = 0.0 }
extension SwiftWhale {
  func measure() {
    var vm = task_vm_info()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
    let n = Int(count)
    _ = withUnsafeMutablePointer(to: &vm) { p in
      p.withMemoryRebound(to: integer_t.self, capacity: n) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    let t = now()
    let cpu = Double(clock()) / Double(CLOCKS_PER_SEC)
    let m = measurement
    let usage = m.index == 0 ? Double.nan : 100 * (cpu - m.previous) / (t - m.stamp)
    let box = panel?.frame ?? .zero
    let line = String(
      format:
        "%.2f MiB footprint, %.2f%% CPU, visible=%d, timer=%g, clickThrough=%d, key=%d, size=%.0fx%.0f, system=%@\n",
      Double(vm.phys_footprint) / 1_048_576, usage, panel?.isVisible == true ? 1 : 0,
      timer?.timeInterval ?? 0, panel?.ignoresMouseEvents == true ? 1 : 0,
      panel?.isKeyWindow == true ? 1 : 0, box.width, box.height, status.button?.title ?? "")
    FileHandle.standardError.write(Data(line.utf8))
    measurement = Measurement(index: m.index + 1, previous: cpu, stamp: t)
    if measurement.index == 5 {
      paused = true
      restart(0)
    }
    if measurement.index == 9 { NSApp.terminate(nil) }
  }
}
