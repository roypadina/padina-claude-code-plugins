# UpdateKit 1.0.0

Update scheduling, a small update pop-up, and an Updates settings group for apps that use Sparkle. Apps vendor the Swift files. The package builds and tests them on macOS 14 and later, with Sparkle 2.9 or later and PadinaDesignSystem 0.1.6 through 0.2.0.

## Adopt

1. Copy `Changelog.swift`, `UpdateChoice.swift`, `UpdateNotice.swift` and `UpdateNoticePanel.swift` unchanged into the app target. If it uses GuideKit, upgrade to GuideKit 1.2.0 and share the one `Changelog.swift`. Link the app's existing Sparkle and PadinaDesignSystem dependencies.
2. Keep one `UpdateNotice` for the life of the app. Supply its name, theme, optional `PDIcon`, and existing busy and presentation hooks. At the `attachPopupMove` closure, attach popup-kit's mover to the supplied panel and hosting view. The frame starts at the top-right of the main screen, with the card inset horizontally by `PDNoticeStyle.island.inset` and its top at the hosting view's top. Start a new drag anchor for each panel.
3. Bind the controller's updater with `notice.bind(controller.updater)` after configuring Sparkle. Use the kit as the updater and standard user-driver delegate if the app has no delegate logic. Otherwise forward the following callbacks from the existing delegates. The first callback must propagate the thrown error.

   | Callback | Forwarding |
   |---|---|
   | `updater(_:shouldProceedWithUpdate:updateCheck:)` | `try notice.updater(updater, shouldProceedWithUpdate: item, updateCheck: updateCheck)` |
   | `updaterDidNotFindUpdate(_:error:)` | `notice.updaterDidNotFindUpdate(updater, error: error)` |
   | `updater(_:didFinishUpdateCycleFor:error:)` | `notice.updater(updater, didFinishUpdateCycleFor: updateCheck, error: error)` |
   | `updater(_:userDidMake:forUpdate:state:)` | `notice.updater(updater, userDidMake: choice, forUpdate: item, state: state)` |
   | `standardUserDriverWillHandleShowingUpdate(_:forUpdate:state:)` | `notice.standardUserDriverWillHandleShowingUpdate(handle, forUpdate: item, state: state)` |
   | `standardUserDriverWillShowReleaseNotesText(_:forUpdate:withBundleDisplayVersion:bundleVersion:)` | Return the kit method's result, or the app's existing formatting when it returns nil. |

   Use Sparkle's normal startup and permission prompt. Remove any `standardUserDriverShouldHandleShowingScheduledUpdate` interception. Leave Sparkle's preference keys and Info.plist defaults in place for existing users.
4. Place `UpdateSettingsGroup(notice: notice)` on the app's settings page and apply the app's `pdTheme` environment. Wire the existing Check for Updates menu item to `notice.checkForUpdates()`, and offer “What's New and Install…” via `notice.showWhatsNew()` when `notice.offeredVersion` is set. Use `notice.canCheck` for the actions' enabled state. If the app offers Later and Close in the status menu as well, use `notice.snooze(for: UpdateChoice.day)`, `notice.snooze(for: UpdateChoice.week)` and `notice.dismiss()`.
5. Embed Markdown in the appcast description (`sparkle:descriptionFormat="markdown"`), starting with the offered version's `## [X.Y.Z]` heading and including all older version sections. The notes in Sparkle's window show the versions newer than the running version, through the offered version. Legacy descriptions are read in full. Include the changelog in the app bundle if it also uses GuideKit.

## What stays in the app's Updates.swift

- Creating, starting and retaining the Sparkle controller, the app's delegate, and the kit instance. Keep any feed selection, appcast parameters, version display logic and menu wiring.
- Supplying the app name, theme, icon, and `isBusy`, `makeWay`, and `present` hooks. The pop-up uses non-activating presentation. Keep any app-specific delayed relaunch behaviour.
- Keeping the app's existing interaction when Sparkle presents a real window, including closing menu popovers, making way for the update window, and showing and restoring the Dock icon. Use the `userCheck` hook if the app needs an existing entry point for a user-initiated check.
- Supplying the `PopupMove` attachment for the update pop-up and retaining the mover for that panel's lifetime.

## Behaviour

- Right away checks daily. Once a week checks every seven days. Quietly checks daily and shows an offer in the menu and Settings. Its optional switch shows the pop-up once per version. Never check switches off scheduled checks and keeps the manual action.
- Opening Settings only reads Sparkle's settings. Selecting a choice writes the check settings. Selecting Quietly turns off automatic downloads, and later changes made in Sparkle's own window are respected.
- With automatic installation on, Sparkle handles the download and installation. The kit shows the automatic-install caption while that setting is on and leaves resumed, downloaded updates to Sparkle.
- With automatic installation off, the kit records a scheduled offer and declines it before Sparkle shows a window. Sparkle ends the session and schedules its next check. What's New starts a user check so it can pick up a newer offer. Sparkle may resume a previously downloaded update.
- Tomorrow and In a week keep a separate reminder deadline across quits. A successful check with no update, skipping the version in Sparkle, or running the offered version clears the offer. A network error keeps it.

Run `swift test` and `swift test -Xswiftc -swift-version -Xswiftc 6`. Set `RENDER_KIT=/path/to/renders` to render the pop-up and Settings without showing a window.
