# finalize-app-release

One skill that runs the end-of-dev release checklist for my Mac apps (LanGuard, MaccyPlus, VaultBar,
Window Organizer, SmartHiddenBar, MeetAlert, Agents Monitor, agentctl, claude-jam — and the next one),
so nothing gets missed when a version ships — and the same pass for a plugin change in this
marketplace.

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install finalize-app-release@padina
```

## The problem

Shipping a small Mac app is twenty little steps across four repos: the version, the CHANGELOG, the
README, the wiki, Ko-fi links, the GitHub release and its zip, the Homebrew cask, the tap's README,
pushing it all, and upgrading the copy you actually run. Each one is easy. One of them is always
forgotten — and a tap push that silently failed still upgrades your own Mac, so you never notice.

## What you get

- **`/finalize-app-release [app] [recheck]`** — run it at the end of a session. Claude also offers it
  on its own when work on one of these apps wraps up ("release", "ship it", "push all", a version
  bump, a release build).
- **A state script** (`scripts/release-state.sh`) that checks the mechanical part in about ten
  seconds and prints `OK` / `GAP` / `WARN` lines: version source vs tag vs GitHub release vs cask, the
  release asset name and sha256 vs the cask, tap and wiki pushed **to the server** (not just a local
  ref), tap README row and tap CHANGELOG line, CHANGELOG/appcast top entry and an entry for the
  latest tag, non-empty release notes with the SHA-256 line, README install line, README, wiki and site
  screenshots that are transparent (their text vanishes in GitHub dark mode; `WARN` with a dark preview
  image to look at; needs `ffmpeg` + `dwebp`), the demo (README GIF + `docs/demo/render.sh`, UI commits since its
  last render, the site's `demo` field, video and poster, orphan gif/mp4/webp/png in the repo and on the site), Ko-fi in the README,
  `FUNDING.yml`, wiki and app, stale mentions of the previous version, the support popup (below), and the
  installed copy in `/Applications` (version, quarantine, running from where), and that the app's entry on my
  marketing site (`roypadina-apps/data/apps.json`, override `SITE_WORK`) is not behind the latest tag
  (skipped for apps not on the site or when the site repo is absent), and that the live app page's
  "What's new" (built from `CHANGELOG.md`) shows the latest tag.
- **Windows apps** (`<App>-Windows` repos): `scripts/win-release` has CI build the setup, signs it on this Mac, makes the
  signed feed, checks everything as an installed app would, and publishes only with `--publish`. It refuses anything that is not
  a Windows app's repo. The state script has its own checks for such a repo.
- **Which changes go into the Windows version** — for the apps in `references/windows-apps.txt`, each release first lists the Mac
  changes nobody decided on and asks you about them in one go: now, later or not for Windows. The answers are kept in
  `MAC-CHANGES.md` of the Windows repo; "later" lines are shown and never block a release.
- **Issues** — a release closes the issues it handled. The state script lists every open issue that you, your tools or your tests
  opened, with a note when one is older than the newest release. Issues from other people are listed apart and stay your decision.
- **Release size** — before the bump it reads the diff since the last tag and the app's QA history (kept by
  `padina-qa`). Commits no QA round covered go through `padina-qa` first (it sizes the QA itself). A small patch
  release (only fixes, a small diff, no risky code, no docs or media change) drops the heavy steps: the Opus tip
  review, the release review agent (a short self-check instead), demo re-render and site prose. CHANGELOG, signed
  build, release notes, tap, Sparkle feed, site version and the local install always run. Each release, and each
  shipped bug it fixes, is appended to the app's QA history, so the next QA of that area goes one level deeper.
- **Usage-data settings** — for apps that send the anonymous daily usage report, every setting added or changed in
  a version must be in its settings snapshot (booleans, choices and count ranges only, never free text, names, paths,
  URLs or ids), on the relay's allow-list and in the README Privacy text. The state script `GAP`s on a snapshot key the
  relay would reject (it drops the whole report) and `WARN`s when new settings UI arrived but the snapshot did not
  change. Apps without usage code are skipped. Cheap enough to run on small releases too.
- **Sparkle in-app updates** — the recipe for adding Sparkle to an app (one shared EdDSA key, feed = the latest
  release's `appcast.xml`, cask `auto_updates true`); the state script flags a missing feed asset or an unsigned item.
  A Sparkle app's local install goes through its own updater (you click Check for Updates → Install Update,
  or Claude runs it with your OK), not `brew upgrade`; brew stays for apps without Sparkle and CLIs.
  A local pending build (`pending-release`, build `<last build>.<N>`) is replaced by the release, then its branch is reset.
- **Support card** — the in-app Ko-fi tip card is never announced (CHANGELOG, release notes, What's New, site), and
  never causes a release. Per version the releasing session only checks that the card says nothing the version made
  wrong; its wording changes only with your OK.
- **Demo lifecycle** — every public app gets a looping "how it works" GIF (README) and MP4 (site), rendered
  offscreen from the app's real views with a bundled kit (`references/demo.md`, `references/demo-kit/`). A new app gets
  one, a UI change re-renders it for README and site together, a removed feature or replaced clip leaves no orphan files.
- **Updates and pop-ups** — UpdateKit (`references/update-kit`): a small pop-up about a new version, a setting for when it
  comes, and a found version that always shows in the menu and Settings. PopupKit (`references/popup-kit`): drag a pop-up
  from anywhere on its card. Both are plain vendored Swift with tests.
- **Notification history** — HistoryKit (`references/history-kit`): every step of each notification, its own buttons still
  working, kept for the number of days the user picks. The state script WARNs on kit drift.
- **One release a week per app** — Step 1 warns while the last release is younger than 7 days; `FAR_URGENT="<why>"` is for urgent fixes.
- **Guide + What's New** — the GuideKit kit (`references/guide-kit`, plain vendored Swift, tests in Swift 5 and 6
  mode): a paged in-app tour for new users and version-stamped What's New pages for upgraders, one window, Skip on
  every page, quiet on login launches. The state script GAPs on leftover `NEXT` stamps, stamps above the version,
  pages changed since the last tag with a stale stamp, a CHANGELOG `Added`/`Changed` without a page, a CHANGELOG
  `Fixed` not listed on the rolling `fixes` What's New page, and WARNs on kit drift. The `/finalize-app-release:guide-page` skill drafts pages from the CHANGELOG and adopts the kit in a new app.
- **Review gate** — before anything public, one `fable` reviewer checks the whole diff (code, CHANGELOG, notes, README,
  wiki, images and demo, site files) for correctness, look, privacy, links and version consistency; only `APPROVE` unlocks the push.
- **The checklist** Claude works through for the gaps: docs, Ko-fi and About window, release, tap,
  marketing-site data, local install, memory note, cleanup, report.
- **"Already done" memory** — after a clean run the script stamps the state
  (`~/.local/state/finalize-app-release/`). Next time, if the repo, wiki and tap haven't changed, it
  says so and skips the review. `recheck` forces a full pass.
- **Plugin marketplace mode** — run on this marketplace repo, the script checks each plugin instead:
  commits after its last version bump, its CHANGELOG line, README row and section, wiki page, Home row
  and sidebar link, the wiki push, and an older installed copy in any Claude config dir
  (`FAR_CLAUDE_DIRS`, default `~/.claude ~/.claude-work2 ~/.claude3`). It prints the site card's text
  for review. The skill's checklist adds the push, CI and the install on every profile.
- **A first-publish guide** for a new public app: privacy triple check, community files, branch
  protection, icons, About window with Ko-fi, wiki, first cask.

Public steps (push, tag, release, tap) run only when you asked for a release in that session;
anything net-new (going public, a new cask) always asks first.

## Requirements

macOS, `git`, the GitHub CLI `gh` logged in as the repo owner, Homebrew, and the tap checked out at
`~/Code/Padina/homebrew-tap` (override with `TAP_WORK`). Optional: `ffmpeg` and `webp` (`dwebp`) for the
screenshot check and demo renders (`brew install ffmpeg webp`); without them that check is skipped. It is written for my own repos and accounts —
fork it and change `OWNER` in the script and the account details in `SKILL.md` to use it for yours.
