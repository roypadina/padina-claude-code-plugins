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

# A Windows app's repo: its own checks, and no word about tap, cask or Mac app.
wa=$w/apps/Harbor-Windows; mkdir -p "$wa/.github/workflows"; git init -q -b main "$wa"
git -C "$wa" remote add origin "$w/roypadina/Harbor-Windows.git"
printf '#define AppName "Harbor"\n#define AppSlug "harbor-windows"\n#define AppId "{A}"\n#define RepoUrl "https://github.com/roypadina/Harbor-Windows"\n#include "padina.iss"\n' > "$wa/setup.iss"
printf 'jobs:\n  w:\n    uses: ./x/windows-app.yml\n' > "$wa/.github/workflows/ci.yml"
printf '## [1.2.0]\n- A.\n' > "$wa/CHANGELOG.md"
wstate() { # version
  printf '<!-- tag v<Version>) -->\n<Version>%s</Version>\n' "$1" > "$wa/Directory.Build.props"; git -C "$wa" add .
  PATH="$w/bin:$PATH" APPS_ROOT="$w/apps" TAP_WORK="$w/tap" SITE_WORK="$w/site" FAR_STATE_DIR="$w/state" bash "$here/release-state.sh" "$wa" 2>&1
}
has() { if grep -qE "$2" <<<"$out"; then echo "ok   $1"; else echo "FAIL $1"; echo "$out" | sed 's/^/       /'; fail=1; fi; }
hasnt() { if grep -qiE "$2" <<<"$out"; then echo "FAIL $1"; echo "$out" | sed 's/^/       /'; fail=1; else echo "ok   $1"; fi; }
git -C "$wa" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x
out=$(wstate 1.2.0)
has   "Windows repo is recognised"      '^OK +repo: Harbor 1\.2\.0 \(harbor-windows\)'
has   "Windows: release not cut"        '^GAP +tag v1\.2\.0 missing'
has   "Windows: ends with its summary"  '^== [0-9]+ GAP'
hasnt "Windows: no Mac checks"          'cask|homebrew| tap |info\.plist|/Applications|sparkle|wiki '
out=$(wstate 1.2.0-beta)
has   "Windows: a version with an ending" '^GAP +repo: .*never update again'
exit $fail
