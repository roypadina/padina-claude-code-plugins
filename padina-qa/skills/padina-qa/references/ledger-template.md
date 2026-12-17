# QA ledger — <app> (<YYYY-MM-DD>)

Run dir: <abs path>   Worktree: <abs path> (local branch `qa/<topic>` from <base sha>, <version>)   Base: <branch under test>
Prior QA: <plans, QA branches, earlier runs found, or none>
App repo: <abs path>   Lead session: <session name>   State: ACTIVE | WAITING (<on what>) | BLOCKED (<why>) | DONE
Round: <n> (round 1 = first run on this app; an amendment run = previous round + 1)   Report history: <history dir>
QA level: <skip | light | full> (sizer, opus | no-code skip; user override: <none | what>)   Estimate: <scenarios, batches, agent runs, ~sonnet tokens: rough>
Diff baseline: <ref>   History: <n lines | none>; moved the level by <escape in <area> | clean record in <area> | nothing>   History line: <not yet | appended (round)>
Budget: scenario cap <n>, batches <n>, fable cap 0 (off unless the user said yes for this run; spent <n>), independent check <sonnet | fable (user OK <when>) | not run (light)>   Lead model / ~tokens: <model / n>
Fix base: <sha of the last commit before the first fix (set when phase 5 starts; check B diffs from it)>

## Phases
- [ ] 0. Setup + baseline (<N> tests, <result>)
- [ ] 1. Forensics → forensics.md
- [ ] 2. Test plan → test-plan.md (<n> scenarios: <n> XFAIL-C, <n> XFAIL-S, <n> GUARD, PD-1..n)
- [ ] 3. Tests B1..Bn → batch-reports.md
- [ ] 4. First full run + triage → runs/
- [ ] 4a. Independent check A → check-a.md (blind findings, verdicts, missed)
- [ ] 5. Fix loop (F-n below)
- [ ] 5a. Independent check B → check-b.md (fixes complete? missed?)
- [ ] 6. Stabilise (<N>× fast + 1× full clean)
- [ ] 7. Report + user decisions

## Next step
<exact next action, the agent to dispatch and what to tell it>
dispatched: <agent name/id> <what> <HH:MM>

## Bugs
| Bug | Scenario IDs | Source | Status | Fix commit | Review | Check |
|-----|--------------|--------|--------|------------|--------|-------|
| F-1 | Q-02, Q-03 | forensics C1 / check A | open / planned / fixed / approved | <sha> | APPROVED / must-fix … | A: REAL; B: CORRECT |

## ID map (new IDs: only the lead allocates; agents propose `<AREA>-NEW<n>`)
| Proposed | By | Allocated |
|----------|----|-----------|

## Touched existing tests (non-scenario test files a fix group edited; phase 6 runs them once)
- <test file or class> (F-n)

## Fable spend (off by default: only with the user's yes for this run; no yes, a fable limit or an account move = sonnet)
| When | Agent | What | ~tokens |
|------|-------|------|---------|

## Log (one line per event, newest last)
- <HH:MM> <event>
