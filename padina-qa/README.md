# padina-qa

A QA loop for an app, run by Claude Code agents. Point it at an app: it mines the real logs and bug reports,
plans the tests with scenario IDs, builds the suites, the coverage check and a runner, then loops
run → fix → review → re-test with regression until the suite is green. Your session is the QA lead; cheap
worker agents do the work.

Built for Roy's setup (his Mac apps, ClaudWork folders, AgentsSessionHopper): everything specific to it is in
`skills/padina-qa/references/area-padina.md` — edit that file for yours.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install padina-qa@padina
```

Then: `/padina-qa:padina-qa <app repo dir or path>` (also `resume`, `status`), or just ask Claude to "QA <app>".

## The problem

Asking one agent to "write tests and fix the bugs" gives tests that encode today's behaviour, fixes nobody
reviewed, and a run that dies when the session restarts. A good QA run needs evidence first, a plan with IDs,
tests that stay honest about open bugs, a review gate on every fix, and state on disk so the run survives.

## What you get

| Piece | What it does |
|---|---|
| Skill `padina-qa` | The QA lead's procedure: setup + baseline, forensics, plan, test batches, full run + triage, fix loop, stabilisation, report. Phases, rules, resume and amend steps. |
| 7 agents | `qa-forensics` (opus, read-only), `qa-architect` (opus; fable within the grant), `qa-implementer` (sonnet), `qa-runner` (sonnet, diagnoses red runs and flakes), `qa-rnd-lead` (opus, read-only), `qa-fixer` (sonnet), `qa-reviewer` (opus; fable for batched fix approval within the grant). Their standing rules live in the definitions, so each dispatch is a few lines. |
| `templates/qa.sh` | The app's runner: scrubs the session environment, gives tests a temp sandbox, prints PASS / XFAIL / XPASS / FAIL / SKIP per scenario ID, and fails on any FAIL, any XPASS, a test not in the plan, a plan ID with no test (unless `DEFERRED`), a test that produced no result, a plan label that no longer matches the result, or (in `full`) any SKIP. `fast` and `full` tiers. |
| `templates/swift/` | `STACK.md` (test naming, sandbox and settings rules, test command) and `QACase.swift`, the XCTest base class: one result line per scenario, `knownBug(id) { }` (strict expected failure: green while the bug lives, red the day it is fixed so the label must flip), `slowOnly()`, a per-test `sandbox` dir. |
| `references/plan-format.md` | The plan register: `#### <ID> \| P0 \| layer \| STATUS \| title`, labels GUARD / XFAIL-C / XFAIL-S / DECISION / CONTRACT / DEFERRED, the first-run rule, the product-decision table, batches. |
| `references/ledger-template.md` | The run ledger: phases, "Next step" + `dispatched:` line, bugs, fable spend. |
| `scripts/qa-runs.sh` | Repeats `qa.sh` N times without an agent, keeps each run's results and evidence, and decides GREEN/RED and the flakes. Agents only diagnose what it finds. |
| `scripts/qa-report.py` + `references/report-format.md` | The round report: after every round the lead writes a small `round.json` (verdict before/after, recommendation, bugs with root cause and fix); the script adds the plan's steps and the kept per-test results and failure messages, and writes one self-contained HTML page per round plus an index across rounds (see below). |
| `references/area-padina.md` | Everything specific to Roy's setup: app locations, setup (run dir, claims, usage), forensics sources, isolation, accounts, fable grant, report. |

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
- **Index:** every round with its verdict, a per-scenario history across rounds, bugs across rounds.

Scripts decide pass/fail; an agent only inspects (diagnoses a red run or a flake, judges an `agent`-layer check).
Step results come from the test result, never invented. Home paths, tokens and emails are scrubbed; a page that
still has one is not written. Format and field producers: `references/report-format.md`.

What one run leaves behind, in the app repo on a local `qa/<topic>` branch (never pushed by the plugin):
`docs/qa/test-plan.md`, `Scripts/qa.sh`, the scenario tests and their fixes. In the run dir: the ledger,
forensics, plans, batch/fix/review reports and run logs.

## How it keeps cost down

- scripts run the tests and decide pass/fail (`qa.sh`, `qa-runs.sh`); sonnet writes tests and fixes and diagnoses
  red runs, opus does forensics, plans and reviews; `model` is passed on
  every dispatch.
- Fable only where the area profile allows (here: the first test plan per app and batched fix approval, one
  agent at a time); when the fable limit is hit, an opus planner.
- Plan once per app, amend later. Read-only design runs beside the single writer; reviews run while the
  next fix is written.

## Requirements

- Claude Code with plugin agents.
- The app's test toolchain. The bundled stack is Swift/XCTest (`swift test`); another stack needs a
  `templates/<stack>/` folder with its `STACK.md` and a helper that writes one result line per test to
  `$QA_RESULTS`, plus the CONFIG block of `qa.sh`.
- bash, sed, awk, comm, git; python3 (stdlib only) for the round report.

## Twin: the Reeco QA plugin

A Reeco twin of this plugin is planned in the Reeco plugin marketplace. Area-specific parts are kept
in `references/area-padina.md` (the skill and the agents only point at its sections) and stack-specific parts in
`templates/<stack>/`, so the twin will swap the area file and add its own stack folder. **Once it exists, any change to this plugin
must be checked against the twin and ported where it fits**; differences that are area-specific are fine, note
why in both READMEs.

Port items for the twin (not built there yet):
- 0.2.0 round report: `scripts/qa-report.py`, `references/report-format.md`, `QA_KEEP_RESULTS` in `qa.sh`,
  failure notes in the stack helper (`QA_NOTES`), the rnd-lead/fixer report lines, and the area profile's
  § Report (history dir; tickets: Jira there, so the bug's `ticket` link is the Jira issue; `source.url` = the
  Reeco repo host).
- 0.2.0 evidence and agentless runs: `QA_EVIDENCE` + `run.json`/`tests.tsv` in `qa.sh`, the stack helper's
  `evidence(...)` (the Reeco stack needs its own), `scripts/qa-runs.sh`, `qa-runner` as diagnostician, the
  `live`/`agent`/`manual` layers and "scripts decide, agents inspect" in plan-format and SKILL.md.
- 0.2.0 readable report: plain `tests` lines and topics in `round.json`, tests grouped by topic, the test-plan
  section with ID links, step tables, technical details collapsed.

## Self-test

`scripts/selftest.sh` builds a throwaway Swift package from the templates and checks the runner's summary,
coverage and exit codes, the kept results, failure notes and evidence (caps, scrubbing, run details without
values), `qa-runs.sh`, and the round report (several tests per ID, live/agent statuses, Setup/Expect steps,
summary-only runs, imports, rotation, plain headlines, ID links, escaping, no external assets, refused
over-judgement) (~2 min, temp dir only).

## Layout

```
.claude-plugin/plugin.json
agents/qa-*.md                      the 7 worker/coordinator agents
skills/padina-qa/SKILL.md           the QA lead's procedure
skills/padina-qa/references/        plan format, ledger template, report format, area profile (Padina)
skills/padina-qa/scripts/qa-report.py  round report generator (HTML per round + index)
skills/padina-qa/scripts/qa-runs.sh    agentless repeat runner (GREEN/RED, flakes)
skills/padina-qa/templates/         qa.sh runner, swift/ (STACK.md, QACase.swift, QACaseSelfTest.swift)
scripts/selftest.sh                 template self-test
```
