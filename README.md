<h1 align="center">
  <img src="docs/images/Drift-banner.gif" alt="Drift, a pixel whale swimming toward a falling star" width="100%">
</h1>

<p align="center">
  <strong>The busier your Mac gets, the faster your whale swims.</strong><br>
  Track system activity and AI token use from the menu bar. Raise a calf and meet seven companions.
</p>

<p align="center">
  <a href="https://github.com/team-poem/drift/releases/download/v0.3.3/Drift-0.3.3.zip"><strong>Download Drift 0.3.3</strong></a>
  &nbsp; · &nbsp; <a href="#get-started">Install</a>
  &nbsp; · &nbsp; <a href="Source/README.md">User guide</a>
  &nbsp; · &nbsp; <a href="Source/AIUsage.md">Connect AI tools</a>
</p>
<p align="center">macOS 13 or later &nbsp; · &nbsp; Apple silicon and Intel &nbsp; · &nbsp; English and 한국어</p>

## What’s my Mac doing?

Watch the tail. A build starts, CPU use climbs, and the whale picks up speed. As memory fills up, it grows a little larger. Click the whale as it swims across your desktop, or click its menu bar icon. Both open the same dashboard. Choose a reading to see its history.

<p align="center">
  <img src="docs/images/Overview-dark.png" width="32%" alt="Mochi at level 16 above CPU, memory, network speeds, and today’s tokens">
  <img src="docs/images/Tokens.png" width="32%" alt="Tokens by tool for today, the last minute, or the current session">
  <img src="docs/images/Map.png" width="32%" alt="Seven regions on the map, with Coral Reef selected">
</p>
<p align="center"><sub>Drift’s dashboard, token breakdown, and map with sample data</sub></p>

Keep an eye on upload speed in the menu bar, start a silent focus timer, or choose **Hide** to keep just the readings. Clicks on companions, falling food, and the water around your whale go through to the app underneath. To let clicks pass through the whale too, turn off **Settings → Swimming → Pointer gestures**.

## From the menu bar to the ocean

Click **View profile → Start growing** to raise a calf. To earn XP as your AI agents work, connect **Claude Code**, **Codex**, or **Gemini CLI** in **Settings → AI tools**. By default, every 5,000 new tokens trigger a food drop from the menu bar. Drift waits for a pause in your work before dropping it. Once the chase starts, you can keep typing. A catch earns extra XP.

![A simulated Codex session earns XP and sends a meal down to a humpback, which catches it and reaches level 4](docs/images/Feeding.gif)

Want to see it without connecting a tool? Open **Play → Drop shrimp** in Shallow Waters. You can also feed your whale and finish focus timers to help it grow.

## Swim with friends

Your pod travels 1 km for every 1,000 new tokens. A clownfish joins you after the first kilometer. When your pod has traveled 30 km and one of your swimmers has reached level 4, Drift takes you to Coral Reef. A sea turtle joins the group, and seaweed replaces shrimp on the menu.

<p align="center">
  <img src="docs/images/Pod.gif" width="54%" alt="Seven companions turn with a humpback, each following its own path">
  <img src="docs/images/Guide.png" width="34%" alt="The field guide shows four companions swimming and the requirements for three more">
</p>

Every new region brings another friend. Watch the clownfish slip under the manta ray, or try **Play → Breach** with a humpback to see the group jump together. Open **Map → Guide** to choose who swims with you. You can bring all seven along, even when you revisit an earlier region.

To [take a screenshot](Source/README.md#take-a-screenshot) of the whole group, capture the screen or select the area around your whale.

[See all seven regions](docs/images/Habitats.gif) · [Follow a calf to level 100](docs/images/Growth.gif) · [Spend pearls in the shop](docs/images/Shop.png) · [How growth works](Source/Growth.md)

## Pick your swimmer

The orca swims in bursts. The sperm whale glides between strokes. Watch all six at the same simulated CPU load, then try **My whale → Edit → Species**. All six are free.

![A humpback, orca, sperm whale, beluga, great white, and whale shark swim at 28% CPU use](docs/images/Cruise.gif)

Draw a circle around your swimmer to see its [signature move](docs/images/Signature.gif). **Option-click** to feed it, **Option-double-click** for a short jump, or **Option-drag** it to a new spot. [More gestures and games](Source/README.md#if-the-whale-ignores-a-gesture)

## Swim between displays

![A whale climbs as it approaches a second display that sits higher than the first](docs/images/climb.gif)

With **Free swim**, your whale explores the desktop using the display layout in macOS. New installs start in this mode. If you’re upgrading, Drift keeps your saved path. You can change it in **Settings → Swimming**.

If the whale lands too high or looks smaller on the next screen, open **Settings → Display alignment**. Pick the shared edge, line up the yellow guides, and choose **Preview both ways**. Each crossing remembers its own position and size adjustments. [See a four-display setup](docs/images/Alignment.png) · [Alignment guide](Source/README.md#line-up-your-displays)

## Get started

1. [Download the universal ZIP](https://github.com/team-poem/drift/releases/download/v0.3.3/Drift-0.3.3.zip) for macOS 13 or later. You can [verify its SHA-256 checksum](Source/README.md#updates).
2. Quit Drift if it’s running. Unzip the download and move **Drift.app** to **Applications**, replacing the old copy if you’re upgrading. Your whale and its progress carry over.
3. Open Drift and click the whale in the menu bar. Choose **Settings → Language** (**설정 → 언어**) to switch between English and [한국어](docs/images/Overview-ko.png).

If you’re on 0.3.2 and the update check fails, use the ZIP above. This build has an ad hoc signature and Apple hasn’t notarized it. If macOS blocks it, you can [build from source](#build-from-source).

Starting with 0.3.3, Drift checks for updates at launch and every six hours while it’s running. When **↑** appears, open the dashboard. Choose **Update & Relaunch** to install a signed update or **View on GitHub** for a release that only offers a manual download. [See how updates work](Source/README.md#updates).

## Privacy

AI tracking is off by default. If you enable it, Drift reads local session files that may contain prompts and replies. It discards the text and keeps usage totals on your Mac. Drift doesn’t need API keys or access to your AI tools’ Keychain entries. [See which files Drift reads](Source/AIUsage.md) or [connect another tool](Source/AIUsage.md#connect-a-tool-with-a-bridge).

Drift checks how long it’s been since you typed or moved the pointer to decide when to show nearby wildlife. It doesn’t read keystrokes or save pointer positions to disk.

## Build from source

Install Xcode or the Xcode Command Line Tools, quit Drift, and run these commands from the repository root.

```sh
sh Source/build.sh
open Drift.app
```

Drift uses Swift, AppKit, and a C pixel renderer. The first build downloads [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) and verifies its SHA-256 digest. [Run the tests](Source/README.md#run-the-tests) · [Prepare a release](Source/Updates.md)

## License

Copyright © 2026 Team Poem. Drift is available under the [Apache License 2.0](LICENSE). The app includes [Drift’s notices](NOTICE) and Sparkle’s license in `Drift.app/Contents/Resources`.
