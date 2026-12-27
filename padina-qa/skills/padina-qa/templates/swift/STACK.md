# Stack note: Swift / XCTest (macOS)

The lead copies this file into `<run dir>/ref/STACK.md`; implementers, fixers and the architect read it there.

## Files
- `QACase.swift` (this folder) → copy into every test target that holds scenario tests.
- `QACaseSelfTest.swift` → copy next to it in phase 2, run once (command in its header), then delete the copy.
- `qa.sh` CONFIG for SwiftPM needs no change: `run_tests` = `swift test --parallel --num-workers $QA_WORKERS
  [--filter …]`, `build_app` = `swift build` (every target, executables too), `test_ids` greps
  `func test_<AREA><NN>[a-z]_`. Xcode-project apps: replace `run_tests` with the `xcodebuild test` line the repo
  already uses (no host app; app-hosted runs need the user's OK) and `build_app` with its `xcodebuild build` line.

## App consumed by another package of the repo
Scenarios about the calling side (a shared library package, an app-side wrapper) can live in the caller's own
SwiftPM package. Set `CALLER_TEST_DIR=<package dir, relative to the repo root>` in the CONFIG: `run_tests` then also
runs `swift test` there, only its scenario tests (`test_<AREA><NN>_…`; with `--filter`, the same filter, which may
also match its other tests), never its whole suite, and `test_ids` / `test_locations` read its dir too. Copy `QACase.swift` into its test target.

## Apps not built by SwiftPM (swiftc + build script, assert-based self-checks)
Seen in SmartHiddenBar: sources in the repo root, `build.sh` calls `swiftc`, tests are a `tests/main.swift` of
preconditions. Recipe:
- A QA package `qa/Package.swift` (one library target over the app's **pure** files, symlinked into
  `qa/Sources/<App>Core/`; one XCTest target `qa/Tests/<App>QATests/` with `QACase.swift`). Pure = no `@main`,
  no AppKit window/status-item setup; logic in such a file is a harness task (extract it, behaviour unchanged).
  Match the app's Swift language mode (`swiftSettings: [.swiftLanguageMode(.v5)]` when build.sh uses it).
- qa.sh CONFIG: `TEST_DIR=qa/Tests`; `run_tests` = `(cd qa && swift test --parallel --num-workers
  "${QA_WORKERS:-4}" ${2:+--filter "$2"})`, then (unfiltered only) the legacy self-check compiled with the same
  `swiftc` line build.sh uses; `build_app` = the script's compile-only mode (`CI=1 ./build.sh`: no install, no
  release signing, never launches the app). Files outside `qa/Sources` are compiled only by `build_app`.
- Baseline: the legacy self-check plus `build_app`, from `env -i` as below.

## Writing scenario tests
- Class: `final class <Area>QATests: QACase`. Name: `func test_Q01_<camelCase>()` for scenario `Q-01`
  (`test_Q01b_…` for `Q-01b`). One scenario per test method; the runner keys results by the name.
- Open bug: `knownBug("Q-02", "<forensics ref or issue>") { XCTAssert… }` around only the asserts that encode
  the bug. Setup failures: `XCTFail("HARNESS: <what>")` (stays a real failure).
- Slow (`it-slow`): first line `try slowOnly()`.
- If you override `tearDown()`, end it with `super.tearDown()` (QACase writes the result line there).
- A process the test spawns (built app/CLI) gets an explicit minimal environment: HOME and the app's state variable inside `sandbox`; never the inherited one.
- Files and state: `sandbox` (a per-test dir under `$QA_SANDBOX`) for every path the code under test writes.
- Settings: never `UserDefaults.standard` or the app's real suite. Code that can take a small protocol or closure
  gets an in-memory stand-in (a dictionary). Code that needs a real `UserDefaults` gets `defaults` from `QACase`:
  one fixed suite per test target, empty at the start, plist removed at the end. Never make your own suite
  (`qa.<UUID>`): each one leaves an empty plist in `~/Library/Preferences`. A changed `HOME` does NOT redirect
  `UserDefaults.standard`, `NSHomeDirectory()` or `FileManager` home URLs reliably: code that reads them must
  take the store/path as a parameter (a harness task in B1, smallest injection possible).
- `knownBug` takes a sync closure: `await` first, assert inside. `@MainActor` core types → `@MainActor final class
  <Area>QATests: QACase` with `async throws` methods:
  ```swift
  func test_Q03_x() async throws {
      let got = await model.load()
      knownBug("Q-03", "ref") { XCTAssertEqual(got, 3) }
  }
  ```
- Swift Testing (`@Test`) suites are not covered by `QACase`; write scenario tests in XCTest (both can live in
  one target).

## Pressing SwiftUI controls offscreen
A view in an `NSHostingView` inside a window that is never shown can be read and pressed in process: no click, focus or
screen. SwiftUI builds its accessibility tree only for an assistive app, so ask for it first, in the test process:
`NSApplication.shared.accessibilitySetValue(true, forAttribute: .init(rawValue: "AXEnhancedUserInterface"))`. Walk
`value(forKey: "accessibilityChildren")` (SwiftUI's nodes do not conform to `NSAccessibilityProtocol`), match
`accessibilityRole` (`AXButton`, `AXCheckBox`) and label or title, then `perform(Selector(("accessibilityPerformPress")))`
and run the run loop for ~0.2 s. Give the view closures that only record: a press runs the real action.

## Evidence
- `evidence("when-request.txt", text)` / `evidence("then-screen", png: data)` in a `QACase` test: kept in
  `$QA_EVIDENCE/<ID>/` for PASS and FAIL, linked in the round report (under the step its name starts with).
  Attach the key input and output of every scenario (a request, a state file before/after, a rendered value).
  Text over 64 KB is cut, a PNG over 2 MB is dropped. Fake data only: never tokens, real topics or user content.
- Screenshots only of UI the test itself drives in the sandbox (a view rendered to an image, or an app-hosted UI
  test the user OKed); never the real desktop.
- The helper also writes `test-<name>.json` (result, seconds) per test; `qa.sh` adds `run.json` (command,
  timings, exit, commit, names of scrubbed variables) and `tests.tsv` (ID → file:line) when `QA_KEEP_RESULTS` is set.

## Baseline (phase 0, before qa.sh is installed)
- Command: `env -i HOME="$HOME" PATH="$PATH" TMPDIR="$(mktemp -d)" <app state-dir variable>=<tmp> swift test >
  <run dir>/runs/00-baseline.log 2>&1`. Exclude a GUI/app-hosted test target with `--skip <Target>` (add the same to `run_tests` in qa.sh).
- Counts: XCTest `Executed N tests, with K skipped` (sum per bundle, ignore the duplicate "All tests" line) +
  Swift Testing `Test run with N tests in M suites` (ignore the 0-test lines).
- Env gates: `grep -rhoE 'environment\["[A-Z_]+"\]' Sources Tests | sort -u`. Scrub every gate that turns on
  live/GUI/real-state behaviour (add it to qa.sh `SCRUB_RE`) and point the app's state-dir variable at the
  sandbox in `run_tests`.

## Running
Only `Scripts/qa.sh fast|full [--filter '<Class or test regex>']` — it scrubs the environment and sets
`QA_SANDBOX` / `QA_RESULTS` / `QA_NOTES` (failure messages per ID; `QA_KEEP_RESULTS=<file>` keeps both for the round
report). A plain `swift test` skips the result lines and the coverage check.
Isolation is a denylist (`SCRUB_RE` in qa.sh) while the baseline starts from `env -i`: grep the app for env gates (§ Baseline) and add each to `SCRUB_RE`, else it reaches the tests through qa.sh.

Touched existing tests (phase 5/6): `swift test --filter '<TestClass>'` (or `--filter <TestClass>/<test>`) in the worktree for each non-scenario test file a fix edited, no `qa.sh`; run it in the same `env -i` form as § Baseline.
