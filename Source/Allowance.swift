import Foundation

// This is a provider's snapshot. Never infer plan limits from token counters.
struct Allowance: Codable, Equatable {
  struct Window: Codable, Equatable {
    let minutes: Int
    let left: Int
    let reset: Date
    var label: String {
      if minutes % 1440 == 0 { return "\(minutes/1440)" + tr("d", "일") }
      if minutes % 60 == 0 { return "\(minutes/60)" + tr("h", "시간") }
      return "\(minutes)" + tr("m", "분")
    }
  }
  let recorded: Date
  let windows: [Window]
  func live(at now: Date) -> [Window] {
    guard now.timeIntervalSince(recorded) >= -60, now.timeIntervalSince(recorded) < 3600 else {
      return []
    }
    return Array(
      windows.filter {
        $0.reset > now && (0...100).contains($0.left) && (1...525600).contains($0.minutes)
      }.prefix(2))
  }
  init?(_ limits: [String: Any], date: Date, claude: Bool = false) {
    if !claude, let id = limits["limit_id"] as? String, id != "codex" { return nil }
    var result = [Window]()
    for (key, duration)
      in (claude
      ? [("five_hour", 300), ("seven_day", 10080)] : [("primary", 0), ("secondary", 0)])
    {
      guard let v = limits[key] as? [String: Any],
        let percent = v[claude ? "used_percentage" : "used_percent"] as? NSNumber,
        let reset = v["resets_at"] as? NSNumber,
        CFGetTypeID(percent) != CFBooleanGetTypeID(), (0...100).contains(percent.doubleValue),
        reset.doubleValue > date.timeIntervalSince1970,
        reset.doubleValue < date.timeIntervalSince1970 + 366 * 86400
      else { continue }
      let mins = claude ? duration : (v["window_minutes"] as? Int ?? 0)
      guard (1...525600).contains(mins) else { continue }
      result.append(
        Window(
          minutes: mins, left: Int(floor(100 - percent.doubleValue)),
          reset: Date(timeIntervalSince1970: reset.doubleValue)))
    }
    guard !result.isEmpty else { return nil }
    windows = result.sorted { $0.minutes < $1.minutes }
    recorded = date
  }
  static func file(_ home: URL) -> URL {
    home.appendingPathComponent("Library/Application Support/Drift/claude-limits.json")
  }
  static func capture(_ data: Data, home: URL) throws {
    let url = file(home)
    guard let row = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let limits = row["rate_limits"] as? [String: Any],
      let value = Allowance(limits, date: Date(), claude: true)
    else {
      if FileManager.default.fileExists(atPath: url.path) {
        try FileManager.default.removeItem(at: url)
      }
      return
    }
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
  static func record(_ args: [String], home: URL, now: Date = Date()) throws {
    guard args.count == 4,
      let source = AIUsage.providers.first(where: { key($0).lowercased() == args[0].lowercased() }),
      source != "Codex",
      let minutes = Int(args[1]), let left = Int(args[2]), (0...100).contains(left),
      let reset = Int(args[3]),
      let value = Allowance(
        ["primary": ["used_percent": 100 - left, "window_minutes": minutes, "resets_at": reset]],
        date: now)
    else { throw UsageBridge.BridgeError.invalidArguments }
    let url = file(home, source)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
  }
}

extension SwiftWhale {
  var pins: [String] {
    get {
      Array(
        (prefs.stringArray(forKey: "quotaPins") ?? []).filter { AIUsage.providers.contains($0) }
          .prefix(2))
    }
    set {
      var seen = Set<String>()
      prefs.set(
        Array(
          newValue.filter { AIUsage.providers.contains($0) && seen.insert($0).inserted }.prefix(2)),
        forKey: "quotaPins")
    }
  }
  var quotas: [(String, [Allowance.Window])] {
    guard growing else { return [] }
    let date = Date()
    let pinned = pins
    let valid: [(String, [Allowance.Window])] = AIUsage.providers.compactMap { key in
      guard let values = usage[key]?.allowance?.live(at: date), !values.isEmpty else { return nil }
      return (key, values)
    }
    return valid.sorted { a, b in
      let i = pinned.firstIndex(of: a.0) ?? 2
      let j = pinned.firstIndex(of: b.0) ?? 2
      if i != j { return i < j }
      if a.1[0].left != b.1[0].left { return a.1[0].left < b.1[0].left }
      return a.0 < b.0
    }.map { (Allowance.key($0.0), $0.1) }
  }
}
