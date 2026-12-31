# Drift for Windows and Linux

Click the whale on your desktop to see CPU and RAM side by side, your AI limits or token count, and network speeds. If you hide the whale or turn off clicks, launch Drift again to open the dashboard. You can also open it from the system tray.

If **Settings → Live readings** is missing, quit Drift and install the [latest download](https://github.com/team-poem/drift/releases/latest) manually to enable signed updates.

Each installation keeps its own progress. The first time this build saves an older profile, it backs up the original as `state-v1.json` next to `state.json`. It adds a number if that backup name is taken. Your active swimmer and other species with XP or outfits become members of your pod. The pod keeps its total distance and purchases. The old format had no individual token totals or birthdays, so personal totals start at zero and the last saved day becomes the starting date.

## Windows 10 and 11 · x64

Extract the ZIP to a folder you want to keep and run **Drift.exe**. You don’t need administrator privileges. The Windows executable is unsigned. If Windows blocks it, you can build from source using the instructions below.

To remove Drift, turn off **Settings → Open at login**, choose **Quit Drift**, and delete the extracted folder. Your progress stays in `%LOCALAPPDATA%\Drift`.

## Linux · x64 and ARM64

Choose x64 for `x86_64` and ARM64 for `aarch64`. The packages target Debian 12 and compatible desktop systems with GTK 3, libcurl, XRandR, the XScreenSaver extension library and an X11 display. XWayland can provide that display on a Wayland desktop. The compositor controls window positioning and stacking there. Drift cannot run on a Wayland-only session without XWayland.

Extract the archive and run `./drift --show` inside its folder. On Debian 12, install `libgtk-3-0`, `libcurl4`, `libxss1`, `libxrandr2` and `ca-certificates` if they are missing. **Whale song** uses `paplay` or `aplay` when available. For Korean text, use a font such as Noto Sans CJK.

To install for your account, quit any running copy, run `sh install.sh`, and open **Drift** from the applications menu. Turn on **Open at login** from the installed copy. If you previously enabled it in a temporary folder, toggle it off and on to update the path.

To uninstall, quit Drift and run `sh install.sh --uninstall` from the extracted folder. The installer also keeps a copy of itself in `~/.local/share/team-poem-drift` by default. Your settings and progress stay in `~/.config/drift`. Drift respects `XDG_DATA_HOME` and `XDG_CONFIG_HOME`.

## Find your way around

Click the whale or the tray icon to open the dashboard. Right-click the tray icon for shortcuts. Tab and the arrow keys move between buttons. Enter selects a button, Backspace goes back and Escape closes the dashboard. Choose **Settings → Language** to switch between English and 한국어.

| To do this | Open |
| --- | --- |
| Change the species, color or name | **View profile → Edit** |
| Try a game or start a 5, 15, 25 or 50 minute timer | **Play** |
| Move the live readings or hide them | **Settings → Live readings → Position** |
| Change the swim path, size, speed or opacity | **Settings → Swimming** |
| Adjust the pause after crossing, CPU response, tray animation or frame rate | **Settings → Swimming → Advanced** |
| See average and peak CPU, memory or network use | Click a reading and choose **Details** or select its graph |
| Change how the whale reacts while you type | **Settings → Swimming → While typing** |
| Turn off clicks and gestures | **Settings → Swimming → Pointer gestures** |

The small strip in the corner shows the readings you choose. It lets clicks through and hides when your pointer gets close. The tray icon still opens the dashboard. Drift estimates typing from input timing and pointer movement. It doesn’t read the keys you press. Screen locks and mirrored displays can pause the animation when the desktop reports them. Use **Hide** before sharing a screen.

### Check Drift without clicking

Look for a dot beside a quota for recent activity, three bars for work in progress, **!** for an approval request, a check mark for a completed reply or a cross for an interruption. Drift shows only the events your tool reports. A quota turns amber when it falls to 10% or less or when recent use suggests you may run out before the reset. Hover over the **tray icon** for details. On Windows, the tooltip has limited space, so approval requests and interruptions come first.

To see commits and pushes, choose one local checkout under **Settings → Swimming → Advanced → Git reactions**. Drift checks local Git metadata without installing hooks. The tray icon changes for about eight seconds. Your whale can react during a break. Choose **Disconnect** to stop.

### Play with your swimmer

Hover to get your whale’s attention, stroke its back to pet it or trace a circle to trigger its signature move. Alt-click to feed it, Alt-double-click to jump or Alt-drag to move it. Some Linux window managers reserve Alt-drag.

Open **Play → Bubble slalom** and guide your swimmer through as many rings as you can in 30 seconds. Move the pointer past the ring so the swimmer’s nose crosses the far side. A pass earns one point. Consecutive gold centers earn two, three, then four points per pass. After every fourth ring, the next one appears on a neighboring display if one is connected.

Open **Play → More games** for two untimed games, **Deep dive** and **Shell pairs**. With growth on, the first win in each game earns six pearls a day. Find shields, magnets, clocks and shells in **Shop → Gear**.

In **Play → Fish Hunt**, guide the whale to the glowing ring. Catch five meals in 20 seconds to earn the daily bonus. In **Play → More games → Hearts**, wait for the whale’s head to reach the pointer, then move at least 80 pixels away to score again. **Play → Moves** lists the eight moves and their unlock levels. Only **Whale song** plays audio.

In **Free swim**, your swimmer occasionally tilts onto its side, stretches its fins, glances toward you or flicks its tail twice. These small movements happen during pauses in your work, even with **Idle actions** off. They fade when you type or move the pointer.

Turn on **Settings → Swimming → Advanced → Idle actions** for a glimpse of each species’ habits between tasks. The humpback surfaces for air, the orca rolls onto its side and the sperm whale rests upright. The beluga nods, the great white banks toward you and the whale shark skims with its mouth open. Your swimmer occasionally performs its signature move too. It may greet you in the morning or when you come back after five minutes away. If you keep typing or moving the pointer, it skips the greeting. Idle actions are off by default.

With **Idle actions** on, a swimmer you’ve raised to a bond of 15 or more can come over for a look in **Free swim**. Leave the pointer still somewhere ahead of it on the same display. It may swim closer, lift its head and spread its fins. It stops short of the pointer and breaks off the visit as soon as you move it. From 10 p.m. to 6 a.m. local time, whales take longer, shallower breaths. Sharks stay underwater.

### Raise a calf

Choose **View profile → Start growing**. Play, finish a focus timer or connect an AI tool to earn XP. Under **Growth**, check the daily breakdown, see achievements and preview evolution. At level 20, choose the markings for your adult swimmer. At level 50, **Pod → Adopt** lets you name a second swimmer. Use **Swim together** to bring a pod member along.

While you’re idle, a thin bar above your swimmer shows progress toward the next level. Automatic catches turn the bar gold. When you level up, the new level appears above the bar. You can hide it under **Settings → Live readings → Show XP above whale**.

Every 1,000 new tokens add 1 km. Every 20,000 earn one pearl. Existing balances and purchases carry over. Choose **Shop → Basics** for hats, colors and XP snacks. Hover to preview an item, click to keep the preview and confirm to buy or equip it.

In **Shop → Today**, open **Deals** for daily discounts or **Quests & trips** to send a scout and collect rewards. A dot beside **Today** means you have a reward to claim. [See prices and rewards](../Source/Growth.md#shop)

**View profile → Edit → More → Save PNG** saves a 960 × 1000 card. Token totals and the last 30 days of usage by tool are separate options. Both start off.

**View profile** shows your swimmer’s personality once you start growing. A curious swimmer studies a meal before chasing it. An easygoing one glides longer and a playful one often kicks twice. Watch a pair climb together. Each swimmer keeps its own rhythm, and the head levels out before the tail.

If you’ve set **While typing** to fade or dive, your swimmer starts heading toward the top or bottom edge after about three seconds of typing in **Free swim**. It resumes exploring when you pause.

In **Free swim**, your swimmer favors quieter displays and tries to avoid areas where you’ve been moving the pointer or dragging a selection. You can still point directly at the swimmer to click it. Drift keeps up to 12 patches of recent activity in memory. They fade within 20 seconds of the last movement or drag.

At level 100, extra XP unlocks [three new markings](../Source/Growth.md#after-level-100). You keep the XP you earned before updating.

### Travel and companions

Open **Map** to explore [13 regions](../Source/Growth.md#explore-with-your-pod). After the first kilometer, a clownfish appears in your field guide. At level 4 and 30 km, Drift takes your pod to Coral Reef. You can revisit any open region. Your whale can also repeat a stroke it learned in another region.

Your whale swims solo by default. Choose companions in **Map → Friends** or **Settings → Swimming → Field guide**. Close the dashboard and leave the keyboard and pointer still. One friend joins at 3 seconds, a second at 10 and a third at 20. At 40 seconds, the rest of your selection starts to join. One friend at a time can pull ahead, circle back or answer a nod. Friends stay close to your whale and fade out when you type, use the pointer or start a focus timer. A second whale takes priority over friends.

To see local wildlife while swimming solo, set **Nearby life** in the same guide to **While charging** or **Always**. The default is **Never**. With growth on, long breaks can reveal a rare sighting in each of the 13 regions. The scene starts after 100 to 219 seconds without input and lasts up to 14 seconds. The field guide counts your sightings. Select a region on the map to see what you spotted there.

After five minutes of inactivity, the swimmers slow down. Drift lowers its frame rate and holds off on new automatic food drops. Using the keyboard or pointer ends the rest.

### Line up your displays

If one screen is in portrait orientation, select the pair and match the tops, centers or bottoms of the displays as they sit on your desk. Fine-tune the yellow guides, preview both directions and save.

Open **Settings → Display alignment** and use the arrows to choose a pair. Match the yellow guides with **Height** or **Horizontal**, then match the blue spacing with **Whale size**. Select **Preview both ways** to see the crossing. Each edge keeps its own adjustments. **Save** applies all pairs. **Cancel** discards unsaved changes.

## Connect AI tools

Open **Settings → AI tools**. Start growing or choose **Track AI without growth**. With growth off, activity counts toward this session only and earns no XP, pearls or food. Enable only the tools you want to count. All connections start off. Drift counts new activity while it runs and keeps cached reads separate. Local logs may contain prompts and replies. Drift parses the files on your computer and saves usage totals with your progress. It doesn’t send session data to GitHub.

| Source | Local files under your home folder |
| --- | --- |
| Claude Code | `.claude/projects/**/*.jsonl` |
| Codex | `.codex/sessions/**/*.jsonl` |
| Gemini CLI | `.gemini/tmp/*/chats/session-*.json` or `.jsonl` |
| Cursor | `Cursor/User/globalStorage/state.vscdb` in the configuration folder |
| OpenCode | `.local/share/opencode/opencode.db` (v1 and v2 message tables) |
| Copilot | `.copilot/session-store.db` and `Code/User/globalStorage/github.copilot-chat/agent-traces.db` in the configuration folder for VS Code |

For Cursor and Copilot Chat, the configuration folder is `%APPDATA%` on Windows and `$XDG_CONFIG_HOME` (usually `~/.config`) on Linux. Drift also recognizes absolute paths in `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_CLI_HOME`, `COPILOT_HOME`, `OPENCODE_DATA_DIR` and `XDG_DATA_HOME`.

**Waiting** means Drift found the local source and is waiting for new activity. **Connected** means it has received tokens since you enabled the tool. **No local data** means the expected folder or database is missing. **No counts** means the latest record has no usable token counts. **Can't read** means Drift couldn’t read the file or recognize its schema. Drift retries automatically.

Cursor can save replies with zero counters. Copilot CLI needs the `assistant_usage_events` table. VS Code Chat needs local chat spans with token counts in `agent-traces.db`. Inline completions and cloud-only sessions may not appear. Drift counts tokens locally without requiring a dashboard login.

Log reads are limited to 4 MiB per changed file per scan. Log formats, file rotation and delayed writes can affect the totals. Use your provider’s records for billing.

Open **Tokens today** or **AI limits** to compare new and cached tokens by tool for today, the last minute or the current session. **Details** shows a chart, the last hour’s total, progress toward the next XP point and the next food drop. Hover over a bar to inspect one second. OpenCode and Copilot have separate rows. Older combined counts stay under **Other**.

### Remaining limits

In **Settings → Live readings**, set **AI display** to **Limits**. The top row shows an icon and the percentage left in the shortest active window for up to two recently used tools. RAM and CPU usage appear below. The dashboard counts additional tools with **+N**. **Pin tools** gives up to two tools priority. Choose **Automatic** to clear both pins. A missing report leaves the slot open for another tool. With no reports, RAM and CPU each get a row.

Open **AI usage → Limits** from the dashboard to see all enabled tools, their windows and local reset times. The **Updated** column shows the last successful reading. If a check fails, look for a sign-in, connection or installation message on that row. Reports expire after an hour or at reset, whichever comes first. Drift checks enabled sources again after wake and skips duplicate requests for accounts it just checked. If the connection fails or times out, Drift retries once after about 20 seconds. Click **Refresh now** to rescan local data and query connected accounts. Drift checks the ends of recent Codex sessions for percentages. If you’re missing a reading, check the status on that computer and try **Auto limits** below.

### Claude Code limits

With **Claude Code** tracking on, use Claude Code as usual. Drift shows the five-hour and weekly percentages Claude reports without a separate login. **Counting · Awaiting limits** means that tokens are coming in but Claude hasn’t reported a usable percentage yet.

During tracking, Drift adds a local command to `statusLine` in your user-level `.claude/settings.json`. If you have a [status line](https://code.claude.com/docs/en/statusline), the command forwards the original input to it. Otherwise it runs silently. Disabling Claude Code tracking or quitting Drift normally removes the addition. Your project settings stay untouched. Drift skips malformed, linked or read-only files and Windows commands it can’t safely combine.

Drift stores only the report time, window lengths, remaining percentages and reset times in `claude-limits.json` in its settings folder. It also checks the recent usage cache in `.claude.json` in your home folder when the cached account matches the current one. If Drift sees an absolute `CLAUDE_CONFIG_DIR`, it uses that directory for both `settings.json` and `.claude.json`.

If a project overrides the status line or the plan omits usage limits, the percentage can stay blank. The web connection below is optional. Existing scripts that send JSON to `Drift.exe --claude-limits` or `./drift --claude-limits` still work.

### Auto limits

With AI tracking enabled, open **Settings → AI tools → Auto limits**. Select a service to check its account every five minutes or click **Refresh now**. Select it again to disconnect. These checks are separate from local token counting and award no XP.

- **Codex CLI** uses the signed-in CLI on this computer to request account limits. If no windows appear, check the CLI installation, login and plan.
- **Copilot** needs GitHub CLI signed in to github.com. Drift checks premium interactions, chat and completions in that order and shows the first finite allowance.
- **Grok** needs a signed-in Grok CLI that supports `grok usage --json`. On Windows, Drift looks in the GitHub CLI folder under Program Files and in your home folder’s `.local/bin` for Grok. On Linux it checks system directories and `~/.local/bin`.
- **DeepSeek** needs `DEEPSEEK_API_KEY` in Drift’s environment. Drift sends the key to api.deepseek.com and shows the returned USD or CNY balance under **Limits** and in the tray tooltip.
- **Claude · Web**, **Cursor**, **Gemini** and **Qwen Cloud** open a separate sign-in window in Drift. Windows needs the WebView2 Runtime. Linux needs WebKitGTK 4.1 or 4.0 with WebKit 2.40 or later. On Debian 12, install `libwebkit2gtk-4.1-0`. The window closes when Drift receives a valid limit. Each service has its own profile in Drift’s settings folder. Disconnecting clears the profile. Drift does not import browser cookies.

For Claude, choose the same workspace you use in Claude Code. Drift checks its five-hour and weekly windows. Cursor can show the shared weekly pool or the included plan. Gemini reports the web app’s allowance, which may use a different account from Gemini CLI. Qwen Cloud checks the international individual Token Plan. If a service blocks embedded sign-in, changes its dashboard or omits the reset time, you may see no reading.

Drift labels shared Plus, Pro and Business Codex windows as **ChatGPT/Codex**. Choose **Codex icon** to switch the logo. A separate ChatGPT report takes priority over the shared label.

### Other integrations

Turn on **Other tools** for [named reports](../Source/AIUsage.md#additional-icons). The 29 bundled logos identify tools that supply limits. A logo alone does not enable account access.

For another integration, use [the limit reporting command](../Source/AIUsage.md#send-a-limit-report) with `Drift.exe` or `./drift`. Enable that tool under **Settings → AI tools**. Reporting limits does not earn XP.

### Automatic feeding

By default, every 5,000 fresh tokens today trigger a meal. Bursts share one drop. Drift waits at least 45 seconds between drops and can hold a meal for up to 150 seconds while you work. Moving the pointer won’t cancel a falling meal. The first five catches earn 25 XP each, then 1 XP per catch. Change the interval under **Settings → Live readings → Auto feed**.

### Optional bridge

For Cursor, Drift uses whichever source reports tokens first (database or bridge) until you reconnect or restart it. OpenCode and Copilot ignore bridge reports while their automatic readers are enabled. To test the bridge, turn off **OpenCode**, enable **Other tools** and run the following example once from the app folder. It adds 1,100 new tokens and 300 cached reads to your real totals.

```powershell
.\Drift.exe --record-usage opencode demo-42 1200 200 300
```

```sh
./drift --record-usage opencode demo-42 1200 200 300
```

Pass the tool (`cursor`, `opencode`, `copilot`, or `other`), a unique request ID, input including cached reads, output, and optionally the number of cached reads. Reuse the same ID on a retry. The bridge appends those fields to `cursor.jsonl` or `usage.jsonl` next to `state.json`. Keep prompts and credentials out of the arguments.

## Updates and platform differences

By default, Drift checks for updates at launch and every hour. Opening the dashboard triggers another check if the last one was at least 10 minutes ago. A dot on the tray icon means an update is available. Choose **Settings → Updates** to check manually or turn off automatic checks.

When a newer version has a signed download for your platform, click **Update & Relaunch** on the dashboard. Drift checks the signature, tests the executable, replaces the current copy and reopens the dashboard. Restarting ends a focus timer. The app must have permission to replace its files.

If only a regular archive is available, use **View on GitHub**, quit Drift and replace the extracted files. On Linux, rerun the installer from the new folder if you installed the previous version.

[Prepare a signed desktop update](https://github.com/team-poem/drift/blob/main/Desktop/update_release.md)

## Build from source

Use the repository or desktop source archive. From its root on Debian 12, install the build tools and prepare nlohmann/json 3.11.3, SQLite 3.51.3 and Monocypher 4.0.3. The preparation script checks the SHA-256 digests.

```sh
sudo apt-get install python3 build-essential pkg-config libgtk-3-dev libxss-dev libxrandr-dev libcurl4-openssl-dev curl ca-certificates
sh Desktop/prepare.sh
make -C Desktop -j2 test
./build/desktop/linux/drift --smoke-test
```

The last command opens a temporary window on an X11 display for five seconds. For a headless run, install `xvfb` and `xauth`, then use `xvfb-run -a ./build/desktop/linux/drift --smoke-test`.

Cross-compile the Windows executable with the POSIX-thread variant of MinGW-w64. The build downloads Microsoft.Web.WebView2 1.0.2903.40 from NuGet, checks its SHA-256 digest and embeds the x64 loader. Run `node Desktop/quota_script_test.js` to test dashboard responses offline.

```sh
sudo apt-get install g++-mingw-w64-x86-64-posix
make -C Desktop -j2 PLATFORM=windows all build-tests
```

The Windows output directory is `build/desktop/windows`. Run `test.exe`, `usage-test.exe`, `update-test.exe`, `Drift.exe --self-test`, and `Drift.exe --smoke-test` on Windows or under Wine. The tests use temporary data and synthetic usage records. The smoke test does not check for updates.

Drift is licensed under Apache 2.0. The JSON parser’s MIT license is in `JSON-LICENSE.txt`. The Ed25519 verifier uses Monocypher under CC0-1.0.

### Package a build

Run `python3 Desktop/package.py windows-x64`, `python3 Desktop/package.py linux-x64`, or `python3 Desktop/package.py linux-arm64` after building the matching executable. Use `--binary PATH` for an executable built in another directory. The script checks the executable format and writes a new archive to `build/packages`. Use `desktop-source` for a source archive that includes the shared C headers.
