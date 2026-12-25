#!/bin/bash
# Self-test of release-state.sh's support-card CHANGELOG check: a throwaway app repo in a temp dir, gh stubbed.
# Usage: scripts/selftest.sh   (needs git; touches nothing outside the temp dir)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/release-state-selftest.XXXXXX"); w=$(cd "$w" && pwd -P)
trap 'rm -rf "$w"' EXIT
fail=0
mkdir -p "$w/bin" "$w/apps/demo"
printf '#!/bin/sh\nexit 1\n' > "$w/bin/gh"; chmod +x "$w/bin/gh"
git init -q "$w/apps/demo"; touch "$w/apps/demo/Package.swift"
git -C "$w/apps/demo" remote add origin "$w/roypadina/demo.git"
run() { # want(gap|clean) name changelog
  printf '%b' "$3" > "$w/apps/demo/CHANGELOG.md"
  got=clean
  out=$(PATH="$w/bin:$PATH" APPS_ROOT="$w/apps" TAP_WORK="$w/tap" SITE_WORK="$w/site" FAR_STATE_DIR="$w/state" \
    bash "$here/release-state.sh" "$w/apps/demo" 2>&1)
  grep -q '^GAP .*support card' <<<"$out" && got=gap
  if [ "$got" = "$1" ]; then echo "ok   $2"; else echo "FAIL $2 (got $got)"; fail=1; fi
}
run gap   "Unreleased mentions Ko-fi"      '## [Unreleased]\n- The KO-FI card waits.\n## [1.0.0]\n- A.\n'
run gap   "top entry mentions support card" '## [Unreleased]\n## [1.0.0]\n### Fixed\n- The Support card waits.\n'
run gap   "tip card, no Unreleased"         '## [1.0.0]\n- The tip card is smaller.\n'
run clean "older entries are left alone"    '## [Unreleased]\n## [1.1.0]\n- A.\n## [1.0.0]\n- Ko-fi card added.\n'
run clean "tooltip card is not a tip card"  '## [1.0.0]\n- The tooltip card closes.\n'
exit $fail
