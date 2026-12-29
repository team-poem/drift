<h1 align="center">
  <img src="docs/images/Drift-banner.gif" alt="Drift, a pixel whale swimming toward a falling star" width="100%">
</h1>

<p align="center">
  <strong>The busier your computer gets, the faster your whale swims.</strong><br>
  Watch CPU, memory, network speeds and AI limits at a glance. Raise a calf as you work and explore 13 regions together.
</p>

## Download Drift 0.5.1

| Platform | Download | After extracting |
| --- | --- | --- |
| **macOS 13+** | [**Mac · Universal ZIP**](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1.zip) | Move **Drift.app** to **Applications**. |
| **Windows 10 or 11** | [**Windows · x64 ZIP**](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-windows-x64.zip) | Open **Drift.exe**. |
| **Linux** · `x86_64` | [**Linux · x64 tar.gz**](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-linux-x64.tar.gz) | Run `./drift --show`. |
| **Linux** · `aarch64` | [**Linux · ARM64 tar.gz**](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-linux-arm64.tar.gz) | Run `./drift --show`. |

The Mac download works on Apple silicon and Intel. On Linux, run `uname -m` to choose your download. Drift needs GTK 3, libcurl, XRandR, the XScreenSaver library and X11 or XWayland on a desktop compatible with Debian 12.

**Upgrading from an early Windows or Linux build?** If **Settings → Live readings** is missing, [install the latest download manually](#get-started) to enable signed updates.

[macOS checksum](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1.zip.sha256) · [Windows and Linux checksums](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-desktop-SHA256SUMS.txt) · [Windows and Linux source](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-desktop-source.zip)

[Installation](#get-started) · [macOS guide](Source/README.md) · [Windows and Linux guide](Desktop/README.md) · [Release notes](https://github.com/team-poem/drift/releases/tag/v0.5.1)

**New in 0.5.1** · [Watch all six swimmers catch a shrimp](#feeding-time), [choose who joins you during breaks](#explore-at-your-own-pace) or [check a missing AI limit](#check-your-ai-limits).

## What’s my computer doing?

Watch the tail. A build starts, CPU use climbs, and the whale picks up speed. Click your whale on the desktop, in the Mac menu bar, or in the system tray on Windows and Linux. Choose a reading to see its history.

<p align="center">
  <img src="docs/images/Overview-dark.png" width="32%" alt="Mochi above CPU and RAM, remaining AI limits and network speeds">
  <img src="docs/images/Limits.png" width="32%" alt="Remaining Claude and Codex usage and local reset times">
  <img src="docs/images/Deep-seas.png" width="32%" alt="The second page of the map shows six new destinations, ending at Whale Sanctuary">
</p>
<p align="center"><sub>The macOS dashboard, AI limits and map with sample data</sub></p>

On Windows and Linux, open **Settings → Live readings** to choose what appears in the corner of your screen. The strip lets clicks through and hides when your pointer gets close.

Choose **Hide** to keep the readings without the desktop whale. Clicks on companions, falling food, and the space around your whale go through to the app underneath. To let clicks pass through your whale too, turn off **Settings → Swimming → Pointer gestures**.

## Raise your whale

Click **View profile → Start growing** to raise a calf. To earn XP as your AI agents work, open **Settings → AI tools** and turn on the tools you use. Drift reads local counts from Claude Code, Codex, Gemini CLI, Cursor, OpenCode and GitHub Copilot (CLI and VS Code Chat). Some versions omit token counts. Check the status next to each tool. [Connect tools on macOS](Source/AIUsage.md) · [Connect tools on Windows and Linux](Desktop/README.md#connect-ai-tools)

By default, every 5,000 new tokens trigger a food drop. A catch earns extra XP. When you’re idle, a small bar above your whale shows progress. When you level up, the bar turns gold and shows your new level.

### Check your AI limits

The Mac menu bar and the Windows and Linux live readings strip show up to two tools above RAM and CPU. Each percentage shows how much you have left in the shortest active window. Click the AI row in the dashboard and open **Limits** to see all reported windows and local reset times.

Open **Settings → AI tools → Auto limits** on each computer. Choose **Codex CLI** to use your local CLI login or **Claude** to sign in through Drift. Linked accounts refresh every five minutes. Copilot, Grok, Cursor, Gemini and Qwen Cloud also support automatic checks. DeepSeek shows your API balance.

| If you want to… | On macOS | On Windows or Linux |
| --- | --- | --- |
| Check limits with growth off | **AI tools → Track without growth** | **AI tools → Track AI without growth** |
| Choose the two tools you see | **Menu bar → Pin AI tools** | **Live readings → Pin tools** |
| Check a missing percentage | **AI usage → Limits → Refresh** | **AI usage → Limits → Refresh now** |

After wake, Drift checks the tools you enabled. In **AI usage → Limits**, **Updated** shows when a reading last succeeded. If a percentage is missing, check that row for a sign-in, connection or installation problem.

Drift can also read Codex limits from recent local sessions and Claude limits from a status line. A tool may report tokens without providing a percentage. When no current limits are available, RAM and CPU each get a row. [Mac setup](Source/AIUsage.md#remaining-limits-on-macos) · [Windows and Linux setup](Desktop/README.md#remaining-limits)

### Feeding time

In Shallow Waters, choose **Play → Drop shrimp**. You can try it without connecting an AI tool. The orca kicks hard with its flukes, the humpback spreads its fins to slow down and the whale shark sweeps its tail from side to side.

![Six swimmers turning toward a falling shrimp and opening their mouths for the catch, shown at half speed](docs/images/Chase.gif)

If the shrimp lands right in front of your whale, it slows down and opens its mouth. If the shrimp falls overhead, your whale can swim underneath and turn back to catch it.

### Play on your desktop

Open **Play → Bubble slalom** and guide your swimmer through as many rings as you can in 30 seconds. Move the pointer past the ring so the swimmer’s nose crosses the far side. A pass earns one point. Consecutive gold centers earn two, three, then four points per pass. After every fourth ring, the next one appears on a neighboring display if one is connected.

Open **Play → More games** for **Hearts** or two untimed games, **Deep dive** and **Shell pairs**. With growth on, the first win in each untimed game earns six pearls a day. Find shields, magnets, clocks and shells in **Shop → Gear**.

### Pearl Market

Once growth is on, open **Shop** from the dashboard. Hover over a hat, color or trail to preview it on your swimmer. Click to keep the preview, then confirm to spend pearls.

Open **Shop → Today** for daily discounts under **Deals**. In **Quests & trips**, send your first friend on a two-hour expedition or claim 15 pearls and 40 XP after playing twice and finishing a focus timer.

Your existing pearls, purchases and progress toward the next pearl carry over. Each new pearl takes 20,000 fresh tokens. [See the rewards and prices](Source/Growth.md#shop)

## Explore at your own pace

Your whale starts out swimming solo. After the first kilometer you’ll find a clownfish on [the first page of the map](docs/images/Map.png). Choose who swims with you in **Map → Guide** on Mac or **Map → Friends** on Windows and Linux.

Close the dashboard and leave the keyboard and pointer still. One friend joins at 3 seconds, a second at 10 and a third at 20. At 40 seconds, the rest start to join. If you choose several friends, a different one arrives first on your next break.

Friends follow your whale through turns, each taking a slightly different path. They fade out when you resume work or start a focus timer. A second whale takes priority over friends.

After five minutes of inactivity, the group slows to a drift. The app lowers its frame rate and holds off on new automatic food drops.

<p align="center">
  <img src="docs/images/Orca.gif" width="54%" alt="An orca levels out during a climb, lifts its flukes and strikes the water">
  <img src="docs/images/Guide.png" width="34%" alt="Field guide with two friends selected, their arrival times and the Nearby life setting">
</p>

Every 1,000 new tokens take you another kilometer. At level 4 and 30 km, your whale reaches Coral Reef. Seaweed replaces shrimp and a sea turtle appears in your guide. The first seven regions introduce seven friends. The next six change your whale’s stroke and the food it finds, all the way to Whale Sanctuary at level 100.

[Explore all 13 regions](Source/Growth.md#explore-with-your-pod) · [Follow a calf to level 100](docs/images/Growth.gif) · [Spend pearls in the shop](docs/images/Shop.png) · [Growth on macOS](Source/Growth.md)

## Pick your swimmer

The orca swims in bursts. The sperm whale glides between strokes. Watch all six at the same simulated CPU load. To switch, open **View profile → Edit → Species**. All six are free.

![A humpback, orca, sperm whale, beluga, great white, and whale shark swim at 28% CPU use](docs/images/Cruise.gif)

Open **Play** to try your swimmer’s [signature move](docs/images/Signature.gif). Hold **Option** on macOS or **Alt** on Windows and Linux, then click to feed, double-click to jump, or drag to move your swimmer. Some Linux window managers reserve Alt-drag.

Turn on **Settings → Swimming → Advanced → Idle actions** to see your swimmer’s quieter habits. The humpback surfaces for a breath, the orca rolls to one side and the sperm whale rests upright. The beluga nods, the great white banks toward you and the whale shark skims with its mouth open. You’ll occasionally see a signature move too. Idle actions are off by default.

## Swim between displays

![A whale climbs as it approaches a second display that sits higher than the first](docs/images/climb.gif)

If one screen is in portrait orientation, select the pair and match the tops, centers or bottoms of the displays as they sit on your desk. Fine-tune the yellow guides, preview both directions and save.

With **Free swim**, your whale follows the display layout on your computer. Open **Settings → Display alignment** to adjust the crossing point and your whale’s size for each shared edge. Select **Preview both ways** to watch it cross and return before you save. [See a four-display setup](docs/images/Alignment.png) · [macOS guide](Source/README.md#line-up-your-displays) · [Windows and Linux guide](Desktop/README.md#line-up-your-displays)

## Get started

[Choose your download](#download-drift-051) and quit Drift if it’s running. Updates keep your progress on the same computer. Open **Settings → Language** (**설정 → 언어**) to switch between English and 한국어.

### macOS

Unzip the download and move **Drift.app** to **Applications**. Replace the old copy if you’re upgrading. The app has an ad hoc signature and Apple hasn’t notarized it. If macOS blocks it, you can [build from source](#build-from-source).

If 0.3.2 can’t find this version, use the ZIP. A dot on the menu bar whale means an update is available. Older versions show **↑**. Choose **Update & Relaunch** for a signed update or **View on GitHub** for a manual download. [How updates work on macOS](Source/README.md#updates)

### Windows

Extract the ZIP to a folder you want to keep, then double-click **Drift.exe**. Drift runs without administrator privileges. The executable has no Windows Authenticode signature. Look for the whale in the system tray, including the hidden icons menu.

### Linux

Open a terminal in the extracted folder and run `./drift --show`. To install or update the copy in your applications menu, quit Drift and run `sh install.sh` from the new folder as your regular user. [Linux requirements and uninstall instructions](Desktop/README.md#linux--x64-and-arm64)

### Updates on Windows and Linux

By default, Drift checks for updates at launch and every hour. Opening the dashboard triggers another check if the last one was at least 10 minutes ago. A dot on the tray icon means an update is available. Choose **Update & Relaunch** to install a signed update or **View on GitHub** to download a newer version manually. Drift verifies the signed manifest and checks the executable against its SHA-256 digest before installing it. If you can’t see the tray icon, launch Drift again to reopen the dashboard.

## Privacy

AI tracking is off by default. If you enable it, Drift reads local session files that may contain prompts and replies. It discards the text and keeps usage totals on your computer. Local token counting needs no API keys. If you turn on automatic limit checks, Drift contacts the services you select. Codex uses your local CLI login. Claude uses a separate sign-in inside Drift. The DeepSeek balance check requires your API key. See the [macOS guide](Source/AIUsage.md) or the [Windows and Linux guide](Desktop/README.md#connect-ai-tools) for file locations and instructions for connecting other tools.

Drift uses input activity and idle time to decide when to show friends and nearby wildlife. It doesn’t read what you type or save pointer positions to disk.

## Build from source

### Windows and Linux builds

Download the [Windows and Linux source ZIP](https://github.com/team-poem/drift/releases/download/v0.5.1/Drift-0.5.1-desktop-source.zip) and follow the [build instructions](Desktop/README.md#build-from-source). The v0.3.3 tag only includes the original Mac app.

### macOS build

Install Xcode or the Xcode Command Line Tools, quit Drift, and run these commands from the repository root.

```sh
sh Source/build.sh
open Drift.app
```

The Mac app uses Swift and AppKit. The first build downloads [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) and verifies its SHA-256 digest. [Run the tests](Source/README.md#run-the-tests) · [Publish a release for all platforms](Release/README.md)

## License

Copyright © 2026 Team Poem. Drift is available under the [Apache License 2.0](LICENSE). All three platforms share the C pixel renderer. The Mac app includes [Drift’s notices](NOTICE) and Sparkle’s license in `Drift.app/Contents/Resources`. The Windows and Linux packages include [the JSON parser’s license](Desktop/JSON-LICENSE.txt).
