# Changelog

Changes to the `padina` Claude Code plugin marketplace, newest first. The marketplace has no
releases; sections are dated and name the plugin version each change shipped in (every plugin's
version is in its `.claude-plugin/plugin.json`). Format follows
[Keep a Changelog](https://keepachangelog.com).

## [Unreleased]

## 2027-01-01

### Added
- finalize-app-release 0.15.12: HistoryKit builds in an app that has its own type named State.
- finalize-app-release 0.15.11: HistoryKit decides the direction of a message text by most of its letters, so a Hebrew message that starts with a Latin name also reads from the right.
- finalize-app-release 0.15.10: the update feed of a Windows app carries the changes of the older versions too, so an app that missed some shows all of them.
- finalize-app-release 0.15.9: HistoryKit shows a Hebrew or Arabic message text from the right.
- finalize-app-release 0.15.8: HistoryKit no longer says "Back at …" for a snoozed notification when the app was closed meanwhile.
- finalize-app-release 0.15.7: HistoryKit's timeline is a file of its own, for an app that has its own list of notifications. Its page can show a part of the history and scrolls to an entry opened from elsewhere.
- finalize-app-release 0.15.6: HistoryKit has its own small window for apps without a main window, its counts follow the search, and its buttons stay true while the window is open.
- finalize-app-release 0.15.5: HistoryKit reads nine times faster, never waits long for another process, and names the day of a longer snooze. UpdateKit can tell an app what happened to its update pop-up (`UpdateNotice.observer`), for the history.
- finalize-app-release 0.15.4: Agent Reminders has a Windows version in the making, in the list of app pairs.
- finalize-app-release 0.15.3: HistoryKit, two files for a Mac app that shows notifications: a history with every step of each notification, its own buttons still working, and a setting for how many days it is kept. The release check warns when an app's copy differs.
- finalize-app-release 0.15.2: AgentPromptKit, one small file for apps with **Copy for Agent**, for Swift and C#. It keeps text from outside inside its quotes, takes secrets out and recognises sign-in codes. The release check warns when an app's copy differs.
- ntfybar 0.1.1, agents-monitor 0.1.1, agents-session-hopper 0.6.1: what to do when the user pastes a text from the app's **Copy for Agent** button.

### Changed
- agents-session-hopper 0.6.2: `status`, `profiles list` and `alerts status` leave out the login e-mails and the ntfy topic in the next AgentsSessionHopper; the skill adds `--show-private` only when the user asks for them.

## 2026-12-31

### Added
- finalize-app-release 0.15.0: two new kits for Mac apps. UpdateKit: a small pop-up about a new version, a setting for when it comes, and a found version that always shows in the menu and Settings, with the changes of every missed version. PopupKit: drag a pop-up from anywhere on its card. GuideKit 1.2.0 puts the news of all missed versions together. The release check warns when an app's last release is less than a week old.

### Fixed
- finalize-app-release 0.15.1: UpdateKit builds with Swift 6.3 in Swift 6 mode; that compiler crashed on it.

## 2026-12-30

### Added
- agents-monitor 0.1.0 (new): one skill for Agents Monitor's command line on a Mac and on Windows: which account has room, limits, history, accounts, alerts and settings.
- ntfybar 0.1.0: a new plugin that teaches Claude Code and Codex the `ntfybar` command of NtfyBar, on the Mac and on Windows. Reading and sending only on the topics you open for it.
- finalize-app-release 0.14.0: `win-release --prove` lets an installed Windows app update to the signed release on a CI PC before anything is public, and `--publish` does it before and after. `--prove-public` repeats the last part, `--take-back <version>` makes a release a draft again. The release notes say how to install and how to check the download.
- agents-session-hopper 0.6.0: the skill works on Windows too. In PowerShell the agent writes `sessionhopper …`; Bash commands stay as they were. One plugin for both systems.
- maccyplus-clipboard 0.2.0: works on Windows too, with MaccyPlus for Windows. The skill has the calls for Git Bash and PowerShell. The label also works in Codex sessions.

### Changed
- finalize-app-release 0.14.2: a cask that gets its first command-line link needs `brew reinstall` where the app already updated itself.
- finalize-app-release 0.14.1: `win-release` waits on when the connection to GitHub is lost for a moment.
- session-management 0.15.0: `finish-session` deletes the build output in the session's own work folder without asking, and its disk check covers test temp folders, scratch folders that may hold originals, and sizes that mislead.
- padina-qa 0.7.3: isolation rules for command-line programs. A bare command name on the Mac is the installed app; check scripts refuse by themselves without a made-up home.

## 2026-12-29

### Added
- finalize-app-release 0.13.7: GuideKit 1.1.6. The guide window looks its texts up in the app's string catalog, so an app can be translated. Apps without a catalog look the same.
- finalize-app-release 0.13.6: how to check quitting and updating a release build off screen with made-up data, and a reminder that pictures and FAQ answers repeat a corrected text.
- session-management 0.14.0: `/finish-session autorun` also removes finished worktrees that have submodules. Git refuses those without `--force`, so they stayed behind. `autorun-clean.py` uses force only there, and only when the session made the worktree and it and every submodule, nested ones too, have nothing changed, untracked or stashed and no commit that is missing on the origin. Anything it cannot prove stays, with the reason.
- finalize-app-release 0.13.4: `win-release` can do a dry run before the version has its CHANGELOG section: it takes the text under Unreleased and says so. `--publish` still refuses.
- finalize-app-release 0.13.3: a release closes the issues it handled. `release-state.sh` lists the open issues that the owner, the tools or the tests opened, with a note when one is older than the newest release; issues from other people are listed apart and stay the user's decision.
- finalize-app-release 0.13.2: for apps with a Windows version (`references/windows-apps.txt`), a step early in the Mac and the Windows release asks which Mac changes go into the Windows app: now, later or not for Windows. The answers are kept in `MAC-CHANGES.md` of the Windows repo. `release-state.sh` reports a GAP for changes without an answer and shows what is still to do.

### Fixed
- finalize-app-release 0.13.5: `win-release` refused a build whose version had the commit behind it (`1.2.0+<commit>`), as .NET writes it by default. It takes that when it is the released commit.
- finalize-app-release 0.13.4: `win-key-backup --by-hand` shows its steps one per line and says that the window must stay open until "Done". Enter alone no longer counts as "no" at its last question. The Windows update key is marked as saved, so release builds are possible.
- finalize-app-release 0.13.1: `win-key-backup` asks which Bitwarden account keeps the key and signs in to it in a data folder of its own, deleted at the end. It used the account `bw` was signed in to, which can be the wrong one. New `--by-hand` for an account that `bw` cannot sign in to: through the clipboard, marked as a secret and cleared at the end. An error shows what Bitwarden said and what to do next.

### Changed
- finalize-app-release 0.13.9: MaccyPlus is in the list of apps with a Windows version.
- finalize-app-release 0.13.8: `release-state.sh` reads the open changes between an app and its twin from the last Twin run, because the `twin` issue is now opened only after a day.
- finalize-app-release 0.13.1: `win-release` names `SetupName` when the setup's file name has a space.

## 2026-12-28

### Added
- finalize-app-release 0.13.0: releases for the Windows apps. `win-release` builds in CI, signs on the Mac with a key of its own, makes the signed feed and publishes only with `--publish`; `release-state.sh` has a Windows mode; `win-key-backup` saves the key in Bitwarden without showing it.

### Changed
- finalize-app-release 0.12.11: the release note on the apps site deploy matches the new build (retries, then fails when a changelog is missing).

- finalize-app-release 0.12.10: `release-state.sh` reports a GAP when an app and its twin for the other system drifted apart (red `Twin` run or open `twin` issue in either repo).
- finalize-app-release 0.12.9: PullPing notes (a second plugin version file; live test for sign-in changes).
- finalize-app-release 0.12.8: a deploy can pass without "What's new"; how to check.
- finalize-app-release 0.12.7: two per-app notes (MeetAlert build paths, Vault Git Watcher package pin).

## 2026-12-27

### Changed

- finalize-app-release 0.12.6: demo how-to gotchas for apps with their own engine, opaque panels, scrolled views and leftover preferences
- finalize-app-release 0.12.5: check releases for paths from the build Mac; a Sparkle update that never stages; `app-work` HANDOFF with a waiting peer

### Added
- padina-qa 0.7.2: Swift tests no longer leave empty `qa.<UUID>.plist` files in `~/Library/Preferences`; `QACase` gives one cleared suite per test target and removes its file (Swift only; the Reeco twin has no Swift stack)
- padina-qa 0.7.1: the Swift stack note says how to read and press SwiftUI controls in a window that is never shown (Swift only; the Reeco twin has no Swift stack)
- smart-compact 0.10.0: `/auto-compact set <idle> <turn-end> <mid-turn>` (e.g. `set 60 75 85`) gives one session its own auto-compact percents; they beat `/config` and env and survive a resume, a reload, an account switch and a compaction. `set default` goes back; `status` says when they are set; bad input changes nothing; auto mode is not turned on or off. Also in this version: `--force-at <percent>` on the `auto` dial (turn-end percent for one session).

### Removed
- finalize-app-release 0.12.0: the per-version tip review of the support card (opus reviewer, proposals, patch files, release waiting on an answer). The releasing session now only checks that the card says nothing the version made wrong.

### Added
- finalize-app-release 0.12.0: the Ko-fi / support card is never announced (CHANGELOG, release notes, appcast, What's New, site) and never causes a release on its own. `release-state.sh` GAPs on a mention in `[Unreleased]` or the newest CHANGELOG entry.

### Fixed
- finalize-app-release 0.12.4: GuideKit 1.1.5. Built with the macOS 27 SDK, the Guide window's picture backdrop turned almost white and its main button blue; it now draws in the app's shared look (`GuideApp.theme`, PadinaDesignSystem). `release-state.sh` compares apps with this kit.
- session-management 0.13.1: the listener that the PullPing plugin runs in every session is no longer reported by `/finish-session` as something the close would kill, never stopped by `autorun`, and left alone by `/session-pause`.

### Changed
- finalize-app-release 0.12.3: how to install an update without its What's New window opening; how to compare PullPing's pictures between two builds
- finalize-app-release 0.12.2: PullPing notes (live scenarios on a profile with a stored sign-in, child windows that bring a closed panel back, a reviewer for a hotfix that adds state).
- finalize-app-release 0.12.1: PullPing notes (linear main and direct pushes, live scenarios after the last fix, the built-in setup guide, fixed picture heights, the Claude Code plugin after an install).
- ghostex-control 0.4.0: checked against Ghostex 13.10.1 (was 13.0.0). Decision table: `needs-you` verbs and the `--answer` rule, `--computer` routing for more verbs (and never `computer-code` / `computers add` from a session), `ghostex broadcast` is a privacy mode not multi-send, `compact-command`, `pin-session --sidebar-order`, rename order for coordinator threads. Corrections: `secret request` retention is no expiry by default (the "24 hours" note is gone), results `cancelled`, `--session`, the card also shows in the coordinator's chat from a worker thread; `trustProjectFoldersAutomatically` default is now off and lives under Settings > Permissions; `close-after-done` / `delayed-send` settings moved to Settings > Extensions > Built-in; `ghostex terminal` is fixed per the 13.1.0 changelog (not re-run, recipe 5.1 stays). New section 7.1 lists verbs added since 13.0.0 (`docs`, `media`, `lead`, `wait --for`, `image peek`, coordinator `item` flags) with which are user-only; guides table adds `docs`, `media guide`, `lead guide`, `chief`.

## 2026-12-25

### Added
- session-management 0.13.0: `/finish-session autorun [notes]` closes a session out with nobody watching. It asks nothing and waits for no `close`: reviews the session, deletes what the session made and nothing needs any more, settles the open items whose answer is clear, gives the unclear ones to at most one subagent on a model you choose, records its decisions, notifies you once when one is worth knowing, and closes. It stays open only when closing would lose work, while a push / deploy / migration hangs, or for an irreversible decision that is yours. Merged worktrees, local branches and remote branches are removed one at a time by the new `scripts/autorun-clean.py`, which proves that this session made it (or handled its PR), that it is merged (squash merges through the merged PR), clean and fully pushed, and keeps everything else; never `--force`. Optional settings `notify_command` and `decision_model` in `~/.claude/session-management/autorun.json`. `force` is unchanged: closes at once, cleans nothing.

### Changed
- finalize-app-release 0.11.3: notes for two apps: where SmartHiddenBar's Guide pages break the line, and how to test the AgentsSessionHopper hook without touching its live state.

## 2026-12-22

### Fixed
- finalize-app-release 0.11.2: the release-notes command works when the skill is started with an app name (the skill loader replaced part of the command, which gave empty notes).

## 2026-12-18

### Added
- finalize-app-release 0.11.0: usage-data settings step (B6a). For apps that send the anonymous daily usage report, every setting added or changed in a version must be in the settings snapshot (booleans, choices, count ranges; never free text, names, paths, URLs or ids), on the relay allow-list (`bin/add-app`) and in the README Privacy text. `release-state.sh` GAPs on a snapshot key the relay would reject (the relay drops the whole report), prints keys new since the last tag, and WARNs when settings UI (`Toggle`, `Picker`, `Stepper`, `Slider`, `@AppStorage`) was added but the snapshot did not change. Apps without usage code get an INFO. Kept on small releases and in the small-release self-check.

## 2026-12-17

### Changed
- finalize-app-release 0.10.0: release ceremony scales with the release. Before the bump it reads the diff since the last tag and the app's QA history; commits no QA round covered go through `padina-qa` first. A small patch release (only `### Fixed` lines, ≤150 source lines in ≤5 files, no data, permission, security, money or concurrency code, no README, media, popup or Guide change) skips the Opus tip review, the fable release review (a lead self-check instead), the demo re-render, broad docs review and site prose; CHANGELOG, build number, Guide fixes page, signing, notes with SHA-256, tap, Sparkle feed, site version and local install always run. New step G17a appends a `release` line and one `escape` line per shipped bug the version fixes to the app's QA history.
- padina-qa 0.7.0: per-app QA history. `history.jsonl` in the report history dir holds one line per QA decision (`round`, `skip` included), release and escaped bug. The sizer reads it: an area with a recent escape gets one level more, an area with 3 clean rounds one level less (never below `full` for data, permission, security, money or concurrency changes, never below `light` on an explicit ask); commits a round already covered are not QA'd again. The sizer now writes a risk line per change; a diff with no code skips without the sizer. Levels map to L0/L1/L2 = skip/light/full. Reeco twin: follow-up (README drift row).
- padina-qa README (no version bump): the 0.7.0 QA-history row now records that the Reeco twin `reeco-qa-runner` 0.4.0 ported it, with its intended drift.
- finalize-app-release 0.9.20: a second same-day release of a cask adds its own tap CHANGELOG line instead of replacing the earlier one.
- padina-qa 0.6.0: cheaper QA. A new `qa-sizer` agent (opus, the only opus agent) reads the diff first and picks the QA level with a short effort estimate in the ledger: `skip` (docs, config, one-liners: nothing runs), `light` (sonnet: targeted scenarios, one run, no forensics, no independent check, no fix-approval agents) or `full` (every phase as before); the user can override it. Forensics, architect, R&D lead, reviewer and checker now run on sonnet. Fable only when the user says yes for that run (default off): the standing fable grant is removed. Same change in the Reeco twin (`reeco-qa-runner` 0.3.0).

## 2026-12-15

### Added
- session-management 0.12.0: `/finish-session` closes out tickets and leftovers. Step 2 finds every ticket or task the session worked on (Jira-style keys, Linear, GitHub issues/PRs, Notion or todo-app tasks — from the conversation, session name, and this session's branches, commits and PR titles) and checks it with whatever tracker tool is loaded: is there a comment recording what was done and what is left, and is the state right (Done / In review / In progress)? It also gives every leftover future step exactly one home — an Agent Reminders reminder (resuming this session), a calendar event, a todo task or a ticket — chosen from the tools that exist at run time, following the user's CLAUDE.md routing rules. Both become open items (`<key>: comment + move to <state> → update`, `later: <what> (<when>) → <home>`); nothing is written before the user picks it, a comment is posted only after its text is approved (the Ghostex form shows the exact text), and the close re-checks that each update and reminder landed. A leftover with no home yet is a `!` item.

### Changed
- finalize-app-release 0.9.19: MaccyPlus per-app row: local install goes through brew, because Sparkle auto-checks are off for it on the maintainer's Mac
- finalize-app-release 0.9.18: `release-state.sh` runs the app checks on an app repo that also ships its own plugin marketplace (agents-messager), finds a `let <name>Version = "…"` Swift constant, and counts only the app process itself (not the app binary run as a CLI inside agent sessions); Agents Messager per-app row
- finalize-app-release 0.9.17: every What's New now lists the release's bug fixes. The `guide-page` skill always writes the user-facing `### Fixed` lines on one rolling `fixes` news page ("Fixes in this update"), also for a patch release with only fixes; `release-state.sh` GAPs when a version has Fixed lines and that page is not stamped with it (`fixesReviewedFor` when every fix is internal); kit README, B4c and the C2 review gate say the same

## 2026-12-14

### Changed
- finalize-app-release 0.9.16: KeyCut per-app row (signing identity, version source); `pending-release reset` takes the app name; deleting a pending branch whose commits reached main only as a squash
- finalize-app-release 0.9.15: dead `app-work` peer after a takeover; ASH integration tests run locally with `swift test --parallel`

### Changed
- finalize-app-release 0.9.14: gotchas from the AgentsSessionHopper 1.31.0 release — pre-check a release worktree outside the apps folder with `APPS_ROOT` / `SITE_WORK`; the review gate keeps notes and a verdict draft on disk so a fresh reviewer can continue after a session restart; tip-card proposals go to the gate as a ready patch, and a lost needs-you answer is asked from the coordinator; compare every mirrored wiki page; background jobs and account moves; more AgentsSessionHopper notes (CI timing flakes, pane heights, `pooled {}` in every long loop).
- agents-session-hopper 0.5.1: the skill answers "sessionhopper uses a lot of memory" / a "High memory use" alert (`sessionhopper doctor` lists the sessions to restart) and "why is this account never picked" (weekly hold in `sessionhopper status`), for AgentsSessionHopper 1.31+.

### Added
- padina-qa 0.5.0: agents run the QA loop themselves. The skill description and the `SessionStart` hook now tell an agent to run `/padina-qa:padina-qa` after it finishes a code change (feature, bug fix) in one of the user's apps and before it opens a PR, sends it to QA or releases, or when asked to QA, test or bug-hunt an app (before, the hook only offered the command and forbade starting it). Every gate stays: read-only forensics, no prod writes, approvals, on-screen OKs; a step that needs the user is asked through the normal question path. README notes the change under "Twin and differences"; the twin gets the same change in its own session.
- finalize-app-release 0.9.13: pending builds — § F resets the local `pending-release` branch after an official release (`pending-release reset`, refuses while it holds unpushed work) and reinstalls one when main moved on; Step 2 requires an integer build above the last release (a pending build is `<last build>.<N>`).
- padina-qa 0.4.0 (ported from the twin plugin's 0.1.0–0.1.2): rounds target a finished change — phase 0 writes `ref/change.md` (Intent from the conversation, or from the GitHub issue/PR plus a free `<focus>` argument in a fresh session; one line per changed behaviour from the diff against the base), every changed behaviour gets a P0 scenario, the existing plan re-runs as regression, the worktree is cut from the branch under test; setup builds on earlier QA work (plans on the branch and base, QA branches remote and local, existing scenario tests, earlier runs) instead of starting over; a `SessionStart` hook offers `/padina-qa:padina-qa` when a change is finished. Fixes from the twin: `qa-report.py` skips evidence dirs that are not scenario IDs and scrubs home paths anchored (`Models/Users/` stays), writers save the full section skeleton first so a restart resumes, the blind checker gets only raw external excerpts and never reads the worktree, edited existing tests are re-run and listed in the ledger, fixes under an open product decision wait or carry `(PD-n pending)`, the reviewer checks whether a change widens what reaches logs, `QA_RUNS_FRESH=1`, `FAIL_RE` in the `qa.sh` CONFIG, optional `CALLER_TEST_DIR` (a caller's SwiftPM package, only its scenario tests). The README has a "Twin and differences" section. Review fixes: the prior-QA search runs before the worktree is cut (a QA branch without the change is brought in, not stacked on), change.md diffs against `origin/<repo base>`, the worktree uses the local branch when it is ahead of its remote, the home-path scrub also covers `/System/Volumes/Data` and `/Volumes/<name>` prefixes, `FAIL_RE` has a default for older CONFIG blocks, caller-package greps skip `.build`, the fixer format carries `(PD-n pending)`, touched tests in excluded app-hosted targets are not run.
- mac-design: rule MBX-23 — a menu-bar popover or panel closes itself on any outside click, when Settings or another window opens and on app switch, and its expanded state collapses (how per surface in `menu-bar-apps.md`).

## 2026-12-13

### Added
- padina-qa 0.3.1: filters and sorting on the report's Tests tab (status, priority, how it runs, topic, search; sort by topic, problems first, priority, ID, name; "N of M tests", Clear) and filters on the Test plan tab; small inline script, state kept in the URL, everything visible without script.
- padina-qa 0.3.0 (feedback from the SmartHiddenBar round): an independent reality check twice per round (`qa-checker`, opus by default, fable only where the area profile allows it) that works blind first — app source without the QA plan and tests plus raw field data — then checks the run's claims: pass A after triage (bugs real and reachable, product-decision defaults backed by field data, missed bugs), pass B after the fix loop (each fix correct and complete for every field variant). `qa.sh` compiles the whole app in `full` (`build_app`, compile-only) and fails a duplicate plan ID; `scripts/version-check.sh` stops a run on a stale cached skill; STACK.md has a recipe for apps not built by SwiftPM. The round report has tabs (Summary, Tests, Bugs & fixes, Test plan, Evidence & runs) and shows the check's verdict per bug.

### Changed
- finalize-app-release 0.9.12: per-app notes — Agents Monitor/NtfyBar demo `render.sh` must list new pop-up source files; ASH local test skip + C09 flake note.
- padina-qa 0.3.0: plan-format requires every DECISION and case-naming GUARD to discriminate (`- Discriminates:`, proved once by mutation) and a decision default that changes today's behaviour to cite field data; reviewers and the R&D lead check every field variant of an incident; only the lead allocates new scenario IDs; agents override the app repo's CLAUDE.md (no push, no install builds) and create their output file before the first long read; fixes carry the area's CHANGELOG/guide extras. On-screen checks (anything that opens windows or menus or takes focus) are their own plan layer `screen`: headless first, never in `qa.sh` or stabilise runs, and each run needs the owner's explicit OK (Padina: Roy's rule).

### Fixed
- finalize-app-release 0.9.11: apps with the feedback kit must be built with `FEEDBACK_ENDPOINT` and the zipped app's `FeedbackEndpoint` checked before tagging (AgentsSessionHopper 1.30.0 shipped without in-app reports).
- padina-qa 0.3.1: the round report links a test's source on GitHub only when its commit is on a remote branch (checked live, full sha); a local-only commit links the local file, marked "local, not pushed yet" — no dead "Ref is invalid" links; re-rendering after the push switches to GitHub. Run details show as a readable table (command, tier, start, duration, exit, commit, app build, OS, workers) with only a count of removed session variables; evidence text files show inline (capped), JSON as tables, raw files as a secondary link.
- finalize-app-release 0.9.10: `release-state.sh` no longer reports a GAP for the app-work registry after a finished release (`app-work done` clears the entry; a release tag on HEAD now reads as INFO).

## 2026-12-12

### Added
- padina-qa 0.2.0: an HTML report after every QA round (`scripts/qa-report.py`, `references/report-format.md`) — verdict before and after the round with a recommendation (keep testing, back to dev, beta, GA) checked against the results, exit criteria, tests grouped by topic in plain words (status badge, name, step table with expected/actual, evidence, bug, root cause, fix, ticket, later-round status; technical details collapsed), the round's test plan with every ID linked to it and tests linked to their source, and an index across rounds. Evidence is kept for every test, PASS and FAIL (`QACase.evidence(...)`, run details without secrets, size caps, rotation). Tests run without an agent: `scripts/qa-runs.sh` repeats `qa.sh` and decides GREEN/RED and flakes; `qa-runner` now only diagnoses; the plan's layer marks `live`, `agent` and `manual` checks. Historical runs can be imported (`"import": true`, summary-only logs).

### Fixed
- padina-qa 0.1.1: the runner fails a `full` run that skips a test, says how to run a filter that matches only non-scenario tests (`QA_ALLOW_EMPTY=1`), and its self-test no longer leaves logs in the temp dir; the implementer updates the plan header and Totals before verifying; amendment runs have a setup checklist, a two-group fixer run is allowed, an interrupted runner resumes from its report, and the architect keeps process wording out of the shipped plan.

### Added
- padina-qa 0.1.0: QA loop for an app — the session is the QA lead (skill `/padina-qa:padina-qa <app>`), 7 agents (forensics, architect, implementer, runner, R&D lead, fixer, reviewer; haiku/sonnet workers, opus coordinators, fable only within the area grant); templates for the runner `Scripts/qa.sh` (env scrub, sandbox, PASS/XFAIL/XPASS/FAIL per scenario ID, strict coverage) and XCTest `QACase` with a strict `knownBug` wrapper; plan register format, run ledger, Padina area profile kept separate for the Reeco twin.

### Changed
- finalize-app-release 0.9.9: `release-state.sh` GAPs when another session is still working on or leading the same app, or when this session has not claimed it and run `app-work ready` (optional registry CLI `$APPS_ROOT/.claude/bin/app-work`; no line when it is absent).
- agents-session-hopper 0.5.0: idle guard commands (guard done/wait/on/off/status) for AgentsSessionHopper 1.30.0
- maccyplus-clipboard 0.1.1: the label comes from the Ghostex session title instead of agentctl.
- session-management 0.11.0: no more agentctl. The close marks the session done with `claudwork done` (was `agentctl done` + `claudwork touch`); the recap and the close check this session's Agent Reminders (`agent-reminders list --session self`) instead of agentctl annotations.

## 2026-12-11

### Changed
- finalize-app-release 0.9.8: demo kit GIF uses bayer dither (sierra left speckles); live-clock demos are checked by eye, not `cmp`
- finalize-app-release 0.9.7: MeetAlert release builds need `FEEDBACK_ENDPOINT` (in-app reports and usage data); check it in the built app before tagging.

### Added
- maccabi-health 0.1.0: read and manage Maccabi Online records (Form 17s, approvals, referrals, visit summaries, prescriptions, lab results, appointments) through a dependency-free Node CLI; password or SMS-relay sign-in with no retries; every change (book, move, cancel, visit without a card, doctor message, Form 17 request) is allow-listed and needs a one-time confirm code after the user's OK. Also vaccinations, lab trends, medicines bought and letters; new areas are learned as asked (`sitecode` reads the site's own code, the recipe lands in `references/learned.md` after the user confirms).

## 2026-12-10

### Changed
- ghostex-control 0.3.0: checked against Ghostex 13.0.0 — new recipe 5.8 for a command that needs the user's sudo password (`ghostex secret request` + `sudo -k -S`, or a `create-session --start` terminal the user types into, with a `needs-you` to-do); `ghostex terminal -- <cmd>` re-verified as never started; a newline in `send-text` is not Enter; prompt waits must not anchor on `\s*$`; unsetting the identity variables to send as the user is refused since 12.x; `close-after-done` / `delayed-send` are off-by-default Staff picks; session-group verbs work with the Power User Flag off; `agentSessionMode` is read-only for agents; routing rows for reminders, status reports, Live pages and the browser; what Ghostex's launch note tells every agent.
- finalize-app-release 0.9.6: release gotchas — reading the PR URL after `gh pr create`, `--delete-branch` inside a worktree, MaccyPlus app-hosted tests, KeyCut's pilot kit, What's New stays always on.
- finalize-app-release 0.9.5: MeetAlert per-app note — `RELEASE=1 ./build.sh` builds the zip and signed appcast, the second wiki clone, and the demo build's source list.
- finalize-app-release 0.9.4: GuideKit 1.1.4 — What's New after updates is always on; the Settings switch (`GuideSettingsToggle`) is gone and an old stored "off" is ignored.

### Fixed
- finalize-app-release 0.9.3: Step 1 on a release whose shared site clone sits on another session's branch — run it with `SITE_WORK=<own site worktree>` instead of switching that clone.

## 2026-12-09 (4)

### Fixed
- smart-compact 0.9.1 (= reeco-dev-workflow 0.24.1): `copy --compact-after` re-arms a stale prep
  marker instead of reporting `armed`; closing-line rules for `by-plugin` and `self` fixed.

## 2026-12-09 (3)

### Changed
- smart-compact 0.9.0 (= reeco-dev-workflow 0.24.0): a hand run of `/smart-compact` compacts by
  itself when its turn ends — `copy --compact-after` arms a `manual` prep marker and the
  auto-compact module's turn-end path compacts with the saved prompt, auto mode on or off (this
  session only, module loaded; an unused marker expires after 15 minutes; starts the 30-minute
  auto-mode cooldown). `/auto-compact cancel` stops it; the new `hold` dial skips it. No clipboard
  any more: `copy` only saves the prompt and prints `saved:` + `compact-after:`; when not armed the
  closing line is `Run: /compact`.

## 2026-12-09 (2)

### Fixed
- smart-compact 0.8.1: a failed auto compaction is no longer silent — when the compaction fails while idle (e.g. the account at its usage limit) the module toasts `Auto-compact failed: <reason> — retry: /auto-compact now` and starts the cooldown; a hook veto toasts too.

## 2026-12-09

### Fixed
- smart-compact 0.8.0: auto mode's turn-end path runs on managed (Team/Enterprise) machines — the module listened on `classic.Stop`, which Claude Code's `cc-plugin-sec-default` skips there, so idle and turn-end compactions never fired (0.6.0–0.7.0). It now uses `turn.complete`.

### Added
- smart-compact 0.8.0: auto mode in `/config` (`autoMode` env|on|off + threshold rows) and `/auto-compact on|off|env|status|now|cancel`.

## 2026-12-09

### Fixed
- finalize-app-release 0.9.2: Sparkle local install — when the first check stages nothing, run the check cycle once more before falling back to brew; poll the Caches path with `find`, not a zsh glob.
- finalize-app-release 0.9.1: GuideKit 1.1.3 keeps the support card's quiet day after the guide opened by itself across a relaunch (`guide.autoOpenedAt`); new gotchas — no Actions run on a PR (run CI locally, then admin-merge), `gh release create` HTTP 408 (rerun once), demo scenes copy menus (update + re-render when a menu changes), a kit inside a library module needs a public bridge.

## 2026-12-07 (3)

### Added
- smart-compact 0.7.0: 80 % mid-turn pause (`SMART_COMPACT_AUTO_HARD_AT`) — the module puts a message into the running turn (finish the atomic step, prepare, end the turn), then compacts and the agent resumes; status line (idle countdown, pausing / preparing / compacting) and toasts (start, tokens saved).

## 2026-12-07 (2)

### Added
- smart-compact 0.6.0: auto mode runs as a Claude Code hooks module (`hooks/register.ts`), in any terminal — Ghostex not needed. Idle window `SMART_COMPACT_AUTO_AT` → `SMART_COMPACT_AUTO_FORCE_AT` (compact only when idle: no prompt, empty input box, no background work, up to 4 min); forced at FORCE_AT (70) at the next turn end, with auto-continue. Global default `SMART_COMPACT_AUTO`; `auto off` beats it. The 0.5.0 Ghostex Stop-hook path stays as the fallback for an explicit `auto` without module support.

## 2026-12-07

### Added
- finalize-app-release 0.9.0: GuideKit 1.1.2 in `references/guide-kit` (in-app Guide + version-stamped What's New for the Mac apps; MaccyPlus 2.12.0 and Agents Monitor 1.16.0 ship it), a `guide` block in `release-state.sh` (leftover NEXT, stamps above the version, stale stamps since the last tag, Added/Changed without a page, kit drift), SKILL step B4c + C2 guide checks + the LaunchServices second-copy gotcha, and the new `/finalize-app-release:guide-page` skill.
- agents-session-hopper 0.4.0: warm-up cloud jobs — `warmup cloud list` (read only), never `warmup cloud create|off` or `--replace` unasked, no delete (claude.ai only), run `cloud list` before retrying a create (AgentsSessionHopper 1.24.0).
- session-management 0.10.0: `/finish-session` in Ghostex asks all open items in ONE Ghostex form (`Run picks`; Run / Skip / Ignore forever per item, clean items not preselected, last question closes the session after the picks). Outside Ghostex, or when reporting to a parent session, the text report is unchanged.
- agents-session-hopper 0.3.0: warm-up — what it is, `warmup status [--json]` to read the plan, never change it or send unasked, pings are not sessions (AgentsSessionHopper 1.23.0).
- smart-compact 0.5.0: auto mode (`auto long-haul|mid-work|off`) — in Ghostex the session compacts itself at 70 % fill (a once-per-30-minute Stop-hook stop, then `/smart-compact self minimize <depth> auto-continue`), `queue-compact` types the literal `/compact` into its own Ghostex terminal (identity-checked, never over a human draft), and unsteered compactions get a minimized built-in prompt (also opt-in for every session with `SMART_COMPACT_AUTO_TEMPLATE`).

### Changed
- finalize-app-release 0.8.17: the local install of a Sparkle app (§ F path A) runs every release without asking; no more "Check for Updates…" step for the user
- finalize-app-release 0.8.16: the support-popup (Ko-fi) review runs first, before the version bump; proposed changes block the release until the user decides and ship in the same version.

## 2026-12-06

### Fixed
- finalize-app-release 0.8.15: the support-popup rollout list shows PullPing as shipped (since 0.7.0), not pending.
- finalize-app-release 0.8.14: apps are relaunched with an `env -i` allowlist instead of an `env -u` remove-list, which leaked `GHOSTEX_*` (with the session token) and `ZMX_SESSION` into the app; `release-state.sh` reports a GAP when a running app holds session variables.

## 2026-12-05

### Fixed
- finalize-app-release 0.8.13: a Sparkle install that never shows a staged copy gets one quit and a version re-check before the brew fallback; release assets are passed as separate arguments.

## 2026-12-03

### Fixed
- finalize-app-release 0.8.12: the AgentsSessionHopper Linux CLI version check runs in `swift:6.4-slim` (plain Ubuntu lacks libcurl).

## 2026-12-02

### Added
- smart-compact 0.4.0: bare `/compact` — the PreCompact hook hands the saved instruction to the summarizer (no paste; used once, only when fresh and nothing was typed after `/compact`); new `auto-continue` dial resumes the agent's next step right after a manual compaction (SessionStart `asyncRewake` hook)

### Changed
- finalize-app-release 0.8.11: the plugin install check covers every install entry, so a project-scope copy left on an old version is flagged; step 8 says how to update it
- finalize-app-release 0.8.10: plugin install check reads only `~/.claude/plugins/installed_plugins.json` (profiles 2–5 share it; their own copies are stale)
- agentctl-sessions 0.3.1: inside Ghostex, Claude renames the session itself (`ghostex rename-command` + `agentctl name`, needs agentctl 0.15.0) instead of asking you to `/rename`

### Fixed
- smart-compact 0.4.0: the PreCompact hook printed JSON, which Claude Code appended to every compact prompt; it now prints plain text

## 2026-11-26

### Changed
- finalize-app-release 0.8.9: plugin wrap-up runs the `claude-setup-inventory` skill without asking instead of offering it

### Added
- session-management 0.9.0: `/finish-session` reviews the whole session for routines worth turning into a new skill or slash command (or a patch to an existing one) because similar work comes up elsewhere; up to 3 `build` open items, created only when picked, generalised with no session-specific data

## 2026-11-25

### Changed
- ghostex-control 0.2.0: checked against Ghostex 12.0.0 — `create-session --input` from an agent session is refused ("Only your own devices can supply a raw launch plan or startup command."), so agents start with `ghostex agents create` (new flags `--path`, `--model`, `--effort`, `--role`, `--computer`) and shells with a bare `create-session --start` + `send-text`; close agents with `agents close`; new verbs `agents wait-reply`, `--with-next`, `needs-you`, `secret request`, `computers`; the app no longer bundles skills, so § 7 routes to the printed guides (`ghostex agent-guide`, `agents guide`, `coordinator guide`, `help guide`, `visual guide`, `board guide`, `secret guide`)

## 2026-11-24

### Changed
- ghostex-control 0.1.6: gotcha — the "Turn on Claude's hooks?" card when a wrapper process sits between `claude` and its Ghostex terminal; fix is `ghostex settings set useAgentHooks true`
- finalize-app-release 0.8.8: the LaunchServices cleanup never unregisters bundles nested in the installed app (Sparkle `Updater.app`); how to re-register if it happened
- session-management 0.8.0: `/session-recap` redesigned for coming back cold to a long (overnight, autopilot) session — the story so far (finished topics one line each, the current topic as a checklist of parts), running now, next steps, side topics & later (findings, later-todos, parked, not doing), and every unanswered question rewritten with context, lettered options and a recommended pick (`reply 1A 2B`); decisions the agent made without an answer show up as Confirm items

## 2026-11-22

### Changed
- finalize-app-release 0.8.7: AgentsSessionHopper local install covers every install listed in the vault note `Setup/Claude/AgentsSessionHopper — installs.md`
- finalize-app-release 0.8.6: AgentsSessionHopper Linux tarball check runs `strings` on the extracted binary (a pipe finds nothing on macOS) or `--version` in ubuntu:22.04; `orb stop` only when no other containers run
- finalize-app-release 0.8.5: a PR for a reporter's issue says `Refs #N`, not `Closes #N`, so the issue stays open until they have tested the release

## 2026-11-20

### Changed
- mac-design 0.1.6: three gotchas from the Reeco VPN menu-bar app — an AppKit `@main` (not a SwiftUI `App` with a placeholder `Settings { EmptyView() }` scene, which opens an empty window on reopen) for `NSStatusItem` apps; on macOS 27 a status item shows only from `/Applications`; offscreen `cacheDisplay` renders of SwiftUI views for review (no Screen Recording)

## 2026-11-18

### Added
- session-management 0.7.1: `/finish-session` and `/session-recap` read the session's big-files ledger (`~/.claude/session-management/big-files/<session-id>.md`, items ≥ 50 MB noted while working); every entry still on disk is shown, cleaned entries are dropped, kept ones marked `kept <date>`
- session-management 0.7.0: `/finish-session` always shows a `Disk:` block — what the session leaves on disk with sizes, ≥ 1 GB marked `⚠` — and offers to delete regenerable data (build outputs, packages, caches, re-fetchable downloads, pushed clones), keeping notes, research data and scripts; `/session-recap` adds a disk line

## 2026-11-15

### Changed
- finalize-app-release 0.8.4: C2 reviewers must not xcodebuild or package (a `/tmp` `.app` hides the installed menu-bar icon; check `lsregister` lists only `/Applications`); AgentsSessionHopper row: attach the Linux CLI tarball in the same release (`releases/latest` link), `orb start`/`orb stop`, version check on the binary
- mac-design 0.1.5: menu-bar activation rule from a traced macOS 27.2 bug — forceful `activate(ignoringOtherApps:)` on user-initiated opens (popover/panel, Settings, About, windows, user update checks), cooperative `activate()` otherwise; a `keepFront` guard for the hand-back ~0.5 s after the `.accessory` → `.regular` switch; IMP-6 and the review grep updated to match

## 2026-11-14

### Changed
- finalize-app-release 0.8.3: Step 2 says bump the build number too, and Step 1 GAPs when a Sparkle release's `sparkle:version` is not greater than the previous release's
- finalize-app-release 0.8.2: verified LaunchAgent in-app update recipe, release-notes file from CHANGELOG with `--verify-tag`, CI Swift-version and `@SwiftUI.State` gotcha, support popup rollout status and reviewer principles

## 2026-11-13

### Changed
- finalize-app-release 0.8.1: step B4b reworked — the tip popup gets no feature lines. On every version one
  Opus reviewer asks whether a change would bring in more tips; any proposed change waits for the user's OK,
  `NO CHANGE` lets the release continue. The state script only lists the popup file (INFO), no WARN.
- finalize-app-release 0.8.0: a Sparkle app's local install now goes through the app's own updater —
  the user clicks Check for Updates → Install Update, or Claude runs it with their OK (clear the last check
  time, relaunch, wait for the staged update, quit to install) — instead of `brew upgrade`; brew stays for
  apps without Sparkle and CLIs. New step B4b checks the in-app Ko-fi tip popup (`SupportPrompt*`) on every
  version: a release that adds features names the headline one in it, and the state script WARNs when the
  popup is untouched.

## 2026-11-11

### Changed
- smart-compact 0.3.2: cross-session mode asks which session (`AskUserQuestion`) when the target is not
  certain — several hits or only near-name hits. `find` now also returns names that contain the
  query, with last-active time and the first + last human prompt of each, so the candidates can be
  told apart.
- smart-compact 0.3.1: cross-session mode resolves the target with the new `find <name|id-prefix>`
  subcommand — Claude Code's own session files only (live `/rename` names, transcript titles), so it
  no longer needs agentctl; agentctl stays an optional fallback.

### Added
- smart-compact 0.3.0: cross-session mode — `/smart-compact session <name|id>` builds the handoff and
  `/compact` prompt for another session that is too full to run it itself. New `digest` subcommand
  (condensed transcript of another session) and `health --session-id`.

### Fixed
- smart-compact 0.3.0: `snapshot` and `copy` honour `--session-id` when no `--transcript` is given;
  they used to read the calling session's transcript.

## 2026-11-06

### Changed
- session-management 0.6.0: `/finish-session` does what it is sure of without asking (local cleanup
  of this session's own leftovers, saving lessons to memory) and asks only about the rest. Reply
  `ignore <n>` and the item is never raised again (`~/.claude/session-management/finish-ignore.md`,
  shared by every config dir). `cleanup` is still accepted; cleanup always runs now.

### Fixed
- session-management 0.6.0: in Ghostex, the close unpins the session before `ghostex kill` (and
  re-pins it if the kill fails). A closed pinned session stayed in its sidebar folder as a row whose
  × did nothing until unpinned ([maddada/Ghostex#435](https://github.com/maddada/Ghostex/issues/435)).

## 2026-11-05

### Added
- agentctl-sessions 0.3.0: `UserPromptSubmit` hook (`agentctl hook user-prompt-submit`, agentctl 0.14.0+).
  Until the session has a human `/rename` name it asks Claude, from the second prompt on, to propose a
  kebab name, run `agentctl name` and end the reply with `Rename: **/rename <name>**`; silent once named,
  and the agentctl name follows the `/rename` name. Older agentctl → silently skipped.

### Changed
- agents-session-hopper 0.2.0: `switch --cancel` for "cancel the move", and the `doctor` / `profiles share` route for messaging sessions on other accounts (AgentsSessionHopper 1.9.0).
- finalize-app-release 0.7.7: a site or tap clone holding another session's unpushed release commit is never pushed with yours.
- finalize-app-release 0.7.6: `claude-plugin-all` / `claude-plugin-drift` are zsh functions — run them via `zsh -ic` from a Bash tool call and confirm versions from `installed_plugins.json`.
- smart-compact 0.2.0: the clipboard prompt now starts with `[<session name> · <session id prefix> · <HH:MM>]`
  (the `/rename` name), so prompts from parallel sessions are told apart
  in clipboard history; the closing reply shows that prefix. A session with no name gets one picked by the
  agent from the goal and a `/rename` suggestion. New `smart_compact.py copy` subcommand saves it to
  `~/.claude/smart-compact/<session_id>.prompt.txt`, copies it as a labelled MaccyPlus row when installed
  (else `pbcopy`) and prints a `! pbcopy < …` line to copy it again.

## 2026-11-04

### Changed
- finalize-app-release 0.7.5: wait for PR checks to register before `--watch`; never edit a script a background run is using; `pgrep -x` 15-char limit; LaunchAgent apps after a brew upgrade (quarantine → Launch Constraint Violation, `launchctl kickstart -k`); first Sparkle release needs one brew upgrade; live Sparkle update test recipe.
- finalize-app-release 0.7.4: Sparkle casks (`auto_updates true`) need `brew upgrade --cask --greedy` for the local install; SmartHiddenBar per-app note covers its Sparkle release (appcast asset).
- finalize-app-release 0.7.3: Sparkle rollout lessons — SwiftPM recipe, no `--deep --identifier` with nested code, ask-first apps that promised no network, updater start gates, Swift 6 presenter, Roy's Mac on silent updates, no live installs of always-on apps while Roy is away.
- finalize-app-release 0.7.2: how to commit only your lines when another session's uncommitted edit sits in the same file (tap CHANGELOG, site `apps.json`).
- mac-design 0.1.4: opening a window-style `MenuBarExtra` from code (hotkey, right-click Open) on macOS 27 — the status button has no action, so `performClick` does nothing; begin the expanded-interface session instead (snippet in `menu-bar-apps.md`).
- finalize-app-release 0.7.1: Sparkle apps need the `@executable_path/../Frameworks` rpath (else a silent launch crash) and a launch check from /Applications before tagging.
- finalize-app-release 0.7.0: Sparkle in-app updates — new § Sparkle updates (shared EdDSA key, per-app setup, cask `auto_updates true`), release step uploads `appcast.xml` (Agents Monitor) or signs the appcast item (MaccyPlus), and the state script GAPs on a missing feed asset or an unsigned top item.
- ghostex-control 0.1.5: extension-page pitfalls — `window.ghostex` arrives at load end (poll for it), no native `<select>` in the embedded browser, modals are fixed and need their own close, theme tokens to copy, and a self-signed Ghostex build cannot load the web runtime.
- finalize-app-release 0.6.4: local install step unregisters and deletes the repo's release build, which otherwise hides a menu-bar app's status item on macOS 27.
- finalize-app-release 0.6.3: the "site demo.mp4 is older than the README GIF" warning no longer fires after a squash merge (one day of slack).
- ghostex-control 0.1.4: new pitfalls — closing your own working session (use `close-after-done`), Ghostex terminals read their own Ghostty config, sending a real slash command to another session (unset the caller identity vars; queue waits for the turn to end), and how the extension bridge runs `exec`/`cli`. New decision-table row: one message to many sessions.

## 2026-11-03

### Fixed
- finalize-app-release 0.6.2: the site push note says a push by URL leaves `origin/main` stale (`status -sb` shows "ahead 1" for a pushed commit) — fetch before judging it.

### Added
- session-management 0.5.0: `/session-pause [sleep] [now | 3m]` — before a reboot, shutdown or sleep,
  brings every background agent, shell, Monitor, cron, loop and Workflow the session started to a
  safe stop without losing work. Unnamed subagents get a pause message (they read it after their
  current call and report where they are); named agents only read messages when their run ends, so
  they are stopped with `TaskStop` between calls — never inside a push, deploy or other write — and
  resume later with their history. Writes `~/.claude/session-pause/<session id>.md` with how to
  restart each item, then says when it is safe. New `scripts/agent-state.sh` shows what each
  subagent is doing right now (`selfcheck.sh` covers it). `/resume-all` starts from that record.

## 2026-11-02

### Fixed
- finalize-app-release 0.6.1: the clean relaunch also strips `SESSIONHOPPER_*`, `AGENTCTL_*` and `CODEX_*` variables, so an app that starts agents never inherits the releasing session's identity; PullPing notes (CLI `binary` stanza, squash a branch whose history holds private names).

## 2026-10-31

### Changed
- finalize-app-release 0.6.0: flags README, wiki and site screenshots whose transparent background hides their text in GitHub dark mode (with a dark preview); keeps each app's demo GIF and site video current (new app: build one from the bundled demo kit; UI changed: re-render; removed media: delete it, orphans flagged); a fable review gate checks the whole pass before anything public is pushed.

## 2026-10-30

### Added
- smart-compact 0.1.0: new plugin. `/smart-compact` reads the session without asking anything and copies
  a tuned `/compact` instruction to the clipboard, plus a handoff file (goal, decisions with reasons,
  do-not-redo, next step); free-text dials (`long haul`, `minimize`, a mode name) set depth and size.
  Hooks: PreCompact refreshes the handoff and backs up the whole session (transcript gzip-copied,
  subagents and tool results hardlinked; newest per session, 5 GB cap); SessionStart re-injects the
  handoff capped at 9,000 chars, most important sections first, with the notes' real age; Stop nudges
  once at 50/70/85 % fill. `search` gives the model bounded hits over the full session instead of
  guessing. Shares its state dir with a same-script copy in another marketplace; each hook event runs once.

### Changed
- finalize-app-release 0.5.2: Step 1 note — the state script skips worktrees outside ~/Code/Padina, run it on the shared clone; PullPing row in the per-app table.
- finalize-app-release 0.5.1: rule for parallel sessions releasing the same app — fetch tags, take the next free version above the latest tag, coordinate tap/site bumps.
- mac-design 0.1.3: two window gotchas in `swiftui-appkit.md` — a reused window (`isReleasedWhenClosed = false`) keeps SwiftUI timers running after close (drop it on `willClose`), and windows report `isVisible == false` while the app is hidden.
- mac-design 0.1.2: MBX-12 — a menu-bar panel's action menu is a More menu (`ellipsis.circle`) matching the right-click menu; a gear only for a button that opens Settings directly.

## 2026-10-29

### Added
- ghostex-control 0.1.0: new plugin. A skill to drive the Ghostex agent workspace through its `ghostex`
  / `gx` CLI: find your own session, start terminal and agent sessions (`create-session --input …
  --start`, no `.zshrc` race), type into, read, wait on and close them, with hard safety rules, the
  CLI's traps (`terminal` is not started, `send-message` signs and falls back to an agent id,
  substring titles and shared numeric aliases), a full command reference with risk classes, and
  routing to the skills Ghostex bundles in the app.
- session-management 0.4.0: the `/finish-session` close also closes a Ghostex session (`ghostex kill`),
  confirmed by its `zmx run` process on the session's own process chain; selfcheck covers it.

### Changed
- finalize-app-release 0.5.0: plugin updates get the same pass as app releases. The state script has a
  marketplace mode (a repo with `.claude-plugin/marketplace.json`): per plugin it GAPs on changes after the
  last version bump, a missing CHANGELOG line, README row or section, wiki page, Home row or sidebar link,
  and an older installed copy in any Claude config dir (`FAR_CLAUDE_DIRS`); it checks the wiki push and
  prints the site card. The skill has a Plugin marketplace checklist: bump, CHANGELOG, READMEs, wiki, site
  card, push + CI, install on every profile, inventory.
- mac-design 0.1.1: ships the Review-mode feedback (Settings window snippet, rules MBX-22 and SYM-8, 243
  rules) to installs made before it landed under 0.1.0.
- heeng-keyboard-translator 0.1.1: ships the 2026-08-30 skill wording fix, which landed after the 0.1.0
  bump, to existing installs.
- cmux-control 0.2.5: check that the shell is inside cmux, not Ghostex, before pane work.
- finalize-app-release 0.4.7: the plugin marketplace repo is no longer just `SKIP`ped — the skill lists
  its docs to keep in step after a plugin change (CHANGELOG, root and plugin README, wiki page + Home +
  sidebar, site card).
- ghostex-control 0.1.3: keyboard-shortcut questions are answered from the live hotkey list
  (`ghostex settings hotkeys list [word]`, `--terminal` for terminal-focused keys) and
  `ghostex guide hotkeys`, in one call, instead of searching the bundled `ghostex-help` skill.
- ghostex-control 0.1.2: pitfall — Session Chat's `$` skill picker lists only skill folders, never
  Claude Code plugin skills or commands; type the full `/<plugin>:<name>` or use the terminal view.
- ghostex-control 0.1.1: live runs settled three open points — `create-session --start` leaves focus
  on the caller, its result carries `session.globalRef`, and a `claude` child reaches its parent over
  Claude Code's `ListAgents` / `SendMessage`. New trap: a Claude Code child keeps only the visible
  screen and `wait-for-text` never matched its banner, so wait for a line of your own prompt.

## 2026-10-28

### Added
- mac-design 0.1.0: new plugin. A skill to design, build and review native macOS app UI/UX (SwiftUI +
  AppKit, macOS 14–27): 243 rules with IDs, severities, version gates and sources; topic references
  (Liquid Glass, windows and toolbars, menus and keyboard, Settings, menu-bar apps, permission flows,
  accessibility, icons, SwiftUI/AppKit patterns, native feel); an audit mode with a ranked fix list;
  `hig.sh` for Apple's current HIG text. Built on BAMA's design skills (MIT).

### Changed
- finalize-app-release 0.4.3: gh via a `ghp` function (a zsh variable leaks the token in its error), site page URL `/apps/<slug>/`,
  site clone with another session's edit (fetch, no pull), MaccyPlus appcast in its own PR, MeetAlert plist bump with sed.

## 2026-10-27

### Added
- obsidian-vault-manager 0.1.0: new plugin. Vault Structure note with a writers registry and a last-review
  marker, regenerable index, safe restructuring, reference updates after moves; git and non-git vaults.

### Changed
- finalize-app-release 0.4.2: the Mac inventory note path follows the vault restructure (`MAC/` is now
  `Setup/Mac/`).

## 2026-10-26

### Added
- session-management 0.3.3: a `Stop` hook and the `/finish-session` close call `~/.claude/bin/claudwork touch`
  when that script exists, so a per-session work folder keeps its last-update / status stamp.

## 2026-10-25

### Changed
- cmux-control 0.2.4, session-management 0.3.2: wording no longer names the retired ccpool; cmux-control notes
  that a restored pane replays the wrapper it was first opened with.

### Added
- agents-session-hopper 0.1.0: a skill that teaches Claude to steer AgentsSessionHopper (account,
  usage, switch, hold, picking work back up after a move).

### Changed
- finalize-app-release 0.4.1: the state script reads a Swift `static let version` as the
  source version (AgentsSessionHopper).
- finalize-app-release 0.4.0: every version and release needs a CHANGELOG entry, non-empty release
  notes and the site's "What's new"; the state script GAPs when the CHANGELOG lacks the latest tag,
  the release notes are empty, the tap CHANGELOG lacks the cask version or the live site page does
  not show the latest tag.
- finalize-app-release 0.3.0: releases must be signed with the stable `KeyLayoutSwitcher Dev`
  identity; the state script checks the latest release asset.
- finalize-app-release 0.2.1: strip every `CLAUDE*` variable when relaunching an app; MaccyPlus
  sync and signing quirks.
- finalize-app-release 0.2.0: marketing site and repo marketing steps for releases and new apps; the
  state script warns when the GitHub homepage or README does not link the site page.

### Added
- This CHANGELOG.

## 2026-10-24

### Changed
- finalize-app-release 0.1.12: LanGuard row (wiki clone, universal build, Update helper step).
- finalize-app-release 0.1.11: the state script sees pre-releases and backticked SHA-256 lines.
- finalize-app-release 0.1.10: the `apps.json` one-liner can reformat the whole file; check the diff.

## 2026-10-23

### Changed
- finalize-app-release 0.1.9: release notes carry a SHA-256 first line; the state script checks it.
- finalize-app-release 0.1.8: update the marketing site's `apps.json` on release; GAP when the site
  lags the latest tag.
- agentctl is CLI-only (0.11.0): menu-bar mentions dropped; finalize-app-release checks binary-only
  casks.
- agentctl-sessions 0.2.1: the session picker is the agentctl TUI only.
- README: plugin table, Ko-fi, website badge, social preview; manifest-validation CI and CODEOWNERS.

## 2026-10-22

### Fixed
- cmux-control 0.2.3: pin and pane-size caveat, safety rules, cross-references.

## 2026-10-20

### Changed
- finalize-app-release 0.1.6: warn when the running app predates the installed binary.

## 2026-10-19

### Changed
- finalize-app-release 0.1.5: detect `build.sh` + `Info.plist` apps, fresh-repo publish recipe,
  ObsidianVaultGitWatcher row.

## 2026-10-15

### Changed
- finalize-app-release 0.1.4: `brew style` the working-copy cask file; AgentsMonitor local-install
  quirk.

## 2026-10-13

### Changed
- cmux-control: note that a post-panic restore leaves Claude panes as bare shells.

## 2026-10-11

### Changed
- session-management 0.3.1: `/session-recap` drops the `/compact` verdict step.
- session-management 0.3.0: `/resume-all` restores work stopped by sleep, a network change or an
  account switch.

## 2026-10-10

### Changed
- session-management 0.2.2: `/finish-session` cleanup and close arguments.
- session-management 0.2.0: `/close-session` merged into `/finish-session`; reliable pane close.

### Fixed
- session-management 0.2.1: the close hook finds itself and accepts trailing filler.

## 2026-10-07

### Added
- maccyplus-clipboard 0.1.0: leave labelled values in the MaccyPlus clipboard history.

### Changed
- finalize-app-release 0.1.3: ignore appcast-only commits after the tag; MaccyPlus wiki clone name.
- finalize-app-release 0.1.2: update the Obsidian Mac inventory note on release.

## 2026-10-06

### Added
- finalize-app-release: end-of-dev release checklist for the Mac apps, with a state script; also run
  from `/finish-session`, personal apps only.

## 2026-10-05

### Changed
- session-management: `/session-recap` reads the real context percentage from a status-line tap.

### Fixed
- session-management: close only this session's own cmux pane, never by `$CMUX_WORKSPACE_ID`.

## 2026-10-04

### Added
- session-management: session recap, close-out and final close commands.

## 2026-10-03

### Changed
- cmux-control 0.2.1: document `identify` returning `caller=null` after a pane moves workspaces.

## 2026-09-28

### Changed
- cmux-control: send / send-key pitfalls.

## 2026-09-26

### Removed
- joplin-control plugin.

## 2026-09-07

### Added
- joplin-control: local Joplin notes for Claude Code and Codex.

## 2026-08-30

### Added
- espanso-control 0.1.0 and recipe-research 0.1.0 plugins.

### Changed
- cmux-control: the SessionStart tab/workspace naming hook is gone (breaking).

### Fixed
- Docs claims that did not match the code, across all five plugins.

## 2026-08-29

### Added
- cmux-control: wires Claude Code into cmux.
- agentctl-sessions: session names, labels, notes, flags, reminders, due dates; hide and delete.
- heeng-keyboard-translator 0.1.0; READMEs for the marketplace and its plugins.
