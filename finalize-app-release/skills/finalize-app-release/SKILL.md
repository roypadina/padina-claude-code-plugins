---
name: finalize-app-release
description: End-of-dev release checklist for the user's personal Mac apps and their Windows twins (<App>-Windows repos, win-release) (roypadina/* repos under ~/Code/Padina shipped through the roypadina/homebrew-tap Homebrew tap — LanGuard, MaccyPlus, VaultBar, Window Organizer, SmartHiddenBar, MeetAlert, Agents Monitor, agentctl, claude-jam — or a new app headed there). Checks and fixes version bump, CHANGELOG, README, wiki, demo GIF + site video, Ko-fi (README, FUNDING.yml, wiki, in-app About), GitHub release + asset, tap cask + tap README, server-side push verification and the local install. Use when one of these apps gets a version bump, release build, tag or GitHub release, goes public, or when the user says "release", "full release", "ship it", "push all", "finalize", "wrap up", "update readme/wiki/tap", or a session that changed one of these apps is ending; also /finalize-app-release. Also covers the plugin marketplace repo padina-claude-code-plugins: after a plugin change it keeps the plugin version, CHANGELOG, READMEs, wiki, site card and the installed copies on every Claude profile in step — use it when a plugin there was changed, bumped or added. Offer it unprompted at the end of dev work on these apps or plugins. Skips the review when its state script reports the app already finalized and unchanged, unless the user asks to recheck.
---

# Finalize app release

One pass at the end of dev work on a personal Mac app, so no release step is missed. A bundled script
checks the mechanical state in about 10 s; you fix its GAPs and review what a script cannot judge
(does the README and wiki describe what the app does now?).

## When to run

**Personal apps only.** The repo must sit under `~/Code/Padina`, push to a `roypadina/*` GitHub repo,
and be in the tap or be a Mac app project headed there. Step 1 checks this and prints `SKIP …` for
anything else (work repos, the tap itself, wikis, private scripts, local-only projects) — then say one
line ("<repo>: not a personal app, skipped") and stop.

**Plugin marketplace** — a repo with `.claude-plugin/marketplace.json` (`padina-claude-code-plugins`):
Step 1 runs the plugin checks instead of the app checks. Work through § Plugin marketplace instead of
Steps 2–3.

- **Unprompted:** dev work on one of these apps is wrapping up — the user says release / ship / push
  all / finalize / we're done, a version was bumped or a release built, or the session is ending
  (including `/finish-session`) after changes to an app repo or a plugin in the marketplace repo. Run Step 1; if it shows gaps, offer the
  fix list in one line.
- **Manual:** `/finalize-app-release [app dir or name] [recheck]`. No argument → the app repo(s) this
  session changed.
- **Skip the review** when (a) you already finalized this app in this session and nothing changed
  since, or (b) Step 1 prints `STAMP MATCH`. Then say one line — "<App> vX.Y.Z already finalized on
  <date>, nothing changed since" — and stop. `recheck`, "check again" or "force" overrides both.

## Rules

- **Release gate.** Repo push, tag, GitHub release, wiki push and tap push are public. Do them when the
  user asked to release, ship or push in this session ("full release", "commit push release",
  "push all + tap"). Otherwise list them as pending and ask once. Net-new things — first public push,
  new repo, new cask, history rewrite, visibility change — always need an explicit OK.
- **At most one release a week per app** (Roy, 2026-12-31: users asked for fewer updates). Step 1 prints
  `WARN release rhythm` while the last release is younger than 7 days: stop before the version bump, leave the work on
  main under `[Unreleased]`, and say when the next release is due. Only an urgent fix goes out at once: a crash or hang,
  lost or wrong data, security or privacy, a main function that does not work, an update that cannot install. Run Step 1
  with `FAR_URGENT="<why>"` then and name the reason in the report. A new feature or a cosmetic fix is never urgent.
- **The app's own notes win.** Read the repo's `CLAUDE.md` and the user's memory note for the app
  before acting; per-app quirks live there. The table at the end is a summary, not the source.
- **Personal account only.** `gh` as `env -u GITHUB_TOKEN GH_TOKEN="$(command gh auth token -u roypadina)" command gh …`.
  To reuse it, define a function: `ghp() { env -u GITHUB_TOKEN GH_TOKEN="$(command gh auth token -u roypadina)" command gh "$@"; }`.
  Never store it in a variable (`GH="env … $(…)"; $GH …`): zsh does not split the variable, so the
  "command not found" error prints the whole token into the transcript. Push over the SSH alias `github-padina` only — an HTTPS push can authenticate as a different account
  and fail with 403. Never the GitHub MCP tools for these repos (authenticated as another account).
- **Commits.** `git status -sb` right before every commit, stage named files only (never `git add -A`).
  Repo-local `user.email` must be `4943097+roypadina@users.noreply.github.com` (GitHub email privacy
  rejects the other address).
- **Public = clean.** No employer or client names, internal hostnames, emails, tokens, notification
  topics or home paths in code, docs, screenshots or history.
- **Processes.** Quit or kill only by exact PID. Never a name pattern.
- **`ready` returns `HANDOFF` while a peer is only `working`** (its branch waits for your release): run
  `app-work ready <app> --now` and tell the peer to freeze pushes. Read the result before any publish step: never chain
  `ready` with `;` into one (Vault Git Watcher 0.7.0).
- **Dead peer in `app-work`** (Padina CLAUDE.md "App work registry" rule 8): `takeover` removes only a `leading` entry. A dead peer still marked `working` makes the next `ready` hand you off again and keeps a release-state GAP: after `takeover`, do not call `ready` again (`app-work check` confirms the lead), and report the stale entry (ASH 1.31.1).
- **Parallel sessions release too.** Another Claude session may be releasing the same app (e.g. a
  "push all + finalize all" batch). Before the version bump and again before tagging: `git fetch --tags`,
  `git ls-remote --tags origin`, and take the next free version above the latest tag (a release that sorts
  below an existing tag is wrong); `git rebase origin/main`. Message the other `padina-*` sessions
  (ListAgents) about the version you take, and agree who bumps the tap and site, so the cask and
  `apps.json` move forward in order (fetch right before each push).
- **Another session's uncommitted edit in the same file** (tap `CHANGELOG.md`, site `data/apps.json`): stage
  only yours. Build the index copy from HEAD (`git show HEAD:<f> > /tmp/x`, apply your edit there), then
  `git update-index --cacheinfo 100644,$(git hash-object -w /tmp/x),<f>`; make the same edit in the working
  file so their hunk stays unstaged. Check `git diff --cached <f>` shows only your lines before committing.

## Step 1 — state

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/finalize-app-release/scripts/release-state.sh" <repo-dir>
```

Read every `GAP` and `WARN`; `INFO` is context. The script only reads (plus `git fetch --tags` and dark-mode previews in `$TMPDIR/release-state-dark`). It
finds the version source, tag, latest GitHub release and its assets, the cask or formula in
`~/Code/Padina/homebrew-tap`, tap README row, tap and wiki push state against the server,
CHANGELOG/appcast top entry, README install line, screenshots with transparent pixels, the demo GIF
(sources, UI drift since its last render, site video, orphan media), Ko-fi everywhere,
stale mentions of the previous version, a support or tip card mention in the newest CHANGELOG text (B3), the usage-data settings snapshot against the
relay's allow-list (B6a), and the installed copy in `/Applications`. For an app with a Windows version it also reads the `Twin`
runs and their lists of open changes, and the Windows to-do list (Step 1b). For every repo it lists the open issues (G17b).

The script SKIPs any path outside `~/Code/Padina`, including a feature worktree in a ClaudWork folder.
Run it on the shared clone: before the merge for the docs checks, after the merge for the release.
A release worktree outside `~/Code/Padina` can still be pre-checked before the merge:
`APPS_ROOT=<the worktree's parent folder> SITE_WORK=<site worktree> release-state.sh <worktree>`. Its "wiki … no local
clone" GAP is false there (the wiki clone sits next to the shared clone); tag, release, tap and installed GAPs are expected.

## Step 1b — which changes go into the Windows version

For the apps in `references/windows-apps.txt`, in a Mac release and in a Windows release, before anything is bumped.
Each Windows repo has `MAC-CHANGES.md`: one line per change in the Mac app, with the user's answer.

1. Step 1 lists the Mac changes without an answer under a `GAP twin:`, also new ones: it reads the last Twin run. The `twin` issue is
   opened only when a change has waited for a day. No such GAP → show the user the open "still to do" lines, go on.
2. **Ask the user about all of them in one go**, one question per piece of work (its commits together): **Now**, **Later** or
   **Not for Windows**, with your recommendation and one line why. Never answer for the user. A session that cannot ask reports the
   questions to its coordinator or parent.
3. Write the answers into `MAC-CHANGES.md` (What, Mac commits, date, state) and push it to the Windows repo. That starts its Twin check:
   - Now → build it in both repos: `` done `<Windows commit>` ``. Until that commit is there: `to do`.
   - Later → `to do`
   - Not for Windows → `not for Windows: <reason>`
   - Known but not asked yet → `no answer yet`. It stays a GAP.
4. A commit that only carries a version number, stamps or release texts needs no question: add its ID to the line "Version numbers
   and release texts". Do it for this release's own commit too, right after its push.
5. **The file is public:** neutral words, nothing private. For a security fix that is not released yet write "A fix, described with its release".
6. The answer comes before the pin (`external/<Mac repo>`): Twin turns red when the pin passes a change without an answer.

`to do` lines never block a Mac release. In a Windows release, show them and ask whether one has to go in first.
Changes made first on Windows are the other direction: the Mac repo's `twin-seen` and its own Twin run.

## Step 2 — version

**Release size and QA first** (effort matches the risk). Read the app's QA history (`tail -n 60 ~/.local/share/padina-qa/<app>/history.jsonl`;
`<app>` = the repo dir name, as in `ls ~/.local/share/padina-qa/`; format and append command: padina-qa skill
§ QA history) and the code diff since the last tag: `git diff --shortstat v<last>..HEAD -- . ':!*.md' ':!docs' ':!*Tests*'`.
- **QA.** List the commits since the last tag that change source (`git log --format='%h %s' v<last>..HEAD -- . ':!*.md' ':!docs' ':!*Tests*'`)
  and match each against the `round` lines (padina-qa § QA history, "Covered commits": inside a line's `range`, or a
  `(#<n>)` subject and `"pr": <n>`). Any left over → run `/padina-qa:padina-qa <app>` on them before the bump; it picks
  the level itself and a tiny or no-code diff ends at `skip` right away.
  A release alone never calls for a `full` round.
- **Small release** = all of: a patch bump; this version's CHANGELOG section has only `### Fixed` lines; ≤150 source
  lines and ≤5 source files changed; no data-format, persistence, permission, security, money or concurrency code;
  no change to README, `docs/` media, screenshots, `SupportPrompt*` or Guide pages beyond the `fixes` page and stamps.
  Anything else is a normal release. Tell the user one line: `<App> X.Y.Z: small release (<n> fixes, <lines> lines), QA <level>`.
- A small release drops, each as a ⏭ "small release" row in G21: the C2 fable reviewer (a
  self-check instead, § C2), the demo re-render (4a), README, wiki and docs review beyond the pages that name the
  fixed behaviour (B4–B6), site prose, screenshots and social preview (15b–15c).
- Never dropped: CHANGELOG, build-number bump, Guide stamps and the `fixes` page (4c), `app-work ready`, build, tests
  and CI, the signing check, the `FEEDBACK_ENDPOINT` check, the usage-settings check (B6a), release notes with `SHA-256:`, the asset sha check, tap,
  Sparkle feed, site version and deploy (15a, 15d), local install with the `env -i` relaunch, `pending-release reset`,
  the QA history lines (G17a), closing the handled issues (G17b), the Step 1 re-run and stamp.

- `WARN … commit(s) on HEAD since vX` with user-visible changes → a release is due. Patch for fixes,
  minor for features, minor for a breaking change before 1.0, major after. Docs- or CI-only changes →
  no release, but README and wiki still get updated.
- Bump the version at the source the script names, plus every copy: `appcast.xml`, `package-lock.json`,
  the bug-report template placeholder, docs that quote it.
- Bump the build number too (CFBundleVersion / `BUILD_NUMBER` / `CURRENT_PROJECT_VERSION` — wherever the repo
  keeps it): Sparkle compares `sparkle:version` (the build), never the version string. Same build as the
  previous release = no update offered (ASH 1.8.1–1.11.0 all shipped build 10). Step 1 GAPs on it.
  The build must be an integer above the last release's: Roy's Mac may run a pending build `<last build>.<N>`
  (`pending-release`, § F), which only a higher integer replaces (KeyCut 0.1.0 shipped build `1`).
- **Guide stamps** (apps with `GuideContent.swift`, § B4c): `sed -i '' 's/"NEXT"/"X.Y.Z"/g' <GuideContent.swift>`, then
  re-run the guide tests. Step 1 GAPs on a leftover `NEXT`. Never write a quoted NEXT stamp in a comment there: this
  `sed` rewrites it (MaccyPlus 2.12.0).

## Step 3 — checklist

Top to bottom. Skip what Step 1 already shows as OK.

### A. Code

1. Build and tests green with the repo's own commands. Protected `main` → commit on a branch now; push
   it, open the PR, wait for CI and `gh pr merge --squash --admin` only after the review gate (§ C2).
   No CI run on the PR after a few minutes (GitHub Actions sometimes never triggers): run the workflow's
   commands locally, say so in the PR, then admin-merge.
   A PR for a user's issue that asks them to test the release: write `Refs #N`, not `Closes #N`, in the PR body;
   `Closes` shuts the issue at merge, before they have tried the build (ASH #43 had to be reopened).
   Right after `gh pr create`, `gh pr checks --watch` prints "no checks reported" and exits non-zero:
   poll `gh pr checks` until a check exists, then watch. A helper script run in the background must not
   be edited while that run is open (bash reads the file as it goes) — run a copy. A background job dies when the session
   moves to another account (AgentsSessionHopper usage-limit move): after such a resume read its output file before you
   restart it, and start long builds detached (`perl -MPOSIX -e 'fork and exit; POSIX::setsid(); exec @ARGV' <cmd>`).
   CI may run an older Swift than the Mac: mirror `.github/workflows/*` locally. Swift 6.3 in Swift 6 mode crashes
   ("compile command failed due to signal 6") on a method passed straight to a `Binding`: write
   `set: { model.choose($0) }`, not `set: model.choose` (KeyCut 0.3.0, VaultBar 0.9.0, MaccyPlus 2.15.0: an Xcode
   project says it as `SWIFT_VERSION = 6.0`). NtfyBar: run `Scripts/l10n.py --check` before the push; CI fails on a text
   catalog in another order too (1.19.0). An app that defines its
   own `State` (or another SwiftUI name) must qualify `@SwiftUI.State` (OVGW 0.5.0 failed CI on this).
   `gh pr create` ends with a gh notice line, so `| tail -1` hides the PR URL: read it back with
   `gh pr list --repo <r> --head <branch> --json url -q '.[0].url'`. Run `gh pr merge --delete-branch` outside the
   app's worktree: inside one it also deletes that local branch. MaccyPlus `xcodebuild test` is app-hosted (it
   launches the app on Roy's Mac): run `build-for-testing` unless Roy OKs a test run (2026-12-10 batch).
2. Commit now; push to the `roypadina/*` remote (MaccyPlus: remote `padina`; `origin` is upstream
   Maccy — never push there) only after the review gate (§ C2).

### B. Docs — every app

3. **CHANGELOG.md** — **never announce the Ko-fi / support card** (Roy, 2026-12-25): no line about it here, in the
   release notes, appcast, in-app What's New or `fixes` page, tap CHANGELOG or the site. A version with nothing else
   to list gets one neutral, true line (`Maintenance release: small internal fixes`). A card-only change never
   causes a release; it goes out with the next one. Step 1 GAPs on a mention in `[Unreleased]` or the top entry.
   The entry is required for every version built and every release, also patch and
   pre-releases: add `## [X.Y.Z] - YYYY-MM-DD` with `### Added / Changed / Fixed / Removed`
   (Keep a Changelog, as LanGuard). Keep the file's existing heading style if it has one. No file →
   create it once, seeded from past releases (`gh release list`, `gh release view <tag> --json body`),
   newest first, under `## [Unreleased]`. User-facing and public-clean: this text is published
   three times (repo, release notes, the site's "What's new"). Step 1 GAPs when the top entry is not
   the source version or the latest tag has no entry.
4. **README** — matches the new behaviour: features, settings, shortcuts, permissions, limitations,
   install, uninstall. Screenshots retaken if the UI changed (privacy-check the image); they must be opaque,
   because transparent ones lose their text in GitHub dark mode — on a Step 1 WARN, view the dark preview it
   prints and flatten or re-render the image (optionally a `<picture>` with a `-dark` variant). Install line
   `brew install --cask roypadina/tap/<token>`. No stale version strings (Step 1 lists mentions of the
   previous version; "since X.Y.Z" history notes are fine).
   A corrected text in Settings, Setup or Welcome is in the pictures too: view every README, wiki and site picture of that
   page and render it again (ASH 1.34.2: two pictures still showed the false claim). A claim repeated in several places
   (network use, privacy) → grep for it in the README, help, wiki, site page and FAQ answers before C2.
4a. **Demo** — the looping GIF in the README (hero under the badges) and the MP4 on the site page, kept
   true at all times; how to build and ship one is in [references/demo.md](references/demo.md), Step 1
   WARNs on each case below.
   - **New app, no demo** → build one (storyboard, render, README hero, site video).
   - **A release changes UI the demo shows** → re-render with `docs/demo/render.sh`, then refresh the README
     GIF and the site MP4 + poster together from that one render.
   - **A feature is removed or renamed, or a demo is replaced** → delete the old gif/mp4/webp and every
     reference to it (repo, wiki, site `static/screenshots/<slug>/`, `apps.json`, page): no orphans left.
   - A real recording without `docs/demo/` (LanGuard) is re-recorded by hand under the same names.
4b. **Support card** — the in-app Ko-fi tip card (`SupportPrompt*`; Step 1 prints `INFO support popup <file>`, so
   every app keeps that name). One short check, done by you, no reviewer: **does the card's text or numbers say
   something this version made wrong?** No → go on, report nothing. Yes → fix only that, and ask the user once with
   the old and new text (the wording is their decision). No proposals on wording, timing, look or getting more tips.
   A new card keeps to: true, measured stats only; never after a stressful moment or while the mic, a menu or the
   user's typing is busy; only when the app and user are idle; unanswered, app UI, update window, sleep or lock =
   snooze; no feature lists.
4c. **Guide + What's New** — the in-app tour and version-stamped What's New pages (GuideKit, rolling out app by app:
   MaccyPlus 2.12.0 first). Kit, adoption steps and content rules: [references/guide-kit/README.md](references/guide-kit/README.md).
   Step 1 prints the `guide` block. For every `### Added` / `### Changed` entry of this version decide: a new news
   page, `updated` + `changed` on an existing page, or no page (the `guide-page` skill drafts them); fix every tour page
   the release made untrue; nothing gets a page → set `reviewedFor = "X.Y.Z"`. Run the guide content + render tests and
   view the renders (light + dark). **Fixes always get listed** (Roy, 2026-12-15): every user-noticeable `### Fixed`
   line of this version goes on the rolling `fixes` news page, stamped this version (kit README "Fixes page"; also
   for a patch release with only fixes); all fixes internal-only → `fixesReviewedFor = "X.Y.Z"`. Step 1 GAPs
   otherwise. A fix to the support card is never listed (B3). The What's New window is not the support card and never asks for anything.
   - Kit drift WARN → copy the two canonical kit files into the app unchanged (they are byte-identical everywhere).
     Exception: KeyCut still runs the pilot kit 1.0.0 (own `guide.json` migration): port a kit change by hand there.
   - What's New after updates is always on (GuideKit 1.1.4, Roy 2026-12-10): never add a Settings switch or opt-out.
   - App-hosted test runs and demo renders register a second copy of the app with LaunchServices; on macOS 27 the
     installed menu-bar app then has no icon. After every test run or render: `lsregister -u` each non-`/Applications`
     copy (see § F "Both paths") — MaccyPlus 2.12.0 hit it twice.
5. **Wiki** — update every page that touches the change. A new page goes into `_Sidebar.md` too (the
   custom sidebar replaces GitHub's page list). The clone sits next to the repo as `<Repo>.wiki`,
   branch `master` (MeetAlert: nested `MeetAlert/wiki`). Commit now; after § C2 push by URL:
   `git push git@github-padina:roypadina/<Repo>.wiki.git HEAD:master`. Wiki not initialised → ask the
   user to click "Create the first page" in the web UI once (there is no API), then clone and push.
   Live but no local clone → clone it next to the repo. A repo that mirrors its wiki under `docs/wiki/` (ASH): compare
   every page with the clone (`cmp` in a loop), not a remembered list: a late doc fix can touch one more page.
6. **Other docs** that describe changed behaviour: `docs/*.md`, `MANUAL.md`, the repo `CLAUDE.md`,
   `.claude/skills/<app>/SKILL.md`. Where cheap, run what the docs claim (`--help`, CLI examples).
6a. **Usage-data settings** — apps with the feedback kit (`UsageData.swift`, `sendIfDue`) send one anonymous report a day
   with a settings snapshot (`usageSettings()` or `UsageSettings.snapshot`; backend: `app-feedback` skill). Every setting
   added or changed in this version must be in it, so Roy can see whether it is used. Apps without usage code: skip
   (Step 1 prints INFO, no GAP). Per new or changed setting:
   - **Snapshot key**: a boolean, a fixed choice (`rawValue`) or a count range (`UsageData.bucket`). Never free text,
     names, paths, URLs, hosts, topics or ids: for those send a derived boolean (`String(!x.isEmpty)`) or a bucketed count.
   - **Relay allow-list**: add the key to `~/Code/Padina/app-feedback-relay/config/<slug>.json` and run
     `bin/add-app <slug> config/<slug>.json` before the release ships; never remove keys older versions still send.
     No file yet (AgentReminders, SmartHiddenBar) → create it first from `bin/add-app --show <slug>`: `add-app`
     overwrites the whole KV entry, counts included. The relay rejects the WHOLE report on one unknown key, so a
     missed key loses every report of the version.
   - **Privacy text**: README `## Privacy` (and the in-app Usage Data text, if it lists fields) still covers the key. A
     text that gives examples and links the function needs a new sentence only for a new kind of field.
   Step 1 checks it: `GAP` for a snapshot key missing from the relay allow-list; `INFO` for keys new since the last
   tag (check value types and privacy text); `WARN` when settings-like UI (`Toggle`, `Picker`, `Stepper`, `Slider`,
   `@AppStorage`, AppKit checkboxes and pop-ups, `Defaults` keys) was added since the last tag but the snapshot did
   not change — add the key, or say in G21 why none is needed (not a setting, or free text only). No WARN does not
   clear the step: the WARN is silent when one key was added for two new settings, or a setting came in another
   way. Walk this version's `### Added` / `### Changed` lines for settings. Costs a minute; a small release keeps it.

### C. Ko-fi — public repos

7. README: shields badge in the header row —
   `[![Ko-fi](https://img.shields.io/badge/Ko--fi-support-F16061?logo=ko-fi&logoColor=white)](https://ko-fi.com/roypadina)` —
   and a `## Support` section with
   `[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/roypadina)`.
   `.github/FUNDING.yml`: `ko_fi: roypadina`. Wiki: Ko-fi line in `_Footer.md`, button at the bottom of
   `_Sidebar.md`, support paragraph on `Home.md`.
8. In-app: existing apps already have the About window and menu items — verify only (Step 1). New app →
   build them per [references/new-public-app.md](references/new-public-app.md) § 4.
   Ko-fi only: never Buy Me a Coffee or GitHub Sponsors (neither pays out to Israel).

### C2. Review gate — before anything public

Everything this pass changes is done and committed locally, nothing pushed: also prepare the site edits
(E2 15a–15c: `apps.json`, page prose, screenshots, demo MP4/poster) in the site clone first, push them
after `APPROVE`. Skip only when the pass changed nothing (Step 1 clean, no new commits).

**Small release** (Step 2): no reviewer. The lead checks instead and writes the result in the G21 table: a
public-clean grep over `git diff v<last>..HEAD` and the notes (emails, tokens, home paths, hostnames, employer names,
notification topics), version consistency (source, CHANGELOG, notes, `apps.json`), the `fixes` page naming each
user-noticeable `### Fixed` line, no usage-settings `GAP`/`WARN` left unexplained (B6a), and a clean Step 1. A clean self-check unlocks the pushes as `APPROVE` does; any
doubt → run the reviewer below.

8a. Spawn ONE reviewer subagent with `model: "fable"` (the user approved fable for this step on
    2026-10-30; one app at a time, never a fan-out). Give it the whole diff of this pass: code since the
    last tag (`git diff v<last>..HEAD`), CHANGELOG, the release-notes text, README, the wiki clone's diff,
    new or changed screenshots and demo media, and the site files (`apps.json`, page,
    `static/screenshots/<slug>/`). It checks:
    - **Correctness**: README, wiki, CHANGELOG, notes, demo captions and support card text match
      the code (features, settings, shortcuts, versions).
    - **Look**: views each new image on white and on `#0d1117` (Step 1's dark previews), site images also on
      `#1c2243`, and the demo's first, mid-crossfade, last and poster frames.
    - **Security and privacy**: public-clean (no tokens, emails, hostnames, home paths, employer names or
      notification topics in files, media or the new commits). Usage-data snapshot keys new in this version
      (B6a) send only booleans, choices or count ranges, and the README Privacy text covers them.
    - **Links and paths**: every image and link target exists; no orphan files (Step 1).
    - **Version consistency**: source, CHANGELOG, notes, `apps.json` (tag and cask come later; G20's Step 1
      re-run checks them).
    - **Guide** (B4c): `GuideContent.swift` and its diff since the last tag, plus the guide renders (light + dark).
      The `fixes` page names every user-noticeable `### Fixed` line of this version. Copy rules (README of the kit); every claim, label, key and action name in the pages matches the code (mock
      pictures too — MaccyPlus 2.12.0 shipped invented action names until C2 caught them); pictures show only made-up,
      public-clean data (no employer ticket keys); stamps equal this version; no page describes something removed.

    It replies `APPROVE` or a numbered list `file:line — problem — fix`. Fix, then send the same reviewer
    back to re-check. Only `APPROVE` unlocks the first public push (A2, the wiki B5, D, E, E2). Tell it:
    wrap long commands as `perl -e 'alarm shift; exec @ARGV' 600 <cmd>`, view one contact sheet per image
    (its backgrounds side by side, `ffmpeg … hstack`) and one for the demo frames, downscaled to ≤ 1600 px,
    and give the verdict as its final reply. It must also keep running notes and a verdict draft in a folder under `/tmp`
    as it goes: a session that moves to another account (AgentsSessionHopper) or restarts kills the reviewer mid-review, and a
    fresh reviewer then continues from those files instead of starting over (ASH 1.31.0 lost one mid-review this way). Do not end your
    turn while it runs, never amend or rebase the worktree it is reading, and send each fix round as a commit range. The gate
    covers everything since the last tag, other sessions' merged features included (ASH 1.31.0: it found a billing
    regression in an already-merged feature). Also tell it: no `xcodebuild`, no app-packaging script and never launch
    anything (`swift build --scratch-path /tmp/<x>` is fine). An `.app` built under `/tmp` gets registered with
    LaunchServices, and on macOS 27 the installed menu-bar app then runs without a visible icon (2026-11-15: a reviewer's
    `/tmp/am-review-*` build). After any build in this pass, `lsregister -dump | grep "^path:.*<App>.app"` must list
    only `/Applications`; `lsregister -u` anything else.

### D. Release — gated

9. Build the release zip with the repo's script (`RELEASE=1 Scripts/package_app.sh`,
   `RELEASE=1 ./build.sh`, `gui/build-release.sh`, or xcodebuild Release +
   `ditto -c -k --keepParent <App>.app <App>.zip`). The asset name must equal the cask `url` filename
   (`Window-Organizer.zip`; `AgentsMonitor.zip`, not `AgentsMonitor.app.zip`).
   Apps with the feedback kit (`FeedbackKit.swift`) build with `FEEDBACK_ENDPOINT=<relay URL>` (value: `FeedbackEndpoint` in any
   recent release's Info.plist, or the `app-feedback` skill); before tagging, `PlistBuddy -c 'Print :FeedbackEndpoint'` on the
   unzipped app must print it. A build without it still succeeds but ships no in-app reports or usage data (ASH 1.30.0).
    **No paths from this Mac:** `LC_ALL=C grep -a -oE "/Users/$USER/|/var/folders/|/private/tmp/|/tmp/rel" <binary> | wc -l`
    and `otool -l <binary> | grep -c __llvm_covmap` must both be 0. `xcodebuild -scheme` with a test plan turns code
    coverage on, which records every source path: add `ENABLE_CODE_COVERAGE=NO CLANG_COVERAGE_MAPPING=NO` and
    `strip -S -x` the main binary before signing (Agents Monitor, MaccyPlus, LanGuard, 2026-12-27). SwiftPM apps: build
    from a neutral folder under `/private/tmp`, never under the home folder.
    **Quit-and-update check off screen** (a release that changes quitting, drafts, logins or saved data): run the old
    release and then the new build on the same made-up data and compare what is saved. An app that exits beside a second copy
    of its bundle id (NtfyBar) runs as its bare executable with `../Frameworks/Sparkle.framework` and its test variables.
    An app without a test folder (Agents Monitor) runs as a copy with its own bundle id, signed again, without `SUFeedURL`
    and `FeedbackEndpoint`, under `sandbox-exec` with network, Keychain (`com.apple.SecurityServer`, `/usr/bin/security`),
    notifications and login items denied; `CFFIXED_USER_HOME` does not move its preferences. Give the first start of a
    downloaded build 12 s. `lsregister -u` the copies afterwards.
10. Tag `vX.Y.Z` on the pushed commit and push the tag. Then
    `gh release create vX.Y.Z <zip> --repo roypadina/<Repo> --verify-tag --title vX.Y.Z --notes-file notes.md`
    (tag pushed first; never type a short or invented `--target` sha). Build and check the file first:
    `{ echo "SHA-256: $SHA"; echo; awk '/^## \[X\.Y\.Z\]/{f=1;next} /^## \[/{f=0} f' CHANGELOG.md; } > notes.md`
    (no dollar-zero in this file: the skill loader replaces it with the skill's argument, LanGuard 1.7.0)
    An HTTP 408 on the asset upload deletes the release but leaves the tag: rerun the same `gh release create` once.
    (extra assets such as `appcast.xml` go as separate arguments or a bash array, never one string in a variable — zsh does not split it and `gh` fails with "no matches found", ASH 1.22.1; three releases on 2026-11-14 shipped an empty body from a sed one-liner and needed `gh release edit`). Notes in house style: short and
    user-facing — one line for a small release, bullets with bold lead-ins for a bigger one; reuse the
    CHANGELOG section (never empty notes; Step 1 GAPs on them; nothing about the support card, B3). **First line of the notes: `SHA-256: <zip sha256>`** (`shasum -a 256 <zip>`; the
    site promises it; Step 1 flags a release without it). claude-jam: the tag tarball's hash.
    **Signing (apps, not CLIs):** the build must use the stable identity `KeyLayoutSwitcher Dev`
    (ad-hoc only in CI). Before tagging, unzip the built zip and check the app and every nested
    Mach-O: `codesign -dvv <path> 2>&1 | grep ^Authority=` shows `KeyLayoutSwitcher Dev`, and
    `codesign --verify --deep --strict <App>.app` passes. Reference: `Maccay/Scripts/build-release.sh`.
    Step 1 flags a latest release whose app is not signed with it.
    **Sparkle apps** (in-app updates; § Sparkle updates): upload the feed with the zip —
    Agents Monitor `gh release create … build/AgentsMonitor.zip build/appcast.xml`; MaccyPlus signs
    its `appcast.xml` item instead (per-app notes). Step 1 GAPs on a missing asset or signature.
11. Download the asset with a cache-busting query (`?x=$RANDOM`; a fresh asset can 404 for 1–2 min,
    retry) and check its sha256 equals the local zip.
    claude-jam is a formula: the release has no asset; hash the tag tarball
    `https://github.com/roypadina/claude-jam/archive/refs/tags/vX.Y.Z.tar.gz` instead.

### E. Tap — public repos

12. In `~/Code/Padina/homebrew-tap`: `git fetch` first. Other sessions push the tap by URL, so the
    `origin/main` ref goes stale and `status -sb` can show "ahead 1" for a commit that is already on the
    server. Then bump the cask `version` + `sha256` (formula: `url` + `sha256`).
    Keep `desc` current. Sparkle apps carry `auto_updates true` (so `brew upgrade` skips a copy Sparkle
    already updated). New app → new cask from the template in the reference file. Add
    ``- `<token>` X.Y.Z`` under `### Changed` (new cask: `### Added`) in today's `## YYYY-MM-DD`
    section of the tap's `CHANGELOG.md` (create the section at the top, below `## [Unreleased]`). A second
    release of the same cask on the same day adds its own line above the earlier one; never replace that line
    (PullPing 0.13.3 + 0.14.0, 2026-12-17).
13. Tap `README.md`: the app has a row in the Casks (or Formulae) table and its description names the
    current headline features.
14. `brew style ~/Code/Padina/homebrew-tap/Casks/<token>.rb` clean (the file path — `brew style roypadina/tap/<token>`
    lints brew's own clone under `/opt/homebrew/Library/Taps`, i.e. the old, unedited cask). Commit `<token> X.Y.Z`, then push by URL:
    `git push git@github-padina:roypadina/homebrew-tap.git HEAD:main`.
15. Verify on the server, not a local ref: re-run Step 1 (`tap working copy = server`), then
    `brew update` so brew's own clone (`brew --repository roypadina/homebrew-tap`) matches. A green
    `brew upgrade` proves nothing — brew reads its local clone, so a failed push still upgrades this Mac.

### E2. Marketing site + repo marketing — every release (pre-releases and BETA too)

Site repo `~/Code/Padina/roypadina-apps` (PRIVATE; `main` unprotected, push by SSH; the push deploys: CI
publishes `deploy`, NAS git-sync pulls it, the `verify` job polls `/version.txt`). Contract and page
how-to: its `README.md`, `docs/design.md`, `CLAUDE.md`. Skip when the app has no entry in
`data/apps.json` (match on `repo`); a new app → [references/new-public-app.md](references/new-public-app.md) § 7.

15a. **Facts.** Set `version` (tag without `v`), `released` (ISO date) and, if changed, `requirements`,
    `badge` (alpha/beta, drop it at stable), `installNpm`, `tagline`/`pitch`/`features`. Validate with
    `node build.mjs`. Never commit anything but the files this release needs.
    One-liner: `cd ~/Code/Padina/roypadina-apps && git pull --rebase -q && node -e 'const f="data/apps.json",d=require("./"+f),a=d.apps.find(a=>a.slug==process.argv[1]);a.version=process.argv[2];a.released=process.argv[3];require("fs").writeFileSync(f,JSON.stringify(d,null,2)+"\n")' <slug> X.Y.Z YYYY-MM-DD && node build.mjs`,
    then check `git diff --stat` shows only a few changed lines: it re-serialises the whole file and, if the
    formatting drifted, rewrites hundreds of lines. Then `git checkout -- data/apps.json` and edit just the
    `version`/`released` lines in place (sed on the line number).
15b. **Prose + screenshots.** The release changes user-facing features or the UI → update the page prose
    `src/pages/<slug>.mjs` and `static/screenshots/<slug>/` (WebP, offscreen renders, fake data, public-clean;
    list them in `apps.json`). Nothing about the support card in prose or What's new (B3). Keep the page section order from `docs/design.md`.
15c. **Social preview.** Tagline, name or badge changed → `sh og/render.sh <slug>` in the site repo, copy
    `og/out/<slug>.png` to `docs/social-preview.png` in the app repo (commit via the app's own PR/push), and
    commit `og/out/<slug>.png` in the site repo. GitHub has no upload API: tell Roy the click path
    "repo → Settings → Social preview → Edit → Upload an image → `docs/social-preview.png`", then verify
    after his upload: `curl -sL "$(gh api graphql -f query='{repository(owner:"roypadina",name:"<Repo>"){openGraphImageUrl}}' -q .data.repository.openGraphImageUrl)" -o /tmp/og.png && cmp /tmp/og.png docs/social-preview.png`
    (`gh` as the personal account; a default avatar-style URL means no upload yet).
15d. `git add` the named files, commit `<slug> X.Y.Z`, `git push git@github-padina:roypadina/roypadina-apps.git main`,
    then wait for the `deploy` run (`gh run watch`) and check `curl -s https://apps.roypadina.synology.me/version.txt`
    equals the pushed sha. The page's **"What's new"** is built from the app repo's `CHANGELOG.md` at deploy
    time, so push the CHANGELOG entry (B3) before the site; a CHANGELOG fix after the deploy needs a redeploy
    (`gh workflow run deploy --repo roypadina/roypadina-apps`). Step 1 GAPs when the live page lacks the latest tag. Step 1 GAPs when the site lags the latest tag and WARNs when the app's GitHub
    homepage is not its site page or the README lacks the site link. Release notes keep the `SHA-256:` first line (D10).
    App pages live at `https://apps.roypadina.synology.me/apps/<slug>/` (not `/<slug>/`, which is a 404). The site
    clone may hold another session's uncommitted edit, so `git pull --rebase` refuses. Then `git fetch` and
    check `status -sb`: not behind means no pull is needed. Stage only `data/apps.json` and leave the other file.
    The push by URL leaves `origin/main` stale, so `status -sb` then shows "ahead 1" for a commit already on the
    server: `git fetch` before judging it (or compare with `git ls-remote`).
    Several apps released together → edit all their lines in one commit, one deploy.
    The build retries a failed CHANGELOG fetch for up to a minute, then FAILS naming the apps (also on a 404 or a file
    with no version sections), and the live site stays as it was. Outage → `gh run rerun <id> --failed --repo
    roypadina/roypadina-apps` later; 404/empty → fix the app's CHANGELOG. An app page without a changelog on purpose
    has `"changelog": false` in `apps.json`.
    A clone `ahead 1` that `ls-remote` shows is NOT on the server is another session's unpushed release commit
    (e.g. `agentctl 0.14.0`): never push it with yours. Prepare your edit, `git fetch` again right before the push
    (it usually lands within minutes); still unpushed → commit yours in a worktree at `origin/main` and push that.
    The shared site clone may sit on another session's branch (`comeback-page`), so Step 1 reads a stale `apps.json` and GAPs
    though the live page is current. Never switch it: re-run Step 1 (and `--stamp`) with `SITE_WORK=<your site worktree at origin/main>`.

### F. Local install — part of the release, not optional

16. Put the released version on the user's Mac. Pick the path by what is installed now.

    **A. In-app update** — the app has an update flow (Sparkle) and the installed copy already has it
    (`/Applications/<App>.app/Contents/Frameworks/Sparkle.framework` exists). No `brew upgrade`, no zip copy:
    the app updates itself, which also tests the release's feed on a real install.
    - Check the live feed serves the release first:
      `curl -sL "<SUFeedURL>?x=$RANDOM" | grep -o '<sparkle:shortVersionString>[^<]*'` shows X.Y.Z.
    - **Run it yourself, every release — never offer it or ask** (the user's standing OK, 2026-12-07: it
      covers quitting and relaunching the app for this install). It works without touching the UI:
      1. `defaults delete <bundle id> SULastCheckTime`, so the next launch checks at once.
      2. Quit: `osascript -e 'quit app id "<bundle id>"'` (exact-PID `kill` if it hangs).
      3. Relaunch env-stripped (command under "Both paths") and check the env count is `0`.
      4. Wait for Sparkle to stage the update (a background until-loop, not sleeps):
         `~/Library/Caches/<bundle id>/org.sparkle-project.Sparkle/Installation/*/*/<App>.app` with
         `CFBundleShortVersionString` X.Y.Z (a sandboxed app: under
         `~/Library/Containers/<bundle id>/Data/Library/Caches/`). This needs silent updates
         (`defaults read <bundle id> SUAutomaticallyUpdate` = 1, set on Roy's Mac per § Sparkle updates).
         Without them the update window opens instead: ask the user to click Install Update.
         Not staged after ~4 min → still do step 5 once and re-read the version: SmartHiddenBar 1.7.3 (2026-12-05)
         never showed a staged copy under the Caches path, yet installed on the next quit. Fall back to brew only if
         `/Applications` still has the old version after that quit.
         Still the old version after that quit → run steps 1–3 once more before brew: MeetAlert 1.14.1 (2026-12-09)
         checked the feed on the first launch (`SULastCheckTime` set) but staged nothing, minutes after the upload;
         the second check staged it within 10 s. In zsh, `ls <glob>` on the not-yet-existing Caches path prints
         "no matches found" on every poll: use `find ~/Library/Caches/<bundle id> -name <App>.app` instead.
      5. Quit again: Sparkle installs on quit. Wait until `/Applications/<App>.app` reports X.Y.Z.
      6. Relaunch env-stripped. Check the env count is `0` and `vmmap <pid> | grep -c Sparkle.framework` > 0.
    - brew keeps recording the old version for these casks. That is expected (`brew upgrade` skips
      `auto_updates true` casks without `--greedy`); don't "fix" it.
    - A LaunchAgent app (KeepAlive; verified Obsidian Vault Git Watcher 0.4.0 → 0.5.0, 2026-11-14): replace
      the osascript quit (KeepAlive relaunches it at once) with `launchctl bootout gui/$(id -u)/<label>`, and
      the env-stripped relaunch with `launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/<label>.plist`
      (launchd gives it a clean env). Order: bootstrap → Sparkle stages → bootout (installs on quit) → bootstrap.
    - An app lacking `SUAutomaticallyUpdate` gets it set per § Sparkle updates before the update. Sandboxed
      apps (MaccyPlus, Agents Monitor) staged fine under `~/Library/Containers/<id>/Data/Library/Caches`.
      Verified on 7 apps in one batch (Window Organizer, LanGuard, NtfyBar, SmartHiddenBar, MaccyPlus,
      Agents Monitor, OVGW).
    - Verified on MeetAlert 1.9.2 → 1.9.3 (2026-11-13): staged within seconds of launch, installed on quit.

    - Nothing staged after two tries: Sparkle may hold an old feed in its HTTP cache. Quit the app, delete
      `~/Library/Caches/<bundle id>/Cache.db*`, `defaults delete <bundle id> SULastCheckTime`, relaunch (VaultBar 0.8.0
      staged at once). Only then fall back to brew.
    - "Do not install here" is not enough when `SUAutomaticallyUpdate` = 1: the installed copy updates itself at its next
      daily check. Tell the user (LanGuard 1.8.0).
    **B. brew** — no Sparkle, a CLI cask or formula, or the app's first Sparkle release (the installed copy
    has no Sparkle yet, so it cannot update itself):
    - Default: `brew upgrade --cask roypadina/tap/<token>` (a Sparkle cask with `auto_updates true` needs
      `--greedy`, else brew skips it and keeps recording the old version), then
      `xattr -dr com.apple.quarantine "/Applications/<App>.app"` (self-signed with a stable identity; Gatekeeper may
      otherwise offer to move it to the Trash).
    - A cask that gets its first `binary` line (NtfyBar 1.18.0, Agents Monitor 1.26.0): an app that already updated itself has no
      link, and `brew upgrade --cask --greedy` answers "no newer app version was detected". `brew reinstall --cask
      roypadina/tap/<token>` makes the link and keeps the settings; write that command in the wiki too.
    - Exception: an app whose Accessibility grant belongs to a local signing identity and whose release is
      not signed with it is installed with its dev build script, never `brew upgrade` — the app's memory
      note says which. (SmartHiddenBar no longer: releases share the identity since 1.3.2.)

    **Both paths:**
    - Quit the old copy by exact PID (`pgrep -x <Executable>` → `kill <pid>`, or
      — `pgrep -x` matches the 15-character process name, so a longer executable (`ObsidianVaultGitWatcher`)
      needs `pgrep -f "^/Applications/<App>.app/Contents/MacOS/<Executable>$"` (end-anchored: an unanchored match also kills the app's `mcp` / `hook` helper processes that agent sessions own, which drops their MCP servers for good) —
      `osascript -e 'quit app id "<bundle id>"'`). Relaunch from `/Applications` with a clean environment —
      `env -i HOME="$HOME" USER="$USER" LOGNAME="$LOGNAME" SHELL="$SHELL" TMPDIR="$TMPDIR" LANG="${LANG:-en_US.UTF-8}" SSH_AUTH_SOCK="$SSH_AUTH_SOCK" PATH=/usr/bin:/bin:/usr/sbin:/sbin open "/Applications/<App>.app"` —
      — part of the release, done without asking (standing OK above).
      `open` hands the app its caller's whole environment, so pass an allowlist (`env -i`), never a list of
      variables to remove (`env -u …`). Every remove-list leaked: ~12 `CLAUDE*` vars with a messaging token, then
      `SESSIONHOPPER_SESSION_ID`, then `GHOSTEX_*` with the session token and `ZMX_SESSION` (2026-12-06: an app's
      hook then spoke to Ghostex as the session that had relaunched the app). Use this exact command; do not
      write a variant. Check
      `ps eww -o command= -p <pid> | tr ' ' '\n' | grep -cE '^(CLAUDE|SESSIONHOPPER|AGENTCTL|CODEX|GHOSTEX|ZMX|CMUX|AI_AGENT|GITHUB|NPM_CONFIG)'` prints `0`.
      The same applies to every dev-build launch during the session, not only the final install.
    - The release build in the repo (`dist/<App>.app`, `build/…`) is registered with LaunchServices too, and on
      macOS 27 a menu-bar app then runs without a visible status item. After packaging, unregister and delete it:
      `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u <repo>/dist/<App>.app && rm -rf <repo>/dist/<App>.app`;
      `lsregister -dump | grep "^path:.*<App>.app"` must list only `/Applications`. Then relaunch.
      That grep also matches the installed app's own nested bundles (`/Applications/<App>.app/Contents/Frameworks/Sparkle.framework/…/Updater.app`):
      never `-u` a path under `/Applications/<App>.app/`. Unregistered one by mistake → `lsregister -f -R /Applications/<App>.app` (LanGuard 1.4.3).
    - App run by a LaunchAgent with KeepAlive (Obsidian Vault Git Watcher, VaultBar), brew path: brew swaps the bundle under
      the running agent, launchd relaunches it while still quarantined → SIGKILL "Launch Constraint Violation"
      (crash report). Clear the quarantine, then `launchctl kickstart -k gui/$(id -u)/<label>` — not `open`
      (a second, non-agent copy). If quitting it changes the user's state (VaultBar locks open vaults), leave
      the upgrade + restart to the user.
    - Verify with Step 1: `installed … is X.Y.Z`, one PID running from `/Applications`, no quarantine.

    **No window allowed** (Roy is working, or the brief says so): the relaunch after an update opens What's New by itself. Before
    § A step 1: `defaults write <bundle id> guide.newsSeenVersion X.Y.Z`; launch with `open -g` (same `env -i` command); once the new
    version runs, write the old value back. What's New then waits behind the menu's "New" badge (PullPing 0.16.0).

    **Pending build** (batched releases, `~/Code/Padina/CLAUDE.md`): Roy's Mac may run a local `pending-release`
    build (`CFBundleVersion` `<last build>.<N>`, Info.plist `PendingReleaseCommit`). Path A replaces it like any
    older build. After the official version is installed and verified:
    - `~/Code/Padina/.claude/bin/pending-release reset <app>` (the app name, e.g. `AgentsMonitor`; a path prints "not configured") deletes the local `pending-release` branch, so the
      official build is what runs. It refuses while the branch holds commits not on main: push those first. Commits that
      reached main only as a squash (the feature PR's pre-squash commits) also count: when `git diff pending-release <squash sha>`
      is empty, `git branch -D pending-release` by hand (ASH 1.32.0).
    - `origin/main` already ahead of the new tag (work pushed during the release) → `pending-release install <repo-dir>`
      to put it back on the Mac. `pending-release status` shows every app's state.

### G. Wrap-up

17. Update the user's memory note for the app: current version, release date, new gotchas.
17a. **QA history** (`~/.local/share/padina-qa/<app>/history.jsonl`; append command: padina-qa skill § QA history): one `release` line
    `{"date":"YYYY-MM-DD","kind":"release","version":"X.Y.Z","range":"v<prev>..vX.Y.Z","level":"<level of the round that covered it, or none>","areas":["<changed source folders>"],"summary":"<one line>"}`,
    plus one `escape` line per `### Fixed` line of this version whose bug shipped in an earlier release (not one made
    and fixed since the last tag): `{"date","kind":"escape","version":"<first release with the bug>","fixedIn":"X.Y.Z","areas":["<path prefix the fix commit changed>"],"summary"}`
    (areas from `git show --stat <fix sha>`; reuse area names already in the file). Escapes make the next QA of
    that area one level deeper, so do not skip them.
17b. **Close the issues this release handled** (every release: Mac, Windows, plugins). Step 1 lists the open issues in two groups:
    - **Ours** (opened by us, our tools or our tests) → go through every one. Handled by this release or earlier, or a leftover of a
      test → `gh issue close <n> --comment "Done in vX.Y.Z."` (or why it is not needed). Not handled → it stays open: name it in the
      report (G21) with what is missing. A note "older than vX.Y.Z" means that a release went by without a decision.
    - **From outside people** → the user decides. List them with your recommendation; never close, answer or label one unasked.
    - A `twin` issue is never closed by hand: its check closes it when every change has an answer (Step 1b).
18. **Obsidian Mac inventory** (personal vault `~/Obsidian/Padina`, `mac-app-inventory` conventions): update
    `Setup/Mac/Apps/<Category>/<App>.md` (find it with `grep -rli <app> ~/Obsidian/Padina/Setup/Mac`) — version, "Last
    updated", `updated:` frontmatter, a dated Changelog line, and any system pieces the release installs
    (helpers, LaunchDaemons, sudoers, scripts). No note → create one per the inventory README. Then show
    `git status --short` in the vault (it may hold edits from other devices) and offer commit + push; never
    touch `.git`, `.stignore*`, `.stfolder`, `.obsidian/`.
19. List the temp files you created (build dirs, zips in `/tmp` or `dist/`, worktrees) and ask before
    deleting them.
20. Re-run Step 1. Every GAP fixed, or accepted by the user → stamp it:
    `release-state.sh <repo-dir> --stamp`. The next run then prints `STAMP MATCH` until the repo, the
    wiki or the tap changes.
21. Report as a table, one row per item: ✅ done · ⏭ skipped (why) · ❗ needs the user. Include the
    release URL, the repo, wiki and tap commits and the review verdict.

## Plugin marketplace

`padina-claude-code-plugins` is public and ships by `git push`: no tag, no GitHub release, no tap. Step 1
prints one line per plugin. Fix every GAP, then review what a script cannot judge: does each README and
wiki page describe what the plugin does now?

1. **Version.** Bump the changed plugin's `.claude-plugin/plugin.json`: patch for a fix or wording, minor
   for a feature (minor for a breaking change before 1.0). The plugin cache is stored per version
   (`plugins/cache/<marketplace>/<plugin>/<version>`), so an unbumped change does not reach existing
   installs. Step 1 GAPs on commits that changed the plugin after its last bump (its `README.md`
   excepted). `marketplace.json` entries carry no version.
2. **CHANGELOG.md** (repo root): today's `## YYYY-MM-DD` section below `## [Unreleased]`, under
   `### Added` / `### Changed` / `### Fixed`, newest first, one line per version:
   `- <plugin> X.Y.Z: <what changed, user-facing>`. Step 1 GAPs when the line for the current version is
   missing.
3. **Plugin `README.md`**: features table, requirements and layout match the change.
4. **Root `README.md`**: the At a glance row, the ``### [`<plugin>`](<plugin>)`` section and, for a new
   plugin, the intro sentence and the Repository layout line. **`.claude-plugin/marketplace.json`**: a new
   plugin gets an entry (`name`, `source`, `description`, `category`, `keywords`); keep the description
   current.
5. **Wiki** (`padina-claude-code-plugins.wiki` next to the repo, branch `master`): the plugin's page
   `<plugin>.md` (same shape as the others: the problem, Setup, What you get, feature sections,
   Uninstalling), its `Home.md` table row (and the intro sentence for a new plugin), its `_Sidebar.md`
   link. Commit, then push by URL:
   `git push git@github-padina:roypadina/padina-claude-code-plugins.wiki.git HEAD:master`.
6. **Site card**: `roypadina-apps/data/apps.json`, slug `padina-claude-code-plugins` (Step 1 prints its
   text). The home page card shows `tagline` and the install line; `pitch` names the plugins (rendered
   only on a page, and this entry has `hasPage: false`, so keep it right for when it gets one). A new
   plugin or a changed headline feature → edit those lines in place, `node build.mjs`, commit, push and
   check the deploy as in 15d. No version, no page, no "What's new".
7. **Push.** `git status -sb`, stage named files, commit `<plugin> X.Y.Z: <summary>`,
   `git push origin main`. `main` is protected, and the owner's direct push bypasses it (the "Bypassed rule
   violations" notice is expected). Then check CI:
   `gh run list --repo roypadina/padina-claude-code-plugins -L 1` must end `success` (Validate manifests).
8. **Install on every profile.** `claude-plugin-all marketplace update padina`, then
   `claude-plugin-all plugin update <plugin>@padina` (a new plugin: `plugin install`), then
   `claude-plugin-drift`. Tell the user to run `/reload-plugins`. Step 1 GAPs while any Claude config dir
   (`FAR_CLAUDE_DIRS`) has an older version installed. Both are zsh functions, not on `PATH`: from a Bash
   tool call run `zsh -ic 'claude-plugin-all …'`. Their output ends in inventory-drift noise, so confirm
   with `jq -r '.plugins["<plugin>@padina"][] | "\(.scope) \(.version)"' ~/.claude/plugins/installed_plugins.json`
   (user scope). Profiles 2–5 share `~/.claude/plugins` via `CLAUDE_CODE_PLUGIN_CACHE_DIR` since 2026-11-24:
   the `installed_plugins.json` inside their own dirs is a stale leftover that keeps the old version — ignore it.
   `plugin update` moves only the user-scope entry: a `scope: project` entry (e.g. `projectPath` `~`) keeps
   the old version — update it with `zsh -ic 'cd <projectPath> && claude-plugin-all plugin update <plugin>@padina --scope project'`
   (smart-compact 0.4.0, 2026-12-02).
9. **Wrap-up.** The `claude-setup-inventory` skill (run it without asking: `sync` + `refresh` and a changelog line
   on each changed plugin's note); the user's memory note for the plugin when it pins a version. Then
   Step 3 G17b and G20–21: close handled issues, re-run Step 1, stamp, and report as a table.

## New public app

Repo going public or first cask → [references/new-public-app.md](references/new-public-app.md): privacy
triple check, history squash, community files, CI and branch protection, repo metadata, icons, About
window and Ko-fi, wiki, first cask and tap README row, marketing site + repo marketing (site entry and page, website badge, feature-request block, More Mac apps, social preview). Every step there is net-new: show the plan, get
an explicit OK.

## Per-app notes

Summary only — the app's `CLAUDE.md` and memory note win.

| App | Dir in `~/Code/Padina` | Quirks |
|---|---|---|
| LanGuard | `LanGuard-app` | Version in `Config/Shared.xcconfig`; xcodebuild Release + ditto zip; universal build needs `-destination 'generic/platform=macOS'`; wiki clone `LanGuard.wiki` next to the repo; helper script/plist changed → after the update (§ F) the user relaunches it (Raycast) and clicks Settings › Protection › Update helper, then `launchctl print system/com.roypadina.languard-net` shows `runs = 1` staying at 1 |
| MaccyPlus | `Maccay` | Remote `padina`, never `origin`; version in the pbxproj; prepend an `appcast.xml` item (length = zip bytes, `sparkle:version` = build) after the release asset exists; since 2.10.2 (`SUPublicEDKey`) the `<enclosure>` must carry `sparkle:edSignature` + `length` exactly as `build-release.sh` prints them (`appcast enclosure:` line) — an unsigned item is refused by every keyed copy. `main` is protected, so it goes in its own PR `appcast: X.Y.Z`; `xmllint --noout appcast.xml` first; wiki clone is `maccyplus.wiki` (slug, not folder name); upstream-sync PRs merge with `--merge`, never `--squash`; build with `MACCYPLUS_SIGN_IDENTITY` set (see memory); local install (§ F) = path B: Roy's Mac has `SUEnableAutomaticChecks = 0` for it, so Sparkle never checks or stages (2.13.2) — `brew upgrade --cask --greedy roypadina/tap/maccyplus` after the appcast PR merges, quarantine clear, env-stripped launch |
| VaultBar | `VaultBar` | Push only `main`; privacy triple check before every public push; `RELEASE=1 Scripts/package_app.sh` |
| Window Organizer | `window-organizer` | Version is a literal in the `Scripts/package_app.sh` plist heredoc; asset `Window-Organizer.zip` |
| SmartHiddenBar | `SmartHiddenBar` | Guide pages: the first line ends after `introduced:`/`updated:`, `changed:` goes on the next line (the self-check in `Scripts/qa.sh fast` fails otherwise; CI does not run it, 1.9.2); `RELEASE=1 ./build.sh` (Sparkle since 1.6.0: also writes `build/appcast.xml` from the CHANGELOG section — heading first, upload both assets; local install = in-app update, § F path A); since 1.3.2 releases share the dev identity, so the brew path (§ F B) is `brew upgrade` + quarantine clear (grant survives, verified 1.3.3) |
| MeetAlert | `MeetAlert` | Wiki is the nested clone `MeetAlert/wiki` (a second clone `MeetAlert.wiki` next to the repo: `pull --ff-only` it after the push); `FEEDBACK_ENDPOINT=<relay URL, `app-feedback` skill> RELEASE=1 ./build.sh` → `build/MeetAlert.zip` + signed `build/appcast.xml` (upload both); since 1.17.0 the build succeeds without `FEEDBACK_ENDPOINT` but ships no in-app reports or usage data: check `FeedbackEndpoint` in the zipped app's Info.plist before tagging, and have C2 compare README Privacy with the usage report's fields; bump `Info.plist` with `sed` on the two version lines, because `PlistBuddy` reformats the whole file; its binary holds neutral `/private/tmp/…` build paths (no prefix map in `build.sh`): check 0 `/Users/` paths instead of the D9 zero (1.22.1); `docs/demo/render.sh` compiles app sources by name (AlertPanel/AlertStyles/Theme/PopupBlock.swift): a new file they need must be added there, or the demo build breaks (1.16.0) |
| Agents Monitor | `AgentsMonitor` | Asset must be `AgentsMonitor.zip`; Sparkle since 1.9.0: `Scripts/build-release.sh` also writes `build/appcast.xml` (feed = `releases/latest/download/appcast.xml`, notes = the CHANGELOG section, so the `## [X.Y.Z]` heading must exist before the build) — upload it with the zip; never commit work or topic strings; local install = in-app update (§ F A); on the brew path, after `brew upgrade` extract the release zip to `/tmp`, clear quarantine there, `ditto` it over `/Applications` before launch (Gatekeeper trashes the brew copy); `docs/demo/render.sh` lists app sources by name: a new app source file the pop-up views use (e.g. `PopupSourceTag.swift`, 1.21.1) must be added there in the same PR (NtfyBar's `render.sh` too, 1.14.1 needed a follow-up PR) |
| agentctl | `agentctl` | CLI-only cask since 0.11.0 (`binary "agentctl/bin/agentctl"`, no app, no About window — Ko-fi lives in `--help`). `main` protected: bump `package.json` + lock + CHANGELOG in a PR, admin-merge; `npm ci` then `sh scripts/build-release.sh` → `release/agentctl.zip` in a throwaway worktree at the merge sha (the script's `npm run build` needs devDeps); CI's `Test (ubuntu, best-effort)` leg flakes, macOS `Test & build` is the gate; local install = `brew upgrade --cask agentctl` only (no xattr, no relaunch) |
| Obsidian Vault Git Watcher | `ObsidianVaultGitWatcher` | Plain `swiftc` via `build.sh` (no SwiftPM/Xcode), version in `Info.plist`; `./build.sh dist` → `dist/ObsidianVaultGitWatcher.zip`; a new PadinaDesignSystem pin in `build.sh` renames `build/PadinaDesignSystem-<ver>`, so change `qa/Package.swift` + `docs/qa/test-plan.md` too (0.7.1); `main` protected; never push local `backup/pre-public`; after `brew upgrade` reload the LaunchAgent (copy repo plist, `bootout` exact label, `bootstrap`) |
| AgentsSessionHopper | `AgentsSessionHopper` | test the release binary with `ASH_TEST_BIN=/tmp/…`, never `/private/tmp/…` (R-15 compares the path as text); to feed the release CLI a hook event by hand set `SESSIONHOPPER_STATE_DIR` (on macOS it ignores `HOME` and `XDG_STATE_HOME`, so it would touch the live state dir); macOS CI takes 10-15 min; `FEEDBACK_ENDPOINT=… RELEASE=1 Scripts/package_app.sh` (1.30.0 shipped without it, fixed in 1.30.1); **Local install (§ F) = every row of `~/Obsidian/Padina/Setup/Claude/AgentsSessionHopper — installs.md`** (Mac via Sparkle, the NAS Hermes container image, work installs per the work-area memory): update each, then its Version column; ASH installed somewhere new → add a row. Version in `Sources/SessionHopperCore/Snapshot.swift` (`static let version`) + `BUILD_NUMBER` in `Scripts/package_app.sh`; `RELEASE=1 Scripts/package_app.sh` → `dist/AgentsSessionHopper.zip` + `dist/appcast.xml`; **also attach the Linux CLI** in the same release (`dist/sessionhopper-linux-x86_64.tar.gz` + `.sha256` from `Scripts/package_linux.sh`): README/wiki install via `releases/latest/download/…`, so a release without it 404s the link (2026-11-15). It needs Docker: `orb status` can say Stopped even when OrbStack was "started" → `orb start`, build, `gh release upload`, then `orb stop` only when `docker ps -q` is empty (other sessions' containers; another session may also have stopped it mid-run); check the binary embeds the new version on the extracted file (`strings dist/sessionhopper-linux-x86_64/sessionhopper | grep '^X.Y.Z$'`: macOS `strings` fed from a pipe finds nothing) or run it (`docker run --rm --platform linux/amd64 -v <dir>:/x:ro swift:6.4-slim /x/sessionhopper --version`; plain `ubuntu:22.04` fails with `libcurl.so.4: cannot open shared object file`, since the binary links libcurl, also in 1.19.0), and never upload the old tarball left in `dist/`; local tests: `swift test --skip PopoverFitTests` (it calls `orderFrontRegardless`, an on-screen panel); integration tests run locally only with `--parallel` (`swift test --parallel --filter <Class.test>`; plain `swift test --filter` never selects the integration bundle, and the full non-parallel run is what "hangs"), and `Scripts/qa.sh fast` is what CI runs; macOS CI `SwitchCrashSignalTests` C09 flaked on a stray `waiter.sb-*` temp file (fixed in 1.30.2, non-atomic waiter write); macOS CI also flakes on 1-second timing tests (M-02, Q-06, K-02, W-08, a different one each run): `gh run rerun <id> --failed`, never tag over red; `Scripts/package_app.sh` prints the `FeedbackEndpoint` value, so filter that line out of any output you show; Settings pane heights are fixed per pane (`SettingsView.Tab.height`): re-pick one when its pane gains rows and re-render its screenshot (1.31.0: Hand-off was cut after Weekly Hold; renders go through the screen-height cap); the Linux tarball can be built from the release PR head while CI runs (same tree as the squash merge); any new long-lived loop in the CLI runs its body in `pooled {}` (issue #79) |
| KeyCut | `KeyCut` | SwiftPM; version + build in the `Scripts/package_app.sh` plist heredoc + bug_report.yml placeholder; `main` protected → PR, admin-merge; build `CODE_SIGN_IDENTITY="KeyLayoutSwitcher Dev" RELEASE=1 Scripts/package_app.sh` (no identity = ad-hoc) → `dist/KeyCut.zip` + `dist/appcast.xml`; privacy-grep both binaries (`Contents/MacOS/KeyCut`, `Contents/Helpers/keycut`) for `/Users/`; Sparkle, local install = § F A |
| PullPing | `PullPing` | Version in `Info.plist` (`CFBundleShortVersionString` + `CFBundleVersion`) + bug_report.yml placeholder + `plugin/pullping/.claude-plugin/plugin.json` + its Windows copy `windows/plugin/.claude-plugin/plugin.json` (a Windows test compares them); a changed sign-in or permission gets a live test with a real token on a private repository (0.18.0: only that found the 403 on a diff); `main` protected and linear → PR with admin-merge, or the owner's direct push of a branch without merge commits (merges inside: rebuild the line with `git commit-tree <sha>^{tree}`, check `git diff --quiet` against the tested branch); after the last source fix rerun the live Claude Code scenarios (`Tests/e2e/pp_e2e.py`), not only `Scripts/qa.sh` (0.15.0: that rerun found a sandbox bug the unit tests missed); on a profile whose sign-in AgentsSessionHopper stores they answer "Not logged in": pass `--claude "$SESSIONHOPPER_BIN --only $SESSIONHOPPER_PROFILE"`; a child window (tooltip, hover card) opened after its parent closed brings the parent back on screen, so guard on `owner.isVisible` and detach in `popoverWillClose` (0.15.0 shipped an empty panel); a hotfix that adds state to a click still gets a fresh reviewer (0.15.1: four bugs found before the release); `docs/agent-setup.md` is compiled into `AgentSetup.swift`, change both; notification pictures have fixed heights in `ScreenshotRenderTests.swift`: view them after a card grows; after the install `pullping setup install --claude`; `RELEASE=1 Scripts/package_app.sh` → `dist/PullPing.zip`; README screenshots `RENDER_SCREENSHOTS=$PWD/docs/screenshots swift test --filter ScreenshotRenderTests` (fake data; to compare two builds render the same class in the same order, classes run side by side share the saved panel tab); site WebP = `cwebp -q 85` (main-window `-resize 1600 0`, others native); menu-bar app, Sparkle since 0.6.0: local install = in-app update (§ F A); cask has `binary … target: "pullping"` (the app executable is the `pullping` CLI); a feature branch whose history holds private names (old test fixtures) is squashed to one local commit before the first push |
| claude-jam | `claude-jam` | Formula from the tag tarball; README and wiki quote the npm tarball version — bump them |
| Agents Messager | `agents-messager` | Public since 0.2.1 (one repo: source, releases, wiki, issues, invite page on Pages from `main` `/docs`); never push local `backup/pre-public`; `main` protected; version `agentsMessagerVersion` in `Sources/AgentsMessagerCore/Encoding.swift` + `Resources/Info.plist` + `BUILD_NUMBER` in `Scripts/package_app.sh`; build `FEEDBACK_ENDPOINT=… AGENTS_MESSAGER_SIGN_IDENTITY="KeyLayoutSwitcher Dev" RELEASE=1 Scripts/package_app.sh` → `dist/AgentsMessager.zip` + `dist/appcast.xml` (upload both); the repo carries its own `.claude-plugin/marketplace.json` (plugin `plugin/`): bump `plugin.json` + marketplace entry when `plugin/` changed; the archived `agents-messager-join` Pages keeps serving the 0.2.0-era feed (offers 0.2.1) — never delete it; the app binary is also the CLI, so many `AgentsMessager mcp` / `hook wait` processes run inside agent sessions (not app instances) |

## Windows apps — `<App>-Windows` repos

A Windows app has its own repo, its own key and its own feed. Steps 2, 3 E to F and everything about Homebrew, Sparkle,
`Info.plist` and `/Applications` do not apply; `release-state.sh` prints only the Windows checks for such a repo.
Never release a Mac app and its Windows twin in one step: two repos, two versions, two passes.

0. **Step 1b:** answers for every Mac change, and the open `to do` lines shown to the user.
1. **Version** in `Directory.Build.props`, numbers only. First two = what the Mac app of that version can do, the last one is free.
   No `-beta`: such an app could never update again. "Beta" goes in the release title (`--beta`) and in About.
2. **CHANGELOG** section with that number, README, `release-state.sh <repo>`, C2 review, commit, push, CI green.
3. `scripts/win-release <repo>` — starts the release build in CI (tests, setup, a real update), takes the setup, signs it here,
   makes `appcast.xml` and its signature, checks all of it as an installed app would. **Publishes nothing.**
   With `--prove` it also starts `windows-release-test.yml` in PadinaDesignSystem: a lower version with the same key and feed is
   installed on CI's Windows, `github.com` leads to that PC, and the app must update to these very files. It must refuse a changed
   feed, another key and a changed setup, and must say nothing bad while the repo has no release. Do it before the last check by hand.
4. The release gate (§ D) as for a Mac app, then `scripts/win-release <repo> --publish [--beta]`: draft, upload, download again,
   check, public, feed address checked. It proves first what was not proved yet, and at the end it tries the public download and the
   update from the real `github.com` in the same way. A refusal leaves a draft: look at it, delete it by hand, run again.
   **What was tried by hand is what goes out:** the setup belongs to one commit, and `--publish` takes the same build again as long as
   that commit is main. So no push to the repo between the last check and publishing, not even a text. GitHub keeps the build 7 days.
   A final build has the real relay: its first usage report comes 24 hours after the first start, at once when older data is there.
   Turn the switch off before a test, or install with `/MERGETASKS="!usage"`.
   **A first release:** one app alone, the README's download link and the site page only after its download was looked at (before that they answer 404), then the next app. The CHANGELOG
   section starts with what the app does. The tool adds the install part (what Windows shows, how to check the checksum) to the notes.
   **Something is wrong with a public version:** `scripts/win-release <repo> --take-back <version>` makes the release a draft again. The feed
   and the download links then show the version before, or 404. Installed copies keep running, are offered nothing and never go
   back by themselves: only a version with a higher number reaches them, so build the fix (or the old code) as one. Tell the site.
5. `release-state.sh <repo>` again: it downloads the public release and checks both signatures. Then the issues (G17b).

- **It refuses:** a repo that is not `roypadina/<App>-Windows`, a version with an ending or not above the live feed, a build of
  another commit, key or feed, a setup or feed that is unsigned or was changed, work that is not on main, a second run beside it,
  and a feed address that does not say the same as GitHub's releases. Nothing from an earlier run is reused.
- **The key** is not the Mac apps' key: Keychain account `padina-windows`, public half and backup state in
  `references/windows-update-key.json`. A release build gets the public half from the repo's Actions variable
  `WINDOWS_UPDATE_PUBLIC_KEY`; a new Windows repo needs it too. `sign_update` asks for the Keychain once: only the user answers. The user saves the key with
  `scripts/win-key-backup` in their own terminal; until then `win-release` refuses to build. It never uses the sign-in that `bw` has
  on this Mac (that can be a work account): the user signs in to the account they want, in a folder that is deleted at the end.
  `--by-hand` when `bw` cannot sign in there (passkey or security key as second step).
- **Never set GitHub's pre-release mark:** `releases/latest/download/` skips those, no app would find the update.
- **Tests:** `scripts/win-release-selftest.py`. Dry run on the kit's sample with a throwaway key: start `windows-kit.yml` in
  PadinaDesignSystem by hand with the test's public key, then
  `win-release <kit clone> --sample --test-key <file> --test-public-key <key> --run <run id>`.
- The kit itself (updater, setup, shared CI): `windows/KIT.md` in PadinaDesignSystem.

## Sparkle updates

In-app update check + prompt (Sparkle 2) — template: Agents Monitor commit "Add Sparkle in-app updates".
- **One EdDSA key for every app**: login Keychain item "Private key for signing Sparkle updates"
  (made by `generate_keys`). Public key `qq4oZAVmJanKJ1bTAzGSO94WWX6cx+/5kCjBZxJXEm0=` → `SUPublicEDKey`.
  Each Sparkle tool (`generate_appcast`, `sign_update`) asks for Keychain access once: Roy types the
  login password + **Always Allow**; a background build blocks until he does. Tools come with the
  package: `build/SourcePackages/artifacts/sparkle/Sparkle/bin/` (no install).
- **Add to an app**: Sparkle SPM package; `SUFeedURL` = `https://github.com/roypadina/<Repo>/releases/latest/download/appcast.xml`
  (no commit per release), `SUPublicEDKey`, `SUEnableAutomaticChecks` true; one `SPUStandardUpdaterController`
  started at launch + a "Check for Updates…" button; build script re-signs Sparkle inside-out
  (XPCs, `Updater.app`, `Autoupdate`, framework) and runs `generate_appcast --embed-release-notes`;
  entitlement `com.apple.security.cs.disable-library-validation` (self-signed + hardened runtime has no
  Team ID, so library validation refuses Sparkle.framework); cask `auto_updates true`.
- **Build-script musts** (review of Agents Monitor 1.9.0): `rm -f build/appcast.xml` before
  `generate_appcast` (it merges into a leftover file — a stale signed item shipped otherwise); run it only
  when `generate_keys -p` equals the app's `SUPublicEDKey` (another key = a feed every copy refuses);
  `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` in Release (Xcode injects `get-task-allow` outside archives,
  which with hardened runtime lets any user process attach and read memory).
- **Menu-bar (LSUIElement) apps**: a scheduled update alert opens behind other windows with no Dock icon.
  Give the controller a `SPUStandardUserDriverDelegate` (`supportsGentleScheduledUpdateReminders` true;
  `standardUserDriverWillHandleShowingUpdate` → `.regular` + `NSApp.activate()`;
  `standardUserDriverWillFinishUpdateSession` → back to `.accessory` when no other window is open).
- **Never drop `SUPublicEDKey` or change the signing identity** once shipped — Sparkle refuses key
  removal, and a keyless old copy (MaccyPlus ≤ 2.10.1) only accepts an update whose code signature matches.
- **rpath**: the binary needs `@executable_path/../Frameworks` — Xcode projects scaffolded without
  frameworks lack it (`LD_RUNPATH_SEARCH_PATHS = $(inherited) @executable_path/../Frameworks` in the
  xcconfig); SwiftPM-built apps copy `Sparkle.framework` into `Contents/Frameworks` and add the rpath
  themselves. Missing → dyld aborts at launch (`Library not loaded: @rpath/Sparkle.framework…`), which for
  a menu-bar app only looks like "no icon". Check `otool -l <binary> | grep -A2 LC_RPATH`, and launch the
  signed release build from `/Applications` (Roy opens it) before tagging: `vmmap <pid> | grep Sparkle`.
- **SwiftPM apps** (template: PullPing 0.6.0): `.package(url: "https://github.com/sparkle-project/Sparkle",
  from: "2.10.0")` placed *after* `products:` (manifest argument order), product on the app target only,
  `linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]`;
  the packager dittos `$(swift build … --show-bin-path)/Sparkle.framework` into `Contents/Frameworks`;
  tools live in `.build/artifacts/sparkle/Sparkle/bin`. A cask `binary` symlink to the app executable
  (CLI) keeps working: dyld resolves `@executable_path` through the symlink.
- **Never `codesign --deep --identifier <app id>`** once Sparkle is embedded: it stamps the app's identifier
  on Sparkle's helpers. Sign inside-out (`find … -depth` over frameworks/xpc/app/Autoupdate with
  `--preserve-metadata=identifier,entitlements,flags`), then the app with `--identifier`, then
  `codesign --verify --deep --strict`.
- **Apps that promised "no network"** (NtfyBar, Window Organizer, MeetAlert) ship **without**
  `SUEnableAutomaticChecks`: Sparkle asks on the second launch and contacts nothing before a yes. Rewrite
  every "no network / no update checks" claim (README, wiki Home/FAQ/Permissions, site page + apps.json).
  Other apps ship it `true`.
- **Updater start** in `applicationDidFinishLaunching`, gated on the app's test env var and
  `Bundle.main.bundleIdentifier != nil` (a bare `swift run` would show Sparkle's "Unable to Check" alert).
  An updater created inside a view (`@State`, MaccyPlus upstream) only runs while that view lives — keep
  one app-lifetime instance.
- **Swift 6 targets**: the presenter class needs `@unchecked Sendable` (no stored state) or `nonisolated`
  plus `MainActor.assumeIsolated` in the delegate methods.
- **Roy's own Mac updates silently**: `defaults write <bundle id> SUEnableAutomaticChecks -bool YES` and
  `SUAutomaticallyUpdate -bool YES` per Sparkle app (a sandboxed app's container gets it through cfprefsd).
- **Live install**: installing the release quits and relaunches Roy's running copy; § F does it without asking
  (standing OK, 2026-12-07). Every release after an app's first Sparkle one reaches the installed copy through
  Sparkle: § F path A. The first Sparkle release cannot (the installed copy has no Sparkle) → § F path B.

## Self-update

A run hit something this file did not predict — a failed command, a new per-app quirk, a step the user
had to ask for? Before reporting, patch this file (and the script, if a check was missing) in
`~/Code/Padina/padina-claude-code-plugins/finalize-app-release/`, bump `.claude-plugin/plugin.json`,
commit, push, then `claude-plugin-all marketplace update padina` and
`claude-plugin-all update finalize-app-release@padina`.
