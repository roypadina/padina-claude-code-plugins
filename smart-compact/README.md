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
| `/smart-compact [free text]` | At a task boundary | Reads the session (no questions), shows the real context fill, writes a handoff file (goal, decisions with reasons, do-not-redo, next step) and saves a tuned `/compact` instruction (also on the clipboard). Type `/compact`, enter — no paste. |
| PreCompact hook | Every compaction, manual or auto | Hands the saved instruction to the summarizer (Claude Code appends a PreCompact hook's output to the compact instructions): only when it is under 90 minutes old and nothing was typed after `/compact`, and only once. Refreshes the handoff and takes a **full backup of the session**: the transcript gzip-copied, subagent transcripts and tool results hardlinked (under 1 s even for a 700 MB session). |
| SessionStart hook | Right after compaction | Re-injects the handoff (capped at 9,000 chars so Claude Code shows it inline, most important sections first) with an honest age: how long and how many messages before the compaction the notes were written. |
| `search` | When the model misses a detail | `python3 …/smart_compact.py search '<regex>'` — bounded hits (20, short snippets) over the whole session, subagents included; falls back to the backup once the transcript itself is gone. The post-compact context tells the model to use it instead of guessing or grepping tens of MB. |
| Stop hook | Each turn | One-time nudge at 50 / 70 / 85 % context fill, shown to you only (costs the model nothing). In auto mode inside [Ghostex](https://ghostex.dev), at 70 % it instead stops the model once (then a 30-minute cooldown) so it compacts itself. |
| `queue-compact` | Auto mode / `self` dial, Ghostex only | Types the literal `/compact` into the session's own Ghostex terminal. Refuses unless a fresh prompt is saved and the Ghostex session belongs to this agent; types only into an empty input box and presses Enter only when the box then reads exactly `/compact` — your half-typed draft is never joined or sent. |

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
- **Auto mode:** `auto long-haul` / `auto mid-work` (`auto off` to stop) — from now on this
  session compacts itself in Ghostex: at 70 % fill the model runs `/smart-compact self minimize
  <depth> auto-continue`, the saved prompt steers the compaction and the agent continues on its
  next step (an open question to you is re-asked, never acted on). Compactions nobody steered
  (Claude Code's auto compact, Ghostex idle compaction) get a minimized built-in prompt of that
  depth. Outside Ghostex you get the nudge and type `/compact` yourself.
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
<session-id>.auto                   auto mode depth (long-haul | mid-work)
<session-id>.auto-fired             last self-compaction stop (30-minute cooldown)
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
| `SMART_COMPACT_AUTO_TEMPLATE` | unset | `long-haul` or `mid-work`: every unsteered compaction in every session gets the minimized built-in prompt. Never makes the Stop hook stop the model. |
| `SMART_COMPACT_MAX_CHARS` | `9000` | Restore cap. Above ~10K chars Claude Code shows the model a 2 KB preview instead. |

## Requirements

Python 3 (standard library only). The clipboard copy is a fallback (`pbcopy`, macOS): a bare
`/compact` works without it. With [MaccyPlus](https://github.com/roypadina/maccyplus)
installed the prompt lands as a history row labelled with the session name. Either way the
prompt starts with `[<session name> · <session id prefix> · <HH:MM>]`, so prompts from parallel
sessions are easy to tell apart, and the command prints a `! pbcopy < …` line to copy it again.

## Notes

- Claude cannot run `/compact` itself; you type it (bare — the hook adds the instruction). In
  Ghostex, auto mode and the `self` dial have Ghostex type it into the session's own terminal.
- The prompt file is keyed on the session id, so parallel sessions in one folder never mix.
- Self-check: `python3 scripts/smart_compact.py demo` prints `OK`.
- A second copy of this tool ships in another marketplace under a different command name. Both
  can be installed at once: they share `~/.claude/smart-compact/` and each hook event runs once.
