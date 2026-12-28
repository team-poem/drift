import Foundation

/// In-memory activity since launch, sampled when a tool reports token counts.
/// Reading the dashboard ages the two windows without a polling timer.
final class UsagePulse {
  struct Event {
    let provider: String
    let fresh: Int
    let cached: Int
    let date: Date
    var age: TimeInterval { max(0, -date.timeIntervalSinceNow) }
  }

  private struct Second {
    var total = 0
    var byProvider = [String: Int]()
  }

  private let clock: () -> Date
  private var stamp: Int?
  private var seconds = [Second]()
  private var hourBins = [Int]()
  private(set) var session = 0
  private(set) var sessionCached = 0
  private(set) var sessionByProvider = [String: Int]()
  private(set) var lastUsed = [String: Date]()
  private(set) var recent = [Event]()
  var latest: Event? { recent.first }

  init(clock: @escaping () -> Date = Date.init) { self.clock = clock }

  private static func sum(_ a: Int, _ b: Int) -> Int {
    let (value, overflow) = a.addingReportingOverflow(b)
    return overflow ? Int.max : value
  }

  // Reuse one slot per second. A long sleep or clock correction drops stale samples.
  @discardableResult private func advance(_ date: Date) -> Int {
    let now = max(0, Int(date.timeIntervalSince1970))
    defer { stamp = now }
    guard let last = stamp, last != now else { return now }
    if now < last || now - last >= 60 {
      seconds = []
    } else if !seconds.isEmpty {
      for tick in (last + 1)...now { seconds[tick % 60] = Second() }
    }
    if now < last || now - last >= 3600 {
      hourBins = []
    } else if !hourBins.isEmpty {
      for tick in (last + 1)...now { hourBins[tick % 3600] = 0 }
    }
    return now
  }

  func record(_ provider: String, _ fresh: Int, _ cached: Int) {
    guard fresh >= 0, cached >= 0, fresh > 0 || cached > 0 else { return }
    let date = clock()
    let tick = advance(date)
    let label = AIUsage.allProviders.contains(provider) ? provider : "Other"
    lastUsed[label] = date
    let entry = Event(provider: label, fresh: fresh, cached: cached, date: date)
    if recent.count == 12 { recent.removeLast() }
    recent.insert(entry, at: 0)
    sessionCached = Self.sum(sessionCached, cached)
    guard fresh > 0 else { return }
    session = Self.sum(session, fresh)
    sessionByProvider[label] = Self.sum(sessionByProvider[label] ?? 0, fresh)

    if seconds.isEmpty { seconds = Array(repeating: Second(), count: 60) }
    if hourBins.isEmpty { hourBins = Array(repeating: 0, count: 3600) }
    let index = tick % 60
    seconds[index].total = Self.sum(seconds[index].total, fresh)
    seconds[index].byProvider[label] = Self.sum(seconds[index].byProvider[label] ?? 0, fresh)
    hourBins[tick % 3600] = Self.sum(hourBins[tick % 3600], fresh)
  }

  var minute: Int {
    advance(clock())
    return seconds.reduce(0) { Self.sum($0, $1.total) }
  }

  var hour: Int {
    advance(clock())
    return hourBins.reduce(0, Self.sum)
  }

  var minuteByProvider: [String: Int] {
    advance(clock())
    var result = [String: Int]()
    for second in seconds {
      for (label, n) in second.byProvider { result[label] = Self.sum(result[label] ?? 0, n) }
    }
    return result
  }

  /// Sixty one-second samples in chronological order, including the current second.
  var history: [Int] {
    let current = advance(clock()) % 60
    guard !seconds.isEmpty else { return Array(repeating: 0, count: 60) }
    return (1...60).map { seconds[(current + $0) % 60].total }
  }

  static func compact(_ count: Int) -> String {
    guard count >= 1000 else { return String(max(0, count)) }
    var n = Double(count)
    for unit in ["K", "M", "B", "T", "P", "E"] {
      n /= 1000
      if n >= 999.5 { continue }
      let tenths = Int((n * 10).rounded())
      if n >= 100 || tenths % 10 == 0 { return "\(Int(n.rounded()))\(unit)" }
      return "\(tenths / 10).\(tenths % 10)\(unit)"
    }
    return String(count)
  }
}

#if DRIFT_TEST
  extension UsagePulse {
    static func selfTest() {
      var date = Date(timeIntervalSince1970: 1_735_689_599)
      let pulse = UsagePulse(clock: { date })
      precondition(pulse.history.count == 60 && pulse.latest == nil)
      pulse.record("Codex", 900, 150)
      pulse.record("Claude Code", 100, 0)
      precondition(pulse.minute == 1000 && pulse.history.last == 1000)
      precondition(pulse.sessionCached == 150 && pulse.hour == 1000)
      date.addTimeInterval(59)
      pulse.record("OpenCode", 80, 20)
      precondition(pulse.history.first == 1000 && pulse.history.last == 80)
      precondition(pulse.minuteByProvider["Codex"] == 900 && pulse.minute == 1080)
      date.addTimeInterval(1)
      pulse.record("Copilot", 0, 600)
      precondition(pulse.minuteByProvider == ["OpenCode": 80] && pulse.minute == 80)
      precondition(pulse.latest?.provider == "Copilot" && pulse.sessionCached == 770)
      precondition(pulse.hour == 1080 && pulse.history.reduce(0, +) == 80)
      date.addTimeInterval(3540)
      precondition(pulse.hour == 80 && pulse.minute == 0)
      date.addTimeInterval(59)
      precondition(pulse.hour == 0 && pulse.session == 1080)
      precondition(pulse.sessionByProvider == ["Codex": 900, "Claude Code": 100, "OpenCode": 80])
      for _ in 0..<100 { pulse.record("Claude Code", 1, 0) }
      precondition(pulse.recent.count == 12 && pulse.minute == 100 && pulse.hour == 100)
      date.addTimeInterval(-240)
      precondition(pulse.hour == 0 && pulse.minute == 0 && pulse.session == 1180)
      precondition(compact(999) == "999" && compact(1000) == "1K" && compact(1250) == "1.3K")
      precondition(compact(2_400_000) == "2.4M" && compact(1_000_000_000) == "1B")
      precondition(compact(999_500_000) == "1B" && compact(2_400_000_000) == "2.4B")
      precondition(compact(999_500) == "1M" && compact(1_100_000) == "1.1M")
      print("Usage windows, per-tool session totals, recent events and compact counts passed.")
    }
  }
#endif
