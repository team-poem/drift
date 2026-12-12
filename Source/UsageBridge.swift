import Foundation

/// A command-line adapter for tools that can run a hook with per-request token counts.
enum UsageBridge {
  static let help =
    "Usage: Drift --record-usage <other|cursor> <request-id> <input> <output> [cached]"
  static func append(_ arguments: [String], home: URL) throws {
    guard (4...5).contains(arguments.count), ["other", "cursor"].contains(arguments[0]),
      !arguments[1].isEmpty, arguments[1].utf8.count <= 256,
      let input = Int(arguments[2]), let output = Int(arguments[3]),
      let cached = Int(arguments.count > 4 ? arguments[4] : "0"),
      (0...1_000_000_000).contains(input), (0...1_000_000_000).contains(output),
      (0...input).contains(cached)
    else { throw BridgeError.invalidArguments }
    let file = arguments[0] == "cursor" ? "cursor.jsonl" : "usage.jsonl"
    let folder = home.appendingPathComponent("Library/Application Support/Drift", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(file)
    var line = try JSONSerialization.data(withJSONObject: [
      "id": arguments[1], "input": input, "output": output, "cached": cached,
    ])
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
