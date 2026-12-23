import AppKit
@preconcurrency import Sparkle

// GitHub can tell us that a manual download exists while its feed is pending.
// Only Sparkle can create an install offer. Never use a URL from this response.
struct PublishedRelease: Decodable {
  private struct Asset: Decodable { let name: String, state: String }
  private let tag_name: String, draft: Bool, prerelease: Bool, assets: [Asset]
  static let api = URL(string: "https://api.github.com/repos/team-poem/drift/releases/latest")!
  static let page = URL(string: "https://github.com/team-poem/drift/releases/latest")!

  static func manualVersion(in data: Data) -> String? {
    guard data.count <= 512 * 1024,
      let release = try? JSONDecoder().decode(Self.self, from: data),
      !release.draft, !release.prerelease, release.tag_name.hasPrefix("v"),
      !release.assets.contains(where: { $0.name == "appcast.xml" })
    else { return nil }
    let version = String(release.tag_name.dropFirst())
    let parts = version.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3,
      parts.allSatisfy({ part in
        guard let number = UInt16(part) else { return false }
        return String(number) == part
      }),
      release.assets.contains(where: {
        $0.name == "Drift-\(version).zip" && $0.state == "uploaded"
      })
    else { return nil }
    return version
  }
}

/// Sparkle handles scheduling, signature validation, installation and relaunch.
/// Keep the signed offer in the menu instead of presenting a modal while the user works.
final class DriftUpdates: NSObject, SPUUserDriver, SPUUpdaterDelegate {
  var changed: (() -> Void)?
  private lazy var updater = SPUUpdater(
    hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
  private var started = false
  private var accept: ((SPUUserUpdateChoice) -> Void)?
  private var expiry: Timer?
  private var requestedInstall = false
  private var checkingFeed = false
  private var lastAttempt: Date?
  private var deferredUntil: Date?

  func dashboardCheckDue(at date: Date) -> Bool {
    guard automatic, !busy, !checkingFeed, !requestedInstall, !failedInstall,
      noticeVersion == nil, lookup == nil, date >= (deferredUntil ?? .distantPast)
    else { return false }
    return date.timeIntervalSince(lastAttempt ?? .distantPast) >= 600
  }

  func dashboardOpened() {
    let date = Date()
    guard started, dashboardCheckDue(at: date), updater.canCheckForUpdates else { return }
    // Reserve the check before Sparkle calls back, even on rapid reopen.
    lastAttempt = date
    updater.checkForUpdatesInBackground()
  }
  private var lookup: Task<Void, Never>?
  private(set) var manualVersion: String?
  var noticeVersion: String? { available ?? manualVersion }
  private(set) var failedInstall = false
  private var expected: UInt64 = 0, received: UInt64 = 0
  private(set) var available: String?
  private(set) var busy = false
  // Resolve the current status when the UI reads it, including after a language change.
  private var statusText = {
    tr("Updates come from GitHub Releases.", "GitHub Releases에서 업데이트를 받습니다.")
  }
  var status: String { statusText() }
  private var detailText: () -> String? = { nil }
  var detail: String? { detailText() }
  private(set) var automatic = true
  private let bundleVersion =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
  var version: String { bundleVersion ?? tr("Preview", "미리보기") }

  var buttonTitle: String {
    if available != nil { return tr("Update & Relaunch", "업데이트 후 다시 열기") }
    if busy { return status }
    return detail == nil ? tr("Check Now", "지금 확인") : tr("Try Again", "다시 시도")
  }
  var showInOverview: Bool { noticeVersion != nil || requestedInstall || failedInstall }
  func start(checkOnLaunch: Bool = true) {
    guard !started else { return }
    updater.userAgentString = "Drift/" + (bundleVersion ?? "Preview")
    updater.sendsSystemProfile = false
    do {
      try updater.start()
      started = true
      automatic = updater.automaticallyChecksForUpdates
      // Sparkle owns the hourly schedule. The dashboard only requests metadata.
      if checkOnLaunch && automatic {
        lastAttempt = Date()
        updater.checkForUpdatesInBackground()
      }
    } catch {
      fail(error)
    }
  }
  func setAutomatic(_ enabled: Bool) {
    if !started { start(checkOnLaunch: false) }
    guard started else { return }
    updater.automaticallyChecksForUpdates = enabled
    automatic = updater.automaticallyChecksForUpdates
    changed?()
  }
  func perform() {
    guard !busy else { return }
    failedInstall = false
    if let reply = accept {
      clearOffer()
      requestedInstall = true
      display(tr("Downloading…", "다운로드 중…"), busy: true)
      reply(.install)
      return
    }
    if !started { start(checkOnLaunch: false) }
    guard started, updater.canCheckForUpdates else { return }
    display(tr("Checking…", "확인 중…"), busy: true)
    updater.checkForUpdates()
  }
  private func display(
    _ message: @autoclosure @escaping () -> String, busy: Bool = false,
    detail: @autoclosure @escaping () -> String? = nil
  ) {
    self.busy = busy
    detailText = detail
    statusText = message
    changed?()
  }
  private func clearOffer() {
    expiry?.invalidate()
    expiry = nil
    accept = nil
    available = nil
  }
  func later() {
    // Reopening the dashboard must not immediately undo Later.
    deferredUntil = Date().addingTimeInterval(3600)
    if failedInstall {
      failedInstall = false
      changed?()
      return
    }
    if manualVersion != nil {
      manualVersion = nil
      display(tr("Check again when you’re ready.", "원할 때 다시 확인하세요."))
      return
    }
    guard let reply = accept else { return }
    clearOffer()
    display(tr("Update postponed. Check again when you’re ready.", "업데이트를 미뤘습니다. 원할 때 다시 확인하세요."))
    reply(.dismiss)
  }
  private func checkGitHub(_ reason: String) {
    lookup = Task { @MainActor [weak self] in
      let config = URLSessionConfiguration.ephemeral
      config.timeoutIntervalForResource = 12
      let session = URLSession(configuration: config)
      defer { session.finishTasksAndInvalidate() }
      var request = URLRequest(url: PublishedRelease.api)
      request.setValue("Drift/" + (self?.version ?? "Preview"), forHTTPHeaderField: "User-Agent")
      let result = try? await session.data(for: request)
      guard !Task.isCancelled, let self else { return }
      self.lookup = nil
      guard let (data, response) = result, response.url == PublishedRelease.api,
        (response as? HTTPURLResponse)?.statusCode == 200,
        let tag = PublishedRelease.manualVersion(in: data)
      else {
        self.display(
          tr("Couldn’t check for updates. Try again later.", "업데이트를 확인할 수 없습니다. 잠시 후 다시 시도하세요."),
          detail: reason)
        return
      }
      self.showPublishedVersion(tag)
    }
  }
  private func showPublishedVersion(_ tag: String) {
    guard (bundleVersion ?? "0.0.0").compare(tag, options: .numeric) == .orderedAscending else {
      display(tr("No newer release on GitHub.", "GitHub에 더 새 버전이 없습니다."))
      return
    }
    manualVersion = tag
    display(
      tr("Drift \(tag) is on GitHub. Manual install only.", "Drift \(tag) · GitHub에서 직접 설치할 수 있어요.")
    )
  }
  private func fail(_ error: Error) {
    guard lookup == nil else { return }
    let e = error as NSError
    let fetchFailed =
      e.domain == SUSparkleErrorDomain
      && e.code == Int(SUError.downloadError.rawValue)
    if checkingFeed && fetchFailed && !requestedInstall && available == nil {
      checkingFeed = false
      checkGitHub(e.localizedDescription)
      return
    }
    checkingFeed = false
    clearOffer()
    failedInstall = requestedInstall
    let installing = requestedInstall
    let reason = error.localizedDescription
    requestedInstall = false
    display(
      installing
        ? tr(
          "Update failed. Your current version is still running.",
          "업데이트에 실패했습니다. 현재 버전은 그대로 실행 중입니다.")
        : tr("Couldn’t check for updates. Try again later.", "업데이트를 확인할 수 없습니다. 잠시 후 다시 시도하세요."),
      detail: reason)
  }
  func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
    // Scheduled checks do not call showUserInitiatedUpdateCheck. Reset the
    // previous failure and disable duplicate requests for either type of check.
    guard available == nil, !requestedInstall else { return }
    lookup?.cancel()
    lookup = nil
    manualVersion = nil
    lastAttempt = Date()
    checkingFeed = true
    failedInstall = false
    display(tr("Checking…", "확인 중…"), busy: true)
  }
  func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
    // Background checks can end without any user-driver callback.
    let e = error as NSError
    if e.domain == SUSparkleErrorDomain && e.code == Int(SUError.noUpdateError.rawValue) {
      checkingFeed = false
      if available == nil && !requestedInstall {
        display(tr("No newer version is available for this Mac.", "이 Mac에서 사용할 수 있는 최신 버전입니다."))
      }
    } else if detail == nil {
      fail(error)
    }
  }
  func show(
    _ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void
  ) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }
  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    display(tr("Checking…", "확인 중…"), busy: true)
  }
  func showUpdateFound(
    with item: SUAppcastItem, state: SPUUserUpdateState,
    reply: @escaping (SPUUserUpdateChoice) -> Void
  ) {
    checkingFeed = false
    guard item.signingValidationStatus == .succeeded, !item.isInformationOnlyUpdate else {
      display(
        tr("This release can’t be installed.", "이 버전을 설치할 수 없습니다."),
        detail: tr("No verified update is available.", "서명을 확인한 업데이트가 없습니다."))
      reply(.dismiss)
      return
    }
    offer(item.displayVersionString, reply: reply)
  }
  private func offer(_ version: String, reply: @escaping (SPUUserUpdateChoice) -> Void) {
    clearOffer()
    manualVersion = nil
    failedInstall = false
    available = version
    accept = reply
    // End an unattended session so Sparkle can check for superseding releases.
    expiry = Timer.scheduledTimer(withTimeInterval: 86400, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated { self?.later() }
    }
    display(tr("Drift \(version) is available.", "Drift \(version) 버전으로 업데이트할 수 있습니다."))
  }
  func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate item: SUAppcastItem)
    -> Bool
  { false }
  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    checkingFeed = false
    display(tr("No newer version is available for this Mac.", "이 Mac에서 사용할 수 있는 최신 버전입니다."))
    acknowledgement()
  }
  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    fail(error)
    acknowledgement()
  }
  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    expected = 0
    received = 0
    display(tr("Downloading…", "다운로드 중…"), busy: true)
  }
  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
    expected = expectedContentLength
  }
  func showDownloadDidReceiveData(ofLength length: UInt64) {
    received &+= length
    guard expected > 0 else { return }
    let percent = Int(min(100, Double(received) * 100 / Double(expected)))
    func progress() -> String { tr("Downloading \(percent)%", "다운로드 중 \(percent)%") }
    if progress() != status { display(progress(), busy: true) }
  }
  func showDownloadDidStartExtractingUpdate() {
    display(tr("Preparing update…", "업데이트 준비 중…"), busy: true)
  }
  func showExtractionReceivedProgress(_ progress: Double) {}
  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    guard requestedInstall else {
      reply(.dismiss)
      return
    }
    display(tr("Relaunching…", "다시 여는 중…"), busy: true)
    reply(.install)
  }
  func showInstallingUpdate(
    withApplicationTerminated terminated: Bool,
    retryTerminatingApplication: @escaping () -> Void
  ) {
    display(tr("Installing…", "설치 중…"), busy: true)
  }
  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
    requestedInstall = false
    display(tr("Update installed.", "업데이트를 설치했습니다."))
    acknowledgement()
  }
  func dismissUpdateInstallation() {
    clearOffer()
    requestedInstall = false
    if busy && lookup == nil { display(tr("Check again when you’re ready.", "원할 때 다시 확인하세요.")) }
  }
  #if DRIFT_TEST
    func simulateCheck(at date: Date, enabled: Bool) {
      automatic = enabled
      lastAttempt = date
    }
    func exampleManualRelease(_ tag: String) { showPublishedVersion(tag) }
    func exampleOffer(_ reply: @escaping (SPUUserUpdateChoice) -> Void) {
      offer("0.3.3", reply: reply)
    }
  #endif
}
