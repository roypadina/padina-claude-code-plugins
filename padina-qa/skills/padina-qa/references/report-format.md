# Round report (`scripts/qa-report.py`)

After every round the lead writes one small record, `<run dir>/round.json`, and runs the generator. It writes one
self-contained HTML page per round plus `index.html` across rounds. Modelled on a test summary report (ISTQB /
IEEE 829 / ISO 29119-3 style: verdict, results, exit criteria, deviations, residual risks) with Allure /
ReportPortal-style drill-down (one row per test, steps, evidence, defect, history).

## What a round is

One pass of phases 4–6 on one QA branch: the first run on an app is round 1, every amendment run is the
previous round + 1 (ledger line `Round:`). **Before** = the first full run of the round (phase 4, all tests built,
no fix yet). **After** = the stabilise runs (phase 6).

## Command

```
python3 <skill dir>/scripts/qa-report.py <run dir>/round.json --history <history dir>
```

- `<history dir>`: area profile § Report. It keeps every round's frozen record (`round-NN.json`: plan scenarios,
  results, notes, evidence embedded) and the pages. Every run re-renders all pages, so round 1 shows "fixed in
  round 2" without anyone editing it; the frozen records themselves are never edited.
- Exit 1: invalid record, a run pattern that matches nothing, a judgement above what the results allow, or
  private-looking text left after scrubbing. Fix `round.json` and run it again (same round number overwrites).
- Python 3 stdlib only; no network, no external assets in the pages.

## `round.json` (paths relative to the run dir)

```json
{
 "app": "<App>", "round": 1, "date": "YYYY-MM-DD",
 "build": "qa/<topic> from <base sha> (<version>) to <last sha>",
 "scope": "<one line: what this round covered>",
 "plan": "<path of the plan at the end of the round>",
 "before": {"runs": ["runs/01-*.results"], "judgement": "<level>", "why": "<one line>"},
 "after":  {"runs": ["runs/02-*.results"], "judgement": "<level>", "why": "<one line>"},
 "recommendation": "keep-testing | back-to-dev | beta | ga",
 "backToDev": "architecture | code | workflows (only with back-to-dev)",
 "recommendationWhy": "<one line>",
 "bugs": [{"id": "F-1", "title": "<plain words>", "scenarios": ["Q-02"], "severity": "P0",
           "category": "product | test | environment", "status": "open | fixed | wont-fix | deferred",
           "rootCause": "<one line>", "fix": "<one line>", "commits": ["<sha>"], "review": "<verdict>",
           "ticket": {"label": "#12", "url": "https://…"}}],
 "decisions": [{"id": "PD-1", "question": "…", "default": "…", "status": "open | decided", "scenarios": ["…"]}],
 "evidence": {"Q-02": [{"file": "evidence/q02.png", "caption": "…", "step": "Then"}]},
 "risks": ["<residual risk, owner, until when>"],
 "notCovered": ["<area and why>"],
 "manualChecks": ["<step the owner runs>"],
 "capOverride": "<only when the lead judges above the computed cap: why>"
}
```

| Field | Producer |
|---|---|
| runs | `qa-runner` keeps `<run>.results` + `.notes` (`QA_KEEP_RESULTS`); globs allowed |
| plan, scenarios, steps | the plan: `#### <ID> \| P \| layer \| LABEL \| title` headers, steps = `- Given/When/Then/And/HARNESS…:` bullets, other bullets (`Evidence`, `Today`, `Was`) shown as details |
| bugs: id, scenarios, status, commits, review | ledger § Bugs |
| bugs: rootCause | `fix-plan.md` `Root cause (one line):` (qa-rnd-lead) |
| bugs: fix | `fixes-report.md` `Fix (one line):` (qa-fixer) |
| bugs: ticket | only when the area files tickets (area profile § Report); omit otherwise |
| judgements, recommendation, risks, notCovered, manualChecks | the lead, from the triage and phase 7 |
| evidence | optional files the run produced (screenshots of a manual or GUI check, a mutation-proof log); images are embedded, text cut at 4 KB |

## Levels and the computed cap

Judgement (before and after): `too-buggy` < `not-ready` < `beta` (ready for beta) < `real-users` (ready for real
users) < `stable`. The generator computes the highest level the results allow and refuses a higher one:

| Cap | When |
|---|---|
| not-ready | any FAIL, broken test (HARNESS), XPASS, flaky or result-less scenario, or an open P0 bug |
| beta | an open P1 bug, a fix not re-tested green or not reviewed, an open P0 product decision |
| real-users | an open P2 bug, any open decision, anything deferred or not covered, fewer than 3 after-runs |
| stable | none of the above |

`too-buggy` is the lead's call (many P0s, crashes, a broken core path). Recommendation `beta` needs an after
judgement ≥ beta, `ga` ≥ real-users; `back-to-dev` names what goes back (architecture, code, workflows).

## Status words in the report

Pass · Known bug (open) = XFAIL of a bug · Open decision = XFAIL of a DECISION · Fail · Broken test = FAIL whose
message has `HARNESS:` · Fixed, label not flipped = XPASS · Flaky = different results across the runs · Skipped ·
Not built (deferred) · Not built yet (before side: the test was added during the round) · No result.

Step results are derived, not recorded: the helpers write one result per test plus its failure messages
(file:line). Then-steps carry the test result and the messages, HARNESS steps fail only on a `HARNESS:` message,
Given/When steps show "ran". Never fill in a per-step result the run did not produce.

## Privacy

The plan is already public-safe (plan-format). The generator also scrubs home paths, token-like strings and
emails from everything it embeds, and refuses to write a page that still has one. Write no topic, URL of a
private server, account name or user data into `round.json`.
