# Connect AI tools to Drift

Turn on growth, then select the AI sources you want to count. Each source starts with new activity while Drift is running. You can turn a source off at any time. Drift leaves past XP and daily totals intact.

| Source | What Drift watches |
| --- | --- |
| Claude Code | Assistant usage records in JSONL files under `~/.claude/projects/` |
| Codex | Token count events in JSONL files under `~/.codex/sessions/` |
| Gemini CLI | Messages with token counts in `~/.gemini/tmp/*/chats/session-*.json` or `.jsonl` |
| Cursor | Records you supply in `~/Library/Application Support/Drift/cursor.jsonl` |
| Other | Records you supply in `~/Library/Application Support/Drift/usage.jsonl` |

For custom directories, Drift uses `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, and `GEMINI_CLI_HOME` when they contain absolute paths in the app’s environment. Apps started from Finder may have a different environment from your shell.

## What counts

The daily total combines new input and output tokens. Drift counts a cache write as new input. It reports cached reads separately and excludes them from XP. It uses the change in Codex’s cumulative counters and tracks recent message IDs to avoid counting repeated updates.

Drift watches local file changes. An update can arrive a few seconds after your tool saves its usage. A hosted chat or a tool that saves no local counters needs a bridge. If a tool changes its log format, the count may be incomplete. Drift reads up to 4 MiB of new data per changed file and skips larger Gemini JSON snapshots. Treat the totals as a guide for your whale’s progress. Check your provider’s dashboard for billing.

## Connect a tool with a bridge

Cursor and Other need a script or integration that can report the tool’s usage. Drift doesn’t access Cursor’s account or internal databases. Enable the source first. When the status reads **Waiting for usage**, have the tool run Drift’s command after each completed request. If you installed Drift in Applications, you can test **Other** in Terminal with this command.

```sh
/Applications/Drift.app/Contents/MacOS/Drift --record-usage other "$(uuidgen)" 1200 200 300
```

This adds 1,100 new tokens and 300 cached reads to your current whale. Open **Whale** to check the result. Replace `other` with `cursor` for Cursor. After the source, pass a unique request ID, the input count including cache hits, the output count, and optionally the cache hits. Pass only the ID and counts. Use the same ID when retrying a request. The command appends a record without opening another window.

If your tool writes directly to the file, append one UTF-8 JSON object per request. End each record with a newline.

```json
{"id":"run-42","input":1200,"output":200,"cached":300}
```

Use a unique string for `id` and nonnegative integers for the counts. You can omit `cached` when there are no cache hits. An optional `timestamp` must use ISO 8601 with a time zone. Use one source per request to avoid counting the same work twice.

## Privacy

Local session logs can contain prompts and replies alongside token counts. Drift parses records on your Mac and discards the text. While monitoring, it keeps file positions, counters, and a bounded set of hashed message IDs in memory. It saves aggregate usage and whale progress locally. The bridge files hold the IDs and counts your tool supplies. The monitor needs no API key and makes no network requests. If you prefer to keep Drift away from session files, enable only Other and have your integration write counts alone.
