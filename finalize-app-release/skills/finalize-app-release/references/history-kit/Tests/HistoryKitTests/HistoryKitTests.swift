import Foundation
import XCTest
@testable import HistoryKit

final class HistoryKitTests: XCTestCase {
    private struct Vectors: Decodable {
        struct Expected: Decodable {
            let entry: NoticeEntry
            let outcome: String
            let pill: String
            let showing: Bool
        }
        struct File: Decodable {
            let name: String
            let lines: [String]
            let expected: [Expected]
            let problem: String?
        }
        struct Sentence: Decodable {
            let step: NoticeStep
            let sentence: String
        }
        struct ID: Decodable {
            let input: String
            let id: UUID
        }
        let files: [File]
        let sentences: [Sentence]
        let ids: [ID]
    }

    private var base: Date { Date(timeIntervalSince1970: 1_798_790_400) }
    private var locale: Locale { Locale(identifier: "en_GB") }
    private var utc: TimeZone { TimeZone(secondsFromGMT: 0) ?? .current }

    private func inFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("history-test-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder.appendingPathComponent("notices.jsonl"))
    }

    private func notice(_ title: String, id: UUID = UUID(), at: Date? = nil,
                        what: NoticeStep.What = .shown, code: String? = nil) -> NoticeEntry {
        NoticeEntry(id: id, kind: "test", title: title, place: "Example",
                    steps: [NoticeStep(at: at ?? base, what: what, who: .app, code: code)])
    }

    private func vectorOutcome(_ outcome: NoticeOutcome) -> String {
        switch outcome {
        case .showing: "showing"
        case .snoozed: "snoozed"
        case .missed: "missed"
        case .failed: "failed"
        case .handled: "handled"
        case .quiet: "quiet"
        }
    }

    func testSharedVectors() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "vectors", withExtension: "json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string)
        }
        let vectors = try decoder.decode(Vectors.self, from: Data(contentsOf: url))
        for vector in vectors.files {
            try inFolder { url in
                try Data((vector.lines.joined(separator: "\n") + "\n").utf8).write(to: url)
                let history = NoticeHistory(url: url)
                let loaded = history.loadNow()
                XCTAssertEqual(loaded.entries, vector.expected.map(\.entry), vector.name)
                XCTAssertEqual(loaded.problem, vector.problem, vector.name)
                for expected in vector.expected {
                    let entry = try XCTUnwrap(loaded.entries.first { $0.id == expected.entry.id })
                    let outcome = entry.outcome(showing: expected.showing)
                    XCTAssertEqual(vectorOutcome(outcome), expected.outcome)
                    XCTAssertEqual(NoticeWords.pill(outcome, step: entry.outcomeStep, locale: locale, timeZone: utc), expected.pill)
                }
                if !loaded.entries.isEmpty {
                    let removed = try history.remove { _ in true }
                    try history.restore(removed)
                    XCTAssertEqual(NoticeHistory(url: url).loadNow(), loaded)
                }
            }
        }
        for vector in vectors.sentences {
            XCTAssertEqual(NoticeWords.sentence(vector.step, locale: locale, timeZone: utc), vector.sentence)
        }
        for vector in vectors.ids { XCTAssertEqual(NoticeHistory.id(from: vector.input), vector.id) }
        let example = try XCTUnwrap(vectors.sentences.first?.step)
        XCTAssertEqual(NoticeWords.sentence(example, words: { _ in "App wording" }), "App wording")
    }

    func testOutcomeWitnessesAndOrder() {
        let history = NoticeHistory(url: nil)
        let hidden = notice("Paused", at: base + 1, what: .notShown, code: "paused")
        let shown = notice("Shown")
        history.begin(hidden)
        history.begin(shown)
        history.step(shown.id, NoticeStep(at: base + 8, what: .snoozed, who: .you, until: base + 3600))
        history.step(shown.id, NoticeStep(at: base + 9, what: .timedOut, who: .app))
        XCTAssertEqual(history.loadNow().entries.map(\.id), [hidden.id, shown.id])
        XCTAssertEqual(history.loadNow().entries.last?.outcome(showing: false), .missed)
        for what: NoticeStep.What in [.acted, .dismissed, .closed, .runStarted, .agentMark, .phoneAnswered, .resolved] {
            var copy = shown
            copy.steps.append(NoticeStep(at: base + 1, what: what, who: .elsewhere))
            copy.steps.append(NoticeStep(at: base + 2, what: .timedOut, who: .app))
            XCTAssertEqual(copy.outcome(showing: false), .quiet, what.rawValue)
        }
        let nextDay = NoticeStep(at: base, what: .snoozed, who: .you, until: base + 86_400)
        let nextDayPill = NoticeWords.pill(.snoozed(base + 86_400), step: nextDay, locale: locale, timeZone: utc)
        XCTAssertTrue(nextDayPill.hasPrefix("Back Sat "), nextDayPill)
        history.present(shown, at: base + 10)
        XCTAssertEqual(history.loadNow().entries.first?.steps.last?.what, .shownAgain)
        XCTAssertEqual(history.loadNow().entries.first?.outcome(showing: true), .showing)
        XCTAssertEqual(history.loadNow().entries.first?.spokenSummary(showing: true), "Shown, Example, Showing")
    }

    func testRoundTripRepairsTornTail() throws {
        try inFolder { url in
            let entry = notice("Fictional task")
            let history = NoticeHistory(url: url)
            history.present(entry, code: "known", who: .rule, at: base + 0.125)
            history.present(entry, at: base + 1)
            history.flush()
            let first = history.loadNow()
            let content = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(content.hasPrefix("{\"notices\":1}\n"))
            XCTAssertTrue(content.contains(".125Z"))
            XCTAssertEqual(first.entries.first?.steps.map(\.what), [.shown, .shownAgain])
            XCTAssertEqual(first.entries.first?.steps.first?.who, .rule)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)

            let torn = "{\"id\":\"\(entry.id.uuidString)\",\"step\":{\"at\":\"2027-01-01T08:00:00.000Z\",\"what\":\"timedOut\",\"who\":\"app\"}}"
            try Data((content + "{bad line}\n" + torn).utf8).write(to: url)
            XCTAssertTrue(history.changedOnDisk())
            XCTAssertEqual(history.loadNow(), first)
            XCTAssertFalse(history.changedOnDisk())
            history.stepNow(entry.id, NoticeStep(at: base + 2, what: .acted, who: .you, code: "done"))
            XCTAssertEqual(NoticeHistory(url: url).loadNow().entries.first?.steps.map(\.what), [.shown, .shownAgain, .acted])
        }
    }

    func testNewerAndBrokenFiles() throws {
        try inFolder { url in
            let original = Data(#"{"notices":2}"#.utf8)
            try original.write(to: url)
            let history = NoticeHistory(url: url)
            history.beginNow(notice("Ignored"))
            XCTAssertNotNil(history.loadNow().problem)
            XCTAssertThrowsError(try history.clear())
            XCTAssertEqual(try Data(contentsOf: url), original)

            let broken = url.deletingLastPathComponent().appendingPathComponent("notices.broken.jsonl")
            try Data("broken\n".utf8).write(to: url)
            XCTAssertTrue(history.loadNow().entries.isEmpty)
            XCTAssertEqual(try Data(contentsOf: broken), Data("broken\n".utf8))
            let old = base - 9 * 86_400
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: broken.path)
            XCTAssertEqual(try history.trim(days: 7, now: base), 0)
            XCTAssertFalse(FileManager.default.fileExists(atPath: broken.path))

            try Data("broken again\n".utf8).write(to: url)
            try history.clear()
            XCTAssertFalse(FileManager.default.fileExists(atPath: broken.path))
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "{\"notices\":1}\n")

            try Data(#"{"notices":1}"#.utf8).write(to: url, options: .atomic)
            history.beginNow(notice("Valid header without a newline"))
            XCTAssertEqual(NoticeHistory(url: url).loadNow().entries.count, 1)
        }
    }

    func testClearDropsQueuedStepAndOnChangeCanLoad() throws {
        try inFolder { url in
            let history = NoticeHistory(url: url)
            let entry = notice("Fictional")
            let changed = expectation(description: "Queued write callback")
            history.onChange = {
                XCTAssertEqual(history.loadNow().entries.map(\.id), [entry.id])
                changed.fulfill()
            }
            history.begin(entry)
            wait(for: [changed], timeout: 5)
            history.onChange = nil

            let fd = open(url.path + ".lock", O_RDWR)
            XCTAssertGreaterThanOrEqual(fd, 0)
            guard fd >= 0 else { return }
            defer { close(fd) }
            XCTAssertEqual(flock(fd, LOCK_EX), 0)
            history.step(entry.id, NoticeStep(at: base + 1, what: .snoozed, who: .you))
            DispatchQueue.global().async { flock(fd, LOCK_UN) }
            try history.clear()
            history.step(entry.id, NoticeStep(what: .acted, who: .you))
            XCTAssertTrue(history.loadNow().entries.isEmpty)
        }
    }

    func testDeleteRestoreTrimAndInterrupt() throws {
        try inFolder { url in
            let history = NoticeHistory(url: url)
            let old = notice("Old", at: base - 10 * 86_400)
            let kept = notice("Snoozed", at: base - 10 * 86_400)
            let open = notice("Shown")
            history.begin(old)
            history.begin(kept)
            history.begin(open)
            history.step(kept.id, NoticeStep(at: base - 1, what: .snoozed, who: .you, until: base + 30))
            XCTAssertEqual(history.count(olderThanDays: 7, now: base), 1)
            let removed = try history.remove { $0.id == open.id }
            XCTAssertEqual(removed, [open])
            history.stepNow(open.id, NoticeStep(what: .acted, who: .app))
            try history.restore(removed)
            XCTAssertEqual(try history.trim(days: 7, now: base), 1)
            history.interruptOpen(where: { $0.id != kept.id }, now: base + 5)
            history.interruptOpen(where: { $0.id != kept.id }, now: base + 6)
            let entries = history.loadNow().entries
            XCTAssertEqual(entries.map(\.id), [open.id, kept.id])
            XCTAssertEqual(entries[0].steps.map(\.what), [.shown, .interrupted])
            XCTAssertEqual(entries[1].steps.map(\.what), [.shown, .snoozed])
            XCTAssertEqual(entries[1].outcome(showing: false), .snoozed(base + 30))
            history.interruptOpen(where: { $0.id == kept.id }, now: base + 7)
            let ended = try XCTUnwrap(history.loadNow().entries.last)
            XCTAssertEqual(ended.outcome(showing: false), .quiet)
            XCTAssertEqual(NoticeWords.pill(.quiet, step: ended.outcomeStep), "Interrupted: the app was closed")
        }
    }

    func testHebrewAndArabicTextStartsAtTheRight() {
        XCTAssertEqual(["שלום Dana", "12:30 פגישה", "مرحبا", "Hello שלום", "HOT: החשבונית", "123", ""].map(NoticeWords.isRightToLeft),
                       [true, true, true, false, true, false, false])
    }

    func testAHeldLockEndsTheWait() throws {
        try inFolder { url in
            let history = NoticeHistory(url: url)
            let entry = notice("Kept")
            history.beginNow(entry)
            let fd = open(url.path + ".lock", O_RDWR)
            XCTAssertEqual(flock(fd, LOCK_EX), 0)
            let start = Date()
            for _ in 0..<20 { history.stepNow(entry.id, NoticeStep(what: .acted, who: .you)) }
            XCTAssertNil(history.count(olderThanDays: 1))
            XCTAssertLessThan(Date().timeIntervalSince(start), 10)
            close(fd)
            XCTAssertEqual(history.loadNow().entries, [entry])
        }
    }

    func testCountingLeavesAnUnseenChangeUnseen() throws {
        try inFolder { url in
            let page = NoticeHistory(url: url), other = NoticeHistory(url: url)
            page.beginNow(notice("First"))
            _ = page.loadNow()
            other.beginNow(notice("Second"))
            XCTAssertEqual(page.count(olderThanDays: 1, now: base + 2 * 86_400), 2)
            XCTAssertTrue(page.changedOnDisk())
        }
    }

    func testTimesSurviveEveryDayOfALeapYear() throws {
        try inFolder { url in
            let entries = (0..<1_500).map { notice("\($0)", at: base + Double($0) * 86_400 + Double($0 * 37 % 86_400) + Double($0 % 1_000) / 1_000) }
            try NoticeHistory(url: url).restore(entries)
            let loaded = Dictionary(uniqueKeysWithValues: NoticeHistory(url: url).loadNow().entries.map { ($0.id, $0.steps[0].at) })
            for entry in entries {
                XCTAssertEqual(loaded[entry.id]?.timeIntervalSince(entry.steps[0].at) ?? 1, 0, accuracy: 0.0005, entry.title)
            }
        }
    }

    func testPermissionFailureIsReportedByEdits() throws {
        guard geteuid() != 0 else { throw XCTSkip("Requires a user subject to directory permissions") }
        try inFolder { url in
            let folder = url.deletingLastPathComponent()
            let history = NoticeHistory(url: url)
            let entry = notice("Kept")
            history.beginNow(entry)
            let original = try Data(contentsOf: url)
            let manager = FileManager.default
            try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
            defer { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
            XCTAssertThrowsError(try history.clear())
            XCTAssertThrowsError(try history.remove { _ in true })
            XCTAssertEqual(try Data(contentsOf: url), original)
            try manager.setAttributes([.posixPermissions: 0o400], ofItemAtPath: url.path)
            history.stepNow(entry.id, NoticeStep(what: .timedOut, who: .app))
            XCTAssertEqual(history.loadNow().entries, [entry])
        }
    }

    func testLimitsKeepOutcomeAndNewestEntries() throws {
        try inFolder { url in
            let history = NoticeHistory(url: url)
            var entry = notice("Crowded")
            entry.steps.append(NoticeStep(at: base + 1, what: .acted, who: .agent))
            entry.steps.append(NoticeStep(at: base + 2, what: .acted, who: .you))
            entry.steps.append(NoticeStep(at: base + 3, what: .shownAgain, who: .app))
            for second in 4...65 {
                entry.steps.append(NoticeStep(at: base + Double(second), what: .phoneSent, who: .phone))
            }
            entry.steps.append(NoticeStep(at: base + 70, what: .timedOut, who: .app))
            history.beginNow(entry)
            let loaded = try XCTUnwrap(NoticeHistory(url: url).loadNow().entries.first)
            XCTAssertEqual(loaded.steps.count, 50)
            XCTAssertEqual(loaded.outcome(showing: false), .quiet)
            XCTAssertEqual(loaded.lastShown, base + 3)
            XCTAssertEqual(loaded.steps.first, entry.steps.first)
            XCTAssertEqual(loaded.steps.last, entry.steps.last)
            XCTAssertTrue(loaded.steps.contains { $0.who == .you })
        }
        let history = NoticeHistory(url: nil)
        let entries = (0...50_000).map { i in notice("Entry \(i)", at: base + Double(i)) }
        try history.restore(entries)
        let loaded = history.loadNow()
        XCTAssertTrue(loaded.limited)
        XCTAssertEqual(loaded.entries.count, 50_000)
        XCTAssertEqual(loaded.entries.first?.title, "Entry 50000")
        XCTAssertEqual(loaded.entries.last?.title, "Entry 1")
        try history.clear()
        XCTAssertEqual(history.loadNow(), NoticeHistory.Loaded())
    }

    func testTwoWritersAroundRewrite() throws {
        try inFolder { url in
            let history = NoticeHistory(url: url)
            let deleted = NoticeHistory.id(from: "deleted")
            let shared = NoticeHistory.id(from: "shared")
            history.beginNow(notice("Deleted", id: deleted))
            let folder = url.deletingLastPathComponent()
            let ready = folder.appendingPathComponent("ready")
            let go = folder.appendingPathComponent("go")
            let child = Process()
            let products = [Bundle(for: HistoryKitTests.self).bundleURL, Bundle.module.bundleURL].map { $0.deletingLastPathComponent() }
            child.executableURL = try XCTUnwrap(products.map { $0.appendingPathComponent("HistoryKitWriter") }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) })
            child.arguments = [url.path, ready.path, go.path]
            try child.run()
            defer { if child.isRunning { child.terminate(); child.waitUntilExit() } }
            let deadline = Date().addingTimeInterval(10)
            while !FileManager.default.fileExists(atPath: ready.path), child.isRunning, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: ready.path))
            XCTAssertEqual(try history.remove { $0.id == deleted }.count, 1)
            try Data().write(to: go)
            for i in 0..<30 { history.begin(notice("Parent \(i)")) }
            history.present(notice("Shared", id: shared))
            history.flush()
            child.waitUntilExit()
            XCTAssertEqual(child.terminationStatus, 0)
            let entries = NoticeHistory(url: url).loadNow().entries
            XCTAssertEqual(entries.count, 61)
            XCTAssertFalse(entries.contains { $0.id == deleted })
            XCTAssertEqual(entries.first(where: { $0.id == shared })?.steps.map(\.what), [.shown, .shownAgain])
        }
    }

    func testOnlyAllowlistedSourceFieldsAreRecorded() throws {
        try inFolder { url in
            let source = ["title": "Safe title", "place": "Safe place", "name": "Safe name", "id": "opaque-id",
                          "prompt": "MARKER_PROMPT", "output": "MARKER_OUTPUT", "command": "MARKER_COMMAND",
                          "error": "MARKER_ERROR", "message": "MARKER_MESSAGE", "folder": "MARKER_FOLDER",
                          "link": "MARKER_LINK", "token": "MARKER_TOKEN", "pairing": "MARKER_PAIRING", "signIn": "MARKER_SIGN_IN"]
            let history = NoticeHistory(url: url)
            let title = String(repeating: source["title"] ?? "", count: 40)
            let place = String(repeating: source["place"] ?? "", count: 40)
            let name = String(repeating: source["name"] ?? "", count: 20)
            let entry = NoticeEntry(kind: "fictional", title: title, place: place, refs: ["object": source["id"] ?? ""],
                                    steps: [NoticeStep(at: base, what: .runFailed, who: .rule, code: "exit", name: name)])
            history.beginNow(entry)
            let stored = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(stored.contains("MARKER_"))
            let decoded = try XCTUnwrap(history.loadNow().entries.first)
            XCTAssertEqual(decoded.title.count, 200)
            XCTAssertEqual(decoded.place.count, 200)
            XCTAssertEqual(decoded.steps.first?.name?.count, 80)
            XCTAssertEqual(decoded.refs, ["object": "opaque-id"])
        }
    }
}
