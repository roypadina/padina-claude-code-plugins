# Test plan format (`docs/qa/test-plan.md` in the app repo)

The plan is a register, not prose. `Scripts/qa.sh` parses the scenario headers for coverage, so keep the
header line exact.

## Header block (top of the file)

```
> Runner: Scripts/qa.sh fast|full. Plan IDs ↔ tests are checked strictly (a test ID not in the plan, or a
> plan ID with no test and not DEFERRED, fails the run).
> Release gate: qa.sh full green, every P0 GUARD passes, every open P0 XFAIL named in the release notes.

# <App>: <area> QA test plan
- Baseline: <branch/sha, version>. Evidence: forensics classes <ids> of this QA run (run dir not committed), code read of <files>.
```

The plan is committed: no real topics, URLs, home or run-dir paths, or user data in it.

## Sections

0. **How to read** — the label table below, timing words if the app has timing (poll/tick/quiet window).
1. **Model** — actors, state files/stores (who writes, who reads, who clears), states and transitions, invariants.
   Only what the scenarios need. Every state path named here must be redirectable into the test sandbox; when
   one is not (hard-coded path, `UserDefaults.standard`), say so — it becomes a harness task in batch B1.
2. **Scenario catalogue** — one block per scenario, grouped by area letter (`Q`, `T`, `J` …; one to three
   capital letters per area). Start with "2.0 Already covered (do not duplicate)": existing tests mapped to
   what they guard. Each area starts with a heading `### <LETTERS> — <plain name>` and one plain line on what
   it covers (the round report shows both as the topic, and next to every ID).
3. **Harness** — what the tests need that does not exist yet (fakes, stubs, sandbox hooks), smallest first.
4. **Product decisions** — PD table (below).
5. **Batches** — B1..Bn: which IDs, which files, which harness pieces; each batch is one implementer run and
   one local commit. B1 is always the harness + 2–3 GUARD scenarios that prove it works.

## Scenario header (one greppable line)

```
#### <ID> | <P0|P1|P2> | <layer> | <status> | <title>
```

Followed by 3–8 bullets, one per line in exactly this form (the round report reads them as the test's steps):
`- Given: …`, `- When: …`, `- Then: …` (observable, with numbers and timing; `- And: …` and `- HARNESS …: …` allowed), `- Evidence: …`
(forensics line, issue link, or file:line that makes the status believable), `- Today: …` (what happens now, for
XFAIL; `- Was: …` after the fix), and the PD id for DECISION.

| Field | Values |
|---|---|
| ID | `<AREA>-<NN>[a-z]`, e.g. `Q-01`, `Q-01b`. The test is named `test_<AREA><NN>[a-z]_<camelCase>` (`test_Q01_…`). Never reuse an ID; retired ones stay with status `DEFERRED` and a note. |
| Priority | `P0` reproduces a confirmed incident class or guards a core promise. `P1` suspected bug with real impact, or an important guard. `P2` edge. |
| Layer | How the check is decided. Automated by `qa.sh`: `unit` = pure call into the core module, no process; `it` = the built app/CLI against fakes; `it-slow` = same, over 10 s, runs only in `qa.sh full` (`slowOnly()`). Automated outside `qa.sh`: `live` = opt-in, real dependencies, its own script. Not decided by a script: `agent` = a test (or script) collects the evidence, an agent judges it (a screenshot, a log's wording); `manual` = a person runs it, steps in the body. `live`, `agent` and `manual` need no `qa.sh` test (coverage lists them apart). |
| Status | `GUARD` correct today, must stay. `XFAIL-C` fails today, bug confirmed by forensics/field evidence. `XFAIL-S` expected to fail, suspected from code or docs; the first run confirms. `DECISION` asserts the recommended default of an open product decision (PD-n). `CONTRACT` records a fact about an outside dependency that a fake imitates (tests the fake's honesty). `DEFERRED` planned, no test yet (coverage allows it). |

## Rules

- **Scripts decide, agents inspect.** Make every check `unit`/`it`/`it-slow` when a script can decide it. Use
  `agent` only for a judgement a script cannot make, `manual` only for what needs a person or the real Mac
  (GUI, hardware, real accounts). An agent never turns a red script result green.
- Every scenario test attaches its key input and output as evidence (STACK.md § Evidence), named `given-…`,
  `when-…`, `then-…` so the report shows it under that step. Never secrets or real user data.

- A `DECISION` whose default differs from today wraps its assert in `knownBug("<ID>", "PD-n open")`; `qa.sh`
  counts it as XFAIL; the release gate lists open PDs separately from bugs.
- No confirmed class → no XFAIL-C; P0 = core-promise GUARDs + the most credible XFAIL-S; say so in the header.
- A title states the correct behaviour, not the bug (it must stay true after the flip to GUARD).
- A test encodes the **correct** behaviour, never today's behaviour. Where "correct" is a product choice, the
  scenario is `DECISION` and names its PD.
- Known bugs: the bug-encoding asserts go inside `knownBug("<ID>", "<ref>") { … }` (XFAIL while the bug lives,
  XPASS — run fails — the day it is fixed). Setup asserts stay outside; a harness failure message starts with
  `HARNESS:` so it is never mistaken for the bug.
- IDs of batches not yet built stay `DEFERRED` (real status in the scenario body: "Status when built: …"); the
  batch's implementer flips them to that status in its commit, so `qa.sh` is green after every batch.
- **First-run rule** (implementers and fixers): an `XFAIL-S` that passes becomes `GUARD` (remove the wrapper,
  edit the header, report). A `GUARD` that fails: do not touch the assert; report ID + assert + app file:line and stop that test. The lead decides in the same turn: test wrong → fix the test; app wrong → new ledger row F-n (source: first run), the implementer wraps the bug assert in `knownBug("<ID>", "F-n")` and sets the header to `XFAIL-S`. The batch is committed green. An `XFAIL-C` that passes: stop and report (the evidence or the test is wrong). Nobody edits an
  assertion to match a label.
- New bug found later (by a run, a review, or reported by the user): new ID, header + red test before any fix;
  user reports get `(reported by user)` in the title.
- Amend, don't re-plan: later rounds append scenarios and PDs; IDs never move.

## Product decisions table

```
| PD | Question | Options | Recommended default (tests assert this) | Scenarios |
|----|----------|---------|------------------------------------------|-----------|
| PD-1 | … | A / B | A, because … | Q-09, T-04 |
```

Tests assert the recommended default so an unattended run can proceed; the user reviews the table in the report.
