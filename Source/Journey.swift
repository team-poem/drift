import Foundation

// A calendar day, not a rolling 24-hour window. This also handles daylight saving.
private func localDay(_ date: Date) -> Int {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .autoupdatingCurrent
  return calendar.ordinality(of: .day, in: .era, for: date) ?? 0
}

private func sumCounts(_ a: Int, _ b: Int) -> Int {
  let (sum, overflow) = a.addingReportingOverflow(b)
  return overflow ? Int.max : sum
}

struct WhaleProfile: Codable {
  fileprivate(set) var name: String
  fileprivate(set) var species: Int
  let seed: UInt32
  fileprivate let born: Int
  fileprivate(set) var xp = 0
  fileprivate(set) var stage = 0
  fileprivate(set) var route = 0
  fileprivate(set) var bond = 0
  fileprivate(set) var companion = -1
  fileprivate(set) var totalTokens = 0
  var km: Double { Double(totalTokens) / 1000 }

  // The first few levels take a day or two. The final levels take sustained activity.
  static func threshold(_ level: Int) -> Int {
    let n = min(100, max(1, level)) - 1
    return 24 * n + 12 * n * n / 5
  }
  var level: Int {
    if xp >= Self.threshold(100) { return 100 }
    var low = 1
    var high = 100
    while low + 1 < high {
      let middle = (low + high) / 2
      if xp < Self.threshold(middle) { high = middle } else { low = middle }
    }
    return low
  }
  var nextXP: Int {
    let current = min(99, level)
    return Self.threshold(current + 1) - Self.threshold(current)
  }
  var levelXP: Int {
    let current = level
    return current == 100 ? nextXP : xp - Self.threshold(current)
  }
  var nextStage: Int { min(Journey.stages.count - 1, stage + 1) }
  var pending: Bool {
    stage < nextStage && xp >= Self.threshold(Journey.milestones[nextStage])
  }
}

/// One on-device log for the whole pod. Only the active whale receives XP and distance.
/// Usage totals and daily bonuses stay shared so switching whales cannot reset them.
final class Journey {
  static let stages = ["Calf", "Juvenile", "Adult", "Elder", "Mythic", "Leviathan"]
  static let milestones = [1, 5, 20, 50, 75, 100]
  static let routes = ["Ocean", "Abyss", "Arctic", "Coral", "Cosmic", "Spectral"]
  static let creatures = [
    "Jellyfish", "Sea turtle", "Manta ray", "Clownfish", "Giant squid", "Anglerfish", "Nautilus",
  ]
  static let regions = [
    "Shallow Waters", "Coral Reef", "Open Ocean", "Frozen Sea", "Midnight Zone",
    "Hydrothermal Vents", "Astral Ocean",
  ]
  static let discoveryOrder = [3, 1, 2, 0, 5, 4, 6]
  static let discoveryKm: [Double] = [1, 30, 120, 360, 800, 1500, 2500]
  static let colors: [String: UInt32] = [
    "Claude Code": 0xEF956D, "Codex": 0x67C8FF, "Gemini CLI": 0xBB98FF,
    "Cursor": 0xBAC9D9, "Other": 0xFFE5AC,
  ]

  private struct Day: Codable {
    var usage: [String: Int] = [:]
    var cached = 0
    var xp = 0
    var plays = 0
    var sessions = 0
    var fresh: Int { usage.values.reduce(0, sumCounts) }
    var tokenXP: Int {
      guard fresh > 0 else { return 0 }
      return 50 + min(320, Int(sqrt(Double(fresh) / 10).rounded()))
    }
  }
  private struct Log: Codable {
    var pod: [WhaleProfile]
    var active = 0
    var autoEvolve = true
    var recent: [Int: Day] = [:]
    var achievements: [String] = []
    var workDays = 0
    var focusCount = 0
  }
  private static let key = "journey.v1"
  private let prefs: UserDefaults
  private let clock: () -> Date
  private var log: Log
  private var cachedMix: (day: Int, usage: [String: Int], color: UInt32)?
  private var day: Int { localDay(clock()) }
  private var current: Day { log.recent[day] ?? Day() }

  init(prefs: UserDefaults, clock: @escaping () -> Date = Date.init) {
    self.prefs = prefs
    self.clock = clock
    if let data = prefs.data(forKey: Self.key),
      let saved = try? PropertyListDecoder().decode(Log.self, from: data),
      saved.pod.indices.contains(saved.active),
      saved.pod.allSatisfy({ w in
        (0...3).contains(w.species) && Self.stages.indices.contains(w.stage)
          && Self.routes.indices.contains(w.route) && w.xp >= 0 && w.totalTokens >= 0
          && (w.companion == -1 || Self.creatures.indices.contains(w.companion))
      })
    {
      log = saved
      if prune(day) { save() }
    } else {
      let species = min(3, max(0, prefs.integer(forKey: "species")))
      log = Log(pod: [
        WhaleProfile(
          name: "Mochi", species: species, seed: .random(in: 1...UInt32.max),
          born: localDay(clock()))
      ])
    }
  }

  var active: Int { log.active }
  var hasStarted: Bool { prefs.data(forKey: Self.key) != nil }
  var daysTogether: String {
    let days = max(1, day - whale.born + 1)
    return days == 1 ? "1 day together" : "\(days) days together"
  }
  var whale: WhaleProfile { log.pod[active] }
  var pod: [WhaleProfile] { log.pod }
  var canAdopt: Bool { pod.contains { $0.level >= 50 } }
  var totalTokens: Int { pod.reduce(0) { sumCounts($0, $1.totalTokens) } }
  var today: [String: Int] { current.usage }
  var dailyXP: Int { current.xp }
  var cachedToday: Int { current.cached }
  var achievements: [String] { log.achievements }
  var discoveries: [Int] {
    let km = Double(totalTokens) / 1000
    return Array(Self.discoveryOrder.prefix(Self.discoveryKm.prefix { $0 <= km }.count))
  }
  var nextDiscovery: Double? { Self.discoveryKm.dropFirst(discoveries.count).first }
  var region: String { Self.regions[max(0, discoveries.count - 1)] }
  var mix: [String: Int] { recentMix().usage }
  var accent: UInt32 { recentMix().color }
  var autoEvolve: Bool {
    get { log.autoEvolve }
    set {
      log.autoEvolve = newValue
      if newValue { advance() }
      save()
    }
  }

  // Store only daily counts. Read and combine at most 30 days when usage changes.
  private func recentMix() -> (day: Int, usage: [String: Int], color: UInt32) {
    let today = day
    if let cachedMix, cachedMix.day == today { return cachedMix }
    var totals: [String: Int] = [:]
    for (key, entry) in log.recent where (today - 29...today).contains(key) {
      for (source, n) in entry.usage { totals[source] = sumCounts(totals[source] ?? 0, n) }
    }
    let count = totals.values.reduce(0.0) { $0 + Double($1) }
    var color: UInt32 = 0
    if count > 0 {
      for shift in [16, 8, 0] {
        var weighted = 0.0
        for (source, n) in totals {
          let rgb = Self.colors[source] ?? 0xFFE5AC
          weighted += Double((rgb >> shift) & 255) * Double(n)
        }
        color |= UInt32((weighted / count).rounded()) << shift
      }
    }
    let result = (today, totals, color)
    cachedMix = result
    return result
  }

  @discardableResult private func prune(_ today: Int) -> Bool {
    let oldCount = log.recent.count
    log.recent = log.recent.filter { $0.key >= today - 29 }
    return log.recent.count != oldCount
  }
  private func save() {
    if let data = try? PropertyListEncoder().encode(log) { prefs.set(data, forKey: Self.key) }
  }
  // Call on first opt-in to preserve the original seed even before the first award.
  func begin() {
    guard !hasStarted else { return }
    log.pod[0] = WhaleProfile(
      name: whale.name,
      species: min(3, max(0, prefs.integer(forKey: "species"))), seed: whale.seed, born: day)
    save()
  }

  private func cleaned(_ name: String) -> String {
    String(name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(24))
  }
  func rename(_ name: String) {
    let new = cleaned(name)
    guard !new.isEmpty, new != whale.name else { return }
    log.pod[active].name = new
    save()
  }
  func setSpecies(_ species: Int) {
    guard (0...3).contains(species), whale.species != species else { return }
    log.pod[active].species = species
    save()
  }
  func select(_ index: Int) {
    guard pod.indices.contains(index) else { return }
    log.active = index
    advance()
    save()
  }
  func adopt(_ name: String, species: Int) {
    guard canAdopt, (0...3).contains(species) else { return }
    let new = cleaned(name)
    var seed = UInt32.random(in: 1...UInt32.max)
    while pod.contains(where: { $0.seed == seed }) { seed = .random(in: 1...UInt32.max) }
    let child = WhaleProfile(
      name: new.isEmpty ? "Calf \(pod.count)" : new,
      species: species, seed: seed, born: day)
    log.pod.append(child)
    log.active = log.pod.count - 1
    save()
  }
  func setCompanion(_ index: Int) {
    guard index == -1 || discoveries.contains(index) else { return }
    log.pod[active].companion = index
    save()
  }
  func setRoute(_ index: Int) {
    guard whale.stage >= 2 && Self.routes.indices.contains(index) else { return }
    log.pod[active].route = index
    save()
  }
  func evolve(route: Int) {
    guard whale.pending, Self.routes.indices.contains(route) else { return }
    if whale.nextStage >= 2 { log.pod[active].route = route }
    log.pod[active].stage += 1
    advance()
    save()
  }
  private func advance() {
    // Even in automatic mode, pause at adulthood until the player chooses a sea.
    while autoEvolve && whale.pending && whale.nextStage != 2 {
      log.pod[active].stage += 1
    }
  }

  func tokens(_ provider: String, _ fresh: Int, _ cached: Int) {
    guard fresh > 0 || cached > 0 else { return }
    let key = day
    var entry = log.recent[key] ?? Day()
    let priorXP = entry.tokenXP
    entry.cached = sumCounts(entry.cached, max(0, cached))
    if fresh > 0 {
      let source = Self.colors[provider] == nil ? "Other" : provider
      if entry.fresh == 0 { log.workDays += 1 }
      entry.usage[source] = sumCounts(entry.usage[source] ?? 0, fresh)
      let lifetime = sumCounts(whale.totalTokens, fresh)
      log.pod[active].totalTokens = lifetime
      cachedMix = nil
    }
    let earned = entry.tokenXP - priorXP
    reward(earned, entry: entry, on: key)
  }
  func play() {
    let key = day
    var entry = log.recent[key] ?? Day()
    guard entry.plays < 3 else { return }
    entry.plays += 1
    log.pod[active].bond = min(100, whale.bond + 1)
    reward(5, entry: entry, on: key)
  }
  func focus() {
    let key = day
    var entry = log.recent[key] ?? Day()
    guard entry.sessions < 3 else { return }
    entry.sessions += 1
    log.focusCount += 1
    reward(20, entry: entry, on: key)
  }
  private func reward(_ base: Int, entry: Day, on key: Int) {
    var updated = entry
    var earned = base
    func unlock(_ name: String, when eligible: Bool) {
      if eligible && !log.achievements.contains(name) {
        log.achievements.append(name)
        earned += 30
      }
    }
    unlock("First 100 km", when: totalTokens >= 100_000)
    unlock("Seven days at sea", when: log.workDays >= 7)
    unlock("Ten focus sessions", when: log.focusCount >= 10)
    unlock("Seven seas", when: discoveries.count == Self.creatures.count)
    unlock("Best friends", when: whale.bond == 100)
    unlock("A hundred days together", when: log.workDays >= 100)
    updated.xp += earned
    if log.recent[key] == nil { prune(key) }
    log.recent[key] = updated
    log.pod[active].xp += earned
    advance()
    save()
  }
}

#if DRIFT_TEST
  extension Journey {
    static func selfTest() {
      let suite = "com.team-poem.drift.journey-tests.\(UUID().uuidString)"
      let prefs = UserDefaults(suiteName: suite)!
      defer { prefs.removePersistentDomain(forName: suite) }
      var date = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
      func passDays(_ count: Int) {
        date = Calendar.current.date(byAdding: .day, value: count, to: date)!
      }
      prefs.set(3, forKey: "species")
      let journey = Journey(prefs: prefs, clock: { date })
      prefs.set(1, forKey: "species")
      passDays(2)
      journey.begin()
      precondition(journey.whale.species == 1 && journey.daysTogether == "1 day together")
      journey.setSpecies(3)
      let firstSeed = journey.whale.seed
      precondition(journey.whale.level == 1 && journey.whale.species == 3)
      journey.tokens("Codex", 0, 200)
      precondition(journey.dailyXP == 0 && journey.cachedToday == 200 && journey.accent == 0)
      journey.tokens("Codex", 1000, 400)
      precondition(
        journey.dailyXP == 60 && journey.whale.km == 1 && journey.accent == colors["Codex"])
      journey.tokens("Claude Code", 9000, 0)
      precondition(journey.dailyXP == 82 && journey.today["Claude Code"] == 9000)
      precondition(journey.discoveries == [3] && journey.nextDiscovery == 30)
      journey.setCompanion(4)
      precondition(journey.whale.companion == -1)
      journey.setCompanion(3)
      for _ in 0..<9 {
        journey.play()
        journey.focus()
      }
      precondition(journey.whale.bond == 3 && journey.dailyXP == 157)
      precondition(journey.whale.stage == 1 && journey.whale.pending == false)
      journey.adopt("Too soon", species: 0)
      precondition(journey.pod.count == 1)
      journey.rename("  Little   Dot  ")
      passDays(1)
      let restored = Journey(prefs: prefs, clock: { date })
      precondition(restored.whale.seed == firstSeed && restored.whale.name == "Little Dot")
      precondition(restored.whale.companion == 3 && restored.dailyXP == 0)
      restored.autoEvolve = false
      restored.tokens("Gemini CLI", 1_000_000, 7)
      precondition(restored.dailyXP == 50 + 316 + 30)
      passDays(29)
      precondition(restored.mix["Codex"] == nil && restored.accent == colors["Gemini CLI"])
      for _ in 0..<20 {
        passDays(1)
        restored.tokens("Cursor", 2_000_000, 0)
        precondition(restored.dailyXP <= 430)
      }
      precondition(restored.whale.pending && restored.whale.stage == 1)
      restored.autoEvolve = true
      precondition(restored.whale.pending && restored.whale.nextStage == 2)
      restored.autoEvolve = false
      restored.evolve(route: 1)
      precondition(restored.whale.route == 1 && restored.whale.stage == 2)
      restored.evolve(route: 4)
      precondition(restored.whale.route == 4 && restored.whale.stage == 3)
      precondition(Journey(prefs: prefs, clock: { date }).whale.route == 4)
      restored.autoEvolve = true
      precondition(restored.canAdopt && restored.nextDiscovery == nil)
      restored.setRoute(2)
      restored.adopt("Dodo", species: 1)
      precondition(restored.pod.count == 2 && restored.active == 1 && restored.whale.level == 1)
      restored.tokens("Codex", 2500, 0)
      precondition(restored.whale.xp == 0 && restored.whale.totalTokens == 2500)
      restored.select(0)
      precondition(restored.whale.route == 2 && restored.whale.seed == firstSeed)
      for _ in 0..<65 {
        passDays(1)
        restored.tokens("Other", 1_500_000, 0)
      }
      precondition(restored.whale.level == 100 && restored.whale.stage == 5)
      precondition(!restored.whale.pending && restored.whale.levelXP == restored.whale.nextXP)
      precondition(restored.log.recent.count == 30)
      precondition(restored.totalTokens == restored.whale.totalTokens + 2500)
      let reloaded = Journey(prefs: prefs, clock: { date })
      precondition(reloaded.whale.xp == restored.whale.xp && reloaded.pod[1].name == "Dodo")
      print("Journey XP, caps, provider mix, evolution, discoveries, pod and persistence passed")
    }
  }
#endif
