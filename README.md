<h1 align="center">
  <img src="docs/images/Drift-banner.gif" alt="Drift, a pixel whale swimming toward a falling star" width="100%">
</h1>

<p align="center">
  <strong>Your desktop whale swims faster as CPU usage climbs.</strong><br>
  Keep an eye on CPU, memory and your remaining AI quota while you work.
</p>

## Download Drift 0.8.0

| Platform | Download | After extracting |
| --- | --- | --- |
| **macOS 13+** | [**Mac · Universal ZIP**](https://github.com/team-poem/drift/releases/download/v0.8.0/Drift-0.8.0.zip) | Move **Drift.app** to **Applications**. |
| **Windows 10 or 11** | [**Windows · x64 ZIP**](https://github.com/team-poem/drift/releases/download/v0.8.0/Drift-0.8.0-windows-x64.zip) | Open **Drift.exe**. |
| **Linux** · `x86_64` | [**Linux · x64 tar.gz**](https://github.com/team-poem/drift/releases/download/v0.8.0/Drift-0.8.0-linux-x64.tar.gz) | Run `./drift --show`. |
| **Linux** · `aarch64` | [**Linux · ARM64 tar.gz**](https://github.com/team-poem/drift/releases/download/v0.8.0/Drift-0.8.0-linux-arm64.tar.gz) | Run `./drift --show`. |

**Upgrading?** Choose **Update & Relaunch** in Drift. [Release notes and checksums](https://github.com/team-poem/drift/releases/tag/v0.8.0)

Drift verifies signed updates on all three platforms. The Mac app runs on Apple silicon and Intel and isn’t notarized. The Windows executable has no Authenticode signature. Linux requires [X11 or XWayland](Desktop/README.md#linux--x64-and-arm64).

## Try Drift

Choose **View profile → Start growing** to raise a calf. Turn on token tracking to earn XP as you work. By default, Drift drops food every 5,000 new tokens. Your whale earns bonus XP for the catch.

<p align="center">
  <img src="docs/images/Feeding.gif" width="63%" alt="Codex token use triggers a food drop. The whale catches it, earns bonus XP and reaches level 4.">
  <img src="docs/images/Overview-dark.png" width="32.6%" alt="Drift’s macOS dashboard with CPU, RAM, network speeds and the remaining quotas for Claude and Codex">
</p>
<p align="center"><sub>The feeding demo uses an earlier menu bar layout. The dashboard shows sample data.</sub></p>

Watch the orca make a tight turn while the whale shark takes a wider arc. In **Free swim**, your whale crosses between displays, steers around busy areas and, by default, heads for the edge as you type. During a break, it might roll onto its side or flick its tail.

<p align="center">
  <img src="docs/images/Cruise.gif" width="42%" alt="Four whales and two sharks turning at the same simulated CPU load">
  <img src="docs/images/climb.gif" width="54%" alt="A whale climbs to cross from a lower display to a higher one">
</p>

<details>
<summary>Watch all six chase a shrimp and see the orca’s tail strike</summary>

<p align="center">
  <img src="docs/images/Chase.gif" width="55%" alt="Six swimmers approaching a falling shrimp in slow motion">
  <img src="docs/images/Orca.gif" width="41.25%" alt="An orca raises its flukes and strikes the water">
</p>

Try **Play → Drop shrimp** in Shallow Waters. You can feed your whale without connecting an AI tool.

</details>

- **AI limits.** Turn on Claude Code or Codex in **Settings → AI tools**. If your tool reports limits, Drift shows [how much you have left and when your limits reset](docs/images/Limits.png). No extra sign-in is needed.
- **Agent activity.** [Approval requests](Source/AIUsage.md#agent-activity) take priority when several sessions are running. Hover for session counts, the last reply time and [quota forecasts](docs/images/Menu-hover.png). You can also [connect a local Git repository](Source/GitActivity.md) to see commits and pushes.
- **Friends.** Explore [13 regions](docs/images/Deep-seas.png) and invite friends from the map. They join during breaks and fade out when you resume work. Swim solo with **Nearby life** on to spot [rare sights](Source/README.md#control-nearby-wildlife) in each region.

**Privacy.** AI tracking is off by default. Drift counts tokens locally and discards the text of prompts and replies. While tracking Claude Code, Drift adds a command to your [status line](Source/AIUsage.md#claude-code-limits) and keeps your existing output. Optional account checks contact only the services you select. Drift checks idle time without reading what you type. In free swim it keeps recent pointer activity in memory for up to 20 seconds.

## Guides

| | macOS | Windows and Linux |
| --- | --- | --- |
| Getting started | [Mac guide](Source/README.md) | [Desktop guide](Desktop/README.md) |
| AI usage | [Connect tools](Source/AIUsage.md) | [Connect tools](Desktop/README.md#connect-ai-tools) |
| Multiple displays | [Adjust crossings](Source/README.md#line-up-your-displays) | [Adjust crossings](Desktop/README.md#line-up-your-displays) |

[Growth and evolution](Source/Growth.md) · [Pearl shop](Source/Growth.md#shop) · [Map and friends](Source/Growth.md#explore-with-your-pod)

<details>
<summary>Build from source</summary>

On macOS, install the Xcode Command Line Tools, quit Drift and run these commands from the repository root.

```sh
sh Source/build.sh
open Drift.app
```

[Mac tests](Source/README.md#run-the-tests) · [Windows and Linux builds](Desktop/README.md#build-from-source) · [Release process](Release/README.md)

</details>

[Download Drift](#download-drift-080) · [Apache 2.0](LICENSE) · [Notices](NOTICE)
