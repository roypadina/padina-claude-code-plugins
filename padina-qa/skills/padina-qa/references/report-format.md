# Round report (`scripts/qa-report.py`)

After every round the lead writes one small record, `<run dir>/round.json`, and runs the generator. It writes one
HTML page per round plus `index.html` across rounds, and keeps the round's evidence files next to them. Modelled on
a test summary report (ISTQB / IEEE 829 / ISO 29119-3 style: verdict, results, exit criteria, deviations, residual
risks) with Allure / ReportPortal-style drill-down (one row per test, steps, evidence, defect, history).

## What a round is

One pass of phases 4–6 on one QA branch: the first run on an app is round 1, every amendment run is the
previous round + 1 (ledger line `Round:`). **Before** = the first full run of the round (phase 4, all tests built,
no fix yet). **After** = the stabilise runs (phase 6).

## Who decides pass/fail

Scripts. `Scripts/qa.sh` decides each test, `scripts/qa-runs.sh` repeats it and decides GREEN/RED and the flakes.
Agents only inspect: a red run or a flake to diagnose (`qa-runner`), an `agent`-layer check to judge (its verdict
goes into `inspections`). `manual` checks are run by a person (their answers go into `inspections` too). The plan's
layer column says which: `unit`/`it`/`it-slow` automated by `qa.sh`, `live` automated outside it, `screen` on-screen (outside it, only with the owner's OK per run), `agent`, `manual`.

## Command

```
python3 <skill dir>/scripts/qa-report.py <run dir>/round.json --history <history dir> [--keep-evidence 5]
```

- `<history dir>`: area profile § Report. It keeps every round's frozen record (`round-NN.json`: the plan as it
  stood, topics, results, notes, run details, test locations), its evidence (`round-NN/evidence/`) and the pages.
  Every run re-renders all pages, so round 1 shows "fixed in round 2" without anyone editing it; the frozen
  records are never edited. Evidence files of rounds older than the newest N are deleted (records stay; the page
  says "rotated out").
- Exit 1: invalid record, a run pattern that matches nothing, a judgement above what the results allow, or
  private-looking text left after scrubbing. Nothing is written then. Fix `round.json` and run it again (the same
  round number overwrites).
- Python 3 stdlib only; no network. Pages carry their CSS inline and no external assets; evidence files are linked
  relative to the page (the page reads fine without them).

## Runs and evidence

- `runs` entries are globs of `QA_KEEP_RESULTS` files (`<run>.results` + `.notes` + `.evidence/`), or of `qa.sh`
  summary logs (`*.log`, runs from before `QA_KEEP_RESULTS`). A summary log gives per-test results only when no ID
  list is cut and the PASS count closes against the plan; otherwise the run counts by its totals only (a failing
  total with no IDs still fails the exit criteria).
- Several tests on one scenario ID: the scenario's result is the worst (FAIL > XPASS > XFAIL > PASS); each test
  is listed under the row.
- Evidence kept per test, PASS and FAIL alike: what the test attached (`given-…`/`when-…`/`then-…` files show
  under that step, others under the test), `test-<name>.json` (result, seconds); per run `run.json` (command,
  start, seconds, exit, commit, OS, workers, names of scrubbed variables, never values) and `tests.tsv` (ID →
  file:line). Bounds: 64 KB per text and 2 MB per image in the helper, `QA_EVIDENCE_MAX_KB` per run in `qa.sh`,
  256 KB per file and 50 MB per round in the report. Copied: the first run of each side whole, later runs only
  for IDs that did not pass. Text files are scrubbed on copy.

## `round.json` (paths relative to the run dir)

```json
{
 "app": "<App>", "round": 1, "date": "YYYY-MM-DD",
 "build": "qa/<topic> from <base sha> (<version>) to <last sha>",
 "scope": "<one line: what this round covered>",
 "plan": "<path of the plan at the end of the round>",
 "source": {"url": "https://github.com/<owner>/<repo>", "commit": "<sha; default: the after runs' commit>", "repo": "<optional: the git checkout, default the plan's worktree>"},
 "before": {"runs": ["runs/r1-before-*.results"], "judgement": "<level>", "why": "<one line>"},
 "after":  {"runs": ["runs/r1-after-*.results"], "judgement": "<level>", "why": "<one line>"},
 "recommendation": "keep-testing | back-to-dev | beta | ga",
 "backToDev": "architecture | code | workflows (only with back-to-dev)",
 "recommendationWhy": "<one line>",
 "topics": {"D": {"name": "<plain name, if the plan heading has none>", "about": "<one line>"}},
 "tests": {"D-04": {"name": "<plain-language scenario name>", "summary": "<what was checked and what happened>",
                    "purpose": "<why this test exists>",
                    "steps": [{"kind": "Given", "text": "…"}, {"kind": "When", "text": "…"},
                              {"kind": "Then", "expected": "…", "actual": "…"}]}},
 "inspections": {"P-01": {"result": "pass | fail", "by": "agent | owner", "note": "<what was judged>"}},
 "bugs": [{"id": "F-1", "title": "<plain words>", "scenarios": ["Q-02"], "severity": "P0",
           "category": "product | test | environment", "status": "open | fixed | wont-fix | deferred",
           "rootCause": "<one line>", "fix": "<one line>", "commits": ["<sha>"], "review": "<verdict>", "check": "<optional: independent reality check verdict, e.g. REAL; fix CORRECT>",
           "ticket": {"label": "#12", "url": "https://…"}}],
 "decisions": [{"id": "PD-1", "question": "…", "default": "…", "status": "open | decided", "scenarios": ["…"]}],
 "evidence": {"Q-02": [{"file": "evidence/q02.png", "caption": "…", "step": "Then"}]},
 "risks": ["<residual risk, owner, until when>"], "notCovered": ["<area and why>"], "manualChecks": ["<step>"],
 "capOverride": "<only when the lead judges above the computed cap: why>",
 "import": true
}
```

| Field | Producer |
|---|---|
| runs | `qa-runs.sh` (phases 4 and 6) |
| plan → scenarios, steps, topics, decision table | the plan: `#### <ID> \| P \| layer \| LABEL \| title` headers; steps = `- Given/When/Then/And/Setup/Expect/HARNESS…:` bullets; topics = `### <LETTERS> — <name>` headings; the PD table when `decisions` is absent |
| tests (plain lines) | the lead, required for every scenario that did not pass or has a bug; the rest fall back to the plan title without code marks and a fixed sentence. Write for a reader who never saw the code: no backticks, paths, labels or IDs |
| inspections | the agent that judged an `agent` check (phase 6), or the user's answer to a `manual` one |
| bugs: id, scenarios, status, commits, review, check | ledger § Bugs (`check` = its Check column: the independent check's verdicts, `check-a.md`/`check-b.md`); rootCause from `fix-plan.md` `Root cause (one line):`, fix from `fixes-report.md` `Fix (one line):` |
| bugs: ticket | only when the area files tickets (area profile § Report) |
| judgements, recommendation, risks, notCovered, manualChecks, topics.about | the lead, from the triage and phase 7 |
| evidence | optional files of the lead's own (a manual check's screenshot); embedded |
| import | only for a historical import (a run made before this report existed): allows `"not-recorded"` as a judgement or recommendation, and the page says it is an import |

## Levels and the computed cap

Judgement (before and after): `too-buggy` < `not-ready` < `beta` (ready for beta) < `real-users` (ready for real
users) < `stable`; `not-recorded` only with `import`. The generator computes the highest level the results allow
and refuses a higher one unless `capOverride` says why (shown in red under the verdict):

| Cap | When |
|---|---|
| not-ready | any failed, broken, flaky or result-less test (or a failing summary run), an agent/manual check judged fail, an open P0 bug |
| beta | an open P1 bug, a fix not re-tested green or not reviewed, an open P0 product decision |
| real-users | an open P2 bug, any open decision, anything deferred, live, manual or waiting for inspection, a not-covered list, fewer than 3 clean after-runs |
| stable | none of the above |

`too-buggy` is the lead's call. Recommendation `beta` needs an after judgement ≥ beta, `ga` ≥ real-users;
`back-to-dev` names what goes back (architecture, code, workflows).

## What the page shows

Five tabs (pure HTML/CSS: `:target` + `:has()`; Summary is the default; print shows all five). One small inline
script adds filters and sorting to Tests (status, priority, how it runs, topic, search; sort by topic, problems
first, priority, ID, name; "N of M", Clear) and filters to Test plan; state lives in the query string
(`?st=FAIL&p=P0#tab-tests`), the hash stays the tab; without script everything shows. Every ID link
(`#test-ID`, `#plan-ID`, `#bug-ID`) opens the right tab; anchors sit on rows, never inside a closed `<details>`.

- **Summary:** verdict cards (before, after, recommendation), the cap, count cards (passed, failed or flaky, known bugs,
  fixed this round, open bug reports, not run by the suite), exit criteria, bugs found/fixed (short list), product
  decisions, residual risks, not covered, manual checks.
- **Tests:** one section per plan area (letter and name, counts), problems first. Each test is one collapsible row:
  status badge, plain name, priority, how it runs, ID. Open it for one or two plain sentences, a step table (step,
  expected, actual, result; each step's evidence expands in its row), the bug (cause, fix, ticket), an inspection
  verdict, test-level evidence, and a collapsed **Technical details** part (plan title and label, layer, result per
  run, each test and its source file, failure messages, the plan's raw bullets, commits, review, independent check).
- **Bugs & fixes:** one table: bug (id + title), priority, root cause, fix commits, fixed in (round, or the open
  status), review verdict, independent check (`bugs[].check`, "—" when absent; informational, never a cap or criterion).
- **Test plan:** per topic a table (ID, name, how it runs, implemented by: test + file:line linked on GitHub at the
  round's commit); open a row for purpose, steps and expected result. Also the changes to the plan.
- **Evidence & runs:** the runs behind the results with links to their run details.

**Source links:** a test's file links to GitHub (`source.url`, full sha) only when the round's commit is on a remote
branch of the local repo (`source.repo`, else the plan's git worktree; one `git fetch` per run, checked again at
every re-render, so pushing the branch and re-rendering fixes the links). Otherwise the link opens the local file
(relative path) and says "local, not pushed yet"; no repo and no pushed answer = plain path, no link.

**Evidence and run details for a reader:** text evidence shows inline (first 4 KB, `<pre>`), JSON evidence as a
table, screenshots inline; each with a secondary raw-file link. A run's `run.json` shows as a table (command, tier,
start, duration, exit, commit, app build, OS, workers) with only the count of removed session variables.

Status words: ✅ Passed · ❌ Failed · 🛠️ Test broken (failure with `HARNESS:`) · ❗ Fixed, still marked as a known bug
(XPASS) · 🔀 Flaky · ❔ No result · 🐞 Known bug (XFAIL) · ⚖️ Waits on a decision · 👀 Waits for inspection · ⏭️ Skipped ·
🧪 Not run by the suite (live/manual) · 🗓️ Planned, not built · ➕ Added later (before side).

Step results come from the test result, never invented: setup and action steps show "done", check steps carry
the test's result; Actual is the lead's line, else the failure message, else "as expected (from the test result)".

## Privacy

The plan is already public-safe (plan-format). The generator scrubs home paths, token-like strings and emails
from the record and from every copied evidence text, and refuses to write a page that still has one. Screenshots
cannot be scrubbed: only of sandboxed test UI with fake data. Write no topic, URL of a private server, account
name or user data into `round.json`.
