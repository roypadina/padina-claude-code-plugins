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
    func test_A01_addWorks() {
        evidence("then-output.txt", "sum(1, 2) = \(sum(1, 2))")
        evidence("screen", png: Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!)
        XCTAssertEqual(sum(1, 2), 3)
    }
    func test_A02_openBug() { knownBug("A-02", "demo bug") { XCTAssertEqual(sum(1, 1), 3) } }
    func test_A03_fixedBug() { knownBug("A-03", "fixed") { XCTAssertEqual(sum(1, 1), 2) } }
    func test_A04_realFailure() { evidence("when-input.txt", "2 + 2, token tk_abcdefgh12345678, /Users/alice/x, Sources/Users/Bob.swift, /System/Volumes/Data/Users/alice/y, /Volumes/Ext/Users/alice/z"); XCTAssertEqual(sum(2, 2), 5) }
    func test_A15_partOne() { XCTAssertTrue(true) }
    func test_A15_partTwo() { XCTAssertEqual(1, 2) }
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
#### A-02 | P1 | unit | XFAIL-C | open `bug`
#### A-03 | P1 | unit | XFAIL-S | fixed bug
#### A-04 | P2 | unit | GUARD | real failure <script>
- Setup: two numbers
- When: they are added
- Expect: the sum is 5
#### A-05 | P2 | unit | DEFERRED | not written yet
#### A-06 | P2 | unit | GUARD | slow tier
#### A-08 | P1 | unit | GUARD | session env scrubbed
#### A-09 | P2 | unit | GUARD | plain skip
#### A-10 | P2 | unit | XFAIL-S | two fixed wrappers
#### A-11 | P2 | unit | GUARD | guard but wrapped
#### A-12 | P2 | unit | XFAIL-S | xfail but passes
#### A-13 | P2 | unit | DEFERRED | deferred but built
#### A-14 | P2 | unit | GUARD | not a QACase
#### A-15 | P1 | unit | GUARD | two tests on one scenario
#### A-16 | P2 | live | CONTRACT | live check outside qa.sh
#### A-17 | P2 | agent | GUARD | screenshot judged by an agent
#### A-18 | P2 | screen | GUARD | menu opens on the real screen
EOF

mkdir -p "$w/runs"
out=$(cd "$w" && CLAUDE_CODE_QA_SELFTEST_LEAK=leakvalue123 QA_KEEP_RESULTS="$w/runs/01.results" QA_WORKERS=2 Scripts/qa.sh fast 2>&1); rc=$?
echo "$out" | head -12
check "$out" 'PASS +6 ' "6 PASS (A-01, A-08 env scrubbed, B-01, A-12, A-13, A-15 part one)"
check "$out" 'XPASS +2 +A-03 A-10' "XPASS A-03 + A-10 (two passing knownBug blocks)"
check "$out" 'XFAIL +2 +A-02 A-11' "XFAIL A-02, A-11"
check "$out" 'SKIP +2 +A-06 A-09' "plain XCTSkip is SKIP, not PASS"
check "$out" 'no result: A-14' "test without result line is reported"
check "$out" 'label drift: .*A-11\(GUARD but XFAIL\)' "label drift: GUARD + knownBug"
check "$out" 'A-12\(XFAIL-S but PASS\)' "label drift: XFAIL + plain PASS"
check "$out" 'A-13\(DEFERRED but has a test\)' "label drift: DEFERRED + test"
check "$out" 'FAIL +2 +A-04 A-15' "FAIL A-04 + A-15 (one of its two tests)"
check "$out" 'coverage: 13/17 plan IDs have a test; missing: none; orphans: B-01; deferred: A-05 A-13' "coverage: A-05/A-13 deferred listed, B-01 orphan reported, live/agent not missing"
check "$out" 'not run by qa.sh \(live/screen/agent/manual\): A-16 A-17 A-18' "live/screen/agent scenarios listed as not run by qa.sh"
logf=$(sed -n 's/^log: //p' <<<"$out"); [ -n "$logf" ] && [ -f "$logf" ] && { echo "ok   red run keeps + prints its log"; rm -f "$logf"; } || { echo "FAIL red run log"; fail=1; }
[ "$rc" = 1 ] && echo "ok   exit 1 on XPASS/FAIL" || { echo "FAIL exit $rc, want 1"; fail=1; }

# Kept results, notes and evidence (QA_KEEP_RESULTS).
check "$(cat "$w/runs/01.results" 2>/dev/null)" '^A-04 FAIL ' "kept results file has per-test lines"
check "$(cat "$w/runs/01.results.notes" 2>/dev/null)" '^A-02	DemoTests.swift:[0-9]+	' "notes keep expected-failure messages (file:line, no path)"
check "$(cat "$w/runs/01.results.notes" 2>/dev/null)" '^A-04	DemoTests.swift:[0-9]+	.*not equal' "notes keep real failure messages"
ev="$w/runs/01.results.evidence"
[ -f "$ev/A-01/then-output.txt" ] && [ -f "$ev/A-01/screen.png" ] && echo "ok   evidence kept for a passing test (text + screenshot)" || { echo "FAIL no evidence for passing A-01"; fail=1; }
check "$(cat "$ev"/A-01/test-*.json 2>/dev/null)" '"result": "PASS"' "per-test record (result, seconds) for PASS"
check "$(cat "$ev/run.json" 2>/dev/null)" '"command": "Scripts/qa.sh fast".*CLAUDE_CODE_QA_SELFTEST_LEAK' "run details: command + names of scrubbed variables"
grep -q leakvalue123 "$ev/run.json" && { echo "FAIL run details hold a variable value"; fail=1; } || echo "ok   run details hold no variable values"
check "$(cat "$ev/tests.tsv" 2>/dev/null)" '^A-04	Tests/DemoTests/DemoTests.swift:[0-9]+	test_A04_realFailure' "test locations (ID, file:line, test name)"

# Round report.
cp "$w/docs/qa/test-plan.md" "$w/plan.md"
sed -e 's/^A-01 PASS/A-01 FAIL/' -e 's/^A-06 SKIP/A-06 PASS/' "$w/runs/01.results" > "$w/runs/02.results"; : > "$w/runs/02.results.notes"
printf '%s\n' "$out" > "$w/runs/03.log"
mkdir -p "$w/evidence"; echo 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==' | base64 -d > "$w/evidence/a04.png"
# The demo is a git repo, so the report can tell a pushed commit (GitHub link) from a local one (local file link).
git -C "$w" init -q && printf '.build/\n.remote.git/\nhist/\ntmp/\n' > "$w/.git/info/exclude" && git -C "$w" add -A \
    && git -C "$w" -c user.name=qa -c user.email=qa@example.invalid commit -qm demo
sha=$(git -C "$w" rev-parse --short HEAD); full=$(git -C "$w" rev-parse HEAD)
cat > "$w/round.json" <<'EOF2'
{"app": "Demo", "round": 1, "date": "2026-01-01", "build": "selftest", "plan": "plan.md",
 "before": {"runs": ["runs/01.results"], "judgement": "not-ready", "why": "first run"},
 "after": {"runs": ["runs/0*.results", "runs/03.log"], "judgement": "not-ready", "why": "A-04 fails"},
 "recommendation": "back-to-dev", "backToDev": "code", "recommendationWhy": "fix A-04",
 "source": {"url": "https://github.com/example/demo", "commit": "abc1234"},
 "tests": {"A-04": {"name": "Adding two and two gives four", "summary": "Checked the sum of 2 and 2. It came out wrong."}},
 "inspections": {"A-17": {"result": "pass", "by": "agent", "note": "layout matches the plan"}},
 "evidence": {"A-04": [{"file": "evidence/a04.png", "caption": "screen at the failure", "step": "Expect"}]},
 "bugs": [{"id": "F-1", "title": "open bug", "scenarios": ["A-02"], "severity": "P1", "status": "open",
           "rootCause": "sum is off", "check": "REAL; fix CORRECT", "ticket": {"label": "#1", "url": "javascript:alert(1)"}}]}
EOF2
sed -i '' "s/abc1234/$sha/" "$w/round.json"
rep=$tpl/../scripts/qa-report.py
out2=$(python3 "$rep" "$w/round.json" --history "$w/hist" 2>&1); rc=$?
[ "$rc" = 0 ] && echo "ok   report generated" || { echo "FAIL report exit $rc: $out2"; fail=1; }
page=$(cat "$w/hist/round-01.html" 2>/dev/null)
row() { grep -qE "data-id='$1'[^>]* data-status='$2'" <<<"$page" && echo "ok   report: $1 is $2 ($3)" || { echo "FAIL report: $1 not $2 ($3)"; fail=1; }; }
row A-04 FAIL "real failure"
row A-15 FAIL "two tests on one ID: any FAIL wins"
row A-01 FLAKY "result differs between runs"
row A-06 PASS "slow tier: SKIP in fast + PASS in full is not flaky"
row A-02 XFAIL "known bug"
row A-16 NOTRUN "live tier: own status"
row A-17 PASS "agent-inspected, with a verdict"
check "$page" 'test_A15_partOne.*test_A15_partTwo|test_A15_partTwo.*test_A15_partOne' "report: both tests of A-15 listed"
check "$page" '<b>Expect</b> the sum is 5|<b>Expect</b>' "report: Setup/Expect bullets parse as steps"
check "$page" 'Adding two and two gives four' "report: the lead's plain name is the headline"
check "$page" 'Checked by agent' "report: inspection shown"
check "$page" '03.log</td><td>summary only' "report: a summary-only run is counted"
check "$page" 'real failure &lt;script&gt;' "report: plan text is escaped"
check "$page" 'href="round-01/evidence/after-01/A-01/then-output.txt"' "report: evidence of a passing test is linked"
check "$page" '<pre>sum\(1, 2\) = 3</pre>' "report: a text evidence file is shown inline, raw file secondary"
check "$page" 'Session variables removed</th><td>[0-9]+ agent/session variables removed' "report: run details as a table, removed variables only counted"
grep -q 'CLAUDE_CODE_QA_SELFTEST_LEAK' <<<"$page" && { echo "FAIL report: removed variable names shown"; fail=1; } || echo "ok   report: removed variable names not shown"
check "$page" "src=.data:image/png;base64," "report: the lead's screenshot is embedded"
check "$page" '<nav class=tabs>.*href=.#tab-summary.*href=.#tab-tests.*href=.#tab-bugs.*href=.#tab-plan.*href=.#tab-evidence' "report: tab nav with 5 tabs"
for t in summary tests bugs plan evidence; do check "$page" "<section class=tab id=.tab-$t." "report: section tab-$t"; done
check "$page" 'Independent check</th>.*REAL; fix CORRECT</td>' "report: bug check shown in the Bugs & fixes table"
check "$page" "<tr class=plan-s id='plan-A-04'" "report: plan ID link target exists in the plan tab"
check "$page" "data-id='A-04' data-p='P2' data-how='auto' data-topic='A' data-status='FAIL'" "report: test rows carry filter facets (priority, how, topic, status)"
check "$page" "id='plan-A-16' data-id='A-16' data-p='P2' data-how='live'" "report: plan rows carry filter facets"
check "$page" 'setup\("tab-tests", "details.t", true' "report: inline filter/sort script (progressive enhancement)"
check "$page" 'DemoTests.swift:[0-9]+</code> · <a href="[^"]*Tests/DemoTests/DemoTests.swift">local file</a> <span class=note>\(local, not pushed yet' "report: unpushed commit links the local file"
grep -q '/blob/' <<<"$page" && { echo "FAIL report: GitHub link for a commit that is not pushed"; fail=1; } || echo "ok   report: no GitHub link while the commit is not pushed"
git init -q --bare "$w/.remote.git" && git -C "$w" remote add origin "$w/.remote.git" && git -C "$w" push -q origin HEAD:main 2>/dev/null
python3 "$rep" "$w/round.json" --history "$w/hist" > /dev/null 2>&1
check "$(cat "$w/hist/round-01.html")" "example/demo/blob/$full/Tests/DemoTests/DemoTests.swift#L[0-9]+\">on GitHub at $sha" "report: once pushed, re-rendering links GitHub at the full sha"
[ -f "$w/hist/round-01/evidence/after-01/A-01/screen.png" ] && echo "ok   report: test screenshot copied" || { echo "FAIL screenshot not copied"; fail=1; }
cp="$w/hist/round-01/evidence/after-01/A-04/when-input.txt"
grep -q '\[redacted\]' "$cp" 2>/dev/null && ! grep -q tk_abcdef "$cp" && echo "ok   report: token in evidence scrubbed" || { echo "FAIL token not scrubbed in evidence copy"; fail=1; }
ec=$(cat "$cp" 2>/dev/null)
check "$ec" '~/x, Sources/Users/Bob.swift' "report: home path scrubbed, a repo dir named Users stays (anchored)"
check "$ec" '~/y, ~/z' "report: home paths behind a mount prefix are scrubbed too"
python3 - "$w/hist/round-01.html" <<'PY' && echo "ok   report: plain headlines, every ID link resolves, live not red" || fail=1
import re, sys
t = open(sys.argv[1]).read()
bad = [h for h in re.findall(r"<span class=nm>(.*?)</span>", t) if "`" in h]
miss = sorted({i for i in re.findall(r'href="#plan-([^"]+)"', t)} - set(re.findall(r"id='plan-([^']+)'", t)))
crit = re.search(r"No failing, broken or result-less test</td><td>.*?</td><td>(.*?)</td>", t).group(1)
if bad or miss or "A-16" in crit:
    print("FAIL headline backticks", bad, "unresolved", miss, "criteria", crit); sys.exit(1)
PY
grep -q 'href="javascript' <<<"$page" && { echo "FAIL report: non-http link kept"; fail=1; } || echo "ok   report: only http(s) links"
grep -qE 'src="https?://' <<<"$page" && { echo "FAIL report: external asset"; fail=1; } || echo "ok   report: no external assets"
grep -q "$HOME" <<<"$page" && { echo "FAIL report: home path leaked"; fail=1; } || echo "ok   report: no home path"
# A helper's non-ID dir inside a kept run's evidence (floor/<ID>/x.txt) must not break or show in the report.
mkdir -p "$w/runs/01.results.evidence/floor/A-01"; echo x > "$w/runs/01.results.evidence/floor/A-01/x.txt"
python3 "$rep" "$w/round.json" --history "$w/hist" > /dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ! grep -q 'floor' "$w/hist/round-01.html" && echo "ok   report: a non-ID evidence dir (floor/) is skipped" || { echo "FAIL report: non-ID evidence dir (rc $rc)"; fail=1; }
[ -f "$w/hist/index.html" ] && echo "ok   index.html written" || { echo "FAIL no index.html"; fail=1; }
sed -i '' -e 's/"judgement": "not-ready", "why": "A-04 fails"/"judgement": "beta", "why": "x"/' -e 's/"round": 1,/"round": 2,/' "$w/round.json"
out2=$(python3 "$rep" "$w/round.json" --history "$w/hist" 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out2" 'above what the results allow' "report refuses a judgement above the results" || { echo "FAIL over-judgement exit $rc"; fail=1; }
[ -e "$w/hist/round-02.json" ] && { echo "FAIL refused round was frozen"; fail=1; } || echo "ok   a refused round leaves nothing in the history"
sed -i '' -e 's/"judgement": "[a-z-]*", "why": "x"/"judgement": "not-recorded", "why": "x"/' "$w/round.json"
out2=$(python3 "$rep" "$w/round.json" --history "$w/hist" 2>&1); rc=$?
[ "$rc" = 1 ] && echo "ok   'not recorded' refused without import" || { echo "FAIL not-recorded accepted without import"; fail=1; }
sed -i '' -e 's/^{"app"/{"import": true, "app"/' "$w/round.json"
out2=$(python3 "$rep" "$w/round.json" --history "$w/hist" --keep-evidence 1 2>&1); rc=$?
[ "$rc" = 0 ] && check "$(cat "$w/hist/round-02.html")" 'Not recorded' "import: 'not recorded' verdict shown" || { echo "FAIL import round: $out2"; fail=1; }
[ ! -d "$w/hist/round-01/evidence" ] && check "$(cat "$w/hist/round-01.html")" 'rotated out' "evidence of older rounds rotates out" || { echo "FAIL rotation"; fail=1; }

# Agentless repeat runs: script decides pass/fail and flakes.
out2=$("$tpl/../scripts/qa-runs.sh" "$w" "$w/rr" r fast 2 QA_WORKERS=2 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out2" 'Verdict: RED' "qa-runs.sh: a red suite is RED, exit 1" || { echo "FAIL qa-runs exit $rc: $out2"; fail=1; }
check "$out2" 'Flakes \(result differs between runs\): none' "qa-runs.sh: same results twice = no flakes (A-15's two tests are one ID)"
[ -d "$w/rr/r-2.results.evidence" ] && echo "ok   qa-runs.sh keeps results + evidence per run" || { echo "FAIL qa-runs kept nothing"; fail=1; }
out2=$(QA_RUNS_FRESH=1 "$tpl/../scripts/qa-runs.sh" "$w" "$w/rr" r fast 1 QA_WORKERS=2 2>&1)
[ ! -e "$w/rr/r-2.log" ] && [ "$(grep -c '^| [0-9]' "$w/rr/r.summary.md")" = 1 ] && echo "ok   qa-runs.sh QA_RUNS_FRESH=1 drops the old runs of the prefix" || { echo "FAIL QA_RUNS_FRESH kept old runs"; fail=1; }
out2=$(QA_EVIDENCE_MAX_KB=0 QA_KEEP_RESULTS="$w/runs/cap.results" bash -c "cd '$w' && QA_WORKERS=2 Scripts/qa.sh fast --filter test_A01" 2>&1)
[ -f "$w/runs/cap.results.evidence/TRIMMED.txt" ] && [ ! -f "$w/runs/cap.results.evidence/A-01/then-output.txt" ] && ls "$w/runs/cap.results.evidence/A-01"/test-*.json >/dev/null 2>&1 \
    && echo "ok   evidence over the size cap: passing tests' files trimmed, records kept" || { echo "FAIL evidence cap"; fail=1; }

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

# 0.3.0: app build step (build_app), duplicate plan IDs, version check.
out=$(cd "$w" && TMPDIR="$w/tmp" QA_BUILD=1 QA_WORKERS=2 Scripts/qa.sh fast --filter 'test_A01' 2>&1); rc=$?
check "$out" 'app build: ok' "QA_BUILD=1 compiles the whole app (build_app)"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh full --filter 'test_A01' 2>&1)
grep -q 'app build' <<<"$out" && { echo "FAIL filtered full ran the app build"; fail=1; } || echo "ok   filtered full skips the app build"
sed 's/^    swift build    #/    echo "error: boom-marker"; false    #/' "$w/Scripts/qa.sh" > "$w/Scripts/qa-badbuild.sh"
sed 's/^FAIL_RE=.*/FAIL_RE=zzz-no-match/' "$w/Scripts/qa-badbuild.sh" > "$w/Scripts/qa-badre.sh"
grep -v '^FAIL_RE=' "$w/Scripts/qa-badbuild.sh" > "$w/Scripts/qa-oldconfig.sh"
awk '/^build_app\(\)/ { skip = 1 } skip && /^}/ { skip = 0; next } !skip' "$w/Scripts/qa.sh" > "$w/Scripts/qa-nobuild.sh"
chmod +x "$w/Scripts/qa-badbuild.sh" "$w/Scripts/qa-nobuild.sh" "$w/Scripts/qa-badre.sh" "$w/Scripts/qa-oldconfig.sh"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_BUILD=1 QA_WORKERS=2 Scripts/qa-badbuild.sh fast --filter 'test_A01' 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out" 'app build: FAILED' "a failing app build fails the run" || { echo "FAIL bad build exit $rc"; fail=1; }
check "$out" 'boom-marker' "FAIL_RE: the failing build's matching log line is printed"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_BUILD=1 QA_WORKERS=2 Scripts/qa-badre.sh fast --filter 'test_A01' 2>&1)
grep -q 'boom-marker' <<<"$out" && { echo "FAIL FAIL_RE ignored: unmatched line printed"; fail=1; } || echo "ok   FAIL_RE decides which log lines are printed"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_BUILD=1 QA_WORKERS=2 Scripts/qa-oldconfig.sh fast --filter 'test_A01' 2>&1)
check "$out" 'boom-marker' "an old CONFIG block without FAIL_RE falls back to the default"
grep -q 'unbound' <<<"$out" && { echo "FAIL old CONFIG: unbound variable"; fail=1; } || echo "ok   no unbound-variable error without FAIL_RE"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_BUILD=1 QA_WORKERS=2 Scripts/qa-nobuild.sh fast --filter 'test_A01' 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out" 'no build_app in the CONFIG block' "an old CONFIG without build_app fails the build step" || { echo "FAIL missing build_app exit $rc"; fail=1; }
rm -f "$w/Scripts/qa-badbuild.sh" "$w/Scripts/qa-nobuild.sh" "$w/Scripts/qa-badre.sh" "$w/Scripts/qa-oldconfig.sh" "$w"/tmp/qa-*.log
cp "$w/docs/qa/test-plan.md" "$w/plan.bak"
echo '#### A-01 | P2 | unit | GUARD | reused ID' >> "$w/docs/qa/test-plan.md"
out=$(cd "$w" && TMPDIR="$w/tmp" QA_WORKERS=2 Scripts/qa.sh fast --filter 'test_A01' 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out" 'duplicate plan IDs: A-01' "a duplicate plan ID fails the run" || { echo "FAIL duplicate ID exit $rc"; fail=1; }
mv "$w/plan.bak" "$w/docs/qa/test-plan.md"; rm -f "$w"/tmp/qa-*.log
ver=$(sed -nE 's/^[[:space:]]*"version":[[:space:]]*"([^"]+)".*/\1/p' "$here/.claude-plugin/plugin.json")
printf '{"plugins": {"padina-qa@padina": [{"version": "0.0.1"}]}}' > "$w/inst-old.json"
printf '{"plugins": {"padina-qa@padina": [{"version": "%s"}]}}' "$ver" > "$w/inst-same.json"
out=$("$here/skills/padina-qa/scripts/version-check.sh" "$w/inst-old.json" 2>&1); rc=$?
[ "$rc" = 1 ] && check "$out" "MISMATCH: this session loaded $ver, 0.0.1 is installed" "version check stops on a stale loaded skill" || { echo "FAIL version mismatch exit $rc"; fail=1; }
out=$("$here/skills/padina-qa/scripts/version-check.sh" "$w/inst-same.json" 2>&1); rc=$?
[ "$rc" = 0 ] && echo "ok   version check passes when loaded = installed" || { echo "FAIL version same exit $rc: $out"; fail=1; }

# 0.4.0: caller package, hook, change-focused rounds, version = changelog.
c=$w/caller-repo; mkdir -p "$c/Sources/Demo" "$c/Tests/DemoTests" "$c/Scripts" "$c/docs/qa" "$c/Caller/Tests/CallerTests"
cp "$tpl/qa.sh" "$c/Scripts/qa.sh"; sed -i '' 's/^CALLER_TEST_DIR=.*/CALLER_TEST_DIR=Caller/' "$c/Scripts/qa.sh"
cp "$tpl/swift/QACase.swift" "$c/Tests/DemoTests/"; cp "$tpl/swift/QACase.swift" "$c/Caller/Tests/CallerTests/"
echo 'public func sum(_ a: Int, _ b: Int) -> Int { a + b }' > "$c/Sources/Demo/Demo.swift"
cat > "$c/Package.swift" <<'EOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Demo", products: [.library(name: "Demo", targets: ["Demo"])], targets: [
    .target(name: "Demo"), .testTarget(name: "DemoTests", dependencies: ["Demo"])])
EOF
cat > "$c/Caller/Package.swift" <<EOF
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Caller", dependencies: [.package(path: "..")], targets: [
    .testTarget(name: "CallerTests", dependencies: [.product(name: "Demo", package: "$(basename "$c")")])])
EOF
printf 'import XCTest
final class DemoTests: QACase { func test_A01_ok() { XCTAssertTrue(true) } }
' > "$c/Tests/DemoTests/DemoTests.swift"
printf 'import XCTest
import Demo
final class CallerTests: QACase {
    func test_C01_callerWorks() { XCTAssertEqual(sum(1, 1), 2) }
    func test_plainFails() { XCTFail("not a scenario test: must not run") }
}
' > "$c/Caller/Tests/CallerTests/CallerTests.swift"
printf '#### A-01 | P1 | unit | GUARD | app side\n#### C-01 | P1 | unit | GUARD | caller side\n' > "$c/docs/qa/test-plan.md"
out=$(cd "$c" && QA_WORKERS=2 Scripts/qa.sh fast 2>&1); rc=$?
check "$out" 'PASS +2 ' "caller package: its scenario test runs and reports through the same QA_RESULTS"
check "$out" 'coverage: 2/2 plan IDs have a test; missing: none; orphans: none' "caller package: its scenario IDs count in coverage"
[ "$rc" = 0 ] && echo "ok   caller package: its non-scenario test is not run (exit 0)" || { echo "FAIL caller package run exit $rc"; echo "$out" | tail -5; fail=1; }
out=$(cd "$c" && QA_WORKERS=2 Scripts/qa.sh fast --filter 'test_C01' 2>&1); rc=$?
check "$out" 'PASS +1 ' "caller package: --filter reaches the caller; a filter matching nothing in the app is no error"
check "$out" 'test command exit 0' "caller package: the unmatched app filter does not turn the test command red"
hk=$here/hooks/hooks.json
out=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' "$hk" 2>&1) && out=$(sh -c "$out" 2>&1)
case $out in *"/padina-qa:padina-qa"*"run it yourself"*"every gate"*) echo "ok   hooks.json is valid JSON; the SessionStart hook tells agents to run the command themselves, gates kept" ;;
    *) echo "FAIL SessionStart hook output: $out"; fail=1 ;; esac
sk=$here/skills/padina-qa/SKILL.md
grep -q 'ref/change.md' "$sk" && grep -q 'ref/change.md' "$here/agents/qa-architect.md" && grep -q 'old ones are the regression' "$sk" && grep -q 'In the session that built the change' "$sk" && echo "ok   rounds target the change under test, the existing plan re-runs as regression" || { echo "FAIL change-under-test focus missing"; fail=1; }
grep -q 'Build on what exists, never start over' "$sk" && grep -qF "git branch -a --list '*qa/*'" "$sk" && echo "ok   setup looks for earlier plans, remote QA branches included" || { echo "FAIL prior-plan search missing"; fail=1; }
! grep -q 'origin/<base>' "$sk" "$here/skills/padina-qa/references/area-padina.md" && grep -q 'branch under test' "$here/skills/padina-qa/references/area-padina.md" && echo "ok   worktree is cut from the branch under test" || { echo "FAIL branch under test not wired"; fail=1; }
miss=; for f in "$here"/agents/*.md; do grep -q 'FULL section skeleton' "$f" || miss="$miss $(basename "$f")"; done
[ -z "$miss" ] && echo "ok   every agent writes the full section skeleton first" || { echo "FAIL skeleton rule missing:$miss"; fail=1; }
grep -q 'never read the worktree or run git in it' "$here/agents/qa-checker.md" && grep -q 'only raw external excerpts' "$sk" && echo "ok   blind checker: raw excerpts only, never the worktree" || { echo "FAIL blind-checker rules missing"; fail=1; }
grep -q 'Touched existing tests' "$here/skills/padina-qa/references/ledger-template.md" && grep -q 'PD-n pending' "$sk" && grep -q 'widen what reaches logs' "$here/agents/qa-reviewer.md" && echo "ok   touched tests, pending-PD fixes and the log-widening review are wired" || { echo "FAIL fix-loop rules missing"; fail=1; }
mk=$here/../.claude-plugin/marketplace.json
mv=$(python3 -c 'import json,sys; print(next((p.get("version", "") for p in json.load(open(sys.argv[1]))["plugins"] if p["name"] == "padina-qa"), "none"))' "$mk" 2>/dev/null || echo none)
if [ "$mv" = none ]; then echo "skip marketplace entry not found (running outside the marketplace repo)"
elif [ -z "$mv" ]; then echo "skip marketplace entry has no version field (plugin.json is the only place; nothing to compare)"
elif [ "$mv" = "$ver" ]; then echo "ok   marketplace entry version $mv matches plugin.json $ver"
else echo "FAIL plugin.json $ver vs marketplace $mv"; fail=1; fi
if [ -f "$here/../CHANGELOG.md" ]; then grep -q "padina-qa $ver" "$here/../CHANGELOG.md" && echo "ok   CHANGELOG has an entry for padina-qa $ver" || { echo "FAIL CHANGELOG lacks padina-qa $ver"; fail=1; }; fi
grep -q 'twin: ' "$here/README.md" && grep -q '^## Twin and differences' "$here/README.md" && echo "ok   README has the twin line and the Twin and differences section" || { echo "FAIL README twin text missing"; fail=1; }

n=$(for f in "$here"/agents/*.md; do sed -n '/^## Standing rules/,/^Return /p' "$f" | grep -v '^Return '; done | sort | uniq -c | awk '{print $1}' | sort -u | tr '\n' ' ')
nf=$(ls "$here"/agents/*.md | wc -l | tr -d ' ')
[ "$n" = "$nf " ] && echo "ok   standing rules identical in all $nf agents" || { echo "FAIL standing rules differ between agents ($n)"; fail=1; }

opus=$(grep -l '^model: opus$' "$here"/agents/*.md | xargs -n1 basename | tr '\n' ' ')
[ "$opus" = "qa-sizer.md " ] && echo "ok   only qa-sizer runs on opus" || { echo "FAIL opus agents: $opus"; fail=1; }

# 0.7.0: per-app QA history: format in the skill, location in the area file, read by the sizer
sz=$here/agents/qa-sizer.md
grep -q '^## QA history' "$sk" && grep -q 'history.jsonl' "$here/skills/padina-qa/references/area-padina.md" && grep -q 'tail -n 60 <history file>' "$sz" && grep -q '^- `Changes:`' "$sz" \
  && echo "ok   QA history wired: skill format, area location, sizer reads it and writes a risk line per change" || { echo "FAIL QA history wiring"; fail=1; }
ht=$(mktemp -d); app=$(grep -o "python3 -c 'import json,sys; print(json.dumps(json.loads(sys.argv\[1\])))'" "$sk" | head -1)
if [ -n "$app" ]; then
  eval "$app '{\"kind\": \"round\", \"found\": 0}'" >> "$ht/h.jsonl"; eval "$app 'not json'" >> "$ht/h.jsonl" 2>/dev/null
  n=$(python3 -c 'import json,sys; print(sum(1 for l in open(sys.argv[1]) if json.loads(l)["kind"] == "round"))' "$ht/h.jsonl" 2>/dev/null)
  [ "$n" = 1 ] && echo "ok   the documented history append writes one valid line and drops invalid JSON" || { echo "FAIL history append ($n lines)"; fail=1; }
else echo "FAIL history append command not found in SKILL.md"; fail=1; fi
rm -rf "$ht"

[ $fail = 0 ] && echo "selftest: all ok" || echo "selftest: FAILED"
exit $fail
