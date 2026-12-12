// padina-qa template (XCTest, macOS). Copy into each test target that holds scenario tests.
// Scenario tests are named test_<LETTERS><DIGITS>_<what>, e.g. test_Q01_confirmedMoveIsSilent,
// and subclass QACase. Each writes "<ID> <RESULT> <test name>" to $QA_RESULTS and every failure message
// (expected ones too) as "<ID>\t<file:line>\t<message>" to $QA_NOTES (both set by Scripts/qa.sh).
import Foundation
import XCTest

class QACase: XCTestCase {
    /// "XFAIL" | "XPASS" | "SKIP" | "HARNESS", set by the helpers below.
    var qaMark: String?
    /// knownBug blocks whose asserts all passed; XCTest records one "expected failure" failure for each.
    private var qaFixed = 0

    /// Per-test temp dir under $QA_SANDBOX (qa.sh) or $TMPDIR. Point every state path of the app here.
    lazy var sandbox: URL = {
        let root = ProcessInfo.processInfo.environment["QA_SANDBOX"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: root).appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    override func tearDown() {
        let failures = testRun?.totalFailureCount ?? 0
        // XPASS only when the fixed knownBug blocks are the test's only failures; anything else failing is FAIL.
        // A test skipped by any XCTSkip is SKIP, never PASS.
        let result = failures > 0 ? (qaMark == "XPASS" && failures == qaFixed ? "XPASS" : "FAIL")
            : (testRun?.hasBeenSkipped == true ? "SKIP" : (qaMark ?? "PASS"))
        QAResults.record(name, result)
        super.tearDown()
    }

    override func record(_ issue: XCTIssue) {
        QAResults.note(name, issue)
        super.record(issue)
    }

    /// Slow scenarios run only in `qa.sh full`.
    func slowOnly() throws {
        if ProcessInfo.processInfo.environment["QA_SLOW"] != "1" {
            qaMark = "SKIP"
            throw XCTSkip("slow tier")
        }
    }

    private func bump(_ mark: String) {   // strongest wins: HARNESS > XPASS > XFAIL
        let rank = ["XFAIL": 1, "XPASS": 2, "HARNESS": 3]
        if rank[mark, default: 0] > rank[qaMark ?? "", default: 0] { qaMark = mark }
    }

    /// Wrap ONLY the asserts that encode an open bug. While the bug lives they fail as expected (XFAIL, run stays
    /// green); the day it is fixed they pass (XPASS, the run fails) so the wrapper must be removed and the label flipped.
    /// A failure message containing "HARNESS:" stays a real failure (broken test setup, not the bug).
    func knownBug(_ id: String, _ ref: String, _ asserts: () -> Void) {
        let f = BugFlags()
        let options = XCTExpectedFailure.Options()
        options.issueMatcher = { issue in
            if issue.compactDescription.contains("HARNESS:") { f.harness = true; return false }
            f.bug = true
            return true
        }
        XCTExpectFailure("\(id): \(ref)", options: options) { asserts() }
        if !f.harness && !f.bug { qaFixed += 1 }
        bump(f.harness ? "HARNESS" : f.bug ? "XFAIL" : "XPASS")
    }
}

final class BugFlags: @unchecked Sendable { var bug = false; var harness = false }

enum QAResults {
    /// One O_APPEND write per line, so parallel test workers never interleave.
    static func record(_ testName: String, _ result: String) {
        guard let id = scenarioID(testName) else { return }
        append("QA_RESULTS", "\(id) \(result) \(testName)\n")
    }

    /// Failure message for the round report: file name (no path) and line, one line, capped.
    static func note(_ testName: String, _ issue: XCTIssue) {
        guard let id = scenarioID(testName) else { return }
        let loc = issue.sourceCodeContext.location.map { "\($0.fileURL.lastPathComponent):\($0.lineNumber)" } ?? "-"
        let msg = issue.compactDescription.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
        append("QA_NOTES", "\(id)\t\(loc)\t\(msg.prefix(400))\n")
    }

    private static func scenarioID(_ testName: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "test_([A-Z]+)([0-9]+[a-z]?)_"),
              let m = re.firstMatch(in: testName, range: NSRange(testName.startIndex..., in: testName)),
              let a = Range(m.range(at: 1), in: testName), let b = Range(m.range(at: 2), in: testName) else { return nil }
        return "\(testName[a])-\(testName[b])"
    }

    private static func append(_ variable: String, _ line: String) {
        guard let path = ProcessInfo.processInfo.environment[variable], !path.isEmpty else { return }
        let fd = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return }
        _ = line.withCString { write(fd, $0, strlen($0)) }
        close(fd)
    }
}
