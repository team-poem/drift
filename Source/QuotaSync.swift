import Foundation

// Independent of token ingestion. Refreshing a quota never sends a usage event.
enum QuotaSource: String, CaseIterable {
  case claude, codex, github, grok, deepseek, cursor, gemini, qwen
  var account: QuotaAccount? { QuotaAccount(rawValue: rawValue) }
  var tool: String {
    switch self {
    case .claude: return "Claude Code"
    case .codex: return "Codex"
    case .github: return "Copilot"
    case .cursor: return "Cursor"
    case .gemini: return "Gemini CLI"
    case .grok: return "Grok"
    case .deepseek: return "DeepSeek"
    case .qwen: return "Qwen"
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
      return Self.command("gh", ["api", "--hostname", "github.com", "copilot_internal/user"]) {
        .copilot($0)
      }
    case .grok:
      return Self.command("grok", ["usage", "--json"]) { .grok($0) }
    case .deepseek:
      guard let key = ProcessInfo.processInfo.environment["DEEPSEEK_API_KEY"], !key.isEmpty,
        key.utf8.allSatisfy({ (33...126).contains($0) })
      else { return .init(problem: .missingKey) }
      return BalanceRequest().fetch(key)
    case .claude, .cursor, .gemini, .qwen: return .init()
    }
  }

  // Run fixed read-only commands outside the user's shell, without interactive login.
  private static func command(
    _ tool: String, _ arguments: [String], parse: (Data) -> QuotaResult
  ) -> QuotaResult {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let paths = [
      "/opt/homebrew/bin", "/usr/local/bin", home.path + "/.local/bin", "/usr/bin", "/bin",
    ]
    guard
      let path = paths.map({ $0 + "/" + tool }).first(where: FileManager.default.isExecutableFile)
    else { return .init(problem: .missingCLI) }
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
    do { try process.run() } catch { return .init(problem: .missingCLI) }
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
      guard remaining > 0, poll(&descriptor, 1, Int32(remaining * 1000)) > 0 else {
        return .init(problem: .timeout)
      }
      guard let chunk = try? pipe.fileHandleForReading.read(upToCount: 16384), !chunk.isEmpty else {
        break
      }
      guard result.count + chunk.count <= 131072 else { return .init(problem: .unreported) }
      result.append(chunk)
    }
    guard done.wait(timeout: .now() + 1) == .success, process.terminationStatus == 0 else {
      return .init()
    }
    let value = parse(result)
    return value.values.isEmpty ? .init(problem: .unreported) : value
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
    session.dataTask(with: request) { data, response, error in
      defer { done.signal() }
      guard (response as? HTTPURLResponse)?.statusCode == 200, let data, data.count <= 16384 else {
        self.result.problem = (error as? URLError)?.code == .timedOut
          ? .timeout : .http((response as? HTTPURLResponse)?.statusCode ?? 0)
        return
      }
      self.result = .deepseek(data)
    }.resume()
    return done.wait(timeout: .now() + 15) == .success ? result : .init(problem: .timeout)
  }
}

struct QuotaResult {
  var values = [String: Allowance]()
  var balance: String?
  var readAt = Date()
  // Do not display provider text, CLI output or URLs in diagnostic messages.
  enum Problem: Error {
    case missingCLI, missingKey, signIn, denied, throttled, timeout, network, workspace, unreported

    var title: String {
      switch self {
      case .missingCLI: return tr("CLI not found", "CLI 없음")
      case .missingKey: return tr("API key missing", "API 키 없음")
      case .signIn: return tr("Sign in again", "다시 로그인")
      case .denied: return tr("Access denied", "접근 권한 없음")
      case .throttled: return tr("Too many requests", "요청 횟수 초과")
      case .timeout: return tr("Timed out", "응답 시간 초과")
      case .network: return tr("Connection failed", "연결 실패")
      case .workspace: return tr("Choose workspace", "워크스페이스 선택")
      case .unreported: return tr("No limit reported", "한도 정보 없음")
      }
    }
    static func http(_ code: Int) -> Self {
      switch code {
      case 401: return .signIn
      case 403: return .denied
      case 429: return .throttled
      default: return .network
      }
    }
  }
  var problem: Problem?
  func shouldRetry(afterRetry: Bool) -> Bool {
    !afterRetry && (problem == .network || problem == .timeout)
  }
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
  private var timers = [QuotaSource: Timer]()
  private var active = Set<QuotaSource>()
  private var results = [QuotaSource: QuotaResult]()
  private var successes = [QuotaSource: Date]()
  private var wake: DispatchWorkItem?
  private var busy = Set<QuotaSource>()
  private var generation = [QuotaSource: Int]()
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
    if let problem = result.problem { return problem.title }
    if !result.values.isEmpty || result.balance != nil { return tr("Expired · refresh", "만료됨 · 새로고침") }
    switch source {
    case .codex:
      return tr("Check CLI login", "CLI 로그인 확인")
    case .github: return tr("Check gh login", "gh 로그인 확인")
    case .grok: return tr("Check CLI login", "CLI 로그인 확인")
    case .deepseek: return tr("Check API key", "API 키 확인")
    case .claude, .cursor, .gemini, .qwen: return tr("Check sign-in or plan", "로그인·요금제 확인")
    }
  }
  func lastSuccess(_ source: QuotaSource) -> Date? { successes[source] }
  // Keep only the previous timestamp on failure. A stale account value must
  // never cover a more recent local reading, or survive a sign-out.
  func receive(_ value: QuotaResult, from source: QuotaSource) {
    if let date = value.values[source.tool]?.recorded {
      successes[source] = date
    } else if value.balance != nil {
      successes[source] = value.readAt
    }
    results[source] = value
    busy.remove(source)
  }
  func afterWake(_ action: @escaping () -> Void) {
    // Display wake and session unlock often arrive together. Give the network
    // a moment to reconnect before starting one read-only refresh.
    wake?.cancel()
    let work = DispatchWorkItem(block: action)
    wake = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
  }
  func configure(_ selection: Set<QuotaSource>, change: @escaping () -> Void) {
    guard selection != active else { return }
    let added = selection.subtracting(active)
    for source in active.subtracting(selection) {
      timers.removeValue(forKey: source)?.invalidate()
      generation[source, default: 0] += 1
      requests.removeValue(forKey: source)?.cancel()
      busy.remove(source)
      results[source] = nil
      successes[source] = nil
    }
    active = selection
    for source in added {
      // Linking a web account already made a quota request. Reuse that result.
      if results[source] != nil { schedule(source, retry: false, change) }
      else { start(source, change) }
    }
  }
  deinit {
    for timer in timers.values { timer.invalidate() }
    for request in requests.values { request.cancel() }
    wake?.cancel()
  }
  func refresh(afterWake: Bool = false, _ change: @escaping () -> Void) {
    for source in active {
      if afterWake, results[source]?.problem == nil, let recent = successes[source],
        (0..<30).contains(-recent.timeIntervalSinceNow) { continue }
      start(source, change)
    }
  }
  private func schedule(_ source: QuotaSource, retry: Bool, _ change: @escaping () -> Void) {
    timers.removeValue(forKey: source)?.invalidate()
    let timer = Timer(timeInterval: retry ? 20 : 300, repeats: false) { [weak self] _ in
      self?.start(source, retry: retry, change)
    }
    timer.tolerance = retry ? 2 : 30
    timers[source] = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  private func start(_ source: QuotaSource, retry: Bool = false, _ change: @escaping () -> Void) {
    guard active.contains(source), busy.insert(source).inserted else { return }
    timers.removeValue(forKey: source)?.invalidate()
    let token = generation[source]
    let finish: (QuotaResult) -> Void = { [weak self] result in
      guard let self, self.generation[source] == token else { return }
      self.requests[source] = nil
      self.receive(result, from: source)
      self.schedule(source, retry: result.shouldRetry(afterRetry: retry), change)
      change()
    }
    if let account = source.account {
      requests[source] = Task { @MainActor in
        let value = await account.check()
        if !Task.isCancelled { finish(value) }
      }
    } else {
      DispatchQueue.global(qos: .utility).async {
        let result = source.read()
        DispatchQueue.main.async { finish(result) }
      }
    }
  }
}
