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

private struct SwimVisit: Codable {
  let lastDay, count: Int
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
  fileprivate var firstEvolutionDay, maxLevelDay: Int?
  fileprivate var visits: [Int: SwimVisit]?
  // Older builds display one companion per whale. Current choices live in Voyage.
  fileprivate(set) var companion = -1
  fileprivate(set) var totalTokens = 0
  fileprivate var hatID: String?
  fileprivate var dyeID: String?
  var hat: ShopItem? { hatID.flatMap(ShopItem.init(rawValue:)).flatMap { $0.isHat ? $0 : nil } }
  var dye: ShopItem? { dyeID.flatMap(ShopItem.init(rawValue:)).flatMap { $0.isColor ? $0 : nil } }
  var km: Double { Double(totalTokens) / 1000 }

  // The first few levels take a day or two. The final levels take sustained activity.
  static func threshold(_ level: Int) -> Int {
    let n = min(100, max(1, level)) - 1
    return 24 * n + 12 * n * n / 5
  }
  var level: Int { Self.level(at: xp) }
  static func level(at xp: Int) -> Int {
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
  var markingProgress: SeaMarkProgress {
    seaMarkProgress(Int64(xp - Self.threshold(100)))
  }
  var nextStage: Int { min(Journey.milestones.count - 1, stage + 1) }
  var pending: Bool {
    stage < nextStage && xp >= Self.threshold(Journey.milestones[nextStage])
  }
}

/// One on-device log for the whole pod. Only the active whale receives XP and distance.
/// Usage totals and daily bonuses stay shared so switching whales cannot reset them.
final class Journey {
  static let tokensPerPearl = Int(SeaPearlRate)
  static let catchXP = Int(SeaCatchXP)
  static let fullBonusCatches = 5
  static let milestones = [1, 5, 20, 50, 75, 100]
  static let routes = ["Ocean", "Abyss", "Arctic", "Coral", "Cosmic", "Spectral"]
  static let creatures = [
    "Jellyfish", "Sea turtle", "Manta ray", "Clownfish", "Giant squid", "Anglerfish", "Nautilus",
  ]
  static let seas = (0..<Int(SeaStops)).map { seaStop(Int32($0)) }
  static let regions = seas.map { String(cString: $0.name) }
  static let discoveryOrder = [3, 1, 2, 0, 5, 4, 6]
  // The shallows are always open. Their first companion appears at 1 km.
  static let regionKM = seas.map { Int($0.km) }
  static let regionLevels = seas.map { Int($0.level) }
  static let discoveryKm = [1.0] + regionKM.prefix(discoveryOrder.count).dropFirst().map(Double.init)
  static let dailySnacks = 3
  static let colors: [String: UInt32] = [
    "Claude Code": 0xEF956D, "Codex": 0x67C8FF, "Gemini CLI": 0xBB98FF,
    "Cursor": 0xBAC9D9, "OpenCode": 0x69DDAC, "Copilot": 0xFF93B6, "Other": 0xFFE5AC,
  ]

  private struct Day: Codable {
    var usage: [String: Int] = [:]
    var cached = 0
    var xp = 0
    var plays = 0
    var sessions = 0
    var huntCompleted: Bool?
    var snackXP: Int?
    var legacyPlay, legacyFocus, legacyCatch, tokenOffset, boosted, marketXP: Int?
    var playXP: Int { plays * Int(SeaPlayXP) - (legacyPlay ?? 0) * 10 }
    var focusXP: Int { sessions * Int(SeaFocusXP) - (legacyFocus ?? 0) * 20 }
    var tokenCatches: Int?  // Older journey.v1 entries omit this field.
    var fresh: Int { usage.values.reduce(0, sumCounts) }
    var catchProgress: (count: Int, xp: Int, next: Int) {
      let count = max(0, tokenCatches ?? 0)
      let full = min(count, Journey.fullBonusCatches)
      let xp = sumCounts(
        full * Journey.catchXP - 13 * (legacyCatch ?? 0) + 25 * (boosted ?? 0), count - full)
      return (count, xp, count < Journey.fullBonusCatches ? Journey.catchXP : 1)
    }
    var tokenProgress: (xp: Int, untilNext: Int?) {
      let count = fresh
      let until = Int(seaNext(UInt64(count)))
      return (min(900, Int(seaXP(UInt64(count))) - (tokenOffset ?? 0)), until == 0 ? nil : until)
    }
  }
  private struct Purchases: Codable {
    var spent = 0
    // Keep unknown item IDs readable if an older build opens a newer log.
    var owned = Set<String>()
  }
  private struct Voyage: Codable {
    var region = 0
    var legacyFrontier = 0
    // Keep the old save key. Undiscovered friends are opt-in too.
    var dismissedCompanions: Set<Int>?
    var sightings: Int32?
  }
  private struct Log: Codable {
    var voyage: Voyage?
    var pod: [WhaleProfile]
    var active = 0
    var autoEvolve = true
    var recent: [Int: Day] = [:]
    var achievements: [String] = []
    var workDays = 0
    var focusCount = 0
    var purchases: Purchases?
    var priorTokens: Int?
    var harbor: [Int64]?
  }
  private static let key = "journey.v1"
  private let prefs: UserDefaults
  private let clock: () -> Date
  private var log: Log
  private(set) var equippedCompanions: [Int] = []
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
        (0...5).contains(w.species) && Self.milestones.indices.contains(w.stage)
          && Self.routes.indices.contains(w.route) && w.xp >= 0 && w.totalTokens >= 0
          && (w.companion == -1 || Self.creatures.indices.contains(w.companion))
      })
    {
      log = saved
      if let old = saved.harbor, old.count == Int(SeaOriginalFields) {
        log.harbor = old + Array(repeating:0,count:Int(SeaFields-SeaOriginalFields))
      }
      let migrated = log.voyage == nil
      let oldWallet = log.priorTokens == nil
      if oldWallet {
        log.priorTokens = totalTokens
        for (key, var d) in log.recent {
          d.legacyPlay = d.plays
          d.legacyFocus = d.sessions
          d.legacyCatch = min(5, d.tokenCatches ?? 0)
          if d.fresh > 0 {
            let old = 50 + min(320, Int(sqrt(Double(d.fresh) / 10).rounded()))
            d.tokenOffset = d.tokenProgress.xp - old
          }
          log.recent[key] = d
        }
      }
      if migrated {
        // Earlier versions granted every region by distance alone.
        let frontier =
          Self.regionKM.prefix(Self.discoveryOrder.count).lastIndex {
            distanceKM >= Double($0)
          } ?? 0
        log.voyage = Voyage(region: frontier, legacyFrontier: frontier)
      }
      if let index = log.voyage?.region, !(0...furthestRegion).contains(index) {
        log.voyage?.region = 0
      }
      // Older releases implicitly invited every discovery. Preserve a hand-picked
      // roster or a pre-roster single companion, without inviting future finds.
      let previous = log.voyage?.dismissedCompanions
      var excluded = previous ?? Set(Self.discoveryOrder)
      if previous == nil && (migrated || oldWallet) { excluded.remove(whale.companion) }
      excluded.formUnion(Set(Self.discoveryOrder).subtracting(discoveries))
      log.voyage?.dismissedCompanions = excluded
      refreshCompanions()
      if prune(day) || migrated || oldWallet || previous != excluded { save() }
    } else {
      let species = min(5, max(0, prefs.integer(forKey: "species")))
      log = Log(
        voyage: Voyage(dismissedCompanions: Set(Self.discoveryOrder)),
        pod: [
          WhaleProfile(
            name: "Mochi", species: species, seed: .random(in: 1...UInt32.max),
            born: localDay(clock()))
        ])
      log.priorTokens = 0
    }
  }

  var active: Int { log.active }
  var hasStarted: Bool { prefs.data(forKey: Self.key) != nil }
  var yesterdayTokens: Int? { log.recent[day - 1]?.fresh }
  var ageInDays: Int { max(1, day - whale.born + 1) }
  var daysTogether: String {
    let days = ageInDays
    return tr(days == 1 ? "1 day together" : "\(days) days together", "함께한 지 \(days)일")
  }
  var memorySummary: String {
    let stroke: String
    switch schoolAnniversary(Int32(clamping: ageInDays)) {
    case 3: stroke = tr("Ripple", "잔물결")
    case 2: stroke = tr("Long glide", "긴 활강")
    case 1: stroke = tr("Double beat", "두 번의 꼬리질")
    default: return daysTogether
    }
    return daysTogether + " · " + stroke
  }
  var memoryMilestones: String {
    var moments = [String]()
    if let d = whale.firstEvolutionDay {
      moments.append(tr("First evolution on day \(d)", "\(d)일째 첫 진화"))
    }
    if let d = whale.maxLevelDay {
      moments.append(tr("Lv. 100 on day \(d)", "\(d)일째 100레벨 달성"))
    }
    return moments.joined(separator: " · ")
  }

  // Slots 0–6 are guide entries. Pod members are appended, so one record
  // on the earlier member represents a pair even after switching leaders.
  private func visitKey(_ slot: Int, _ partner: Int) -> (owner: Int, key: Int)? {
    if Self.discoveryOrder.indices.contains(slot) { return (active, slot) }
    guard slot == 7 && pod.indices.contains(partner) && partner != active else { return nil }
    return (min(active, partner), 7 + max(active, partner))
  }
  func visitDays(_ slot: Int, partner: Int = -1) -> Int {
    guard let (owner, key) = visitKey(slot, partner) else { return 0 }
    return pod[owner].visits?[key]?.count ?? 0
  }
  func visitLabel(_ slot: Int, partner: Int = -1) -> String {
    let days = visitDays(slot, partner: partner)
    return days > 0 ? tr(days == 1 ? "1 day" : "\(days) days", "\(days)일") : ""
  }
  func rememberSwim(_ mask: Int32, partner: Int) {
    let today = day
    var changed = false
    for slot in 0...7 where mask & (1 << slot) != 0 {
      guard let (owner, key) = visitKey(slot, partner) else { continue }
      let last = pod[owner].visits?[key]
      guard (last?.lastDay ?? 0) < today else { continue }
      if pod[owner].visits == nil { log.pod[owner].visits = [:] }
      log.pod[owner].visits?[key] = SwimVisit(lastDay: today, count: sumCounts(last?.count ?? 0, 1))
      changed = true
    }
    if changed { save() }
  }
  var whale: WhaleProfile { log.pod[active] }
  var pod: [WhaleProfile] { log.pod }
  var canAdopt: Bool { pod.contains { $0.level >= 50 } }
  var totalTokens: Int { pod.reduce(0) { sumCounts($0, $1.totalTokens) } }
  private var prior: Int64 { Int64(min(totalTokens, max(0, log.priorTokens ?? 0))) }
  private static let emptyMarket = Array(repeating: Int64(0), count: Int(SeaFields))
  var harbor: [Int64] {
    if let saved = log.harbor, saved.count == Int(SeaFields) { return saved }
    return Self.emptyMarket
  }
  var pearls: Int {
    let gross = Int(seaEarned(Int64(totalTokens), prior))
    return max(0, sumCounts(gross, Int(harbor[Int(SeaBonus)])) - max(0, log.purchases?.spent ?? 0))
  }
  var tokensToPearl: Int { Self.tokensPerPearl - Int(seaProgress(Int64(totalTokens), prior)) }
  var marketReady: Bool {
    let c = marketContext
    return seaAction(harbor, c, 24) == SeaClaim || seaAction(harbor, c, 25) == SeaClaim
  }
  var marketContext: SeaContext {
    SeaContext(
      now: Int64(clock().timeIntervalSince1970), balance: Int64(pearls),
      day: Int32(day), plays: Int32(playsToday), focus: Int32(focusToday),
      bond: Int32(whale.bond), friends: discoveries.isEmpty ? 0 : 1,
      maxLevel: whale.level == 100 ? 1 : 0)
  }
  @discardableResult func order(_ id: Int32, upgrade: Bool = false) -> Bool {
    var state = harbor
    let result = seaOrder(&state, marketContext, id, upgrade ? 1 : 0)
    guard result.ok != 0 else { return false }
    var purchases = log.purchases ?? Purchases()
    purchases.spent += Int(result.cost)
    log.purchases = purchases
    log.harbor = state
    if result.bond > 0 { log.pod[active].bond = min(100, whale.bond + Int(result.bond)) }
    if id == 24 { refreshCompanions() }
    if result.xp > 0 || result.bond > 0 {
      var entry = current
      entry.marketXP = (entry.marketXP ?? 0) + Int(result.xp)
      reward(Int(result.xp), entry: entry, on: day)
    } else {
      save()
    }
    return true
  }
  var playXP: Int { current.playXP }
  var focusXP: Int { current.focusXP }
  var shopXP: Int { snackXPToday + (current.marketXP ?? 0) }
  var hat: ShopItem? { harbor[Int(SeaHat)] == 0 ? whale.hat.flatMap { owns($0) ? $0 : nil } : nil }
  var dye: ShopItem? { harbor[Int(SeaSkin)] == 0 ? whale.dye.flatMap { owns($0) ? $0 : nil } : nil }
  func owns(_ item: ShopItem) -> Bool {
    item != .snack && log.purchases?.owned.contains(item.rawValue) == true
  }
  func equipped(_ item: ShopItem) -> Bool {
    (item.isHat && hat == item) || (item.isColor && dye == item)
  }
  @discardableResult func use(_ item: ShopItem) -> Bool {
    if item == .snack && (snacksLeft == 0 || whale.level == 100) { return false }
    let selection = equipped(item) ? nil : item.rawValue
    if !owns(item) {
      guard pearls >= item.price else { return false }
      var purchases = log.purchases ?? Purchases()
      purchases.spent = max(0, purchases.spent) + item.price
      if item != .snack { purchases.owned.insert(item.rawValue) }
      log.purchases = purchases
    }
    if item == .snack {
      let key = day
      var entry = log.recent[key] ?? Day()
      entry.snackXP = sumCounts(entry.snackXP ?? 0, ShopItem.snackXP)
      reward(ShopItem.snackXP, entry: entry, on: key)
      return true
    }
    log.harbor?[Int(item.isHat ? SeaHat : SeaSkin)] = 0
    if item.isHat { log.pod[active].hatID = selection }
    if item.isColor { log.pod[active].dyeID = selection }
    save()
    return true
  }

  var today: [String: Int] { current.usage }
  var dailyXP: Int { current.xp }
  var snackXPToday: Int { current.snackXP ?? 0 }
  var snacksLeft: Int {
    max(
      0, Self.dailySnacks - snackXPToday / ShopItem.snackXP - (snackXPToday % ShopItem.snackXP) / 15
    )
  }
  var newToday: Int { current.fresh }
  var tokenXPToday: Int { current.tokenProgress.xp }
  var tokensUntilXP: Int? { current.tokenProgress.untilNext }
  var catchesToday: Int { current.catchProgress.count }
  var catchXPToday: Int { current.catchProgress.xp }
  var nextCatchXP: Int { current.catchProgress.next + (harbor[Int(SeaBoost)] > 0 ? 25 : 0) }
  var playsToday: Int { current.plays }
  var focusToday: Int { current.sessions }
  var huntWon: Bool { current.huntCompleted == true }
  var cachedToday: Int { current.cached }
  var achievements: [String] { log.achievements }
  var distanceKM: Double { Double(totalTokens) / 1000 }
  var bestLevel: Int { pod.map(\.level).max() ?? 1 }
  var furthestRegion: Int {
    let km = distanceKM
    let level = bestLevel
    let old = min(Self.discoveryOrder.count - 1, log.voyage?.legacyFrontier ?? 0)
    return Self.regionKM.indices.last {
      km >= Double(Self.regionKM[$0]) && (level >= Self.regionLevels[$0] || $0 <= old)
    } ?? 0
  }
  var activeRegion: Int {
    let index = log.voyage?.region ?? 0
    return Self.regions.indices.contains(index) ? index : 0
  }
  @discardableResult func travel(to index: Int) -> Bool {
    guard Self.regions.indices.contains(index), index <= furthestRegion else { return false }
    guard index != activeRegion else { return true }
    log.voyage?.region = index
    save()
    return true
  }
  private var sightings: Int32 { log.voyage?.sightings ?? 0 }
  var sightingCount: Int { Int(encounterCount(sightings)) }
  func sighting(in region: Int) -> String? {
    guard Self.regions.indices.contains(region), sightings & (1 << region) != 0 else { return nil }
    let entry = seaEncounter(Int32(region))
    return String(cString: DriftLanguage.korean ? entry.koName : entry.name)
  }
  func recordSighting(_ bit: Int32) {
    guard bit == 1 << activeRegion, sightings & bit == 0 else { return }
    let updated = sightings | bit
    log.voyage?.sightings = updated
    save()
  }
  var discoveries: [Int] {
    guard totalTokens >= 1000 else { return [] }
    return Array(Self.discoveryOrder.prefix(furthestRegion + 1))
  }
  var nextDiscovery: Double? { Self.discoveryKm.dropFirst(discoveries.count).first }
  var region: String { Self.regions[activeRegion] }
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
      species: min(5, max(0, prefs.integer(forKey: "species"))), seed: whale.seed, born: day)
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
    guard (0...5).contains(species), whale.species != species else { return }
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
    guard canAdopt, (0...5).contains(species) else { return }
    let new = cleaned(name)
    var seed = UInt32.random(in: 1...UInt32.max)
    while pod.contains(where: { $0.seed == seed }) { seed = .random(in: 1...UInt32.max) }
    let child = WhaleProfile(
      name: new.isEmpty ? "Calf \(pod.count)" : new,
      species: species, seed: seed, born: day, companion: equippedCompanions.first ?? -1)
    log.pod.append(child)
    log.active = log.pod.count - 1
    save()
  }
  private func refreshCompanions() {
    let dismissed = log.voyage?.dismissedCompanions ?? Set(Self.discoveryOrder)
    equippedCompanions = discoveries.filter {
      !dismissed.contains($0) && ($0 != 3 || harbor[Int(SeaReturn)] == 0)
    }
    for i in log.pod.indices where !equippedCompanions.contains(log.pod[i].companion) {
      log.pod[i].companion = equippedCompanions.first ?? -1
    }
  }
  private func dismissCompanions(_ ids: Set<Int>) {
    guard ids != (log.voyage?.dismissedCompanions ?? Set(Self.discoveryOrder)) else { return }
    log.voyage?.dismissedCompanions = ids
    refreshCompanions()
    save()
  }
  func toggleCompanion(_ index: Int) {
    guard discoveries.contains(index) else { return }
    var dismissed = log.voyage?.dismissedCompanions ?? Set(Self.discoveryOrder)
    if !dismissed.insert(index).inserted { dismissed.remove(index) }
    dismissCompanions(dismissed)
  }
  func setAllCompanions(_ enabled: Bool) {
    dismissCompanions(Set(Self.discoveryOrder).subtracting(enabled ? discoveries : []))
  }
  func setCompanion(_ index: Int) {
    guard index == -1 || discoveries.contains(index) else { return }
    dismissCompanions(Set(Self.discoveryOrder.filter { $0 != index }))
  }
  func setRoute(_ index: Int) {
    guard whale.stage >= 2 && Self.routes.indices.contains(index) else { return }
    log.pod[active].route = index
    save()
  }
  func evolve(route: Int) {
    guard whale.pending, Self.routes.indices.contains(route) else { return }
    if whale.nextStage >= 2 { log.pod[active].route = route }
    advanceStage()
    advance()
    save()
  }
  private func advanceStage() {
    if whale.stage == 0 { log.pod[active].firstEvolutionDay = ageInDays }
    log.pod[active].stage += 1
  }
  private func advance() {
    // Even in automatic mode, pause at adulthood until the player chooses a sea.
    while autoEvolve && whale.pending && whale.nextStage != 2 {
      advanceStage()
    }
  }

  func tokens(_ provider: String, _ fresh: Int, _ cached: Int) {
    guard fresh > 0 || cached > 0 else { return }
    let key = day
    var entry = log.recent[key] ?? Day()
    let priorXP = entry.tokenProgress.xp
    entry.cached = sumCounts(entry.cached, max(0, cached))
    if fresh > 0 {
      let source = Self.colors[provider] == nil ? "Other" : provider
      if entry.fresh == 0 { log.workDays += 1 }
      entry.usage[source] = sumCounts(entry.usage[source] ?? 0, fresh)
      cachedMix = nil
    }
    let earned = entry.tokenProgress.xp - priorXP
    reward(earned, entry: entry, on: key, fresh: fresh)
  }
  // The caller consumes each automatic drop once. The pod shares the first five bonuses.
  @discardableResult func catchTokenFish() -> Bool {
    let key = day
    var entry = log.recent[key] ?? Day()
    guard entry.fresh > 0 else { return false }
    let progress = entry.catchProgress
    entry.tokenCatches = sumCounts(progress.count, 1)
    let bonus = nextCatchXP - progress.next
    if bonus > 0 {
      log.harbor?[Int(SeaBoost)] -= 1
      entry.boosted = (entry.boosted ?? 0) + 1
    }
    reward(progress.next + bonus, entry: entry, on: key)
    return true
  }
  func finishArcade(_ round: inout ReefRound) {
    var state = harbor
    guard reefFinish(&round,&state,Int32(day)) != 0 else { return }
    log.harbor = state
    if playsToday < 3 { play() } else { save() }
  }
  func play() {
    let key = day
    var entry = log.recent[key] ?? Day()
    guard entry.plays < 3 else { return }
    entry.plays += 1
    log.pod[active].bond = min(100, whale.bond + 1)
    reward(Int(SeaPlayXP), entry: entry, on: key)
  }
  @discardableResult func completeHunt(_ score: Int) -> Bool {
    guard score >= 5, !huntWon else { return false }
    let key = day
    var entry = log.recent[key] ?? Day()
    entry.huntCompleted = true
    log.pod[active].bond = min(100, whale.bond + 2)
    reward(15, entry: entry, on: key)
    return true
  }
  func focus() {
    let key = day
    var entry = log.recent[key] ?? Day()
    guard entry.sessions < 3 else { return }
    entry.sessions += 1
    log.focusCount += 1
    reward(Int(SeaFocusXP), entry: entry, on: key)
  }
  private func reward(_ base: Int, entry: Day, on key: Int, fresh: Int = 0) {
    // Compare unlocks before either distance or XP changes. A manual visit to
    // an earlier region should last until a new region actually opens.
    let previousRegion = furthestRegion
    let awaitingFirstCompanion = fresh > 0 && totalTokens < 1_000
    if fresh > 0 { log.pod[active].totalTokens = sumCounts(whale.totalTokens, fresh) }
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
    unlock("Best friends", when: whale.bond == 100)
    unlock("A hundred days together", when: log.workDays >= 100)
    // A level reached by this very reward can complete the final crossing.
    let belowMax = whale.xp < WhaleProfile.threshold(100)
    log.pod[active].xp += earned
    let baseEarned = earned
    let unlocked = furthestRegion
    if unlocked > previousRegion { log.voyage?.region = unlocked }
    if unlocked > previousRegion || (awaitingFirstCompanion && totalTokens >= 1_000) {
      refreshCompanions()
    }
    unlock("Seven seas", when: unlocked >= Self.discoveryOrder.count - 1)
    log.pod[active].xp += earned - baseEarned
    if belowMax && whale.xp >= WhaleProfile.threshold(100) {
      log.pod[active].maxLevelDay = ageInDays
    }
    updated.xp += earned
    if log.recent[key] == nil { prune(key) }
    log.recent[key] = updated
    advance()
    save()
  }
}

#if DRIFT_TEST
  extension Journey {
    func setTestBond(_ amount: Int) { log.pod[active].bond = amount }

    func fundTest(_ n: Int64) {
      var state = harbor
      state[Int(SeaBonus)] += n
      log.harbor = state
      save()
    }
    private static func marketTest() {
      let suite = "com.team-poem.drift.market.\(UUID().uuidString)"
      let prefs = UserDefaults(suiteName: suite)!
      defer { prefs.removePersistentDomain(forName: suite) }
      var date = Calendar.current.startOfDay(for: Date()).addingTimeInterval(36000)
      func load() -> Journey { Journey(prefs: prefs, clock: { date }) }
      let old = load()
      old.begin()
      old.log.priorTokens = nil
      old.log.purchases = Purchases(spent: 8, owned: ["santa", "sailor"])
      old.log.pod[0].hatID = "sailor"
      old.log.pod[0].totalTokens = 2_591_829
      old.log.recent[old.day] = Day(
        usage: ["Codex": 1000], xp: 112, plays: 1, sessions: 1, snackXP: 15, tokenCatches: 1)
      old.save()
      let next = load()
      precondition(
        next.pearls == 2583 && next.tokensToPearl == 3420 && next.hat == .sailor
          && next.owns(.santa))
      precondition(
        next.tokenXPToday == 60 && next.catchXPToday == 12 && next.playXP == 5 && next.focusXP == 20
          && next.snacksLeft == 2)
      next.tokens("Codex", 3419, 10000)
      let j = load()
      precondition(j.pearls == 2583 && j.tokensToPearl == 1)
      j.tokens("Codex", 1, 0)
      precondition(j.pearls == 2584 && j.use(.snack) && j.snacksLeft == 1)
      precondition(j.order(0) && j.order(0, upgrade: true) && !j.order(0, upgrade: true))
      precondition(j.hat == nil && j.use(.sailor) && j.hat == .sailor)
      precondition(j.order(19) && !j.order(19) && j.catchTokenFish() && j.catchXPToday == 62)
      precondition(j.order(17) && !j.order(16) && j.order(21) && !j.order(21))
      precondition(!j.order(25))
      j.play()
      let balance = j.pearls
      precondition(j.order(25) && j.pearls == balance + 15 && !j.order(25))
      precondition(j.order(24) && !j.order(24) && !j.order(27))
      date.addTimeInterval(7200)
      let back = load()
      precondition(back.pearls == j.pearls && back.harbor == j.harbor)
      precondition(back.order(24) && !back.order(24) && back.order(27))
      date.addTimeInterval(86400)
      precondition(back.order(21) && back.order(16) && back.order(24))
      print("Legacy wallet, daily limits, boost, goal and expedition passed")
    }
    private static func shopTest() {
      let suite = "com.team-poem.drift.shop-tests.\(UUID().uuidString)"
      let prefs = UserDefaults(suiteName: suite)!
      defer { prefs.removePersistentDomain(forName: suite) }
      var date = Date()
      func load() -> Journey { Journey(prefs: prefs, clock: { date }) }

      // Save an established pod without any shop fields, then age out the daily records.
      let legacy = load()
      legacy.begin()
      legacy.log.pod[0].xp = WhaleProfile.threshold(50)
      legacy.tokens("Codex", 19_999, 80_000)
      precondition(legacy.pearls == 0 && legacy.tokensToPearl == 1)
      precondition(ShopItem.allCases.allSatisfy { !legacy.use($0) })
      legacy.tokens("Claude Code", 880_001, 0)
      date = Calendar.current.date(byAdding: .day, value: 31, to: date)!
      let shop = load()
      precondition(shop.whale.seed == legacy.whale.seed && shop.mix.isEmpty)
      precondition(shop.pearls == 45 && shop.tokensToPearl == 20_000)
      precondition(shop.use(.sailor) && shop.equipped(.sailor) && shop.pearls == 0)
      precondition(!shop.use(.beanie) && !shop.owns(.beanie) && shop.hat == .sailor)
      precondition(shop.use(.sailor) && shop.hat == nil && shop.owns(.sailor))
      precondition(shop.use(.sailor) && shop.hat == .sailor && shop.pearls == 0)

      shop.adopt("Pip", species: 5)
      precondition(shop.active == 1 && shop.hat == nil && shop.dye == nil && shop.owns(.sailor))
      precondition(shop.use(.sailor) && shop.pearls == 0)
      shop.tokens("OpenCode", 20_000, 6000)
      precondition(shop.pearls == 1 && shop.tokensToPearl == 20_000)
      shop.tokens("Copilot", 5_480_000, 0)
      precondition(shop.use(.lagoon) && shop.pearls == 225 && shop.hat == .sailor)
      precondition(shop.use(.beanie) && shop.pearls == 155 && shop.dye == .lagoon)
      precondition(shop.use(.sunset) && shop.pearls == 60 && !shop.equipped(.lagoon))
      precondition(shop.use(.sunset) && shop.dye == nil && shop.hat == .beanie)
      precondition(shop.use(.sunset) && shop.equipped(.sunset) && shop.pearls == 60)

      let restored = load()
      precondition(restored.active == 1 && restored.hat == .beanie && restored.dye == .sunset)
      restored.select(0)
      precondition(restored.hat == .sailor && restored.dye == nil && restored.pearls == 60)
      precondition(restored.use(.lagoon) && restored.dye == .lagoon && restored.pearls == 60)
      restored.select(1)
      let xp = restored.whale.xp
      let today = restored.dailyXP
      precondition(restored.use(.snack) && restored.pearls == 30 && restored.whale.xp == xp + 80)
      precondition(!restored.owns(.snack) && !restored.equipped(.snack) && restored.dye == .sunset)
      let again = load()
      precondition(again.snackXPToday == ShopItem.snackXP)
      precondition(again.pearls == 30 && again.dailyXP == today + 80 && again.hat == .beanie)
      precondition(again.use(.snack) && again.pearls == 0 && !again.use(.snack))
      precondition(again.whale.xp == xp + 160 && again.dailyXP == today + 160)
      precondition(again.pod[0].xp == legacy.whale.xp && again.totalTokens == 6_400_000)
      let empty = load()
      precondition(empty.pearls == 0 && empty.use(.lagoon) && empty.dye == .lagoon)
      let wardrobe = ShopItem.hats + ShopItem.colors
      precondition(ShopItem.hats.count == 5 && ShopItem.colors.count == 5)
      precondition(Set(wardrobe) == Set(ShopItem.allCases).subtracting([.snack]))
      let price = wardrobe.filter { !empty.owns($0) }.reduce(0) { $0 + $1.price }
      empty.tokens("Codex", price * Journey.tokensPerPearl, 0)
      for item in wardrobe where !empty.owns(item) { precondition(empty.use(item)) }
      precondition(empty.pearls == 0)
      for hat in ShopItem.hats {
        if !empty.equipped(hat) { precondition(empty.use(hat)) }
        for color in ShopItem.colors {
          if !empty.equipped(color) { precondition(empty.use(color)) }
          let saved = load()
          precondition(saved.hat == hat && saved.dye == color && saved.pearls == 0)
        }
      }
      print("Pearls, shared purchases, 25 saved outfits and XP snacks passed")
    }
    static func testVoyage() {
      let suite = "com.team-poem.drift.maps.\(UUID().uuidString)"
      let prefs = UserDefaults(suiteName: suite)!
      defer { prefs.removePersistentDomain(forName: suite) }
      var date = Date()
      func load() -> Journey { Journey(prefs: prefs, clock: { date }) }
      let j = load()
      j.begin()
      precondition(j.activeRegion == 0 && j.furthestRegion == 0 && !j.travel(to: 1))
      precondition(!j.travel(to: -1) && !j.travel(to: 7))
      j.tokens("Codex", 3_000_000, 0)
      precondition(j.bestLevel >= 14 && j.furthestRegion == 3 && j.activeRegion == 3)
      precondition(j.equippedCompanions.isEmpty)
      precondition(j.travel(to: 2) && !j.travel(to: 4) && load().activeRegion == 2)
      for (i, km, level) in [
        (1, 30, 4), (2, 120, 8), (3, 360, 14), (4, 800, 21), (5, 1500, 30), (6, 2500, 40),
      ] {
        j.log.pod[0].xp = WhaleProfile.threshold(level) - 1
        j.log.pod[0].totalTokens = km * 1000
        precondition(!j.travel(to: i))
        j.log.pod[0].xp += 1
        j.log.pod[0].totalTokens -= 1
        precondition(!j.travel(to: i))
        // At today's XP cap, just the last token of distance must trigger travel.
        precondition(j.travel(to: 0) && j.tokensUntilXP == nil)
        j.tokens("Codex", 1, 0)
        precondition(j.activeRegion == i && load().activeRegion == i)
        precondition(j.furthestRegion == i && j.travel(to: 0) && j.travel(to: i))
        precondition(j.discoveries.count == i + 1 && j.equippedCompanions.isEmpty)
      }
      j.setAllCompanions(true)
      j.toggleCompanion(1)
      j.log.pod[0].xp = WhaleProfile.threshold(50)
      j.adopt("Pip", species: 1)
      precondition(j.bestLevel == 50 && j.whale.level == 1 && j.activeRegion == 6)
      precondition(j.equippedCompanions == [3, 2, 0, 5, 4, 6])
      precondition(j.travel(to: 1) && load().activeRegion == 1 && load().furthestRegion == 6)
      let cost = j.pearls
      for _ in 0..<3 { precondition(j.use(.snack)) }
      j.select(0)
      precondition(load().equippedCompanions == [3, 2, 0, 5, 4, 6])
      precondition(!j.use(.snack) && j.pearls == cost - 90 && load().snacksLeft == 0)
      date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
      precondition(load().snacksLeft == 3 && j.use(.snack))
      // Legacy saves have distance and a chosen companion but no map selection.
      j.log.voyage = nil
      j.log.pod[0].xp = 50
      j.log.pod[0].totalTokens = 800_000
      j.log.pod[0].companion = 5
      j.save()
      let old = load()
      precondition(old.furthestRegion == 4 && old.activeRegion == 4 && old.whale.companion == 5)
      precondition(old.equippedCompanions == [5])
      precondition(old.travel(to: 1) && load().activeRegion == 1)
      old.tokens("Codex", 2_000_000, 0)
      precondition(load().furthestRegion == 4 && load().activeRegion == 1 && !old.travel(to: 5))
      // Each later destination needs both distance and level. Its current and
      // food are the reward, so the existing collection must stop growing.
      for (i, km, level) in [
        (7, 4000, 50), (8, 6000, 60), (9, 9000, 70), (10, 13000, 80),
        (11, 18000, 90), (12, 25000, 100),
      ] {
        old.log.pod[0].totalTokens = km * 1000
        old.log.pod[0].xp = WhaleProfile.threshold(level) - 1
        precondition(old.furthestRegion == i - 1 && !old.travel(to: i))
        old.log.pod[0].xp += 1
        old.log.pod[0].totalTokens -= 1
        precondition(old.furthestRegion == i - 1 && !old.travel(to: i))
        old.tokens("Codex", 1, 0)
        precondition(old.furthestRegion == i && old.activeRegion == i && load().activeRegion == i)
        precondition(old.discoveries == Journey.discoveryOrder && old.nextDiscovery == nil)
      }
      precondition(!old.travel(to: Journey.regions.count))
      print("All thirteen regions, legacy unlocks, locked travel, adoption and daily snacks passed.")
    }
    private static func testCompanions() {
      let suite = "com.team-poem.drift.companions.\(UUID().uuidString)"
      let prefs = UserDefaults(suiteName: suite)!
      defer { prefs.removePersistentDomain(forName: suite) }
      let date = Date()
      func load() -> Journey { Journey(prefs: prefs, clock: { date }) }
      let j = load()
      j.begin()
      j.tokens("Codex", 999, 1_000_000)
      j.toggleCompanion(3)
      precondition(j.equippedCompanions.isEmpty)
      j.tokens("Codex", 1, 0)
      precondition(j.activeRegion == 0 && j.equippedCompanions.isEmpty)
      j.toggleCompanion(3)
      precondition(load().equippedCompanions == [3])
      j.toggleCompanion(3)
      j.toggleCompanion(1)  // A locked creature cannot be dismissed in advance.
      precondition(load().equippedCompanions.isEmpty)
      j.tokens("Codex", 29_000, 0)
      precondition(j.activeRegion == 1 && load().equippedCompanions.isEmpty)
      j.toggleCompanion(1)
      j.toggleCompanion(3)
      precondition(j.equippedCompanions == [3, 1])
      j.setAllCompanions(false)
      precondition(j.travel(to: 0) && load().equippedCompanions.isEmpty)
      let resumed = load()
      resumed.tokens("Codex", 1, 0)
      precondition(resumed.activeRegion == 0 && resumed.equippedCompanions.isEmpty)
      resumed.tokens("Codex", 970_000, 0)
      precondition(resumed.activeRegion == 2 && resumed.equippedCompanions.isEmpty)
      resumed.setAllCompanions(true)
      precondition(load().equippedCompanions == [3, 1, 2])

      // A 0.3.1 save has a chosen stop and one companion, but no dismissals.
      resumed.log.voyage = Voyage(region: 0)
      resumed.log.priorTokens = nil
      resumed.log.pod[0].companion = 1
      resumed.save()
      let restored = load()
      precondition(restored.activeRegion == 0 && restored.equippedCompanions == [1])
      precondition(restored.whale.companion == 1)

      // The final XP can come from any activity, even with auto-evolution off.
      restored.autoEvolve = false
      restored.log.pod[0].xp = WhaleProfile.threshold(14) - 1
      restored.save()
      let before = prefs.data(forKey: key)!
      for earn in [
        { (j: Journey) in j.play() }, { $0.focus() }, { precondition($0.catchTokenFish()) },
        { precondition($0.completeHunt(5)) }, { precondition($0.use(.snack)) },
      ] {
        prefs.set(before, forKey: key)
        let next = load()
        precondition(next.activeRegion == 0 && next.equippedCompanions == [1])
        precondition(next.furthestRegion == 2 && !next.travel(to: 3))
        earn(next)
        precondition(next.activeRegion == 3 && next.equippedCompanions == [1])
        precondition(
          load().activeRegion == 3 && load().equippedCompanions == next.equippedCompanions)
      }
      print("Automatic travel, opt-in friends and legacy choices passed.")
    }
    static func selfTest() {
      testVoyage()
      testCompanions()
      marketTest()
      shopTest()
      for level in 2...100 {
        let xp = WhaleProfile.threshold(level)
        precondition(WhaleProfile.level(at: xp - 1) == level - 1)
        precondition(WhaleProfile.level(at: xp) == level)
      }
      precondition(WhaleProfile.level(at: 0) == 1 && WhaleProfile.level(at: Int.max) == 100)
      // Check both sides of every rounding boundary, including the daily cap.
      for point in 1...850 {
        let count = 4 * point * point
        let before = Day(usage: ["Codex": count - 1]).tokenProgress
        let after = Day(usage: ["Codex": count]).tokenProgress
        precondition(before.xp == 49 + point && before.untilNext == 1)
        precondition(
          after.xp == 50 + point && after.untilNext == (point == 850 ? nil : 8 * point + 4))
      }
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
      precondition(
        !journey.catchTokenFish() && journey.tokenXPToday == 0 && journey.tokensUntilXP == 1)
      journey.tokens("Codex", 1, 400)
      precondition(journey.tokenXPToday == 50 && journey.tokensUntilXP == 3)
      journey.tokens("Codex", 999, 0)
      precondition(
        journey.dailyXP == 65 && journey.whale.km == 1 && journey.accent == colors["Codex"])
      precondition(journey.tokensUntilXP == 24)
      journey.tokens("Claude Code", 9000, 0)
      precondition(journey.dailyXP == 100 && journey.today["Claude Code"] == 9000)
      precondition(journey.discoveries == [3] && journey.nextDiscovery == 30)
      journey.setCompanion(4)
      precondition(journey.whale.companion == -1 && journey.equippedCompanions.isEmpty)
      journey.setCompanion(3)
      journey.rememberSwim(1, partner: -1)
      journey.rememberSwim(1, partner: -1)
      precondition(journey.visitDays(0) == 1 && journey.visitDays(1) == 0)
      for _ in 0..<9 {
        journey.play()
        journey.focus()
      }
      precondition(journey.whale.bond == 3 && journey.dailyXP == 265)
      precondition(journey.whale.stage == 1 && journey.whale.pending == false)
      // Before either type of catch, both optional fields are absent as in earlier saves.
      let oldSave = Journey(prefs: prefs, clock: { date })
      precondition(oldSave.whale.firstEvolutionDay == 1 && oldSave.visitDays(0) == 1)
      precondition(oldSave.whale.seed == firstSeed && oldSave.dailyXP == 265 && !oldSave.huntWon)
      precondition(
        oldSave.catchesToday == 0 && oldSave.tokenXPToday == 100 && oldSave.tokensUntilXP == 404)
      precondition(oldSave.catchXPToday == 0 && oldSave.nextCatchXP == 25)
      // Old profiles keep their age, stage and XP without guessing event dates.
      oldSave.log.pod[0].visits = nil
      oldSave.log.pod[0].firstEvolutionDay = nil
      oldSave.save()
      let prior = Journey(prefs: prefs, clock: { date })
      precondition(prior.whale.stage == 1 && prior.whale.xp == 265 && prior.ageInDays == 1)
      precondition(prior.memoryMilestones.isEmpty && prior.visitDays(0) == 0)
      precondition(journey.completeHunt(5) && !journey.completeHunt(6))
      precondition(journey.catchesToday == 0 && journey.dailyXP == 280)
      for count in 1...5 {
        if count > 1 { journey.tokens("Codex", 1000, 0) }
        let before = journey.dailyXP
        let tokens = journey.tokenXPToday
        let remaining = journey.tokensUntilXP
        precondition(journey.nextCatchXP == 25)
        precondition(journey.catchTokenFish() && journey.catchesToday == count)
        precondition(journey.catchXPToday == 25 * count)
        precondition(journey.dailyXP == before + 25 && journey.whale.xp == before + 25)
        precondition(journey.tokenXPToday == tokens && journey.tokensUntilXP == remaining)
      }
      let afterFive = Journey(prefs: prefs, clock: { date })
      precondition(afterFive.catchesToday == 5 && afterFive.huntWon && afterFive.nextCatchXP == 1)
      precondition(afterFive.catchXPToday == 125 && afterFive.dailyXP == journey.dailyXP)
      for count in 6...9 {
        afterFive.tokens("Codex", 1000, 0)
        let before = afterFive.dailyXP
        precondition(afterFive.catchTokenFish() && afterFive.catchesToday == count)
        precondition(afterFive.dailyXP == before + 1 && afterFive.whale.xp == before + 1)
        precondition(afterFive.catchXPToday == 125 + count - 5 && afterFive.nextCatchXP == 1)
      }
      let afterNine = Journey(prefs: prefs, clock: { date })
      precondition(
        afterNine.catchesToday == 9 && afterNine.catchXPToday == 129 && afterNine.nextCatchXP == 1)
      precondition(
        afterNine.dailyXP == afterFive.dailyXP && afterNine.whale.xp == afterFive.whale.xp)
      afterNine.adopt("Too soon", species: 0)
      precondition(afterNine.pod.count == 1)
      afterNine.rename("  Little   Dot  ")
      passDays(1)
      let restored = Journey(prefs: prefs, clock: { date })
      precondition(restored.whale.seed == firstSeed && restored.whale.name == "Little Dot")
      precondition(restored.whale.companion == 3 && restored.dailyXP == 0)
      precondition(restored.catchesToday == 0 && !restored.huntWon && restored.tokensUntilXP == 1)
      precondition(
        restored.catchXPToday == 0 && restored.nextCatchXP == 25 && !restored.catchTokenFish())
      restored.autoEvolve = false
      restored.tokens("Gemini CLI", 1_000_000, 7)
      precondition(restored.dailyXP == 50 + 500 + 30)
      precondition(restored.tokenXPToday == 550 && restored.tokensUntilXP == 4004)
      precondition(
        restored.catchTokenFish() && restored.catchXPToday == 25 && restored.dailyXP == 605)
      passDays(29)
      precondition(restored.mix["Codex"] == nil && restored.accent == colors["Gemini CLI"])
      for _ in 0..<12 {
        passDays(1)
        restored.tokens("Cursor", 3_000_000, 0)
        precondition(restored.dailyXP <= 960)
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
      restored.rememberSwim(128, partner: 0)
      precondition(restored.visitDays(0) == 0 && restored.visitDays(7, partner: 0) == 1)
      restored.tokens("Codex", 2500, 0)
      precondition(restored.whale.xp == 0 && restored.whale.totalTokens == 2500)
      precondition(restored.tokenXPToday == 900 && restored.tokensUntilXP == nil)
      precondition(restored.catchTokenFish() && restored.whale.xp == 25)
      restored.select(0)
      restored.rememberSwim(128, partner: 1)
      precondition(restored.visitDays(7, partner: 1) == 1)
      precondition(restored.catchesToday == 1 && restored.tokensUntilXP == nil)
      precondition(restored.whale.route == 2 && restored.whale.seed == firstSeed)
      for _ in 0..<65 {
        passDays(1)
        restored.tokens("Other", 1_500_000, 0)
      }
      restored.rememberSwim(128, partner: 1)
      precondition(restored.visitDays(7, partner: 1) == 2 && restored.yesterdayTokens == 1_500_000)
      precondition(restored.whale.firstEvolutionDay == 1 && restored.whale.maxLevelDay != nil)
      precondition(restored.whale.level == 100 && restored.whale.stage == 5)
      precondition(!restored.whale.pending && restored.whale.levelXP == restored.whale.nextXP)
      var elder = restored.whale
      for (extra, count, remaining) in [
        (0, 0, 300), (299, 0, 1), (300, 1, 900), (1199, 1, 1),
        (1200, 2, 1800), (2999, 2, 1), (3000, 3, 0), (100_000, 3, 0),
      ] {
        elder.xp = WhaleProfile.threshold(100) + extra
        let p = elder.markingProgress
        precondition(p.count == count && p.remaining == remaining)
        precondition(elder.level == 100 && elder.stage == 5 && !elder.pending)
      }
      precondition(restored.log.recent.count == 30)
      precondition(restored.totalTokens == restored.whale.totalTokens + 2500)
      let reloaded = Journey(prefs: prefs, clock: { date })
      precondition(reloaded.whale.xp == restored.whale.xp && reloaded.pod[1].name == "Dodo")
      precondition(reloaded.whale.markingProgress.count == 3 && reloaded.pod[1].markingProgress.count == 0)
      precondition(reloaded.whale.seed == firstSeed && reloaded.whale.route == 2)
      print(
        "Journey XP, token thresholds, catches, caps, provider mix, evolution, discoveries, pod and persistence passed"
      )
    }
  }
#endif
