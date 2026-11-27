# TokenLedger

[简体中文](README.zh-CN.md)

TokenLedger puts today’s token usage in your Mac’s menu bar. Click the total to see how much Codex, Claude Code, and Antigravity each contributed. The dashboard reads usage from local session files and refreshes every minute.

## Build and run

On macOS 14 or later, install Xcode 16 or later or the corresponding Command Line Tools. Double-click `build.command` and open `build/TokenLedger.app`. To start it at login, move the app to Applications and add it in System Settings → General → Login Items.

You can also open `Package.swift` in Xcode. Run the tests with **Product → Test** or `swift test`. The project uses SwiftUI, AppKit, Foundation, and the system SQLite library.

## Reading the dashboard

- **Day** shows provider totals and a seven-day trend. Click a bar to open that day.
- **Week** lists daily totals from Monday. **Month** shows a Monday-first calendar. Click a date in either view to see its provider breakdown.
- **Language** follows the macOS language preference for the app. English uses K, M, and B. Simplified Chinese uses 万 and 亿. Reopen the app after changing its language.
- **Dates** use the Mac’s local time zone. Counts are summed at full precision and then rounded down to at most one decimal place for display. A ≥ marks a lower bound when some usage is unavailable.

## What the counts include

| Provider | Local source | Counting method |
| --- | --- | --- |
| Codex | `~/.codex/sessions` and `~/.codex/archived_sessions` | Takes changes in the recorded total, skips repeated reports, and uses the last request when a file starts or its counter resets. |
| Claude Code | `~/.claude/projects` | Adds ordinary input, cache writes, cache reads, and output. Streaming fragments with the same response identity count once, including across subagent logs. |
| Antigravity | Conversation databases under `~/.gemini/antigravity` and `~/.gemini/antigravity-cli` | Combines generation and step metadata, including cached input. Matches response identifiers to avoid counting the same generation twice. Missing counters or ambiguous dates are flagged. |

Absolute paths in `CODEX_HOME`, `CLAUDE_CONFIG_DIR`, and `GEMINI_CLI_HOME` override the respective default roots. Finder launches inherit the graphical session’s environment.

The app runs locally without an account, API key, or network requests. It caches usage events in memory. Removing local history affects subsequent totals. The figures describe tokens processed, including cached tokens. Subscription quotas and charges follow each provider’s billing rules.

## Project layout

`Sources/TokenCore` contains the three readers, calendar calculations, and aggregation. `Sources/TokenLedger` contains the menu bar, dashboard, and monthly calendar. The English and Simplified Chinese string tables are under `Sources/TokenLedger/Resources`. Tests use generated fixtures in temporary directories.
