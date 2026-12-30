# Git reactions

Choose **Settings → Swimming → Advanced → Git reactions → Choose folder** and select the top-level folder of a local checkout. Drift watches one checkout at a time. Choose **Disconnect** on the same row to stop watching and forget the folder.

After a commit or push, look for a small mark on Drift’s menu bar or tray icon for about eight seconds. Your whale can make a small gesture while you’re idle. You won’t hear a sound or see a pop-up.

Drift saves the selected path locally. It checks Git metadata and reads the ends of changed reflogs, which can contain names and commit messages. It keeps no copy of those messages, reads no source files, installs no hooks and makes no network requests for this feature.

Git reactions start with new activity. A commit needs a new entry in the checkout’s HEAD reflog. A push needs an `update by push` entry in a remote-tracking reflog. Linked worktrees share remote-tracking refs. Fetches don’t trigger push reactions. Drift checks up to 128 entries under the remote reflog directory, so it can miss pushes in large repositories or when reflogs are disabled.

## Optional build and pull request signals

Your local tools can report a result by replacing the contents of Git’s `drift-event` file with one line. Use `build-ok`, `build-failed` or `pr-merged`. Drift reads only the latest result. It doesn’t poll a CI service or GitHub.

For example, after a successful build, run this in the selected checkout using Terminal or Git Bash.

```sh
event=$(git rev-parse --git-path drift-event) &&
  printf '%s\n' build-ok > "$event"
```

In PowerShell, use ASCII so the file contains only the signal.

```powershell
$event = git rev-parse --git-path drift-event
if ($LASTEXITCODE -eq 0) {
    Set-Content -LiteralPath $event -Value 'build-ok' -Encoding ascii
}
```
