# Connect AI tools to Drift

Click the whale in the menu bar and open **Settings → AI tools**. If growth is off, click **Start growing** or **Resume growth**. Click a tool to enable automatic detection. A checkmark shows which tools are on. Open **Connection details** to see each tool’s status and today’s count.

Drift reads local usage records without signing in to your tools or requesting Keychain access. Each source starts with new activity while Drift is running. Turning a source off keeps the XP and tokens you’ve already earned.

| Source | What Drift watches |
| --- | --- |
| Claude Code | Assistant usage records in JSONL files under `~/.claude/projects/` |
| Codex | Token count events in JSONL files under `~/.codex/sessions/` |
| Gemini CLI | Messages with token counts in `~/.gemini/tmp/*/chats/session-*.json` or `.jsonl` |
| Cursor | `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` |
| OpenCode | `~/.local/share/opencode/opencode.db` (v1 and v2 message tables) |
| Copilot | `~/.copilot/session-store.db` and `~/Library/Application Support/Code/User/globalStorage/github.copilot-chat/agent-traces.db` |
| Other tools | Optional reports in `~/Library/Application Support/Drift/usage.jsonl` |

**Waiting** means Drift found the local source and is waiting for new activity. **Connected** means it has received tokens since you enabled the tool. **No local data** means the expected folder or database is missing. **No counts** means the latest record has no usable token counts. **Can’t read** means Drift couldn’t read the file or recognize its schema. Drift retries automatically.

Cursor can save replies with zero counters. Copilot CLI needs the `assistant_usage_events` table. VS Code Chat needs local chat spans with token counts in `agent-traces.db`. Inline completions and cloud-only sessions may not appear. Drift doesn’t estimate tokens from conversation text or sign in to a provider dashboard.

For custom directories, Drift uses `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_CLI_HOME`, `COPILOT_HOME`, `OPENCODE_DATA_DIR` and `XDG_DATA_HOME` when they contain absolute paths in the app’s environment. Apps started from Finder may have a different environment from your shell.

## What counts

Click **Tokens today** or **AI left** on the dashboard. Switch between **Today**, **Last 60s**, and **Session** to compare tools. Open **Details** to see the live chart, cached reads, and how many more tokens will earn your next XP point.

After you reach the daily limit of 900 XP from token use, new tokens still count toward food drops, distance, and [pearls](Growth.md#shop). A successful automatic catch earns [extra XP](Growth.md#how-xp-works). Choose how often to drop food in [Settings → Menu bar → Auto feed](README.md#track-token-use-and-automatic-food-drops).

The daily total combines new input and output tokens. Drift counts a cache write as new input. It reports cached reads separately and excludes them from XP. It uses the change in Codex’s cumulative counters and tracks recent message IDs to avoid counting repeated updates.

If a Codex session file is renamed or rewritten, Drift uses the highest totals it has seen for that session. A first report with no previous total and no last-request count sets a baseline. Drift also tracks the end of a Gemini conversation so a new snapshot can repeat older messages without earning XP for them again.

On macOS, Drift listens for file changes and checks recently active files every two seconds while the source is on. Some tools keep a session file open, which can delay file notifications. Every 20 seconds, Drift checks modification dates in the selected folders so it can pick up resumed sessions. Several requests may arrive together. The live chart shows new tokens per second over the last minute. Session totals start when you open Drift. Daily totals reset at local midnight.

A hosted chat or a tool that saves no local counters needs a bridge. If a tool changes its log format, the count may be incomplete. Drift reads up to 4 MiB of new data per changed file and skips larger Gemini JSON snapshots. Treat the totals as a guide for your whale’s progress. Check your provider’s dashboard for billing.

## Connect a tool with a bridge

Use this only when a tool doesn’t save usable local counts. Choose **Connection details → Local bridge…**. For OpenCode or Copilot, turn off its automatic reader before enabling **Other tools**. While the automatic reader is on, Drift ignores bridge reports for that tool. For Cursor, the first source that reports usage (the database or `~/Library/Application Support/Drift/cursor.jsonl`) stays active until you reconnect or restart Drift.

| Tool | Source | Command argument |
| --- | --- | --- |
| Cursor | **Cursor** | `cursor` |
| OpenCode | **Other tools** | `opencode` |
| GitHub Copilot | **Other tools** | `copilot` |
| Another tool | **Other tools** | `other` |

To test the OpenCode bridge, turn off **OpenCode** and enable **Other tools** first. If Drift is in Applications, run this command in Terminal. It adds 1,100 new tokens and 300 cached reads to your current totals and can earn XP.

```sh
/Applications/Drift.app/Contents/MacOS/Drift --record-usage opencode "$(uuidgen)" 1200 200 300
```

Click **Tokens today** or **AI left**, then open **Details** and look for the increase in the **OpenCode** row. The example reports 1,200 input tokens and 200 output tokens. Drift subtracts 300 cache hits, leaving 1,100 new tokens.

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

## Remaining limits on macOS

Select **Settings → Menu bar → AI display → Limits left**. Drift shows remaining capacity for the shortest active window. The menu bar omits the duration for the usual five-hour window. In **AI usage → Limits**, each row shows its period and local reset time. Reports expire after one hour or at reset, whichever comes first. Tools that only provide token counts still appear in the token views.

**Codex** supplies usage percentages in local token events. On launch Drift checks up to 256 KiB at the end of each of the five most recently modified session files from the past hour. This does not award XP for past activity.

**Claude Code** can supply five-hour and seven-day limits through its [status line](https://code.claude.com/docs/en/statusline). If you already use a shell status line with the input JSON stored in a variable named `input`, add this after reading the input. Keep the rest of your script unchanged. Adjust the app path if needed.

```sh
printf '%s' "$input" | /Applications/Drift.app/Contents/MacOS/Drift --claude-limits || true
```

This optional command reads the status JSON locally. It writes only the report time, window durations, remaining percentages and reset times to `~/Library/Application Support/Drift/claude-limits.json`. Drift reads this file when Claude Code tracking is enabled. Remove the command to stop writing it. Drift never edits your Claude settings.

## Send a limit report

If your tool supplies a remaining percentage and reset time, your integration can run this command on each update. Use `/Applications/Drift.app/Contents/MacOS/Drift` on macOS, `Drift.exe` on Windows or `./drift` on Linux.

```text
Drift --record-limit <tool> <window_minutes> <percent_remaining> <reset_epoch_seconds>
```

Use `claude`, `gemini`, `cursor`, `opencode`, `copilot` or `other`. Codex uses its own session records. Pass whole numbers for the duration in minutes, the percentage available (0–100) and the future reset time in Unix seconds. Each report replaces that tool’s previous windows. Enable the tool in **Settings → AI tools** to see it in **AI usage → Limits**. This command does not change token totals or XP.
