# UpdateKit 1.0.0

Update scheduling, a small update pop-up, and an Updates settings group for apps that use Sparkle. Apps vendor the Swift files. The package builds and tests them on macOS 14 and later, with Sparkle 2.9 or later and PadinaDesignSystem 0.1.6 through 0.2.0.

## Adopt

1. Copy `Changelog.swift`, `PopupMove.swift`, `UpdateChoice.swift`, `UpdateNotice.swift` and `UpdateNoticePanel.swift` unchanged into the app target. If it uses GuideKit, upgrade to GuideKit 1.2.0 and share the one `Changelog.swift`; `PopupMove.swift` is popup-kit's file, one copy per app. Link the app's existing Sparkle and PadinaDesignSystem dependencies.
2. Keep one `UpdateNotice` for the life of the app. Supply its name, theme, optional `PDIcon`, `releaseNotes` address, and existing busy and presentation hooks. The pop-up can be dragged without any app code.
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
5. Report the choice in the anonymous usage settings, if the app has them: `"updateChecks": UpdatePreferences.usageValue(info:defaults:)`.
6. Embed Markdown in the appcast description (`sparkle:format="markdown"`), starting with the offered version's `## [X.Y.Z]` heading and including all older version sections. The notes in Sparkle's window show the versions newer than the running version, through the offered version. Legacy descriptions are read in full. Include the changelog in the app bundle if it also uses GuideKit.

An app with a notification history (`references/history-kit`) sets `notice.observer` before the updater starts: it gets the version and what happened to the pop-up (`shown`, `later(until:)`, `closed`, `openedWhatsNew`). Without it nothing changes.

## What stays in the app's Updates.swift

- Creating, starting and retaining the Sparkle controller, the app's delegate, and the kit instance. Keep any feed selection, appcast parameters, version display logic and menu wiring.
- Supplying the app name, theme, icon, and `isBusy`, `makeWay`, and `present` hooks. The pop-up uses non-activating presentation. Keep any app-specific delayed relaunch behaviour.
- Keeping the app's existing interaction when Sparkle presents a real window, including closing menu popovers, making way for the update window, and showing and restoring the Dock icon. Use the `userCheck` hook if the app needs an existing entry point for a user-initiated check.

## Behaviour

- Two settings: "Check for new versions every day" (Sparkle's own switch, daily) and "Pop-up about a new version": when it is out, once a week (at most one pop-up in seven days) or never. The second one changes only the pop-up.
- A found version always shows in Settings and in the app's menu, until it is installed or skipped, whatever the pop-up setting says and also with automatic installation on.
- Nothing chosen yet: the pop-up comes when a version is out, and never for someone whose updates install automatically. Opening Settings writes nothing.
- With automatic installation on, the kit records the offer and lets Sparkle download it and install it at quit. The pop-up then says so.
- With automatic installation off, the kit records a scheduled offer and declines it before Sparkle shows a window. Sparkle ends the session and schedules its next check. What's New starts a user check so it can pick up a newer offer. Sparkle may resume a previously downloaded update.
- What's New… opens Sparkle's window with the changes of every version newer than the running one. All Notes and All Versions… open `releaseNotes` in the browser: use the repo's CHANGELOG.md on GitHub, which has every version.
- Tomorrow and In a week keep a separate reminder deadline across quits. A successful check with no update, skipping the version in Sparkle, or running the offered version clears the offer. A network error keeps it.

Run `swift test` and `swift test -Xswiftc -swift-version -Xswiftc 6`. Set `RENDER_KIT=/path/to/renders` to render the pop-up and Settings without showing a window.
