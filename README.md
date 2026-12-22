# Drift

Choose a whale or shark for your Mac. It beats its tail faster as CPU usage climbs and grows a little larger as memory fills up. Click its menu bar icon to check your Mac, track AI token use, or start a game.

![Six swimmers cruising at the same simulated CPU load. The orca swims in short bursts while the sperm whale glides between strokes.](docs/images/Cruise.gif)

## Get started

[Download Drift 0.3.0](https://github.com/team-poem/drift/releases/download/v0.3.0/Drift-0.3.0.zip) for macOS 13 or later. The same ZIP works on Apple silicon and Intel Macs.

Quit Drift if it’s running. Unzip the download, move **Drift.app** to Applications, and open it. If you’re upgrading, replace the previous copy. Your whale, discoveries, and display adjustments carry over.

The app has an ad hoc signature and hasn’t been notarized by Apple. If macOS blocks it, you can [build Drift from source](#build-from-source).

Click the menu bar whale and open **Overview → Settings** (**요약 → 설정**). Under **Language · 언어**, choose **English** or **한국어**. The change takes effect immediately and Drift remembers your choice.

Choose **Settings → Species** and set **Color** to **Natural** to see each animal’s markings. Watch the humpback fold its long flippers or the beluga tilt its head. The great white keeps its shoulders steady while the whale shark sways all the way down its back. Clicks pass through to the app underneath.

The animation above uses the same simulated 28% CPU load for all six swimmers. The camera follows each one, with a small timing adjustment to loop the animation. [Watch them turn](docs/images/Turns.gif).

## Raise a whale

Click the menu bar whale and choose **Whale → Preview stages** to see how your calf will grow. When you’re ready, choose **Start growing** and give your calf a name.

Feed your whale or finish a focus timer to earn XP. You can also [connect an AI tool](Source/AIUsage.md) to earn XP as you work. Your level appears in the menu bar. Click the icon to see your XP and how much you need for the next level. Your whale keeps its progress when you take a break.

![A humpback grows from a 68-point calf to a 168-point Leviathan and develops star-shaped markings](docs/images/Growth.gif)

At level 20, choose one of six themes to give your whale its markings. The humpback above chose Cosmic. At level 50, you can adopt a calf and let the two swim together. Prefer a smaller whale? Choose **My whale → Growth → Forever baby**. You’ll still unlock moves as you level up.

See the [growth guide](Source/Growth.md) for daily XP limits, evolution, companions, and profile cards.

## Explore seven regions

Open **Map** and select a stop to preview its food and wildlife. Your pod starts in Shallow Waters and travels 1 km for every 1,000 new tokens from connected tools. Once your pod has traveled 30 km and one swimmer reaches level 4, choose **Travel to Coral Reef** to feed your whale seaweed and watch for a sea turtle.

<img src="docs/images/Map.png" width="360" alt="English map with seven stops and the selected region’s food, wildlife, and travel requirements">
<img src="docs/images/Map-ko.png" width="360" alt="The map in Korean with distance and level goals">

Travel between open regions is free. Drift remembers where you stopped and keeps every region you reached in an earlier version. Your whale keeps its markings, outfit, and chosen companion wherever you go. See [all seven regions and their requirements](Source/Growth.md#explore-with-your-pod).

![Food and wildlife in the seven regions](docs/images/Habitats.gif)

Local wildlife hides while you type, click, scroll, move the pointer, or run a focus timer. To keep it hidden, choose **Settings → Nearby life → Never**.

## Track tokens

Open **Tokens → AI tools…** and choose the tools to count. Claude Code, Codex, and Gemini CLI can supply local usage records. Cursor, OpenCode, GitHub Copilot, and other tools need a [usage bridge](Source/AIUsage.md).

When a tool reports new tokens, the menu bar briefly shows the tool and the count. When your desktop is quiet, a teal bar above your swimmer shows the XP you just earned. Open **Tokens** to see how many new tokens you need for the next point. You can also compare today’s totals with the last 60 seconds or the period since launch.

![Simulated Codex activity earns 3 XP. A humpback catches a falling fish for 12 more XP and reaches level 4.](docs/images/Feeding.gif)

By default, every 5,000 new tokens can send food from your current region down from the menu bar. Drift waits for a break in typing and pointer activity and combines bursts into one drop. Watch for the gold bar when your swimmer catches the food. The first five catches each day earn **12 XP each**, then each catch earns **1 XP**. Cached reads don’t count.

Use **Play → Menu bar & food…** to change the token threshold or turn off **Show XP above swimmer**. You can try **Tokens → Drop food** without connecting a tool. Manual drops count as play.

## Spend pearls

Open **Shop** to mix and match five hats and five colors. Hover over an item to try it on. Your pod earns one pearl for every 1,000 new tokens Drift counts, including tokens already in your saved journey. The whole pod can use each purchase, and each swimmer remembers its own outfit.

<img src="docs/images/Shop.png" width="360" alt="Shop with a preview of the swimmer, item prices, and pearl balance">
<img src="docs/images/Shop-ko.png" width="360" alt="Shop in Korean with the outfit preview and XP snack">

You can also spend four pearls on an XP snack. The active swimmer earns 15 XP right away. The pod shares a limit of three snacks a day.

[Compare the outfits on all six species](docs/images/Outfits.png) or see [item prices and how pearls work](Source/Growth.md#shop).

## Check on your Mac

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/Overview-dark.png">
  <img src="docs/images/Overview-light.png" width="360" alt="Drift showing CPU history, memory use, download and upload rates, free disk space, and battery level">
</picture>
<img src="docs/images/Tokens.png" width="360" alt="Example counts for three connected tools and a chart of the last minute">

The screenshots use sample token counts, CPU readings, and network traffic. Under **Menu bar & food**, choose CPU, memory, download speed, or upload speed as your system reading.

Hover over a chart to see an earlier reading. The upload and download charts share a scale, so you can compare traffic in both directions at a glance. Both include local network traffic.

Choose **Hide** to keep just the menu bar whale and CPU reading. **Focus** starts a silent timer for 5, 15, 25, or 50 minutes. **Monitor** opens Activity Monitor so you can see which apps are busy.

## Play with your whale

Draw a circle around your swimmer or choose the first button in **Play**. Each species has its own move.

![A humpback breaches, an orca slams its tail, a sperm whale dives through a whirlpool, a beluga rolls through bubbles, a great white chases fish, and a whale shark filters plankton](docs/images/Signature.gif)

| Gesture | What happens |
| --- | --- |
| Hover for a second | The whale pauses and looks at your pointer. |
| Stroke its back | Hearts float up. |
| Option-click | Feed the whale the local food. |
| Option-double-click | It takes a short jump. |
| Option-drag | You can move it to a new spot. |

In **Play → Start Fish Hunt**, guide your swimmer with the pointer and touch the food inside each glowing ring with its nose. Catch five in one 20-second round to earn 15 XP once a day while growth is on. In **Hearts**, let your swimmer reach the pointer, then move away to score again.

## Swim between displays

![A whale swimming up to a higher display](docs/images/climb.gif)

Drift reads your display arrangement from macOS. If the next screen sits higher, the whale starts climbing as it approaches the edge. If the two halves of the whale don’t line up on your desk, use **… → Align Displays** to adjust the height and size.

Choose **Settings → Swim path → Free swim** to let the whale roam the whole desktop. You can also pick a species, change its color, and decide what it does while you type.

## Update Drift

For now, [install 0.3.0 manually](#get-started). The [0.3.0 release](https://github.com/team-poem/drift/releases/tag/v0.3.0) includes a checksum for the ZIP. GitHub still labels 0.2.0 as Latest while the signed update feed is pending. In-app update checks may fail until the feed is available.

Drift 0.3.0 checks GitHub daily. You can turn off automatic checks in **Settings**. Once the feed is available, Sparkle verifies the feed and each downloaded ZIP. When the menu bar shows **↑**, open **Overview** and choose **Update & Relaunch** or **Later**. See the [release guide](Source/Updates.md) for packaging instructions.

## Privacy

Drift keeps up to 60 CPU readings and 60 network samples in memory. To decide when to show nearby wildlife, it checks how long it’s been since you last typed, clicked, scrolled, or moved the pointer. It doesn’t read what you type or save pointer positions to disk.

AI connections are off by default. Drift doesn’t need API keys or access to your AI tools’ Keychain entries. If you connect Claude Code, Codex, or Gemini CLI, Drift reads local session files to count new tokens. Those files can contain prompts and replies. Drift discards the text and saves aggregate counts on your Mac. Cursor and other tools need a [usage bridge](Source/AIUsage.md). Drift never sends your conversations or counts to a server.

See the [user guide](Source/README.md) for login settings, display alignment, and how Drift measures system activity.

## Build from source

Drift uses Swift and AppKit. The pixel renderer, gesture detection, display geometry, and network counters use C helpers imported through `Source/Engine.h`. The build produces one app for Apple silicon and Intel. The first build downloads [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) for updates and checks the archive’s SHA-256 digest. Subsequent builds reuse the archive in `build/`.

Install Xcode or the Xcode Command Line Tools and quit any running copy of Drift. In Terminal, run these commands from the folder containing `Source`.

```sh
sh Source/build.sh
open Drift.app
```

The [test instructions](Source/README.md#run-the-tests) cover display routes, network counters, and the desktop app. The test build also accepts `--verify-map` to check travel, saved progress, and both languages without showing any windows.

## License

[MIT](LICENSE) © 2026 Team Poem
