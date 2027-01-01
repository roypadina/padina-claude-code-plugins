#!/bin/bash
# release-state.sh — read-only snapshot of one app's release state: version everywhere, tag,
# GitHub release, Homebrew tap, README/wiki/CHANGELOG, transparent screenshots, demo GIF + site video, Ko-fi,
# usage-data settings snapshot vs the relay allow-list, local install, last stamp.
# A plugin marketplace repo (.claude-plugin/marketplace.json) gets its own checks instead: per plugin —
# listed, version bumped after its last change, CHANGELOG line, READMEs, wiki page + Home + sidebar, and
# the installed version in each Claude config dir — plus wiki push state and the site card.
#
# A Windows app's repo (<App>-Windows) gets its own checks instead: repo, version, tag, release with setup + signed feed.
# An app with a Windows version (references/windows-apps.txt), from either repo: Mac changes without an answer (GAP), the Windows to-do list (INFO).
#
#   release-state.sh [repo-dir]            report (default: current dir)
#   release-state.sh [repo-dir] --stamp    record "finalized" for the current state
#
# Every repo: the open issues, ours (with a note when older than the newest release) and those from outside people (INFO).
#
# Prints OK / GAP / WARN / INFO lines and a summary. Always exits 0 — it reports, the agent decides.
# Only network/side effects: `git fetch --tags`, `git ls-remote`, `gh` reads, a relay KV read (`bin/add-app --show`) when the relay repo has no config for the app;
# dark previews in $TMPDIR/release-state-dark.
# Overrides: APPS_ROOT (where personal apps live), TAP_WORK (tap working copy), SITE_WORK (marketing-site
# repo, default $APPS_ROOT/roypadina-apps), RELAY_WORK (app-feedback-relay clone, default $APPS_ROOT/app-feedback-relay), FAR_STATE_DIR (stamp dir), FAR_CLAUDE_DIRS (Claude config
# dirs whose installed plugin versions are compared, default ~/.claude ~/.claude-work2 ~/.claude3), FAR_WINDOWS_APPS (the list of apps with a Windows version).

OWNER=roypadina
TAP_SLUG=$OWNER/homebrew-tap
TAP_WORK=${TAP_WORK:-$HOME/Code/Padina/homebrew-tap}
APPS_ROOT=${APPS_ROOT:-$HOME/Code/Padina}
SITE_WORK=${SITE_WORK:-$APPS_ROOT/roypadina-apps}
KOFI="ko-fi.com/$OWNER"
STATE_DIR=${FAR_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/finalize-app-release}

STAMP=0; DIR=.
for a in "$@"; do case $a in --stamp) STAMP=1 ;; *) DIR=$a ;; esac; done

GAPS=0; WARNS=0
ok()   { echo "OK    $*"; }
gap()  { echo "GAP   $*"; GAPS=$((GAPS+1)); }
warn() { echo "WARN  $*"; WARNS=$((WARNS+1)); }
info() { echo "INFO  $*"; }
SELF_DIR=$(cd "$(dirname "$0")" && pwd)  # before any cd into the repo
# Stamp or compare the 4-field fingerprint $1, print the summary, exit.
finish() {
  local FP=$1 SF="$STATE_DIR/$(basename "$R")"
  if [ $STAMP = 1 ]; then
    mkdir -p "$STATE_DIR" && echo "$FP $(date +%F)" > "$SF" && info "stamped: $FP"
    [ $GAPS -gt 0 ] && warn "stamped with $GAPS open GAP(s) — only right if the user accepted them"
  elif [ -z "${TWINGAP:-}" ] && [ -f "$SF" ] && [ "$(cut -d' ' -f1-4 "$SF")" = "$FP" ]; then
    info "STAMP MATCH — finalized on $(cut -d' ' -f5 "$SF"), nothing changed since (repo, wiki, tap)"
  else
    info "stamp: ${SF/#$HOME/~} $( [ -f "$SF" ] && echo "$([ -n "${TWINGAP:-}" ] && echo "does not count: changes without an answer" || echo "is stale") ($(cat "$SF"))" || echo "none")"
  fi
  echo "== $GAPS GAP, $WARNS WARN"
  exit 0
}

R=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || { echo "not a git repo: $DIR"; exit 0; }
cd "$R" || exit 0
TOKEN=$(env -u GITHUB_TOKEN command gh auth token -u $OWNER 2>/dev/null)
GH() { env -u GITHUB_TOKEN GH_TOKEN="$TOKEN" command gh "$@"; }

# A Windows app has a repo of its own, <App>-Windows. Nothing below the Windows part (tap, cask, Info.plist, site) is about it.
is_windows() { case $SLUG in *-[Ww]indows) true ;; *) false ;; esac; }

# the support / tip card is never announced (SKILL § B3): [Unreleased] and the newest version entry
card_check() {
  local KC
  [ -f CHANGELOG.md ] || return 0
  KC=$(awk '/^## /{ if ($0 !~ /[Uu]nreleased/ && ++n > 1) exit; f=1 } f' CHANGELOG.md \
    | grep -iE -m1 'ko-?fi|(^|[^a-z])(support|tip) (card|popup|prompt)')
  [ -n "$KC" ] && gap "CHANGELOG mentions the support card — never announced, delete the line: ${KC:0:100}"
}

# ---------- repo ----------
REMOTE=$(git remote -v | awk -v o="$OWNER/" 'index($2,o) && /\(push\)/ {print $1; exit}')
SLUG=""; VIS=""
if [ -n "$REMOTE" ]; then
  SLUG=$(git remote get-url "$REMOTE" | sed -E "s#.*[:/]$OWNER/([^/]+)\$#\\1#; s#\\.git\$##")
  VIS=$(GH repo view "$OWNER/$SLUG" --json visibility -q .visibility 2>/dev/null)
fi
# Personal apps only: a repo under APPS_ROOT, pushed to the personal account, that is in the tap or
# looks like a Mac app (a new one headed there). Anything else → SKIP, so callers can run it blindly.
case "$R/" in "$APPS_ROOT"/*) ;; *) echo "SKIP  $R is not under $APPS_ROOT — not a personal app"; exit 0 ;; esac
[ -z "$REMOTE" ] && { echo "SKIP  no $OWNER/* remote — not on the personal GitHub account"; exit 0; }
case $SLUG in homebrew-tap|*.wiki) echo "SKIP  $SLUG is not an app repo"; exit 0 ;; esac
grep -qisE "github\.com/$OWNER/$SLUG([/\"]|\.git)" "$TAP_WORK"/Casks/*.rb "$TAP_WORK"/Formula/*.rb 2>/dev/null \
  || [ -e Package.swift ] || [ -e Info.plist ] || compgen -G '*.xcodeproj' >/dev/null \
  || [ -f .claude-plugin/marketplace.json ] || is_windows \
  || { echo "SKIP  $OWNER/$SLUG is not in the tap and has no Mac app project"; exit 0; }
BRANCH=$(git branch --show-current)
echo "== $(basename "$R")  repo=$OWNER/$SLUG remote=$REMOTE visibility=${VIS:-?} branch=$BRANCH"

DIRTY=$(git status --porcelain | wc -l | tr -d ' ')
[ "$DIRTY" = 0 ] && ok "working tree clean" || warn "working tree: $DIRTY uncommitted/untracked path(s)"

if [ -n "$REMOTE" ]; then
  git fetch -q --tags "$REMOTE" 2>/dev/null
  SRV=$(git ls-remote "$REMOTE" "refs/heads/$BRANCH" 2>/dev/null | cut -f1)
  if [ -z "$SRV" ]; then warn "branch $BRANCH not on $REMOTE"
  elif [ "$SRV" = "$(git rev-parse HEAD)" ]; then ok "$BRANCH pushed (server = HEAD)"
  else gap "$BRANCH differs from server ($REMOTE): unpushed or behind"; fi
  [ "$BRANCH" != main ] && warn "on branch $BRANCH, releases ship from main"
  EMAIL=$(git config user.email)
  case $EMAIL in *@users.noreply.github.com) ok "commit email is the GitHub noreply address" ;;
    *) gap "commit email '$EMAIL' — GitHub email privacy rejects the push; set the repo-local noreply address" ;; esac
fi

# Parallel sessions: optional registry CLI (APPS_ROOT/.claude/bin/app-work); absent → no line. Its `check` exits 0 only for the release lead.
AW=${FAR_APP_WORK:-$APPS_ROOT/.claude/bin/app-work}
# After the release, `app-work done` clears the entry: "(no entry)" on a tagged HEAD is the normal end state.
[ -x "$AW" ] && { AWS=$("$AW" check "$(basename "$R")" 2>&1) && ok "app-work: $AWS" || {
  case $AWS in *"(no entry)"*) [ -n "$(git tag --points-at HEAD 'v[0-9]*')" ] \
    && info "app-work: no claim (HEAD is a release tag, done) - claim before new edits" || gap "app-work: $AWS" ;;
  *) gap "app-work: $AWS" ;; esac; }; }

# ---------- twin: the same app for Windows, in its own repo ----------
read -r MACR WINR < <(awk -v s="$SLUG" '$1 == s || $2 == s' "${FAR_WINDOWS_APPS:-$SELF_DIR/../references/windows-apps.txt}")
[ -z "$WINR" ] && { is_windows || grep -qs "^ *repo: *$OWNER/" .github/workflows/twin.yml; } && gap "twin: $SLUG is not in references/windows-apps.txt, so nobody asks which Mac changes it needs"
[ -n "$WINR" ] && for T in "$MACR" "$WINR"; do
  TR=$(GH run list -R "$OWNER/$T" -w Twin -b main -L 1 --json conclusion,status,createdAt,databaseId \
    -q '.[0] | (if .conclusion == "" then .status else .conclusion end) + " " + .createdAt + " " + (.databaseId | tostring)' 2>/dev/null)
  RUN=${TR##* }; TR=${TR% *}
  if [ -z "$TR" ]; then
    [ "$T" = "$MACR" ] && info "twin: $T has no Twin check, so changes made first on Windows are not listed" || gap "twin: could not read the Twin run of $T"
    continue; fi
  # The run's log lists every open change; the issue comes only after a day. A repo with an older check has them only in the issue.
  TL=$(GH run view "$RUN" -R "$OWNER/$T" --log 2>/dev/null) && TI=$(GH issue list -R "$OWNER/$T" -l twin -s open --json body -q '.[].body' 2>/dev/null) \
    || { gap "twin: could not read the open changes of $T (Twin run $RUN, $TR)"; continue; }
  TL=$(awk -F'\t' '{ sub(/^[^ ]* ?/, "", $3); $0 = $3 } /^Open changes in /{ on = 1; next } on && /^- /{ print; next } on && !/^\r?$/{ exit }' <<<"$TL")
  TI=${TL:-$(grep -E '^(- |and [0-9]+ more)' <<<"$TI")}
  case $TR in "success "*) ;; *) gap "twin: the Twin check of $T is not green ($TR): gh run view shows why" ;; esac
  if [ "$T" = "$WINR" ]; then
    PUSHED=$(GH run list -R "$OWNER/$MACR" -b main -e push -L 1 --json createdAt -q '.[0].createdAt' 2>/dev/null)
    STALE=""; [ -n "$PUSHED" ] && ! [[ "$PUSHED" > "${TR#* }" ]] || STALE=1
    [ -n "$STALE" ] && gap "twin: $T was checked before the last push to $MACR: gh workflow run Twin -R $OWNER/$T, wait for it, run this again"
    [ -n "$TI" ] && TWINGAP=1 && gap "twin: changes in $MACR without an answer, ask the user (§ Step 1b; from the Twin run of $T):" && sed -E 's/^(- )?/        /' <<<"$TI"
    TODO=$(GH api "repos/$OWNER/$T/contents/MAC-CHANGES.md" -H 'Accept: application/vnd.github.raw' 2>/dev/null) || gap "twin: could not read MAC-CHANGES.md of $T"
    TODO=$(sed -nE 's/^[[:space:]]*\|[[:space:]]*(.*[^[:space:]])[[:space:]]*\|[[:space:]]*to do[[:space:]]*\|[[:space:]]*$/        \1/p' <<<"$TODO")
    [ -n "$TODO" ] && info "twin: still to do in $T ($(wc -l <<<"$TODO" | tr -d ' ')), never blocks a Mac release:" && echo "$TODO"
  elif [ -n "$TI" ]; then gap "twin: changes made on Windows that nobody has looked at (from the Twin run of $T):" && sed -E 's/^(- )?/        /' <<<"$TI"; fi
  case $TR/$TI$STALE in "success "*/) ok "twin: $T has nothing open (run of ${TR#success })" ;; esac
done

# ---------- open issues: ours are closed once handled (SKILL § G 17b), outside people's are the user's decision ----------
# Ours = opened by the owner or a bot. A report sent from inside an app also comes from a bot, but from an outside person; the test reports are ours.
RELAT=$(GH release list -R "$OWNER/$SLUG" --exclude-drafts -L 1 --json tagName,publishedAt -q '.[] | .publishedAt + " " + .tagName' 2>/dev/null)
# At most one release a week per app (Roy, 2026-12-31). FAR_URGENT="why" = an urgent one. Silent when HEAD is the released commit.
RELS=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "${RELAT%% *}" +%s 2>/dev/null)
if [ -n "$RELS" ] && [ "$(git rev-parse -q --verify "refs/tags/${RELAT#* }^{commit}")" != "$(git rev-parse HEAD)" ]; then
  if [ $(( $(date +%s) - RELS )) -ge 604800 ]; then ok "release rhythm: ${RELAT#* } is 7 days old or more"
  elif [ -n "${FAR_URGENT:-}" ]; then ok "release rhythm: urgent, $FAR_URGENT"
  else warn "release rhythm: ${RELAT#* } came out ${RELAT%%T*}, the next release waits until $(date -r $((RELS + 604800)) '+%Y-%m-%d %H:%M') (urgent fix: FAR_URGENT=\"why\")"; fi
fi
if ISS=$(GH issue list -R "$OWNER/$SLUG" -s open -L 200 --json number,title,author,createdAt 2>/dev/null); then
  ISS=$(jq -r --arg o "$OWNER" --arg at "${RELAT%% *}" --arg tag "${RELAT#* }" '.[]
    | (if .author.login == "app/roypadina-app-feedback" then (.title | test("^test report"; "i")) else .author.login == $o or .author.is_bot end) as $ours
    | (if $ours then "ours" else "theirs" end) + "        #\(.number) \(.createdAt[:10]) \(.title[:100])"
      + (if $ours and .createdAt < $at then " (older than \($tag): handled? close it)" else "" end)' <<<"$ISS")
  OURS=$(sed -n 's/^ours//p' <<<"$ISS"); THEIRS=$(sed -n 's/^theirs//p' <<<"$ISS")
  [ -n "$OURS" ] && info "issues: $(wc -l <<<"$OURS" | tr -d ' ') open one(s) that we, our tools or our tests opened (§ G 17b):" && echo "$OURS"
  [ -n "$THEIRS" ] && info "issues: $(wc -l <<<"$THEIRS" | tr -d ' ') open one(s) from outside people, the user decides:" && echo "$THEIRS"
  [ -z "$ISS" ] && ok "issues: none open"
else warn "issues: could not read the open issues of $SLUG"; fi

# ---------- plugin marketplace: its own checks, then stop (the app sections below do not apply) ----------
# An app repo that also ships its own Claude Code plugin (agents-messager) has a marketplace.json too: app checks win.
if [ -f .claude-plugin/marketplace.json ] && [ ! -f Package.swift ] && ! compgen -G '*.xcodeproj' >/dev/null; then
  MKT=$(jq -r .name .claude-plugin/marketplace.json)
  WIKI="$(dirname "$R")/$SLUG.wiki"; [ -d "$WIKI/.git" ] || WIKI=""
  WSRV=$(git ls-remote "https://github.com/$OWNER/$SLUG.wiki.git" HEAD 2>/dev/null | cut -f1)
  if [ -z "$WIKI" ]; then
    [ -n "$WSRV" ] && gap "wiki live on GitHub but no local clone (clone github-padina:$OWNER/$SLUG.wiki.git next to the repo)"
  else
    [ -n "$(git -C "$WIKI" status --porcelain)" ] && gap "wiki clone $WIKI has uncommitted changes"
    [ "$(git -C "$WIKI" rev-parse HEAD)" = "$WSRV" ] && ok "wiki pushed (server = local)" || gap "wiki local ≠ server — push (by URL) or pull"
  fi
  LISTED=$(jq -r '.plugins[].source' .claude-plugin/marketplace.json | sed 's#^\./##')
  for PJ in */.claude-plugin/plugin.json; do
    echo "$LISTED" | grep -qx "${PJ%%/*}" || gap "${PJ%%/*}: has a plugin.json but is not in .claude-plugin/marketplace.json"
  done
  for P in $LISTED; do
    PJ="$P/.claude-plugin/plugin.json"
    [ -f "$PJ" ] || { gap "$P: in marketplace.json but $PJ is missing"; continue; }
    PV=$(jq -r .version "$PJ"); MISS=""
    # A change committed after the last plugin.json edit never reaches `claude plugin update` (README excepted).
    N=$(git rev-list --count "$(git log -1 --format=%H -- "$PJ")..HEAD" -- "$P" ":!$P/README.md")
    [ "${N:-0}" -gt 0 ] && gap "$P: $N commit(s) changed $P/ after its last version bump ($PV) — bump $PJ"
    grep -qF "$P $PV" CHANGELOG.md 2>/dev/null || MISS="$MISS CHANGELOG('$P $PV')"
    [ -f "$P/README.md" ] || MISS="$MISS $P/README.md"
    grep -qF "| [\`$P\`]($P) |" README.md || MISS="$MISS README-at-a-glance-row"
    grep -qF "### [\`$P\`]($P)" README.md || MISS="$MISS README-section"
    if [ -n "$WIKI" ]; then
      [ -f "$WIKI/$P.md" ] || MISS="$MISS wiki-page"
      grep -qF "[$P]($P)" "$WIKI/Home.md" || MISS="$MISS wiki-Home-row"
      grep -qF "[$P]($P)" "$WIKI/_Sidebar.md" || MISS="$MISS wiki-sidebar-link"
    fi
    for C in ${FAR_CLAUDE_DIRS:-$HOME/.claude $HOME/.claude-work2 $HOME/.claude3}; do
      F="$C/plugins/installed_plugins.json"; [ -f "$F" ] || continue
      # every entry: a project-scope install keeps its old version after a user-scope update
      for IV in $(jq -r --arg k "$P@$MKT" '.plugins[$k][]?.version // empty' "$F"); do
        [ "$IV" != "$PV" ] && MISS="$MISS installed-$IV-in-${C/#$HOME/~}"
      done
    done
    [ -z "$MISS" ] && ok "$P $PV: CHANGELOG, READMEs, wiki, installed" || gap "$P $PV missing:$MISS"
  done
  if [ -f "$SITE_WORK/data/apps.json" ] && command -v node >/dev/null; then
    CARD=$(node -e 'const a=require(process.argv[1]).apps.find(a=>(a.repo||"").toLowerCase().endsWith("/"+process.argv[2].toLowerCase()));if(a)console.log(a.tagline+" | "+a.pitch)' "$SITE_WORK/data/apps.json" "$SLUG" 2>/dev/null)
    [ -n "$CARD" ] && info "site card — must name the current plugins: $CARD" || info "site: $SLUG has no entry in $SITE_WORK/data/apps.json"
  fi
  finish "plugins head=$(git rev-parse --short HEAD) wiki=$( [ -n "$WIKI" ] && git -C "$WIKI" rev-parse --short HEAD || echo -) tap=-"
fi

# ---------- a Windows app: its own checks, then stop ----------
if is_windows; then
  WR="$SELF_DIR/win-release"; WKEY="$SELF_DIR/../references/windows-update-key.json"
  WC=$("$WR" --check "$R" 2>&1) && ok "repo: $WC" || gap "repo: ${WC#REFUSED: }"
  VER=$(sed -nE 's#.*<Version>[[:space:]]*([^<[:space:]]+)[[:space:]]*</Version>.*#\1#p' Directory.Build.props 2>/dev/null | head -1)
  LATEST=$(git tag -l 'v[0-9]*' | sed 's/^v//' | sort -V | tail -1)
  if git rev-parse -q --verify "refs/tags/v$VER" >/dev/null; then
    AHEAD=$(git rev-list --count "v$VER"..HEAD)
    ok "tag v$VER exists"; [ "$AHEAD" -gt 0 ] && warn "$AHEAD commit(s) on HEAD since v$VER — unreleased changes (raise the last number + release?)"
  else gap "tag v${VER:-?} missing (latest tag: ${LATEST:-none}) — release not cut (win-release)"; fi
  [ "$(jq -r .savedInBitwarden "$WKEY")" = true ] && ok "update key is saved in Bitwarden" || gap "the Windows update key is not saved in Bitwarden: the user runs scripts/win-key-backup in their own terminal"

  J=$(GH release view --repo "$OWNER/$SLUG" --json tagName,isPrerelease,body,assets 2>&1)   # no tag: what the feed address serves
  case $J in '{'*) RELS=read ;; *"release not found"*) RELS=none; J='{}' ;; *) RELS=error; J='{}' ;; esac
  REL_TAG=$(jq -r '.tagName // empty' <<<"$J")
  NEWEST=$(GH release list --repo "$OWNER/$SLUG" --limit 1 --json tagName,isDraft,isPrerelease -q '.[0] | "\(.tagName) \(.isDraft) \(.isPrerelease)"' 2>/dev/null)
  case $NEWEST in *" true "*) warn "release ${NEWEST%% *} is still a draft — a broken try of win-release? look at it" ;;
    *" true") gap "release ${NEWEST%% *} is marked pre-release: the feed address skips it, no app would find it" ;; esac
  if [ $RELS = error ]; then gap "could not read the releases of $OWNER/$SLUG"
  elif [ -z "$REL_TAG" ]; then info "no public release yet"
  else
    [ "$REL_TAG" = "v$VER" ] && ok "latest release $REL_TAG" || gap "latest release $REL_TAG ≠ source v$VER"
    # The whole release as an installed app judges it. 80 MB, so once for the same files, key and slug.
    WSL=$(git ls-files '*.iss' | xargs grep -h '#define *AppSlug' 2>/dev/null | head -1 | cut -d'"' -f2)
    WF=$({ jq -r '.assets | sort_by(.name)[] | "\(.name) \(.digest)"' <<<"$J"; cat "$WKEY"; echo "$WSL"; } | shasum -a 256 | cut -c1-16)
    WV="$HOME/.cache/release-state-sign/$SLUG-$REL_TAG-$WF"; mkdir -p "${WV%/*}"
    if [ ! -s "$WV" ]; then
      SD=$(mktemp -d)
      GH release download "$REL_TAG" --repo "$OWNER/$SLUG" -D "$SD" >/dev/null 2>&1
      WO=$("$WR" --verify "$SD" --repo "$OWNER/$SLUG" --slug "$WSL" --version "${REL_TAG#v}" 2>&1) && jq -r .sha256 <<<"$WO" > "$WV" || gap "release $REL_TAG: ${WO#REFUSED: } — installed apps refuse it"
      rm -rf "$SD"
    fi
    if [ -s "$WV" ]; then
      ok "release $REL_TAG: setup and feed are signed with the Windows key"
      jq -r .body <<<"$J" | grep -qF "SHA-256: $(cat "$WV")" && ok "release notes list the setup's SHA-256" || gap "release notes lack 'SHA-256: $(cat "$WV")'"
    fi
  fi

  CL=$(grep -m1 -E '^## \[?v?[0-9]' CHANGELOG.md 2>/dev/null | sed -E 's/^## \[?v?([0-9][^] ]*).*/\1/')
  [ "$CL" = "$VER" ] && ok "CHANGELOG top entry $CL" || gap "CHANGELOG top entry ${CL:-none} ≠ $VER"
  card_check
  grep -qs "github.com/$OWNER/$SLUG/releases" README.md && ok "README links the download" || gap "README has no link to https://github.com/$OWNER/$SLUG/releases/latest"
  if [ "$VIS" = PUBLIC ]; then
    grep -qs "$KOFI" README.md && grep -qs "ko_fi: $OWNER" .github/FUNDING.yml && ok "Ko-fi in README and FUNDING.yml" || gap "Ko-fi missing in README.md or .github/FUNDING.yml"
  fi
  finish "v$VER head=$(git rev-parse --short HEAD) wiki=- tap=-"
fi

# ---------- version ----------
pl() { /usr/libexec/PlistBuddy -c "Print $1" "$2" 2>/dev/null; }
VER=""; VSRC=""
if [ -f package.json ]; then
  VER=$(sed -nE 's/^  "version": "([^"]+)".*/\1/p' package.json | head -1); VSRC=package.json
fi
if [ -z "$VER" ]; then
  f=$(grep -lsE '^[[:space:]]*MARKETING_VERSION[[:space:]]*=' Config/*.xcconfig ./*.xcconfig | head -1)
  [ -n "$f" ] && VER=$(sed -nE 's/^[[:space:]]*MARKETING_VERSION[[:space:]]*=[[:space:]]*([^[:space:];]+).*/\1/p' "$f" | head -1) VSRC=$f
fi
if [ -z "$VER" ]; then
  for f in Scripts/package_app.sh build.sh Scripts/build.sh; do
    [ -f "$f" ] || continue
    VER=$(sed -nE 's/^[[:space:]]*(APP_)?VERSION="?([0-9][^"[:space:]]*)"?.*/\2/p' "$f" | head -1)
    [ -z "$VER" ] && VER=$(grep -A1 CFBundleShortVersionString "$f" | sed -nE 's#.*<string>([0-9][^<]*)</string>.*#\1#p' | head -1)
    [ -n "$VER" ] && { VSRC=$f; break; }
  done
fi
if [ -z "$VER" ]; then
  # Swift constant read by the package script (AgentsSessionHopper: HopperInfo.version; agents-messager: agentsMessagerVersion)
  f=$(grep -rlsE '(static let version|let [a-z][A-Za-z]*Version) = "[0-9]' Sources 2>/dev/null | head -1)
  [ -n "$f" ] && VER=$(sed -nE 's/.*(static let version|let [a-z][A-Za-z]*Version) = "([0-9][^"]*)".*/\2/p' "$f" | head -1) VSRC=$f
fi
if [ -z "$VER" ]; then
  for f in Info.plist; do
    v=$(pl CFBundleShortVersionString "$f"); case $v in [0-9]*) VER=$v VSRC=$f; break ;; esac
  done
fi
if [ -z "$VER" ]; then
  f=$(ls ./*.xcodeproj/project.pbxproj 2>/dev/null | head -1)
  [ -n "$f" ] && VER=$(sed -nE 's/.*MARKETING_VERSION = ([0-9][^;]*);.*/\1/p' "$f" | sort | uniq -c | sort -rn | awk 'NR==1{print $2}') VSRC=$f
fi
if [ -n "$VER" ]; then info "source version $VER ($VSRC)"
elif [ "$VIS" = PUBLIC ]; then gap "source version not found — locate it by hand"
else info "no version found (unversioned private tool?)"; fi

LATEST=$(git tag -l 'v[0-9]*' | sed 's/^v//' | sort -V | tail -1)
if [ -n "$VER" ]; then
  if git rev-parse -q --verify "refs/tags/v$VER" >/dev/null; then
    AHEAD=$(git rev-list --count "v$VER"..HEAD -- . ':!appcast.xml')  # appcast follows the release by design
    ok "tag v$VER exists"
    [ "$AHEAD" -gt 0 ] && warn "$AHEAD commit(s) on HEAD since v$VER — unreleased changes (bump + release?)"
    PREV=$(git tag -l 'v[0-9]*' | sed 's/^v//' | sort -V | grep -B1 -x "$VER" | head -1); [ "$PREV" = "$VER" ] && PREV=""
  else
    [ -n "$REMOTE" ] && gap "tag v$VER missing (latest tag: ${LATEST:-none}) — release not cut"
    PREV=$LATEST
  fi
fi
# Base of "this version" for the usage-settings check (PREV is reused later for a GitHub tag name):
# unreleased commits on a tagged version → since that tag; a re-run on the release → since the one before.
if [ "${AHEAD:-0}" -gt 0 ]; then UBASE=v$VER; else UBASE=${PREV:+v$PREV}; fi

# ---------- GitHub release ----------
REL_TAG=""; REL_DATE=""; ASSETS=""
if [ -n "$SLUG" ]; then
  # `release view` without a tag skips pre-releases (BETA apps ship only those): take the newest from `list`.
  LAST=$(GH release list --repo "$OWNER/$SLUG" --limit 1 --json tagName -q '.[0].tagName' 2>/dev/null)
  J=$(GH release view $LAST --repo "$OWNER/$SLUG" --json tagName,publishedAt,assets \
       -q '.tagName+" "+.publishedAt+" "+([.assets[]|.name+"="+(.digest//"")]|join(","))' 2>/dev/null)
  read -r REL_TAG REL_DATE ASSETS <<<"$J"
  if [ -z "$REL_TAG" ]; then [ "$VIS" = PUBLIC ] && gap "no GitHub release"
  elif [ "$REL_TAG" = "v$VER" ]; then ok "GitHub release $REL_TAG (${REL_DATE%%T*}) assets: $(echo "${ASSETS:-none}" | sed -E 's/=[^,]*//g')"
  else gap "latest GitHub release $REL_TAG ≠ source v$VER"; fi
  if [ -n "$REL_TAG" ]; then  # notes = the CHANGELOG section, first line the SHA-256 the site promises
    BODY=$(GH release view "$REL_TAG" --repo "$OWNER/$SLUG" --json body -q .body 2>/dev/null)
    ZH=$(echo "$ASSETS" | tr ',' '\n' | sed -nE 's/^[^=]*\.(zip|tar\.gz)=sha256:([0-9a-f]+)$/\2/p' | head -1)
    if [ -n "$ZH" ]; then
      echo "$BODY" | grep -qi "SHA-256: *.\?$ZH" \
        && ok "release notes list SHA-256 $ZH" || gap "release notes lack 'SHA-256: $ZH' — gh release edit $REL_TAG --notes-file (prepend the line)"
    else  # no asset (claude-jam): the tag tarball's hash
      echo "$BODY" | grep -qiE "^SHA-256: *.?[0-9a-f]{64}" \
        && ok "release notes list a SHA-256" || gap "release notes of $REL_TAG lack the 'SHA-256: <hash>' first line (no asset: hash the tag tarball)"
    fi
    [ -n "$(echo "$BODY" | grep -viE '^SHA-256:' | tr -d '[:space:]')" ] && ok "release notes of $REL_TAG have text" \
      || gap "release notes of $REL_TAG are empty — gh release edit $REL_TAG --notes-file (SHA-256 line + the CHANGELOG section)"
  fi
fi

# ---------- signing: latest release asset must carry the stable identity (CLIs have no .app: skipped) ----------
if [ -n "$SLUG" ] && [ -n "$REL_TAG" ]; then
  SC="$HOME/.cache/release-state-sign/$SLUG-$REL_TAG"; mkdir -p "${SC%/*}"
  if [ ! -s "$SC" ]; then
    ZN=$(echo "$ASSETS" | tr ',' '\n' | sed -nE 's/^([^=]*\.zip)=.*/\1/p' | head -1)
    SD=$(mktemp -d) && if [ -n "$ZN" ] && GH release download "$REL_TAG" --repo "$OWNER/$SLUG" -p "$ZN" -D "$SD" >/dev/null 2>&1 \
         && unzip -q "$SD/$ZN" -d "$SD/x" 2>/dev/null && APPB=$(ls -d "$SD"/x/*.app 2>/dev/null | head -1) && [ -n "$APPB" ]; then
      if codesign -dvv "$APPB" 2>&1 | grep -q "^Authority=KeyLayoutSwitcher Dev"; then echo signed >"$SC"
      else echo adhoc >"$SC"; fi
    else echo noapp >"$SC"; fi
    rm -rf "$SD"
  fi
  case $(cat "$SC") in
    signed) ok "release $REL_TAG app signed with KeyLayoutSwitcher Dev" ;;
    adhoc)  gap "release $REL_TAG app is NOT signed with 'KeyLayoutSwitcher Dev' (ad-hoc?) — rebuild signed, see SKILL.md § D step 9" ;;
  esac
fi

# ---------- tap ----------
TOKEN_RB=""; KIND=""; APP=""
if [ -n "$SLUG" ] && [ -d "$TAP_WORK" ]; then
  RB=$(grep -lisE "github\\.com/$OWNER/$SLUG([/\"]|\\.git)" "$TAP_WORK"/Casks/*.rb "$TAP_WORK"/Formula/*.rb 2>/dev/null | head -1)
  if [ -n "$RB" ]; then
    TOKEN_RB=$(basename "$RB" .rb); KIND=$(basename "$(dirname "$RB")")
    URL=$(sed -nE 's/^[[:space:]]*url "([^"]+)".*/\1/p' "$RB" | head -1)
    SHA=$(sed -nE 's/^[[:space:]]*sha256 "([0-9a-f]+)".*/\1/p' "$RB" | head -1)
    if [ "$KIND" = Casks ]; then
      CV=$(sed -nE 's/^[[:space:]]*version "([^"]+)".*/\1/p' "$RB" | head -1)
      APP=$(sed -nE 's/^[[:space:]]*app "([^"]+)\.app".*/\1/p' "$RB" | head -1)
      ASSET=$(basename "$URL")
      case ",$ASSETS," in
        *",$ASSET=sha256:$SHA,"*) ok "cask url asset $ASSET + sha256 match the release" ;;
        *",$ASSET="*)             gap "cask sha256 ≠ release asset $ASSET digest" ;;
        *)                        [ -n "$REL_TAG" ] && gap "cask url asset '$ASSET' not in release $REL_TAG (assets: ${ASSETS%%=*})" ;;
      esac
    else
      CV=$(echo "$URL" | sed -nE 's#.*/v?([0-9][^/]*)\.tar\.gz$#\1#p')
    fi
    [ "$CV" = "$VER" ] && ok "tap $KIND/$TOKEN_RB.rb at $CV" || gap "tap $KIND/$TOKEN_RB.rb at ${CV:-?}, source $VER"
    grep -q "\*\*$TOKEN_RB\*\*" "$TAP_WORK/README.md" && ok "tap README lists $TOKEN_RB" || gap "tap README has no row for $TOKEN_RB"
    grep -qF "\`$TOKEN_RB\` $CV" "$TAP_WORK/CHANGELOG.md" 2>/dev/null && ok "tap CHANGELOG lists $TOKEN_RB $CV" \
      || gap "tap CHANGELOG.md has no '- \`$TOKEN_RB\` $CV' line under today's date"
    TSRV=$(git ls-remote "https://github.com/$TAP_SLUG.git" refs/heads/main 2>/dev/null | cut -f1)
    [ "$(git -C "$TAP_WORK" rev-parse HEAD)" = "$TSRV" ] && ok "tap working copy = server" \
      || gap "tap working copy ≠ server main (unpushed, or needs pull)"
    [ -n "$(git -C "$TAP_WORK" status --porcelain)" ] && gap "tap working copy has uncommitted changes"
    TB=$(brew --repository "$TAP_SLUG" 2>/dev/null)
    [ -d "$TB/.git" ] && { [ "$(git -C "$TB" rev-parse HEAD)" = "$TSRV" ] && ok "brew's tap clone = server" \
      || warn "brew's tap clone ≠ server (brew update)"; }
  elif [ "$VIS" = PUBLIC ]; then
    gap "public repo, no cask/formula in $TAP_SLUG ($TAP_WORK)"
  else
    info "not in the tap (repo ${VIS:-?})"
  fi
fi

# ---------- marketing site (data/apps.json) ----------
# SKIP cleanly when the site repo is absent or the app has no entry there.
if [ -n "$SLUG" ] && [ -f "$SITE_WORK/data/apps.json" ] && command -v node >/dev/null; then
  SV=$(node -e 'const d=require(process.argv[1]),a=d.apps.find(a=>(a.repo||"").toLowerCase().endsWith("/"+process.argv[2].toLowerCase()));console.log(a?a.slug+" "+a.version:"")' "$SITE_WORK/data/apps.json" "$SLUG" 2>/dev/null)
  if [ -z "$SV" ]; then info "site: $SLUG has no entry in $SITE_WORK/data/apps.json (skipped)"
  else
    SSLUG=${SV% *}; SITEURL="https://apps.roypadina.synology.me/apps/$SSLUG/"
    if [ "$VIS" = PUBLIC ]; then
      HP=$(GH repo view "$OWNER/$SLUG" --json homepageUrl -q .homepageUrl 2>/dev/null)
      [ "${HP%/}/" = "$SITEURL" ] && ok "GitHub homepage = site page" || warn "GitHub homepage is '${HP:-empty}', should be $SITEURL (gh repo edit --homepage)"
      grep -qF "apps.roypadina.synology.me/apps/$SSLUG" README.md 2>/dev/null && ok "README links the site page" \
        || warn "README lacks the site link $SITEURL (website badge, spec in references/new-public-app.md § 7)"
    fi
  fi
  if [ -z "$SV" ]; then :
  elif [ -n "$LATEST" ]; then
    SS=${SV% *}; SVER=${SV#* }
    if [ "$SVER" = "$LATEST" ] || [ "$(printf '%s\n%s\n' "$SVER" "$LATEST" | sort -V | tail -1)" = "$SVER" ]; then ok "site apps.json $SS at $SVER (latest tag v$LATEST)"
    else gap "site apps.json $SS at $SVER, latest tag v$LATEST — update version + released in $SITE_WORK/data/apps.json, commit, push"; fi
    # "What's new" is built from CHANGELOG.md at deploy time: the live page must show the latest tag.
    PAGE=$(curl -sf --max-time 15 "https://apps.roypadina.synology.me/apps/$SS/")
    if [ -z "$PAGE" ]; then warn "site page https://apps.roypadina.synology.me/apps/$SS/ unreachable — What's new not checked"
    elif echo "$PAGE" | grep -qF "<summary><span>$LATEST<"; then ok "site What's new shows $LATEST"
    else gap "site What's new lacks $LATEST — CHANGELOG entry pushed? then redeploy the site (push its main, or gh workflow run deploy)"; fi
  fi
else
  info "site: no $SITE_WORK/data/apps.json (skipped)"
fi

# ---------- docs ----------
if [ -f CHANGELOG.md ]; then
  CL=$(grep -m1 -E '^## \[?v?[0-9]' CHANGELOG.md | sed -E 's/^## \[?v?([0-9][^] ]*).*/\1/')
  [ "$CL" = "$VER" ] && ok "CHANGELOG top entry $CL" || gap "CHANGELOG top entry ${CL:-none} ≠ $VER"
  if [ -n "$LATEST" ] && [ "$LATEST" != "$CL" ]; then
    grep -qE "^## \[?v?${LATEST//./\\.}\]?( |$)" CHANGELOG.md && ok "CHANGELOG has latest tag $LATEST" \
      || gap "CHANGELOG has no entry for latest tag v$LATEST"
  fi
elif [ "$VIS" = PUBLIC ]; then
  gap "no CHANGELOG.md"
else
  warn "no CHANGELOG.md"
fi
card_check
if [ -f appcast.xml ]; then
  AC=$(grep -m1 -oE 'shortVersionString="[^"]+"' appcast.xml | cut -d'"' -f2)
  [ "$AC" = "$VER" ] && ok "appcast.xml top item $AC" || gap "appcast.xml top item ${AC:-none} ≠ $VER"
fi
# Sparkle: feed served as a release asset, and EdDSA signature once the app ships SUPublicEDKey
SPLISTS=$(grep -rlsE --include=Info.plist --exclude-dir={build,.build,.dd,DerivedData,node_modules,.git} 'SUFeedURL|SUPublicEDKey' .)
if [ -n "$SPLISTS" ]; then
  if grep -qs 'releases/latest/download/appcast.xml' $SPLISTS && [ -n "$REL_TAG" ]; then
    case ",$ASSETS," in
      *",appcast.xml="*) ok "Sparkle feed: release $REL_TAG has appcast.xml" ;;
      *) gap "Sparkle feed is the latest release's appcast.xml, but $REL_TAG has none — gh release upload $REL_TAG build/appcast.xml" ;;
    esac
  fi
  # Sparkle compares sparkle:version (the build number), not the version string: it must grow every release
  sbuilds() { grep -oE 'sparkle:version(="[0-9.]+"|>[0-9.]+<)' | grep -oE '[0-9][0-9.]*'; }
  NEWB=""; OLDB=""
  case ",$ASSETS," in
    *",appcast.xml="*)
      PREV=$(GH release list --repo "$OWNER/$SLUG" --limit 2 --json tagName -q '.[1].tagName' 2>/dev/null)
      NEWB=$(curl -sL -m 8 "https://github.com/$OWNER/$SLUG/releases/download/$REL_TAG/appcast.xml" | sbuilds | head -1)
      [ -n "$PREV" ] && OLDB=$(curl -sL -m 8 "https://github.com/$OWNER/$SLUG/releases/download/$PREV/appcast.xml" | sbuilds | head -1) ;;
    *) if [ -f appcast.xml ]; then NEWB=$(sbuilds < appcast.xml | sed -n 1p); OLDB=$(sbuilds < appcast.xml | sed -n 2p); fi ;;
  esac
  if [ -n "$NEWB" ] && [ -n "$OLDB" ]; then
    [ "$(printf '%s\n%s\n' "$OLDB" "$NEWB" | sort -V | tail -1)" = "$NEWB" ] && [ "$NEWB" != "$OLDB" ] \
      && ok "Sparkle build $NEWB > previous $OLDB" \
      || gap "Sparkle build $NEWB is not greater than the previous release's $OLDB — Sparkle offers no update; bump CFBundleVersion"
  fi
  if [ -f appcast.xml ] && grep -qs SUPublicEDKey $SPLISTS; then
    awk '/<item>/{f=1} f; /<\/item>/{if (f) exit}' appcast.xml | grep -q 'sparkle:edSignature=' \
      && ok "appcast.xml top item is EdDSA-signed" \
      || gap "appcast.xml top item has no sparkle:edSignature — apps with SUPublicEDKey refuse it; use the build script's 'appcast enclosure:' line"
  fi
fi
[ -f README.md ] || gap "no README.md"
if [ -n "$TOKEN_RB" ] && [ -f README.md ]; then
  CMD="brew install $( [ "$KIND" = Casks ] && echo '--cask ')$OWNER/tap/$TOKEN_RB"
  grep -qE "$OWNER/tap/$TOKEN_RB|install (--cask )?$TOKEN_RB" README.md && ok "README has the brew install line" \
    || gap "README lacks '$CMD'"
fi

# ---------- wiki ----------
WIKI=""
for w in "$R/wiki" "$(dirname "$R")/$SLUG.wiki" "$(dirname "$R")/$(basename "$R").wiki"; do
  [ -n "$SLUG" ] && git -C "$w" remote -v 2>/dev/null | grep -q '\.wiki' && { WIKI=$w; break; }
done
WSRV=""
[ -n "$SLUG" ] && WSRV=$(git ls-remote "https://github.com/$OWNER/$SLUG.wiki.git" HEAD 2>/dev/null | cut -f1)
if [ -n "$SLUG" ] && [ -z "$WSRV" ]; then
  [ "$VIS" = PUBLIC ] && gap "GitHub wiki not initialised — the user must create the first page in the web UI (no API)"
elif [ -n "$WSRV" ] && [ -z "$WIKI" ]; then
  gap "wiki live on GitHub but no local clone (clone github-padina:$OWNER/$SLUG.wiki.git next to the repo)"
elif [ -n "$WIKI" ]; then
  [ -n "$(git -C "$WIKI" status --porcelain)" ] && gap "wiki clone $WIKI has uncommitted changes"
  [ "$(git -C "$WIKI" rev-parse HEAD)" = "$WSRV" ] && ok "wiki pushed (server = local)" || gap "wiki local ≠ server — push (by URL) or pull"
  WD=$(git -C "$WIKI" log -1 --format=%cs)
  [ -n "$REL_DATE" ] && [[ "$WD" < "${REL_DATE%%T*}" ]] && warn "wiki last changed $WD, before release ${REL_DATE%%T*} — review pages for the new version"
fi

# ---------- screenshots: transparent PNG/WebP lose their content on GitHub's dark page (#0d1117) ----------
# Alpha plane -> 64x64 grid of opaque-pixel share; take the bbox of the non-empty cells, trim one cell, flag when
# >=3% of it is transparent. Calibrated: window shots (corners/shadow) 0-1.3%, floating card 0.1%, transparent-bg shots 8-97%.
shots() {  # stdin: image paths. One OK, or per suspect image a WARN + a preview composited on #0d1117.
  local f g n=0 bad=0 sh out T PD="${TMPDIR:-/tmp}/release-state-dark"
  if ! command -v ffmpeg >/dev/null || ! command -v dwebp >/dev/null; then info "screenshots: ffmpeg/dwebp missing, transparency not checked"; return; fi
  T=$(mktemp -d); mkdir -p "$PD"
  while read -r f; do
    [ -f "$f" ] && [ ! -e "${f%.*}-dark.${f##*.}" ] || continue  # a -dark variant = <picture> pair, the user chose per theme
    g=$f; case $f in *.[wW][eE][bB][pP]) g=$T/w.png; dwebp -quiet "$f" -o "$g" 2>/dev/null || continue ;; esac
    n=$((n+1))
    sh=$(ffmpeg -nostdin -v error -i "$g" -vf "format=rgba,alphaextract,lut=y='if(gte(val,128),255,0)',scale=64:64:flags=area" -f rawvideo -pix_fmt gray - 2>/dev/null | od -An -v -tu1 |
      awk '{for(i=1;i<=NF;i++){k=c++; a[int(k/64),k%64]=$i}}
           END{x0=y0=64; x1=y1=-1
               for(y=0;y<64;y++)for(x=0;x<64;x++)if(a[y,x]>0){if(x<x0)x0=x; if(x>x1)x1=x; if(y<y0)y0=y; if(y>y1)y1=y}
               for(y=y0+1;y<y1;y++)for(x=x0+1;x<x1;x++){m++; t+=255-a[y,x]}
               printf "%.1f", m ? 100*t/m/255 : 0}')
    [ "${sh%.*}" -lt 3 ] && continue
    bad=$((bad+1)); out="$PD/$(echo "${f#$APPS_ROOT/}" | tr / _).png"
    ffmpeg -nostdin -v error -y -i "$g" -vf "split[a][b];[a]drawbox=w=iw:h=ih:t=fill:c=0x0d1117:replace=1[bg];[bg][b]overlay=format=auto" -frames:v 1 "$out" 2>/dev/null
    warn "screenshot ${f/#$HOME/~}: $sh% of its content area is transparent, its text vanishes in GitHub dark mode. View the dark preview: $out"
  done
  rm -rf "$T"
  [ $bad = 0 ] && [ $n -gt 0 ] && ok "$n screenshot(s) opaque enough for GitHub dark mode (README, wiki, site)"
}
IMGS=$( { for s in "$R/README.md" "${WIKI:-/nonexistent}"/*.md; do  # local PNG/WebP shown by markdown ![](), <img src>, <source srcset>; icons skipped
            [ -f "$s" ] && grep -hiE '!\[|<img|<source' "$s" | grep -oiE "[^]\"'(=[:space:]]+\.(png|webp)" |
              grep -viE '^https?:|icon|brand' | sed -E "s#^\.?/##; s#^#${s%/*}/#"
          done
          [ -n "${SSLUG:-}" ] && ls "$SITE_WORK/static/screenshots/$SSLUG"/*.webp 2>/dev/null | grep -v '/demo-still\.webp$'; } | sort -u )
[ -n "$IMGS" ] && shots <<<"$IMGS"

# ---------- demo: README GIF + sources, UI drift since the last render, site video, orphan media (references/demo.md) ----------
if [ "$VIS" = PUBLIC ]; then
  DG=$(git log -1 --format=%H -- docs/demo.gif)
  if ! grep -q 'docs/demo\.gif' README.md 2>/dev/null; then warn "README shows no demo GIF (hero under the badges; build one per references/demo.md)"
  elif [ -z "$DG" ]; then warn "README shows docs/demo.gif but no such file is committed"
  else
    [ -f docs/demo/render.sh ] && ok "README demo GIF + docs/demo/render.sh" \
      || info "demo GIF has no docs/demo/render.sh (a real recording? re-record it by hand when the UI changes)"
    # count from the render or the last stamped finalize, whichever is newer (an unchanged re-render commits nothing)
    BASE=$DG; SH=$(grep -o 'head=[0-9a-f]*' "$STATE_DIR/$(basename "$R")" 2>/dev/null | cut -d= -f2)
    [ -n "$SH" ] && git merge-base --is-ancestor "$DG" "$SH" 2>/dev/null && BASE=$SH
    DN=$(git rev-list --count "$BASE"..HEAD -- '*.swift' '*Assets*' ':!Tests' ':!docs')
    [ "${DN:-0}" -gt 0 ] && warn "demo may be stale ($DN app source commit(s) since the demo or the last finalize): re-render if the UI it shows changed, then README GIF + site MP4 together"
  fi
  k=0  # media under docs/ that no README/wiki/docs page shows: left behind by a removed or renamed feature?
  while read -r f; do
    grep -rqF "${f##*/}" README.md ${WIKI:+"$WIKI/"} docs --include='*.md' 2>/dev/null && continue
    [ $((++k)) -le 8 ] && warn "$f is referenced by no README, wiki or docs page (orphan? delete it, or show it)"
  done < <(git ls-files 'docs/*.gif' 'docs/*.mp4' 'docs/*.webp' 'docs/*.png' ':!docs/demo/' ':!docs/demo.gif' ':!docs/social-preview.png')
  [ $k -gt 8 ] && info "… and $((k-8)) more unreferenced media file(s)"
fi
if [ -n "${SSLUG:-}" ]; then  # site: demo field + files, not older than the README GIF, nothing unreferenced
  SD=static/screenshots/$SSLUG
  REFS=$(node -e 'const a=require(process.argv[1]).apps.find(a=>a.slug===process.argv[2]);if(a)console.log([...(a.screenshots||[]).map(s=>s.src),...(a.demo?[a.demo.video,a.demo.poster]:[])].join("\n"))' "$SITE_WORK/data/apps.json" "$SSLUG" 2>/dev/null)
  grep -qx "screenshots/$SSLUG/demo.mp4" <<<"$REFS" || warn "site: apps.json has no \"demo\" for $SSLUG (video + poster, and h.demoSection first on its page)"
  for f in demo.mp4 demo-still.webp; do [ -f "$SITE_WORK/$SD/$f" ] || warn "site: $SD/$f missing"; done
  GT=$(git log -1 --format=%ct -- docs/demo.gif); MT=$(git -C "$SITE_WORK" log -1 --format=%ct -- "$SD/demo.mp4")
  # shortcut: 1-day slack, because a squash merge restamps the GIF after the site was prepped from the same render; compare render ids if it ever misfires
  [ -n "$GT" ] && [ -n "$MT" ] && [ "$GT" -gt $((MT + 86400)) ] && warn "site demo.mp4 is older than the README GIF: re-render both from one render.sh run, push the site"
  for f in "$SITE_WORK/$SD"/*; do
    [ -f "$f" ] && ! grep -qx "screenshots/$SSLUG/${f##*/}" <<<"$REFS" && warn "site: $SD/${f##*/} is not referenced in apps.json (orphan? delete it)"
  done
fi

# ---------- stale version strings ----------
if [ -n "$PREV" ]; then
  HITS=$( { git grep -nF "$PREV" -- '*.md' '*.yml' '*.yaml' '*.html' ':!CHANGELOG.md' ':!**/CHANGELOG.md' 2>/dev/null
            [ -n "$WIKI" ] && git -C "$WIKI" grep -nF "$PREV" -- '*.md' 2>/dev/null | sed 's#^#wiki/#'; } | head -12)
  [ -n "$HITS" ] && warn "previous version $PREV still mentioned (stale, or a legit 'since $PREV' note?):" && echo "$HITS" | sed 's/^/        /'
fi

# ---------- Ko-fi (public repos) ----------
if [ "$VIS" = PUBLIC ]; then
  grep -q "$KOFI" README.md 2>/dev/null && grep -q 'img.shields.io/badge/Ko--fi' README.md && grep -q '^## Support' README.md \
    && ok "README Ko-fi badge + ## Support" || gap "README Ko-fi incomplete (shields badge in header + '## Support' with the button)"
  grep -qs "ko_fi: $OWNER" .github/FUNDING.yml && ok ".github/FUNDING.yml ko_fi" || gap ".github/FUNDING.yml missing 'ko_fi: $OWNER'"
  if [ -n "$WIKI" ]; then
    m=""; for p in _Sidebar.md _Footer.md Home.md; do grep -qs "$KOFI" "$WIKI/$p" || m="$m $p"; done
    [ -z "$m" ] && ok "wiki Ko-fi in _Sidebar/_Footer/Home" || gap "wiki Ko-fi missing in:$m"
  fi
  SRC=$(git grep -lF "$KOFI" -- ':!*.md' ':!.github' ':!*.yml' 2>/dev/null | head -3 | tr '\n' ' ')
  [ -n "$SRC" ] && ok "in-app Ko-fi link: $SRC" || gap "no Ko-fi link in app source (About window / menu / --help)"
fi

# ---------- support popup (Ko-fi tip prompt, rolling out app by app; SKILL § B4b) ----------
SP=$(git ls-files 2>/dev/null | grep -E '(^|/)SupportPrompt[^/]*\.[a-z]+$' | grep -vi test | head -1)
[ -n "$SP" ] && info "support popup $SP — check it says nothing this version made wrong (§ B4b)"

# ---------- guide + What's New (GuideKit; SKILL § B4c, references/guide-kit) ----------
GC=$(git ls-files 2>/dev/null | grep -E '(^|/)GuideContent\.swift$' | head -1)
if [ -z "$GC" ]; then
  info "no guide yet (GuideKit rollout, references/guide-kit)"
else
  PAGE_RE='GuidePage\((tour|news): "[^"]+", introduced: "[^"]+"(, updated: "[^"]+")?'
  stamp_of() { sed -nE 's/.*introduced: "([^"]+)"(, updated: "([^"]+)")?.*/\1 \3/p' | awk '{print ($2!="")?$2:$1}'; }
  vgt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }  # $1 > $2
  NEXTN=$(grep -cE '(introduced|updated): "NEXT"' "$GC")
  if [ "$NEXTN" -gt 0 ]; then
    if [ -n "$LATEST" ] && [ "$VER" = "$LATEST" ]; then info "guide: $NEXTN stamp(s) NEXT wait for the next release"
    else gap "guide: $NEXTN stamp(s) still NEXT — replace with $VER in $GC (Step 2), re-run the guide tests"; fi
  fi
  for s in $(grep -oE '(introduced|updated): "[0-9][^"]*"' "$GC" | cut -d'"' -f2 | sort -uV); do
    vgt "$s" "$VER" && gap "guide: stamp $s is above the version $VER"
  done
  # pages new or re-stamped since the last tag must carry this version (a hand-typed number may be stale)
  if [ -n "$LATEST" ] && [ "$VER" != "$LATEST" ]; then
    OLD=$(git show "v$LATEST:$GC" 2>/dev/null | grep -oE "$PAGE_RE" | sort -u)
    grep -oE "$PAGE_RE" "$GC" | sort -u | comm -13 <(printf '%s\n' "$OLD") - | while read -r line; do
      s=$(printf '%s\n' "$line" | stamp_of); id=$(printf '%s\n' "$line" | sed -nE 's/.*\((tour|news): "([^"]+)".*/\2/p')
      [ "$s" = NEXT ] || [ "$s" = "$VER" ] || gap "guide: page $id is new or changed since v$LATEST but stamped $s — users already on $s would never see it; stamp $VER"
    done
  fi
  NEWS=$(grep -oE 'GuidePage\(news: "[^"]+", introduced: "[^"]+"(, updated: "[^"]+")?' "$GC")
  NN=$(printf '%s' "$NEWS" | grep -c . ); TN=$(grep -cE 'GuidePage\(tour: "' "$GC")
  NV=$(printf '%s\n' "$NEWS" | stamp_of | grep -cxF "$VER")
  RF=$(sed -nE 's/.*static let reviewedFor = "([^"]+)".*/\1/p' "$GC" | head -1)
  if [ -f CHANGELOG.md ]; then
    SEC=$(awk -v v="## [$VER]" 'index($0,v)==1{f=1;next} /^## \[/{f=0} f' CHANGELOG.md)
    if printf '%s\n' "$SEC" | grep -qE '^### (Added|Changed)' && [ "$NV" -eq 0 ] && [ "$RF" != "$VER" ]; then
      gap "guide: CHANGELOG $VER has Added/Changed but no What's New page is stamped $VER — add one (guide-page skill) or set reviewedFor = \"$VER\""
    fi
    # fixes are always listed on the rolling `fixes` news page (kit README "Fixes page"); a released version can't be re-stamped
    FX=$(printf '%s\n' "$NEWS" | grep -F 'news: "fixes",' | stamp_of)
    FRF=$(sed -nE 's/.*static let fixesReviewedFor = "([^"]+)".*/\1/p' "$GC" | head -1)
    if [ "$VER" != "$LATEST" ] && printf '%s\n' "$SEC" | grep -q '^### Fixed' && [ "$FX" != "$VER" ] && [ "$FX" != NEXT ] && [ "$FRF" != "$VER" ]; then
      gap "guide: CHANGELOG $VER has Fixed lines but the What's New \"fixes\" page is not stamped $VER (it is ${FX:-missing}) — list the user-facing fixes on it (guide-page skill 2b) or set fixesReviewedFor = \"$VER\" if all are internal"
    fi
  fi
  [ "$NN" -gt 12 ] && warn "guide: $NN news pages — prune the oldest (max 12)"
  info "guide $GC: tour $TN, news $NN ($NV stamped $VER, reviewedFor ${RF:-none}) — copy + renders reviewed in C2"
fi

# ---------- vendored guide and updates ----------
KIT_SWIFT=$(git ls-files -- '*.swift' | grep -vE '(^|/)references/[^/]+-kit/')
kit_paths() { printf '%s\n' "$KIT_SWIFT" | awk -F/ -v name="$1" '$NF == name'; }
kit_drift() {
  local label=$1 kit=$2 f=$3 required=$4 paths af
  paths=$(kit_paths "$f")
  if [ -z "$paths" ]; then
    [ "$required" = yes ] && gap "$label: $f missing (vendor it from references/$kit-kit)"
    return
  fi
  while IFS= read -r af; do
    if ! cmp -s "$af" "$SELF_DIR/../references/$kit-kit/Sources/$5/$f"; then
      warn "$label: kit drift in $af — copy the canonical file from references/$kit-kit"
    fi
  done <<<"$paths"
}
UPDATE_KIT="$(kit_paths UpdateChoice.swift)$(kit_paths UpdateNotice.swift)$(kit_paths UpdateNoticePanel.swift)"
if [ -n "$GC" ]; then
  kit_drift guide guide GuideState.swift yes GuideKit
  kit_drift guide guide GuideWindow.swift yes GuideKit
  # Older guides included the comparator in GuideState.swift.
  GS=$(kit_paths GuideState.swift | head -1)
  REQUIRED=no
  if [ -n "$UPDATE_KIT" ] || { [ -n "$GS" ] && ! grep -q 'struct GuideVersion' "$GS"; }; then REQUIRED=yes; fi
  kit_drift guide guide Changelog.swift "$REQUIRED" GuideKit
fi
if [ -n "$UPDATE_KIT" ]; then
  for f in UpdateChoice.swift UpdateNotice.swift UpdateNoticePanel.swift; do
    kit_drift updates update "$f" yes UpdateKit
  done
  [ -n "$GC" ] || kit_drift updates update Changelog.swift yes UpdateKit
fi

# Copy for Agent (references/agent-prompt-kit): only apps that have it.
[ -z "$(kit_paths AgentPromptText.swift)" ] || kit_drift "Copy for Agent" agent-prompt AgentPromptText.swift yes AgentPromptKit

# Notification history (references/history-kit): the page needs all three files, an app with its own list not the page.
if [ -n "$(kit_paths NoticeHistory.swift)$(kit_paths NoticeTimeline.swift)$(kit_paths NoticeHistoryView.swift)" ]; then
  kit_drift "notification history" history NoticeHistory.swift yes HistoryKit
  kit_drift "notification history" history NoticeTimeline.swift yes HistoryKit
  [ -z "$(kit_paths NoticeHistoryView.swift)" ] || kit_drift "notification history" history NoticeHistoryView.swift yes HistoryKit
fi

# ---------- usage settings: the daily usage report's settings snapshot vs the relay's allow-list (SKILL § B6a) ----------
# Apps with the feedback kit send `usageSettings()` / `UsageSettings.snapshot` once a day. The relay (app-feedback-relay,
# KV app:<slug>) rejects the WHOLE report when one key is not on its list, so a key shipped before `bin/add-app` loses
# every report of that version. Relay-only keys are fine (kept for older versions, or built in a loop).
# shortcut: keys built in a loop ("style" + case) are not parsed, so a missing one cannot GAP; parse loops if one ever ships unlisted.
RELAY=${RELAY_WORK:-$APPS_ROOT/app-feedback-relay}
# stdin: Swift source → the keys the snapshot functions set ("k": … / x["k"] = …); -v body=1 prints the bodies instead.
ukeys() { awk -v body="${1:-0}" '
  !on && /func (usageSettings|snapshot)[^A-Za-z0-9_]/ { on=1; d=0; seen=0 }
  on { if (body) print
       l=$0; gsub(/"([^"\\]|\\.)*"/, "\"\"", l); o=gsub(/\{/, "{", l); c=gsub(/\}/, "}", l); d+=o-c; if (o) seen=1
       s=$0; while (!body && match(s, /(^|[[,(])[[:space:]]*"[A-Za-z_][A-Za-z0-9_.]*"[[:space:]]*:/)) {
         k=substr(s, RSTART, RLENGTH); sub(/^[^"]*"/, "", k); sub(/".*/, "", k); print k; s=substr(s, RSTART+RLENGTH) }
       s=$0; while (!body && match(s, /\["[A-Za-z_][A-Za-z0-9_.]*"\][[:space:]]*=[^=]/)) {
         k=substr(s, RSTART+2, RLENGTH); sub(/".*/, "", k); print k; s=substr(s, RSTART+RLENGTH) }
       if (seen && d <= 0) on=0 }' | { [ "${1:-0}" = 1 ] && cat || sort -u; }; }
if ! git grep -q 'sendIfDue' -- '*.swift' 2>/dev/null; then
  info "usage settings: no usage-data code (feedback kit) — check skipped"
else
  UFILES=$(git grep -lE 'func usageSettings[^A-Za-z0-9_]|(enum|struct|extension) UsageSettings[^A-Za-z0-9_]' -- '*.swift' ':!*Tests*' ':!*tests*' 2>/dev/null)
  UK=$(for f in $UFILES; do ukeys < "$f"; done | sort -u)
  UN=$(printf '%s' "$UK" | grep -c .)
  if [ "$UN" = 0 ]; then warn "usage settings: usage-data code but no snapshot keys parsed (files: ${UFILES:-none}) — check usageSettings() by hand"
  else
    UCFG=$(grep -lis "\"$OWNER/$SLUG\"" "$RELAY"/config/*.json 2>/dev/null | head -1); RK=""; RSRC=""
    if [ -n "$UCFG" ]; then RK=$(jq -r '.settings | keys[]' "$UCFG" 2>/dev/null | sort -u); RSRC="${UCFG#"$RELAY"/}"
    else
      USLUG=$(git grep -hoE '(slug: |UsageData\.slug = )"[a-z0-9-]+"' -- '*.swift' ':!*Tests*' ':!*tests*' 2>/dev/null | grep -v '"app"' | head -1 | grep -oE '"[^"]+"' | tr -d '"')
      [ -n "$USLUG" ] && [ -x "$RELAY/bin/add-app" ] && RK=$( (cd "$RELAY" && perl -e 'alarm shift; exec @ARGV' 40 bin/add-app --show "$USLUG") 2>/dev/null \
        | jq -r '.settings | keys[]' 2>/dev/null | sort -u) && RSRC="relay KV app:$USLUG (no config/$USLUG.json in the relay repo)"
    fi
    if [ -z "$RK" ]; then warn "usage settings: $UN key(s) in the app, relay allow-list not found (${USLUG:-slug ?}) — $RELAY/bin/add-app --show <slug>"
    else
      UONLY=$(comm -23 <(echo "$UK") <(echo "$RK") | tr '\n' ' ')
      [ -n "${UONLY// }" ] && gap "usage settings: key(s) not on the relay allow-list ($RSRC): ${UONLY% } — the relay rejects every report; add them with bin/add-app before the release" \
        || ok "usage settings: $UN snapshot key(s), all on the relay allow-list ($RSRC)"
    fi
    if [ -n "$UBASE" ] && git rev-parse -q --verify "refs/tags/$UBASE" >/dev/null; then
      OLDK=$(for f in $UFILES; do git show "$UBASE:$f" 2>/dev/null | ukeys; done | sort -u)
      NEWK=$(comm -23 <(echo "$UK") <(echo "$OLDK") | tr '\n' ' ')
      [ -n "${NEWK// }" ] && info "usage settings: new since $UBASE: ${NEWK% } — booleans/choices/buckets only, README Privacy text covers them"
      UBODY_OLD=$(for f in $UFILES; do git show "$UBASE:$f" 2>/dev/null | ukeys 1; done)
      UBODY_NEW=$(for f in $UFILES; do ukeys 1 < "$f"; done)
      SETL=$(git diff -U0 "$UBASE"..HEAD -- '*.swift' ':!*Tests*' ':!*tests*' ':!docs' 2>/dev/null | grep -E '^\+[^+]' \
        | grep -E '@AppStorage\(|Toggle\(|Picker\(|Stepper\(|Slider\(|register\(defaults|checkboxWithTitle|NSPopUpButton\(|NSSwitch\(| Key<' | grep -vE '^\+[[:space:]]*//')
      if [ -n "$SETL" ] && [ "$UBODY_OLD" = "$UBODY_NEW" ]; then
        warn "usage settings: $(echo "$SETL" | grep -c .) settings-like line(s) added since $UBASE, snapshot unchanged — each new or changed setting must be in it (§ B6a):"
        echo "$SETL" | head -5 | cut -c1-140 | sed 's/^+[[:space:]]*/        /'
      fi
    fi
  fi
fi

# ---------- local install ----------
SPK=""
if [ -n "$APP" ] && [ "$KIND" = Casks ]; then
  A="/Applications/$APP.app"
  if [ -d "$A" ]; then
    LV=$(pl CFBundleShortVersionString "$A/Contents/Info.plist")
    [ -d "$A/Contents/Frameworks/Sparkle.framework" ] && SPK=1  # updates itself: SKILL § F path A
    if [ "$LV" = "$VER" ]; then ok "installed $A is $LV"
    elif [ -n "$SPK" ]; then gap "installed $A is $LV, source $VER — update in the app: $APP menu → Check for Updates… → Install Update (the session runs it itself, § F path A)"
    else gap "installed $A is $LV, source $VER — upgrade the local install (§ F path B)"; fi
    xattr -p com.apple.quarantine "$A" >/dev/null 2>&1 && warn "$A still quarantined (xattr -dr com.apple.quarantine)"
    EXE=$(pl CFBundleExecutable "$A/Contents/Info.plist")
    # Only the app itself: an executable that is also the app's CLI (agents-messager `mcp`, `hook wait`) runs inside agent
    # sessions with their variables by design, so a process with arguments is not the app.
    PIDS=$(for p in $(pgrep -x "$EXE"); do [ "$(ps -o args= -p "$p")" = "$A/Contents/MacOS/$EXE" ] && echo "$p"; done | tr '\n' ' ')
    if [ -z "$PIDS" ]; then warn "$EXE not running"
    else for p in $PIDS; do C=$(ps -o comm= -p "$p"); case $C in "$A"/*) ok "running pid $p from /Applications"
        LEAK=$(ps eww -o command= -p "$p" | tr ' ' '\n' | grep -oE '^(CLAUDE|SESSIONHOPPER|AGENTCTL|CODEX|GHOSTEX|ZMX|CMUX|AI_AGENT|GITHUB|NPM_CONFIG)[A-Za-z0-9_]*=' | tr -d = | sort -u | tr '\n' ' ')
        [ -n "$LEAK" ] && gap "pid $p holds session variables ($LEAK) — opened from an agent's shell; relaunch it clean (§ F Both paths)"
        ST=$(LC_ALL=C date -j -f "%a %b %e %T %Y" "$(LC_ALL=C ps -o lstart= -p "$p")" +%s 2>/dev/null)
        [ -n "$ST" ] && [ "$ST" -lt "$(stat -f %m "$A/Contents/MacOS/$EXE")" ] && warn "pid $p started before the installed binary was built — still the old version; relaunch" ;;
      *) warn "pid $p runs from $C (not /Applications)" ;; esac; done
      [ "$(echo $PIDS | wc -w)" -gt 1 ] && warn "more than one $EXE running"
    fi
  else
    gap "$A not installed"
  fi
  BV=$(brew list --cask --versions "$TOKEN_RB" 2>/dev/null | awk '{print $2}')
  if [ -n "$BV" ] && [ "$BV" != "$VER" ]; then
    [ -n "$SPK" ] && info "brew records $TOKEN_RB $BV (expected: the app updates itself; brew upgrade skips auto_updates casks)" \
      || info "brew records $TOKEN_RB $BV (fine only if this app is installed another way on purpose)"
  fi
elif [ "$KIND" = Casks ]; then
  # binary-only cask (no `app` stanza): the brew record is the install
  BV=$(brew list --cask --versions "$TOKEN_RB" 2>/dev/null | awk '{print $2}')
  [ "$BV" = "$VER" ] && ok "brew cask $TOKEN_RB $BV installed (no app bundle)" || gap "brew cask $TOKEN_RB is ${BV:-not installed}, source $VER"
elif [ "$KIND" = Formula ]; then
  BV=$(brew list --versions "$TOKEN_RB" 2>/dev/null | awk '{print $2}')
  [ "$BV" = "$VER" ] && ok "brew formula $TOKEN_RB $BV installed" || gap "brew formula $TOKEN_RB is ${BV:-not installed}, source $VER"
fi

# ---------- stamp ----------
finish "v$VER head=$(git rev-parse --short HEAD) wiki=$( [ -n "$WIKI" ] && git -C "$WIKI" rev-parse --short HEAD || echo -) tap=${CV:--}"
