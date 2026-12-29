import Foundation

enum ClaudeAttachment: Int32 {
  case waiting, active, external, unavailable
}

// The global state file is next to .claude by default. A custom config folder
// holds both settings.json and .claude.json, even when it contains no sessions yet.
struct ClaudePaths {
  let directory: URL
  let cache: URL

  init(home: URL, env: [String: String]) {
    let custom = env["CLAUDE_CONFIG_DIR"].flatMap {
      $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil
    }
    directory = custom ?? home.appendingPathComponent(".claude", isDirectory: true)
    cache = (custom ?? home).appendingPathComponent(".claude.json")
  }
}

// Only the running GUI manages Claude's user status line. The command receiving
// JSON, test processes and performance measurements must never install it.
final class ClaudeStatusLink {
  private let queue = DispatchQueue(label: "com.team-poem.drift.claude", qos: .utility)
  private let directory: URL
  private let executable: URL?
  private var enabled = false
  private var generation = 0
  private(set) var state = ClaudeAttachment.waiting

  init(directory: URL, executable: URL?) {
    self.directory = directory
    self.executable = executable
  }

  static func forApplication() -> ClaudeStatusLink {
    let paths = ClaudePaths(home: FileManager.default.homeDirectoryForCurrentUser,
                            env: ProcessInfo.processInfo.environment)
    #if DRIFT_TEST
      return ClaudeStatusLink(directory: paths.directory, executable: nil)
    #else
      let app = Bundle.main
      let usable = app.bundleIdentifier == "com.team-poem.drift" && !CommandLine.arguments.contains("--measure")
      return ClaudeStatusLink(directory: paths.directory, executable: usable ? app.executableURL : nil)
    #endif
  }

  func monitor(_ on: Bool, changed: @escaping () -> Void) {
    guard on != enabled, let executable else { return }
    generation += 1
    enabled = on
    if on {
      attach(executable, token: generation, changed: changed)
    } else {
      state = .waiting
      queue.async { [directory] in
        _ = driftConfigureClaudeStatus(directory.path, executable.path, 0)
      }
    }
  }

  private func attach(_ executable: URL, token: Int, changed: @escaping () -> Void) {
    guard enabled, token == generation else { return }
    queue.async { [weak self, directory] in
      let result = driftConfigureClaudeStatus(directory.path, executable.path, 1)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token else { return }
        self.state = ClaudeAttachment(rawValue: result) ?? .unavailable
        if self.state == .waiting {
          // The Claude config directory may be created after Drift starts.
          DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            self?.attach(executable, token: token, changed: changed)
          }
        } else {
          changed()
        }
      }
    }
  }

  func shutdown() {
    monitor(false) {}
    queue.sync {}
  }
}

// Read only when the metadata changes. Keep the two limit windows in memory,
// never the account identifiers, session history or the raw state file.
struct ClaudeUsageCache {
  let file: URL
  private var previous: (inode: ino_t, bytes: off_t, modified: timespec)?
  private var last: Allowance?

  init(file: URL) { self.file = file }

  mutating func read(at now: Date, force: Bool) -> Allowance? {
    var info = stat()
    guard lstat(file.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
      info.st_size > 0, info.st_size <= 4 * 1024 * 1024
    else {
      previous = nil
      last = nil
      return nil
    }
    if !force, let previous, previous.inode == info.st_ino, previous.bytes == info.st_size,
      previous.modified.tv_sec == info.st_mtimespec.tv_sec,
      previous.modified.tv_nsec == info.st_mtimespec.tv_nsec
    { return last }
    let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { return nil }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? handle.close() }
    var opened = stat()
    guard fstat(fd, &opened) == 0, opened.st_ino == info.st_ino, opened.st_dev == info.st_dev,
      let bytes = try? handle.read(upToCount: Int(info.st_size) + 1), bytes.count == info.st_size
    else { return nil }
    previous = (info.st_ino, info.st_size, info.st_mtimespec)
    last = Self.parse(bytes, now: now)
    return last
  }

  static func parse(_ data: Data, now: Date) -> Allowance? {
    let root = QuotaResult.object(data)
    guard let account = root["oauthAccount"] as? QuotaResult.Row,
      let id = account["accountUuid"] as? String, !id.isEmpty,
      let cache = root["cachedUsageUtilization"] as? QuotaResult.Row,
      cache["accountUuid"] as? String == id,
      let ms = QuotaResult.number(cache["fetchedAtMs"]),
      let limits = cache["utilization"] as? QuotaResult.Row
    else { return nil }
    let stamp = Date(timeIntervalSince1970: ms / 1000)
    guard (-60..<3600).contains(now.timeIntervalSince(stamp)),
      let report = QuotaResult.claude(limits, now: stamp).values["Claude Code"],
      !report.live(at: now).isEmpty
    else { return nil }
    return report
  }
}
