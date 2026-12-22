import AppKit
@preconcurrency import Sparkle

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
  var showInOverview: Bool { available != nil || requestedInstall || failedInstall }
  func start() {
    guard !started else { return }
    updater.userAgentString = "Drift/" + (bundleVersion ?? "Preview")
    updater.sendsSystemProfile = false
    do {
      try updater.start()
      started = true
      automatic = updater.automaticallyChecksForUpdates
    } catch {
      fail(error)
    }
  }
  func setAutomatic(_ enabled: Bool) {
    if !started { start() }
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
    if !started { start() }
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
    if failedInstall {
      failedInstall = false
      changed?()
      return
    }
    guard let reply = accept else { return }
    clearOffer()
    display(tr("Update postponed. Check again when you’re ready.", "업데이트를 미뤘습니다. 원할 때 다시 확인하세요."))
    reply(.dismiss)
  }
  private func fail(_ error: Error) {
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
  func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
    // Background checks can end without any user-driver callback.
    let e = error as NSError
    if e.domain == SUSparkleErrorDomain && e.code == Int(SUError.noUpdateError.rawValue) {
      if !busy && available == nil {
        display(tr("No newer version is available for this Mac.", "이 Mac에서 사용할 수 있는 최신 버전입니다."))
      }
    } else if detail == nil && !requestedInstall {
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
    if busy { display(tr("Check again when you’re ready.", "원할 때 다시 확인하세요.")) }
  }
  #if DRIFT_TEST
    func exampleOffer(_ reply: @escaping (SPUUserUpdateChoice) -> Void) {
      offer("0.3.1", reply: reply)
    }
  #endif
}
