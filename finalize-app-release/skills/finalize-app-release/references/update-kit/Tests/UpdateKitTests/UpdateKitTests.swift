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
        let now = Date(timeIntervalSinceReferenceDate: 0), day = UpdateChoice.day
        XCTAssertEqual(UpdateChoice.allCases.map { state.wake(choice: $0, now: now) }, [.now, .now, .hidden])
        state.presented(at: now)
        state.closeForVersion()
        XCTAssertEqual(UpdateChoice.allCases.map { state.wake(choice: $0, now: now) }, [.hidden, .hidden, .hidden])
        XCTAssertEqual(state.offer?.version, "2.0")  // the menu and Settings keep it

        // The next version two days later: at once, or a week after the last pop-up.
        state.offer = UpdateOffer(version: "2.1", notes: "")
        let later = now.addingTimeInterval(2 * day)
        XCTAssertEqual(UpdateChoice.allCases.map { state.wake(choice: $0, now: later) }, [.now, .at(now.addingTimeInterval(7 * day)), .hidden])
        XCTAssertEqual(state.wake(choice: .weekly, now: now.addingTimeInterval(7 * day)), .now)
        // What's New… closes the pop-up; Remind Me Later in Sparkle's window then brings it back.
        state.closeForVersion()
        state.snooze(until: later)
        XCTAssertEqual(state.wake(choice: .weekly, now: later), .now)
    }

    func testSnoozeAndOfferSurviveRelaunch() throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let tomorrow = now.addingTimeInterval(UpdateChoice.day)
        var state = UpdateNoticeState(offer: UpdateOffer(version: "2.0", notes: "Notes"))
        state.presented(at: now)
        state.snooze(until: tomorrow)
        let persisted = try JSONEncoder().encode(state)
        var restored = try JSONDecoder().decode(UpdateNoticeState.self, from: persisted)
        XCTAssertEqual(restored.offer, state.offer)
        for choice in [UpdateChoice.rightAway, .weekly] {
            XCTAssertEqual(restored.wake(choice: choice, now: now), .at(tomorrow))
            XCTAssertEqual(restored.wake(choice: choice, now: tomorrow), .now)
        }
        restored.presented(at: tomorrow)
        XCTAssertEqual(restored.wake(choice: .weekly, now: tomorrow), .at(tomorrow.addingTimeInterval(UpdateChoice.week)))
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
        var updateCheckInterval: TimeInterval = UpdateChoice.week
    }

    func testChecksAndPopUpAreSeparate() {
        let suite = "update-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = Settings()
        UpdatePreferences.setChecks(true, in: settings)
        XCTAssertTrue(settings.automaticallyChecksForUpdates)
        XCTAssertEqual(settings.updateCheckInterval, UpdateChoice.day)
        UpdatePreferences.setChecks(false, in: settings)
        XCTAssertFalse(settings.automaticallyChecksForUpdates)

        XCTAssertEqual(UpdatePreferences.choice(in: defaults, automaticInstall: false), .rightAway)
        XCTAssertEqual(UpdatePreferences.choice(in: defaults, automaticInstall: true), .never)
        func value(_ info: [String: Any] = [:]) -> String { UpdatePreferences.usageValue(info: info, defaults: defaults) }
        XCTAssertEqual(value(), "unset")
        XCTAssertEqual(value(["SUEnableAutomaticChecks": true]), "rightAway")
        XCTAssertEqual(value(["SUEnableAutomaticChecks": true, "SUAutomaticallyUpdate": true]), "never")
        for choice in UpdateChoice.allCases {
            defaults.set(choice.rawValue, forKey: UpdatePreferences.popUpKey)
            XCTAssertEqual(UpdatePreferences.choice(in: defaults, automaticInstall: true), choice)
            XCTAssertEqual(value(["SUEnableAutomaticChecks": true]), choice.rawValue)
        }
        XCTAssertEqual(value(["SUEnableAutomaticChecks": false]), "off")
    }

    func testObserverReportsTheStoredVersionAndLaterDate() throws {
        let suite = "update-observer-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = UpdateNoticeState(offer: UpdateOffer(version: "3.1", notes: "Example"))
        defaults.set(try JSONEncoder().encode(state), forKey: "updates.notice")
        let notice = UpdateNotice(name: "Example", theme: .init(),
                                  releaseNotes: URL(string: "https://example.com")!, defaults: defaults)
        var versions: [String] = []
        var events: [UpdateNotice.Event] = []
        notice.observer = { version, event in
            versions.append(version)
            events.append(event)
        }
        let earliest = Date().addingTimeInterval(UpdateChoice.day)
        notice.snooze(for: UpdateChoice.day)
        let latest = Date().addingTimeInterval(UpdateChoice.day)
        notice.dismiss()
        notice.showWhatsNew()  // Without an updater, nothing opened.
        XCTAssertEqual(versions, ["3.1", "3.1"])
        XCTAssertEqual(events.count, 2)
        guard case .later(let until) = events.first else { return XCTFail("Expected Later") }
        XCTAssertGreaterThanOrEqual(until, earliest)
        XCTAssertLessThanOrEqual(until, latest)
        XCTAssertEqual(events.last, .closed)
        notice.observer = nil
        notice.dismiss()
        XCTAssertEqual(events.count, 2)
    }

    func testSparkleDelegateSelectors() {
        let notice = UpdateNotice(name: "Example", theme: .init(), releaseNotes: URL(string: "https://example.com")!)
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
        let content = makeUpdateCard(name: "Example", icon: nil, version: "2.0", count: 1, automaticInstall: false,
                                     showWhatsNew: {}, openReleaseNotes: {}, snooze: { _ in })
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
