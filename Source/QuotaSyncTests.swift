#if DRIFT_TEST
  import Foundation

  extension QuotaResult {
    static func testImports() {
      let now = Date(timeIntervalSince1970: 1_800_000_000)
      let iso = ISO8601DateFormatter()
      let reset = iso.string(from: now.addingTimeInterval(1200))
      func json(_ row: Row) -> Data { try! JSONSerialization.data(withJSONObject: row) }
      let codex: Row = [
        "limitId": "codex", "planType": "plus",
        "primary": ["usedPercent": 74.2, "resetsAt": Int(now.timeIntervalSince1970) + 900, "windowDurationMins": 300],
      ]
      let limits = CodexQuota.parse(["rateLimitsByLimitId": ["codex": codex]], now: now)
      precondition(limits.values["Codex"]?.windows.first?.left == 25)
      precondition(limits.values["Codex"]?.sharedPlan == true)
      let fallback = CodexQuota.parse(
        ["rateLimitsByLimitId": ["codex": ["primary": NSNull()]], "rateLimits": codex], now: now)
      precondition(fallback.values["Codex"] == limits.values["Codex"])
      var noDuration = codex
      noDuration["primary"] = ["usedPercent": 18, "resetsAt": Int(now.timeIntervalSince1970) + 100]
      let plan = CodexQuota.parse(["rateLimits": noDuration], now: now).values["Codex"]
      precondition(plan?.windows.first?.minutes == 0 && plan?.windows.first?.left == 82)
      noDuration["limitId"] = "other"
      let excluded = CodexQuota.parse(["rateLimitsByLimitId": ["codex": noDuration]], now: now)
      precondition(excluded.problem == .unreported && excluded.values.isEmpty)
      let timeout = QuotaResult(problem: .timeout)
      precondition(timeout.shouldRetry(afterRetry: false) && !timeout.shouldRetry(afterRetry: true))
      for issue in [Problem.signIn, .throttled, .denied, .unreported] {
        precondition(!QuotaResult(problem: issue).shouldRetry(afterRetry: false))
      }
      let history = QuotaSync()
      history.receive(limits, from: .codex)
      precondition(history.lastSuccess(.codex) == now)
      history.receive(.init(problem: .timeout), from: .codex)
      precondition(history.lastSuccess(.codex) == now && history.reports.isEmpty)
      precondition(history.description(.codex) == QuotaResult.Problem.timeout.title)
      precondition(Problem.http(401) == .signIn && Problem.http(403) == .denied)
      precondition(Problem.http(429) == .throttled && Problem.http(503) == .network)
      precondition(CodexQuota.parse(["rateLimits": codex], now: now.addingTimeInterval(999)).values.isEmpty)
      precondition(CodexQuota.parse(["rateLimits": ["limitId": "other"]], now: now).values.isEmpty)
      let claudeWindow: Row = ["kind": "session", "percent": 21.2, "resets_at": reset]
      let report = claude(json(["limits": [claudeWindow]]), now: now)
      precondition(report.values["Claude Code"]?.windows.first?.left == 78)
      precondition(claude(json(["limits": [claudeWindow]]), now: now.addingTimeInterval(1300)).values.isEmpty)
      var epoch = claudeWindow
      epoch["resets_at"] = Int(now.timeIntervalSince1970 + 1200) * 1000
      let mixed = claude(json(["five_hour": [:], "limits": [epoch]]), now: now)
      precondition(mixed.values["Claude Code"] == report.values["Claude Code"])
      let chat: Row = ["entitlement": 500, "percent_remaining": 84.6, "unlimited": false]
      let empty: Row = ["entitlement": 0, "percent_remaining": 0, "unlimited": false]
      let free = json([
        "quota_reset_date_utc": reset,
        "quota_snapshots": ["premium_interactions": empty, "chat": chat],
      ])
      let shared = Allowance(
        [
          "plan_type": "plus", "limit_id": "codex",
          "primary": [
            "window_minutes": 300, "used_percent": 12,
            "resets_at": Int(now.timeIntervalSince1970) + 300,
          ],
        ], date: now)
      precondition(shared?.sharedPlan == true && shared?.windows.count == 1)
      let result = copilot(free, now: now).values["Copilot"]
      precondition(result?.live(at: now).first?.left == 84)
      precondition(result?.windows.first?.category == "chat")
      precondition(result?.live(at: now.addingTimeInterval(1200)) == [])
      for bad in [true, 101, -1] as [Any] {
        var invalid = chat
        invalid["percent_remaining"] = bad
        precondition(
          copilot(
            json([
              "quota_reset_date_utc": reset,
              "quota_snapshots": ["chat": invalid],
            ]), now: now
          ).values.isEmpty)
      }
      var weekly: Row = [
        "status": "ok", "usedPercent": 25, "period": "weekly",
        "resetsAt": reset, "partialFailure": NSNull(),
      ]
      precondition(grok(json(weekly), now: now).values["Grok"]?.live(at: now).first?.left == 75)
      weekly["partialFailure"] = "failed"
      precondition(grok(json(weekly), now: now).values.isEmpty)
      let funds = deepseek(json(["balance_infos": [["currency": "USD", "total_balance": "0.00"]]]))
      precondition(funds.values.isEmpty && funds.balance == "USD 0.00")
      let summary = json([
        "billingCycleEnd": reset, "individualUsage": ["plan": ["totalPercentUsed": 0.5]],
      ])
      precondition(cursor(summary, now: now).values["Cursor"]?.windows.first?.left == 99)
      let team = json([
        "billingCycleEnd": reset, "individualUsage": ["overall": ["used": 40, "limit": 100]],
      ])
      precondition(cursor(team, now: now).values["Cursor"]?.windows.first?.left == 60)
      let pool = json(["nextResetTimestampUtc": reset, "isUnified": true, "usagePercent": 70])
      precondition(
        cursor(summary, weekly: pool, now: now).values["Cursor"]?.windows.first?.left == 30)
      precondition(cursor(summary, now: now.addingTimeInterval(1300)).values.isEmpty)
      let gem: Row = [
        "poolType": "GXU_FIVE_HOURLY", "percentageUsed": 0.29, "gxu": ["windowRefreshesAt": reset],
      ]
      let viewer = ["if_can_see_usage_limits": ["rpcs": ["getUsageInfo": ["pools": [gem]]]]]
      let wrapped = Data(")]}'\n[".utf8) + json(["data": ["viewer": viewer]]) + Data("]".utf8)
      precondition(gemini(wrapped, now: now).values["Gemini CLI"]?.windows.first?.left == 71)
      let details = [
        "per5HourPercentage": 0.03, "per5HourResetTime": (now.timeIntervalSince1970 + 900) * 1000,
      ]
      let inner = String(decoding: json(["data": details, "success": true]), as: UTF8.self)
      let payload = json(["data": ["DataV2": ["data": inner]]])
      precondition(qwen(payload, now: now).values["Qwen"]?.windows.first?.left == 97)
      precondition(qwen(json(["success": false, "data": details]), now: now).values.isEmpty)
      for api in QuotaAccount.allCases {
        precondition(api.owns(api.dashboard.host!) && !api.owns("bad" + api.domain))
      }
      precondition(QuotaSource(rawValue: "widget") == nil)
      print(
        "Quota imports passed: Codex, Claude, Copilot, Grok, DeepSeek balance and direct Cursor, Gemini and Qwen limits."
      )
    }
  }
#endif

#if DRIFT_TEST
  import WebKit

  // Route the real URLSession requests to local responses. No provider login or network access.
  final class QuotaFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
      let url = request.url!
      let reset = Date(timeIntervalSinceNow: 1800)
      let end = ISO8601DateFormatter().string(from: reset)
      let cookie = request.value(forHTTPHeaderField: "Cookie") ?? ""
      precondition(cookie.contains("driftTest=ok") && !cookie.contains("unrelated"))
      let data: Data
      switch url.host {
      case "claude.ai":
        if url.path == "/api/organizations" {
          data = Data(#"[{"uuid":"15af8216-688a-4ffc-b95a-327cff102a72"}]"#.utf8)
        } else {
          precondition(url.path == "/api/organizations/15af8216-688a-4ffc-b95a-327cff102a72/usage")
          data = Data(#"{"five_hour":{"utilization":59,"resets_at":"\#(end)"}}"#.utf8)
        }
      case "cursor.com":
        if url.path == "/api/usage-summary" {
          data = Data(
            #"{"individualUsage":{"plan":{"totalPercentUsed":59}},"billingCycleEnd":"\#(end)"}"#
              .utf8)
        } else {
          precondition(
            url.path == "/api/dashboard/get-sand-usage-status" && request.httpMethod == "POST")
          data = Data("{}".utf8)
        }
      case "gemini.google.com":
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        precondition(
          query.contains { $0.name == "variables" && $0.value!.contains("includeUsageLimits") })
        data = Data(
          #"[{"data":{"viewer":{"rpcs":{"getUsageInfo":{"pools":[{"poolType":"GXU_WEEKLY","percentageUsed":0.59,"gxu":{"windowRefreshesAt":"\#(end)"}}]}}}}}]"#
            .utf8)
      case "home.qwencloud.com":
        data = Data("<script>sec_token = 'test'</script>".utf8)
      case "cs-data.qwencloud.com":
        precondition(url.path == "/data/api.json" && request.httpMethod == "POST")
        data = Data(
          #"{"per1MonthPercentage":0.59,"per1MonthResetTime":\#(reset.timeIntervalSince1970*1000),"per5HourPercentage":0.59,"per5HourResetTime":\#(reset.timeIntervalSince1970*1000)}"#
            .utf8)
      default: preconditionFailure("Unexpected quota endpoint")
      }
      client?.urlProtocol(
        self,
        didReceive: HTTPURLResponse(
          url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!,
        cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    }

    @MainActor static func verify() async {
      QuotaResult.testImports()
      AIUsage.selfTest()
      try! await verifyLocalClaude()
      let app = SwiftWhale()
      defer {
        app.prefs.removePersistentDomain(forName: app.testDomain)
        try? FileManager.default.removeItem(at: app.testHome)
      }
      precondition(!app.monitoringAI && !app.growing)
      app.setSource("Other", true)
      precondition(app.usage.isEmpty)
      app.monitorWhilePaused = true
      let reader = app.usage["Other"]!
      try! UsageBridge.append(["other", "paused", "30000", "1000"], home: app.testHome)
      for _ in 0..<60 where app.pulse.session == 0 { try? await Task.sleep(nanoseconds: 100_000_000) }
      precondition(app.pulse.session == 31_000 && app.journey.newToday == 0 && app.bait.pending == nil)
      app.enableGrowth(true)
      precondition(!reader.isWatching && app.usage["Other"] !== reader)
      try! UsageBridge.append(["other", "active", "80", "20"], home: app.testHome)
      for _ in 0..<60 where app.journey.newToday == 0 { try? await Task.sleep(nanoseconds: 100_000_000) }
      precondition(app.journey.newToday == 100 && app.pulse.session == 31_100)
      app.enableGrowth(false)
      app.monitorWhilePaused = false
      precondition(!app.monitoringAI && app.usage.isEmpty)
      print("Session-only tracking and resuming growth without replay passed.")
      let fixture = app.testHome.appendingPathComponent("mock-codex")
      let versions = app.testHome.appendingPathComponent(".nvm/versions/node")
      for version in ["v9.0.0", "v21.0.0", "v1.2", "other"] {
        try! FileManager.default.createDirectory(
          at: versions.appendingPathComponent(version), withIntermediateDirectories: true)
      }
      precondition(CodexQuota.nodeBins(in: app.testHome) == ["v21.0.0", "v9.0.0"].map {
        versions.appendingPathComponent($0).appendingPathComponent("bin").path
      })
      let reset = Int(Date().timeIntervalSince1970) + 300
      let script = #"""
        #!/bin/sh
        [ "$1" = "app-server" ] || exit 2
        read -r init
        case "$init" in *initialize*) ;; *) exit 2 ;; esac
        echo '{"id":1,"result":{}}'
        read -r ready
        read -r query
        [ "$ready" = '{"method":"initialized"}' ] || exit 2
        [ "$query" = '{"id":2,"method":"account/rateLimits/read"}' ] || exit 2
        echo '{"id":2,"result":{"rateLimits":{"primary":{"windowDurationMins":300,"resetsAt":\#(reset),"usedPercent":42}}}}'
        """#
      try! Data(script.utf8).write(to: fixture)
      try! FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fixture.path)
      let result = CodexQuota.request(fixture.path, home: app.testHome, env: [:])
      precondition(result.values["Codex"]?.windows.first?.left == 58)
      let signedOut = script.components(separatedBy: "echo '{\"id\":2").first!
        + #"echo '{"id":2,"error":{"message":"Not signed in"}}'"#
      try! Data(signedOut.utf8).write(to: fixture)
      precondition(CodexQuota.request(fixture.path, home: app.testHome, env: [:]).problem == .signIn)
      let failed = script.components(separatedBy: "echo '{\"id\":2").first!
        + #"echo '{"id":2,"error":{"message":"Error sending request"}}'"#
      try! Data(failed.utf8).write(to: fixture)
      precondition(CodexQuota.request(fixture.path, home: app.testHome, env: [:]).problem == .network)
      var wakes = 0
      for _ in 0..<3 { app.quotaSync.afterWake { wakes += 1 } }
      for _ in 0..<50 where wakes == 0 { try? await Task.sleep(nanoseconds: 100_000_000) }
      precondition(wakes == 1)
      print("Codex CLI initialization and read-only quota request passed.")
      for account in QuotaAccount.allCases {
        let store = WKWebsiteDataStore.nonPersistent()
        let empty = await account.check(in: store)
        precondition(empty.values.isEmpty && empty.problem == .signIn)
        for (domain, name) in [("." + account.domain, "driftTest"), (".example.com", "unrelated")] {
          let cookie = HTTPCookie(properties: [
            .name: name, .value: "ok", .domain: domain, .path: "/", .secure: "TRUE",
          ])!
          await store.httpCookieStore.setCookie(cookie)
        }
        let result = await account.check(in: store)
        let reading = result.values.first!.value
        precondition(reading.live(at: Date()).first?.left == 41)
        if account == .claude {
          app.setSource("Claude Code", true)
          app.monitorWhilePaused = true
          let dir = app.testHome.appendingPathComponent(".claude/projects/sample")
          try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
          let stamp = ISO8601DateFormatter().string(from: Date().addingTimeInterval(1))
          let event = #"{"timestamp":"\#(stamp)","type":"assistant","message":{"id":"abc","usage":{"input_tokens":10}}}"#
          try! Data((event + "\n").utf8).write(to: dir.appendingPathComponent("live.jsonl"))
          app.refreshLimits()
          for _ in 0..<40 where app.usage["Claude Code"]?.link != .connected {
            try? await Task.sleep(nanoseconds: 50_000_000)
          }
          let tabs = DriftTabs(app)
          tabs.open(.sources)
          let page = tabs.page as! MenuSheet
          let tokens = tr("Tokens", "집계 중") + " · "
          precondition(page.controls["Claude Code"]?.detail == tokens + tr("Awaiting limits", "한도 대기"))
          let total = app.pulse.session
          app.quotaSync.receive(result, from: .claude)
          app.syncSelection = [.claude]
          tabs.update()
          precondition(page.controls["Claude Code"]?.detail == tokens + "41%")
          precondition(app.pulse.session == total)
          app.syncSelection = []
          app.monitorWhilePaused = false
        }
        if account == .qwen { precondition(reading.windows.map { $0.minutes } == [300, 0]) }
        print(account.name + " session and quota request passed.")
      }
    }
  }
#endif

#if DRIFT_TEST
  extension QuotaFixture {
    // Run the real status command with a temporary home. No installed Claude or
    // Drift login is involved. The only existing command in this fixture is cat.
    @MainActor static func verifyLocalClaude() async throws {
      let fm = FileManager.default
      let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? fm.removeItem(at: home) }
      let paths = ClaudePaths(home: home, env: [:])
      let custom = home.appendingPathComponent("work profile")
      let customPaths = ClaudePaths(home: home, env: ["CLAUDE_CONFIG_DIR": custom.path])
      precondition(customPaths.cache.path == custom.appendingPathComponent(".claude.json").path)
      precondition(paths.cache == home.appendingPathComponent(".claude.json"))
      try fm.createDirectory(at: paths.directory, withIntermediateDirectories: true)
      let settings = paths.directory.appendingPathComponent("settings.json")
      let original = Data(#"{"theme":"dark", "statusLine": {"type":"command","command":"/bin/cat","padding":2}}"#.utf8)
      try original.write(to: settings)
      let status = ClaudeStatusLink(directory: paths.directory, executable: Bundle.main.executableURL!)
      defer { status.shutdown() }
      let now = Date()
      let reset = Int(now.timeIntervalSince1970 + 1800)
      func cache(_ id: String, _ seconds: Double) -> Data {
        let stamp = Int64(now.addingTimeInterval(seconds).timeIntervalSince1970 * 1000)
        return Data(#"{"oauthAccount":{"accountUuid":"test"},"cachedUsageUtilization":{"accountUuid":"\#(id)","fetchedAtMs":\#(stamp),"utilization":{"five_hour":{"utilization":10,"resets_at":\#(reset)},"seven_day":{"utilization":100,"resets_at":\#(reset * 1000)}}}}"#.utf8)
      }
      for bad in [cache("test", -3601), cache("test", 90), cache("other", -10)] {
        precondition(ClaudeUsageCache.parse(bad, now: now) == nil)
      }
      try cache("test", -80).write(to: paths.cache)
      let reader = AIUsage(home: home, environment: [:])
      defer { reader.stop() }
      reader.start(enabled: ["Claude Code"]) { _,_,_ in preconditionFailure("Limits awarded tokens") }
      status.monitor(true) {}
      for _ in 0..<100 where status.state == .waiting || reader.allowance == nil {
        try await Task.sleep(nanoseconds: 30_000_000)
      }
      precondition(status.state == .active)
      precondition(reader.allowance?.live(at: now).map(\.left) == [90, 0])
      let hook = QuotaResult.object(try Data(contentsOf: settings))["statusLine"] as! QuotaResult.Row
      precondition(hook["padding"] as? Int == 2)
      let command = hook["command"] as! String
      precondition(command.contains("--claude-statusline") && command.hasSuffix("/bin/cat\n)"))
      let input = Data((#"{"session_id":"private","rate_limits":{"five_hour":{"used_percentage":32.5,"resets_at":\#(reset)}}}"# + "\r\n").utf8)
      let child = Process(), stdin = Pipe(), stdout = Pipe()
      child.executableURL = URL(fileURLWithPath: "/bin/sh")
      child.arguments = ["-c", command]
      child.environment = ["DRIFT_TEST_STATUS_HOME": home.path, "HOME": home.path, "PATH": "/usr/bin:/bin"]
      child.standardInput = stdin
      child.standardOutput = stdout
      try child.run()
      try stdin.fileHandleForWriting.write(contentsOf: input)
      try stdin.fileHandleForWriting.close()
      let output = stdout.fileHandleForReading.readDataToEndOfFile()
      child.waitUntilExit()
      precondition(child.terminationStatus == 0 && output == input)
      let report = try Data(contentsOf: Allowance.file(home))
      precondition(report.range(of: Data("private".utf8)) == nil)
      for _ in 0..<100 where reader.allowance?.windows.first?.left != 67 {
        try await Task.sleep(nanoseconds: 40_000_000)
      }
      precondition(reader.allowance?.windows.first?.left == 67)

      // The previous status command may have already exited without reading stdin.
      let relay = Process(), source = Pipe(), closed = Pipe()
      relay.executableURL = Bundle.main.executableURL!
      relay.arguments = ["--claude-statusline"]
      relay.environment = child.environment
      relay.standardInput = source
      relay.standardOutput = closed.fileHandleForWriting
      try closed.fileHandleForReading.close()
      try fm.removeItem(at: Allowance.file(home))
      try relay.run()
      try source.fileHandleForWriting.write(contentsOf: input)
      try source.fileHandleForWriting.close()
      relay.waitUntilExit()
      precondition(relay.terminationStatus == 0)
      precondition(Allowance.read(Allowance.file(home))?.windows.first?.left == 67)
      status.shutdown()
      let restored = try Data(contentsOf: settings)
      precondition(restored == original)
      print("Claude cache, automatic status line, unchanged output, closed pipe, live limits and restoration passed.")
    }
  }
#endif
