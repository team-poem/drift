import AppKit
import QuartzCore
import ServiceManagement

final class SwiftWhale: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
  #if DRIFT_TEST
    let testDomain = "com.team-poem.drift.tests.\(UUID().uuidString)"
    let testHome = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    lazy var prefs = UserDefaults(suiteName: testDomain)!
  #else
    let prefs = UserDefaults.standard
  #endif
  lazy var journey = Journey(prefs: prefs)
  let updates = DriftUpdates()
  var partnerIndex = -1, evolutionSurfaced = false, orbitTarget = CGPoint.zero
  var visibleSlots: Int32 = 0, visitingFriends = [Int]()
  var party: SwimParty = {
    var group = SwimParty()
    group.seed = .random(in: 1...UInt32.max)
    return group
  }()
  var ocean = OceanSwim()
  var course = SwimCourse()
  var workArea = WorkArea()
  lazy var idleActions = prefs.bool(forKey: "ambientPlay")
  var socialSwim = SchoolCycle()
  var lastPointer: CGPoint?
  var pointerMovedAt = 0.0
  var lastInput = 0.0, restingCadence = false
  var resting: Bool { party.idle >= 300 && game == 0 && trick == 0 && !holding }
  func resetParty() {
    ocean = OceanSwim()
    course = SwimCourse()
    workArea = WorkArea()
    socialSwim = SchoolCycle()
    party = SwimParty()
    party.seed = .random(in: 1...UInt32.max)
    ambientStop(&ambient)
    lastInput = now()
  }
  var showHabitatLife = false, inputIdle = false, habitatEnabled = true
  var growing = false, pendingShow = false
  let quotaSync = QuotaSync()
  let claudeStatus = ClaudeStatusLink.forApplication()
  var quotaLogin: QuotaLogin?
  var clearingAccounts = Set<QuotaAccount>()
  var usage = [String: AIUsage]()
  var pulse = UsagePulse()
  let bait = Bait()
  var rewards = XPFeedback()
  var showGains = true
  var signatureImage: CGImage?
  var lastCPUValid = false, systemLoad = 0.0, userLoad = 0.0
  var received = 0.0, sent = 0.0
  var levelVisible = true, tokenDisplay = 4, dropSetting = 0, metric = 0
  var resultWasRing=false
  var resultWasHunt = false, bonusUntil = 0.0
  var nextIdlePlay = 0.0
  var ambient = AmbientCycle()
  var lastKind = -1
  var logbook: Logbook?
  var lookState = WhaleLook()
  var trick = 0, trickStart = 0.0, sparkUntil = 0.0
  var guideSwimmers = [GuideSwimmer]()
  var companionImage: CGImage?, companionBox = CGRect.zero, companionAt = 0.0
  var companionPose = Swimming(), companionPhase = -1.3
  var companionPitch = 0.0, companionTime = 0.0, quietPod = false
  var companionFacing = false, song: NSSound?
  var status: NSStatusItem!
  var marks = [NSImage]()
  var stackedMarks = [NSImage]()
  var stackKey = ""
  lazy var gitActivity = GitActivity(prefs: prefs)
  var glance = GlanceState()
  var reaction = DriftReaction()
  var reactionBubble = 0.0
  var hoverCard: BarHover?
  var marksShowUpdate = false
  var panel: NSPanel?
  var windows = [NSPanel?]()
  var timer: Timer?, meter: Timer?
  var screenTimer: Timer?
  var screenBurst = ScreenBurst()
  var interruptedSwim: SwimAnchor?
  var layout = [NSScreen](), physical = [Display](), displays = [Display]()
  var countScreens: Int { displays.count }
  var visits = [Int](), serial = 0, screenIndex = 0, priorScreen = -1, next = -1
  var chaseLink: DisplayTransfer?
  var displayLinks = [DisplayLink](), selectedLink = 0
  var sea = CGRect.zero, pass = Passage(), alignment = Alignment()
  var path = Array(repeating: CGPoint.zero, count: 4), gateDelta = CGPoint.zero
  var turnDrift = 0.0
  var pathU = 1.0, roamAngle = 0.0, gateStage = 0, localLegs = 0, destination = -1
  var aligning = false, hasAlignment = false, guideY = 0.0, range = 0.0
  var calibration: Calibration?, settings: Settings?, popover: NSPopover?
  weak var summaryItem: NSMenuItem?, networkItem: NSMenuItem?, clockItem: NSMenuItem?,
    chart: HistoryView?
  var history = [(time: Double, value: Double)](), traffic = Traffic()
  var load = 0.0, barPhase = 0.0, barLast = 0.0, nextCPU = 0.0
  var primed = false, highCadence = false, react = true, animate = true, showNumber = true
  var locked = false, sleeping = false, paused = false, awake = false, first = true,
    swimming = false
  var right = Bool.random(), entering = false, watchKeys = true, dim = true, school = false
  var start = 0.0, last = 0.0, keyAt = 0.0, readAt = 0.0, focus = 0.0, diving = 0.0, breath = 0.0
  var scale = 1.0, base = 1.0, rate = 1.0, speed = 0.0, opacity = 0.88, attenuation = 1.0,
    target = 1.0
  var depth = 0.0, rest = 0.0, phase = 0.0, pitch = 0.0, travel = 0.0, length = 0.0, x = 0.0
  static let defaultLane = 3  // Free swim
  var lane = SwiftWhale.defaultLane
  var kind = 0, skin = 0, companions = 0, game = 0, queued = 0, score = 0
  var bodyMask = [UInt8](repeating: 0, count: Int(W * H))
  var dashboardPress: (point: CGPoint, lastDown: Double)?
  var touch = Gesture(), direct = true, holding = false, dragging = false, doubleTap = false,
    quick = false
  var positionNow = CGPoint.zero, pressed = CGPoint.zero, grabbed = CGPoint.zero,
    returnFrom = CGPoint.zero
  var playStart = 0.0, clickDue = 0.0, hoverUntil = 0.0, loveUntil = 0.0, returnStart = 0.0,
    returnDuration = 1.0
  var look = 0.0, turnSign = 1.0, jumpHeight = 0.0, impactPoint = CGPoint.zero, impactSet = false
  var chaseDrive = 0.0, chaseReach = 0.0
  var pursuit = CGPoint.zero
  var lastCatch = CGPoint.zero, resultUntil = 0.0, chaseX = 0.0, chaseY = 0.0, heartUntil = 0.0
  var deadline = 0.0, finished = 0.0, focusMinutes = 25
  var sprayImage: CGImage?, sprayRect = CGRect.zero, spriteImage: CGImage?
  let pixels = UnsafeMutablePointer<Pixel>.allocate(capacity: Int(W * H))
  deinit { pixels.deallocate() }
  var measurement = Measurement()
  var turnAtEdge = true
  var swimmingPose = Swimming()
  func mark(at index: Int32) -> NSImage { (stackedMarks.isEmpty ? marks : stackedMarks)[Int(index)] }
  func resetHistory() {
    history.removeAll(keepingCapacity: true)
    traffic = Traffic()
  }

  private var previous = [UInt32](repeating: 0, count: 4)
  private func repeating(_ seconds: Double, _ action: Selector, tolerance: Double) -> Timer {
    let t = Timer(
      timeInterval: seconds, target: self, selector: action, userInfo: nil, repeats: true)
    t.tolerance = tolerance
    RunLoop.main.add(t, forMode: .common)
    return t
  }
  var needsHighCadence: Bool { game != 0 || trick != 0 || ambient.active != 0 || swimmingPose.turning || returnStart != 0
      || abs(swimmingPose.slope) > (highCadence ? 0.12 : 0.22) }
  @objc func setCadence(_ fast: Bool) {
    highCadence = needsHighCadence
    let low =
      ProcessInfo.processInfo.isLowPowerModeEnabled
      || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    restingCadence = resting
    let fps: Double = resting ? (low ? 10 : 15) : highCadence ? (low ? 30 : 60) : fast ? (low ? 18 : 45) : (low ? 10 : 30)
    if timer?.isValid == true && timer?.timeInterval == 1 / fps { return }
    timer?.invalidate()
    timer = repeating(1 / fps, #selector(frame(_:)), tolerance: highCadence ? 0.0005 : 0.002)
  }
  @objc func monitor() {
    meter?.invalidate()
    meter = nil
    primed = false
    resetHistory()
    nextCPU = 0
    barLast = CACurrentMediaTime()
    guard !sleeping && !locked else { return }
    configure()
    tick(nil)
    meter = repeating(animate ? 0.333333 : 1, #selector(tick(_:)), tolerance: animate ? 0.025 : 0.1)
  }
  @objc func tick(_ sender: Timer!) {
    let t = CACurrentMediaTime()
    guard swimming || t >= nextCPU else { return }
    if t >= nextCPU {
      nextCPU = t + 0.94
      sampleCPU()
    }
    barPhase = (barPhase + (t - barLast) * (1.2 + 4.2 * load)).truncatingRemainder(
      dividingBy: 2 * .pi)
    barLast = t
    let image = mark(at: animate ? Int32(barPhase * 6 / .pi) % 12 : 0)
    if status.button?.image !== image { status.button?.image = image }
  }
  @objc func sampleCPU() {
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    var info = host_cpu_load_info()
    var count = mach_msg_type_number_t(
      MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
    let capacity = Int(count)
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard result == KERN_SUCCESS else {
      recordLoad(false)
      return
    }
    var total = 0.0
    var idle = 0.0
    var kernel = 0.0
    withUnsafeBytes(of: info.cpu_ticks) { bytes in
      for (i, value) in bytes.bindMemory(to: UInt32.self).enumerated() {
        let diff = Double(value &- previous[i])
        previous[i] = value
        total += diff
        if i == CPU_STATE_IDLE { idle = diff }
        if i == CPU_STATE_SYSTEM { kernel = diff }
      }
    }
    let valid = primed && total > 0
    if valid {
      load = min(1, max(0, 1 - idle / total))
      systemLoad = kernel / total
      userLoad = max(0, load - systemLoad)
    }
    primed = true
    recordLoad(valid)
  }
  @objc func frame(_ sender: Timer!) { advance() }
  @objc func present(_ box: NSRect, alpha: Double) { render(box, alpha: alpha) }
}
#if DRIFT_TEST
  if CommandLine.arguments.contains("--verify-quota-sessions") {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    NSApp.finishLaunching()
    Task { @MainActor in
      await QuotaFixture.verify()
      exit(0)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(35))
    exit(1)
  }
  if CommandLine.arguments.contains("--verify-copilot-limit") {
    let verifier = SwiftWhale()
    verifier.growing = true
    verifier.quotaSync.configure([.github]) {
      guard verifier.quotas.first?.0 == "Copilot" else { exit(1) }
      verifier.quotaSync.configure([]) {}
      precondition(verifier.quotas.isEmpty && verifier.pulse.session == 0)
      print("Live Copilot quota appeared, then cleared on disconnect without awarding tokens.")
      exit(0)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(20))
    exit(1)
  }
  if CommandLine.arguments.contains("--verify-overlays") {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    NSApp.finishLaunching()
    SwiftWhale().verifyOverlays(orderWindows: true)
    exit(0)
  }
  if CommandLine.arguments.contains("--verify-popover") {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    SwiftWhale().verifyPopoverLayout()
    exit(0)
  }
  if CommandLine.arguments.contains("--verify-map") {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    SwiftWhale().verifyMap()
    exit(0)
  }
#endif
if CommandLine.arguments.dropFirst().first == "--agent-state" {
  #if DRIFT_TEST
    guard let path = ProcessInfo.processInfo.environment["DRIFT_TEST_STATUS_HOME"] else { exit(64) }
    let home = URL(fileURLWithPath: path)
  #else
    let home = FileManager.default.homeDirectoryForCurrentUser
  #endif
  do { try AIUsage.recordActivity(Array(CommandLine.arguments.dropFirst(2)), home: home) }
  catch { exit(64) }
  exit(0)
} else if CommandLine.arguments.dropFirst().first == "--record-limit" {
  do {try Allowance.record(Array(CommandLine.arguments.dropFirst(2)),home:FileManager.default.homeDirectoryForCurrentUser)} catch {exit(64)}
  exit(0)
} else if let mode = CommandLine.arguments.dropFirst().first,
  mode == "--claude-limits" || mode == "--claude-statusline" {
  #if DRIFT_TEST
    guard let path = ProcessInfo.processInfo.environment["DRIFT_TEST_STATUS_HOME"] else { exit(64) }
    let home = URL(fileURLWithPath: path)
  #else
    let home = FileManager.default.homeDirectoryForCurrentUser
  #endif
  let forward = mode == "--claude-statusline"
  if forward { signal(SIGPIPE, SIG_IGN) }
  exit(Allowance.receiveStatusLine(forward: forward, home: home))
} else if CommandLine.arguments.dropFirst().first == "--record-usage" {
  let arguments = Array(CommandLine.arguments.dropFirst(2))
  if arguments == ["--help"] || arguments == ["-h"] {
    print(UsageBridge.help)
    exit(0)
  }
  do {
    try UsageBridge.append(arguments, home: FileManager.default.homeDirectoryForCurrentUser)
  } catch UsageBridge.BridgeError.invalidArguments {
    FileHandle.standardError.write(Data((UsageBridge.help + "\n").utf8))
    exit(64)
  } catch {
    FileHandle.standardError.write(Data("Could not append to the Drift usage file.\n".utf8))
    exit(1)
  }
} else if CommandLine.arguments.contains("--login-status") {
  print(SMAppService.mainApp.status.rawValue)
} else {
  let app = NSApplication.shared
  let delegate = SwiftWhale()
  app.delegate = delegate
  withExtendedLifetime(delegate) { app.run() }
}
