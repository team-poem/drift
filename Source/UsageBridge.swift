import Foundation

/// A command-line adapter for tools that can run a hook with per-request token counts.
enum UsageBridge {
  static let help =
    """
    Usage: Drift --record-usage <cursor|opencode|copilot|other> <request-id> <input> <output> [cached]
    Include cache hits in the input count. Use the same ID when retrying a request.
    Enable Cursor in Drift for cursor, or Other for opencode, copilot and other.
    """

  // Restrict labels so a bridge record cannot impersonate a native session or display arbitrary text.
  static func provider(_ name: String) -> String? {
    guard name.utf8.count <= 32 else { return nil }
    switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "opencode", "open-code": return "OpenCode"
    case "copilot", "github copilot", "github-copilot": return "Copilot"
    case "other": return "Other"
    case "cursor": return "Cursor"
    default: return nil
    }
  }

  static func sharedProvider(_ value: Any?) -> String {
    guard let label = value as? String, let name = provider(label), name != "Cursor" else {
      return "Other"
    }
    return name
  }

  static func append(_ arguments: [String], home: URL) throws {
    guard (4...5).contains(arguments.count), let provider = provider(arguments[0]),
      !arguments[1].isEmpty, arguments[1].utf8.count <= 256,
      let input = Int(arguments[2]), let output = Int(arguments[3]),
      let cached = Int(arguments.count > 4 ? arguments[4] : "0"),
      (0...1_000_000_000).contains(input), (0...1_000_000_000).contains(output),
      (0...input).contains(cached)
    else { throw BridgeError.invalidArguments }
    let file = provider == "Cursor" ? "cursor.jsonl" : "usage.jsonl"
    let folder = home.appendingPathComponent("Library/Application Support/Drift", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(file)
    var record: [String: Any] = [
      "id": arguments[1], "input": input, "output": output, "cached": cached,
    ]
    if provider != "Cursor" && provider != "Other" { record["provider"] = provider }
    var line = try JSONSerialization.data(withJSONObject: record)
    line.append(10)
    let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_NONBLOCK, 0o600)
    guard fd >= 0 else { throw BridgeError.writeFailed }
    defer { close(fd) }
    var meta = stat()
    guard fstat(fd, &meta) == 0, meta.st_mode & S_IFMT == S_IFREG else {
      throw BridgeError.writeFailed
    }
    // One append keeps concurrent tools from interleaving parts of two records.
    let written = line.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!, $0.count) }
    guard written == line.count else { throw BridgeError.writeFailed }
  }
  enum BridgeError: Error { case invalidArguments, writeFailed }
}
