# claude-statusline

A custom status line for [Claude Code](https://claude.ai/code) that shows real-time token usage, cost, and timing — with **per-response deltas** and **daily totals** so you can see exactly what each response cost, not just the all-time accumulator.

![statusline preview](preview.png)

---

## What each line shows

```
Sonnet 4.6 [▓▓▓▓▓▓▓░░░░░] 62%  ctx:124.0k/200.0k  out:41.2k  cache r:5.1k w:89.0k
cost:$2.4831  wall:8m0s  api:5m12s  lines:+847/-112
  Δ $0.18  22s  +72/-9 lines  |  today: $2.48  5m12s  +847/-112 lines
```

| Line | What it means |
|---|---|
| **Line 1** | Model · context window bar (turns red at 90%) · tokens used/max · output tokens · cache read/write tokens |
| **Line 2** | Cumulative cost · wall time (process uptime) · actual API time · total lines added/removed |
| **Line 3** | **Δ** = what this single response just cost/took/changed · **today** = rolling daily total (resets at midnight) |

> **Why line 3 matters:** Wall time is process uptime — it includes idle hours and never resets between sessions. Line 3 gives you the two numbers that actually answer "what did I just do?" and "what have I spent today?"

---

## Requirements

- **Claude Code** — [install here](https://claude.ai/code)
- **jq** — `brew install jq`
- **bash** + **awk** (both pre-installed on macOS/Linux)

---

## Installation

**1. Copy the script**

```bash
curl -o ~/.claude/statusline.sh \
  https://raw.githubusercontent.com/arise-boi/claude-statusline/main/statusline.sh
chmod +x ~/.claude/statusline.sh
```

Or clone and symlink:

```bash
git clone https://github.com/arise-boi/claude-statusline.git
chmod +x claude-statusline/statusline.sh
cp claude-statusline/statusline.sh ~/.claude/statusline.sh
```

**2. Enable it in Claude Code**

Open (or create) `~/.claude/settings.json` and add the `statusLine` key:

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/statusline.sh"
  }
}
```

If `settings.json` already exists, add just the `statusLine` block inside the top-level object.

**3. Restart Claude Code**

The status line appears automatically after the next response.

---

## How delta tracking works

Two small state files are written after every response:

| File | Purpose |
|---|---|
| `/tmp/claude_sl_state.json` | Last cumulative values — used to compute the per-response delta. Cleared on reboot. |
| `~/.claude/statusline_daily.json` | Today's accumulated totals. Automatically resets when the calendar date changes. |

On the first response after a fresh start (or reboot), the Δ values will reflect the full session total since there is no prior state to diff against. They stabilise from the second response onward.

---

## Customisation

The script is a single self-contained bash file. Common tweaks:

- **Hide the fire animation** — remove the four `right_line` calls at the bottom
- **Change the progress bar width** — edit `BW=12` (number of chars)
- **Change daily reset logic** — `TODAY=$(date +%Y-%m-%d)` can be changed to `+%Y-%W` for weekly totals
