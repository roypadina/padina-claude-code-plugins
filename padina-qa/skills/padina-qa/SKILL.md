---
name: padina-qa
description: Run a full QA loop on an app (built for Roy's Padina Mac apps; area profile references/area-padina.md) - forensics on real logs and reports, a scenario-ID test plan, test suites with strict coverage and a runner (Scripts/qa.sh), then run → fix → review → re-test with regression until green, with an independent reality check of the bugs and the fixes. This session is the QA lead; scripts run the tests and decide pass/fail, an opus sizing call picks the QA level (skip, light or full) and sonnet workers do everything else; fable only when the user says yes for that run (default off); an HTML report after every round. Agents run it themselves: after finishing a code change (feature, bug fix) in one of the user's apps and before opening a PR, sending it to QA or releasing, and whenever asked to QA, test or bug-hunt an app. Also for /padina-qa <app>, "QA this app", "QA the change I just built", "build a test suite for <app>", "find and fix the bugs in <app>", "resume the QA run", or "QA status".
argument-hint: "<app repo dir or path> [<focus>] | resume | status"
---

# padina-qa — QA lead procedure

**What it is for.** The engineer has finished a change (a feature, a bug fix, any code change) and runs this before
the change is merged and released. The round tests that change: every behaviour it adds or alters gets new
scenarios, and the app's existing test plan and scenario tests re-run as regression. The plan stays in the repo, so
each change adds to it. Without an open change (the work is already merged) it tests the app as a whole.

Who starts it: **an agent runs it on its own** once it has finished a code change (feature, bug fix) in one of the
user's apps and before it opens a PR, sends the change to QA or releases it, or when asked to QA, test or bug-hunt
an app; the user can also type the command. A run started by an agent follows exactly the same gates as one the
user started: nothing below is relaxed. A step that needs the user (an approval, a product decision, an on-screen
check, a model switch) is asked through the normal question path and waits for the answer; never assume it.

Two ways to start it:
- **In the session that built the change (the main way).** You already hold the context: the issue, the branch, what
  the change must do, the decisions and why, the edge cases discussed, what was left out on purpose. Use it: answer
  the setup questions from the conversation, ask only what it does not settle, and write that intent into
  `ref/change.md` (phase 0 step 9). The agents see only the run dir, so the intent must be in that file.
- **In a fresh session.** No context: the user's `<focus>` text says what to test (a flow, a feature, a GitHub issue
  or PR, or the entire app); the intent comes from that issue or PR (`gh issue view` / `gh pr view`, read-only) and
  the focus text.

You (the main session) are the **QA lead**. You keep the context, own the ledger and decide; the plugin's
agents do the work. Read the area profile `references/area-padina.md` first (where things live, setup, log
sources, isolation, fable, report), `references/plan-format.md` before phase 2, `references/report-format.md`
before phase 7, and copy
`references/ledger-template.md` at setup. Stack specifics (test command, base class, naming) are in
`templates/<stack>/STACK.md`; this plugin ships `swift`.

Arguments: `<app>` (repo dir name per the area profile, or a path), then optional free `<focus>` text (what to test;
`entire app` = the whole app). `resume` → § Resume. `status` → print the ledger's state, phases and Next step,
nothing else.

## Hard rules (every phase)

1. **Files, not memory.** Every plan, report and decision goes to the run dir as it happens; agents create their
   output file before their first long read and append each section when it is done (a killed agent must leave its
   partial work on disk). At your next look after a dispatch, check the file exists; none → resume the agent with
   "write the file first". The ledger's "Next step" is always true.
2. **Never end a turn with an undispatched next step.** A lead turn ends only with (a) a worker running in the
   background and a `dispatched:` line in the ledger, or (b) ledger state `WAITING` (on the user, with the question
   asked), `BLOCKED` or `DONE`. Reading a result and stopping is the classic failure (ASH run: 35 min idle).
3. **Pass `model` on every dispatch** (table below). Never upgrade a worker to save a retry; fix the brief.
4. **One writer per worktree.** Read-only agents (forensics, rnd-lead, reviewer) may run in parallel with the
   one writer. Writers make one local commit per batch/group; uncommitted work survives in the worktree (Resume handles it).
5. **Isolation.** Tests and agents never touch real app state (area file § Isolation); tests run only through
   `Scripts/qa.sh` (env scrub + temp sandbox). Never push, branch remotely, tag, release or install.
6. **Verify one claim per worker report** cheaply (a grep, a `git show --stat`, a filtered `qa.sh` run). Workers
   say "passes" about tests they never ran.
7. Bounded output: `| tail -n`, `head`, grep the log; `set -o pipefail` (a `cmd | tail` hides the exit code).
8. **Scripts decide pass/fail, agents inspect.** Runs go through `scripts/qa-runs.sh` (Bash, background), which
   keeps results and evidence and prints GREEN/RED and the flakes. An agent is dispatched only to diagnose a red
   run or a flake, or to judge an `agent`-layer check; it never decides what a script can.
9. **On-screen checks only with the user's OK, per run.** Anything that opens windows or menus, moves the pointer
   or takes focus on the user's screen (plan layer `screen`) runs only when no headless check can decide it, never
   in routine or stabilise runs, and each run needs the user's explicit OK first (§ On-screen checks).

## Roles

| Agent (`padina-qa:` prefix) | Model | Reads / writes |
|---|---|---|
| `qa-sizer` | opus (the only opus worker) | read-only: the diff → `sizing.md` (level + estimate) |
| `qa-forensics` | sonnet | read-only → `forensics.md` |
| `qa-architect` | sonnet; `fable` only if the user said yes to fable for this run | read-only → `test-plan.md` (+ amendments) |
| `qa-implementer` | sonnet | worktree, one batch → commit + `batch-reports.md` |
| `qa-runner` | sonnet | read-only: diagnoses a RED run or a flake from logs + evidence → `runs/<prefix>-diagnosis.md` |
| `qa-rnd-lead` | sonnet | read-only → `fix-plan.md` (one section per bug group) |
| `qa-fixer` | sonnet | worktree, one fix group → commit(s) + `fixes-report.md` |
| `qa-reviewer` | sonnet; `fable` for batched fix approval only if the user said yes to fable for this run | read-only → `reviews.md` |
| `qa-checker` | area profile § Independent check (default sonnet) | read-only, blind first → `check-a.md`, `check-b.md` |

Dispatch with the Agent tool, `subagent_type: "padina-qa:<agent>"`, `model: …`, in the background; pass `name: qa-<role>-<id>` (log it in the `dispatched:` line) and
`run_in_background: true` only where the Agent tool has those parameters, and a short prompt: run dir, worktree, the batch/bug ids, anything new since the plan. The standing rules live
in the agent definitions — don't repeat them. A named running agent reads a new message only after its current run ends: to change its brief mid-run, stop it (TaskStop) and re-dispatch with the update, or queue the update for its next run. If a killed agent's id is known, resume it with SendMessage
("continue from <file>") before starting a new one. Fable: only when the user said yes to it in the phase 0 step 1 question for this run (default no); one at a time, never a fan-out; log each use in the ledger's fable table. No yes = sonnet.

## QA levels (sized per change, phase 0 step 2a)

One opus call (`qa-sizer`) reads the diff and picks the level; everything after it is sonnet. The level and a short
estimate go in the ledger (`QA level:` line) and are shown to the user as one line; the user can override it, up or down.
An explicit user request to QA the change caps `skip` at `light`; a `whole app` change is `full`. The app's QA history
(§ QA history) moves the level by one step per area. Levels as a rule may name them: `skip` = L0, `light` = L1, `full` = L2.

| Level | When | What runs |
|---|---|---|
| `skip` | docs, comments, formatting, config values, generated files, a one-liner with no new behaviour | Nothing past step 2a: no worktree, no agents; the app's own unit tests and CI still run as usual. Ledger `DONE (skipped: <why>)`, a `round` history line, one line to the user. |
| `light` | small change (≈ ≤150 source lines, ≤5 files), one flow, no data-format, persistence, permission, money or concurrency change | Phase 0 as written. No phase 1 forensics (so no `forensics.md` and no XFAIL-C; tell the architect). Phase 2: architect (sonnet), cap ~12 scenarios, one batch B1. Phase 3: one implementer run. Phase 4: one `full 1` + one `fast 3`, triage as written. No independent check A or B. Phase 5: the lead writes the short `fix-plan.md` in the normal format and a `reviews.md` line `APPROVED (lead, light)` before the fixer runs, `qa-fixer` (sonnet) fixes, the lead reads the commit (`git show`) instead of rnd-lead and reviewer; one full `qa.sh fast` per group. Phase 6: one `fast 3` + one `full 1`. Phase 7 as written, check column `not run (light)`. |
| `full` | new feature, data-format, persistence, permission, money or concurrency change, >~400 source lines, several behaviours, `whole app` | All phases below, as written. |

Upgrade `light` → `full` (log it, tell the user) when: more than 2 bug groups, a bug whose root cause is not visible in the diff, or a red old GUARD. Never downgrade a running round.

## QA history (per app)

One append-only file per app, `history.jsonl` in the report history dir (area profile § Report), so every sizing
learns from earlier rounds and releases. One JSON object per line; never edit or reorder a line (a correction is a new
line). Three kinds:

- `round`: every sizing decision, `skip` included: `{"date":"YYYY-MM-DD","kind":"round","version":"<version under test>","range":"<baseline sha>..<to sha>","ref":"<branch under test>","pr":<PR number or null>,"level":"skip|light|full","areas":["..."],"found":<confirmed bugs, null for skip>,"summary":"<one line>"}`; `to` = the last commit the round tested (the QA worktree's HEAD, fixes included)
- `release`: written by the release step: `{"date","kind":"release","version":"X.Y.Z","range":"v<prev>..vX.Y.Z","level":"<QA level that covered it, or none>","areas":[...],"summary"}`
- `escape`: a bug users could hit in a released version, fixed later: `{"date","kind":"escape","version":"<first release with the bug>","fixedIn":"<version>","areas":[...],"summary"}`. The release step writes these from the version's `### Fixed` lines; never for a bug made and fixed between two releases.

`areas` = repo-relative path prefixes: the deepest source folder (or the one file) that holds the change, e.g.
`Sources/App/Sync`. A changed file is in an area when its path starts with it. Reuse an area already in the file when
it covers the change, so names stay stable. Append, never with an editor:
`mkdir -p <dir> && python3 -c 'import json,sys; print(json.dumps(json.loads(sys.argv[1])))' '<one JSON object>' >> <dir>/history.jsonl`
(invalid JSON appends nothing).

How sizing uses it (the sizer reads `tail -n 60`; no file = neutral, never "clean"):
- **Escapes raise.** A changed file in an area with an `escape` line from the last 6 months → one level up
  (`skip` → `light`, `light` → `full`), and the scenarios cover that area's escaped bugs first.
- **A clean record lowers.** Every changed source file sits in an area with 3 or more `round` lines at
  `light`/`full` with `"found": 0` and no `escape` line → one level down. A raise beats a lower. Never below `full` for a data-format, persistence, permission, security, money
  or concurrency change, and never below `light` when the user asked for QA.
- **Covered commits are not re-QA'd.** A commit is covered by a `light`/`full` `round` line since the last
  `release` line when it is inside the line's `range` (`git rev-list <from>..<to>` lists it), or its
  subject ends in `(#<n>)` and the line has `"pr": <n>` (squash merges get a new sha). Anything else, a missing object
  included, is not covered. Version-bump-only commits need no QA. Baseline of the diff: a feature branch →
  `origin/<repo base>...<branch>` as always; the change already on the base branch → the latest release tag, and the
  lead gives the sizer the covered commits to leave out.

## Phase 0 — Setup + baseline (lead, ~10 min)

0. `<skill dir>/scripts/version-check.sh`: exit 1 (this session loaded an older padina-qa than the installed one)
   → stop, ask the user to run `/reload-plugins`, start again. Never run a round on a stale copy.
1. Resolve the app repo; `git fetch`; read its CLAUDE.md, README, build manifest, test targets and the notes
   the area profile lists. **One question batch** (chat), only for what the conversation does not settle (in the
   session that built the change, show what it settles as one line to confirm): the branch under test (area
   profile § Setup), the issue or PR the change belongs to (if any), the topic, and fable for this run (default no; a yes covers the plan, fix approval and the check, one agent at a time).
2. Area profile § Setup (claims, run dir). Copy the ledger template to `<run dir>/ledger.md` (state ACTIVE),
   and copy `references/area-*.md`, `references/plan-format.md` and `templates/<stack>/STACK.md` into
   `<run dir>/ref/`: agents cannot read plugin paths, only the run dir.
2a. **Size the QA.** Work out the baseline (§ QA history). The diff touches no code (only `*.md`, `docs/`, images,
   `CHANGELOG.md`) and the user did not ask for QA → `skip` without the sizer. Otherwise dispatch `qa-sizer` (`model: "opus"`; run dir, repo, repo base, branch under test, baseline, the history file path, issue/PR, focus; nothing else) and read its `sizing.md`. Record `QA level:` and its estimate in the ledger and show the user one line (`QA level: light, ~10 scenarios, ~200k sonnet tokens: override?`). Do not wait for an answer unless the user already asked to be asked; an override wins. `skip` → § QA levels (stop here). `light`/`full` → continue.
3. Worktree, after step 8's search (so you know about any earlier QA branch): `git -C <repo> worktree add --no-track -b qa/<topic> <run dir>/wt <base>` (`<base>` = the branch under test: the local branch when it is ahead of its remote (`git rev-list --count origin/<branch>..<branch>` > 0), else `origin/<branch>`; `<repo base>` below = the repo's default branch). When step 8 found a plan only on an unmerged QA branch that does not contain the change, still cut from the branch under test, then bring that QA branch's `docs/qa` and scenario tests in (merge or rebase) and say which in the ledger.
4. Look at what each test target does before running anything (app-hosted, on-screen, network, GUI → excluded
   from qa.sh; on-screen ones become `screen` checks, § On-screen checks). Then the baseline: the stack's baseline command (STACK.md § Baseline: env scrub, counts, the
   app's own env gates) in the worktree, log to `runs/00-baseline.log`, record counts. A red baseline is recorded as pre-existing, not fixed silently.
5. Check usage (area profile § Setup) and set the run's budget in the ledger: scenario cap
   (small app ~30–60, large ~150; `light` ~12), fable cap 0 unless the user said yes for this run, and the independent check's
   model (area profile § Independent check: its default, or what the user OKs now).
6. Round: 1 for the first run on this app, else the highest `round-NN.json` in the report history dir (area
   profile § Report) + 1; write it on the ledger's `Round:` line.
7. The lead stays on the session's model; on a costlier one (fable), tell the user once and let them decide. Record `Lead model / ~tokens` in the ledger.
8. **Build on what exists, never start over.** Look for earlier QA work on this app before any plan:
   - plans: `git ls-tree -r --name-only <ref> | grep '/qa/test-plan.md$'` on the branch under test and on
     `origin/<repo base>`; then every QA branch, remote and local (`git branch -a --list '*qa/*'`), with
     `git log -1 <branch> -- docs/qa`;
   - scenario tests already in the app (`grep -rlE 'func test_[A-Z]+[0-9]+[a-z]?_'` over the `TEST_DIR` and `CALLER_TEST_DIR` of its `Scripts/qa.sh`, else `Tests` and `tests`) and earlier runs of this app
     (the report history dir `round-*.json`, `qa-<app>/` run dirs in earlier ClaudWork folders).
   Write what you found on the ledger's `Prior QA:` line. A plan for this app exists → amendment run (§ Amend later):
   keep the plan, its IDs and the CONFIG block, append to it; refresh the rest of `qa.sh` and the helper from the
   templates; no fable. It exists only on an unmerged QA branch: stack on it as step 3 says (two plans for one app collide on IDs).
   A fresh plan only when nothing exists; say so in the ledger.
9. **The change under test.** `origin/<repo base>...<base>` (merge base to the branch under test): `git log --oneline
   origin/<repo base>..<base>`, `git diff --stat origin/<repo base>...<base>`, then the diff itself, read by you. Write
   `<run dir>/ref/change.md`: the commits, the files, and one line per behaviour the change adds or alters (new
   logic, flows, branches, settings, file or data formats), each with file:line. No commits (the branch under test
   is the repo base) → the commits of the issue or PR (`git log --grep '#<n>' origin/<repo base>`) when there are any, else
   `change.md` says `whole app` and the round covers the app. A `<focus>` narrows or widens it (`entire app` →
   `whole app`). Above the behaviour lines, an **Intent** section: what the change must do (acceptance criteria),
   decisions and why, edge cases already discussed, what was left out on purpose, known risks. Its source: this
   session's conversation when it built the change; else the GitHub issue or PR (title, body, comments, read-only)
   and the user's focus text. Mark each intent line with its source.

## Phase 1 — Forensics (sonnet, background; not run at `light`)

Dispatch `qa-forensics`: app, worktree, area-file source list (it also reads `ref/change.md`). Output: `forensics.md` with confirmed bug
classes (count, example, file:line), suspected ones, and which sources were empty. While it runs: read the code
paths yourself enough to judge the plan (what is testable, which harness is missing). **No bug found** is a
valid result — say so; the plan then leans on GUARDs and the history's fixed bugs.

## Phase 2 — Test plan (architect, once per app)

Dispatch `qa-architect` with `model: "sonnet"` (`"fable"` only if the user said yes to fable for this run; log it in the ledger's fable table). Inputs: `ref/change.md`, forensics.md, your notes on code paths and harness limits, existing
tests, the scenario cap, `references/plan-format.md`. Output: `test-plan.md` in the run dir (PD table and
batches included). Lead check: every XFAIL-C cites forensics; every state path is redirectable or has a harness
task; batches are ≤ ~12 scenarios; every behaviour line of `ref/change.md` has at least one P0 scenario (the plan cites it). Every ID of batches after B1 must be `DEFERRED` in the headers (plan-format § Rules). Then copy it to `<wt>/docs/qa/test-plan.md` (canonical from now on: agents read and edit only that copy; the lead copies it back at phase 7), and copy
`templates/qa.sh` → `<wt>/Scripts/qa.sh` (edit only its CONFIG block, per STACK.md) and the stack's helper
(STACK.md) into each scenario test target; run the helper self-test once if the stack ships one (STACK.md § Files).
The CONFIG's `build_app` must compile the whole app, compile-only (never the script that installs or launches it):
an unfiltered `full` fails without it. An app not built by SwiftPM: STACK.md § Apps not built by SwiftPM. Commit `test(qa): plan + runner`.

## Phase 3 — Tests (implementer per batch, sequential)

For B1..Bn: dispatch `qa-implementer` (sonnet) with the batch id. B1 = harness + 2–3 GUARDs that prove it. `qa.sh fast` is green after every batch (later batches stay `DEFERRED`). After each commit the lead reads every app-source hunk of it (`git show <sha> -- <source dirs>`): only plan-listed harness tasks (H-n) may touch app source.
After each report: spot-check (rule 6), tick the ledger, dispatch the next batch in the same turn. First-run
flips (plan-format § Rules) come back in the report: accept XFAIL-S → GUARD; a red GUARD → the lead decides in the same turn (plan-format § Rules: fix the test, or new row F-n with the bug assert in `knownBug`, header `XFAIL-S`; the batch stays green);
a passing XFAIL-C → re-check the evidence before anything else.

## Phase 4 — Full run + triage (script, lead triage)

Run in the background (Bash `run_in_background`): `<skill dir>/scripts/qa-runs.sh <wt> <run dir>/runs r<round>-before-full full 1`,
then the same with `r<round>-before-fast fast 3`. Each run keeps `.results`, `.notes` and `.evidence/` for the
round report's "before"; `<prefix>.summary.md` has the verdict and the flakes. A failure you cannot place from the
summary and the failure notes → dispatch `qa-runner` (diagnosis) on that prefix. The `deferred:` list must equal the IDs the plan defers on purpose (their body says why); any other ID = an unbuilt batch → dispatch it. Triage from its report: FAIL (real bug or broken test —
look), XPASS (fixed → implementer flips label), XFAIL (open bugs → group them by root cause into F-n rows in
the ledger, P0 first), flakes (pass/fail across the 3 runs → a stabilisation item, not a bug).

## Independent check (twice per round: A after triage, B after the fix loop)

The run's agents can share a blind spot: in the SmartHiddenBar round an outside check found a P1 and four
other bugs the plan and the reviews missed, and two product-decision defaults with no field data behind them.
`qa-checker` (model: area profile § Independent check) works blind first, so the blindness is in what you give it:

1. Check dir **outside the run dir**: `<run dir>/../qa-<app>-check-<a|b>/`. Into it: `src/` =
   `git -C <wt> archive <commit> -- . ':!docs/qa' ':!<scenario test dirs>' | tar -x -C src` (no plan, no QA tests,
   no git metadata); `field/` = only raw external excerpts (the ones forensics copied into the run dir: log lines, crash reports, issue texts, the CHANGELOG):
   strip every line that names plan IDs, F-n ids, fix plans or this run's commit subjects (so no git fix log of the run) — the blindness is lost otherwise; plus a copy of
   `ref/area-*.md`; never `forensics.md`, the plan or the ledger. The check dir is built from `git archive` only: the checker never reads the worktree or runs git in it. Pass B also: `fixes.diff` = `git -C <wt> diff <fix base>..HEAD -- <app source dirs>` (diff output only, no commit messages)
   and `base/` (the same archive at `<fix base>`: the last commit before the first fix, on the ledger's `Fix base:` line).
2. Step 1 (blind): dispatch `qa-checker` with the check dir and the pass only. It writes `## 1. Independent
   findings` to `check-<a|b>.md` and returns.
3. Step 2: only after that section exists, send it the claims (SendMessage; a new dispatch if it died: "section 1
   is done, do not change it"): pass A = the ledger bug rows, the PD table, `<wt>/docs/qa/test-plan.md`; pass B =
   `fix-plan.md`, `reviews.md`, the ledger rows. It appends verdicts, missed bugs and what it could not check.
4. Copy `check-<a|b>.md` into the run dir. Act: `NOT REAL` → the test or the harness is wrong (implementer);
   `TEST TOO NARROW` → amend the scenario; a missed bug → new F-n row and ID (you allocate), a red test, then the
   fix loop; `DEFAULT UNSOUND` → PD default back to today (or the data it needs) and the PD question to the user;
   pass B `INCOMPLETE`/`WRONG` → must-fix or new F-n before phase 6. Record each verdict in the ledger's
   `Check` column (it goes into `round.json` as the bug's `check`).

**When:** pass A after phase 4 triage, in parallel with the first rnd-lead run; fix approval waits for its
verdicts. Pass B after the last fix review, before phase 6 (its findings need fixes, then stabilise once).

## Phase 5 — Fix loop (per bug group F-n)

```
rnd-lead (sonnet) plans F-n ─┐
                           ├→ approval → fixer (sonnet) F-n → reviewer (sonnet) F-n ┐
rnd-lead plans F-n+1 ──────┘                                    fixer F-n+1 ───────┴→ must-fixes ride first in the next fixer run
```

1. `qa-rnd-lead` writes the plan for 2–4 groups at once into `fix-plan.md` (root cause, smallest fix, file:line,
   which XFAIL flips, new GUARD tests, risks).
2. **Approval, batched:** one `qa-reviewer` run with `model: "sonnet"` (`"fable"` only if the user said yes to fable for this run) over the whole
   batch of plans → `APPROVED` / `APPROVED-WITH-CHANGES` (must-fixes override the plan) / `REJECTED` (rnd-lead re-plans that group once; the re-approval is sonnet).
3. `qa-fixer` (sonnet): one group per run (groups that edit the same function: one run, one commit per group, each with its own full fast run and its own review); the knownBug wrapper is removed only when its test passes; full
   `qa.sh fast` before the commit (regression); one local commit per group.
4. `qa-reviewer` (sonnet) reviews the commit (`git show <sha>`) while the fixer starts the next group. In the first hand-run 6 of 6
   fix reviews found a real must-fix: never skip it. Must-fixes go as a small separate commit at the start of
   the next fixer run (`fix: F-n review`).
5. Ledger row: fixed sha, review verdict. Bugs found during the loop (review, run, check, user) → new ID; the lead writes its plan header, the implementer the test with the bug assert in `knownBug` (red before the fix).
   **New IDs are yours only:** agents propose `<AREA>-NEW<n>`; before the fixer runs, give each the next free
   number of its area (`grep -E '^#### <AREA>-' <wt>/docs/qa/test-plan.md`) and write the map in the ledger
   (§ ID map). `qa.sh` fails a plan with a duplicate ID.
6. A REJECTED fix commit: the lead decides revert or re-plan (rnd-lead, sonnet re-approval). The must-fixes of the last fixer run get one more short fixer run. A DECISION XFAIL in triage goes to the PD table, not the Bugs table.
7. A fix group that edits an existing (non-scenario) test file: the fixer runs that test class's tests (STACK.md § Running) and reports it,
   unless the class sits in a target phase 0 step 4 excluded (app-hosted, GUI): then skip it and say so; list those files in the ledger ("Touched existing tests").
8. A fix group that depends on an open PD waits for the user's PD answer before the fixer runs (ledger: `blocked: PD-n`).
   The user wants it built anyway → the commit header ends with `(PD-n pending)` and the report lists it as droppable.
9. User-visible fixes carry the area profile § Fixes extras (CHANGELOG `[Unreleased]` line, guide note); say so in
   the fixer brief, the reviewer checks them.

## Phase 6 — Stabilise (script)

`qa-runs.sh` (background): `r<round>-after-fast fast 10`, `r<round>-after-load fast 3 QA_WORKERS=8`,
`r<round>-after-full full 1`, plus one run of the ledger's "Touched existing tests" (STACK.md § Running); every summary GREEN (the report's "after"; a re-stabilise after a flake fix
runs with `QA_RUNS_FRESH=1`, which deletes the old `<prefix>-<n>.*` runs first, else it reprints them). `agent`-layer checks: dispatch one sonnet agent to judge their evidence and write the verdicts for
`round.json` `inspections`; `manual` checks go to the user as steps (their answers become inspections). A 1-in-N flake is a bug in the
test or the app: fix it (implementer/fixer), then repeat the 10×. Workers' "3 clean runs" missed 1-in-4 flakes.

## On-screen checks (`screen` layer)

1. The plan has one only when no headless form can decide it (plan-format § Rules); push back on the architect
   otherwise. Keep them few and batch them, so the user is asked once per round, not per check.
2. Before each run, ask the user (area profile § Isolation: how) and say what will open on the screen, for how
   long, and what the user must not touch meanwhile. No answer = not run: the scenario stays "not run" in the report.
3. Run it by its own script, never through `qa.sh`, `qa-runs.sh` or the stabilise runs; record the result as an
   `inspections` entry (`"by": "owner"` or `"agent"`, the script's verdict and the evidence) in `round.json`.

## Phase 7 — Report (lead)

Branch hygiene: privacy grep over `git diff <base>..HEAD` (paths, names, tokens), remove process-only plan text, note whether the app's CI runs the new timing-based tests. Copy `<wt>/docs/qa/test-plan.md` back over `<run dir>/test-plan.md`.
Round report (`references/report-format.md`): write `<run dir>/round.json` (judgement before/after with the reason,
recommendation, bugs from the ledger with the one-line root cause/fix lines and the independent check's verdict
(`check`), PDs, risks, not covered, manual
checks, the plain-language `tests` lines for every scenario that did not pass or has a bug, topic lines, `source`), then `python3 <skill dir>/scripts/qa-report.py <run dir>/round.json --history <history dir>`; exit 1 →
fix the record (a refused judgement means the results do not support it). Append the round's `round` line to the QA
history (§ QA history): `range` = baseline..the worktree's HEAD, `ref` and `pr` of the branch under test, `level` = the level the round
ended at, `found` = confirmed bugs, `areas` = the change's areas plus each bug's. Publish the round page (area file
§ Report) with, beside it: flakes fixed, fable spend (and the sizing's estimate against the real agent count). Decisions to the user: push/PR of the `qa/<topic>`
branch, PD defaults, open bugs. Tell the user plainly: the plan and the scenario tests only build up for the next change
once this branch is merged into the repo's base; until then the next run stacks on it. Ledger state `WAITING` (or `DONE` once decided). Area profile § Setup
release step (claims). Keep the worktree until the user decides; remove it only by its exact path.

## Resume (after a session move, restart, /compact)

0. New session: `git -C <repo> worktree list` → the `…/qa-<app>/wt` entry; its parent is the run dir.
1. Read `ledger.md` (state, Next step, last `dispatched:` line) and `git -C <wt> log --oneline -n 10` + `git -C
   <wt> status -sb` (uncommitted work of a killed writer survives in the worktree).
2. A killed agent with a known id → SendMessage it to continue; otherwise re-dispatch the same step with "the
   worktree may hold your partial edits: read `git diff` first". An output file that is skeleton-only (headings, every body
   `TODO`) → re-dispatch with "fill the TODO sections, keep the done ones".
3. Continue the phase. Background agents die with the host session: never assume one still runs.

## Amend later (new bug, new feature)

Don't re-plan. `qa-architect` (sonnet) appends (to the worktree plan copy) scenarios/PDs/batches to the existing plan; then phases 3–6 build and fix
the new IDs only. Every run (phases 4 and 6) runs the whole plan, old IDs and new: the old ones are the regression
for the change, and a red old GUARD is a regression bug of this change.

Setup of an amendment run (stacked on an earlier QA branch): worktree from that `qa/*` branch when it contains the change under test (from
`origin/<repo base>` once it is merged), else from the branch under test with the QA branch brought in (phase 0 step 3); refresh `<run dir>/ref/` from the installed plugin; a refreshed `qa.sh` keeps
the old CONFIG block: add `build_app` and `FAIL_RE` to it if missing (an unfiltered `full` fails without `build_app`); continue the ledger with
a new section; the lead commits the amended plan (phase 2 rule); after the earlier PR is squash-merged, rebase
the new branch onto `origin/<repo base>`.
