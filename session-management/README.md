# session-management

Four slash commands for the life of a Claude Code session: a mid-session recap, a pause before a
reboot or sleep, a resume check after a disruption, and an end-of-session close-out that also closes
the session when you say `close`.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install session-management@padina
```

## The problem

A long session starts things everywhere — background agents, other panes, PRs, tickets, temp
files, promises to reply to someone. Halfway through you lose track of what is still running and
what is waiting on you; at the end you close the window and something falls through the cracks.

## Commands

| Command | When | What it does |
|---|---|---|
| `/session-recap [focus]` | Mid-session | Built for coming back cold after a long (overnight) session: the story so far (finished topics one line each, the current topic as a checklist of parts), what is running and *how* (background agent, other pane, workspace, session, cron), next steps, side findings and later-todos, and every question waiting on you — rewritten with enough context to answer on the spot (`reply 1A 2B`). Read-only. |
| `/session-pause [sleep] [now \| 3m]` | Before a reboot, shutdown or sleep | Brings every background agent, shell, Monitor, cron, loop and Workflow the session started to a safe stop: unnamed subagents are told to stop after their current call and report where they are; named ones (which only read messages when their run ends) are stopped with `TaskStop` between calls, never inside a push/deploy/write. Records how to restart each in `~/.claude/session-pause/<session id>.md`, then says when it is safe. `sleep` keeps local background shells running; `now` skips the grace wait (default 5 min). |
| `/resume-all [what happened]` | After the Mac slept, the network changed (Wi-Fi ⇄ LAN, VPN drop), or the account switched | Starts from the `/session-pause` record when there is one, then checks everything the session had running — background agents, shells, Monitors, crons, dev servers, port-forwards, auth, MCP — and restarts only what the disruption stopped, exactly as it was (same command, prompt, schedule). No plan changes; never repeats a push/post/deploy blind. Lists what needs you (reconnect `/mcp`, re-login), then continues the main task. |
| `/finish-session [cleanup] [close] [force] [notes]` | Before closing | Recap, then every open, un-done, un-cleaned or owed item with a proposed action. Does what it is sure of without asking: deletes this session's own leftovers (temp files, merged local branches it created — never `~/ClaudWork`, never what you'd need to resume) and saves lessons learned to memory. Always lists what the session leaves on disk with sizes (work folder, downloads, builds; items ≥ 1 GB flagged) and offers to delete regenerable data — build outputs, packages, caches, re-fetchable downloads, pushed clones — while keeping notes, research data and scripts. Big items recorded while working (in `~/.claude/session-management/big-files/<session-id>.md`) are always included. Checks every ticket or task the session worked on (Jira, Linear, GitHub, Notion, todo apps — whatever tool is loaded) for a summary comment and the right state, and proposes the update; gives every leftover future step exactly one home — an Agent Reminders reminder, a calendar event, a todo task or a ticket, following your CLAUDE.md routing rules — created only when you pick it (tracker comments go out only after you approve the text). Proposes up to 3 routines from the session worth turning into a new skill or slash command (or a patch to an existing one) when they are likely to be reused elsewhere — built only if you pick them. Asks only about the rest — in Ghostex as one form (one question per item, plus "close after the picks?"), elsewhere as a numbered list — and never re-raises what you told it to ignore (`ignore 2` → `~/.claude/session-management/finish-ignore.md`). Then reply `close`: it re-checks the items, asks only about the `!` ones the close would kill or orphan (things still running, unsent drafts), marks the session done (`claudwork done`, when present) and closes the cmux pane or Ghostex session. `close` closes right after, but only if nothing else is open. `force` closes with no report or checks. (`cleanup` is still accepted; cleanup always runs now.) |

`close` works even after `/compact`: a `UserPromptSubmit` hook spots a reply that is only a close
(`close`, `close it`, `1,3 then close` — not `close the PR`) and hands Claude the close steps again.
For every other prompt it prints nothing (~7 ms). Both commands list the processes the session
started that are still running (`scripts/session-procs.sh`) — the close would kill them.

## Requirements

None for the recap and close-out. Optional:

- [`jq`](https://jqlang.org) — the pane close, the `close` hook and `/session-pause`'s agent check
  (`scripts/agent-state.sh`) need it.
- [`agent-reminders`](https://github.com/roypadina/AgentReminders) — the recap and the close check this session's reminders.
- [cmux](https://cmux.com) — the close closes the pane. Outside cmux and Ghostex it tells you to
  close the window yourself. It closes only its own pane: found by `$CMUX_SURFACE_ID` (needs `jq`) and
  confirmed by the pane's tty sitting on the session's own process chain, so an env var leaked
  from another pane can't aim it elsewhere. It closes the workspace only when that pane is its
  single surface; a pinned workspace is kept, with a fresh shell in place of the session. When
  unsure it closes nothing. Before closing it says what it will close
  (`scripts/close-own-pane.sh --dry-run`).
  `scripts/selfcheck.sh` (fake cmux) and `scripts/livecheck.sh` (real cmux, throwaway
  `zz-close-test-*` workspaces) prove it after any change.
- Ghostex — the close closes this Ghostex session (`ghostex kill`; Ghostex
  can bring it back from its closed sessions), unpinning it first: a closed pinned session stays in
  its sidebar folder as a dead row ([maddada/Ghostex#435](https://github.com/maddada/Ghostex/issues/435)). Found by `$GHOSTEX_SESSION_ID` and confirmed by
  that session's `zmx run` process sitting on the session's own process chain; the name must
  select exactly one listed session. `scripts/selfcheck.sh` (fake ghostex) covers it.
- `~/.claude/bin/claudwork` (your own script, any contents) — when it exists, `claudwork touch` runs at
  every turn end (`Stop` hook) and `claudwork done` runs on close, so a per-session work folder
  can keep its own last-update / status stamp. Absent → nothing runs.

Every command is read-only until you approve an action, and all the gates in your own `CLAUDE.md`
still apply.
