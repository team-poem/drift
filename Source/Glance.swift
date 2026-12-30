import AppKit

struct GlanceState {
  var activity = [String: Int]()
  var trends = [String: DriftTrend]()
  var order = [String]()
  var gitEvent = 0
  var gitUntil = 0.0

  func badge(excluding shown: [String]) -> Int {
    let state = activity.filter { !shown.contains($0.key) }.values.max {
      driftSignalPriority(Int32($0)) < driftSignalPriority(Int32($1))
    } ?? 0
    return gitEvent > 0 && state != 3 && state != 5 ? gitEvent + 5 : state
  }

  func forecast(_ name: String, _ w: Allowance.Window, _ date: Date) -> Int {
    guard var trend = trends[name] else { return 0 }
    return Int(driftForecast(&trend, Int32(clamping: w.minutes), Int64(w.reset.timeIntervalSince1970),
                             Int32(w.left), Int64(date.timeIntervalSince1970)))
  }
}

func activityText(_ state: Int) -> String {
  switch state {
  case 1: return tr("Recent activity", "최근 활동")
  case 2: return tr("Working", "작업 중")
  case 3: return tr("Needs approval", "승인 대기")
  case 4: return tr("Reply complete", "응답 완료")
  case 5: return tr("Interrupted", "작업 중단")
  default: return ""
  }
}
func gitEventText(_ event: Int) -> String {
  switch event {
  case 1: return tr("Committed", "커밋 완료")
  case 2: return tr("Pushed", "푸시 완료")
  case 3: return tr("Pull request merged", "PR 병합 완료")
  case 4: return tr("Build passed", "빌드 성공")
  case 5: return tr("Build failed", "빌드 실패")
  default: return ""
  }
}
func glanceTime(_ seconds: Int) -> String {
  let mins = max(1, (seconds + 59) / 60)
  if mins >= 1440 { return "\(mins / 1440)" + tr("d ", "일 ") + "\(mins % 1440 / 60)" + tr("h", "시간") }
  if mins < 60 { return "\(mins)" + tr("m", "분") }
  return "\(mins / 60)" + tr("h", "시간") + (mins % 60 == 0 ? "" : " \(mins % 60)" + tr("m", "분"))
}

extension SwiftWhale {
  private func pollGitActivity() -> Int {
    #if DRIFT_TEST
      return 0
    #else
      return CommandLine.arguments.contains("--measure") ? 0 : gitActivity.poll()
    #endif
  }

  func sampleGlance() {
    let date = Date(), t = now()
    let enabled = monitoringAI && tokenDisplay != 3
    var changed = 0
    var next = [String: Int]()
    if enabled {
      for key in sources {
        guard let state = usage[key]?.activity, state > 0 else { continue }
        let name = Allowance.key(key)
        next[name] = state
        if glance.activity[name] != state && driftSignalPriority(Int32(state)) > driftSignalPriority(Int32(changed)) {
          changed = state
        }
      }
    }
    glance.activity = next
    if enabled && tokenDisplay == 4 {
      let synced = quotaSync.reports
      let current = quotas(synced: synced)
      let pair = current.prefix(2).map { $0.0 }
      if !pins.isEmpty || Set(pair) != Set(glance.order) { glance.order = pair }
      glance.trends = glance.trends.filter { key, _ in current.contains { $0.0 == key } }
      for (name, windows) in current {
        guard let w = windows.first, let stamp = quotaTimestamp(name, synced: synced) else { continue }
        driftObserve(&glance.trends[name, default: DriftTrend()], Int32(clamping: w.minutes),
                     Int64(w.reset.timeIntervalSince1970), Int32(w.left),
                     Int64(stamp.timeIntervalSince1970), Int64(date.timeIntervalSince1970))
      }
    } else {
      glance.order = []
      glance.trends.removeAll()
    }
    let event = pollGitActivity()
    if event > 0 {
      glance.gitEvent = event
      glance.gitUntil = t + 8
    } else if !gitActivity.enabled || t >= glance.gitUntil {
      glance.gitEvent = 0
    }
    let quiet = swimming && inputIdle && !quietPod && !resting && !paused && !sleeping && !locked
      && deadline == 0 && popover == nil && party.idle >= 3 && game == 0 && trick == 0
    let agent = [2: 6, 4: 7, 3: 8][changed] ?? 0
    driftReact(&reaction, Int32(event > 0 ? event : agent), t, quiet ? 1 : 0)
  }
  func orderedPair(_ limits: [(String, [Allowance.Window])]) -> [(String, [Allowance.Window])] {
    var pair = Array(limits.prefix(2))
    if pair.count == 2 && pins.isEmpty && glance.order == [pair[1].0, pair[0].0] {
      pair.swapAt(0, 1)
    }
    return pair
  }
  var tokenComparison: String {
    guard growing && monitoringAI && tokenDisplay != 3 else { return "" }
    let current = UsagePulse.compact(journey.newToday)
    var text = tr("Today \(current)", "오늘 \(current)")
    if let yesterday = journey.yesterdayTokens {
      let old = UsagePulse.compact(yesterday)
      text += tr("   ·   Yesterday \(old)", "   ·   어제 \(old)")
    }
    return text + tr(" tokens", " 토큰")
  }
}
