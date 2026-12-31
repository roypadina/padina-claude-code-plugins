---
description: Close out this session — full recap, everything still open, un-done, un-cleaned, or owed to someone, with proposed actions; then "close" marks it done and closes this cmux pane or Ghostex session. "autorun" does all of it with nobody watching - cleans, decides and closes by itself; "force" closes at once and cleans nothing
argument-hint: "[autorun | force] [cleanup] [close] [optional focus or extra notes]"
---

The user is about to close this session. Before they do, review the ENTIRE session and produce a
close-out report: can it close, what was done, everything left open, unanswered, un-done, un-cleaned
or owed to someone, and what goes on after it. When the user then says `close`, close the session
(step 5).

Arguments: $ARGUMENTS
- First word `force` or `-f` → skip steps 1–4 and 5.1: no report, no checks, no questions. Run
  step 5.2 with the reply `Force-closed. Closing <what the dry run said>.`
- First word `autorun` → nobody is there to answer. Follow "Autorun" below; the rest of the
  arguments are notes. (`force` parks a session as it is, to come back to; `autorun` is for work
  that is over.)
- Contains the word `cleanup` → no effect: local cleanup always runs (step 2b).
- Contains the word `close` → after steps 1–3, close in the same turn (step 5) **only if the
  verdict is `close now` and nothing is left open**. Else show the report and wait; the user decides.
- Anything else → extra notes / focus for the report.

**Local cleanup** = only things this session created that nothing needs any more: scratch / temp
files and dirs (`/tmp`, `$TMPDIR`, throwaway research downloads and test fixtures), leftover test
resources it made, local branches it created that are already merged (`git branch -d`, never `-D`,
never a remote branch). Never delete on its own: anything under `~/ClaudWork/` (deliverables and
artifacts stay; the one exception is its own build output, below), anything needed to resume this session later (notes, handoff files, reports, configs it
wrote), worktrees (`autorun` removes merged ones, through its script), other sessions' files, anything outside this machine. Unsure → it is not
cleanup; list it as an open item.

**Regenerable data** = leftovers this session made that cost disk but lose nothing when deleted,
because they can be rebuilt, re-installed or re-downloaded: build outputs (`bin/`, `obj/`, `dist/`,
`build/`, `.build/`, `DerivedData/`, `target/`), dependency packages (`node_modules/`, `.venv/`,
`Pods/`, vendored SDKs), caches, downloaded installers / datasets / archives / model files, and
clones or copies whose work is committed and pushed. Allowed inside the work folder too (e.g.
`~/ClaudWork/<folder>/`). Never offered: research notes, reports, raw data that can't be fetched
again, scripts this session wrote, anything uncommitted or unpushed, anything needed to resume.
**Own build output** — build outputs and dependency packages inside this session's own work folder,
made by this session, are deleted in step 2b without asking: every work folder that keeps them adds
gigabytes. Skip a folder that holds a file tracked by git (`git ls-files <dir>` prints something) or
that a running process uses. All other regenerable data is not auto-deleted — listed with its size and
offered (step 3).

**Ignore list** = `~/.claude/session-management/finish-ignore.md`, one line per thing the user
said never to raise again (`- <what> (<yyyy-mm-dd>)`), shared by every Claude config dir on this
machine. Rules in the user's CLAUDE.md or memory that say to never raise something count the same.

## Rules

- **Act alone when sure, ask only when not.** Step 2b does the sure, local, this-session things
  without asking. Everything else is read-only until the user picks it: do NOT merge, push,
  transition, post, email, or delete beyond local cleanup on your own. Ask only about what you are
  not highly confident about — one line each, never "should I…?" for things already decided.
- All normal gates still apply — every rule in the user's CLAUDE.md and memory, plus: remove a
  worktree only by the exact path this session created; use the right account for each repo and
  service; tracker writes need confirmation; messages (chat, email, comments) go out as the user,
  only after they approve the text; confirm any notification target before publishing to it.
- Verify, don't recall. Check real state with commands (git, gh, the issue tracker, files) — don't
  list a PR as open or a branch as unmerged from memory.
- Scope = things THIS session touched or created. Don't audit the whole machine or other sessions'
  work (an unknown worktree/branch is someone else's live workspace — leave it).

## Autorun — `/finish-session autorun`

The user is away: do the whole close-out alone, then close. Where this section and another step
disagree, this section wins.

**Ask nothing.** No AskUserQuestion, no form, no "Run which?", no "say close", no waiting for a
reply. Run from the main session, in this order:

1. **Review** — steps 1, 2 and 2b as written.
2. **Settle the open items.** Do each one whose answer is clear from the session:
   - Stop what this session started (a plugin's own monitor, like PullPing's, is not that: it comes
     with every session and ends with it) and nothing needs any more (Monitors, crons, loops, servers,
     background agents and shells, only by the ids and PIDs this session started). A job whose
     result is still wanted: let it finish, up to about 10 minutes; then stop it and note how to
     start it again. Never stop a push, deploy or migration half way.
   - Dismiss this session's own reminders that the work made moot, and fix the kept ones that step 2
     found wrong. Give each leftover step its home when that is a reminder, or an entry in the
     user's own calendar or todo app. A cron, loop, wakeup or Monitor still needed becomes a
     reminder that brings an agent back, made as step 4 says.
   - Monitoring sessions stay open, also when the watch is over: note which one can be closed.
   - Delete temp files and regenerable data this session made, without offering first, also inside
     the work folder and `~/ClaudWork/`; deliverables there stay. A clone
     goes only when its tree is clean, it has no stash, and every local branch is on its remote.
   - Merged branches and worktrees: with the script below.
   - Autorun gives no new permission. Never merge, publish, deploy, or push new work to finish
     something. Send a message or change a ticket only where the user already approved that text
     or that update; otherwise it is a note. Do not build skills; note the idea.
3. **Decide the unclear ones.** `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/autorun-note.py" settings`
   prints the session name, the decision model and whether a notify command is set. If items are
   left that the session does not answer, and a decision model is set (there, or in the user's
   CLAUDE.md for this mode), start ONE subagent on that model — never a second one, and none when
   nothing is undecided. Give it a numbered list with the facts of each item (what it is, who made
   it, state, size, what is lost if it goes) and ask for `keep`, `remove`, `do` or `leave` per
   item with a reason of a few words; it changes nothing itself. If it runs in the background, end
   the turn with one line and go on here when its answer arrives. No decision model → decide
   yourself. Still unsure → keep it. A `remove` or `do` never overrides the safety rules below.
4. **Verdict** (step 3), after the items above are settled. `close now` → go on. `close after <x>`
   → do x if item 2 allows it, or wait up to about 10 minutes; still not settled → note it and go
   on, unless it is on the list below. A reminder due in the next minutes: move it a little later
   (`edit <id> --in 15m`), so that it does not fire into a closing session. `keep open` only when
   closing now does real harm:
   - work that would be lost and has no safe place (first try to save it: a file in the work
     folder; work left uncommitted in a repo or worktree is already on disk), or a cron or watch
     that is still needed and that no tool here can take over;
   - a push, deploy or migration in flight that does not finish within about 10 minutes, unless a
     monitoring session watches it and the close does not stop it;
   - a decision that cannot be undone and is really the user's: money, production, publishing
     something new, someone else's data.
   Then send one notification saying what is needed, write the same as the final message, and end
   the turn without closing. Everything else is kept, noted and closed.
5. **Record and notify.** Once per run, in plain words: the `Verdict:` line, the decisions, one line
   each, and `After the close:` with its lines (step 3); a closed session is hard to look into. Use
   `notify` only when at least one line is a judgement or something open: removed or kept on the
   decision model's or your own judgement, kept because unsure, left open and where it lives
   (reminders and monitoring sessions too), or why the session stays open. All else is routine
   (finished work, merged branches and worktrees removed, temp files deleted, another session's
   things left alone): then use `record`, which takes no title and sends nothing.
   ```
   python3 "${CLAUDE_PLUGIN_ROOT}/scripts/autorun-note.py" notify "<what happened, up to 40 characters>" <<'NOTE'
   <the lines>
   NOTE
   ```
   It puts the session name in front of the title. No notify command set: use the way the user's
   CLAUDE.md gives for agent notifications, if it names one; else nothing is sent and the record
   and the final message carry it. Never an urgent priority. A failed notification does not stop
   the close.
6. **Close** — step 5.2 now, without a reply from the user and without the `Closing
   kills/orphans` question, in this order:
   1. the dry run;
   2. the final message, as text in the same turn, since the next call ends the session: `Verdict:`,
      `Done:` lines, the decisions, the `Disk:` total, `After the close:`, then `Closing <what the
      dry run said>.`;
   3. the closing call. Where the dry run says this window cannot be closed from here: say that in
      the final message, run only the `claudwork done` part, and end the turn.

**Safety rules — no exception, not even on the decision subagent's word:**
- Branches and worktrees go ONLY through the script, one item per call, with the literal path or
  name. Never by hand with `git worktree remove`, `git branch -d/-D` or `git push --delete`, never
  `--force`, never in a loop over `git worktree list` or `git branch`:
  ```
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/autorun-clean.py" remote-branch /abs/repo <name> --do
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/autorun-clean.py" worktree /abs/worktree --do
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/autorun-clean.py" branch /abs/repo <name> --do
  ```
  In that order, for the ones this session created. Add `--pr <n>` for the branch or worktree of a
  PR this session handled, and for a worktree on a detached commit. It proves ownership, the
  merge, a clean tree and no unpushed commits by itself, and prints `REMOVED`, `GONE` or
  `KEEP …: <why>`. For a worktree with submodules (git never removes one without `--force`) the
  script itself uses force, only when this session made it and every submodule is clean and fully
  on its origin too; that is no permission to use it by hand. `KEEP` is final: note it, do not work around it. (A reason you can truly fix,
  such as this session's own server still running in the folder, or the wrong `gh` account → fix
  it and call once more.)
- An unknown worktree, branch, file or process belongs to another live session: leave it, and do
  not call the script on it.
- `rm` only with literal absolute paths of things this session made: no variables, no wildcards.
- Deliverables stay: notes, reports, scripts, research data, everything in the work folder that is
  not regenerable.

## 1. Review the session

Go through the whole conversation from the start (and the compact summary, if there was one):
requests, decisions, tool calls, files created/edited, commands run, background agents/tasks,
monitors/crons/loops, the todo/task list, questions asked and whether they were answered.

## 2. Check real state

Only what applies to this session:
- **Todo/task list** — anything not `completed`.
- **Git** — for every repo touched: `git status -sb`, unpushed commits, stashes, branches created,
  worktrees created (`git worktree list`, but only report ones this session made).
- **PRs** — `gh pr list --author @me` / `gh pr view` for PRs opened or updated here: state, checks,
  review status, mergeable? Use the right gh account for the repo.
- **Tickets** — every ticket or task this session worked on, in any tracker (Jira-style keys like
  `ABC-123`, Linear issues, GitHub issues and PRs, Notion or todo-app tasks). Find them in the
  conversation, the session name, and the branches, commits and PR titles this session made — not
  the repo's whole history. Read each one's real state with the tool loaded for that tracker (MCP
  or CLI, the right account; a deferred MCP tool is loaded — search for it before skipping). No
  tool for a tracker → list the key as `unchecked`, no error. Compare with what the work did:
  - **Recorded?** A comment (or description update) says what was done, with PR / commit links,
    and what is left.
  - **State right?** Done when finished; In review when a PR waits; still In progress (its comment
    lists what is left) otherwise. Follow the transition, assignee and field rules in the user's
    CLAUDE.md; never propose a reassign or a production write.
  - Each gap is one open item per ticket: `<key>: comment + move to <state> → update`.
- **Leftovers** — every future step the work leaves: follow-ups, re-checks after a deploy or a
  date, steps owed by the user or someone else, parked ideas the user wanted kept. Each gets
  exactly ONE home, the best fit among the tools that exist here (check at run time — a command
  on PATH, a loaded or deferred MCP tool; skip silently what is missing):
  - **agent reminder** — an agent must come back (re-check, retry, resume this work):
    `agent-reminders`, per its skill (one series per session, resuming this session).
  - **calendar event** — a dated real-world action for the user.
  - **todo task** — a personal or work to-do for the user with no fixed time.
  - **ticket** — undated project work nobody has to be brought back for: a new ticket in the
    project's tracker.
  The user's CLAUDE.md routing rules (which app or tracker for which project) win. A ticket
  comment's "what is left" records a leftover but is not its home — the leftover still gets one.
  A leftover already in a home (an existing reminder, event, task or ticket) gets nothing new.
  Best home missing → next best: no calendar or todo tool → a remind-only agent reminder (no
  `--resume`); only when no tool exists at all does it stay in the report as text, under `After the
  close:` and without `!` (a cron or watch that must go on keeps its `!`). Each is one open item
  `later: <what> (<when>) → <home>`.
- **Running here** — everything that ends without a word when the session closes; each is a `!` item:
  - background shells, agents, port-forwards, preview/QA environments, local servers:
    `bash "${CLAUDE_PLUGIN_ROOT}/scripts/session-procs.sh"` lists every process this session started
    that still runs;
  - crons and fixed loops: call `CronList` (a deferred tool: load it first). A pending wakeup
    (`ScheduleWakeup`) shows only in the conversation; a Monitor there and as a process.

  Nothing needs it → `! <what> → stop`. A cron, loop, wakeup or Monitor still needed is a leftover
  (above): before the close it moves to something that survives it, normally an agent reminder.
  A monitor a plugin starts by itself with every session (PullPing's "new activity on a pull request
  this session handles") is never an item: it comes back on resume.
- **Files** — temp/scratch files, work-folder leftovers, generated artifacts, debug logs.
- **Disk** — always, even when everything else is clean. Start from the big-files ledger
  `~/.claude/session-management/big-files/$CLAUDE_CODE_SESSION_ID.md` if it exists (one line per
  big item the session recorded while working) — every entry still on disk must appear in the
  report. Then size every place this session wrote data:
  its work folder (`du -sh <dir>`, then `du -sh <dir>/* <dir>/.[!.]* 2>/dev/null | sort -rh | head -15`),
  temp dirs it made, download targets, and build / package dirs it created in repos (`du -sh` each).
  Sort every leftover into keep (notes, research data, scripts, deliverables) or regenerable (see
  above). Bounded output only — never an unbounded `du` or `find`.
  - **Test and build temp folders** — tests and throwaway builds leave folders in `$TMPDIR` and `/tmp`
    that nothing removes. Find the ones this session's runs made (by the names its commands and tests
    use, and their time) and clean them up. Other sessions' folders stay.
  - **Look before deleting "scratch"** — a folder named scratch, temp or data can hold originals
    (photos, videos, documents the user gave). List it by type and size first; only generated files
    (thumbnails, temporary output) go.
  - **Sizes can mislead** — copy-on-write copies make `du` count the same blocks many times, and freed
    space may not show while a backup snapshot exists. Say so; do not delete more to make up for it.
- **Memory / config** — any gotcha or durable fact learned that isn't saved yet; skills or commands
  that should be patched with a lesson learned here.
- **Reuse candidates** — look back over the whole session for a procedure worth turning into a
  new slash command or skill: a multi-step routine (several commands, checks or decisions in a
  fixed order) that this session ran, or ran more than once, and that is likely to come up again —
  because the user or memory says similar work happens elsewhere (other repos, sessions, tickets),
  or the routine is plainly general. First check what already exists (installed skills and
  commands, `~/.claude/skills`, `~/.claude/commands`, plugin sources): close match → propose
  patching or extending it instead. Skip one-offs, trivial one-liners, and routines tied to this
  session's specific data. Never build one in step 2b — each is an open item
  `build <skill|command> <name>: <what it would do, reused where> → create` (at most 3, best first).
- **Reminders** — if `agent-reminders` is on PATH: `agent-reminders list --session self --json`. One
  whose `session` is another session belongs to that session: never dismiss or change it. Of the rest:
  - the work made it moot → `dismiss <id>` (never one that step 4 just created);
  - kept → is the time right? Then `show <id> --plan --json` (it starts nothing; an error is normal
    for one that only reminds, else its session or folder is gone). Does it run by itself
    (`automatic` and `automatic_runs_allowed`) or wait for a click, and is that what was meant? Will
    the folder and files it needs survive the clean-up? Would its prompt make sense to
    someone who has not read this session: what to check, where, what done looks like? Anything
    wrong → item `reminder <id>: <what> → fix`.
- **Monitoring sessions** — separate sessions this one started to watch a deploy, a pull request, an
  alert or a job. Know them from the conversation and from reminders whose `session` is another one.
  Never message them or read their screen. For each:
  - Still there? `ListAgents`, or the session list of the terminal app it runs in. Not listed, but a
    reminder will resume it → still watching. Neither, and the watch is not over → it died: a
    leftover. No way to list sessions → `state unknown`, never "over".
  - Watch over? Check the watched thing itself (PR merged, deploy finished, end time passed).
    Not over, or not sure → it stays open. Over → item `<name>: watch over → close it`.
  - Reports to this session by message → a closed session gets none: `!` leftover, a reminder to
    come back for the result. By a reminder that resumes this session → fine as it is.
- **App release** — if the `finalize-app-release` skill is installed: for every repo this session
  changed, run its state script (Step 1 of that skill). It prints `SKIP` for repos it doesn't cover —
  drop those silently. For the rest, `STAMP MATCH` or no GAP → nothing to report; otherwise one open
  item `<app>: <n> release gaps → /finalize-app-release <dir>`.

## 2b. Do what you're sure of — no question

- **Drop ignored items.** Read the ignore list; anything it (or a never-raise rule in the user's
  CLAUDE.md / memory) covers is dropped silently. So is anything the user already skipped or
  declined earlier in this session.
- **Local cleanup** — delete every item that fits the definition above with high confidence.
- **Memory** — save each lesson, gotcha or durable fact learned here that isn't saved yet, the
  way the user's CLAUDE.md says (its memory procedure, skill and location; update an existing
  entry before adding one). Patch a skill or command this session found wrong, when the fix is
  clear. Not sure it's worth keeping, or where it goes → open item.
- Each one is a line under `Done:` in the report (`deleted 3 temp files in /tmp/x`, `saved
  memory: <title>`). Never do anything outward-facing, destructive beyond local cleanup, or
  outside this session's own work here. Ticket updates and new reminders, events, tasks or
  tickets are never done here — they are open items.

## 3. Report — SHORT

- **Verdict:** always the first line; the first of these that fits, with the reason in a few words:
  - `keep open because <y>` — a push, deploy or migration is in flight that the close would stop or
    that nothing else watches, or a cron or watch still needed runs only here and no tool can take
    it over.
  - `close after <x>` — a `!` item is open (name what settles it; one that only needs stopping does
    not count), a job is about to end, or a reminder that resumes this session is due now or within
    about 30 minutes.
  - `close now` — the rest. Open items without `!` do not change that: they can wait.
- **Recap:** a few one-line bullets.
- **Open items:** one line each — `<what> → <proposed action>` (path/PR/ticket inline, no evidence
  dumps, no explanations). Only items that need action; skip anything clean.
- Merge similar items (e.g. "3 temp files in X → delete"). One item per ticket (comment + state
  together); leftovers going to the same home merge into one item.
- **Disk:** always shown. First line = total size this session leaves on disk (work folder +
  everything else it wrote). Then one line per leftover ≥ 10 MB, biggest first:
  `<size>  <path>  keep|clean (<why>)`. Anything ≥ 1 GB is marked `⚠`. Every `clean` line also
  becomes an open item `clean <what> (<size>) → delete`; merge them into one item when there are
  several (`clean 4 regenerable dirs (2.3 GB) → delete`).
- **After the close:** always shown: what goes on without this session, one line each as in the
  format. Nothing → `After the close: nothing left.`
- Prefix `!` to an item the close would kill or orphan: anything "Running here", a lesson
  step 2b could not save, an unsent draft, a leftover with no home yet, uncommitted changes in a
  worktree this session created. Unpushed commits and edits in a shared clone stay on disk — no `!`.
- No section headers for empty categories, no per-category walkthrough, no draft messages yet —
  just "notify <who> about <what>". Draft text only when the user picks that item (exception: the
  3g form's ticket comments).
- Whole report fits on one screen.

Format:

```
Verdict: close now | close after <x> | keep open because <y>
Done:
- ...
Disk: <total> left by this session
- <size>  <path>  keep (<why>)
- ⚠ <size>  <path>  clean (<why>)
After the close:
- reminder <id>, <time>, by itself | with a click: <what it does> → Agent Reminders
- <session name> watches <what> until <when> → its own session
- <future work> → <ticket | calendar | todo | file>
Open:
1. <item> → <action>
2. ! <item> → <action>
3. <key>: comment + move to <state> → update
4. ! later: <what> (<when>) → agent reminder | calendar event | todo task | ticket
5. clean <what> (<size>) → delete
Run which? (all / 1,3 / none / ignore 2) — or "close" to close the session
```

If nothing is open: the same without `Open:`, one line saying nothing is open + `Say "close" to close the session.`

### 3g. In Ghostex — open items as ONE form

Use this instead of the `Open:` list only when all hold: a `GHOSTEX_*` env var is set,
`ghostex visual --help` mentions ```questions, at least one item is open, and the report goes to
the user — not to a parent session (the `/finish-session` request came in a message from another
agent/session, or this session reports to a parent → keep the text report above, unchanged).

- Everything above `Open:` stays short text above the form. No `Open:` list, no `Run which?` line.
- Then ONE ```questions block (one form = one ping, never one block per item), read
  `ghostex visual guide forms` once first:
  - `"title": "Close-out <session name>: open items"`, `"submit": "Run picks"`.
  - One question per open item (merged as above), `tag` from `ghostex coordinator next-tag`
    (count up from it). Title names the item in ~10 words, no "it"/"this".
  - `detail` ≥ 120 chars: what it is, what the action does, why you recommend it, with a link to
    the ticket / PR / file / folder. A `!` item says what closing would kill or orphan.
  - Choices, max 4: the action (`Run` / `Do it` / `Delete` / a specific verb, `"recommended": true`
    when sure), `Skip`, `Ignore forever` (detail: never raised again), plus item-specific
    variants where useful (e.g. `Build, Reeco scope` / `Build, user scope`). Mark exactly one
    recommended. `clean` / delete items get `"preselect": false`.
  - Ticket item: `detail` holds the exact comment text and the target state (the one draft written
    before a pick), so picking `Update` approves that text; `Comment only` is the variant;
    `"preselect": false`, since it posts as the user. Leftover item: the proposed home is the
    recommended choice and one other home that fits is the variant (e.g. `Agent reminder` /
    `Todo task`); `detail` says what, when, and why that home.
  - Last question: `Close the <session name> session after running the picks?` — choices
    `Close after picks` and `Keep open` (recommended only when the verdict is `keep open`); detail says closing
    re-checks the items, marks the session done and closes it, and the work folder stays.
- Write only the fenced block (no text around it — the check fails on it) to a file and run
  `ghostex visual check <file>` until clean, then paste the same block and end the turn. If nothing is open, no form: text as above.

## 4. Act on the user's picks

Execute only the approved items, then one line per item: done / skipped / failed. A `clean` item
re-checks each path is still regenerable (pushed, not edited since), deletes it, and says how much
it freed (`freed 2.3 GB`). Then update the ledger: drop deleted entries; an entry the user chose to
keep gets `kept <yyyy-mm-dd>` so it isn't offered again in this session.
A ticket item (`update`): in the text flow, first show the exact comment and target state and
post only after the user approves the text (`1,3 then close` pauses here for that OK before step
5); a form pick of `Update` already approved the text shown in its detail. Then comment and
transition with the tracker's tool, as the user, under the user's CLAUDE.md rules; one line with
the link and new state.
A `later` item creates its home with the tool for it: an agent reminder per the `agent-reminders`
skill (`add … --resume-self --session-name <session name> --subject <one line> --json`, a
self-contained prompt, the same series as this session's other reminders; a human action with no
calendar or todo tool → remind-only, no `--resume`); a calendar event or todo task with title,
date/time and a line of context; a ticket in the project's tracker. What replaces a cron or loop
repeats like it and, when the user's rules allow that, runs by itself (`--auto`); delete the old one
once the new one exists. One line per item with its id or link and when it fires.
A monitoring session (`close it`): check once more that its watch is over, then close it
with the close command of the app it runs in and the exact id this session got when it started it,
never by name or an id from a list. No such id or command → the user closes it.
A `build` item creates the skill or command the way the user's CLAUDE.md says (location, scope,
inventory rules; a skill-creation skill if installed), generalised from what this session did —
no session-specific paths, ids or data — then one line with its name and path.
`ignore <n>` (or "never ask about X again") → append the item to the ignore list (create the file
if missing): this one thing (`release gaps in agentctl`), or the whole kind only when the user
said so (`release gaps, any repo`). Then one line `ignored: <what>`.
End with: `Say "close" to close the session.` A reply like `1,3 then close` runs those items, then
step 5.

Form answers (step 3g) arrive as a `<ghostex-page-answers>` envelope, keyed by question title (or
`name`): the action choice → run that item (with the picked variant); `Skip`, `Keep`,
`"skipped"` or `null` → skipped; `Ignore forever` → ignore list as above; a `(note)` key or
`Additional notes` refines the pick. `Close after picks` → after the picks, go to step 5 (it
counts as the user saying `close`); `Keep open` → end with the one-line results, no close.

## 5. Close — when the user says `close`

**Trigger.** The user's reply, ignoring `ok`/`yes`/`please`/`then`/`and` and punctuation, is
`close` with at most `it`/`this`/`session`/`pane`/`out` after it, optionally after picks
(`1,3 then close`, `all, close` → run those items, then close). `close the PR` / `close RD-123`
is an ordinary request, not this. It counts only while your latest message (a compaction since
then changes nothing) is this close-out report or the result of acting on its picks; otherwise ask
one line — `Close this session (re-check, mark done, close pane)? yes/no` — and close only on yes.
If the report survives only in a compact summary, or new work happened since it, re-run steps 2–3
first, then go on below without waiting for a second answer: a new item the user has not seen is
named in the reply. Never close from a summary.

1. **Check what's left.** Re-check every item from the latest "Open:" list (or form) with a real check (git,
   gh, the issue tracker, files, processes) — done or not; a ticket item has its comment and state,
   a `later` item's reminder, event, task or ticket exists. List the crons and reminders again.
   Items the user didn't pick count as skipped: they saw the list and chose to close. Ask only when
   a `!` item is still open or the verdict would still be `keep open`:
   `Closing kills/orphans: <a>; <b>. Close anyway? yes/no` — on no, stop. Otherwise ask nothing.
2. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/close-own-pane.sh" --dry-run` — says what the close
   would close (`Would close surface:N in workspace:M "<title>": …`). If it says
   `closed nothing` or `close the window yourself`, run only `"$HOME/.claude/bin/claudwork" done` (if
   that file is executable), reply `After the close:` as it is now and what the dry run said, and stop.
   Otherwise reply `After the close:` as it is now and `Closed: <n> done, <m> skipped. Closing <what
   the dry run said>.`, then in ONE Bash call, the last tool call of the session, from this main
   session (never a subagent):
   `test -x "$HOME/.claude/bin/claudwork" && "$HOME/.claude/bin/claudwork" done; bash "${CLAUDE_PLUGIN_ROOT}/scripts/close-own-pane.sh"`
   On success the session ends. The script closes only what it proves to be this session's own pane
   or Ghostex session (a pinned cmux workspace is kept with a fresh shell).
3. If the session is still alive after that, the script printed `… — closed nothing.`: relay that
   line verbatim and stop. Never close a pane or session by hand to make up for it — no `ghostex
   kill`, no `cmux close-surface` / `close-workspace` / unpin (a bare `close-surface` closes the pane
   the user is looking at), and never use `$CMUX_WORKSPACE_ID` (it goes stale when a pane is moved).
