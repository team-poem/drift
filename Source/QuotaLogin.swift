import AppKit
import WebKit

// Only an explicit click opens a browser. Periodic checks use no window or page renderer.
@MainActor
final class QuotaLogin: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
  let account: QuotaAccount
  private let window: NSWindow
  private let browser: WKWebView
  private let message = NSTextField(labelWithString: "")
  private let check = NSButton()
  private var connected: QuotaResult?
  private var attempt: Task<Void, Never>?
  private let completion: (QuotaResult?) -> Void

  init(_ account: QuotaAccount, completion: @escaping (QuotaResult?) -> Void) {
    self.account = account
    self.completion = completion
    let config = WKWebViewConfiguration()
    config.websiteDataStore = account.store
    browser = WKWebView(frame: .zero, configuration: config)
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 900, height: 680),
      styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    super.init()
    window.delegate = self
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 620, height: 480)
    window.center()
    browser.navigationDelegate = self
    browser.uiDelegate = self
    check.title = tr("Check limits", "한도 확인")
    check.bezelStyle = .rounded
    check.target = self
    check.action = #selector(verify)
    message.stringValue = tr(
      "Sign in to \(account.name), then check your limits.", "\(account.name)에 로그인한 뒤 한도 확인을 눌러주세요."
    )
    message.lineBreakMode = .byTruncatingTail
    let bar = NSStackView(views: [message, check])
    bar.orientation = .horizontal
    message.setContentHuggingPriority(.defaultLow, for: .horizontal)
    let root = window.contentView!
    for view in [bar, browser] {
      view.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(view)
    }
    NSLayoutConstraint.activate([
      browser.topAnchor.constraint(equalTo: root.topAnchor),
      browser.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      browser.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      browser.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -12),
      bar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
      bar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
      bar.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
    ])
    window.title = account.name
    browser.load(URLRequest(url: account.dashboard))
  }
  func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ notification: Notification) {
    attempt?.cancel()
    browser.stopLoading()
    completion(connected)
  }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = action.request.url, url.scheme == "https", let host = url.host else {
      decisionHandler(.cancel)
      return
    }
    if action.targetFrame?.isMainFrame == true { window.title = account.name + " · " + host }
    decisionHandler(.allow)
  }
  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
    for action: WKNavigationAction, windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    if action.targetFrame == nil, action.request.url?.scheme == "https" {
      webView.load(action.request)
    }
    return nil
  }
  @objc private func verify() {
    check.isEnabled = false
    message.stringValue = tr("Checking…", "확인 중")
    attempt = Task { [weak self, account] in
      let result = await account.check()
      guard !Task.isCancelled, let self else { return }
      check.isEnabled = true
      if result.values.isEmpty {
        message.stringValue = result.problem?.title ?? tr(
          "No current quota found. Check the account and plan, then retry.",
          "유효한 한도가 없어요. 계정과 요금제를 확인한 뒤 다시 시도하세요.")
      } else {
        connected = result
        window.close()
      }
    }
  }
}

extension SwiftWhale {
  @MainActor func toggleQuota(_ source: QuotaSource) {
    guard let account = source.account else {
      syncSelection.formSymmetricDifference([source])
      return
    }
    guard !clearingAccounts.contains(account) else { return }
    if syncSelection.contains(source) {
      syncSelection.remove(source)
      clearSession(account)
      return
    }
    if let quotaLogin {
      quotaLogin.show()
      return
    }
    popover?.close()
    let login = QuotaLogin(account) { [weak self] connected in
      guard let self else { return }
      self.quotaLogin = nil
      if let connected, self.monitoringAI {
        self.quotaSync.receive(connected, from: source)
        self.syncSelection.insert(source)
      } else {
        self.clearSession(account)
      }
    }
    quotaLogin = login
    login.show()
  }
  @MainActor private func clearSession(_ account: QuotaAccount) {
    clearingAccounts.insert(account)
    Task {
      await account.forget()
      clearingAccounts.remove(account)
    }
  }
}
