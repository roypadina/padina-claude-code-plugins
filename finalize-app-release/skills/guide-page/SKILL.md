---
name: guide-page
description: Draft What's New and Guide pages (GuideKit) for one of roypadina's Mac apps from its CHANGELOG — proposes new page / update page / tour edit / no page per Added or Changed entry, always lists the Fixed entries on the rolling "fixes" page, writes the picked GuidePage entries with their pictures stamped NEXT, runs the guide tests and renders. Also adopts GuideKit in an app that has no guide yet. Use for "/guide-page", "add a What's New page", "update the guide for this release", "adopt the guide kit in <app>", or when finalize-app-release § B4c needs pages.
argument-hint: "[app dir or name] [feature]"
---

# guide-page — What's New + Guide pages for a Padina Mac app

The kit, its rules and the adoption steps live in
[`../finalize-app-release/references/guide-kit/README.md`](../finalize-app-release/references/guide-kit/README.md).
Read it first. The app's pages live in its `GuideContent.swift` (found with `git ls-files | grep GuideContent.swift`).

## Draft pages for a release

1. Read `CHANGELOG.md` `## [Unreleased]` (or the top entry) and `git diff v<last tag>..HEAD --stat` of the app.
   Never a page, line or `changed:` text about the Ko-fi / support card (finalize-app-release § B3); skip such bullets.
2. For each `### Added` / `### Changed` bullet, propose ONE of:
   - **new page** — `GuidePage(news: "<slug>", introduced: "NEXT", …)`, one idea per page, at most 3 per release;
   - **update page `<id>`** — the feature already has a news page: `updated: "NEXT"` + a `changed:` line (≤ 90 chars,
     starts with what is different, reads right for anyone who last saw any earlier version); rewrite `text` to the
     present state;
   - **tour page `<id>` needs an edit** — a tour page the change made untrue (stamp it `updated: "NEXT"` + `changed:`);
   - **no page** — internals, small polish. A release where nothing gets a page sets `reviewedFor = "X.Y.Z"`.
   Show the list and wait for the user's pick (offer, don't build).
2b. **Fixes — always, no pick needed.** Every `### Fixed` bullet a user can notice goes on the rolling `fixes` news
   page (kit README "Fixes page"): create it (`introduced: "NEXT"`) or re-stamp it (`updated: "NEXT"` + `changed: "Lists
   the fixes in this update"`) and rewrite `text` to these fixes in plain words; a page already at `NEXT` gets them
   added. Skip internal-only fixes; all internal → `static let fixesReviewedFor = "X.Y.Z"`. Only-fix patch releases too.
3. For each pick, write the `GuidePage` (list label, id and stamps on ONE line), a `GuideArt` case and its
   `GuidePicture` view: the app's real views with made-up, fixed, public-clean data, or a drawn mock when the real view
   reads user data. Copy rules: title ≤ 40, sentence case, no full stop, never "New:"; text ≤ 240, ≤ 3 sentences,
   second person, present tense, no "we", no "!", no version numbers; labels exactly as on screen (grep the code).
   Use the CHANGELOG bullet's first words as the page title (same feature, same name everywhere).
4. Keep `news` ≤ 12 pages: prune the oldest-stamped one when adding the 13th.
5. Run the guide content + render tests (the app's test command; app-hosted tests under a throwaway bundle id), view
   the PNGs light + dark, print their paths. Then `lsregister -u` any non-`/Applications` copy of the app the run
   registered (finalize-app-release § B4c).
6. Stamps stay `NEXT`; finalize-app-release Step 2 replaces them with the version.

## Adopt the kit in a new app

Follow the README's "Adopt in 6 steps": copy `GuideState.swift` + `GuideWindow.swift` byte-identical into the app
target, `GuideContent.swift` from the template, the three test files into a test target that can `@testable import`
the app, wire the launcher (`existingInstall` = the app's "ran before" flag read before the app writes it;
`quietLaunch` = `GuideLauncher.launchedAtLogin` or the app's LaunchAgent signal), menus (LSUIElement apps have no Help
menu: use the app's own menus, About and Settings › General), and the SupportPrompt guard
(`!GuideWindow.isShowing, !GuideLauncher.quietForSupport(now:)`). Released apps start `news` with the adoption page
"New: the <App> Guide" (`guide:` → the first tour page). Worked example: MaccyPlus 2.12.0 (`roypadina/maccyplus`,
`Maccy/GuideContent.swift`).
