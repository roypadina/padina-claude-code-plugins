# GuideKit 1.2.0 — Welcome Guide + What's New for menu-bar apps

A paged guide for new users (`tour`) and version-stamped What's New pages for upgraders (`news`), vendored into each
app as plain source. Three kit files are copied byte-for-byte, one content file is the app's own. The window draws in the
shared look, so the app needs PadinaDesignSystem and gives its theme as `GuideApp.theme` (since 1.1.5).

| File | In the app | Rule |
|---|---|---|
| `Sources/GuideKit/Changelog.swift` | app target | identical to UpdateKit's copy; vendor it once |
| `Sources/GuideKit/GuideState.swift` | app target | identical everywhere (`cmp` drift check), pure Foundation |
| `Sources/GuideKit/GuideWindow.swift` | app target | identical everywhere; names only kit types, the shared look + the app's `GuideApp`, `GuideArt`, `GuidePicture` |
| `Sources/GuideKit/GuideContent.swift` | app target | template: copy once, then the app owns it (adapter, pages, pictures) |
| `Tests/GuideKitTests/GuideStateTests.swift` | a test target that can `@testable import` the app | identical except the import line |
| `Tests/GuideKitTests/GuideTests.swift` | same | identical except the import line |
| `Tests/GuideKitTests/GuideContentTests.swift` | same | template: fix the import and the source path |

Builds and tests by itself: `swift test` (Swift 5 mode) and `swift test -Xswiftc -swift-version -Xswiftc 6`.
Apps without a test target (`swiftc` builds) rely on this run, which is valid because their kit files are identical.

## Adopt in 7 steps

1. Copy `Changelog.swift`, `GuideState.swift` and `GuideWindow.swift` into the app target unchanged. Copy `GuideContent.swift` beside them and fill in `GuideApp`
   (name, theme, release-notes URL, version, `isBusy`, `present`), the tour pages and their `GuidePicture` views (the app's
   real views with made-up, fixed data). Released apps start `news` with the adoption page
   `GuidePage(news: "guide", …, title: "New: the <App> Guide", …, guide: "<first tour id>")`.
   Kit in a library module (Swift package target) and menus in the app target: add a small public bridge in the
   module (`public enum AppGuide { public static func showTour() … }`); the kit types stay internal.
2. In `applicationDidFinishLaunching`, after Welcome was decided, never in test runs:
   `GuideLauncher.start(existingInstall: <the app's "ran before" flag, read before the app writes it>, quietLaunch: GuideLauncher.launchedAtLogin)`.
   Apps started by their own LaunchAgent pass their own quiet-launch signal. In `applicationShouldHandleReopen`:
   `GuideLauncher.userOpenedApp()`.
3. Menus: Help › `<App> Guide` → `GuideWindow.showTour()`; Help › `What's New in <App>` (only when
   `GuideLauncher.hasNews`) → `GuideWindow.showNews()`; the same item in the status menu with
   `NSMenuItemBadge(string: "New")` while `GuideLauncher.hasPendingNews`; ⌥ item "Show All What's New Pages" →
   `GuideWindow.showAllNews()`. Never a tooltip on the status item.
4. Settings › General: a Guide button (What's New after updates is always on: no switch, since 1.1.4).
5. SupportPrompt guard: add `!GuideWindow.isShowing, !GuideLauncher.quietForSupport(now: now)` (quiet for a day after
   the guide opened by itself; apps run for weeks and the usual relaunch is the update that opens What's New).
6. Include `CHANGELOG.md` in Copy Bundle Resources. For a shell build, copy it to `Contents/Resources/CHANGELOG.md`.
   Upgrading an existing guide only requires replacing the kit files, adding the changelog source and resource, and updating the kit tests. The app's `GuideContent.swift` stays as it is.
7. Tests: the three test files; render every tour and news page light + dark into
   `$RENDER_GUIDE` (default `$TMPDIR/guide-renders/<App>`) with the app's offscreen render harness.

## Content rules (short)

- Each page opens with its list label, id and stamps on one line: `GuidePage(news: "x", introduced: "NEXT",` —
  `release-state.sh` greps it. `reviewedFor = "X.Y.Z"` on its own line.
- Unreleased pages are stamped `"NEXT"`; Step 2 of the release replaces them with the version.
- Title ≤ 40 chars, sentence case, no full stop, never "New:" (except the adoption page). Text ≤ 240 chars, ≤ 3
  sentences, second person, present tense, no "we", no "!", no version numbers. `changed` ≤ 90 chars.
- One page per feature; a later change sets `updated` + `changed`; a page that became untrue is edited or deleted.
- `news` ≤ 12 pages; prune the oldest (never the `fixes` page).
- **Fixes page** (Roy, 2026-12-15): every release whose CHANGELOG has `### Fixed` lines a user can notice lists them
  on ONE rolling news page, id `fixes`, last in `news` (same-version pages show in source order):
  `GuidePage(news: "fixes", introduced: "NEXT",` the first time, then `updated: "NEXT", changed: "Lists the fixes in
  this update"` with `text` rewritten to the new fixes. Title `Fixes in this update`; text = the fixes in plain words,
  what now works, not what was broken (`Windows you open from the list now close it right away.`), same copy limits;
  more fixes than fit → the most noticeable ones plus `All Release Notes has the rest.`; art = an existing `GuideArt`
  case showing the fixed area. A page already stamped `NEXT` gets the next fixes added, not replaced. Internal-only
  fixes (CI, tests, logs nobody sees) are skipped; a release whose fixes are all internal sets
  `static let fixesReviewedFor = "X.Y.Z"` in `GuideApp`. A patch release with only fixes still gets the page.
  The Ko-fi / support card is never listed, on this page or any other (finalize-app-release § B3).

## Other languages (since 1.1.6)

The kit looks every text it shows up in the app's own `Localizable` table: its buttons, badges and titles (`String(localized:)`), and the
page texts of `GuideContent.swift`, which stay plain English literals there. An app without a catalog shows exactly the English of the code
and changes nothing. An app that wants a language adds a string catalog; the compiler can't extract the page texts, so its catalog tool
reads them from `GuideContent.swift` (example: NtfyBar's `Scripts/l10n.py`).

## Behaviour (what users see)

- Fresh install: the tour once, after Welcome. Existing install adopting the kit: What's New with "New: the <App> Guide".
- Update with pages: What's New 3 s after a launch the user made; a login-item launch opens nothing and the menus show
  a "New" badge. Waits while Welcome, the Ko-fi card, a Sparkle window or the app's own busy state is up.
- Two or more releases since the last version the user saw, with changelog entries: a scrollable summary comes
  first, newest release first, followed by the five newest pictures covered by the summary and any pictures from
  versions absent from the changelog. The summary can stand on its own and counts as one page.
- With one release, version `0` as the last seen version, or a missing changelog, the picture pages work as before.
- One release without a page shows nothing and does not count as seen, so the next release lists both.
- Help › What's New shows pending news or reopens the last batch, up to the running version.
- Skip, Esc, ✕ or ⌘W mark the displayed news batch as seen. A tour opened by hand and closing at quit leave pending news for later.
- What's New after updates is always on; there is no Settings switch (removed in 1.1.4; a stored `guide.autoShowNews = false` is ignored).
- State: six `UserDefaults` keys `guide.*` owned by the kit (`guide.autoOpenedAt` since 1.1.3: the support card's quiet day survives a relaunch).

Run the summary snapshots with `RENDER_KIT=/path/to/renders swift test`. The tests host views offscreen.
