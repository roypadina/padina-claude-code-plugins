# Padina Claude Code plugins

[![Website](https://img.shields.io/badge/website-apps.roypadina-2F62E6)](https://apps.roypadina.synology.me/)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-support-F16061?logo=ko-fi&logoColor=white)](https://ko-fi.com/roypadina)

A [Claude Code](https://claude.com/claude-code) plugin marketplace. Small plugins for a terminal-heavy Claude Code workflow: cmux and Ghostex integration, session memory, recaps and close-out, steered compaction with full session backups, the release checklist for my Mac apps, Hebrew/English layout repair, Espanso control, recipe research with parallel subagents, a MaccyPlus clipboard bridge, native macOS UI/UX design rules, and an agent-run QA loop for apps.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
```

Then install whichever you want:

```
/plugin install cmux-control@padina
/plugin install agentctl-sessions@padina
/plugin install session-management@padina
/plugin install smart-compact@padina
/plugin install finalize-app-release@padina
/plugin install heeng-keyboard-translator@padina
/plugin install espanso-control@padina
/plugin install recipe-research@padina
/plugin install maccyplus-clipboard@padina
/plugin install mac-design@padina
/plugin install ghostex-control@padina
/plugin install agents-monitor@padina
/plugin install ntfybar@padina
```

📖 **[Full documentation is in the Wiki](https://github.com/roypadina/padina-claude-code-plugins/wiki)**

## At a glance

| Plugin | What it does | Needs | Works with |
|---|---|---|---|
| [`cmux-control`](cmux-control) | Notifications, progress and a session inventory for Claude inside cmux | macOS, cmux CLI, `jq`, Python 3 | cmux |
| [`agentctl-sessions`](agentctl-sessions) | Name, label, flag, remind and close out sessions | `agentctl` 0.5.0+ | agentctl |
| [`session-management`](session-management) | `/session-recap`, `/session-pause`, `/resume-all`, `/finish-session` | nothing (`jq` for the pane close) | cmux, Agent Reminders (optional) |
| [`smart-compact`](smart-compact) | `/smart-compact`: a steered `/compact` with no questions and no paste, a full session backup before every compaction, and a bounded search after it | Python 3 (`pbcopy` optional) | any OS |
| [`finalize-app-release`](finalize-app-release) | Release checklist for Roy's own Mac apps, not a general tool | macOS, `gh`, Homebrew, the tap checked out | the roypadina tap |
| [`heeng-keyboard-translator`](heeng-keyboard-translator) | Repairs Hebrew/English wrong-layout typing, per word | Python 3 | any OS |
| [`espanso-control`](espanso-control) | Teaches Claude the Espanso CLI, plus `/espanso-doctor` | macOS, Espanso | Espanso |
| [`recipe-research`](recipe-research) | Restaurant-level recipes from three parallel subagents | nothing (Obsidian optional) | any OS |
| [`maccyplus-clipboard`](maccyplus-clipboard) | Leaves labelled values in MaccyPlus history | macOS or Windows, MaccyPlus 2.8.0+ | MaccyPlus |
| [`agents-session-hopper`](agents-session-hopper) | Claude steers AgentsSessionHopper: account, usage, switch, hold, resume after a move | macOS, AgentsSessionHopper 0.1.8+ | AgentsSessionHopper |
| [`agents-monitor`](agents-monitor) | Which account has room, limits, history, and changes to accounts, alerts and settings | macOS or Windows, Agents Monitor with its command line | Agents Monitor |
| [`obsidian-vault-manager`](obsidian-vault-manager) | Structure note, index, safe restructuring and reference updates for any Obsidian vault | Python 3 (git optional) | Obsidian |
| [`mac-design`](mac-design) | Design, build and review native macOS UI (SwiftUI + AppKit) to Apple quality, with a ranked-fix audit mode | nothing (`curl`, `jq`, `rg` for live checks and audits) | macOS 14–27 apps |
| [`ghostex-control`](ghostex-control) | Teaches Claude the Ghostex CLI: own session, new terminal and agent sessions, send, read, wait, close — safely | macOS, Ghostex, `jq` | Ghostex |
| [`maccabi-health`](maccabi-health) | Maccabi (Kupat Holim) records, lab results explained, appointments; every change waits for your OK | Node 20+, macOS or Linux | Maccabi Online |
| [`ntfybar`](ntfybar) | The `ntfybar` command for agents: status, settings, mute, pause, rules, and messages only where you allow it | NtfyBar with the command line | NtfyBar on macOS and Windows |
| [`padina-qa`](padina-qa) | QA loop for an app: forensics, scenario-ID plan, suites + runner, run → fix → review → re-test with cheap worker agents, HTML report per round | git, python3; the app's test toolchain (Swift/XCTest adapter bundled) | Swift apps (others with an adapter) |

Minimum Claude Code version: not pinned. The plugins use only commands, skills, hooks and agents, so any
release with plugin marketplaces works.

---

## Plugins

### [`cmux-control`](cmux-control) — Claude Code, wired into cmux

You run Claude inside [cmux](https://cmux.com), and cmux has a notification centre and a progress bar
that Claude never touches. So there is no way to know a twenty-minute agent run finished except to
keep looking at it.

This plugin closes that gap. `Stop` and `SubagentStop` hooks push a notification that says what
actually finished, subtitled with the repo and branch it finished in — the real branch, slashes and
all, the main repo's name from inside a worktree, the sha on a detached HEAD:

```
Subagent finished · Explore
myapp · feature/RD-12851
Found 3 call sites in src/api.ts
```

Plus `/cmux-sessions` — an inventory of every Claude pane across cmux with its resume command, and a
`check`/`restore` pair for the workspaces that don't come back after a restart — and a skill that
teaches Claude the cmux CLI properly, verified against 0.64.22, traps and all.

**Requires** macOS, the cmux app with its CLI on PATH, and `jq` for the hooks. Every hook is guarded:
outside cmux they exit silently.

→ [Plugin README](cmux-control/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/cmux-control)

### [`agentctl-sessions`](agentctl-sessions) — sessions that remember what they were

Claude Code names a session after your first prompt and records nothing else about it. Two hundred
sessions later you cannot find the one you want. This plugin fixes that: a real name, labels, notes,
flags, a done state, reminders and due dates — stored by the
[`agentctl`](https://github.com/roypadina/agentctl) CLI and shown in its session picker.

Claude does most of it unprompted — names the session once your task is clear, labels it with the
issue key from your git branch — and handles plain requests:

> "mark this done" · "remind me in 2h" · "this is for RD-12345" · "what do I need to get back to?"

Nine slash commands, a `SessionStart` hook that hands a resumed session its own metadata back, a
`UserPromptSubmit` hook that asks for a `/rename` until the session has a name other sessions can
address (agentctl 0.14.0+), and a skill that teaches Claude the whole toolset.

**Requires** the `agentctl` CLI, 0.5.0+ (`brew install --cask roypadina/tap/agentctl`). The plugin
offers to install it if it is missing.

→ [Plugin README](agentctl-sessions/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/agentctl-sessions)

### [`agents-monitor`](agents-monitor) — which account has room

[Agents Monitor](https://github.com/roypadina/AgentsMonitor) follows the limits of your Claude, OpenAI and
Gemini accounts. This skill lets Claude ask it, through the command `agents-monitor`: room left, reset times,
history and API spend, and change accounts, alerts and settings. Signing in and keys stay in the app.

> "which account has room?" · "how much did I use last week?" · "check every 3 minutes"

**Requires** a version of Agents Monitor with the command line (Settings › General › Command line).

→ [Plugin README](agents-monitor/README.md)

### [`agents-session-hopper`](agents-session-hopper) — your Claude accounts, one conversation

[AgentsSessionHopper](https://github.com/roypadina/AgentsSessionHopper) keeps your own Claude accounts
side by side and continues the same conversation on another one near a usage limit. This skill tells
Claude how: which account the session is on, usage left, `switch` / `hold`, ending its turn so a move
lands cleanly, and picking the work back up when a moved session resumes.

> "which account am I on?" · "switch to work" · "stay on this account"

**Requires** AgentsSessionHopper 0.1.8+ (`brew install --cask roypadina/tap/agents-session-hopper`).
Install the plugin in every profile; the app's setup can do it for you.

→ [Plugin README](agents-session-hopper/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/agents-session-hopper)

### [`session-management`](session-management) — recap mid-session, close out at the end

A long session starts things everywhere — background agents, other panes, PRs, tickets, temp files.
These commands keep track of it:

- `/session-recap` — come back cold to a long (overnight) session: the story so far (finished topics
  one line each, the current topic as a checklist), what is running and *how* (background agent, other
  pane or workspace, another session, a cron), next steps, side findings and later-todos, and every
  question waiting on you, rewritten with enough context to answer on the spot.
- `/session-pause` — before a reboot or sleep: brings every background agent, shell, Monitor, cron
  and Workflow to a safe stop without losing work, records how to restart each, and says when it
  is safe. `/resume-all` restarts them afterwards.
- `/finish-session` — before closing: a clear verdict (close now, close after …, keep open because …),
  what goes on after the close (reminders, sessions that watch something), and every open, un-done,
  un-cleaned or owed item with a proposed action, plus routines from the session worth turning into a reusable skill or command; brings
  every ticket it worked on up to date (summary comment, right state) and gives every leftover step
  one home (agent reminder, calendar event, todo task or ticket); acts only on what you pick. Then say `close`: it marks the session done (`claudwork done`, when present) and
  closes the cmux pane — only its own, never someone else's. `/finish-session autorun` does all of
  it while you are away: asks nothing, removes only its own provably merged branches and worktrees,
  notes its decisions (and can notify you), then closes itself.

**Requires** nothing. `jq`, `agent-reminders` and cmux are used when present.

→ [Plugin README](session-management/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/session-management)

### [`smart-compact`](smart-compact) — compaction that keeps the reasons, and loses nothing for good

A custom `/compact` instruction replaces the summarizer's prompt, so whatever it doesn't restate
is gone. `/smart-compact` reads the session — no questions — and saves a tuned instruction plus a
handoff file (goal, decisions with reasons, do-not-redo, next step); when its turn ends the session
compacts by itself (or you type a bare `/compact`) and its PreCompact hook adds the instruction. Its hooks back up the whole session right before every
compaction (manual or auto), re-inject the handoff after it, and give the model a bounded `search`
over the full session to use instead of guessing. Optional `auto-continue`: the agent resumes its
next step right after the compaction.

**Requires** Python 3.

→ [Plugin README](smart-compact/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/smart-compact)

### [`finalize-app-release`](finalize-app-release) — no forgotten release step

Shipping one of my Mac apps is twenty small steps across four repos — version, CHANGELOG, README,
wiki, Ko-fi links, GitHub release and zip, Homebrew cask, the tap's README, pushing it all, upgrading
the copy you actually run. One skill runs the whole checklist at the end of a session (or when Claude
sees the work wrapping up). A script checks the mechanical part in about ten seconds — including that
the tap and wiki really reached the server, since a failed tap push still upgrades your own Mac — and
stamps a clean result, so the next run skips the review when nothing changed. It also catches screenshots
that vanish in GitHub dark mode, keeps each app's demo GIF and site video current, has Opus review the in-app tip popup (changes only with
your OK), ships an in-app Guide + What's New kit and checks its version stamps, updates Sparkle apps through their own updater, and puts one review
agent over the whole pass before anything public is pushed. A small patch release skips the heavy reviews and
renders, and every release is logged in the app's QA history for `padina-qa`. New or changed settings must reach the
anonymous usage report (booleans and ranges only) and the relay's allow-list. Run on this marketplace,
it does the same for a plugin change: version bump, CHANGELOG line, READMEs, wiki page and the
installed copy on every Claude profile.

**Requires** macOS, `gh`, Homebrew and the tap checked out locally. Written for my own repos; fork it
to point it at yours.

→ [Plugin README](finalize-app-release/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/finalize-app-release)

### [`heeng-keyboard-translator`](heeng-keyboard-translator) — fix wrong-layout typing

You meant to type Hebrew, the layout was still English, and you got `akuo` instead of `שלום`. This
plugin spots it and offers the repair — **per word**, so the common case where only part of a
sentence is garbled works too:

| You typed | It reconstructs |
|---|---|
| `akuo` | `שלום` |
| `שלום, akuo חבר` | `שלום, שלום חבר` |
| `hello world` | unchanged — it stays quiet |

No dependencies beyond Python 3. It always asks before substituting, and never fires inside code
blocks, paths, URLs or identifiers.

→ [Plugin README](heeng-keyboard-translator/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/heeng-keyboard-translator)

### [`espanso-control`](espanso-control) — the Espanso CLI, for Claude

[Espanso](https://espanso.org) is a text expander configured entirely through YAML, driven by a CLI
whose subcommands have shifted across 2.x releases. A binary being installed says nothing about
whether the daemon is running, registered to survive a reboot, or has the macOS Accessibility
permission it silently requires — expansions just don't fire, with no error anywhere.

This plugin teaches Claude the CLI properly (verified against 2.4.0) and adds `/espanso-doctor` — six
checks that each degrade independently: PATH, installed version vs. latest stable, daemon actually
running, service registration, config path, and Accessibility permission (reported as
**unverifiable**, not guessed — querying `TCC.db` from an unprivileged shell returns zero rows
whether or not the grant is real, so a script that claimed otherwise would be wrong exactly when it
mattered). It only reports and advises — never restarts, registers, or edits anything.

**Requires** macOS and [Espanso](https://espanso.org) (`brew install --cask espanso`) with
Accessibility permission granted by hand.

→ [Plugin README](espanso-control/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/espanso-control)

### [`recipe-research`](recipe-research) — a restaurant-level recipe, not one blogger's opinion

"Find me a recipe" gets you one source. This plugin fans three subagents out in parallel — classic
recipes (sourced, exact quantities), food science (why the good version works), pro-chef technique
(named chefs, restaurant practice, UNVERIFIED claims flagged rather than asserted) — then makes the
actual editorial call on where they disagree, instead of averaging opinions.

The output is a linked note tree under `<cuisine>/<dish>/`: a synthesized recipe, three summaries,
three raw research files. **Obsidian is optional** — off by default (plain relative Markdown links,
readable anywhere), or turn on `vaultMode` for `[[wiki-links]]` and frontmatter tags. Output folder
and language are configurable too (`/plugin configure recipe-research`).

→ [Plugin README](recipe-research/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/recipe-research)

### [`maccyplus-clipboard`](maccyplus-clipboard) — values left in your clipboard history, labelled by session

Several sessions each "copy a query to your clipboard", and by the time you get to it you can't
tell which value came from where. Each `pbcopy` also overwrites what you were copying. With this
plugin Claude adds the value to [MaccyPlus](https://github.com/roypadina/maccyplus) history instead.
The value carries a label (the session name) and a note (`DataGrip → prod`, `run in pane: ~/repo`),
and your live clipboard is not touched. Claude can also read, pin, move, copy, relabel and delete
history items.

**Requires** MaccyPlus 2.8.0+ (`brew install --cask roypadina/tap/maccyplus`) or [MaccyPlus for Windows](https://github.com/roypadina/MaccyPlus-Windows), running.

→ [Plugin README](maccyplus-clipboard/README.md) · [Wiki page](https://github.com/roypadina/padina-claude-code-plugins/wiki/maccyplus-clipboard)

### [`obsidian-vault-manager`](obsidian-vault-manager) — keep a vault's structure under control

Vaults drift: folders sorted two ways at once, typos in folder names, notes nobody can place, and
scripts or skills that write to a fixed path and break silently when a folder moves. This plugin
gives a vault a `_Vault/Vault Structure.md` note (taxonomy, folder map, rules for new content, a
**writers registry** of everything that reads or writes a fixed path, and a last-review marker), a
regenerable root `Index.md`, and a review workflow that proposes moves with their real cost, applies
them history-preserving, and rewrites every outside reference and in-vault link they break.

Four skills: `vault-review` (init + full review), `vault-add` (where new content goes),
`vault-writers` (register a writer), `vault-update-refs` (after any move, by an agent or a human).
Works on git and non-git vaults; one stdlib Python script does the mechanical parts.

→ [Plugin README](obsidian-vault-manager/README.md)

### [`mac-design`](mac-design) — Mac apps that feel like Apple built them

Claude knows SwiftUI, but left alone it writes iOS-flavoured Mac apps: 44 pt buttons, a gear in the
toolbar, glass on every card, a menu bar with half the commands missing. This skill gives it the Mac
rulebook — 243 checkable rules with IDs, severities, version gates and sources, from Liquid Glass and
toolbars to menu-bar apps, permission flows, accessibility and Icon Composer icons — plus topic
references with type-checked SwiftUI/AppKit code. Three modes: **Design** (a plan before any view
code), **Build** (rules and version gates while coding) and **Review** (an audit of your code or
screenshots that returns one ranked fix list). A bundled script prints Apple's current HIG page, so
rules can be checked against the source. Built on [BAMA](https://github.com/daveebbelaar/bama)'s design
skills (MIT).

→ [Plugin README](mac-design/README.md)

### [`ghostex-control`](ghostex-control) — the Ghostex CLI, for Claude

[Ghostex](https://ghostex.dev) runs every coding agent in its own persistent terminal session and
exposes it all through a large `ghostex` / `gx` CLI. Its own guides (`ghostex agents guide` and
friends) are printed on demand, never loaded automatically, so Claude meets the CLI's traps unaided: `ghostex terminal` creates a
session that is not started (and may add a sidebar project), `send-message` from an agent appends a
sender block a shell then tries to run, and titles and numeric aliases are not safe handles for
`kill`, and since Ghostex 12 an agent may no longer start a shell with a startup command. This skill
gives Claude the verified recipes (start agents with `agents create`, start a shell and type into it
after its prompt, message, read, wait on and close sessions), hard safety rules about other people's
sessions and the user's window, a full command reference with risk classes, keyboard-shortcut answers
from the live hotkey list, and routing to the guides Ghostex prints.

**Requires** macOS and Ghostex (`brew install --cask ghostex`).

→ [Plugin README](ghostex-control/README.md)

### [`maccabi-health`](maccabi-health) — your Maccabi records, in plain words

Claude reads Maccabi Online for you and your family: Form 17 commitments and their PDFs, referrals, visit summaries,
prescriptions, lab results (each value against the lab's range, explained in plain words), and free appointment slots.
It books, moves and cancels appointments, gets a visit-without-card approval, messages a doctor or requests a Form 17,
but only after you say OK to the exact request it shows you. One dependency-free Node CLI; passwords stay in your
Keychain; a refused sign-in is never retried. Unofficial, not affiliated with Maccabi.

→ [Plugin README](maccabi-health/README.md)

---

### [`ntfybar`](ntfybar) — your ntfy notifications, in plain words

"Mute the backup topic until six." "Why do I get no notifications?" [NtfyBar](https://github.com/roypadina/NtfyBar) has a command line,
and this skill teaches it to Claude Code and Codex: status, settings, mute and pause, new topics and servers, and rules that wait
switched off when they run or send something. An agent reads texts and sends only on the topics you open for it, and no command can open one.

**Requires** a NtfyBar with the command line, on the Mac or on Windows.

→ [Plugin README](ntfybar/README.md)

### [`padina-qa`](padina-qa) — a QA run that finds real bugs and stays honest about them

Point it at an app. Forensics on its real logs, crash reports and bug reports comes first; then a test plan with
scenario IDs, test suites with a strict plan-to-test coverage check and a runner, then a loop: run → plan a fix →
approve → fix → review → re-test with full regression. Open bugs stay in the suite as expected failures that turn
red the day they are fixed. Your session is the QA lead and keeps the ledger on disk, so a run survives restarts;
scripts decide pass/fail, one opus call sizes the QA (skip, light or full) from the diff and the app's QA history
(earlier rounds, releases and bugs that escaped to users) and sonnet workers do the rest. After every round it
writes an HTML report in plain words: the verdict before and after, a recommendation, tests grouped by topic with
their steps, evidence (kept for every test), bug, root cause and fix, the test plan itself, and an index across
rounds.

→ [Plugin README](padina-qa/README.md)

---

## Repository layout

```
.claude-plugin/marketplace.json   the marketplace manifest
cmux-control/                     plugin: commands/, hooks/, scripts/, skills/
agentctl-sessions/                plugin: commands/, hooks/, skills/
session-management/               plugin: commands/
smart-compact/                    plugin: commands/, hooks/, scripts/ (one stdlib Python script)
finalize-app-release/             plugin: skills/ (with a bundled state script)
heeng-keyboard-translator/        plugin: skills/ (with a bundled Python translator)
espanso-control/                  plugin: commands/, scripts/, skills/
recipe-research/                  plugin: commands/, skills/
maccyplus-clipboard/              plugin: skills/
agents-session-hopper/            plugin: skills/
agents-monitor/                   plugin: skills/
obsidian-vault-manager/           plugin: scripts/, skills/
mac-design/                       plugin: skills/ (with references and a HIG fetch script)
ghostex-control/                  plugin: skills/ (with a CLI reference)
maccabi-health/                   plugin: scripts/ (Node CLI + vendored sign-in module), skills/
ntfybar/                          plugin: skills/
padina-qa/                        plugin: agents/, scripts/ (template self-test), skills/ (with templates, report script)
```

Each plugin directory is self-contained and follows the standard Claude Code plugin layout —
`.claude-plugin/plugin.json` plus whichever of `commands/`, `hooks/`, `skills/` and `agents/` it
needs.

## Contributing

Issues and pull requests welcome. If you are adding a plugin, it needs its own directory, a
`.claude-plugin/plugin.json`, a README, and an entry in `.claude-plugin/marketplace.json`. CI checks
the manifests (valid JSON, required fields, every plugin listed).

## More Mac apps by Roy

Free, open-source Mac menu-bar apps and terminal tools, all on one site: **[apps.roypadina.synology.me](https://apps.roypadina.synology.me/)**.

- [agentctl](https://apps.roypadina.synology.me/apps/agentctl/) — Find and resume any Claude Code or Codex session from one terminal menu.
- [Agents Monitor](https://apps.roypadina.synology.me/apps/agents-monitor/) — See your Claude Code and Codex usage limits before you hit them.
- [claude-jam](https://apps.roypadina.synology.me/apps/claude-jam/) — Share one real Claude Code session with other humans.
- [MaccyPlus](https://apps.roypadina.synology.me/apps/maccyplus/) — Maccy, plus automation: rules, hotkeys, plugins and a CLI for AI agents.

## Support

Free and open source, built in my spare time. If a plugin saves you time, a coffee keeps the next one coming.

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/roypadina)

## License

MIT © Roy Padina
