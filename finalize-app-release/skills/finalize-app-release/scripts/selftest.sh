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
# Independent fixtures for legacy guides and for either kit on its own.
guide="$here/../references/guide-kit/Sources/GuideKit"
update="$here/../references/update-kit/Sources/UpdateKit"
demo="$w/apps/demo"
kitstate() {
  git -C "$demo" add .
  PATH="$w/bin:$PATH" APPS_ROOT="$w/apps" TAP_WORK="$w/tap" SITE_WORK="$w/site" FAR_STATE_DIR="$w/state" \
    bash "$here/release-state.sh" "$demo" 2>&1
}
out=$(kitstate); hasnt "no kit: no kit drift check" 'kit drift|Changelog.swift missing'
cp "$guide"/Guide{State,Window,Content}.swift "$demo/"
printf '\nstruct GuideVersion {}\n' >> "$demo/GuideState.swift"
out=$(kitstate); hasnt "legacy guide: no separate changelog required" 'Changelog.swift missing'
cp "$guide/GuideState.swift" "$demo/"
out=$(kitstate); has "new guide: missing changelog" '^GAP +guide: Changelog.swift missing'
cp "$guide/Changelog.swift" "$demo/"
out=$(kitstate); hasnt "canonical guide: no drift" 'kit drift|Changelog.swift missing'
printf '\n// drift\n' >> "$demo/Changelog.swift"
out=$(kitstate); has "guide: changelog drift" '^WARN +guide: kit drift in Changelog.swift'

mkdir -p "$w/apps/Updater"; demo="$w/apps/Updater"
git init -q "$demo"; touch "$demo/Package.swift"
git -C "$demo" remote add origin "$w/roypadina/Updater.git"
cp "$update/UpdateChoice.swift" "$demo/"
out=$(kitstate); has "updates only: missing notice" '^GAP +updates: UpdateNotice.swift missing'
has "updates only: missing changelog" '^GAP +updates: Changelog.swift missing'
cp "$update/"*.swift "$demo/"
out=$(kitstate); hasnt "updates only: canonical files" 'kit drift|^GAP +updates:'
printf '\n// drift\n' >> "$demo/UpdateNoticePanel.swift"
out=$(kitstate); has "updates only: panel drift" '^WARN +updates: kit drift in UpdateNoticePanel.swift'
printf '\n// drift\n' >> "$demo/Changelog.swift"
out=$(kitstate); has "updates only: changelog drift" '^WARN +updates: kit drift in Changelog.swift'

history="$here/../references/history-kit/Sources/HistoryKit"
mkdir -p "$w/apps/History"; demo="$w/apps/History"
git init -q "$demo"; touch "$demo/Package.swift"
git -C "$demo" remote add origin "$w/roypadina/History.git"
out=$(kitstate); hasnt "no history: no history check" '^GAP +notification history:'
cp "$history/NoticeHistory.swift" "$demo/"
out=$(kitstate); has "history core only: missing timeline" '^GAP +notification history: NoticeTimeline.swift missing'
git -C "$demo" rm -q -f NoticeHistory.swift
cp "$history/NoticeHistoryView.swift" "$demo/"
out=$(kitstate); has "history view only: missing core" '^GAP +notification history: NoticeHistory.swift missing'
git -C "$demo" rm -q -f NoticeHistoryView.swift
cp "$history/NoticeHistory.swift" "$history/NoticeTimeline.swift" "$demo/"
out=$(kitstate); hasnt "history with the app's own list" 'kit drift|^GAP +notification history:'
cp "$history/NoticeHistoryView.swift" "$demo/"
out=$(kitstate); hasnt "history: canonical files" 'kit drift|^GAP +notification history:'
printf '\n// drift\n' >> "$demo/NoticeHistory.swift"
printf '\n// drift\n' >> "$demo/NoticeHistoryView.swift"
out=$(kitstate); has "history: core drift" '^WARN +notification history: kit drift in NoticeHistory.swift'
has "history: view drift" '^WARN +notification history: kit drift in NoticeHistoryView.swift'

git -C "$wa" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x
out=$(wstate 1.2.0)
has   "Windows repo is recognised"      '^OK +repo: Harbor 1\.2\.0 \(harbor-windows\)'
has   "Windows: release not cut"        '^GAP +tag v1\.2\.0 missing'
has   "Windows: ends with its summary"  '^== [0-9]+ GAP'
hasnt "Windows: no Mac checks"          'cask|homebrew| tap |info\.plist|/Applications|sparkle|wiki '
out=$(wstate 1.2.0-beta)
has   "Windows: a version with an ending" '^GAP +repo: .*never update again'

# An app with a Windows version: Mac changes without an answer are a GAP in both repos, "to do" lines only a note.
printf 'Harbor Harbor-Windows\n' > "$w/pairs"; export FAR_WINDOWS_APPS="$w/pairs"
cat > "$w/bin/gh" <<'GH'
#!/bin/bash
# Answers as gh does after -q. $GH_ISSUE, $GH_LOG, $GH_LIST, $GH_PUSHED, $GH_TWIN, $GH_OPEN, $GH_REL come from the test.
case "$*" in
  *"run list"*"-w Twin"*) case "$*" in *Harbor-Windows*) echo "$GH_TWIN" ;; esac ;;
  *"run view 77 "*Harbor-Windows*--log*) [ "$GH_LOG" != none ] && printf '%b' "$GH_LOG" ;;
  *"run list"*"-e push"*) echo "$GH_PUSHED" ;;
  *"issue list"*"-s open -L"*) printf '%s' "${GH_OPEN-[]}"; [ -n "${GH_OPEN-[]}" ] ;;
  *"release list"*publishedAt*) echo "$GH_REL" ;;
  *"issue list"*Harbor-Windows*) printf '%s' "$GH_ISSUE" ;;
  *"issue list"*) ;;
  *MAC-CHANGES.md*) [ -n "$GH_LIST" ] && printf '%b' "$GH_LIST" ;;
  *) exit 1 ;;
esac
GH
T='twin / twin\tUNKNOWN STEP\t2026-12-29T09:00:01.1Z '
export GH_LOG="${T}HEAD is now at f9\n${T}- not in the list\n${T}Twin check passed.\n"
export GH_TWIN='success 2026-12-29T09:00:00Z 77' GH_PUSHED='2026-12-29T08:00:00Z' GH_ISSUE='' GH_LIST='| What | Mac | Date | State |\n|---|---|---|---|\n| Quiet hours | `abc1234` | 2026-12-29 | to do |  \r\n| Old | `abc1235` | 2026-12-29 | done `abc1236` |\n'
GH_REL="$(date -u -v-2d '+%Y-%m-%dT%H:%M:%SZ') v1.1.0"; export GH_REL
out=$(wstate 1.2.0);                      has "2 days after a release: wait"   '^WARN +release rhythm: v1\.1\.0'
out=$(FAR_URGENT="it crashes" wstate 1.2.0); has "2 days after, urgent"        '^OK +release rhythm: urgent, it crashes'
GH_REL="$(date -u -v-8d '+%Y-%m-%dT%H:%M:%SZ') v1.1.0"
out=$(wstate 1.2.0);                      has "8 days after a release: fine"   '^OK +release rhythm: v1\.1\.0'
git -C "$wa" tag v1.1.0; GH_REL="$(date -u -v-2d '+%Y-%m-%dT%H:%M:%SZ') v1.1.0"
out=$(wstate 1.2.0);                      hasnt "HEAD is the release: silent"  'release rhythm'
git -C "$wa" tag -d v1.1.0 >/dev/null; unset GH_REL
out=$(wstate 1.2.0)
has   "answered: nothing open"            '^OK +twin: Harbor-Windows has nothing open'
has   "to do is a note"                   '^INFO +twin: still to do in Harbor-Windows \(1\)'
has   "to do is named"                    '^ +Quiet hours .*abc1234'
hasnt "to do and answers are no GAP"      '^GAP +twin'
hasnt "done is not to do"                 '^ +Old '
mkdir -p "$w/apps/Harbor"; git init -q -b main "$w/apps/Harbor"; touch "$w/apps/Harbor/Package.swift"
git -C "$w/apps/Harbor" remote add origin "$w/roypadina/Harbor.git"
export GH_ISSUE=$'Old text\n\n- [abc1237](https://x) 2026-12-29 `Sounds per topic`' GH_PUSHED='2026-12-29T09:00:01Z'
out=$(PATH="$w/bin:$PATH" APPS_ROOT="$w/apps" TAP_WORK="$w/tap" SITE_WORK="$w/site" FAR_STATE_DIR="$w/state" bash "$here/release-state.sh" "$w/apps/Harbor" 2>&1)
has   "Mac repo: no answer is a GAP"      '^GAP +twin: changes in Harbor without an answer'
has   "Mac repo: the change is named"     '^ +\[abc1237\].*Sounds per topic'
has   "Mac repo: an old check is a GAP"   '^GAP +twin: Harbor-Windows was checked before the last push'
export GH_ISSUE='' L=$GH_LOG
GH_LOG="${T}HEAD is now at f9\n${T}Open changes in roypadina/Harbor: 2. An issue is opened when one has waited for 24 hours.\n${T}\n${T}- \`Quiet days\`\n${T}- [abc1238](https://x) 2026-12-29 \`Louder\`\n${T}\n${T}Twin check passed.\n${T}- not in the list\n"
out=$(wstate 1.2.0)
has   "a young change has no issue, but is a GAP" '^GAP +twin: changes in Harbor without an answer'
has   "young: a line of the list"         '^ +`Quiet days`$'
has   "young: a commit"                   '^ +\[abc1238\].*Louder'
hasnt "young: only the list"              'not in the list|^OK +twin: Harbor-Windows'
GH_LOG=none
out=$(wstate 1.2.0); has "an unreadable run is a GAP" '^GAP +twin: could not read the open changes of Harbor-Windows'
GH_LOG=$L
out=$(wstate 1.2.0); hasnt "an old check is never all clear" '^OK +twin: Harbor-Windows'
export GH_LIST=''
out=$(wstate 1.2.0); has "a missing list is a GAP" '^GAP +twin: could not read MAC-CHANGES.md'
# Open issues: ours with a note when older than the release, outside people's apart. A report from inside an app is an outside person's.
iss() { printf '{"number":%s,"title":"%s","author":{"login":"%s","is_bot":%s},"createdAt":"%s"}' "$@"; }
export GH_REL='2026-12-20T08:00:00Z v1.2.0' GH_OPEN="[$(iss 1 'Left over' roypadina false 2026-12-19T08:00:00Z),$(iss 2 'Next idea' roypadina false 2026-12-21T08:00:00Z),$(iss 3 'Review changes' app/github-actions true 2026-12-19T08:00:00Z),$(iss 4 'It crashes' app/roypadina-app-feedback true 2026-12-19T08:00:00Z),$(iss 5 'Test report, please ignore' app/roypadina-app-feedback true 2026-12-19T08:00:00Z),$(iss 6 'More languages' someone false 2026-12-19T08:00:00Z)]"
out=$(wstate 1.2.0)
has   "issues: four are ours"             '^INFO +issues: 4 open one\(s\) that we'
has   "issues: two are from outside"      '^INFO +issues: 2 open one\(s\) from outside'
has   "issues: ours, before the release"  '^ +#1 .*Left over \(older than v1\.2\.0'
has   "issues: a tool's"                  '^ +#3 .*older than'
has   "issues: a test report"             '^ +#5 .*older than'
has   "issues: ours, after the release"   '^ +#2 2026-12-21 Next idea$'
has   "issues: an app user's report"      '^ +#4 2026-12-19 It crashes$'
has   "issues: an outside person's"       '^ +#6 2026-12-19 More languages$'
export GH_REL=''
out=$(wstate 1.2.0); hasnt "issues: no release, no note" 'older than'
export GH_OPEN='[]'
out=$(wstate 1.2.0); has "issues: none open" '^OK +issues: none open'
export GH_OPEN=''
out=$(wstate 1.2.0); has "issues: unreadable is no all clear" '^WARN +issues: could not read'
printf '# none\n' > "$w/pairs"
out=$(wstate 1.2.0); has "a Windows repo that is not listed is a GAP" '^GAP +twin: Harbor-Windows is not in references'
exit $fail
