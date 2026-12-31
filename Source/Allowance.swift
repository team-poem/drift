import Foundation

// This is a provider's snapshot. Never infer plan limits from token counters.
struct Allowance: Codable, Equatable {
  struct Window: Codable, Equatable {
    let minutes: Int
    let left: Int
    let reset: Date
    var category: String? = nil
    var label: String {
      switch category {
      case "monthly": return tr("Monthly", "월간")
      case "premium_interactions": return tr("Premium", "프리미엄")
      case "chat": return tr("Chat", "채팅")
      case "completions": return tr("Code", "자동완성")
      default: break
      }
      if minutes == 0 { return tr("Plan", "플랜") }
      if minutes % 1440 == 0 { return "\(minutes/1440)" + tr("d", "일") }
      if minutes % 60 == 0 { return "\(minutes/60)" + tr("h", "시간") }
      return "\(minutes)" + tr("m", "분")
    }
  }
  let recorded: Date
  let windows: [Window]
  var sharedPlan: Bool?
  init(recorded: Date, windows: [Window]) {
    self.recorded = recorded
    self.windows = windows
  }
  func live(at now: Date) -> [Window] {
    guard now.timeIntervalSince(recorded) >= -60, now.timeIntervalSince(recorded) < 3600 else {
      return []
    }
    return Array(
      windows.filter {
        $0.reset > now && (0...100).contains($0.left) && (0...525600).contains($0.minutes)
      }.prefix(3))
  }
  init?(_ limits: [String: Any], date: Date, claude: Bool = false, codex: Bool = false) {
    if !claude, let id = limits["limit_id"], !(id is NSNull), id as? String != "codex" { return nil }
    var result = [Window]()
    for (key, duration)
      in (claude
      ? [("five_hour", 300), ("seven_day", 10080)] : [("primary", 0), ("secondary", 0)])
    {
      guard let v = limits[key] as? [String: Any],
        let percent = v[claude ? "used_percentage" : "used_percent"] as? NSNumber,
        let reset = Self.resetTime(v["resets_at"], claude: claude),
        CFGetTypeID(percent) != CFBooleanGetTypeID(), (0...100).contains(percent.doubleValue),
        reset > date.timeIntervalSince1970,
        reset < date.timeIntervalSince1970 + 366 * 86400
      else { continue }
      let mins: Int
      if claude {
        mins = duration
      } else if codex && (v["window_minutes"] == nil || v["window_minutes"] is NSNull) {
        // Keep a measured percentage with a reset. Don't invent a five-hour window.
        mins = 0
      } else {
        guard let n = v["window_minutes"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
          let duration = v["window_minutes"] as? Int, (1...525600).contains(duration)
        else { continue }
        mins = duration
      }
      result.append(
        Window(
          minutes: mins, left: Int(floor(100 - percent.doubleValue)),
          reset: Date(timeIntervalSince1970: reset)))
    }
    guard !result.isEmpty else { return nil }
    if !claude, limits["limit_id"] as? String == "codex",
      let plan = limits["plan_type"] as? String,
      ["plus", "pro", "business"].contains(plan.lowercased())
    {
      sharedPlan = true
    }
    windows = result.sorted {
      ($0.minutes == 0 ? Int.max : $0.minutes) < ($1.minutes == 0 ? Int.max : $1.minutes)
    }
    recorded = date
  }
  static func file(_ home: URL) -> URL {
    home.appendingPathComponent("Library/Application Support/Drift/claude-limits.json")
  }
  private static func resetTime(_ raw: Any?, claude: Bool) -> Double? {
    if let n = QuotaResult.number(raw) { return claude && n >= 1e11 ? n / 1000 : n }
    return claude ? QuotaResult.date(raw)?.timeIntervalSince1970 : nil
  }

  // Send the original bytes to an existing status line even if we cannot use them.
  static func receiveStatusLine(forward: Bool, home: URL, input: FileHandle = .standardInput,
                                output: FileHandle = .standardOutput) -> Int32 {
    var data = Data()
    let limit = 4 * 1024 * 1024
    var oversized = false
    var writing = forward
    do {
      while let chunk = try input.read(upToCount: 8192), !chunk.isEmpty {
        // Some status commands exit without reading stdin. Still collect the limits.
        if writing {
          do { try output.write(contentsOf: chunk) } catch { writing = false }
        }
        if data.count + chunk.count > limit { oversized = true }
        if !oversized { data.append(chunk) }
      }
    } catch { return 1 }
    if oversized { return forward ? 0 : 64 }
    do { try capture(data, home: home) } catch { return forward ? 0 : 1 }
    return 0
  }

  static func capture(_ data: Data, home: URL) throws {
    let url = file(home)
    // The first event and some UI redraws carry no limits. They aren't new readings.
    guard let row = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let limits = row["rate_limits"] as? [String: Any],
      let value = Allowance(limits, date: Date(), claude: true)
    else { return }
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
  }
}

extension Allowance {
  static func key(_ provider: String) -> String {
    ["Claude Code": "Claude", "Gemini CLI": "Gemini"][provider] ?? provider
  }
  static func file(_ home: URL, _ source: String) -> URL {
    home.appendingPathComponent(
      "Library/Application Support/Drift/\(key(source).lowercased())-limits.json")
  }
  static func reportFolder(_ home: URL) -> URL {
    home.appendingPathComponent("Library/Application Support/Drift/limits", isDirectory: true)
  }
  static func read(_ file: URL) -> Allowance? {
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
      attrs[.type] as? FileAttributeType == .typeRegular, let bytes = attrs[.size] as? Int,
      bytes < 4096, let data = try? Data(contentsOf: file), data.count < 4096
    else { return nil }
    return try? JSONDecoder().decode(Allowance.self, from: data)
  }
  static func record(_ args: [String], home: URL, now: Date = Date()) throws {
    guard args.count == 4,
      let source = AIUsage.providers.first(where: { key($0).lowercased() == args[0].lowercased() })
        ?? AIIcon.reportName(args[0]),
      source != "Codex",
      let minutes = Int(args[1]), let left = Int(args[2]), (0...100).contains(left),
      let reset = Int(args[3]),
      let value = Allowance(
        ["primary": ["used_percent": 100 - left, "window_minutes": minutes, "resets_at": reset]],
        date: now)
    else { throw UsageBridge.BridgeError.invalidArguments }
    let url =
      AIIcon.additional.contains(source)
      ? reportFolder(home).appendingPathComponent(source + ".json") : file(home, source)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
  }
}

extension SwiftWhale {
  var quotaProviders: [String] { quotaProviders(synced: quotaSync.reports) }
  private func quotaProviders(synced: [String: Allowance]) -> [String] {
    let extras = Set(usage["Other"]?.reports.keys.map { $0 } ?? []).union(synced.keys)
    return AIUsage.providers + extras.subtracting(AIUsage.providers).sorted()
  }
  var pins: [String] {
    get {
      Array(
        (prefs.stringArray(forKey: "quotaPins") ?? []).filter {
          (AIUsage.providers.contains($0) || AIIcon.additional.contains($0))
        }
        .prefix(2))
    }
    set {
      var seen = Set<String>()
      prefs.set(
        Array(
          newValue.filter {
            (AIUsage.providers.contains($0) || AIIcon.additional.contains($0))
              && seen.insert($0).inserted
          }.prefix(2)),
        forKey: "quotaPins")
    }
  }
  func activeQuota(_ name: String, on date: Date, synced: [String: Allowance]) -> Allowance? {
    let local = usage[name]?.allowance ?? usage["Other"]?.reports[name]
    guard let local, !local.live(at: date).isEmpty else { return synced[name] }
    if let latest = synced[name], latest.recorded > local.recorded { return latest }
    return local
  }

  private func quotaKey(_ label: String) -> String {
    AIUsage.providers.first(where: { Allowance.key($0) == label }) ?? label
  }

  func quotaTimestamp(_ name: String, synced: [String: Allowance], on date: Date = Date()) -> Date? {
    let key = quotaKey(name)
    if let current = activeQuota(key, on: date, synced: synced) { return current.recorded }
    let account = syncSelection.first(where: { $0.tool == key }).flatMap { quotaSync.lastSuccess($0) }
    return [account, usage[key]?.lastLimit, usage[key]?.allowance?.recorded]
      .compactMap { $0 }.max()
  }

  func quotaNotice(_ name: String) -> String {
    let key = quotaKey(name)
    if let source = QuotaSource.allCases.first(where: { $0.tool == key }),
      syncSelection.contains(source) {
      return quotaSync.description(source)
    }
    if usage[key]?.allowance != nil { return tr("Expired · refresh", "만료됨 · 새로고침") }
    if let link = usage[key]?.link {
      if link == .unreadable || (key != "Claude Code" && link == .checking) { return link.title }
      if link == .missing && key != "Claude Code" {
        if key == "Codex" { return tr("Connect Codex CLI", "Codex CLI 연결 필요") }
        return link.title
      }
    }
    switch key {
    case "Claude Code":
      return claudeStatus.state == .unavailable
        ? tr("Cache only", "캐시만 사용") : tr("Awaiting limits", "한도 대기")
    case "Codex": return tr("Link CLI or use Codex", "CLI 연결 또는 Codex 사용")
    default: return tr("Not reported", "정보 없음")
    }
  }

  var quotas: [(String, [Allowance.Window])] { quotas(synced: quotaSync.reports) }
  func quotas(synced: [String: Allowance], on date: Date = Date()) -> [(String, [Allowance.Window])] {
    guard monitoringAI else { return [] }
    let pinned = pins
    var activity = [String: Date]()
    let valid: [(String, [Allowance.Window])] = quotaProviders(synced: synced).compactMap { key in
      guard let snapshot = activeQuota(key, on: date, synced: synced) else { return nil }
      let values = snapshot.live(at: date)
      guard !values.isEmpty else { return nil }
      // Polling a remote plan is not activity in that tool.
      activity[key] =
        pulse.lastUsed[key] ?? (synced[key] == snapshot ? .distantPast : snapshot.recorded)
      return (key, values)
    }
    return valid.sorted { a, b in
      let i = pinned.firstIndex(of: a.0) ?? 2
      let j = pinned.firstIndex(of: b.0) ?? 2
      if i != j { return i < j }
      let first = activity[a.0] ?? .distantPast
      let second = activity[b.0] ?? .distantPast
      if first != second { return first > second }
      return a.0 < b.0
    }.map { (Allowance.key($0.0), $0.1) }
  }
}

extension SwiftWhale {
  var codexSharesPlan: Bool {
    guard usage["Other"]?.reports["ChatGPT"]?.live(at: Date()).isEmpty != false else {
      return false
    }
    if prefs.bool(forKey: "sharedChatGPT") { return true }
    guard let report = activeQuota("Codex", on: Date(), synced: quotaSync.reports) else { return false }
    return report.sharedPlan == true && !report.live(at: Date()).isEmpty
  }
  // The same plan can have a shared window. Never add the Codex reading as a second quota.
  func quotaDisplayName(_ name: String) -> String {
    guard name == "Codex", prefs.bool(forKey: "sharedChatGPT"),
      usage["Other"]?.reports["ChatGPT"]?.live(at: Date()).isEmpty != false
    else { return name }
    return "ChatGPT"
  }
}
