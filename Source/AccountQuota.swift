import Foundation
import WebKit

// Only sessions created in Drift's own sign-in view participate in these checks.
enum QuotaAccount: String, CaseIterable {
  case claude, cursor, gemini, qwen

  var name: String {
    switch self {
    case .claude: return "Claude"
    case .cursor: return "Cursor"
    case .gemini: return "Gemini"
    case .qwen: return "Qwen Cloud"
    }
  }
  var domain: String {
    switch self {
    case .claude: return "claude.ai"
    case .cursor: return "cursor.com"
    case .gemini: return "google.com"
    case .qwen: return "qwencloud.com"
    }
  }
  var dashboard: URL {
    switch self {
    case .claude: return URL(string: "https://claude.ai/settings/usage")!
    case .cursor: return URL(string: "https://cursor.com/dashboard?tab=usage")!
    case .gemini: return URL(string: "https://gemini.google.com/usage")!
    case .qwen:
      return URL(string: "https://home.qwencloud.com/billing/subscription/token-plan-individual")!
    }
  }
  @MainActor var store: WKWebsiteDataStore {
    if #available(macOS 14, *) {
      let ids: [Self: String] = [
        .claude: "F9B3E6F3-4588-432E-9F4C-A0040489BA32",
        .cursor: "02E88247-90C7-42E7-9C89-85455872E250",
        .gemini: "182671A3-A942-4829-87DE-542E631EF159",
        .qwen: "AE7D140D-F692-4846-8686-FE49D3FA33D1",
      ]
      return WKWebsiteDataStore(forIdentifier: UUID(uuidString: ids[self]!)!)
    }
    return .default()
  }

  func owns(_ host: String) -> Bool {
    host == domain || host.hasSuffix("." + domain)
  }

  @MainActor func forget() async {
    let data = store
    let types = WKWebsiteDataStore.allWebsiteDataTypes()
    if #available(macOS 14, *) {
      await data.removeData(ofTypes: types, modifiedSince: .distantPast)
    } else {
      let records = await data.dataRecords(ofTypes: types)
      await data.removeData(ofTypes: types, for: records.filter { owns($0.displayName) })
    }
  }

  @MainActor func check(in sessionStore: WKWebsiteDataStore? = nil) async -> QuotaResult {
    let cookies = await (sessionStore ?? store).httpCookieStore.allCookies().filter {
      owns($0.domain)
    }
    guard !cookies.isEmpty, !Task.isCancelled else { return .init(problem: .signIn) }
    return await AccountClient().read(self, cookies: cookies)
  }
}

private final class AccountClient: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  func read(_ account: QuotaAccount, cookies: [HTTPCookie]) async -> QuotaResult {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForResource = 15
    config.urlCredentialStorage = nil
    config.urlCache = nil
    guard let jar = config.httpCookieStorage else { return .init() }
    jar.cookieAcceptPolicy = .always
    for cookie in cookies { jar.setCookie(cookie) }
    config.httpShouldSetCookies = false
    #if DRIFT_TEST
      if CommandLine.arguments.contains("--verify-quota-sessions") {
        config.protocolClasses = [QuotaFixture.self]
      }
    #endif
    let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    func load(_ request: URLRequest) async throws -> Data {
      try Task.checkCancellation()
      guard let url = request.url, url.scheme == "https", let host = url.host,
        account.owns(host), let scoped = jar.cookies(for: url), !scoped.isEmpty
      else { throw URLError(.userAuthenticationRequired) }
      var signed = request
      for (key, value) in HTTPCookie.requestHeaderFields(with: scoped) {
        signed.setValue(value, forHTTPHeaderField: key)
      }
      let (data, response) = try await session.data(for: signed)
      guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 2_097_152
      else { throw QuotaResult.Problem.http((response as? HTTPURLResponse)?.statusCode ?? 0) }
      return data
    }
    do {
      switch account {
      case .claude:
        // Only use the workspace selected in Drift's own sign-in session.
        let root = URL(string: "https://claude.ai/api/organizations")!
        let current = jar.cookies(for: account.dashboard)?.first { $0.name == "lastActiveOrg" }
        var id = current.flatMap { UUID(uuidString: $0.value) }
        if id == nil {
          let data = try await load(URLRequest(url: root))
          if let orgs = try JSONSerialization.jsonObject(with: data) as? [QuotaResult.Row] {
            guard orgs.count <= 1 else { return .init(problem: .workspace) }
            guard let uuid = orgs.first?["uuid"] as? String else { return .init(problem: .signIn) }
            id = UUID(uuidString: uuid)
          }
        }
        guard let id else { return .init() }
        let url = root.appendingPathComponent(id.uuidString.lowercased()).appendingPathComponent("usage")
        return .claude(try await load(URLRequest(url: url)))
      case .cursor:
        let summary = try await load(
          URLRequest(url: URL(string: "https://cursor.com/api/usage-summary")!))
        var request = URLRequest(
          url: URL(string: "https://cursor.com/api/dashboard/get-sand-usage-status")!)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
        let weekly = try? await load(request)
        return .cursor(summary, weekly: weekly)
      case .gemini:
        return .gemini(try await load(Self.geminiRequest()))
      case .qwen:
        let home = account.dashboard
        let site = config.httpCookieStorage?.cookies(for: home) ?? []
        func field(_ key: String) -> String? { site.first { $0.name == key }?.value }
        var token = field("sec_token")
        if token == nil, let page = try? await load(URLRequest(url: home)) {
          // The console may embed its form token in the authenticated dashboard.
          let html = String(decoding: page, as: UTF8.self)
          if let match = html.firstMatch(
            of: #/["']?sec_token["']?\s*[:=]\s*["']([^"']{1,1024})["']/#)
          {
            token = String(match.1)
          }
        }
        if token == nil {
          let info = try await load(
            URLRequest(url: URL(string: "https://home.qwencloud.com/tool/user/info.json")!))
          let row = QuotaResult.object(info)
          token =
            row["secToken"] as? String ?? (row["data"] as? QuotaResult.Row)?["secToken"] as? String
        }
        guard let token, !token.isEmpty else { return .init() }
        let request = try Self.qwenRequest(
          token, csrf: field("login_aliyunid_csrf") ?? field("csrf"),
          anonymousID: field("cna"))
        return .qwen(try await load(request))
      }
    } catch let issue as QuotaResult.Problem {
      return .init(problem: issue)
    } catch let error as URLError {
      if error.code == .userAuthenticationRequired { return .init(problem: .signIn) }
      return .init(problem: error.code == .timedOut ? .timeout : .network)
    } catch { return .init(problem: .unreported) }
  }

  private static func geminiRequest() -> URLRequest {
    var url = URLComponents(
      string:
        "https://gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery")!
    let variables =
      #"{"g1Request":{"entrypoints":["GEMINI_USAGE_SETTINGS_UPGRADE_BANNER"]},"workspaceRequest":{"recommendationsForSurfaceRequests":[]},"includeUsageLimits":true}"#
    url.queryItems = [
      URLQueryItem(
        name: "query_signature", value: "2/5lDNmBrHIZkSoin7wYb4bP/STTnKMgWgTsrorauoKeg="),
      URLQueryItem(name: "variables", value: variables),
    ]
    var request = URLRequest(url: url.url!)
    request.setValue(QuotaAccount.gemini.dashboard.absoluteString, forHTTPHeaderField: "Referer")
    return request
  }

  private static func qwenRequest(_ token: String, csrf: String?, anonymousID: String?) throws
    -> URLRequest
  {
    let api = "zeldaHttp.apikeyMgr./tokenplan/personal/api/v2/usage"
    let action = "IntlBroadScopeAspnGateway"
    let product = "sfm_bailian"
    var components = URLComponents(string: "https://cs-data.qwencloud.com/data/api.json")!
    components.queryItems = ["action": action, "product": product, "api": api, "_v": "undefined"]
      .map {
        URLQueryItem(name: $0.key, value: $0.value)
      }
    var request = URLRequest(url: components.url!)
    request.httpMethod = "POST"
    let dashboard = QuotaAccount.qwen.dashboard.absoluteString
    request.setValue(dashboard, forHTTPHeaderField: "Referer")
    request.setValue("https://home.qwencloud.com", forHTTPHeaderField: "Origin")
    request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    for header in ["x-xsrf-token", "x-csrf-token"] {
      request.setValue(csrf, forHTTPHeaderField: header)
    }
    var meta = [
      "domain": "home.qwencloud.com", "consoleSite": "QWENCLOUD", "feURL": dashboard,
      "console": "ONE_CONSOLE", "protocol": "V2", "productCode": "p_efm", "xsp_lang": "en-US",
      "feTraceId": UUID().uuidString, "userNickName": "", "userPrincipalName": "",
    ]
    meta["X-Anonymous-Id"] = anonymousID
    let envelope: [String: Any] = ["Api": api, "V": "1.0", "Data": ["cornerstoneParam": meta]]
    let params = String(
      decoding: try JSONSerialization.data(withJSONObject: envelope), as: UTF8.self)
    let form = [
      "product": product, "action": action, "region": "ap-southeast-1", "language": "en-US",
      "sec_token": token, "params": params,
    ]
    let body = form.map { key, value in
      key + "=" + (value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }.joined(separator: "&")
    request.httpBody = Data(body.utf8)
    return request
  }
}

extension QuotaResult {
  private static func window(_ used: Double?, _ end: Date?, _ minutes: Int, _ now: Date)
    -> Allowance.Window?
  {
    guard let used, (0...100).contains(used), let end, end > now,
      end.timeIntervalSince(now) < 367 * 86400
    else { return nil }
    return .init(minutes: minutes, left: Int(floor(100 - used + 1e-9)), reset: end)
  }
  private static func reading(_ key: String, _ windows: [Allowance.Window], _ now: Date) -> Self {
    guard !windows.isEmpty else { return .init(problem: .unreported) }
    return Self(values: [
      key: Allowance(
        recorded: now,
        windows: windows.sorted {
          ($0.minutes == 0 ? Int.max : $0.minutes) < ($1.minutes == 0 ? Int.max : $1.minutes)
        })
    ])
  }
  static func cursor(_ data: Data, weekly: Data? = nil, now: Date = Date()) -> Self {
    if let weekly {
      let pool = object(weekly)
      if pool["isUnified"] as? Bool == true,
        pool["includedLimitZero"] as? Bool != true,
        let w = window(
          number(pool["usagePercent"]), date(pool["nextResetTimestampUtc"]), 10080, now)
      {
        return reading("Cursor", [w], now)
      }
    }
    let row = object(data)
    guard row["isUnlimited"] as? Bool != true, let end = date(row["billingCycleEnd"]),
      let individual = row["individualUsage"] as? Row
    else { return .init() }
    for key in ["plan", "overall"] {
      guard let plan = individual[key] as? Row else { continue }
      var percent = number(plan["totalPercentUsed"])
      if percent == nil, let used = number(plan["used"]), used >= 0,
        let cap = number(plan["limit"]), cap > 0
      {
        percent = min(100, used / cap * 100)
      }
      if let w = window(percent, end, 0, now) { return reading("Cursor", [w], now) }
    }
    return .init()
  }

  static func gemini(_ data: Data, now: Date = Date()) -> Self {
    var text = String(decoding: data, as: UTF8.self)
    if text.hasPrefix(")]}'") { text.removeFirst(4) }
    guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else {
      return .init()
    }
    for chunk in (root as? [Any]) ?? [root] {
      guard let item = chunk as? Row, let data = item["data"] as? Row,
        let viewer = data["viewer"] as? Row
      else { continue }
      let scope = viewer["if_can_see_usage_limits"] as? Row ?? viewer
      guard !(viewer["if_can_see_usage_limits"] is NSNull),
        let rpc = scope["rpcs"] as? Row, let info = rpc["getUsageInfo"] as? Row,
        let pools = info["pools"] as? [Row]
      else { continue }
      var windows = [Allowance.Window]()
      for pool in pools {
        guard let kind = pool["poolType"] as? String,
          let minutes = ["GXU_FIVE_HOURLY": 300, "GXU_WEEKLY": 10080][kind],
          let fraction = number(pool["percentageUsed"]), (0...1).contains(fraction),
          let gxu = pool["gxu"] as? Row,
          let w = window(fraction * 100, date(gxu["windowRefreshesAt"]), minutes, now)
        else { continue }
        windows.append(w)
      }
      return reading("Gemini CLI", windows, now)
    }
    return .init()
  }

  static func qwen(_ data: Data, now: Date = Date()) -> Self {
    var row = object(data)
    for _ in 0..<6 {
      if row["success"] as? Bool == false || (number(row["httpStatusCode"]) ?? 200) != 200 {
        return .init()
      }
      if let nested = (row["DataV2"] ?? row["data"]) as? Row {
        row = nested
      } else if let nested = row["data"] as? String {
        row = object(Data(nested.utf8))
      } else {
        break
      }
    }
    var windows = [Allowance.Window]()
    for (period, minutes) in [("per5Hour", 300), ("per1Week", 10080), ("per1Month", 0)] {
      guard let ratio = number(row[period + "Percentage"]), (0...1).contains(ratio),
        let time = number(row[period + "ResetTime"]),
        var w = window(ratio * 100, Date(timeIntervalSince1970: time / 1000), minutes, now)
      else { continue }
      if period == "per1Month" { w.category = "monthly" }
      windows.append(w)
    }
    return reading("Qwen", windows, now)
  }
}

extension QuotaResult {
  static func claude(_ data: Data, now: Date = Date()) -> Self {
    claude(object(data), now: now)
  }
  static func claude(_ root: Row, now: Date) -> Self {
    let limits = root["limits"] as? [Row] ?? []
    var windows = [Allowance.Window]()
    for (key, kind, minutes) in [("five_hour", "session", 300), ("seven_day", "weekly_all", 10080)] {
      let candidates = [root[key] as? Row, limits.first { $0["kind"] as? String == kind }]
      for row in candidates.compactMap({ $0 }) {
        let used = number(row["utilization"]) ?? number(row["percent"])
        let end = date(row["resets_at"]) ?? number(row["resets_at"]).map {
          Date(timeIntervalSince1970: $0 < 1e11 ? $0 : $0 / 1000)
        }
        guard let w = window(used, end, minutes, now) else { continue }
        windows.append(w)
        break
      }
    }
    return reading("Claude Code", windows, now)
  }
}
