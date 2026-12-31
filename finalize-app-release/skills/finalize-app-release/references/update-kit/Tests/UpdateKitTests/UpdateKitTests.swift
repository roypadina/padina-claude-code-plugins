import Sparkle
import XCTest
@testable import UpdateKit

final class UpdateKitTests: XCTestCase {
    func testChangelog() {
        let log = Changelog("""
        # Changelog

        ## [Unreleased]
        - Work in progress.

        ## [1.10.0] - 2026-01-02
        ### Fixed
        - A fix.

        ## [1.10] - 2026-01-01
        - Duplicate.

        ## Development log
        - Internal changes.

        ## [1.9]
        - Old.

        ## [1.11]
        - Future.

        [Unreleased]: https://example.com/compare
        [1.11]: https://example.com/releases
        """)
        let newer = log.sections(newerThan: "1.9.0", upTo: "1.10-beta.1")
        XCTAssertEqual(newer, [ChangelogSection(version: "1.10.0", date: "2026-01-02", body: "### Fixed\n- A fix.")])
        XCTAssertEqual(log.releases.map(\.version), ["1.11", "1.10.0", "1.9"])
        XCTAssertEqual(Changelog("### Changed\r\n\r\n- Legacy notes.").sections(newerThan: "1.0", upTo: "1.1"),
                       [ChangelogSection(version: "1.1", date: nil, body: "### Changed\n\n- Legacy notes.")])
        XCTAssertEqual(Changelog("## [Unreleased]\n- A draft.").sections(newerThan: "1.0", upTo: "1.1"), [])
    }

    func testSparkleNotesIncludeEveryInterveningVersion() {
        let feed = "## [2.0]\n- Newest\n\n## [1.9]\n- Another **change**\n\n## [1.0]\n- Installed"
        let notes = UpdateNotice.releaseNotes(feed, newerThan: "1.0", upTo: "2.0")?.string
        XCTAssertEqual(notes, "2.0\n• Newest\n\n1.9\n• Another change")
        XCTAssertNil(UpdateNotice.releaseNotes("Old notes", newerThan: "1.0", upTo: "2.0"))
        XCTAssertEqual(UpdateNotice.releaseNotes("## [Unreleased]\n- Draft", newerThan: "1.0", upTo: "2.0")?.string, "")
    }

    func testSharedSourceMatchesGuideKit() throws {
        let references = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let guide = try Data(contentsOf: references.appendingPathComponent("guide-kit/Sources/GuideKit/Changelog.swift"))
        let update = try Data(contentsOf: references.appendingPathComponent("update-kit/Sources/UpdateKit/Changelog.swift"))
        XCTAssertEqual(guide, update)
        let popup = try Data(contentsOf: references.appendingPathComponent("popup-kit/Sources/PopupKit/PopupMove.swift"))
        XCTAssertEqual(popup, try Data(contentsOf: references.appendingPathComponent("update-kit/Sources/UpdateKit/PopupMove.swift")))
    }

    func testWakeForEachChoice() {
        var state = UpdateNoticeState(offer: UpdateOffer(version: "2.0", notes: "Notes"))
        let now = Date(timeIntervalSinceReferenceDate: 0)
        for choice in UpdateChoice.allCases {
            let expected: UpdateNoticeState.Wake = choice == .rightAway || choice == .weekly ? .now : .hidden
            XCTAssertEqual(state.wake(choice: choice, quietPopUp: false, automaticInstall: false, now: now), expected)
            XCTAssertEqual(state.wake(choice: choice, quietPopUp: true, automaticInstall: true, now: now), .hidden)
        }
        XCTAssertEqual(state.wake(choice: .quiet, quietPopUp: true, automaticInstall: false, now: now), .now)
        state.presented()
        XCTAssertEqual(state.wake(choice: .quiet, quietPopUp: true, automaticInstall: false, now: now), .hidden)
        state.offer = UpdateOffer(version: "2.1", notes: "")
        XCTAssertEqual(state.wake(choice: .quiet, quietPopUp: true, automaticInstall: false, now: now), .now)
        state.closeForVersion()
        XCTAssertEqual(state.wake(choice: .weekly, quietPopUp: false, automaticInstall: false, now: now), .hidden)
        XCTAssertEqual(state.offer?.version, "2.1")
        // What's New… closes the pop-up; Remind Me Later in Sparkle's window then brings it back.
        state.snooze(until: now)
        XCTAssertEqual(state.wake(choice: .weekly, quietPopUp: false, automaticInstall: false, now: now), .now)
    }

    func testSnoozeAndOfferSurviveRelaunch() throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let tomorrow = now.addingTimeInterval(UpdateChoice.day)
        var state = UpdateNoticeState(offer: UpdateOffer(version: "2.0", notes: "Notes"))
        state.presented()
        state.snooze(until: tomorrow)
        let persisted = try JSONEncoder().encode(state)
        var restored = try JSONDecoder().decode(UpdateNoticeState.self, from: persisted)
        XCTAssertEqual(restored.offer, state.offer)
        for choice in [UpdateChoice.weekly, .quiet] {
            XCTAssertEqual(restored.wake(choice: choice, quietPopUp: true, automaticInstall: false, now: now), .at(tomorrow))
            XCTAssertEqual(restored.wake(choice: choice, quietPopUp: true, automaticInstall: false, now: tomorrow), .now)
        }
        restored.presented()
        XCTAssertEqual(restored.wake(choice: .quiet, quietPopUp: true, automaticInstall: false, now: tomorrow), .hidden)
        restored.removeInstalled(running: "1.9")
        XCTAssertNotNil(restored.offer)
        restored.removeInstalled(running: "2.0.0")
        XCTAssertNil(restored.offer)
        state.clear(through: "1.9")
        XCTAssertNotNil(state.offer)
        state.clear(through: "2.0")
        XCTAssertNil(state.offer)
    }
}

@MainActor
final class UpdatePreferencesTests: XCTestCase {
    private final class Settings: UpdateCheckSettings {
        var automaticallyChecksForUpdates = false
        var updateCheckInterval: TimeInterval = UpdateChoice.day
        var automaticallyDownloadsUpdates = true
    }

    func testReadAndApplySparkleSettings() {
        let suite = "update-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = Settings()
        func choice() -> UpdateChoice { UpdatePreferences.choice(in: settings, defaults: defaults, bundle: .main) }

        XCTAssertEqual(choice(), .rightAway)
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
        XCTAssertFalse(settings.automaticallyChecksForUpdates)
        defaults.set(false, forKey: "SUEnableAutomaticChecks")
        XCTAssertEqual(choice(), .never)
        settings.updateCheckInterval = 0
        defaults.removeObject(forKey: "SUEnableAutomaticChecks")
        XCTAssertEqual(choice(), .never)
        defaults.set(false, forKey: "SUEnableAutomaticChecks")

        for value in [UpdateChoice.rightAway, .weekly, .quiet, .never] {
            settings.automaticallyDownloadsUpdates = true
            value.apply(to: settings, defaults: defaults)
            XCTAssertEqual(choice(), value)
            XCTAssertEqual(settings.automaticallyChecksForUpdates, value != .never)
            XCTAssertEqual(settings.updateCheckInterval, value == .weekly ? UpdateChoice.week : UpdateChoice.day)
            XCTAssertEqual(settings.automaticallyDownloadsUpdates, value != .quiet)
        }
        XCTAssertFalse(defaults.bool(forKey: UpdatePreferences.quietPopUpKey))

        let usage = UserDefaults(suiteName: suite + "-usage")!
        defer { usage.removePersistentDomain(forName: suite + "-usage") }
        func value(_ info: [String: Any] = [:]) -> String { UpdatePreferences.usageValue(info: info, defaults: usage) }
        XCTAssertEqual(value(), "unset")
        XCTAssertEqual(value(["SUEnableAutomaticChecks": true]), "rightAway")
        usage.set(true, forKey: "SUEnableAutomaticChecks")
        usage.set(UpdateChoice.week, forKey: "SUScheduledCheckInterval")
        XCTAssertEqual(value(), "weekly")
        usage.set(true, forKey: UpdatePreferences.quietKey)
        XCTAssertEqual(value(), "quiet")
        usage.set(false, forKey: "SUEnableAutomaticChecks")
        XCTAssertEqual(value(), "never")
    }

    func testSparkleDelegateSelectors() {
        let notice = UpdateNotice(name: "Example", theme: .init())
        for selector in [
            "updater:shouldProceedWithUpdate:updateCheck:error:",
            "updaterDidNotFindUpdate:error:",
            "updater:userDidMakeChoice:forUpdate:state:",
            "updater:didFinishUpdateCycleForUpdateCheck:error:",
            "standardUserDriverWillHandleShowingUpdate:forUpdate:state:",
            "standardUserDriverWillShowReleaseNotesText:forUpdate:withBundleDisplayVersion:bundleVersion:"
        ] {
            XCTAssertTrue(notice.responds(to: NSSelectorFromString(selector)), selector)
        }
    }
}

@MainActor
final class UpdateNoticePanelTests: XCTestCase {
    func testPopUpFollowsADrag() {
        var closed = 0
        let content = makeUpdateCard(name: "Example", icon: nil, version: "2.0", count: 1, showWhatsNew: {}, snooze: { _ in })
        let panel = UpdateNoticePanel(content: content, theme: .init(), visibleFrame: NSScreen.main?.visibleFrame ?? .zero, dismiss: { closed += 1 })
        let start = panel.frame.origin
        func send(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
            panel.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x - panel.frame.minX, y: y - panel.frame.minY), modifierFlags: [], timestamp: 0,
                                               windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
        let x = panel.frame.midX, y = panel.frame.maxY - 40
        send(.leftMouseDown, x, y)
        send(.leftMouseDragged, x - 60, y - 90)
        send(.leftMouseUp, x - 60, y - 90)
        XCTAssertEqual(panel.frame.origin.x, start.x - 60, accuracy: 1)
        XCTAssertEqual(panel.frame.origin.y, start.y - 90, accuracy: 1)
        XCTAssertEqual(closed, 0)
        let dragged = panel.frame
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        XCTAssertEqual(panel.frame, dragged)
        panel.hide()
    }
}
