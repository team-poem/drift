import Foundation

// Use the signed-in CLI's read-only account RPC. No auth files, prompts, or threads.
enum CodexQuota {
  static func read() -> QuotaResult {
    let fm = FileManager.default
    let home = fm.homeDirectoryForCurrentUser
    let paths = [
      "/opt/homebrew/bin", "/usr/local/bin", home.path + "/.local/bin",
      home.path + "/.npm-global/bin", home.path + "/.volta/bin", "/usr/bin", "/bin",
    ]
    let executables =
      paths.map { $0 + "/codex" } + [
        "/Applications/Codex.app/Contents/Resources/codex",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
      ]
    guard let executable = executables.first(where: fm.isExecutableFile) else {
      return .init(problem: .missingCLI)
    }
    var env = ["HOME": home.path, "PATH": paths.joined(separator: ":"), "NO_COLOR": "1"]
    if let root = ProcessInfo.processInfo.environment["CODEX_HOME"], root.hasPrefix("/") {
      env["CODEX_HOME"] = root
    }
    return request(executable, home: home, env: env)
  }

  static func request(_ executable: String, home: URL, env: [String: String]) -> QuotaResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.currentDirectoryURL = home
    process.arguments = ["app-server"]
    process.environment = env
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    // A failed CLI may exit before initialize. Never deliver SIGPIPE to Drift.
    var pair = [Int32](repeating: -1, count: 2)
    guard socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0 else { return .init() }
    let input = FileHandle(fileDescriptor: pair[0], closeOnDealloc: true)
    let client = FileHandle(fileDescriptor: pair[1], closeOnDealloc: true)
    var enabled: Int32 = 1
    guard setsockopt(pair[1], SOL_SOCKET, SO_NOSIGPIPE, &enabled, 4) == 0 else { return .init() }
    process.standardInput = input
    let done = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in done.signal() }
    do { try process.run() } catch { return .init(problem: .missingCLI) }
    try? input.close()
    defer {
      try? client.close()
      try? output.fileHandleForReading.close()
      if done.wait(timeout: .now() + 0.4) != .success && process.isRunning { process.terminate() }
    }
    func send(_ json: String) throws { try client.write(contentsOf: Data((json + "\n").utf8)) }
    let deadline = ProcessInfo.processInfo.systemUptime + 15
    let fd = output.fileHandleForReading.fileDescriptor
    var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    var buffer = Data()
    var waitingForQuota = false
    var bytes = 0
    do {
      let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
      let initRequest: QuotaResult.Row = [
        "id": 1, "method": "initialize",
        "params": ["clientInfo": ["name": "drift", "title": "Drift", "version": version]],
      ]
      try send(String(decoding: JSONSerialization.data(withJSONObject: initRequest), as: UTF8.self))
      while bytes < 524288 {
        let wait = deadline - ProcessInfo.processInfo.systemUptime
        guard wait > 0, poll(&descriptor, 1, Int32(wait * 1000)) > 0 else { break }
        var chunk = [UInt8](repeating: 0, count: 16384)
        let n = Darwin.read(fd, &chunk, chunk.count)
        guard n > 0 else { break }
        bytes += n
        buffer.append(contentsOf: chunk.prefix(n))
        while let newline = buffer.firstIndex(of: 10) {
          let row = QuotaResult.object(buffer[..<newline])
          buffer.removeSubrange(...newline)
          guard let id = row["id"] as? Int, row["method"] == nil else { continue }
          if !waitingForQuota && id == 1 {
            guard row["result"] is QuotaResult.Row else { return .init() }
            try send(#"{"method":"initialized"}"#)
            try send(#"{"id":2,"method":"account/rateLimits/read"}"#)
            waitingForQuota = true
          } else if waitingForQuota && id == 2 {
            guard let result = row["result"] as? QuotaResult.Row else { return .init() }
            return parse(result)
          }
        }
      }
    } catch { return .init() }
    return .init()
  }

  static func parse(_ result: QuotaResult.Row, now: Date = Date()) -> QuotaResult {
    typealias Row = QuotaResult.Row
    let buckets = result["rateLimitsByLimitId"] as? Row
    guard let limits = (buckets?["codex"] ?? result["rateLimits"]) as? Row else { return .init() }
    if let id = limits["limitId"] as? String, id != "codex" { return .init() }
    var normalized: Row = ["limit_id": "codex"]
    normalized["plan_type"] = limits["planType"]
    for key in ["primary", "secondary"] {
      guard let item = limits[key] as? Row, let percent = item["usedPercent"],
        let minutes = item["windowDurationMins"], let reset = item["resetsAt"]
      else { continue }
      normalized[key] = ["used_percent": percent, "window_minutes": minutes, "resets_at": reset]
    }
    guard let value = Allowance(normalized, date: now) else { return .init() }
    return QuotaResult(values: ["Codex": value])
  }
}
