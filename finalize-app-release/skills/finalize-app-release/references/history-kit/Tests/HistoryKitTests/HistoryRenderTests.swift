#if os(macOS)
import AppKit
import PadinaDesignSystem
import SwiftUI
import XCTest
@testable import HistoryKit

final class HistoryRenderTests: XCTestCase {
    @MainActor func testLiveActionsAreRevalidated() async {
        let entry = NoticeEntry(kind: "review", title: "Fictional review")
        var state = "old"
        var runs: [String] = []
        let app = NoticeHistoryApp(live: { _ in
            guard state != "removed" else { return NoticeLive(why: "The request moved on.") }
            return NoticeLive(buttons: [
                NoticeButton(id: "open", title: "Open", disabled: state == "disabled") { runs.append(state) },
                NoticeButton(id: "snooze", title: "Snooze", menu: [
                    .init(id: state, title: "An hour") { runs.append("menu \(state)") }
                ])
            ])
        })
        let previous = app.live(entry).buttons
        state = "new"
        XCTAssertTrue(app.invoke(previous[0].id, for: entry))
        XCTAssertFalse(app.invoke(previous[1].id, item: "old", for: entry))
        XCTAssertTrue(app.invoke(previous[1].id, item: "new", for: entry))
        state = "disabled"
        XCTAssertFalse(app.invoke(previous[0].id, for: entry))
        state = "removed"
        XCTAssertFalse(app.invoke(previous[0].id, for: entry))
        XCTAssertEqual(runs, ["new", "menu new"])
    }

    @MainActor func testOwnWindowClosesWithEscapeAndCommandW() async throws {
        _ = NSApplication.shared
        for close in [{ (window: NSWindow) in window.cancelOperation(nil) },
                      { window in
                          let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                                       windowNumber: window.windowNumber, context: nil, characters: "w",
                                                       charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13)
                          XCTAssertTrue(window.performKeyEquivalent(with: event!))
                      }] {
            let window = NoticeHistoryWindow(NoticeHistoryPage(feed: NoticeFeed(history: NoticeHistory(url: nil))))
            window.setFrameOrigin(NSPoint(x: -16_000, y: -16_000))
            window.orderBack(nil)
            XCTAssertTrue(window.isVisible)
            close(window)
            XCTAssertFalse(window.isVisible)
            XCTAssertEqual(window.title, "Notification History")
        }
    }

    @MainActor func testPageScrollsToTheEntryOpenedFromElsewhere() async throws {
        _ = NSApplication.shared
        let history = NoticeHistory(url: nil)
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        try history.restore((0..<500).map {
            NoticeEntry(kind: "test", title: "Example \($0)", steps: [NoticeStep(at: noon - Double($0), what: .shown, who: .app)])
        })
        let feed = NoticeFeed(history: history)
        for _ in 0..<2_000 where feed.loading { try await Task.sleep(for: .milliseconds(10)) }
        var drawn: Set<String> = []
        let app = NoticeHistoryApp(live: { drawn.insert($0.title); return NoticeLive() })
        feed.openID = feed.loaded.entries[400].id
        let window = NoticeHistoryWindow(NoticeHistoryPage(feed: feed, app: app))
        window.setFrameOrigin(NSPoint(x: -16_000, y: -16_000))
        window.orderBack(nil)
        defer { window.close() }
        func settle(until title: String) async throws {
            for _ in 0..<100 where !drawn.contains(title) {
                window.contentView?.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await settle(until: "Example 400")
        XCTAssertTrue(drawn.contains("Example 400"), "when the page appears")
        XCTAssertFalse(drawn.contains("Example 200"))
        feed.openID = feed.loaded.entries[200].id
        try await settle(until: "Example 200")
        XCTAssertTrue(drawn.contains("Example 200"), "while the page is there")
    }

    @MainActor func testRenderHistory() async throws {
        guard let dir = ProcessInfo.processInfo.environment["HISTORY_RENDER_DIR"] else {
            throw XCTSkip("Set HISTORY_RENDER_DIR to render the history and its setting")
        }
        let destination = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let calendar = Calendar.current
        let noon = calendar.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        let example = examples(noon: noon)
        let history = NoticeHistory(url: nil)
        try history.restore(example)
        let feed = NoticeFeed(history: history)
        let empty = NoticeFeed(history: NoticeHistory(url: nil))
        for _ in 0..<2_000 where feed.loading || empty.loading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(feed.loading)
        XCTAssertFalse(empty.loading)
        let buttons = self.buttons
        let app = NoticeHistoryApp(live: { entry in
            switch entry.kind {
            case "showing": return NoticeLive(buttons: buttons, showing: true)
            case "missed": return NoticeLive(buttons: buttons)
            case "failed": return NoticeLive(buttons: Array(buttons.prefix(1)), why: "The original session is still available.", currentFailure: true)
            default: return NoticeLive()
            }
        }, icon: { ["failed": "exclamationmark", "snoozed": "moon.zzz", "handled": "checkmark"][$0].map { PDIcon($0) } ?? "bell" })

        for dark in [false, true] {
            feed.openID = nil
            try draw("all-outcomes", dark: dark, size: NSSize(width: 550, height: 730), into: destination) {
                NoticeHistoryPage(feed: feed, app: app)
            }
            feed.openID = example.first?.id
            try draw("open-card", dark: dark, size: NSSize(width: 550, height: 830), into: destination) {
                NoticeHistoryPage(feed: feed, app: app)
            }
            feed.openID = example.first { $0.kind == "failed" }?.id
            try draw("failed-card", dark: dark, size: NSSize(width: 550, height: 830), into: destination) {
                NoticeHistoryPage(feed: feed, app: app)
            }
            try draw("empty", dark: dark, size: NSSize(width: 470, height: 330), into: destination) {
                NoticeHistoryPage(feed: empty, app: app)
            }
            try draw("nothing-here", dark: dark, size: NSSize(width: 470, height: 330), into: destination) {
                NoticeHistoryPage(feed: feed, app: app, shows: { _ in false })
            }
            try draw("search-counts", dark: dark, size: NSSize(width: 470, height: 330), into: destination) {
                NoticeHistoryPage(feed: feed, app: app, search: .constant("backup"))
            }
            try draw("no-results", dark: dark, size: NSSize(width: 470, height: 330), into: destination) {
                NoticeHistoryPage(feed: feed, app: app, search: .constant("another search"))
            }
            try draw("days-question", dark: dark, size: NSSize(width: 630, height: 155), into: destination) {
                PDPane(scrolls: false) {
                    PDGroup("Notification History") {
                        NoticeDaysSetting(days: 7, countOlder: { _ in 3 }, apply: { _ in nil })
                        NoticeDaysQuestion(change: .init(days: 3, count: 3), cancel: {}, confirm: {})
                    }
                    .padding(.top, 12)
                }
            }
        }

        for dark in [false, true] {
            feed.openID = example.first?.id
            let look = PDTheme(accent: PDAccent(light: 0x0E6B7C, dark: 0x6FD3E3))
            let window = NoticeHistoryWindow(NoticeHistoryPage(feed: feed, app: app).environment(\.pdTheme, look).fontDesign(.rounded))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setFrameOrigin(NSPoint(x: -16_000, y: -16_000))
            let frame = try XCTUnwrap(window.contentView?.superview)
            frame.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
            frame.cacheDisplay(in: frame.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: destination.appendingPathComponent("window-\(dark ? "dark" : "light").png"))
        }

        let large = NoticeHistory(url: nil)
        try large.restore((0..<5_000).map {
            NoticeEntry(kind: "showing", title: "Example \($0)", steps: [NoticeStep(at: noon, what: .shown, who: .app)])
        })
        let largeFeed = NoticeFeed(history: large)
        for _ in 0..<2_000 where largeFeed.loading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(largeFeed.loading)
        var liveLookups = 0
        let probe = NoticeHistoryApp(live: { _ in liveLookups += 1; return NoticeLive(showing: true) })
        _ = try snapshot(dark: false, size: NSSize(width: 470, height: 400)) {
            NoticeHistoryPage(feed: largeFeed, app: probe)
        }
        XCTAssertGreaterThan(liveLookups, 0)
        XCTAssertLessThan(liveLookups, 100, "Offscreen cards should not ask for live actions")

        var drawn: Set<UUID> = []
        let seen = NoticeHistoryApp(live: { drawn.insert($0.id); return NoticeLive() })
        drawn = []
        _ = try snapshot(dark: false, size: NSSize(width: 470, height: 400)) {
            NoticeHistoryPage(feed: largeFeed, app: seen, shows: { $0.title == "Example 7" })
        }
        XCTAssertEqual(drawn.count, 1)
    }

    @MainActor private var buttons: [NoticeButton] {
        [
            NoticeButton(id: "resume", title: "Resume Session", symbol: "play.fill", prominent: true, run: {}),
            NoticeButton(id: "open", title: "Open", symbol: "arrow.up.right.square", run: {}),
            NoticeButton(id: "snooze", title: "Snooze", symbol: "moon.zzz", menu: [.init(id: "hour", title: "1 hour", run: {})]),
            NoticeButton(id: "copy", title: "Copy for Agent", symbol: "doc.on.doc", run: {})
        ]
    }

    private func examples(noon: Date) -> [NoticeEntry] {
        func step(_ offset: TimeInterval, _ what: NoticeStep.What, _ who: NoticeStep.Who = .app,
                  code: String? = nil, name: String? = nil, until: Date? = nil) -> NoticeStep {
            NoticeStep(at: noon + offset, what: what, who: who, code: code, name: name, until: until)
        }
        func card(_ kind: String, _ title: String, _ place: String, _ steps: [NoticeStep]) -> NoticeEntry {
            NoticeEntry(kind: kind, title: title, place: place, steps: steps)
        }
        return [
            card("showing", "Review the export soak results", "Remind me · deploy-soak",
                 [step(-86_400, .shown), step(3600, .snoozed, .you, until: noon + 7200), step(7200, .shownAgain)]),
            card("missed", "Check the backup report", "Weekend checks", [step(5400, .shown), step(5420, .timedOut)]),
            card("snoozed", "Check drawings before sending", "Design draft",
                 [step(3600, .shown), step(3900, .snoozed, .you, until: noon + 7500)]),
            card("failed", "Resume the release notes session", "Remind me · draft-release",
                 [step(1800, .shown), step(1900, .runFailed, .rule, code: "session"), step(1901, .shown)]),
            card("handled", "Confirm the build status", "Sample build", [step(0, .shown), step(60, .agentMark, .agent, code: "done", name: "Claude")]),
            card("quiet", "Review the placeholder handoff", "Example topic", [step(-86_400, .notShown, code: "muted")])
        ]
    }

    @MainActor private func draw(_ name: String, dark: Bool, size: NSSize, into directory: URL,
                                 @ViewBuilder content: () -> some View) throws {
        let png = try snapshot(dark: dark, size: size, content: content)
        try png.write(to: directory.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
    }

    @MainActor private func snapshot(dark: Bool, size: NSSize, @ViewBuilder content: () -> some View) throws -> Data {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let root = content().frame(width: size.width, height: size.height, alignment: .top).ignoresSafeArea()
            .environment(\.pdTheme, PDTheme(accent: PDAccent(light: 0x9E1A7C, dark: 0xFF8AD4)))
            .environment(\.controlActiveState, .key)
            .fontDesign(.rounded)
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = NSRect(origin: .zero, size: size)
        let window = RenderWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        // Keep the window offscreen while SwiftUI resolves its layout and appearance.
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                                     pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
}

private final class RenderWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func _hasKeyAppearance() -> Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }
    override var backingScaleFactor: CGFloat { 2 }
}
#endif
