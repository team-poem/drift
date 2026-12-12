# Drift user guide

Click the whale in the menu bar to open the dashboard. Right-click or Control-click it for the full menu, including **How to Play** and **Quit Drift**.

Select **Whale → Preview stages** to see how a calf grows. **Start growing** opens your whale’s profile. See [Raise a whale in Drift](Growth.md) to learn how to earn XP, [connect AI tools](AIUsage.md), or pause growth.

## Set up your whale

Open **Settings** and choose a humpback, orca, sperm whale, or beluga. All four are included. Try changing the beluga’s color and watch its fins and belly in the preview.

- **Swim path** sets where the whale travels. In **Free swim**, the whale explores the entire desktop and skips the rest period you set under **After crossing**.
- **While typing** lets the whale keep swimming, fade, or dive out of sight. By default, it fades after about seven seconds of continuous typing.
- **Open Drift at login** is off by default. If macOS asks for approval, click **Open Login Items** and allow Drift. Clear the checkbox in Drift to stop it from opening at login.

Before sharing your screen, click **Hide**. Drift can’t detect every screen sharing app. The menu bar whale stays visible. System monitoring and any AI connections you enabled continue while the desktop whale is hidden.

## If the whale ignores a gesture

Check that **Play with Your Whale** is enabled in the full menu. Wait for the current animation to finish. For clicks and drags, hold Option before pressing the mouse button over the whale’s body.

To trigger a breach, trace a circle a little wider than the whale over one or two seconds. Near the top of the screen, the whale may dive first to make room. You can also start a breach from **… → Breach**.

During **Hearts**, pause long enough for the whale’s head to reach the pointer. After scoring, move at least 80 points to earn another heart. The menu bar shows your score and the time left.

## Line up two displays

Drift follows the arrangement in **System Settings → Displays**. Check that first if the whale swims in the wrong direction. If it crosses at the wrong height, open **… → Align Displays**.

Manual alignment works with two extended displays placed side by side. Their vertical ranges must overlap by at least 240 points. Exit full screen before you begin.

1. Sit where you normally work. If the yellow line on the right sits too low, press **↑**. If it sits too high, press **↓**. Use the slider for larger adjustments.
2. Compare the gap between the blue lines on each screen. If the gap on the right is wider, press **−**. If it’s narrower, press **+**.
3. Click **Preview** to watch the whale cross in both directions. Adjust the height again if the whale still shifts up or down.
4. Click **Save**. Drift remembers the adjustment for this pair of displays, their resolutions, and their relative positions. To remove it, click **Reset**, then **Save**.

These adjustments affect only Drift. If you move a monitor stand, you may need to line up the guides again.

## Read the dashboard

**CPU** shows the percentage of time all cores spent working over roughly the last second. At 100%, every core was busy for nearly the whole interval. The average and peak cover the samples shown on the chart.

**Memory** estimates how much physical memory is in use. Open **Monitor** for a breakdown by process.

**Network** shows traffic per second across active `en` interfaces. Drift divides the change in byte counts by the elapsed time. This includes local transfers and excludes separate counts for VPN tunnels and loopback. A reading of 1 MB/s means 1,000,000 bytes per second. Drift sends no test traffic. History starts over when the interface list changes or a counter resets.

**Focus** puts the countdown in the menu bar. You can still check CPU usage in the dashboard. When the timer ends, a checkmark appears for 12 seconds and the desktop whale spouts water. Quitting Drift cancels the timer.

## Measure Drift’s resource use

Quit Drift with the desktop whale visible. From the repository root, run the following commands and keep your pointer near the top of the screen.

```sh
sh Source/build.sh
./Drift.app/Contents/MacOS/Drift --measure
```

Drift prints its memory footprint and CPU use every two seconds, switches to menu bar mode after 10 seconds, and exits after 18 seconds. The first CPU value is `nan` because there’s no earlier reading to compare it with. Here, 100% means one full CPU core. The figures exclude WindowServer. Drift disables AI file monitoring for this measurement.

## Run the tests

From the repository root, run the following commands in a macOS desktop session. The first two tests check display geometry and traffic calculations. The Swift test briefly shows the whale, dashboard, and settings. It checks calibration when two compatible displays are connected and writes dashboard and growth previews to the temporary folder. It uses temporary settings and synthetic usage files to check XP, duplicate records, file changes, evolution, adoption, and saved progress. Run it in a normal macOS login session so the test can receive local file change events.

```sh
out=$(mktemp -d)
clang -framework Cocoa Source/RouteTest.m -o "$out/routes" && "$out/routes"
clang -framework Cocoa Source/TrafficTest.m -o "$out/traffic" && "$out/traffic"
test_app=$(sh Source/build.sh --test)
(cd "$out" && "$test_app")
```
