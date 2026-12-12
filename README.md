# Drift

The busier your Mac gets, the faster your whale swims.

![A pixel humpback, orca, sperm whale, and beluga swimming side by side](docs/images/Drift.gif)

Drift is a macOS menu bar app. A tiny pixel whale swims across your desktop, flicking its tail faster as CPU usage climbs. As your Mac uses more memory, the whale grows a little bigger. Click the whale in the menu bar for the numbers.

## Get started

[Download Drift 0.1.1](https://github.com/team-poem/drift/releases/download/v0.1.1/Drift-0.1.1.zip) for macOS 13 or later on Apple silicon or Intel. Quit Drift if it’s running, unzip the download, then move **Drift.app** to Applications and open it. If you’re upgrading from 0.1.0, Drift keeps your settings and display adjustments.

The download has an ad hoc signature and hasn’t been notarized by Apple. If macOS blocks it, you can [build Drift from source](#build-from-source).

Look for the whale near the bottom of your screen. Move the pointer back and forth along its back to see a few hearts. Ordinary clicks go through to the app underneath.

## Check on your Mac

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/Drift-dark.png">
  <img src="docs/images/Drift-light.png" width="360" alt="Drift showing CPU history, memory use, download and upload rates, free disk space, and battery level">
</picture>

Hover over a chart to see an earlier reading. The upload and download charts share a scale, so you can compare traffic in both directions at a glance. Both include local network traffic.

Choose **Hide** to keep just the menu bar whale and CPU reading. **Focus** starts a silent timer for 5, 15, 25, or 50 minutes. **Monitor** opens Activity Monitor so you can see which apps are busy.

## Play with your whale

Draw a circle around the whale with your pointer. It’ll roll onto its side, leap into the air, and land with a splash. You can also choose **… → Breach**.

![A whale breaching and splashing down](docs/images/Breach.gif)

| Gesture | What happens |
| --- | --- |
| Hover for a second | The whale pauses and looks at your pointer. |
| Stroke its back | Hearts float up. |
| Option-click | The whale gets a snack. |
| Option-double-click | It takes a short jump. |
| Option-drag | You can move it to a new spot. |

For a 20-second game, click **Hearts**. Let the whale catch up to your pointer to score a heart, then move away and see how many you can collect.

## Watch your whale turn

![A humpback climbing, turning to face you, and gliding back down](docs/images/Swimming.gif)

The whale beats its tail harder on the way up and glides on the way down. As it turns, you’ll see it face you for a moment before its tail swings around. Try switching between the orca and the sperm whale in **Settings → Species** to see how their rhythms differ.

## Swim between displays

![A whale swimming up to a higher display](docs/images/climb.gif)

Drift reads your display arrangement from macOS. If the next screen sits higher, the whale starts climbing as it approaches the edge. If the two halves of the whale don’t line up on your desk, use **… → Align Displays** to adjust the height and size.

Choose **Settings → Swim path → Free swim** to let the whale roam the whole desktop. You can also pick a species, change its color, and decide what it does while you type.

## Privacy

Drift keeps up to 60 CPU readings and 60 network samples in memory. To tell when you’re typing, it checks how long it’s been since the last keystroke. It doesn’t read what you type or save pointer positions to disk.

See the [user guide](Source/README.md) for login settings, display alignment, and how Drift measures system activity.

## Build from source

Drift uses Swift and AppKit. The pixel renderer, gesture detection, display geometry, and network counters use C helpers imported through `Source/Engine.h`. The build produces one app for Apple silicon and Intel.

Install Xcode or the Xcode Command Line Tools, quit any running copy of Drift, then run these commands in Terminal.

```sh
git clone https://github.com/team-poem/drift.git
cd drift
sh Source/build.sh
open Drift.app
```

See the [test instructions](Source/README.md#run-the-tests) to check display routes, network counters, and the app on your desktop.

## License

[MIT](LICENSE) © 2026 Team Poem
