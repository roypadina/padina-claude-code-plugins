import XCTest

// padina-qa template: self-test of QACase (ZZ-* IDs, hidden from qa.sh unless QA_SELFTEST=1). Copy next to QACase.swift
// in phase 2, run once: QA_SELFTEST=1 Scripts/qa.sh fast --filter ZZQASelfTest -> PASS 1, XFAIL 2, XPASS 1, FAIL 1, SKIP 1.
// Delete the copy afterwards (the ZZ tests are not plan scenarios).
@MainActor
final class ZZQASelfTest: QACase {
    func test_ZZ01_xfail() { knownBug("ZZ-01", "self") { XCTAssertEqual(1, 2) } }
    func test_ZZ02_xpass() { knownBug("ZZ-02", "self") { XCTAssertEqual(1, 1) } }
    func test_ZZ03_harness() { knownBug("ZZ-03", "self") { XCTFail("HARNESS: broken setup") } }
    func test_ZZ04_pass() async throws { let ok = await Task { true }.value; XCTAssertTrue(ok) }
    func test_ZZ05_asyncXfail() async throws {
        let got = await Task { 2 }.value
        knownBug("ZZ-05", "self") { XCTAssertEqual(got, 3) }
    }
    func test_ZZ06_slow() throws { try slowOnly(); XCTAssertTrue(true) }
}
