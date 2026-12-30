import AppKit

// Keep the user's choice separate from AI and growth settings. The shared
// reader starts its worker only after the user has selected a local checkout.
final class GitActivity {
  private let handle = driftGitCreate()
  private let prefs: UserDefaults
  private(set) var folder: String

  init(prefs: UserDefaults) {
    self.prefs = prefs
    folder = prefs.string(forKey: "gitFolder") ?? ""
  }

  deinit { driftGitDestroy(handle) }

  var available: Bool { driftGitState(handle) >= 0 }
  var enabled: Bool { !folder.isEmpty }
  var name: String { (folder as NSString).lastPathComponent }

  func poll() -> Int {
    enabled ? Int(driftGitPoll(handle, folder)) : 0
  }

  func selectFolder() {
    if enabled {
      folder = ""
      prefs.removeObject(forKey: "gitFolder")
      _ = driftGitPoll(handle, "")
      return
    }
    let panel = NSOpenPanel()
    panel.title = tr("Choose a Git repository", "Git 저장소 폴더 선택")
    panel.message = tr("React to commits and pushes in this folder.",
                       "이 폴더에서 커밋하거나 푸시하면 고래가 반응해요.")
    panel.prompt = tr("Choose", "선택")
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.begin { [weak self] response in
      guard let self, response == .OK, let url = panel.url, url.isFileURL else { return }
      self.folder = url.path
      self.prefs.set(self.folder, forKey: "gitFolder")
      _ = self.poll()
    }
  }
}
