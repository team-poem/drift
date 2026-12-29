import Foundation

// Independent of token ingestion. Refreshing a quota never sends a usage event.
enum QuotaSource: String, CaseIterable {
  case claude, codex, github, grok, deepseek, cursor, gemini, qwen
  var account: QuotaAccount? { QuotaAccount(rawValue: rawValue) }
  var tool: String? {
    switch self {
    case .claude: return "Claude Code"
    case .codex: return "Codex"
    case .github: return "Copilot"
    case .cursor: return "Cursor"
    case .gemini: return "Gemini CLI"
    default: return nil
    }
  }
  var title: String {
    switch self {
    case .claude: return "Claude · claude.ai"
    case .codex: return "Codex · CLI"
    case .github: return "Copilot · GitHub CLI"
    case .grok: return "Grok · Grok CLI"
    case .deepseek: return tr("DeepSeek balance · API", "DeepSeek 잔액 · API")
    case .cursor: return "Cursor"
    case .gemini: return tr("Gemini app", "Gemini 앱")
    case .qwen: return "Qwen Cloud"
    }
  }

  func read() -> QuotaResult {
    switch self {
    case .codex: return CodexQuota.read()
    case .github:
      guard
        let data = Self.command("gh", ["api", "--hostname", "github.com", "copilot_internal/user"])
      else { return .init() }
      return .copilot(data)
    case .grok:
      guard let data = Self.command("grok", ["usage", "--json"]) else { return .init() }
      return .grok(data)
    case .deepseek:
      guard let key = ProcessInfo.processInfo.environment["DEEPSEEK_API_KEY"], !key.isEmpty,
        key.utf8.allSatisfy({ (33...126).contains($0) })
      else { return .init() }
      return BalanceRequest().fetch(key)
    case .claude, .cursor, .gemini, .qwen: return .init()
    }
  }

  // Run fixed read-only commands outside the user's shell, without interactive login.
  private static func command(_ tool: String, _ arguments: [String]) -> Data? {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let paths = [
      "/opt/homebrew/bin", "/usr/local/bin", home.path + "/.local/bin", "/usr/bin", "/bin",
    ]
    guard
      let path = paths.map({ $0 + "/" + tool }).first(where: FileManager.default.isExecutableFile)
    else { return nil }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.currentDirectoryURL = home
    process.arguments = arguments
    process.environment = [
      "PATH": paths.joined(separator: ":"), "HOME": home.path,
      "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1",
    ]
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let pipe = Pipe()
    process.standardOutput = pipe
    let done = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in done.signal() }
    do { try process.run() } catch { return nil }
    defer {
      try? pipe.fileHandleForReading.close()
      if process.isRunning { process.terminate() }
    }
    let deadline = ProcessInfo.processInfo.systemUptime + 15
    var result = Data()
    var descriptor = pollfd(
      fd: pipe.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
    while true {
      let remaining = deadline - ProcessInfo.processInfo.systemUptime
      guard remaining > 0, poll(&descriptor, 1, Int32(remaining * 1000)) > 0 else { return nil }
      guard let chunk = try? pipe.fileHandleForReading.read(upToCount: 16384), !chunk.isEmpty else {
        break
      }
      guard result.count + chunk.count <= 131072 else { return nil }
      result.append(chunk)
    }
    guard done.wait(timeout: .now() + 1) == .success, process.terminationStatus == 0 else {
      return nil
    }
    return result
  }
}

private final class BalanceRequest: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  private var result = QuotaResult()
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
  func fetch(_ key: String) -> QuotaResult {
    var request = URLRequest(url: URL(string: "https://api.deepseek.com/user/balance")!)
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForResource = 12
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let done = DispatchSemaphore(value: 0)
    session.dataTask(with: request) { data, response, _ in
      defer { done.signal() }
      guard (response as? HTTPURLResponse)?.statusCode == 200, let data, data.count <= 16384 else {
        return
      }
      self.result = .deepseek(data)
    }.resume()
    return done.wait(timeout: .now() + 15) == .success ? result : .init()
  }
}

struct QuotaResult {
  var values = [String: Allowance]()
  var balance: String?
  var readAt = Date()
  enum Problem { case missingCLI }
  var problem: Problem?
  typealias Row = [String: Any]
  static func number(_ value: Any?) -> Double? {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
      n.doubleValue.isFinite
    else { return nil }
    return n.doubleValue
  }
  static func date(_ value: Any?) -> Date? {
    guard let text = value as? String else { return nil }
    let parser = ISO8601DateFormatter()
    if let date = parser.date(from: text) { return date }
    parser.formatOptions.insert(.withFractionalSeconds)
    return parser.date(from: text)
  }
  static func object(_ data: Data) -> Row {
    (try? JSONSerialization.jsonObject(with: data) as? Row) ?? [:]
  }
  static func copilot(_ data: Data, now: Date = Date()) -> Self {
    let row = object(data)
    guard let quotas = row["quota_snapshots"] as? Row else { return .init() }
    let common =
      date(row["quota_reset_date_utc"])
      ?? date((row["quota_reset_date"] as? String ?? "") + "T00:00:00Z")
    for key in ["premium_interactions", "chat", "completions"] {
      guard let q = quotas[key] as? Row, q["unlimited"] as? Bool == false,
        (number(q["entitlement"]) ?? 0) > 0,
        let left = number(q["percent_remaining"]), (0...100).contains(left)
      else { continue }
      let stamp = number(q["quota_reset_at"]) ?? 0
      guard let reset = stamp > 0 ? Date(timeIntervalSince1970: stamp) : common,
        reset > now, reset.timeIntervalSince(now) < 367 * 86400
      else { continue }
      let window = Allowance.Window(minutes: 0, left: Int(left), reset: reset, category: key)
      return Self(values: ["Copilot": Allowance(recorded: now, windows: [window])])
    }
    return .init()
  }
  static func grok(_ data: Data, now: Date = Date()) -> Self {
    let row = object(data)
    guard row["status"] as? String == "ok", row["partialFailure"] is NSNull,
      let used = number(row["usedPercent"]), (0...100).contains(used),
      let reset = date(row["resetsAt"]), reset > now, reset.timeIntervalSince(now) < 367 * 86400
    else { return .init() }
    let mins = row["period"] as? String == "weekly" ? 10080 : 0
    let window = Allowance.Window(minutes: mins, left: Int(100 - used), reset: reset)
    return Self(values: ["Grok": Allowance(recorded: now, windows: [window])])
  }
  static func deepseek(_ data: Data) -> Self {
    let row = object(data)
    guard let info = row["balance_infos"] as? [Row] else { return .init() }
    for currency in ["USD", "CNY"] {
      guard let entry = info.first(where: { $0["currency"] as? String == currency }),
        let raw = entry["total_balance"] as? String, let amount = Double(raw),
        amount.isFinite, abs(amount) < 1e10
      else { continue }
      return Self(balance: String(format: "%@ %.2f", currency, amount))
    }
    return .init()
  }

}

final class QuotaSync {
  private var timer: Timer?
  private var active = Set<QuotaSource>()
  private var results = [QuotaSource: QuotaResult]()
  private var busy = Set<QuotaSource>()
  private var generation = 0
  private var requests = [QuotaSource: Task<Void, Never>]()
  var balance: String? {
    guard let value = results[.deepseek], -value.readAt.timeIntervalSinceNow < 3600 else {
      return nil
    }
    return value.balance
  }
  var reports: [String: Allowance] {
    var values = [String: Allowance]()
    for source in QuotaSource.allCases {
      guard let result = results[source] else { continue }
      for (name, report) in result.values where !report.live(at: Date()).isEmpty {
        values[name] = report
      }
    }
    return values
  }
  func description(_ source: QuotaSource) -> String {
    if busy.contains(source) { return tr("Checking…", "확인 중") }
    guard let result = results[source] else {
      return source.account == nil ? tr("Off", "끔") : tr("Sign in…", "로그인…")
    }
    if source == .deepseek, let balance { return balance }
    for (_, report) in result.values {
      if let value = report.live(at: Date()).first {
        let time = DateFormatter.localizedString(from: report.recorded, dateStyle: .none, timeStyle: .short)
        return "\(value.left)% · " + time
      }
    }
    if !result.values.isEmpty { return tr("Expired · refresh", "만료됨 · 새로고침") }
    switch source {
    case .codex:
      return result.problem == .missingCLI
        ? tr("CLI not found", "CLI 없음") : tr("Check CLI login or plan", "CLI 로그인·요금제 확인")
    case .github: return tr("Check gh login or plan", "gh 로그인·요금제 확인")
    case .grok: return tr("Check Grok CLI login or plan", "Grok CLI 로그인·요금제 확인")
    case .deepseek: return tr("Check API key or connection", "API 키·연결 확인")
    case .claude, .cursor, .gemini, .qwen: return tr("Check sign-in or plan", "로그인·요금제 확인")
    }
  }
  func configure(_ selection: Set<QuotaSource>, change: @escaping () -> Void) {
    guard selection != active else { return }
    timer?.invalidate()
    timer = nil
    generation += 1
    for task in requests.values { task.cancel() }
    requests.removeAll()
    active = selection
    results = results.filter { active.contains($0.key) }
    busy.removeAll()
    guard !active.isEmpty else { return }
    let tick = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
      self?.refresh(change)
    }
    tick.tolerance = 30
    RunLoop.main.add(tick, forMode: .common)
    timer = tick
    refresh(change)
  }
  deinit { timer?.invalidate() }
  func refresh(_ change: @escaping () -> Void) {
    let token = generation
    for source in active where !busy.contains(source) {
      busy.insert(source)
      if let account = source.account {
        requests[source] = Task { @MainActor [weak self] in
          let value = await account.check()
          guard !Task.isCancelled, let self, self.generation == token else { return }
          self.requests[source] = nil
          self.busy.remove(source)
          self.results[source] = value
          change()
        }
        continue
      }
      DispatchQueue.global(qos: .utility).async { [weak self] in
        let result = source.read()
        DispatchQueue.main.async { [weak self] in
          guard let self, self.generation == token else { return }
          self.busy.remove(source)
          self.results[source] = result
          change()
        }
      }
    }
  }
}
