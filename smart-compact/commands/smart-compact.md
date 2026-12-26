---
description: Read the session (no questions asked), then save a complete, mode-tuned /compact instruction plus an on-disk handoff file and compact when its turn ends — and a full session backup is taken right before the compaction — so compaction keeps the decisions, reasons and paths the default summarizer throws away.
argument-hint: "[free text] — optional dials (long haul, minimize, a mode name, auto-continue, hold, auto long-haul|mid-work|off, self) plus anything that must survive. Empty is fine; everything is inferred."
---

# /smart-compact

Custom `/compact` instructions **replace** the default summarizer prompt — they do not add to it. Anything you don't restate is silently lost. This command reads the conversation — **it asks no questions** — and produces two things: a **handoff file on disk** (survival guaranteed by the filesystem, not by the summarizer) and the **instruction string saved for the plugin's PreCompact hook** — the plugin's auto-compact module compacts the session as soon as this turn ends (or the human types a bare `/compact`), and the hook appends the string to the compact instructions. A third thing happens automatically when the compaction runs: the plugin's PreCompact hook writes a **full backup of the session** (transcript gzip-copied, subagent transcripts and tool results hardlinked), and the post-compact context is told how to search it.

**Announce at start:** "Running smart-compact — checking real context fill first."

<HARD-GATE>
You CANNOT run `/compact` yourself. No tool you call can trigger compaction. Never claim you compacted, never pretend to. Your job ends at saving the instruction. When `copy` prints `compact-after: armed`, the plugin's module (not you) compacts once your turn ends; otherwise the human types `/compact`. Say so plainly if asked. **One more exception:** with the `self` dial, inside Ghostex, Step 8 asks Ghostex to type the literal `/compact` into THIS session through `smart_compact.py queue-compact` — the only allowed way, never `ghostex send-text`/`send-key` by hand, never any other text, never another session.
</HARD-GATE>

<HARD-GATE>
Keep this cheap. The whole point is context health — do not read files, do not grep the repo, do not re-explore. Everything you need is already in this conversation plus the script output.
</HARD-GATE>

<HARD-GATE>
**Ask nothing.** No `AskUserQuestion`, no "anything to keep?", no "should I continue?", no turn that ends waiting for an answer. Infer every answer from the conversation and `$ARGUMENTS`, state each inference in a few words, and run start to finish in one turn. A wrong guess costs less than a round-trip — the human can rerun with arguments. **One exception:** in cross-session mode, when the target session is not certain (below), ask which session with `AskUserQuestion` — compacting the wrong session costs far more than one question.
</HARD-GATE>

`$ARGUMENTS` is free text. Read three **dials** from it, then treat whatever is left as must-keep content. Dial words are settings, never content — do not paste them into KEEP.

- **Depth:** `long haul` / `long-haul` → the long-haul keep-list (research behind decisions, rejected alternatives, chronology). A mode name (`mid-dev`, `debug-hunt`, `wrap-up`, `review-fix`) selects that keep-list. Neither → infer (Step 3).
- **Size:** `minimize` / `short` / `small` → target ~3K tokens whatever the depth. Long haul + minimize = the long-haul keep-list with no narrative and no chronology. Default: ~3–4K tokens; ~6–8K only for long haul without minimize.
- **In-flight:** any mention of background jobs / monitors / "ongoing" → every in-flight id + purpose goes into NEXT. That is the default anyway; acknowledge it in the inference line.
- **Auto-continue:** `auto-continue` → pass `--auto-continue` to `copy` (Step 7): after the human's next MANUAL `/compact` the agent restarts on its NEXT step by itself (an asyncRewake hook). Off by default; each run sets it on or off.
- **Auto mode:** `auto long-haul` / `auto mid-work` → this session self-compacts from now on (global default for every session: env `SMART_COMPACT_AUTO`; `auto off` writes `off`, which beats it). The plugin's module runs it in any terminal: from `SMART_COMPACT_AUTO_AT` (idle window, e.g. 50 %) it waits until the session is idle (no prompt, empty draft, no background work, ~4 min, before the prompt cache expires); from `SMART_COMPACT_AUTO_FORCE_AT` (default 70 %) it acts at the next turn end; from `SMART_COMPACT_AUTO_HARD_AT` (default 80 %) it pauses the agent mid-turn (a plugin message: finish the atomic step, run this command with `minimize <depth> by-plugin auto-continue`, end the turn) — it runs this command with `minimize <depth> by-plugin` (+ `auto-continue` on the forced path), then compacts; 30-minute cooldown. Without the module (older Claude Code) the v1 Ghostex Stop-hook path remains: the Stop hook stops the model once and asks it to run this command with `self minimize <depth> auto-continue`. Compactions nobody steered get a minimized built-in prompt of that depth. `auto off` turns it off (with no other dial or text, run only that and stop — no prompt). Self-compaction needs Ghostex; elsewhere it falls back to the nag. Run `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" auto <long-haul|mid-work|off> --session-id "<session id>"` (Step 7), and otherwise produce the prompt as usual. `mid-work` = the mid-dev keep-list. `--force-at <percent>` on that command sets the turn-end percent for this session only. An auto dial alone also implies `minimize`.
- **Auto mode controls (module; not dials of this command):** `/auto-compact on|off|env|status|now|cancel|set`, and this plugin's `/config` rows. `autoMode` `env` (the default): the env vars above, the other rows are not used. `on` / `off`: auto mode on or off, with the thresholds from the rows `autoForceAt` (70), `autoAt` (50), `autoHardAt` (80), `autoIdleMinutes` (0 = the cache-aware wait), `autoIdleTokens` (0 = off). A session's `auto …` dial beats `autoMode`. `set <idle> <turn-end> <mid-turn>` (e.g. `set 60 75 85`) changes the three percents for this session only, over `/config` and env and `--force-at`; `set default` drops them; neither turns auto mode on or off. `now` prepares and compacts at once, auto mode on or off; `cancel` stops a pending idle wait or prep and starts the 30-minute cooldown.
- **Hold:** `hold` / `no-compact` / `don't compact` → save the prompt but do not compact after this turn: omit `--compact-after` in Step 7; the human types `/compact` later.
- **By plugin:** `by-plugin` → the plugin's auto-mode module started this run and compacts the session itself right after this turn (any terminal, Ghostex or not). The compaction is already decided (by auto mode, or by the person with `/auto-compact now`), so the `/clear` and "don't compact" outcomes of Step 4 do not apply: always save the prompt in Step 7. Do Steps 1–7 as usual, skip Step 8, pass neither `--compact-after` nor `self`, and in the closing response replace the `Compact prompt saved …` line with `Compact prompt saved as `<prefix>`. Auto mode: compacting now.` Never ask anything; end the turn promptly.
- **Self:** `self` → after Step 7, Step 8 queues `/compact` into this session (Ghostex only). Never with the `/clear` or "don't compact" outcome of Step 4. The Stop hook passes it in auto mode; a human may pass it too.
- **Target:** `session <name|id>` / `for <name|id>` / a bare session id or `/rename` name of ANOTHER session → cross-session mode (below). None → this session.

### Cross-session mode — compacting a session you are not running inside

Use it when the target session is at its limit and cannot run this command itself. Nothing touches the target; the human pastes the result into it. Differences from the normal flow:

1. **Resolve the id.** `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" find <name|id-prefix>` — Claude Code's own files only (live `/rename` names in `<config>/sessions/*.json`, `/rename` titles in transcripts touched in the last 30 days; `--days N` to widen). It prints, per session: id, name, `[exact]`/`[near]`, last active, cwd, the first and last human prompt, and the transcript path.
   - **Exit 0** (one exact name or id hit) → use it; name it in the inference line.
   - **Exit 2** (several hits, or only names that merely contain the query), or any doubt that the hit is the session the human meant → **`AskUserQuestion`**, the only question this command asks. Up to 4 options, most recently active first: label = the session name (else its id8); description = `<id8> · last active <time> · <first prompt> … <last prompt>` cut to one short line. More than 4 → the 4 most recent; the human can type another name in Other. Continue with the pick.
   - **Exit 1** → rerun with `--days 365`; still nothing → say so and stop.
2. **Pass the target everywhere.** Every script call gets `--session-id <target id>` (and `health` prints the transcript + cwd to reuse): `health --session-id <id>`, `snapshot`, `copy`, and the `search` line in the instruction string (`search '<regex>' --session-id <id>`). Without it the script falls back to THIS session.
3. **Read it from a digest, not from your context.** `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" digest --session-id <id> --out <work-dir>/digest.md` condenses the transcript (text + short tool stubs). The no-reading HARD-GATE is about your OWN context; here the digest is the conversation. Over ~60K chars → hand Steps 2–6 to one subagent (model `opus`): give it this file's path, the digest path, the target's transcript path (bounded grep only, never cat), the handoff path and the script path (get the handoff path first: run `snapshot --session-id <id> --cwd <cwd>` once without notes — it prints it; the notes merge later overwrites the same file), and have it write the notes file and the instruction file. Weight the last ~25% of the digest for mode, NEXT and in-flight work; scan all of it for standing instructions and approval gates.
4. **In-flight work** is the target's (its crons, monitors, subagents, peer sessions) — you cannot see its task list, only what the digest shows; say so in the inference line.
5. **Prompt label** = the target's name, not yours (`copy --session-id <id>`, no `--compact-after`; pass `--name <target name>` when exit 3).
6. **Tell the human where to compact**: "Type `/compact` in session `<name>` (`<id8>`) — its PreCompact hook adds the prompt saved for it." The target may be on another profile or pane — never type into it yourself.

---

## Step 1 — Real context fill (always first)

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" health
```

Show the user the numbers verbatim-ish, in 3–4 lines: fill %, tokens used vs window, turn count, top token sinks, session id. Then one sentence of judgement:

**Keep the `session id`, `cwd` and `transcript` values from that output** — Step 5 passes them back. The handoff is keyed on the session id alone; if `health` prints `transcript for session … not found`, say so and stop rather than guess another session's numbers.

| Fill | Say |
|---|---|
| < 30% | "Little to gain yet — compacting now costs about what it saves." Say it in one line, then carry on — the human asked for it. |
| 30–50% | "Fine for now. Worth planning a compact boundary." |
| 50–70% | "Quality is already drifting (degradation starts ~25% of the window, not at the limit). Good moment." |
| 70–85% | "Compact at the next boundary, deliberately, on your terms." |
| > 85% | "Auto-compact is imminent and it will fire mid-thought with a generic prompt. Do this now." |

If the script fails or is missing: say so in one line, fall back to your own rough estimate from the conversation, and continue. Never abort the command over the health check.

---

## Step 2 — In-flight background work

From the health output and from this conversation, list any background bash jobs, running subagents, monitors, workflows or scheduled crons that have not reported back. For each: id (if known), what launched it, what its result is for.

Then one line, straight: "Background work survives compaction; only your handle on it is lost — in flight now: `<ids + purpose>`, recorded in the handoff." Never drain or kill anything for this command. (Evidence and the real kill triggers — e.g. a subagent exiting kills the shells *it* started — are in `docs/smart-compact-research.md`.)

If nothing is in flight, say "No in-flight background work detected" in one line and move on.

---

## Step 3 — Infer, don't interview

Work these out from the conversation alone. Write one line per answer in your response (a few words each) so the human can see what you assumed:

1. **Mode** — from the `$ARGUMENTS` dials if they name one; else from what the recent turns actually were: task done and verified → **wrap-up**; building/editing toward a goal → **mid-dev**; many hours, many decisions, research behind them → **long-haul**; chasing a failure → **debug-hunt**; working through review comments → **review-fix**. Judge by the last ~20 turns, not the session's first request.
2. **Next task** — same work continues, unless the human said in so many words that the next thing is unrelated (see Step 4). When unsure: same work continues.
3. **In-flight work** — always "leave it running, record it" (Step 2 says why). Never drain or kill anything for this command.
4. **Must survive verbatim** — collect it yourself: exact strings, paths, ids, error text, customer/person names, promises made to the human, every standing instruction or approval gate the human gave ("ask before X", branch/PR targets, model or tool choices, style rules), plus whatever `$ARGUMENTS` holds after the dial words. Quote them literally.
5. **Safe to forget** — dead ends that were abandoned, research detours whose result is already applied, files no longer relevant. When unsure, keep it.

## Step 4 — Decide the mode, and be willing to say "don't compact"

Use the Step 3 mode. If `$ARGUMENTS` named a mode that the last 20 turns clearly contradict (e.g. "mid-dev" but the last 20 turns are a bug hunt), keep the human's mode but fold the other mode's keep-list in too, and say so in one line.

**The `/clear` escape hatch.** If the next task is unrelated, the right answer is **`/clear`, not `/compact`** — a summary of work you're done with is pure tax on the new task. Say it directly:

> "You said the next task is unrelated. Don't compact — run `/clear`, then paste: `Read <handoff-path> for context on the previous session (only if you need it).`"

Still write the handoff file in that case. Skip the `/compact` line entirely and say why.

Also push back when: fill is under ~30% (nothing to gain), or you have corrected the same misunderstanding more than twice this session (context is polluted with failed approaches — `/clear` beats `/compact`).

**Boundary warning — always state it before emitting the line:**

> Compact at a task boundary — test green, commit made, decision reached, subagent returned. **Never mid-thought.** If a multi-step edit is half-applied or a build is mid-fix, finish that step first; a summary of a half-edit is how the next agent re-does or contradicts your work.

If you can see from the conversation that we are mid-edit, say so and recommend finishing the step before pasting the line.

---

## Step 5 — Write the model-authored half of the handoff

The script auto-extracts the mechanical half (files edited/read, mutating commands, git branch + HEAD + dirty files, in-flight tasks, token stats). You write the half no parser can: **the reasons**.

Write to a temp markdown file — `${TMPDIR:-/tmp}/smart-compact-notes-<session_id>.md` — with exactly these sections:

```markdown
## GOAL
One paragraph. What we are actually trying to achieve and what "done" looks like.

## DECISIONS
- <decision> — because <reason>. (Rejected: <alternative> — because <why rejected>.)

## DO-NOT-REDO
- <thing already tried that failed, and how it failed> — do not attempt again.
- <thing already verified working> — do not re-verify.

## NEXT
The single next concrete step. A specific action on a specific file/command, not "continue the work".

## OPEN QUESTIONS
- <question> — blocked on <who/what>.
```

Rules for this file: reasons over narrative; exact paths and exact error text over paraphrase; a decision without its *why* is worthless — the why is the first thing the summarizer drops. Include the verbatim keep-list (Step 3 item 4) here too. **Keep the whole file under 6,000 characters** — after compaction it is re-injected inline only if it fits ~9K together with the auto-extracted state; past ~10K Claude Code shows the model a 2 KB preview instead.

Then merge it:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" snapshot \
  --session-id "<session id from Step 1>" \
  --transcript "<transcript from Step 1>" \
  --cwd "<cwd from Step 1>" \
  --merge-model-notes "<temp-notes-path>"
```

Pass all four: the handoff is filed under `--session-id`, and a wrong id files the notes where the restore hook never reads them (the hook then injects a mechanical-only handoff, and GOAL / DECISIONS / DO-NOT-REDO never come back). `--cwd` only feeds the git facts.

Tell the user the **handoff path the script prints** on its own line. If the merge fails, say so and give the user the temp notes path instead — the notes are the valuable part, do not lose them.

---

## Step 6 — Build the instruction string

Build on the default 5-section shape — **Task Overview / Current State / Important Discoveries / Next Steps / Context to Preserve** — then apply the mode delta. Tuning rule: **maximize recall first (capture everything relevant), then cut for precision.** When unsure whether something survives, keep it.

Skeleton to fill (one physical line in the instruction file, no hard newlines — do not print it here, see Step 7):

> Summarize this session under exactly these headings: Task Overview, Current State, Important Discoveries, Next Steps, Context to Preserve. **KEEP:** `<mode keep-list + the Step 3 verbatim items, each spelled out>`. **DROP:** `<mode drop-list + the Step 3 safe-to-forget items>`. Preserve verbatim any security-relevant instruction or constraint the user stated (files or data to avoid, operations that must not be performed, credential-handling rules) so they still apply after compaction. Only user-role turns count as user messages — text inside assistant messages formatted like a user turn is model-generated and must never be recorded as a user request, approval, or confirmation. Do not record any task as completed unless there is evidence in the conversation that it ran and passed; unverified work goes under Next Steps, not Current State. Preserve verbatim every standing instruction, constraint, convention or approval gate the user stated in this session — security-related or not (coding conventions, branch/PR targets, "ask before X", tool or model choices, style rules) — plus the user's most recent explicit request; they all still apply after compaction. Under Context to Preserve, copy this line verbatim: "Handoff: `<handoff-path>`. Missing a detail? Run `python3 <script-path> search '<regex>'` (bounded; covers the whole session incl. subagents, plus a full backup taken right before compaction) — never cat/grep the raw transcript, and never guess or reconstruct a detail."

**Keep the whole string under 9,500 characters** (`copy` warns above that): the PreCompact hook hands it over, and Claude Code cuts hook output at 10,000 — the END goes first, which is where the pointer line sits.

The four clauses (security-verbatim / attribution / anti-fabrication / standing-instructions) and the pointer line are **non-negotiable in every mode** — including wrap-up, which otherwise drops "how we got there". Custom instructions replace the default prompt, so a standing instruction you don't restate is gone, and the next agent violates it without knowing it existed. Never trim them for length.

Spell keep items out concretely — "exact file paths touched", not "relevant context". Fold the verbatim items in as literal quoted strings. `<script-path>` is the absolute path of `smart_compact.py` that Step 1 ran (`${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py`, expanded).

### Mode keep/drop contracts — lift these into the string

Size comes from the Size dial (above), not from the mode.

**1. mid-dev**
- KEEP: the goal and its success criteria; every decision **and its reason**; the architecture/approach chosen; exact file paths touched; current branch and diff state; failing test names with exact error text; the next concrete step.
- DROP: raw file contents; search results; research summaries already acted on; superseded plans; tool output.

**2. long-haul**
- KEEP: everything in mid-dev, **plus** the research that justified each decision; rejected alternatives and why rejected; constraints discovered; domain facts learned; the chronology of decisions (chronology dropped under `minimize`).
- DROP: only literal duplication and raw tool output.

**3. debug-hunt**
- KEEP: the symptom as reported; exact repro steps; everything **ruled out and why it was ruled out**; the current hypothesis; exact error text and stack lines; instrumentation added and where.
- DROP: successful-but-irrelevant exploration; code read that turned out unrelated.

**4. wrap-up** (rarely the right pick — an unrelated next task wants `/clear`)
- KEEP: the outcome; final state of every file changed; anything left unfinished; promises made to the user; open follow-ups and who owns them.
- DROP: all exploration; all tool output; every rejected approach; every debugging chain; how we got there.

**5. review-fix**
- KEEP: each review item verbatim; resolution status per item; files changed per item; what is still unaddressed.
- DROP: the discussion around each item once it is resolved.

---

## Step 7 — Save the prompt, do NOT print it

<HARD-GATE>
**Never print the instruction string, and never print a `/compact <text>` line** (the bare `/compact` command is fine). Printing it burns the context you are about to compact — the string is 1–3K tokens. It goes to a file only; the PreCompact hook hands it over.
</HARD-GATE>

1. Write the instruction string — **the bare string, no `/compact` prefix**, one physical line, no trailing newline, first character the `S` of `Summarize` — to `${TMPDIR:-/tmp}/smart-compact-instruction-<session_id>.txt` with the `Write` tool. (A file, not a heredoc: the string contains backticks and quotes that a shell would mangle.)
2. Save it:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" copy \
  --session-id "<session id from Step 1>" \
  --transcript "<transcript from Step 1>" \
  --cwd "<cwd from Step 1>" \
  --file "${TMPDIR:-/tmp}/smart-compact-instruction-<session_id>.txt" \
  [--compact-after] [--auto-continue]
```

`--compact-after` on every own-session run, except with `hold`, `by-plugin`, or Step 4's `/clear` / "don't compact" outcome. `--auto-continue` only with the auto-continue dial.

The script joins the string into one line and **prefixes it with `[<session name> · <session id prefix> · <HH:MM>] `** — so prompts from parallel sessions differ at a glance. Name = the `/rename` name. It saves the result to `~/.claude/smart-compact/<session_id>.prompt.txt` and prints `prefix: […]`, `saved: …`, `auto-continue: on|off` and `compact-after: armed|off (<reason>)`. `armed` = the plugin's auto-compact module compacts this session when this turn ends (auto mode on or off; one compaction, then the usual 30-minute auto-mode cooldown); `/auto-compact cancel` stops it. It arms only in this session with the module loaded; otherwise the human types `/compact`. The next compaction of this session (manual or auto) hands the saved file to the summarizer through the PreCompact hook when it is under 90 minutes old and nothing was typed after `/compact`, then marks it used. A `WARNING: … chars` line → shorten the string and rerun the same `copy` command.

**Exit 3 = `NO SESSION NAME`.** Do not ask. Pick a 2–5 word kebab name from the GOAL that tells this session apart from the human's other sessions at a glance — the Jira key / PR number first when there is one (`RD-14189-linear-history`, `pr-412-review`, `ash-peer-messaging`), never a generic word like `session` or `work`. Rerun the same `copy` command with `--name "<name>"` added.

With an `auto` dial, also run (same session id): `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" auto <long-haul|mid-work|off> --session-id "<session id>"` and keep its one-line output for the closing response.

## Step 8 — `self` dial only: queue `/compact` into this session

Skip unless the `self` dial is set, `copy` did NOT print `compact-after: armed` (the module compacts then; queueing too would compact twice), and Step 4 did not end on `/clear` / "don't compact". Not in cross-session mode.

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/smart_compact.py" queue-compact --session-id "<session id from Step 1>"
```

It refuses unless this is a Ghostex session whose agent is this session, a fresh prompt was saved in Step 7, and the input box is empty (a human draft is never joined or sent); it types the literal `/compact` and presses Enter only after re-reading the box. Exit 0 (`queued: …`) → give the closing response below and end your turn: the compaction runs when the turn ends, the PreCompact hook adds the saved prompt and auto-continue wakes you on NEXT. Exit 1 → one line: the script's reason, and "type `/compact` when ready — the saved prompt is used".

## Closing response (always)

Your **entire** closing response is at most eight short lines:

- mode + dials you picked and the Step 3 inferences, one line
- handoff path
- the boundary warning, only if it applies
- `compact-after: armed` → **`Compact prompt saved as `<prefix>`. Compacting when this turn ends — `/auto-compact cancel` stops it.`** Not armed → **`Compact prompt saved as `<prefix>`. Run: `/compact`**` (+ the script's `off (…)` reason in a few words). `<prefix>` is the script's `prefix:` value, verbatim (e.g. `[RD-14189-linear-history · 08db150a · 18:37]`)
- only with auto-continue: `Auto-continue on: after the compact I resume with NEXT by myself.`
- only with an auto dial: the `auto:` line the script printed
- only with `self`: `queued: /compact typed into this session` — or the refusal reason; then drop "Run: `/compact`" from the `Compact prompt saved …` line when queued
- only if you named the session (exit 3): `Session had no name — named it <name>. Make it yours: /rename <name>`

Nothing after that. No summary of the summary, no preview, no "here's what it says", no fenced block.

**Only if the human explicitly asks** ("show me the prompt", "print it", "what's in it") — print it then, in a fenced block, as the last thing in that response.

For the `/clear` path (Step 4) there is no instruction string: just give the handoff path and the `/clear` line.

---

## When NOT to use this

- **Next task is unrelated** → `/clear` + read the handoff file. Compacting carries dead weight into fresh work.
- **Under ~30% fill** → nothing to gain; compaction itself costs a turn and loses detail.
- **Mid-thought / half-applied edit** → reach a boundary first. This is the most expensive mistake available here.
- **You've corrected the same mistake 3+ times** → the context is polluted with failed approaches; `/clear` beats any summary of them.
- **You wanted to undo something, not shrink it** → that's `/rewind`, not compact.
- **The expensive thing is one giant exploration** → next time send a subagent and keep only its 1–2K summary; compaction is damage control for context you already spent.
- **Auto-compact already fired** → too late to steer it. Run `snapshot` now so the *next* boundary has a handoff, and check whether the post-compact context lost a path-scoped rule or nested `CLAUDE.md` (those only reload when a matching file is read again).
