#!/bin/bash
# Self-test of the padina-qa templates (qa.sh + swift/QACase.swift): builds a throwaway Swift package in a
# temp dir with one test per result kind and checks the runner's summary, coverage line and exit codes.
# Usage: scripts/selftest.sh   (needs swift on macOS; ~1 min; touches nothing outside the temp dir)
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
tpl=$here/skills/padina-qa/templates
w=$(mktemp -d "${TMPDIR:-/tmp}/padina-qa-selftest.XXXXXX")
trap 'rm -rf "$w"' EXIT
fail=0
check() { if grep -qE "$2" <<<"$1"; then echo "ok   $3"; else echo "FAIL $3 (want /$2/)"; fail=1; fi; }

mkdir -p "$w/Sources/Demo" "$w/Tests/DemoTests" "$w/Scripts" "$w/docs/qa"
cp "$tpl/qa.sh" "$w/Scripts/qa.sh"
cp "$tpl/swift/QACase.swift" "$w/Tests/DemoTests/QACase.swift"
cat > "$w/Package.swift" <<'EOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Demo", targets: [
    .target(name: "Demo"),
    .testTarget(name: "DemoTests", dependencies: ["Demo"]),
])
EOF
echo 'public func sum(_ a: Int, _ b: Int) -> Int { a + b }' > "$w/Sources/Demo/Demo.swift"
cat > "$w/Tests/DemoTests/DemoTests.swift" <<'EOF'
import XCTest
import Demo
final class DemoTests: QACase {
    func test_A01_addWorks() { XCTAssertEqual(sum(1, 2), 3) }
    func test_A02_openBug() { knownBug("A-02", "demo bug") { XCTAssertEqual(sum(1, 1), 3) } }
    func test_A03_fixedBug() { knownBug("A-03", "fixed") { XCTAssertEqual(sum(1, 1), 2) } }
    func test_A04_realFailure() { XCTAssertEqual(sum(2, 2), 5) }
    func test_A06_slow() throws { try slowOnly(); XCTAssertTrue(FileManager.default.fileExists(atPath: sandbox.path)) }
    func test_A08_envScrubbed() { XCTAssertNil(ProcessInfo.processInfo.environment["CLAUDE_CODE_QA_SELFTEST_LEAK"]) }
    func test_B01_notInPlan() { XCTAssertTrue(true) }
    func test_A09_plainSkip() throws { throw XCTSkip("cannot run here") }
    func test_A10_twoFixed() { knownBug("A-10", "x") { XCTAssertEqual(1, 1) }; knownBug("A-10", "y") { XCTAssertEqual(2, 2) } }
    func test_A11_guardWrapped() { knownBug("A-11", "x") { XCTAssertEqual(1, 2) } }
    func test_A12_xfailButPass() { XCTAssertTrue(true) }
    func test_A13_deferredButBuilt() { XCTAssertTrue(true) }
}
final class PlainTests: XCTestCase {
    func test_A14_notQACase() { XCTAssertTrue(true) }
}
EOF
cat > "$w/docs/qa/test-plan.md" <<'EOF'
#### A-01 | P0 | unit | GUARD | add works
#### A-02 | P1 | unit | XFAIL-C | open bug
#### A-03 | P1 | unit | XFAIL-S | fixed bug
#### A-04 | P2 | unit | GUARD | real failure
#### A-05 | P2 | unit | DEFERRED | not written yet
#### A-06 | P2 | unit | GUARD | slow tier
#### A-08 | P1 | unit | GUARD | session env scrubbed
#### A-09 | P2 | unit | GUARD | plain skip
#### A-10 | P2 | unit | XFAIL-S | two fixed wrappers
#### A-11 | P2 | unit | GUARD | guard but wrapped
#### A-12 | P2 | unit | XFAIL-S | xfail but passes
#### A-13 | P2 | unit | DEFERRED | deferred but built
#### A-14 | P2 | unit | GUARD | not a QACase
EOF

out=$(cd "$w" && CLAUDE_CODE_QA_SELFTEST_LEAK=1 QA_WORKERS=2 Scripts/qa.sh fast 2>&1); rc=$?
echo "$out" | head -12
check "$out" 'PASS +5 ' "5 PASS (A-01, A-08 env scrubbed, B-01, A-12, A-13)"
check "$out" 'XPASS +2 +A-03 A-10' "XPASS A-03 + A-10 (two passing knownBug blocks)"
check "$out" 'XFAIL +2 +A-02 A-11' "XFAIL A-02, A-11"
check "$out" 'SKIP +2 +A-06 A-09' "plain XCTSkip is SKIP, not PASS"
check "$out" 'no result: A-14' "test without result line is reported"
check "$out" 'label drift: .*A-11\(GUARD but XFAIL\)' "label drift: GUARD + knownBug"
check "$out" 'A-12\(XFAIL-S but PASS\)' "label drift: XFAIL + plain PASS"
check "$out" 'A-13\(DEFERRED but has a test\)' "label drift: DEFERRED + test"
check "$out" 'FAIL +1 +A-04' "FAIL A-04"
check "$out" 'coverage: 12/13 plan IDs have a test; missing: none; orphans: B-01; deferred: A-05 A-13' "coverage: A-05/A-13 deferred listed, B-01 orphan reported"
logf=$(sed -n 's/^log: //p' <<<"$out"); [ -n "$logf" ] && [ -f "$logf" ] && { echo "ok   red run keeps + prints its log"; rm -f "$logf"; } || { echo "FAIL red run log"; fail=1; }
[ "$rc" = 1 ] && echo "ok   exit 1 on XPASS/FAIL" || { echo "FAIL exit $rc, want 1"; fail=1; }

echo '#### B-01 | P2 | unit | GUARD | now in plan' >> "$w/docs/qa/test-plan.md"
mkdir "$w/tmp"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh full --filter 'test_A0[126]' 2>&1); rc=$?
ls "$w"/tmp/qa-*.log >/dev/null 2>&1 && { echo "FAIL clean run left a log"; fail=1; } || echo "ok   clean run leaves no log"
check "$out" 'PASS +2 ' "full tier runs slow test"
[ "$rc" = 0 ] && echo "ok   exit 0 when only PASS/XFAIL" || { echo "FAIL exit $rc, want 0"; echo "$out" | tail -5; fail=1; }

out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh full --filter 'test_A09' 2>&1); rc=$?
check "$out" 'SKIP +1 +A-09' "plain skip is reported by ID"
[ "$rc" = 1 ] && echo "ok   full tier exits 1 on a SKIP" || { echo "FAIL full SKIP exit $rc, want 1"; fail=1; }
rm -f "$w"/tmp/qa-*.log

echo '#### A-07 | P2 | unit | GUARD | no test yet' >> "$w/docs/qa/test-plan.md"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh fast --filter 'test_A01' 2>&1); rc=$?
check "$out" 'missing: A-07' "plan ID without test is reported"
[ "$rc" = 1 ] && echo "ok   exit 1 on missing coverage" || { echo "FAIL exit $rc, want 1"; fail=1; }

out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh fast --filter 'matches_nothing_xyz' 2>&1); rc=$?
check "$out" '0 scenario tests' "zero results reported"
[ "$rc" = 1 ] && echo "ok   exit 1 on zero results" || { echo "FAIL zero results exit $rc, want 1"; fail=1; }
check "$out" 'QA_ALLOW_EMPTY=1' "empty filter names the way out"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_ALLOW_EMPTY=1 QA_WORKERS=2 Scripts/qa.sh fast --filter 'matches_nothing_xyz' 2>&1)
grep -q 'no scenario test matched' <<<"$out" && { echo "FAIL QA_ALLOW_EMPTY=1 still complains"; fail=1; } || echo "ok   QA_ALLOW_EMPTY=1 accepts an empty filter"
out=$(cd "$w" && TMPDIR="$w/tmp" Scripts/qa.sh fast --filter 2>&1); rc=$?
[ "$rc" = 2 ] && echo "ok   --filter without value: usage error, exit 2" || { echo "FAIL --filter no value exit $rc, want 2"; fail=1; }

cp "$tpl/swift/QACaseSelfTest.swift" "$w/Tests/DemoTests/"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_SELFTEST=1 QA_WORKERS=2 Scripts/qa.sh fast --filter ZZQASelfTest 2>&1)
check "$out" 'PASS +1 ' "helper self-test: PASS 1"
check "$out" 'XFAIL +2 ' "helper self-test: XFAIL 2 (sync + after await)"
check "$out" 'XPASS +1 +ZZ-02' "helper self-test: XPASS"
check "$out" 'FAIL +1 +ZZ-03' "helper self-test: HARNESS reported as FAIL"
check "$out" 'SKIP +1 +ZZ-06' "helper self-test: slowOnly SKIP"

n=$(for f in "$here"/agents/*.md; do sed -n '/^## Standing rules/,/^Return /p' "$f" | grep -v '^Return '; done | sort | uniq -c | awk '{print $1}' | sort -u | tr '\n' ' ')
nf=$(ls "$here"/agents/*.md | wc -l | tr -d ' ')
[ "$n" = "$nf " ] && echo "ok   standing rules identical in all $nf agents" || { echo "FAIL standing rules differ between agents ($n)"; fail=1; }

[ $fail = 0 ] && echo "selftest: all ok" || echo "selftest: FAILED"
exit $fail
