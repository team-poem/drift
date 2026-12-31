import CoreServices
import Foundation

/// New usage only. File events and a metadata sweep share one serial reader.
final class AIUsage {
  static let providers = allProviders
  static let allProviders = [
    "Claude Code", "Codex", "Gemini CLI", "Cursor", "OpenCode", "Copilot", "Other",
  ]
  static func source(for provider: String, enabled: Set<String>) -> String {
    if ["OpenCode", "Copilot"].contains(provider), !enabled.contains(provider) { return "Other" }
    return provider
  }

  static func detail(_ provider: String) -> String {
    switch provider {
    case "Claude Code": return "Local Claude Code sessions"
    case "Codex": return "Local Codex sessions"
    case "Gemini CLI": return "Saved Gemini CLI chats with token counts"
    case "Cursor": return "Cursor IDE · Local counts may be unavailable"
    case "OpenCode": return "OpenCode · Local message database"
    case "Copilot": return "Copilot CLI and VS Code Chat · Saved token counts"
    default: return "Optional bridge for tools that report usage to Drift"
    }
  }

  typealias Receive = (String, Int, Int) -> Void
  private var observed = DriftActivity()
  var activity: Int { Int(driftActivityAt(&observed, Date().timeIntervalSince1970)) }
  func activitySummary(at date: Date) -> DriftActivitySummary {
    driftActivitySummary(&observed, date.timeIntervalSince1970)
  }
  private static let activityKeys = [
    "Claude Code": "claude", "Codex": "codex", "Gemini CLI": "gemini", "Cursor": "cursor",
    "OpenCode": "opencode", "Copilot": "copilot", "Other": "other",
  ]
  fileprivate static func activityFile(_ home: URL, provider: String) -> URL? {
    guard let key = activityKeys[provider] else { return nil }
    return home.appendingPathComponent("Library/Application Support/Drift/\(key)-activity.json")
  }
  static func recordActivity(_ args: [String], home: URL) throws {
    guard args.count == 2, let provider = activityKeys.first(where: { $0.value == args[0] })?.key,
      !args[1].utf8.contains(0), driftHookActivity(args[1]) >= 0,
      let file = activityFile(home, provider: provider)
    else { throw UsageBridge.BridgeError.invalidArguments }
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try JSONSerialization.data(withJSONObject: [
      "state": args[1], "timestamp": Date().timeIntervalSince1970,
    ])
    try data.write(to: file, options: .atomic)
  }
  var allowance: Allowance?
  private(set) var lastLimit: Date?
  var reports = [String: Allowance]()
  var onLinkChange: (() -> Void)?
  private(set) var link: UsageLink = .checking
  private var stream: FSEventStreamRef?
  private var fallback: DispatchSourceTimer?
  var isWatching: Bool { stream != nil || fallback != nil }
  private var reader: Reader?
  private var refreshing = false
  private var generation = 0
  private let queue = DispatchQueue(label: "com.team-poem.drift.usage", qos: .utility)
  private let home: URL
  private let env: [String: String]
  init(
    home: URL = FileManager.default.homeDirectoryForCurrentUser,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) {
    self.home = home
    self.env = environment.filter {
      [
        "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GEMINI_CLI_HOME", "COPILOT_HOME", "XDG_DATA_HOME",
        "OPENCODE_DATA_DIR",
      ].contains($0.key)
    }
  }

  // Only watch providers selected in Drift. ClaudeStatusLink owns the optional status line.
  func start(enabled: Set<String>, receive: @escaping Receive) {
    stop()
    let selected = enabled.intersection(Self.providers)
    guard !selected.isEmpty else { return }
    let token = generation
    let reader = Reader(home: home, env: env, enabled: selected) {
      [weak self] provider, fresh, cached in
      DispatchQueue.main.async { [weak self] in
        guard self?.generation == token else { return }
        receive(provider, fresh, cached)
      }
    }
    self.reader = reader
    reader.onActivity = { [weak self] events, changed in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token else { return }
        self.observed = events
        if changed { self.onLinkChange?() }
      }
    }
    reader.onReports = { [weak self] values in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token, self.reports != values else { return }
        self.reports = values
        self.onLinkChange?()
      }
    }
    reader.onQuota = { [weak self] value in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token, self.allowance != value else { return }
        if let value, !value.live(at: Date()).isEmpty { self.lastLimit = value.recorded }
        self.allowance = value
        self.onLinkChange?()
      }
    }
    link = .checking
    reader.report = { [weak self] state in
      DispatchQueue.main.async { [weak self] in
        guard self?.generation == token else { return }
        self?.link = state
        self?.onLinkChange?()
      }
    }
    // A writer can keep its JSONL descriptor open for an entire conversation.
    // File events alone can then arrive minutes after the token records.
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(400))
    timer.setEventHandler { autoreleasepool { reader.poll() } }
    fallback = timer
    timer.resume()
    guard !reader.watchPaths.isEmpty else { return }
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(reader).toOpaque(),
      retain: { p in
        _ = Unmanaged<Reader>.fromOpaque(p!).retain()
        return p
      },
      release: { p in Unmanaged<Reader>.fromOpaque(p!).release() }, copyDescription: nil)
    let flags = FSEventStreamCreateFlags(
      kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
    let observer = FSEventStreamCreate(
      nil,
      { _, info, _, raw, _, _ in
        guard let info else { return }
        let reader = Unmanaged<Reader>.fromOpaque(info).takeUnretainedValue()
        let paths = unsafeBitCast(raw, to: NSArray.self) as? [String] ?? []
        for path in Set(paths) { autoreleasepool { reader.changed(path) } }
      }, &context, reader.watchPaths as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1, flags)
    guard let observer else { return }
    FSEventStreamSetDispatchQueue(observer, queue)
    if FSEventStreamStart(observer) {
      stream = observer
    } else {
      FSEventStreamInvalidate(observer)
      FSEventStreamRelease(observer)
    }
  }

  func refreshLimits() {
    guard let reader, !refreshing else { return }
    refreshing = true
    let token = generation
    queue.async { [weak self, weak reader] in
      autoreleasepool { reader?.refreshLimits() }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token else { return }
        self.refreshing = false
      }
    }
  }

  func stop() {
    refreshing = false
    reader = nil
    generation += 1
    observed = DriftActivity()
    allowance = nil
    lastLimit = nil
    reports.removeAll()
    fallback?.cancel()
    fallback = nil
    guard let stream else { return }
    FSEventStreamStop(stream)
    FSEventStreamInvalidate(stream)
    FSEventStreamRelease(stream)
    self.stream = nil
  }
  deinit { stop() }
}

private typealias Record = [String: Any]

private struct Count {
  var fresh = 0, cached = 0
  var positive: Bool { fresh > 0 || cached > 0 }
  func delta(_ old: Count) -> Count {
    Count(fresh: max(0, fresh - old.fresh), cached: max(0, cached - old.cached))
  }
  static func + (a: Count, b: Count) -> Count {
    Count(fresh: a.fresh + b.fresh, cached: a.cached + b.cached)
  }
}

private func tokens(_ record: Record, _ key: String) -> Int {
  guard let value = record[key] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
    value.doubleValue >= 0, value.doubleValue <= 1_000_000_000,
    value.doubleValue.rounded() == value.doubleValue
  else { return 0 }
  return value.intValue
}

private struct CursorState {
  let inode: UInt64
  var offset: UInt64
  var lastTotal: Count?
  var sessionHash: Int?
  var snapshotTip: (index: Int, id: Int)?
  var ignoringPartial = false
  var modified: Date?
}

private final class Reader {
  var onActivity: ((DriftActivity, Bool) -> Void)?
  private var events = DriftActivity()
  private var activityFile: URL?
  private var hookModified: Date?
  private var activityChanged = false
  private var lastActivity: Int32 = 0

  private func publishActivity(at now: Date) {
    let current = driftActivityAt(&events, now.timeIntervalSince1970)
    guard activityChanged || current != lastActivity else { return }
    onActivity?(events, current != lastActivity)
    lastActivity = current
    activityChanged = false
  }

  private func pollHook(at now: Date) {
    guard let file = activityFile,
      let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
      let modified = attrs[.modificationDate] as? Date, modified != hookModified,
      attrs[.type] as? FileAttributeType == .typeRegular, let size = attrs[.size] as? Int,
      (1...256).contains(size) else { return }
    let fd = open(file.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { return }
    let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? input.close() }
    guard let data = try? input.read(upToCount: 257), data.count == size else { return }
    hookModified = modified
    guard let row = try? JSONSerialization.jsonObject(with: data) as? Record,
      let stamp = row["timestamp"] as? Double, let name = row["state"] as? String,
      !name.utf8.contains(0) else { return }
    driftRecordActivity(&events, 0, driftHookActivity(name), 1, stamp, start.timeIntervalSince1970,
                        now.timeIntervalSince1970)
    activityChanged = true
  }

  private func observe(_ row: Record, _ source: String, _ cursor: CursorState, _ value: Count) {
    let type = row["type"] as? String ?? ""
    var session = cursor.sessionHash.map { UInt64(truncatingIfNeeded: $0) } ?? cursor.inode
    var event: Int32 = 0
    if source == "Codex", type == "event_msg",
      let payload = row["payload"] as? Record, let name = payload["type"] as? String {
      event = driftCodexActivity(name)
    } else if source == "Claude Code" {
      guard row["isSidechain"] as? Bool != true else { return }
      if let id = row["sessionId"] as? String, !id.isEmpty { session = UInt64(truncatingIfNeeded: id.hashValue) }
      let message = row["message"] as? Record
      if type == "assistant" && message == nil { return }
      let progress = row["data"] as? Record
      event = driftClaudeActivity(type, message?["stop_reason"] as? String ?? "",
                                  progress?["type"] as? String ?? "", row["notification_type"] as? String ?? "",
                                  row["isApiErrorMessage"] as? Bool == true ? 1 : 0)
    }
    if event == 0 && value.positive { event = 1 }
    guard event != 0, let iso = row["timestamp"] as? String,
      let date = withFraction.date(from: iso) ?? withoutFraction.date(from: iso), date >= start
    else { return }
    driftRecordActivity(&events, session, event, 0, date.timeIntervalSince1970, start.timeIntervalSince1970,
                        Date().timeIntervalSince1970)
    activityChanged = true
  }
  var onQuota: ((Allowance?) -> Void)?
  var onReports: (([String: Allowance]) -> Void)?
  private var reportFolder: URL?
  private var folderModified: Date?
  private var allowanceFile: URL?
  private var allowanceModified: Date?
  private var localAllowance: Allowance?
  private var publishedAllowance: Allowance?
  private var claudeCache: ClaudeUsageCache?
  private var newest = Date.distantPast
  @discardableResult private func quota(_ row: Record) -> Bool {
    guard let p = row["payload"] as? Record, p["type"] as? String == "token_count",
      let limits = p["rate_limits"] as? Record, let stamp = row["timestamp"] as? String,
      let date = withFraction.date(from: stamp) ?? withoutFraction.date(from: stamp),
      date >= newest, date.timeIntervalSinceNow <= 60, date.timeIntervalSinceNow > -3600,
      let value = Allowance(limits, date: date, codex: true), !value.live(at: Date()).isEmpty
    else { return false }
    newest = date
    onQuota?(value)
    return true
  }
  private func recentQuota(_ entry: URL) {
    let url = entry.resolvingSymlinksInPath()
    guard let root = roots["Codex"], url.path.hasPrefix(root + "/"),
      (try? entry.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
      let f = try? FileHandle(forReadingFrom: url)
    else { return }
    defer { try? f.close() }
    guard let fileSize = try? f.seekToEnd(), (try? f.seek(toOffset: fileSize - min(fileSize, 1_048_576))) != nil,
      let data = try? f.read(upToCount: 1_048_576)
    else { return }
    // Read backwards without splitting an entire megabyte into individual records.
    // Stop on the newest usable entry, including when two events share a timestamp.
    let needle = Data("rate_limits".utf8)
    let newline = Data([10])
    var end = data.endIndex
    while end > data.startIndex {
      let start = data.range(of: newline, options: .backwards, in: data.startIndex..<end)?.upperBound
        ?? data.startIndex
      if data.range(of: needle, in: start..<end) != nil,
        let row = try? JSONSerialization.jsonObject(with: data[start..<end]) as? Record, quota(row) { return }
      if start == data.startIndex { break }
      end = start - 1
    }
  }
  var report: ((UsageLink) -> Void)?
  private var status: UsageLink = .checking {
    didSet { if oldValue != status { report?(status) } }
  }
  private var stores = [String: AgentStoreReader]()
  private var codeStore: AgentStoreReader?
  private var cursorNative = false
  private var cursorBridge = false
  var roots = [String: String]()
  private var pendingClaudeProjects: URL?
  var bridges = [String: String]()
  private var files = [String: CursorState]()
  private var messageCounts = [Int: Count]()
  private var order = [Int]()
  private var eviction = 0
  private let start: Date
  private let receive: AIUsage.Receive
  private let withFraction = ISO8601DateFormatter()
  private let withoutFraction = ISO8601DateFormatter()
  private let maxBytes = 4 * 1024 * 1024

  var watchPaths: [String] {
    Array(
      Set(
        Array(roots.values)
          + bridges.values.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }))
  }

  init(
    home: URL, env: [String: String], enabled: Set<String>, start: Date = Date(),
    receive: @escaping AIUsage.Receive
  ) {
    if enabled.count == 1, let provider = enabled.first {
      activityFile = AIUsage.activityFile(home, provider: provider)
    }
    if enabled.count == 1, let provider = enabled.first, provider != "Codex" {
      allowanceFile = Allowance.file(home, provider)
      if provider == "Claude Code" {
        claudeCache = ClaudeUsageCache(file: ClaudePaths(home: home, env: env).cache)
      }
      if provider == "Other" { reportFolder = Allowance.reportFolder(home) }
    }
    self.start = start
    self.receive = receive
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let fm = FileManager.default
    for provider in enabled {
      if let store = AgentStoreReader(provider: provider, home: home, env: env) {
        stores[provider] = store
        if provider == "Copilot" {
          codeStore = AgentStoreReader(provider: "VS Code", home: home, env: env)
        }
        if provider != "Cursor" { continue }
      }
      let url: URL
      switch provider {
      case "Claude Code": url = home.appendingPathComponent(".claude/projects")
      case "Codex": url = home.appendingPathComponent(".codex/sessions")
      case "Gemini CLI": url = home.appendingPathComponent(".gemini/tmp")
      default:
        let folder = home.appendingPathComponent("Library/Application Support/Drift")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.resolvingSymlinksInPath().appendingPathComponent(
          provider == "Cursor" ? "cursor.jsonl" : "usage.jsonl")
        bridges[provider] = file.path
        if let meta = try? fm.attributesOfItem(atPath: file.path),
          let size = meta[.size] as? UInt64, let inode = meta[.systemFileNumber] as? UInt64
        {
          files[file.path] = CursorState(inode: inode, offset: size)
        }
        continue
      }
      let key =
        provider == "Codex"
        ? "CODEX_HOME" : provider == "Claude Code" ? "CLAUDE_CONFIG_DIR" : "GEMINI_CLI_HOME"
      let alternate = env[key].flatMap { path -> URL? in
        guard path.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: path).appendingPathComponent(
          provider == "Gemini CLI" ? ".gemini/tmp" : url.lastPathComponent)
      }
      let folder = alternate ?? url
      roots[provider] = folder.resolvingSymlinksInPath().path
      // Foundation can't resolve a linked Claude config directory until projects exists.
      if provider == "Claude Code", !fm.fileExists(atPath: folder.path) {
        pendingClaudeProjects = folder
      }
    }
  }

  private func qualifying(_ row: Record) -> Bool {
    guard let iso = row["timestamp"] as? String else { return false }
    guard let date = withFraction.date(from: iso) ?? withoutFraction.date(from: iso) else {
      return false
    }
    return date >= start
  }

  // Keep only hashed identifiers and counters. Claude streams can rewrite a message's usage.
  private func increment(_ value: Count, provider: String, id: Any?, include: Bool) -> Count {
    guard value.positive, let name = id as? String, !name.isEmpty else { return Count() }
    var h = Hasher()
    h.combine(provider)
    h.combine(name)
    let key = h.finalize()
    let prior = messageCounts[key] ?? Count()
    if messageCounts[key] == nil {
      if order.count < 4096 {
        order.append(key)
      } else {
        messageCounts.removeValue(forKey: order[eviction])
        order[eviction] = key
        eviction = (eviction + 1) % order.count
      }
    }
    let extra = value.delta(prior)
    messageCounts[key] = prior + extra
    return include ? extra : Count()
  }

  private func codex(_ record: Record) -> Count {
    let input = tokens(record, "input_tokens")
    let cached = min(input, tokens(record, "cached_input_tokens"))
    // Reasoning tokens are already included in the output.
    return Count(fresh: input - cached + tokens(record, "output_tokens"), cached: cached)
  }

  private func decode(_ row: Record, source: String, cursor: inout CursorState) -> Count {
    switch source {
    case "Codex":
      guard let payload = row["payload"] as? Record else { return Count() }
      if row["type"] as? String == "session_meta", let name = payload["id"] as? String {
        if let previous = cursor.sessionHash, previous != name.hashValue { cursor.lastTotal = nil }
        cursor.sessionHash = name.hashValue
        return Count()
      }
      guard payload["type"] as? String == "token_count",
        let info = payload["info"] as? Record, let total = info["total_token_usage"] as? Record
      else { return Count() }
      let current = codex(total)
      let previous = cursor.lastTotal
      guard current.positive else { return Count() }
      // Replaced session files can replay earlier cumulative values before the new tail.
      cursor.lastTotal = previous.map { $0 + current.delta($0) } ?? current
      guard qualifying(row) else { return Count() }
      if let previous {
        return current.delta(previous)
      }
      // An existing file may contain a large amount of history before our bounded tail.
      return (info["last_token_usage"] as? Record).map(codex) ?? Count()
    case "Claude Code":
      guard row["type"] as? String == "assistant", let message = row["message"] as? Record,
        let usage = message["usage"] as? Record
      else { return Count() }
      let fresh =
        tokens(usage, "input_tokens") + tokens(usage, "cache_creation_input_tokens")
        + tokens(usage, "output_tokens")
      let value = Count(fresh: fresh, cached: tokens(usage, "cache_read_input_tokens"))
      let id = (message["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
      return increment(
        value, provider: source, id: id ?? (row["requestId"] as? String), include: qualifying(row))
    case "Gemini CLI":
      if let messages = row["messages"] as? [Record] {
        // Gemini rewrites the whole conversation. Keep historical rows out of the
        // ID cache. For long append-only snapshots revisit the tail for revisions;
        // a replaced or shortened conversation starts from its own IDs.
        var start = 0
        if let tip = cursor.snapshotTip, messages.indices.contains(tip.index),
          (messages[tip.index]["id"] as? String)?.hashValue == tip.id
        {
          start = max(0, tip.index - 127)
        }
        cursor.snapshotTip = nil
        var extra = Count()
        for i in start..<messages.count {
          let message = messages[i]
          guard let id = message["id"] as? String,
            let count = geminiCount(message), qualifying(message)
          else { continue }
          cursor.snapshotTip = (i, id.hashValue)
          extra = extra + increment(count, provider: source, id: id, include: true)
        }
        return extra
      }
      return gemini(row)
    default:
      let input = tokens(row, "input")
      let cached = min(input, tokens(row, "cached"))
      let value = Count(fresh: input - cached + tokens(row, "output"), cached: cached)
      return increment(
        value, provider: source, id: row["id"], include: row["timestamp"] == nil || qualifying(row))
    }
  }

  private func geminiCount(_ message: Record) -> Count? {
    guard message["type"] as? String == "gemini", let usage = message["tokens"] as? Record else {
      return nil
    }
    let input = tokens(usage, "input")
    let cached = min(input, tokens(usage, "cached"))
    return Count(
      fresh: input - cached + tokens(usage, "output") + tokens(usage, "thoughts"), cached: cached)
  }
  private func gemini(_ message: Record) -> Count {
    guard let value = geminiCount(message) else { return Count() }
    return increment(value, provider: "Gemini CLI", id: message["id"], include: qualifying(message))
  }

  private var lastSweep: Date?
  private var activePaths = [String: Date]()

  // Re-check local snapshots without restarting token counters or replaying usage.
  func refreshLimits() {
    allowanceModified = .distantPast
    folderModified = .distantPast
    poll(rescan: true)
  }

  // Check a small set of recent files frequently. Older threads can resume in any
  // date folder, so periodically discover changes by mtime, without reading history.
  func poll(now: Date = Date(), rescan: Bool = false) {
    pollHook(at: now)
    defer { publishActivity(at: now) }
    if let file = allowanceFile {
      let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
      if rescan || modified != allowanceModified {
        allowanceModified = modified
        localAllowance = modified == nil ? nil : Allowance.read(file)
      }
      var selected = localAllowance
      if let cached = claudeCache?.read(at: now, force: rescan), !cached.live(at: now).isEmpty,
        selected?.live(at: now).isEmpty != false || cached.recorded > (selected?.recorded ?? .distantPast)
      {
        selected = cached
      }
      if selected != publishedAllowance || rescan {
        publishedAllowance = selected
        onQuota?(selected)
      }
    }
    // Atomic report replacements change the directory timestamp. Avoid polling every brand.
    if let folder = reportFolder {
      let modified = try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
      if modified != folderModified {
        folderModified = modified
        var reports = [String: Allowance]()
        if modified != nil {
          for name in AIIcon.additional {
            reports[name] = Allowance.read(folder.appendingPathComponent(name + ".json"))
          }
        }
        onReports?(reports)
      }
    }
    for (provider, store) in stores {
      if provider == "Cursor" && cursorBridge { continue }
      var (fresh, cached) = store.poll(since: start)
      var link = store.state
      if provider == "Copilot", let codeStore {
        let delta = codeStore.poll(since: start)
        fresh += delta.0
        cached += delta.1
        if link == .missing || codeStore.state == .connected
          || (link != .connected && codeStore.state == .waiting)
        {
          link = codeStore.state
        }
      }
      status = link
      if fresh > 0 || cached > 0 {
        if provider == "Cursor" { cursorNative = true }
        events.recent = now.timeIntervalSince1970
        activityChanged = true
        receive(provider, fresh, cached)
      }
    }
    if let folder = pendingClaudeProjects, FileManager.default.fileExists(atPath: folder.path) {
      roots["Claude Code"] = folder.resolvingSymlinksInPath().path
      pendingClaudeProjects = nil
      lastSweep = nil
    }
    if let folder = roots.values.first {
      let fm = FileManager.default
      if !fm.fileExists(atPath: folder) {
        status = .missing
      } else if !fm.isReadableFile(atPath: folder) {
        status = .unreadable
      } else if status != .connected {
        status = .waiting
      }
    } else if stores.isEmpty && status == .checking {
      status = .waiting
    }
    activePaths = activePaths.filter { now.timeIntervalSince($0.value) < 300 }
    var candidates = Set(activePaths.keys).union(bridges.values)
    let elapsed = lastSweep.map { now.timeIntervalSince($0) } ?? .infinity
    if rescan || elapsed < 0 || elapsed >= 20 {
      let recoverLimits = rescan || lastSweep == nil
      let since = min(now, lastSweep ?? start).addingTimeInterval(-2)
      lastSweep = now
      for (source, root) in roots {
        let folder = URL(fileURLWithPath: root)
        guard folder.resolvingSymlinksInPath().path == root,
          let entries = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { continue }
        var tails = [(Date, URL)]()
        for case let url as URL in entries {
          if source == "Gemini CLI" && !isGeminiChat(url) { continue }
          guard
            url.pathExtension == "jsonl" || (source == "Gemini CLI" && url.pathExtension == "json"),
            let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey])
              .contentModificationDate
          else { continue }
          if recoverLimits, source == "Codex", now.timeIntervalSince(modified) < 3600 {
            tails.append((modified, url))
            tails.sort { $0.0 > $1.0 }
            if tails.count > 12 { tails.removeLast() }
          }
          if modified >= since { candidates.insert(url.path) }
          if now.timeIntervalSince(modified) < 300 { activePaths[url.path] = modified }
        }
        for (_, url) in tails { autoreleasepool { recentQuota(url) } }
      }
    }
    for path in candidates {
      guard
        let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate]
          as? Date,
        modified >= start, modified != files[path]?.modified
      else { continue }
      changed(path)
    }
  }

  private func isGeminiChat(_ url: URL) -> Bool {
    url.lastPathComponent.hasPrefix("session-")
      && url.deletingLastPathComponent().lastPathComponent == "chats"
  }

  func changed(_ rawPath: String) {
    // FSEvents reports the physical /private/var path even when Foundation uses /var.
    let path = rawPath.hasPrefix("/private/var/") ? String(rawPath.dropFirst(8)) : rawPath
    let url = URL(fileURLWithPath: path)
    let snapshot = url.pathExtension == "json"
    guard snapshot || url.pathExtension == "jsonl" else { return }
    let source: String
    if let bridge = bridges.first(where: { $0.value == path }) {
      if bridge.key == "Cursor" && cursorNative { return }
      source = bridge.key
    } else if let root = roots.first(where: { path.hasPrefix($0.value + "/") }) {
      source = root.key
      if source == "Gemini CLI" {
        guard isGeminiChat(url) else { return }
      } else if snapshot {
        return
      }
    } else {
      return
    }
    guard url.resolvingSymlinksInPath().path == path,
      let attrs = try? FileManager.default.attributesOfItem(atPath: path),
      attrs[.type] as? FileAttributeType == .typeRegular,
      let size = attrs[.size] as? UInt64, let inode = attrs[.systemFileNumber] as? UInt64
    else { return }
    if files[path] == nil, source == "Codex", let root = roots[source],
      let old = files.first(where: { $0.value.inode == inode && $0.key.hasPrefix(root + "/") }),
      !FileManager.default.fileExists(atPath: old.key)
    {
      files[path] = files.removeValue(forKey: old.key)
    }
    var cursor = files[path] ?? CursorState(inode: inode, offset: 0)
    if cursor.inode != inode || cursor.offset > size || snapshot {
      cursor = CursorState(
        inode: inode, offset: 0, lastTotal: cursor.lastTotal,
        sessionHash: cursor.sessionHash, snapshotTip: cursor.snapshotTip)
    }
    if size == 0 {
      if files[path] != nil { files[path] = cursor }
      return
    }
    guard size > cursor.offset, !snapshot || size <= maxBytes else { return }
    if size - cursor.offset > maxBytes {
      cursor.offset = size - UInt64(maxBytes)
      cursor.ignoringPartial = true
    }
    guard let file = try? FileHandle(forReadingFrom: url) else { return }
    defer { try? file.close() }
    do { try file.seek(toOffset: cursor.offset) } catch { return }
    guard let data = try? file.read(upToCount: Int(size - cursor.offset)) else { return }
    // Coalesce a file update per tool, keeping the most recently active provider last.
    var totals = [String: Count]()
    var active = [String]()
    func accumulate(_ row: Record) {
      let provider = source == "Other" ? UsageBridge.sharedProvider(row["provider"]) : source
      if source == "Codex" { quota(row) }
      let value = decode(row, source: provider, cursor: &cursor)
      if source == "Codex" || source == "Claude Code" { observe(row, source, cursor, value) }
      guard value.positive else { return }
      totals[provider] = (totals[provider] ?? Count()) + value
      if active.last != provider {
        active.removeAll { $0 == provider }
        active.append(provider)
      }
    }
    if snapshot {
      guard let json = try? JSONSerialization.jsonObject(with: data) as? Record else { return }
      accumulate(json)
    } else {
      var startIndex = 0
      for i in data.indices where data[i] == 10 {
        defer { startIndex = i + 1 }
        if cursor.ignoringPartial {
          cursor.ignoringPartial = false
          continue
        }
        let line = data[startIndex..<i]
        if source == "Codex" && !Self.codexEvents.contains(where: { line.range(of: $0) != nil }) { continue }
        if source == "Claude Code" && !Self.claudeEvents.contains(where: { line.range(of: $0) != nil }) { continue }
        autoreleasepool {
          if let row = try? JSONSerialization.jsonObject(with: line) as? Record {
            accumulate(row)
          }
        }
      }
      cursor.offset += UInt64(startIndex)
    }
    if files.count >= 256 && files[path] == nil,
      let old = files.keys.first(where: { !bridges.values.contains($0) })
    {
      files[old] = nil
    }
    cursor.modified = attrs[.modificationDate] as? Date
    if let modified = cursor.modified { activePaths[path] = modified }
    files[path] = cursor
    if source != "Claude Code" && source != "Codex" && !active.isEmpty {
      events.recent = Date().timeIntervalSince1970
      activityChanged = true
    }
    publishActivity(at: Date())
    for provider in active {
      if let total = totals[provider] {
        if source == "Cursor" { cursorBridge = true }
        status = bridges[source] != nil ? .bridge : .connected
        receive(provider, total.fresh, total.cached)
      }
    }
  }
  private static let codexEvents = ["event_msg", "token_count", "session_meta"].map { Data("\"\($0)\"".utf8) }
  private static let claudeEvents = ["assistant", "progress", "notification", "permission_request"]
    .map { Data("\"\($0)\"".utf8) }
}

#if DRIFT_TEST
  extension AIUsage {
    static func selfTest() {
      let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: home) }
      UsagePulse.selfTest()
      var sums = [String: Count]()
      var callbacks = [String]()
      func write(_ url: URL, _ line: String, _ append: Bool = false) {
        try! FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = Data(line.utf8)
        if append {
          let h = try! FileHandle(forWritingTo: url)
          _ = try! h.seekToEnd()
          try! h.write(contentsOf: bytes)
          try! h.close()
        } else {
          try! bytes.write(to: url)
        }
      }
      let sample = home.appendingPathComponent("quota-test").resolvingSymlinksInPath()
      let limitFile = sample.appendingPathComponent(".codex/sessions/current.jsonl")
      let now = Date()
      do {
        let user = sample.appendingPathComponent("activity")
        let file = user.appendingPathComponent(".codex/sessions/live.jsonl")
        let reader = Reader(home: user, env: [:], enabled: ["Codex"], start: now.addingTimeInterval(-7)) {
          _,_,_ in preconditionFailure("State must never award tokens")
        }
        var state: Int32 = 0
        reader.onActivity = { events, _ in
          var copy = events
          state = driftActivityAt(&copy, now.timeIntervalSince1970)
        }
        func event(_ type: String, _ seconds: Double) {
          let iso = ISO8601DateFormatter().string(from: now.addingTimeInterval(seconds))
          let line = #"{"type":"event_msg","timestamp":"\#(iso)","payload":{"type":"\#(type)"}}"#
          write(file, line + "\n", FileManager.default.fileExists(atPath: file.path))
          reader.changed(file.path)
        }
        event("task_complete", -10)
        precondition(state == 0)
        event("task_started", -6)
        precondition(state == 2)
        event("exec_approval_request", -5)
        event("turn_aborted", -6)
        precondition(state == 3)
        event("task_complete", -3)
        precondition(state == 4)
        event("turn_aborted", -2)
        precondition(state == 5)
        precondition((try? recordActivity(["../x", "approval"], home: user)) == nil)
        precondition((try? recordActivity(["claude", "foo"], home: user)) == nil)
        precondition(Set(activityKeys.keys) == Set(allProviders))
        try! recordActivity(["codex", "approval"], home: user)
        reader.poll()
        precondition(state == 3)
        try! recordActivity(["codex", "clear"], home: user)
        reader.poll()
        precondition(state == 0)
        let claude = Reader(home: user, env: [:], enabled: ["Claude Code"], start: now.addingTimeInterval(-5)) {
          _,_,_ in preconditionFailure("State must never award tokens")
        }
        claude.onActivity = reader.onActivity
        let log = user.appendingPathComponent(".claude/projects/test/live.jsonl")
        let iso = ISO8601DateFormatter().string(from: now)
        let prompt = #"{"type":"assistant","timestamp":"\#(iso)","message":{"stop_reason":"tool_use"}}"#
        write(log, prompt + "\n")
        claude.changed(log.path)
        precondition(state == 1)
        write(log, prompt.replacingOccurrences(of: "tool_use", with: "end_turn") + "\n", true)
        claude.changed(log.path)
        precondition(state == 4)
        var signals = DriftActivity()
        driftRecordActivity(&signals, 1, 3, 0, 100, 95, 100)
        driftRecordActivity(&signals, 2, 4, 0, 101, 95, 101)
        driftRecordActivity(&signals, 3, 2, 0, 102, 95, 102)
        driftRecordActivity(&signals, 4, 2, 0, 103, 95, 103)
        driftRecordActivity(&signals, 4, 2, 0, 104, 95, 104)
        let active = driftActivitySummary(&signals, 111)
        precondition(active.approvals == 1 && active.working == 2 && active.completed == 101)
        driftRecordActivity(&signals, 3, 1, 0, 170, 95, 170)
        driftRecordActivity(&signals, 3, 1, 0, 185, 95, 185)
        let ongoing = driftActivitySummary(&signals, 200)
        precondition(ongoing.state == 3 && ongoing.approvals == 1 && ongoing.working == 1)
        precondition(driftActivitySummary(&signals, 275).working == 0 && driftActivityAt(&signals, 281) == 0)
        precondition(driftActivitySummary(&signals, 281).completed == 101)
        driftRecordActivity(&signals, 0, 0, 1, 282, 95, 282)
        precondition(driftActivitySummary(&signals, 282).completed == 0)
        print("Agent activity, hook validation, concurrent sessions and expiry passed.")
      }
      let stamp = ISO8601DateFormatter().string(from: now.addingTimeInterval(-10))
      let resets = Int(now.timeIntervalSince1970) + 120
      let row: [String: Any] = [
        "timestamp": stamp,
        "payload": [
          "type": "token_count",
          "rate_limits": [
            "limit_id": "codex",
            "primary": ["used_percent": 45, "window_minutes": 300, "resets_at": resets],
          ],
        ],
      ]
      write(
        limitFile,
        String(data: try! JSONSerialization.data(withJSONObject: row), encoding: .utf8)! + "\n")
      // The last valid reading wins when events share a timestamp.
      let prefix = #"{"timestamp":"\#(stamp)","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":"#
      write(limitFile, prefix + #"35,"resets_at":\#(resets)}}}}"# + "\n", true)
      write(limitFile, prefix + #"89,"resets_at":\#(resets - 125)}}}}"# + "\n", true)
      // Recent large tool output can place the last quota beyond the previous 256 KiB tail.
      write(limitFile, String(repeating: " ", count: 300_000) + "\n", true)
      let testReader = Reader(home: sample, env: [:], enabled: ["Codex"]) { _, _, _ in
        preconditionFailure("Replayed tokens")
      }
      var limit: Allowance?
      testReader.onQuota = { limit = $0 }
      testReader.poll()
      precondition(
        limit?.live(at: now).first?.left == 65 && limit?.windows.first?.minutes == 0
          && limit?.live(at: now.addingTimeInterval(130)).isEmpty == true)
      limit = nil
      testReader.refreshLimits()
      precondition(limit?.live(at: now).first?.left == 65)
      let other = Reader(home: sample, env: [:], enabled: ["Other"]) { _, _, _ in
        preconditionFailure("A limit report cannot grant XP")
      }
      var reports = [String: Allowance]()
      other.onReports = { reports = $0 }
      for name in ["deepseek", "Qwen", "gpt", "Grok"] {
        try! Allowance.record([name, "300", "73", String(resets)], home: sample, now: now)
      }
      other.poll()
      precondition(reports.keys.sorted() == ["ChatGPT", "DeepSeek", "Grok", "Qwen"])
      precondition(reports["DeepSeek"]?.live(at: now).first?.left == 73)
      precondition((try? Allowance.record(["../gpt", "300", "12", String(resets)], home: sample)) == nil)
      let sampleClaude: [String: Any] = [
        "session_id": "private",
        "rate_limits": [
          "five_hour": ["used_percentage": 100, "resets_at": resets],
          "seven_day": ["used_percentage": 15, "resets_at": resets + 10000],
        ],
      ]
      try! Allowance.capture(JSONSerialization.data(withJSONObject: sampleClaude), home: sample)
      let saved = try! Data(contentsOf: Allowance.file(sample))
      precondition(saved.range(of: Data("private".utf8)) == nil)
      let claudeReader = Reader(home: sample, env: [:], enabled: ["Claude Code"]) { _, _, _ in
        preconditionFailure()
      }
      claudeReader.onQuota = { limit = $0 }
      claudeReader.poll()
      precondition(
        limit?.live(at: now).map(\.left) == [0, 85]
          && limit?.live(at: now.addingTimeInterval(3700)).isEmpty == true)
      precondition(
        Allowance(
          ["primary": ["used_percent": -1, "resets_at": resets, "window_minutes": 300]], date: now)
          == nil)
      let startup = Data(#"{"session_id":"other","context_window":{"current_usage":null}}"#.utf8)
      try! Allowance.capture(startup, home: sample)
      let retained = try! Data(contentsOf: Allowance.file(sample))
      precondition(retained == saved)
      try! Allowance.capture(Data(#"{"rate_limits":{}}"#.utf8), home: sample)
      claudeReader.refreshLimits()
      precondition(limit?.live(at: now).map(\.left) == [0, 85])
      try! FileManager.default.removeItem(at: Allowance.file(sample))
      claudeReader.refreshLimits()
      precondition(limit == nil)
      let bridge = home.appendingPathComponent("Library/Application Support/Drift/usage.jsonl")
      write(bridge, "{\"id\":\"old\",\"input\":99999}\n")
      let observer = Reader(
        home: home, env: [:], enabled: Set(providers),
        start: Date(timeIntervalSince1970: 1_735_689_600)
      ) { name, fresh, cached in
        sums[name] = sums[name, default: Count()] + Count(fresh: fresh, cached: cached)
        callbacks.append(name)
      }
      let claude = home.appendingPathComponent(".claude/projects/demo/demo.jsonl")
      let gemini = home.appendingPathComponent(".gemini/tmp/demo/chats/session-demo.json")
      let codex = home.appendingPathComponent(".codex/sessions/2026/12/01/session.jsonl")
      let old = "2024-01-01T00:00:00.000Z"
      let new = "2026-01-01T00:00:00.000Z"
      func anthropic(_ date: String, _ id: String, _ out: Int) -> String {
        "{\"timestamp\":\"\(date)\",\"type\":\"assistant\",\"message\":{\"id\":\"\(id)\",\"usage\":{\"input_tokens\":100,\"cache_creation_input_tokens\":20,\"cache_read_input_tokens\":300,\"output_tokens\":\(out)}}}\n"
      }
      func openAI(_ date: String, _ input: Int, _ cached: Int, _ output: Int) -> String {
        "{\"timestamp\":\"\(date)\",\"payload\":{\"type\":\"token_count\",\"info\":{\"total_token_usage\":{\"input_tokens\":\(input),\"cached_input_tokens\":\(cached),\"output_tokens\":\(output),\"reasoning_output_tokens\":50}}}}\n"
      }
      do {
        let test = sample.appendingPathComponent("claude-only")
        let file = test.appendingPathComponent(".claude/projects/고래/one.jsonl")
        write(file, anthropic(old, "past", 30))
        var delta = Count()
        var state = UsageLink.checking
        let reader = Reader(home: test, env: [:], enabled: ["Claude Code"],
          start: Date(timeIntervalSince1970: 1_735_689_600)) { name, fresh, cached in
          precondition(name == "Claude Code")
          delta = delta + Count(fresh: fresh, cached: cached)
        }
        reader.report = { state = $0 }
        reader.poll()
        precondition(state == .waiting && !delta.positive)
        let created = file.deletingLastPathComponent().appendingPathComponent("second.jsonl")
        write(created, anthropic(new, "ok", 1))
        reader.refreshLimits()
        precondition(state == .connected && delta.fresh == 121 && delta.cached == 300)
        reader.changed(created.path)
        precondition(delta.fresh == 121)
        let revised = #"{"type":"assistant","timestamp":"\#(new)","message":{"id":null,"usage":{"output_tokens":4}},"requestId":"rq"}"# + "\n"
        let empty = revised.replacingOccurrences(of: "null", with: "\"\"")
          .replacingOccurrences(of: "rq", with: "another")
        write(created, revised + revised + empty + empty, true)
        reader.changed(created.path)
        reader.refreshLimits()
        precondition(delta.fresh == 129)
      }
      do {
        let test = sample.appendingPathComponent("linked-config")
        let config = test.appendingPathComponent("profile")
        try! FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
        try! FileManager.default.createSymbolicLink(
          at: test.appendingPathComponent(".claude"), withDestinationURL: config)
        var tokens = 0
        let reader = Reader(home: test, env: [:], enabled: ["Claude Code"],
          start: Date(timeIntervalSince1970: 1_735_689_600)) { _, fresh, _ in tokens += fresh }
        reader.poll()
        write(config.appendingPathComponent("projects/demo/first.jsonl"), anthropic(new, "a", 2))
        reader.poll()
        reader.refreshLimits()
        precondition(tokens == 122)
      }
      write(claude, anthropic(old, "old", 90) + anthropic(new, "fresh", 5))
      observer.changed(claude.path)
      write(claude, anthropic(new, "fresh", 7) + anthropic(new, "fresh", 7), true)
      observer.changed(claude.path)
      precondition(sums["Claude Code"]?.fresh == 127 && sums["Claude Code"]?.cached == 300)
      write(codex, openAI(old, 100, 30, 40) + openAI(new, 210, 90, 60) + openAI(new, 210, 90, 60))
      observer.changed(codex.path)
      precondition(sums["Codex"]?.fresh == 70 && sums["Codex"]?.cached == 60)
      write(
        gemini,
        "{\"messages\":[{\"type\":\"gemini\",\"timestamp\":\"\(new)\",\"id\":\"g\",\"tokens\":{\"input\":60,\"output\":10,\"thoughts\":15,\"cached\":50}}]}"
      )
      observer.changed(gemini.path)
      observer.changed(gemini.path)
      precondition(sums["Gemini CLI"]?.fresh == 35 && sums["Gemini CLI"]?.cached == 50)
      write(bridge, "bad\n{\"id\":\"t\",\"input\":", true)
      observer.changed(bridge.path)
      precondition(sums["Other"] == nil)
      write(bridge, "200,\"output\":20,\"cached\":30}\n", true)
      observer.changed(bridge.path)
      observer.changed(bridge.path)
      precondition(sums["Other"]?.fresh == 190 && sums["Other"]?.cached == 30)
      for _ in 0..<2 {
        try! UsageBridge.append(["other", "request-2", "420", "50", "200"], home: home)
        observer.changed(bridge.path)
      }
      precondition(sums["Other"]?.fresh == 460 && sums["Other"]?.cached == 230)
      let cursor = bridge.deletingLastPathComponent().appendingPathComponent("cursor.jsonl")
      try! UsageBridge.append(["cursor", "new-id", "20", "5"], home: home)
      observer.changed(cursor.path)
      precondition(sums["Cursor"]?.fresh == 25)
      precondition((try? UsageBridge.append(["other", "id", "50", "1", "60"], home: home)) == nil)
      precondition((try? UsageBridge.append(["invalid", "id", "1", "1"], home: home)) == nil)
      // Request IDs from different tools in the same bridge are independent.
      callbacks.removeAll()
      try! UsageBridge.append(["opencode", "shared", "900", "55", "120"], home: home)
      try! UsageBridge.append(["copilot", "shared", "400", "20", "20"], home: home)
      try! UsageBridge.append(["GitHub Copilot", "shared", "400", "20", "20"], home: home)
      try! UsageBridge.append(["OpenCode", "second", "50", "10"], home: home)
      observer.changed(bridge.path)
      observer.changed(bridge.path)
      precondition(callbacks == ["Copilot", "OpenCode"])
      precondition(sums["Copilot"]?.fresh == 400 && sums["Copilot"]?.cached == 20)
      precondition(sums["OpenCode"]?.fresh == 895 && sums["OpenCode"]?.cached == 120)
      precondition(
        source(for: "OpenCode", enabled: ["Other"]) == "Other"
          && source(for: "Copilot", enabled: ["Copilot"]) == "Copilot")
      precondition(
        source(for: "Cursor", enabled: ["Cursor"]) == "Cursor"
          && source(for: "Codex", enabled: ["Codex"]) == "Codex")
      for label in ["Codex", "Cursor", "unspecified"] {
        write(bridge, "{\"id\":\"\(label)\",\"input\":3,\"provider\":\"\(label)\"}\n", true)
      }
      observer.changed(bridge.path)
      precondition(sums["Other"]?.fresh == 469 && sums["Codex"]?.fresh == 70)
      precondition(sums["Cursor"]?.fresh == 25)
      // Atomically saving a longer session, then renaming it, must credit just the new tail.
      let replacement =
        openAI(old, 100, 30, 40) + openAI(new, 210, 90, 60) + openAI(new, 240, 90, 60)
      try! Data(replacement.utf8).write(to: codex, options: .atomic)
      observer.changed(codex.path)
      let renamed = codex.deletingLastPathComponent().appendingPathComponent("moved.jsonl")
      try! FileManager.default.moveItem(at: codex, to: renamed)
      observer.changed(renamed.path)
      precondition(sums["Codex"]?.fresh == 100)
      let h = try! FileHandle(forWritingTo: cursor)
      try! h.truncate(atOffset: 0)
      try! h.close()
      observer.changed(cursor.path)
      try! UsageBridge.append(["cursor", "new-02", "20", "5"], home: home)
      observer.changed(cursor.path)
      precondition(sums["Cursor"]?.fresh == 50)
      let history = (0..<4096).map {
        "{\"timestamp\":\"\(old)\",\"type\":\"gemini\",\"id\":\"\($0)\",\"tokens\":{\"input\":30}}"
      }.joined(separator: ",")
      write(
        gemini,
        "{\"messages\":[\(history),{\"timestamp\":\"\(new)\",\"type\":\"gemini\",\"id\":\"g2\",\"tokens\":{\"input\":55}}]}"
      )
      observer.changed(gemini.path)
      observer.changed(gemini.path)
      precondition(sums["Gemini CLI"]?.fresh == 90)
      // Keep the writer open. No file event is delivered to this reader.
      let pending = try! FileHandle(forWritingTo: renamed)
      _ = try! pending.seekToEnd()
      try! pending.write(contentsOf: Data(openAI(new, 290, 100, 70).utf8))
      observer.poll()
      precondition(sums["Codex"]?.fresh == 150)
      observer.changed(renamed.path)
      observer.poll()
      precondition(sums["Codex"]?.fresh == 150)
      try! pending.close()
      // A resumed thread in an old folder may never have sent a file event.
      let resumed = home.appendingPathComponent(".codex/sessions/2023/01/01/another.jsonl")
      write(resumed, openAI(old, 50, 10, 10) + openAI(new, 110, 30, 20))
      write(claude, anthropic(new, "later", 5), true)
      write(
        gemini,
        "{\"messages\":[{\"timestamp\":\"\(new)\",\"type\":\"gemini\",\"id\":\"g3\",\"tokens\":{\"input\":22}}]}"
      )
      try! UsageBridge.append(["cursor", "new-03", "10", "5"], home: home)
      observer.poll(now: Date().addingTimeInterval(21))
      for url in [resumed, claude, gemini, cursor] { observer.changed(url.path) }
      precondition(sums["Codex"]?.fresh == 200 && sums["Claude Code"]?.fresh == 252)
      precondition(sums["Gemini CLI"]?.fresh == 112 && sums["Cursor"]?.fresh == 65)
      let disabled = Reader(home: home, env: [:], enabled: []) { _, _, _ in
        preconditionFailure("Disabled source")
      }
      disabled.changed(claude.path)
      disabled.changed(bridge.path)
      disabled.poll()
      AgentStoreReader.selfTest(home: home)
      print(
        "Synthetic usage, cached tokens, partial lines, history exclusion and duplicate checks passed."
      )
    }
  }
#endif
