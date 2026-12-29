---
name: maccyplus-clipboard
description: Hand the user a value (SQL query, shell command, id, snippet) through their MaccyPlus clipboard history, labelled with this session's name and a note saying what it is and where to run it — and read, pin, move, copy, relabel or delete history items. Works on macOS and Windows. Use whenever you would otherwise say "copied to your clipboard", `pbcopy` or `clip.exe` something for the user, give them a query to run in a database client, or a command to run in another pane/terminal; also for "what's in my clipboard", "label/pin/remove that clip", "find the query from session X".
---

# MaccyPlus clipboard (agent API)

Users often run several Claude sessions in parallel. A bare `pbcopy` loses which session a value came
from and clobbers whatever the user is copying right now. Instead, leave the value in
[MaccyPlus](https://github.com/roypadina/maccyplus) history with a **label** (who left it) and a
**note** (what it is / where to run it). The user sees the label as a chip on the row, the note on
hover and in the preview, and can type the label in the popup search to filter.

The CLI comes with the app. The app must be running; it answers in ~0.1 s. Exit codes:
0 ok · 1 error (message on stderr) · 2 app not running. Commands, flags and JSON are the same on
macOS and Windows; only the way to find and call the program differs.

**macOS**

```bash
M=/Applications/MaccyPlus.app/Contents/MacOS/MaccyPlus
[ -x "$M" ] || M="$(mdfind "kMDItemCFBundleIdentifier == 'com.royp.MaccyPlus'" | head -1)/Contents/MacOS/MaccyPlus"
```

Not installed → `brew install --cask roypadina/tap/maccyplus` (ask the user first).

**Windows, Git Bash** (the Bash tool of Claude Code, and Codex when it runs Bash)

```bash
M="$(cygpath -u "$LOCALAPPDATA")/Programs/MaccyPlus/bin/maccyplus.exe"
export MSYS2_ARG_CONV_EXCL='*'   # else Git Bash rewrites values such as /api/orders as Windows paths
```

The examples below then work as they are.

**Windows, PowerShell**

```powershell
$M = Join-Path $env:LOCALAPPDATA 'Programs\MaccyPlus\bin\maccyplus.exe'
$OutputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
@'
SELECT count(*) FROM orders WHERE ...;
'@ | & $M history add --label $L --note 'DataGrip → prod (read-only). Counts orphaned orders.'
```

Keep double quotes out of `--label` and `--note` there: Windows PowerShell 5.1 drops them. In the piped value they are fine.

Program not there → look for its folder under `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\{11223B4F-1C65-48B2-B149-7ED42B3D0C70}_is1`,
value `InstallLocation`. Not installed → tell the user and use the fallback in Rules.

## Leave a value for the user (the main use)

1. Compute the label once per session — the session's name (its `/rename` name; in Ghostex its
   session title), else `<folder>·<session id prefix>`:
   ```bash
   L=$(ghostex agents whoami --json 2>/dev/null | jq -r '.title // empty' 2>/dev/null)
   ID="${CLAUDE_CODE_SESSION_ID:-$CODEX_THREAD_ID}"
   [ -n "$L" ] || L="$(basename "$PWD")${ID:+·${ID:0:8}}"
   ```
   PowerShell:
   ```powershell
   $id = if ($env:CLAUDE_CODE_SESSION_ID) { $env:CLAUDE_CODE_SESSION_ID } else { $env:CODEX_THREAD_ID }
   $L = Split-Path -Leaf (Get-Location)
   if ($id) { $L += '·' + $id.Substring(0, 8) }
   ```
   Label = single line, ≤60 chars. Never put task detail in the label.
2. Add the value. Pipe it via stdin with a quoted heredoc (quoting-safe, multi-line ok):
   ```bash
   "$M" history add --label "$L" --note "DataGrip → prod (read-only). Counts orphaned orders." <<'EOF'
   SELECT count(*) FROM orders WHERE ...;
   EOF
   ```
   Prints the item JSON — keep its `id` to update or delete it later.
3. Tell the user in one line: label + what it is, e.g. `In MaccyPlus: "<label>" — orphan count query (DataGrip, prod)`.

Flags on `add`:
- default: goes to the top of history **without** touching the live clipboard (safe with parallel sessions).
- `--copy`: also make it the live clipboard — only when the user wants it on the clipboard right now.
- `--pin`: pin it (stays in the pinned section with a letter shortcut). For values they will reuse, not by default.

Note content: what it does + where to run it (`DataGrip → <db/env>`, `run in pane: <repo dir>`,
`paste into the PR description`). Say so in the note if it writes data (`WRITES: updates 120 rows`).

One value per item. Several queries run separately → several `add`s, notes `1/3`, `2/3`, …

## Other commands

```bash
"$M" history list [--limit N] [--label L] [--search Q] [--pinned] [--full]   # newest first, text cut at 500 chars unless --full
"$M" history get <id>                         # full text
"$M" history update <id> [--label L] [--note N]   # "" clears
"$M" history pin <id> | unpin <id>
"$M" history top <id>                         # move to top of history (no clipboard change)
"$M" history copy <id>                        # make it the live clipboard (like the user selecting it)
"$M" history delete <id>
```

Item JSON: `id, index, kind (text|image|file), title, text, label, note, pin, app, copies, firstCopiedAt, lastCopiedAt`.
Ids are stable — they survive the user re-copying the same value. `--label` and `--search` filters are
case-insensitive substring matches (`--search` also matches label and note).

## Rules

- **Never put secrets** (passwords, tokens, connection strings with credentials) into history — it is
  stored on disk until deleted. Say where the secret lives instead.
- Read history only for the task at hand; it holds the user's personal copies. Don't dump it into chat.
- Never delete or relabel items you didn't add unless the user asks.
- There is no `clear` command, on purpose.
- Exit 2 (app not running) → fall back to `pbcopy` (Windows: `clip.exe` in Git Bash for plain ASCII, `Set-Clipboard` in PowerShell for everything) and give the label/note in chat.
