import Foundation

// Use the signed-in CLI's read-only account RPC. No auth files, prompts, or threads.
enum CodexQuota {
  // GUI and remote sessions don't necessarily inherit the shell's Node path.
  // Search only known install directories and never source a shell profile.
  static func nodeBins(in home: URL) -> [String] {
    var paths: [String] = []
    for folder in [".nvm/versions/node", ".local/share/fnm/node-versions", "Library/Application Support/fnm/node-versions"] {
      let root = home.appendingPathComponent(folder)
      let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
      for name in names.filter({ $0.wholeMatch(of: #/v[0-9]+\.[0-9]+\.[0-9]+/#) != nil })
        .sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }).prefix(24) {
        let bin = folder.hasPrefix(".nvm/") ? "bin" : "installation/bin"
        paths.append(root.appendingPathComponent(name).appendingPathComponent(bin).path)
      }
    }
    return paths
  }

  static func read() -> QuotaResult {
    let fm = FileManager.default
    let home = fm.homeDirectoryForCurrentUser
    let paths = [
      "/opt/homebrew/bin", "/usr/local/bin", home.path + "/.local/bin",
      home.path + "/.npm-global/bin", home.path + "/.volta/bin", home.path + "/.cargo/bin",
      home.path + "/.bun/bin", home.path + "/Library/pnpm", "/usr/bin", "/bin",
    ]
    let executables =
      paths.map { $0 + "/codex" } + [
        "/Applications/Codex.app/Contents/Resources/codex",
        home.path + "/Applications/Codex.app/Contents/Resources/codex",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
      ]
    func installed(_ path: String) -> Bool {
      var directory = ObjCBool(false)
      return fm.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue
        && fm.isExecutableFile(atPath: path)
    }
    guard let executable = executables.first(where: installed)
      ?? nodeBins(in: home).map({ $0 + "/codex" }).first(where: installed)
    else {
      return .init(problem: .missingCLI)
    }
    var search = paths
    if executable.hasPrefix(home.path + "/") && !executable.hasPrefix(home.path + "/Applications/") {
      search.insert(URL(fileURLWithPath: executable).deletingLastPathComponent().path, at: 0)
    }
    var env = ["HOME": home.path, "PATH": search.filter { !$0.contains(":") }.joined(separator: ":"), "NO_COLOR": "1"]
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
        guard wait > 0, poll(&descriptor, 1, Int32(wait * 1000)) > 0 else {
          return .init(problem: .timeout)
        }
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
            guard let result = row["result"] as? QuotaResult.Row else {
              let error = row["error"] as? QuotaResult.Row
              let message = (error?["message"] as? String)?.lowercased() ?? ""
              if ["not signed in", "not logged in", "authentication required", "requires login"]
                .contains(where: message.contains) {
                return .init(problem: .signIn)
              }
              if ["timeout", "timed out"].contains(where: message.contains) {
                return .init(problem: .timeout)
              }
              if ["connection failed", "connection refused", "network is unreachable", "error sending request"]
                .contains(where: message.contains) { return .init(problem: .network) }
              return .init(problem: .unreported)
            }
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
    // Some versions send a placeholder in one field and the live plan in the other.
    // Use a single complete snapshot. Never merge a model-specific bucket into it.
    for entry in [buckets?["codex"], result["rateLimits"]] {
      guard let limits = entry as? Row else { continue }
      if let id = limits["limitId"], !(id is NSNull), id as? String != "codex" { continue }
      var normalized: Row = ["limit_id": "codex"]
      normalized["plan_type"] = limits["planType"]
      for key in ["primary", "secondary"] {
        guard let item = limits[key] as? Row, let percent = item["usedPercent"],
          let reset = item["resetsAt"] else { continue }
        normalized[key] = ["used_percent": percent, "window_minutes": item["windowDurationMins"] ?? NSNull(),
                           "resets_at": reset]
      }
      if let value = Allowance(normalized, date: now, codex: true) {
        return QuotaResult(values: ["Codex": value])
      }
    }
    return .init(problem: .unreported)
  }
}
