# QA ledger — <app> (<YYYY-MM-DD>)

Run dir: <abs path>   Worktree: <abs path> (local branch `qa/<topic>` from <base sha>, <version>)
App repo: <abs path>   Lead session: <session name>   State: ACTIVE | WAITING (<on what>) | BLOCKED (<why>) | DONE
Round: <n> (round 1 = first run on this app; an amendment run = previous round + 1)   Report history: <history dir>
Budget: scenario cap <n>, batches <n>, fable cap 2 (spent <n>)   Lead model / ~tokens: <opus / n>

## Phases
- [ ] 0. Setup + baseline (<N> tests, <result>)
- [ ] 1. Forensics → forensics.md
- [ ] 2. Test plan → test-plan.md (<n> scenarios: <n> XFAIL-C, <n> XFAIL-S, <n> GUARD, PD-1..n)
- [ ] 3. Tests B1..Bn → batch-reports.md
- [ ] 4. First full run + triage → runs/
- [ ] 5. Fix loop (F-n below)
- [ ] 6. Stabilise (<N>× fast + 1× full clean)
- [ ] 7. Report + user decisions

## Next step
<exact next action, the agent to dispatch and what to tell it>
dispatched: <agent name/id> <what> <HH:MM>

## Bugs
| Bug | Scenario IDs | Source | Status | Fix commit | Review |
|-----|--------------|--------|--------|------------|--------|
| F-1 | Q-02, Q-03 | forensics C1 | open / planned / fixed / approved | <sha> | APPROVED / must-fix … |

## Fable spend (cap: 2 runs = 1 plan + 1 approval batch; after the cap, a fable limit or an account move: opus)
| When | Agent | What | ~tokens |
|------|-------|------|---------|

## Log (one line per event, newest last)
- <HH:MM> <event>
