# Connect AI tools to Drift

Click the whale in the menu bar and open **Settings → AI tools**. If growth is off, click **Start growing** or **Resume growth**. Click each tool you want to count and check that its row shows **On**.

Drift reads local usage records without signing in to your tools or requesting Keychain access. Each source starts with new activity while Drift is running. Turning a source off keeps the XP and tokens you’ve already earned.

| Source | What Drift watches |
| --- | --- |
| Claude Code | Assistant usage records in JSONL files under `~/.claude/projects/` |
| Codex | Token count events in JSONL files under `~/.codex/sessions/` |
| Gemini CLI | Messages with token counts in `~/.gemini/tmp/*/chats/session-*.json` or `.jsonl` |
| Cursor | Records you supply in `~/Library/Application Support/Drift/cursor.jsonl` |
| Other tools | Records you supply for OpenCode, Copilot, and other tools in `~/Library/Application Support/Drift/usage.jsonl` |

For custom directories, Drift uses `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, and `GEMINI_CLI_HOME` when they contain absolute paths in the app’s environment. Apps started from Finder may have a different environment from your shell.

## What counts

Click **Tokens today** on the dashboard. Switch between **Today**, **Last 60s**, and **Since launch** to compare tools. Open **Details** to see the live chart, cached reads, and how many more tokens will earn your next XP point.

After you reach the daily limit of 370 XP from token use, new tokens still count toward food drops, distance, and [pearls](Growth.md#shop). A successful automatic catch earns [extra XP](Growth.md#how-xp-works). Choose how often to drop food in [Settings → Menu bar → Auto feed](README.md#track-token-use-and-automatic-food-drops).

The daily total combines new input and output tokens. Drift counts a cache write as new input. It reports cached reads separately and excludes them from XP. It uses the change in Codex’s cumulative counters and tracks recent message IDs to avoid counting repeated updates.

If a Codex session file is renamed or rewritten, Drift uses the highest totals it has seen for that session. A first report with no previous total and no last-request count sets a baseline. Drift also tracks the end of a Gemini conversation so a new snapshot can repeat older messages without earning XP for them again.

Drift updates its counts when a tool saves a local record. Several requests from one tool may arrive together a few seconds later. The live chart shows new tokens per second over the last minute. Session totals start when you open Drift. Daily totals reset at local midnight.

A hosted chat or a tool that saves no local counters needs a bridge. If a tool changes its log format, the count may be incomplete. Drift reads up to 4 MiB of new data per changed file and skips larger Gemini JSON snapshots. Treat the totals as a guide for your whale’s progress. Check your provider’s dashboard for billing.

## Connect a tool with a bridge

Cursor, OpenCode, and GitHub Copilot need a script or integration that can report token counts after each request. Drift doesn’t sign in to those services or read their internal databases. Enable the source in **Settings → AI tools**, then have your integration call Drift with the matching command argument. For an example inside the app, choose **Connect Cursor and other tools → Local bridge…**.

| Tool | Source | Command argument |
| --- | --- | --- |
| Cursor | **Cursor** | `cursor` |
| OpenCode | **Other tools** | `opencode` |
| GitHub Copilot | **Other tools** | `copilot` |
| Another tool | **Other tools** | `other` |

To test OpenCode, enable **Other tools** first. If Drift is in Applications, run this command in Terminal. It adds 1,100 new tokens and 300 cached reads to your current totals and can earn XP.

```sh
/Applications/Drift.app/Contents/MacOS/Drift --record-usage opencode "$(uuidgen)" 1200 200 300
```

Open **Tokens today → Details** and look for the increase in the **OpenCode** row. The example reports 1,200 input tokens and 200 output tokens. Drift subtracts 300 cache hits, leaving 1,100 new tokens.

After the source, pass the request ID, the input count including cache hits, the output count, and optionally the cache hits. Use a unique ID for each request and keep it unchanged if you retry the report. Report each request through one source only.

### Write directly to a file

An integration can also append a UTF-8 JSON object to the file in the source table. End each record with a newline.

```json
{"provider":"opencode","id":"run-42","input":1200,"output":200,"cached":300}
{"provider":"copilot","id":"run-42","input":750,"output":80}
```

Drift tracks OpenCode and Copilot separately in `usage.jsonl`, even when both tools use the same request ID. Records with a missing or unrecognized `provider` appear under **Other** in the usage breakdown. All records in `cursor.jsonl` count toward Cursor.

Use a nonempty string for `id` and nonnegative integers for the counts. Omit `cached` if there are no cache hits. An optional `timestamp` must use ISO 8601 with a time zone.

## Privacy

Local session logs can contain prompts and replies alongside token counts. Drift parses records on your Mac and discards the text. While monitoring, it keeps file positions, counters, and a bounded set of hashed message IDs in memory. It saves aggregate usage and whale progress locally. The bridge files hold the IDs, tool names, and counts your integration supplies. Keep prompts and API keys out of those files and command arguments. The monitor needs no API key and makes no network requests. If you prefer to keep Drift away from session files, enable only **Other tools** and have your integration write counts alone.
