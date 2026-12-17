# padina-qa

Reeco twin: reeco-qa-runner (Reeco plugin marketplace); port loop and report changes both ways; its differences are in its README § Twin and differences.

A QA loop for an app, run by Claude Code agents.

**What it is for:** you finished a change (a feature, a bug fix, any code change) and want it tested before it is
merged and released. Run it on the app you changed: the agents write and run scenario tests for every behaviour
your change adds or alters, and re-run the app's existing QA plan as regression. The plan and tests stay in the
repo, so every change adds to them. Run it in the same Claude Code session that built the change: that agent
already knows what the change must do, the decisions and the edge cases, and passes them to the QA agents
(`ref/change.md`). It also works in a fresh session: add what to focus on, e.g.
`/padina-qa:padina-qa window-organizer snap-to-edge retries`, or `entire app`.

Point it at an app: it mines the real logs and bug reports,
plans the tests with scenario IDs, builds the suites, the coverage check and a runner, then loops
run → fix → review → re-test with regression until the suite is green. Your session is the QA lead; cheap
worker agents do the work.

Built for Roy's setup (his Mac apps, ClaudWork folders, AgentsSessionHopper): everything specific to it is in
`skills/padina-qa/references/area-padina.md` — edit that file for yours.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install padina-qa@padina
```

Then: `/padina-qa:padina-qa <app repo dir or path> [<focus>]` (also `resume`, `status`), or just ask Claude to "QA <app>".
Agents run it themselves: after finishing a code change in one of your apps, before a PR, QA hand-off or release, or
when asked to QA, test or bug-hunt an app. The skill description says so and a `SessionStart` hook
(`hooks/hooks.json`) tells Claude the command exists and when to run it. A run an agent starts follows every gate of
one you start (read-only forensics, no prod writes, approvals, on-screen OKs); a step that needs you is asked
through the normal question path.

It builds on earlier QA work: before planning it looks for test plans and scenario tests already in the repo, on QA
branches (remote and local) and in earlier runs, and amends them instead of starting over. The worktree is cut from
the branch under test (your feature branch), so the QA branch can fast-forward into your own branch. Tests
accumulate for the next change once a QA branch is merged into the repo base.

## The problem

Asking one agent to "write tests and fix the bugs" gives tests that encode today's behaviour, fixes nobody
reviewed, and a run that dies when the session restarts. A good QA run needs evidence first, a plan with IDs,
tests that stay honest about open bugs, a review gate on every fix, and state on disk so the run survives.

## What you get

| Piece | What it does |
|---|---|
| Skill `padina-qa` | The QA lead's procedure: setup + baseline, forensics, plan, test batches, full run + triage, fix loop, stabilisation, report. Phases, rules, resume and amend steps. |
| 9 agents | `qa-sizer` (opus, the only opus agent: reads the diff, picks the QA level skip / light / full, writes a short effort estimate), `qa-forensics` (sonnet, read-only), `qa-architect` (sonnet), `qa-implementer` (sonnet), `qa-runner` (sonnet, diagnoses red runs and flakes), `qa-rnd-lead` (sonnet, read-only), `qa-fixer` (sonnet), `qa-reviewer` (sonnet), `qa-checker` (independent reality check, sonnet; see below). Fable on none of them unless you say yes for that run. Their standing rules live in the definitions, so each dispatch is a few lines. |
| `templates/qa.sh` | The app's runner: scrubs the session environment, gives tests a temp sandbox, prints PASS / XFAIL / XPASS / FAIL / SKIP per scenario ID, and fails on any FAIL, any XPASS, a test not in the plan, a plan ID with no test (unless `DEFERRED`), a test that produced no result, a plan label that no longer matches the result, a duplicate plan ID, or (in `full`) any SKIP or an app that does not compile (`build_app`: the whole app, compile-only). `fast` and `full` tiers. |
| `templates/swift/` | `STACK.md` (test naming, sandbox and settings rules, test command) and `QACase.swift`, the XCTest base class: one result line per scenario, `knownBug(id) { }` (strict expected failure: green while the bug lives, red the day it is fixed so the label must flip), `slowOnly()`, a per-test `sandbox` dir. |
| `references/plan-format.md` | The plan register: `#### <ID> \| P0 \| layer \| STATUS \| title`, labels GUARD / XFAIL-C / XFAIL-S / DECISION / CONTRACT / DEFERRED, the first-run rule, the product-decision table, batches. |
| `references/ledger-template.md` | The run ledger: phases, "Next step" + `dispatched:` line, bugs, fable spend. |
| `scripts/qa-runs.sh` | Repeats `qa.sh` N times without an agent, keeps each run's results and evidence, and decides GREEN/RED and the flakes (`QA_RUNS_FRESH=1` re-runs a prefix from scratch). Agents only diagnose what it finds. |
| `hooks/hooks.json` | `SessionStart`: adds one line to Claude's context, that the `/padina-qa:padina-qa` command exists and that an agent runs it itself when it has finished a change (gates unchanged). |
| `scripts/qa-report.py` + `references/report-format.md` | The round report: after every round the lead writes a small `round.json` (verdict before/after, recommendation, bugs with root cause and fix); the script adds the plan's steps and the kept per-test results and failure messages, and writes one self-contained HTML page per round plus an index across rounds (see below). |
| `references/area-padina.md` | Everything specific to Roy's setup: app locations, setup (run dir, claims, usage), forensics sources, isolation, accounts, fable, report. |

## Independent check

Twice per round an agent outside the run's own chain checks its work, blind first. It gets the app source
(without the QA plan and tests) and the raw field data, writes its own findings, and only then sees the run's
claims. Pass A (after triage): is each bug real and reachable, is each product-decision default backed by
field data, what did the plan miss. Pass B (after the fix loop): is each fix correct and complete for every
field variant of its incident. In the SmartHiddenBar round such a check found a P1 and four more bugs that the
plan and the opus reviews missed, and two unsound decision defaults. Model: sonnet by default; fable only on
your yes for that run.

## The round report

One page per round (a round = phases 4–6 of a first or amendment run), plain HTML that works offline:

- **Verdict:** the build before and after the round (too buggy / not ready / ready for beta / ready for real
  users / stable), the recommendation (keep testing, back to dev: architecture/code/workflows, ready for beta,
  ready for GA) and the highest level the results allow — the script refuses a judgement above it.
- **Results** before vs after, **exit criteria** (fails, flakes, open P0/P1/P2, fixes re-tested and reviewed,
  open decisions, coverage, stabilise runs), **changes to the plan**, residual risks, not covered, manual checks.
- **Tests by topic:** one section per plan area, problems first. Each test is one collapsible row in plain
  words: status badge (icon + word), name, priority, how it runs (automated / agent-inspected / manual). Open it
  for what was checked and what happened, a step table (step, expected, actual, result) with each step's evidence,
  the bug (cause, fix, ticket), and a collapsed "Technical details" part (labels, per-run results, test source,
  failure messages, commits).
- **Evidence for every test, PASS and FAIL:** what the test attached (inputs, outputs, screenshots of sandboxed
  UI), its timing, and per run the command, commit and timings; scrubbed, size-capped, kept for the last 5 rounds.
- **Test plan:** the plan as it stood that round, by topic, with each scenario's purpose, steps, expected result
  and the tests that implement it (linked on GitHub at the round's commit). Every ID links to it.
- **Tabs, filters, links:** five tabs (Summary, Tests, Bugs & fixes, Test plan, Evidence & runs); the Tests tab
  filters by status, priority, how it runs, topic and text and sorts by topic, problems first, priority, ID or name.
  Test source links go to GitHub only once the commit is pushed; before that they open the local file.
- **Index:** every round with its verdict, a per-scenario history across rounds, bugs across rounds.

Scripts decide pass/fail; an agent only inspects (diagnoses a red run or a flake, judges an `agent`-layer check).
On-screen checks (they open windows or menus or take focus on your screen) are the plan layer `screen`: used only
when no headless check can decide, never in routine or stabilise runs, and each run waits for your explicit OK.
Step results come from the test result, never invented. Home paths, tokens and emails are scrubbed; a page that
still has one is not written. Format and field producers: `references/report-format.md`.

What one run leaves behind, in the app repo on a local `qa/<topic>` branch (never pushed by the plugin):
`docs/qa/test-plan.md`, `Scripts/qa.sh`, the scenario tests and their fixes. In the run dir: the ledger,
forensics, plans, batch/fix/review reports and run logs.

## How it keeps cost down

- QA is sized first: one opus call (`qa-sizer`) reads the diff and picks `skip` (docs, config, one-liners: nothing runs),
  `light` (sonnet: targeted scenarios, one run, no forensics, no independent check, no fix-approval agents) or `full`
  (every phase), with a short effort estimate in the ledger; you can override it. A diff with no code skips without
  the sizer.
- Each app keeps a QA history (`history.jsonl` next to its round reports: rounds, releases and bugs that escaped to
  users). An area with a recent escape gets one level more, an area with 3 clean rounds one level less (never below
  `full` for data, permission, security, money or concurrency changes), and commits a round already covered are not
  QA'd again.
- scripts run the tests and decide pass/fail (`qa.sh`, `qa-runs.sh`); sonnet does everything else (tests, fixes,
  forensics, plans, reviews, checks); `model` is passed on every dispatch.
- Fable only when you say yes for that run (default off), one agent at a time; no yes = sonnet.
- Plan once per app, amend later. Read-only design runs beside the single writer; reviews run while the
  next fix is written.

## Requirements

- Claude Code with plugin agents.
- The app's test toolchain. The bundled stack is Swift/XCTest (`swift test`); another stack needs a
  `templates/<stack>/` folder with its `STACK.md` and a helper that writes one result line per test to
  `$QA_RESULTS`, plus the CONFIG block of `qa.sh`.
- bash, sed, awk, comm, git; python3 (stdlib only) for the round report.

## Twin and differences

The twin is named in the line at the top. Area-specific parts are kept in `references/area-padina.md` (the skill and
the agents only point at its sections) and stack-specific parts in `templates/<stack>/`. **Any change to this
plugin must be checked against the twin and ported where it fits**; differences that are area-specific are fine,
note why in both READMEs. Deliberate drift as of 0.4.0:

| Twin has | Here | Why |
|---|---|---|
| Every confirmed bug filed in its ticket system each round, with a fix comment and status change | Not ported. Bugs live in the ledger and the plan; GitHub issues on `roypadina/<repo>` only when Roy asks | No ticket system here; the area file's ticket rule stays |
| Change intent from the ticket | Intent from the conversation, or from the GitHub issue/PR plus the `<focus>` text | Same idea, GitHub instead of a ticket |
| Forensics on hosted log, error and analytics services | The app's own logs, crash reports, in-app reports (GitHub issues), CHANGELOG | Mac apps have none of those services |
| Two test stacks, a `CONFIG.sh` per stack between marker lines in `qa.sh` | Swift/XCTest only; the CONFIG block sits inline in `templates/qa.sh` | One stack; no block to swap |
| Optional caller test project in the CONFIG (a consuming service's test project; only its scenario tests run) | `CALLER_TEST_DIR`: another SwiftPM package of the repo, only its `test_<AREA><NN>_` tests (with `--filter`, whatever the filter matches there) | Filter by test name instead of a namespace |
| Repo-root paths in `tests.tsv` via `git rev-parse --show-prefix` | Already repo-root: `qa.sh` lives at the repo root | A unit inside a monorepo does not exist here |
| Fable | Off by default, only on the user's yes per run; the standing fable grant of 0.5.0 and earlier is gone (0.6.0). Same as the twin | Roy, 2026-12-17: cut QA token use; the twin never had a grant |
| Skill is user-only (`disable-model-invocation`); agent descriptions say "internal step" | Until 0.4.0 the hook only offered the command. Since 0.5.0 agents run it themselves: skill description and hook say when (after a finished change, before PR / QA / release, or when asked to QA), every gate kept | Roy, 2026-12-14. The twin gets the same change in its own session, so this row should disappear once it lands |
| "List the other units the change touches; each is its own run" | Not needed: one package per run | A run covers one app repo |
| "Another engineer's unmerged QA branch: tell the user" | Not ported | Single-user area |
| Diagnostician agent renamed to avoid a clash with the plugin's new name | Still `qa-runner` | No clash here |
| No QA history; the sizer reads only the diff | Per-app `history.jsonl` (rounds, releases, escapes) moves the level one step; no-code diffs skip without the sizer (0.7.0) | Roy, 2026-12-17: QA effort per app version must match the risk and learn from escapes. Ported to the twin as `reeco-qa-runner` 0.4.0 with intended drift: Reeco units have no versioned releases, so its history has only `round` and `escape` lines (escapes from a read-only Jira query for production `Bug`s), it lives in the unit's data dir, "already covered" keys on commit range + patch-id + PR number (fast-forward merges, no squash), the never-below-`full` floors are Reeco's orders, invoices, payments, auth/RBAC and production-data-write areas, and its history is per machine (`REECO_QA_HOME`). Here it is per app in `~/.local/share/padina-qa/<app>/` |
| A ticket key in branch, run and commit names; its own data home; ticket-system probes in setup | Branch `qa/<topic>`, report history `~/.local/share/padina-qa/<app>/` | No tickets; Roy's ClaudWork layout |

## Self-test

`scripts/selftest.sh` builds a throwaway Swift package from the templates and checks the runner's summary,
coverage and exit codes, the kept results, failure notes and evidence (caps, scrubbing, run details without
values), `qa-runs.sh`, and the round report (several tests per ID, live/agent statuses, Setup/Expect steps,
summary-only runs, imports, rotation, plain headlines, ID links, escaping, no external assets, refused
over-judgement, tabs), the app build step, duplicate plan IDs and the version check, plus the 0.4.0 checks
(non-ID evidence dirs skipped, anchored home-path scrub, `QA_RUNS_FRESH`, `FAIL_RE`, the caller package, the hook, the
wiring of the change-focused rounds and version = changelog) (~3 min, temp dir only).

## Layout

```
.claude-plugin/plugin.json
agents/qa-*.md                      the 8 worker/coordinator/check agents
hooks/hooks.json                    SessionStart: offers the command when a change is finished
skills/padina-qa/SKILL.md           the QA lead's procedure
skills/padina-qa/references/        plan format, ledger template, report format, area profile (Padina)
skills/padina-qa/scripts/qa-report.py  round report generator (HTML per round + index)
skills/padina-qa/scripts/qa-runs.sh    agentless repeat runner (GREEN/RED, flakes)
skills/padina-qa/scripts/version-check.sh  phase 0: loaded skill = installed version
skills/padina-qa/templates/         qa.sh runner, swift/ (STACK.md, QACase.swift, QACaseSelfTest.swift)
scripts/selftest.sh                 template self-test
```
