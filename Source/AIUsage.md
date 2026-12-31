# Connect AI tools to Drift

Click the whale in the menu bar and open **Settings → AI tools**. Turn on the tools you use on this Mac. Open **Details** to see each tool’s status and count. To check a plan without reading local sessions, leave the token switches off and choose a provider under **Auto limits**.

If growth is off, choose **Track without growth** to keep monitoring the tools and accounts you enable. While growth is off, new tokens count only toward the current session. They earn no XP or pearls and trigger no food drops. Resuming growth starts with new activity. Leave this option off to stop monitoring whenever growth stops.

Drift reads local usage records without signing in to your tools or requesting Keychain access. Each source starts with new activity while Drift is running. Turning a source off keeps the XP and tokens you’ve already earned.

| Source | What Drift watches |
| --- | --- |
| Claude Code | New records under `~/.claude/projects/` and [local limits](#claude-code-limits) |
| Codex | Token counts and activity events in JSONL files under `~/.codex/sessions/` |
| Gemini CLI | Messages with token counts in `~/.gemini/tmp/*/chats/session-*.json` or `.jsonl` |
| Cursor | `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` |
| OpenCode | `~/.local/share/opencode/opencode.db` (v1 and v2 message tables) |
| Copilot | `~/.copilot/session-store.db` and `~/Library/Application Support/Code/User/globalStorage/github.copilot-chat/agent-traces.db` |
| Other tools | Optional reports in `~/Library/Application Support/Drift/usage.jsonl` |

**Waiting** means Drift found the local source and is waiting for new activity. **Connected** means it has received tokens since you enabled the tool. **No local data** means the expected folder or database is missing. **No counts** means the latest record has no usable token counts. **Can’t read** means Drift couldn’t read the file or recognize its schema. Drift retries automatically.

Cursor can save replies with zero counters. Copilot CLI needs the `assistant_usage_events` table. VS Code Chat needs local chat spans with token counts in `agent-traces.db`. Inline completions and cloud-only sessions may not appear. Drift doesn’t estimate tokens from conversation text.

For custom directories, Drift uses `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_CLI_HOME`, `COPILOT_HOME`, `OPENCODE_DATA_DIR` and `XDG_DATA_HOME` when they contain absolute paths in the app’s environment. Apps started from Finder may have a different environment from your shell.

## Agent activity

Look beside a quota or on the whale icon. A dot marks recent activity, three bars mean work is in progress, and **!** means the tool is waiting for approval. A check mark means a reply finished. A cross means the turn stopped early. Hover over Drift in the menu bar or system tray for the tool name and status.

When several sessions of the same tool are active, hover to see how many are working and how many need approval. Approval requests come first. Drift tracks up to eight recent sessions per tool. Once a tool reports a completed reply, Drift shows the time for up to an hour. Disconnecting the tool or sending `clear` clears that time. Windows may omit lower-priority details to fit the tray tooltip.

When you’re away from the keyboard and pointer, your swimmer can dip below its usual path if Drift has seen continuous work for more than 30 seconds. It stays lower while another session is working. A final reply can bring it up in a small arc. If the signal expires, it drifts back to its path without the extra rise.

The percentage shows the shortest active window. A down arrow warns about **any** window with 10% or less left, or one that may run out before its reset. For example, you might see 80% in the menu bar and a warning because only 7% of your weekly limit remains. Hover to check each limit and its reset time. A status mark takes priority over the arrow.

Drift estimates time to zero from up to 30 minutes of readings in memory. Each window needs a known duration, a reset time and at least five minutes of samples with two drops totaling three percentage points or more. The estimate assumes the same rate of use. It disappears after ten minutes without a change. **Stale** means the most recent reading is at least ten minutes old. Drift removes a window at reset and waits for a new reading before displaying it again.

With Claude Code or Codex tracking on, Drift checks new session records for signs of work. A reply or token update shows recent activity. Claude Code can also report tool progress, an end of turn or an API error. Codex can report a turn starting, finishing or stopping early. Drift only shows an approval request when it sees an explicit prompt. Some versions leave prompts out of local logs.

If your tool has hooks, you can send missing states yourself. For example, run the first command when Claude asks for permission and the second when it resumes work. Drift doesn’t install activity hooks.

```sh
Drift --agent-state claude approval
Drift --agent-state claude working
```

Use `/Applications/Drift.app/Contents/MacOS/Drift` on macOS, `Drift.exe` on Windows or `./drift` on Linux. Replace `claude` with `codex`, `gemini`, `cursor`, `opencode`, `copilot` or `other` as needed. Enable the matching tool before sending a state.

Drift saves only the latest hook state and timestamp per tool. Use `done` for completion, `failed` for an interruption or error, and `clear` to dismiss the state for that tool. Without a new event, `approval` expires after three minutes, `working` after 90 seconds and other indicators after eight seconds. A timeout doesn’t count as completion. These commands don’t add tokens or XP.

## What counts

Click **Tokens today** or **AI left** on the dashboard. Switch between **Today**, **Last 60s**, and **Session** to compare tools. Open **Details** to see the live chart, cached reads, and how many more tokens will earn your next XP point.

After you reach the daily limit of 900 XP from token use, new tokens still count toward food drops, distance, and [pearls](Growth.md#shop). A successful automatic catch earns [extra XP](Growth.md#how-xp-works). Choose how often to drop food in [Settings → Menu bar → Auto feed](README.md#track-token-use-and-automatic-food-drops).

The daily total combines new input and output tokens. Drift counts a cache write as new input. It reports cached reads separately and excludes them from XP. It uses the change in Codex’s cumulative counters and tracks recent message IDs to avoid counting repeated updates.

If a Codex session file is renamed or rewritten, Drift uses the highest totals it has seen for that session. A first report with no previous total and no last-request count sets a baseline. Drift also tracks the end of a Gemini conversation so a new snapshot can repeat older messages without earning XP for them again.

On macOS, Drift listens for file changes and checks recently active files every two seconds while the source is on. Some tools keep a session file open, which can delay file notifications. Every 20 seconds, Drift checks modification dates in the selected folders so it can pick up resumed sessions. Several requests may arrive together. The live chart shows new tokens per second over the last minute. Session totals start when you open Drift. Daily totals reset at local midnight.

A hosted chat or a tool that saves no local counters needs a bridge. If a tool changes its log format, the count may be incomplete. Drift reads up to 4 MiB of new data per changed file and skips larger Gemini JSON snapshots. Treat the totals as a guide for your whale’s progress. Check your provider’s dashboard for billing.

## Connect a tool with a bridge

Use this only when a tool doesn’t save usable local counts. Choose **Details → Local bridge…**. For OpenCode or Copilot, turn off its automatic reader before enabling **Other tools**. While the automatic reader is on, Drift ignores bridge reports for that tool. For Cursor, the first source that reports usage (the database or `~/Library/Application Support/Drift/cursor.jsonl`) stays active until you reconnect or restart Drift.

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

Local session logs can contain prompts and replies alongside token counts. Drift parses records on your Mac and discards the text. While monitoring, it keeps file positions, counters, and a bounded set of hashed message IDs in memory. It saves aggregate usage and whale progress locally. The bridge files hold the IDs, tool names, and counts your integration supplies. Keep prompts and API keys out of those files and command arguments. Local token counting needs no API key and makes no network requests. Optional account checks use the separate settings below. If you prefer to keep Drift away from session files, enable only **Other tools** and have your integration write counts alone.

## Remaining limits on macOS

Select **Settings → Menu bar → AI display → Limits left**. Drift shows remaining capacity for the shortest active window. The menu bar omits the duration for the usual five-hour window. In **AI usage → Limits**, each row shows the period, the last successful reading under **Updated**, and the local reset time. Drift keeps the timestamp for the current session if a refresh fails. The row can tell you when a tool needs a sign-in, a CLI is missing or a service has limited requests. Reports expire after one hour or at reset, whichever comes first. Tools that only provide token counts still appear in the token views.

**Codex** can supply usage percentages in local token events. When you start monitoring or click **Refresh** in **AI usage → Limits**, Drift checks up to 1 MiB at the end of each of the 12 most recently modified session files from the past hour. Past activity earns no XP. If no recent event includes limits, connect the CLI under **Auto limits**.

### Claude Code limits

When **Claude Code** tracking is on, use Claude Code as usual. Drift shows the percentage left in your five-hour and weekly windows as soon as Claude reports them. You don’t need to sign in to Drift. **Tokens · Awaiting limits** means token counting works and Claude hasn’t supplied a usable percentage yet.

Drift adds a local command to `statusLine` in your user-level `~/.claude/settings.json` during tracking. If a [status line](https://code.claude.com/docs/en/statusline) is already configured, Drift passes its input to the original command and leaves the output to that command. Otherwise Drift runs silently. Turning off Claude Code tracking or quitting Drift normally removes the addition and preserves unrelated changes. Drift skips malformed, linked or read-only settings files.

Drift saves the report time, window lengths, percentages left and reset times in `~/Library/Application Support/Drift/claude-limits.json`. It also checks Claude Code’s recent usage cache in `~/.claude.json`. A cached reading counts only if its account matches the signed-in account in that file. With an absolute `CLAUDE_CONFIG_DIR`, both `settings.json` and `.claude.json` live in that directory. Drift uses the newest valid reading and never requests a model response to get it.

Some plans don’t report percentages. A project can also override the user status line. If you still see **Awaiting limits** after a reply, try a new trusted Claude Code session. The web connection below is optional. Existing integrations that pipe JSON into `Drift --claude-limits` still work.

## Auto limits on macOS

Open **Settings → AI tools → Auto limits** with growth or **Track without growth** on. Choose each source separately. Drift checks connected accounts every five minutes. If a check times out or reports a connection failure, Drift retries once after about 20 seconds. A sign-in error or rate limit does not trigger that retry. After wake or unlock, Drift waits two seconds before refreshing local reports and connected accounts. It skips another account request if a check just succeeded. Reopen the menu to see the result and time or choose **Refresh now**. Uncheck a source to stop its account checks. These checks grant no XP.

If a second Mac shows only CPU and memory, check the settings and sign-ins on that Mac. A token count can appear even when the provider hasn’t sent a percentage. **AI usage → Limits** shows missing or expired data. If local and online readings are both available, Drift uses the most recent valid one. Make sure both refer to the same account.

- **Codex · CLI** starts the local [Codex app server](https://developers.openai.com/codex/app-server/) and requests `account/rateLimits/read` using the CLI’s sign-in. Drift doesn’t read credential files or start a chat. If the CLI is missing, check the Codex installation on this Mac. If the response includes a percentage and reset time but omits the window length, Drift shows **Plan**. If it returns no limits, check your CLI login and plan.
- **Copilot** uses your current GitHub CLI login on github.com. Drift asks GitHub for Copilot usage via `gh api`. It shows the first finite allowance with a positive allocation, checking premium interactions, chat and completions in that order. The endpoint is internal and can change.
- **Grok** uses the signed-in Grok CLI. Drift runs `grok usage --json` and looks for a measured percentage and a future reset. Drift looks for both CLIs in Homebrew, `/usr/local/bin`, `~/.local/bin` and the standard system directories.
- **DeepSeek** checks [API balance](https://api-docs.deepseek.com/api/get-user-balance/) using `DEEPSEEK_API_KEY` from Drift’s process environment. A Finder launch may not inherit your shell environment. Drift sends that key only to api.deepseek.com and keeps the returned balance in memory. The tooltip and **Limits** show USD or CNY. There is no percentage on the menu bar.
- **Claude**, **Cursor**, **Gemini app** and **Qwen Cloud** connect directly. Select one, sign in inside Drift, then click **Check limits**. Drift enables checks only after receiving a percentage and a future reset time. The window closes and Drift checks the account in the background. No separate monitor or bridge is required.
  - Claude uses the selected [Claude workspace](https://claude.ai/settings/usage) and checks its five-hour and weekly windows. If the account check fails, you can still use Claude Code’s local status line.
  - Cursor shows included plan usage or the shared weekly pool when reported.
  - Gemini shows the default account’s [web app limits](https://gemini.google.com/usage). Your Gemini CLI token counts and app limits can belong to different accounts.
  - Qwen reads the [individual Token Plan](https://home.qwencloud.com/billing/subscription/token-plan-individual) for Qwen Cloud International. It can show five-hour, weekly and monthly windows.
  - Drift uses its own WebKit sign-in session. It does not import login data from your browsers. Disconnecting removes that service’s session from Drift. To sign in again, turn the service off and select it again. If the provider blocks embedded sign-in, changes its dashboard or returns no usable quota, Drift cannot show a percentage.
- **ChatGPT** shares [some plan limits with Codex](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits). Drift labels Plus, Pro and Business Codex snapshots as shared in the tooltip and **Limits**. Choose **Use ChatGPT icon for shared Codex plan** to display the ChatGPT logo on that single reading. Drift cannot see separate ChatGPT model limits.

## Send a limit report

If your tool supplies a remaining percentage and reset time, your integration can run this command on each update. Use `/Applications/Drift.app/Contents/MacOS/Drift` on macOS, `Drift.exe` on Windows or `./drift` on Linux.

```text
Drift --record-limit <tool> <window_minutes> <percent_remaining> <reset_epoch_seconds>
```

Use `claude`, `gemini`, `cursor`, `opencode`, `copilot` or `other`. Codex uses its own session records. Pass whole numbers for the duration in minutes, the percentage available (0–100) and the future reset time in Unix seconds. Each report replaces that tool’s previous windows. Enable the tool in **Settings → AI tools** to see it in **AI usage → Limits**. This command does not change token totals or XP.

### Additional icons

Turn on **Settings → AI tools → Other tools** to accept named reports from integrations. Use one of these names in place of `<tool>` in the command above.

- ChatGPT, DeepSeek, Grok, Qwen, Mistral, Perplexity, Kimi, Llama, Z.ai, MiniMax, Doubao, Groq
- Ollama, HuggingFace, Cohere, OpenRouter, Windsurf, Antigravity, Gemma, Kiro, Cline, Replit, Trae

Names are case-insensitive. Drift accepts `openai` or `gpt` for ChatGPT, `xai` for Grok, `meta` for Llama, and `glm` or `zai` for Z.ai. Each service keeps a separate limit. Once a report arrives, you can pin the service in **Settings → Menu bar → Pin AI tools** on Mac or **Settings → Live readings → Pin tools** on Windows and Linux. The icons are bundled locally. Adding a report does not enable account checks. A Cursor or OpenCode quota keeps the tool’s own icon even if you switch models.
