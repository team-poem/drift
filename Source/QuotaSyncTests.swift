#if DRIFT_TEST
  import Foundation

  extension QuotaResult {
    static func testImports() {
      let now = Date(timeIntervalSince1970: 1_800_000_000)
      let iso = ISO8601DateFormatter()
      let reset = iso.string(from: now.addingTimeInterval(1200))
      func json(_ row: Row) -> Data { try! JSONSerialization.data(withJSONObject: row) }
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
        "Quota imports passed: Copilot, Grok, DeepSeek balance and direct Cursor, Gemini and Qwen limits."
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
      for account in QuotaAccount.allCases {
        let store = WKWebsiteDataStore.nonPersistent()
        let empty = await account.check(in: store)
        precondition(empty.values.isEmpty)
        for (domain, name) in [("." + account.domain, "driftTest"), (".example.com", "unrelated")] {
          let cookie = HTTPCookie(properties: [
            .name: name, .value: "ok", .domain: domain, .path: "/", .secure: "TRUE",
          ])!
          await store.httpCookieStore.setCookie(cookie)
        }
        let result = await account.check(in: store)
        let reading = result.values.first!.value
        precondition(reading.live(at: Date()).first?.left == 41)
        if account == .qwen { precondition(reading.windows.map { $0.minutes } == [300, 0]) }
        print(account.name + " session and quota request passed.")
      }
    }
  }
#endif
