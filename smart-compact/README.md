# smart-compact

`/compact` that keeps what matters, asks nothing, and loses nothing for good.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install smart-compact@padina
```

## The problem

Custom `/compact` instructions **replace** Claude Code's summarizer prompt. Whatever you don't
restate is gone: the reasons behind decisions, what was already tried and failed, the exact next
step, standing rules like "ask before pushing". Auto-compact is worse: it fires mid-thought with
the generic prompt. Once compacted, a detail the summary dropped is gone from the model's view
and it starts guessing.

## What you get

| Piece | When | What it does |
|---|---|---|
| `/smart-compact [free text]` | At a task boundary | Reads the session (no questions), shows the real context fill, writes a handoff file (goal, decisions with reasons, do-not-redo, next step) and saves a tuned `/compact` instruction. When its turn ends the auto-compact module compacts the session with it (`/auto-compact cancel` stops it, the `hold` dial skips it); without the module, type `/compact` — no paste. |
| PreCompact hook | Every compaction, manual or auto | Hands the saved instruction to the summarizer (Claude Code appends a PreCompact hook's output to the compact instructions): only when it is under 90 minutes old and nothing was typed after `/compact`, and only once. Refreshes the handoff and takes a **full backup of the session**: the transcript gzip-copied, subagent transcripts and tool results hardlinked (under 1 s even for a 700 MB session). |
| SessionStart hook | Right after compaction | Re-injects the handoff (capped at 9,000 chars so Claude Code shows it inline, most important sections first) with an honest age: how long and how many messages before the compaction the notes were written. |
| `search` | When the model misses a detail | `python3 …/smart_compact.py search '<regex>'` — bounded hits (20, short snippets) over the whole session, subagents included; falls back to the backup once the transcript itself is gone. The post-compact context tells the model to use it instead of guessing or grepping tens of MB. |
| Stop hook | Each turn | One-time nudge at 50 / 70 / 85 % context fill, shown to you only (costs the model nothing). |
| `/auto-compact on\|off\|env\|status\|now\|cancel\|set` | Any time (also mid-turn) | Turn auto mode on/off for this Claude config dir (the `/config` row `autoMode`), see who set what (`status`), compact right now (`now`), or stop a pending idle wait or prep (`cancel`). Thresholds live in `/config` (`autoForceAt`, `autoAt`, `autoHardAt`, `autoIdleMinutes`, `autoIdleTokens`) when `autoMode` is `on`; `env` (default) keeps the env vars below. `set <idle> <turn-end> <mid-turn>` (e.g. `set 60 75 85`) changes the three percents for this session only, over `/config` and env; it survives a resume, a reload, an account switch and a compaction. `set default` goes back to the shared values. Neither turns auto mode on or off. |
| Auto-mode module (`hooks/register.ts`) | Each turn end, auto mode on | A Claude Code hooks module (function hooks), any terminal: between `SMART_COMPACT_AUTO_AT` and `SMART_COMPACT_AUTO_FORCE_AT` it waits until the session is idle (no prompt, empty input box, no background work, up to 4 minutes, before the prompt cache expires); at or above FORCE_AT it acts at the turn end; at or above `SMART_COMPACT_AUTO_HARD_AT` (80) it pauses the agent mid-turn (a plugin message: finish the atomic step, prepare, end the turn). It runs `/smart-compact minimize <depth> by-plugin`, then compacts the session; after a forced compaction the agent continues by itself. 30-minute cooldown (the 80 % pause: 10 minutes). The status line shows the idle countdown and pausing / preparing / compacting; toasts say when it starts and how much it saved. Does nothing in `claude -p` / SDK runs. |
| `queue-compact` | `self` dial; auto-mode fallback without module support, Ghostex only | Types the literal `/compact` into the session's own Ghostex terminal. Refuses unless a fresh prompt is saved and the Ghostex session belongs to this agent; types only into an empty input box and presses Enter only when the box then reads exactly `/compact` — your half-typed draft is never joined or sent. |

### Free-text dials

`/smart-compact long haul, minimize, keep the PR number 1234` — dial words are settings, the
rest must survive verbatim:

- **Depth:** `long haul` keeps the research behind decisions and rejected alternatives; a mode
  name (`mid-dev`, `debug-hunt`, `wrap-up`, `review-fix`) picks that keep-list; otherwise it is
  inferred from the last turns.
- **Size:** `minimize` / `short` targets ~3K tokens.
- **Auto-continue:** `auto-continue` — after your next manual `/compact` the agent picks up its
  next step by itself (a SessionStart hook with `asyncRewake`); it asks instead when that step
  needs you. Off unless you say it.
- **Auto mode:** `auto long-haul` / `auto mid-work` (`auto off` to stop, which also beats the
  global default `SMART_COMPACT_AUTO`) — the session compacts itself through the auto-mode module
  (any terminal, Ghostex chat view included): idle compaction from `SMART_COMPACT_AUTO_AT`, at the
  next turn end from `SMART_COMPACT_AUTO_FORCE_AT` (70). The saved prompt steers the compaction; an
  open question to you is re-asked, never acted on. Compactions nobody steered get a minimized
  built-in prompt of that depth. Without module support (older Claude Code) an explicit `auto`
  falls back to the Ghostex-only Stop-hook path.
- **Self:** `self` — compact right after this run (Ghostex only), via `queue-compact`.
- **In-flight:** background jobs are always recorded by id, since compaction keeps them running
  but loses the model's handle on them.
- **Target:** `session <name|id>` runs it for ANOTHER session — one already too full to run
  `/smart-compact` itself. It finds the session with `smart_compact.py find <name|id>` (Claude Code's own
  session files; when unsure it shows the candidates — last active, first and last prompt — and
  asks you which one), reads it from a condensed digest (`smart_compact.py digest
  --session-id <id>`), writes its handoff, and saves the prompt under that session; type `/compact`
  in that session and its hook adds it.

## Files

Everything lives under `~/.claude/smart-compact/`, owner-only:

```
<session-id>.md                     handoff (re-injected after compaction)
<session-id>.nag                    thresholds already nudged
<session-id>.prompt.txt             the saved /compact instruction (.prompt.used.txt once used)
<session-id>.continue               auto-continue armed for the next manual /compact
<session-id>.auto                   auto mode depth (long-haul | mid-work | off), optional turn-end %
<session-id>.auto-at                this session's own idle / turn-end / mid-turn % (/auto-compact set)
<session-id>.auto-fired             last auto compaction (30-minute cooldown)
<session-id>.auto-prep              an auto prep turn in progress
<session-id>.mod                    the auto-mode module drives this session
backups/<session-id>/<UTC>-<trigger>/
    transcript.jsonl.gz             the transcript at the compaction boundary
    subagents/, tool-results/       hardlinks: survive Claude Code deleting the originals
```

The newest backup per session is kept (each one contains the previous); all backups together are
capped at 5 GB, oldest evicted first.

## Settings (environment)

| Variable | Default | Meaning |
|---|---|---|
| `SMART_COMPACT_WINDOW` | `1000000` | Context window, for the fill %. Set `200000` on a 200K model. |
| `SMART_COMPACT_THRESHOLDS` | `50,70,85` | Nudge thresholds, in %. |
| `SMART_COMPACT_AUTO` | unset | `mid-work` or `long-haul`: auto mode on in every interactive session. |
| `SMART_COMPACT_AUTO_AT` | = FORCE_AT | Fill % from which auto mode compacts once the session is idle. |
| `SMART_COMPACT_AUTO_FORCE_AT` | `70` | Fill % from which it compacts at the next turn end. |
| `SMART_COMPACT_AUTO_HARD_AT` | `80` | Fill % from which it pauses the agent mid-turn to compact. |
| `SMART_COMPACT_AUTO_TEMPLATE` | unset | `long-haul` or `mid-work`: every unsteered compaction in every session gets the minimized built-in prompt. Never makes the Stop hook stop the model. |
| `SMART_COMPACT_MAX_CHARS` | `9000` | Restore cap. Above ~10K chars Claude Code shows the model a 2 KB preview instead. |

## Requirements

Python 3 (standard library only). The saved prompt starts with
`[<session name> · <session id prefix> · <HH:MM>]`, so prompts from parallel sessions are easy to
tell apart. Nothing goes on the clipboard: the PreCompact hook hands the prompt to a bare
`/compact`.

## Notes

- Claude cannot run `/compact` itself; you type it (bare — the hook adds the instruction). In
  Ghostex, auto mode and the `self` dial have Ghostex type it into the session's own terminal.
- The prompt file is keyed on the session id, so parallel sessions in one folder never mix.
- Self-check: `python3 scripts/smart_compact.py demo` prints `OK`.
- A second copy of this tool ships in another marketplace under a different command name. Both
  can be installed at once: they share `~/.claude/smart-compact/` and each hook event runs once.
