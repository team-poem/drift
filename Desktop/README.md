# Drift for Windows and Linux

Click the whale on your desktop to see CPU load, memory, network speeds, and the tokens your AI tools have used today. If you hide the whale or turn off clicks, launch Drift again to open the dashboard. You can also open it from the system tray.

These are preview builds based on Drift 0.3.3. They use the same C pixel renderer as the Mac app. Each installation keeps its own settings and progress.

## Windows 10 and 11 · x64

Extract the ZIP to a folder you want to keep and run **Drift.exe**. You don’t need administrator privileges. This preview has no Windows code-signing certificate. If Windows blocks it, you can build from source using the instructions below.

To remove Drift, turn off **Settings → Open at login**, choose **Quit Drift**, and delete the extracted folder. Your progress stays in `%LOCALAPPDATA%\Drift`.

## Linux · x64 and ARM64

Choose x64 for `x86_64` and ARM64 for `aarch64`. The packages target Debian 12 and compatible desktop systems with GTK 3, libcurl, and an X11 display. XWayland can provide that display on a Wayland desktop. The compositor controls window positioning and stacking there. Drift cannot run on a Wayland-only session without XWayland.

Extract the archive and run `./drift --show` inside its folder. On Debian 12, install `libgtk-3-0`, `libcurl4`, and `ca-certificates` if they are missing. For Korean text, use a font such as Noto Sans CJK.

To install for your account, quit any running copy, run `sh install.sh`, and open **Drift** from the applications menu. Turn on **Open at login** from the installed copy. If you previously enabled it in a temporary folder, toggle it off and on to update the path.

To uninstall, quit Drift and run `sh install.sh --uninstall` from the extracted folder. The installer also keeps a copy of itself in `~/.local/share/team-poem-drift` by default. Your settings and progress stay in `~/.config/drift`. Drift respects `XDG_DATA_HOME` and `XDG_CONFIG_HOME`.

## Try it

- Click **View profile** and choose a whale or shark. Select **Start growing** to earn XP. Each swimmer keeps its own level and outfit.
- Open **Play** for food, a jump, a signature move, or a focus timer. You can also Alt-click your swimmer to feed it, Alt-double-click to jump, or Alt-drag to move it. Some Linux window managers reserve Alt-drag.
- Choose **Settings → Language** to switch between English and 한국어. **Click swimmer** controls pointer interaction. Food and companions always let clicks through.
- **Settings → Display alignment** lists the edges between nearby screens. Use the arrows to select a pair and move its yellow guide. The adjustment applies in both directions for that layout.
- **Map → Friends** lets you change who swims with you. A clownfish joins at 1 km. When a swimmer reaches level 4 and your pod travels 30 km, Drift takes you to Coral Reef. Use **Map** to revisit unlocked regions.
- Choose **View profile → Shop** to buy hats, colors, and XP snacks with pearls. Every 1,000 new tokens earn one pearl and count as 1 km.

Tab and the arrow keys move between buttons. Enter activates the selected button. Backspace goes back and Escape closes the dashboard.

## Connect AI tools

Start growing and click **Tokens today**. Enable only the tools you want to count. All connections start off. Drift counts new activity while it runs and keeps cached reads separate. Local logs may contain prompts and replies. Drift parses the files on your computer and saves usage totals with your progress. It doesn’t send session data to GitHub.

| Source | Local files under your home folder |
| --- | --- |
| Claude Code | `.claude/projects/**/*.jsonl` |
| Codex | `.codex/sessions/**/*.jsonl` |
| Gemini CLI | `.gemini/tmp/*/chats/session-*.json` or `.jsonl` |

Drift also recognizes absolute paths supplied through `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, and `GEMINI_CLI_HOME`. Reading is limited to 4 MiB per changed file per scan. Log formats, file rotation and delayed writes can affect the totals. Use your provider’s records for billing.

Cursor and **Other tools** accept counts through a local bridge. Enable **Other tools** and run the following example once from the app folder. It adds 1,100 new tokens and 300 cached reads to your real totals.

```powershell
.\Drift.exe --record-usage opencode demo-42 1200 200 300
```

```sh
./drift --record-usage opencode demo-42 1200 200 300
```

Pass the tool (`cursor`, `opencode`, `copilot`, or `other`), a unique request ID, input including cached reads, output, and optionally the number of cached reads. Reuse the same ID on a retry. The bridge appends those fields to `cursor.jsonl` or `usage.jsonl` next to `state.json`. Keep prompts and credentials out of the arguments.

## Updates and platform differences

Drift checks GitHub Releases at launch and every six hours by default. **Settings → Updates** lets you turn checks off. A newer release needs a package for your platform before Drift shows an update link. Quit Drift before replacing the files. On Linux, run the new installer again if you installed the previous build.

These previews use manual installation. The macOS Sparkle updater, profile card export, some games and achievements, and per-display size calibration are still Mac-only. The panel and tray tooltip show readings on Windows and Linux.

## Build from source

Use the repository or desktop source archive. From its root on Debian 12, install the build tools and prepare the pinned nlohmann/json 3.11.3 header. The preparation script checks its SHA-256 digest.

```sh
sudo apt-get install build-essential pkg-config libgtk-3-dev libcurl4-openssl-dev curl ca-certificates
sh Desktop/prepare.sh
make -C Desktop -j2 test
./build/desktop/linux/drift --smoke-test
```

The last command opens a temporary window on an X11 display for five seconds. For a headless run, install `xvfb` and `xauth`, then use `xvfb-run -a ./build/desktop/linux/drift --smoke-test`.

Cross-compile the Windows executable with the POSIX-thread variant of MinGW-w64.

```sh
sudo apt-get install g++-mingw-w64-x86-64-posix
make -C Desktop -j2 PLATFORM=windows all build-tests
```

The Windows output directory is `build/desktop/windows`. Run `test.exe`, `usage-test.exe`, `Drift.exe --self-test`, and `Drift.exe --smoke-test` on Windows or under Wine. The tests use temporary data and synthetic usage records. The smoke test does not check for updates.

Drift is licensed under Apache 2.0. The JSON parser’s MIT license is in `JSON-LICENSE.txt`.

### Package a build

Run `python3 Desktop/package.py windows-x64`, `python3 Desktop/package.py linux-x64`, or `python3 Desktop/package.py linux-arm64` after building the matching executable. Use `--binary PATH` for an executable built in another directory. The script checks the executable format and writes a new archive to `build/packages`. Use `desktop-source` for a source archive that includes the shared C headers.
