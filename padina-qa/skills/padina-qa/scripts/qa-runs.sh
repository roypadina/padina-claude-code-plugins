#!/bin/bash
# Run Scripts/qa.sh several times without an agent and decide pass/fail by script (padina-qa).
# Usage: qa-runs.sh <worktree> <runs dir> <prefix> <fast|full> <count> [VAR=value ...]
#   e.g. qa-runs.sh "$WT" "$RUN/runs" r1-after-fast fast 10    qa-runs.sh "$WT" "$RUN/runs" r1-after-load fast 3 QA_WORKERS=8
# Per run: <prefix>-<i>.log (qa.sh output), .results/.notes/.evidence (QA_KEEP_RESULTS, for the round report).
# A run whose log already has its "QA " summary line is kept (resume after an interruption); QA_RUNS_FRESH=1 deletes
# every <prefix>-<n>.* file first (a re-stabilise after a fix must not reprint the old runs).
# Writes <prefix>.summary.md; exit 0 only when every run exited 0 and no scenario changed result between runs.
set -uo pipefail
[ $# -ge 5 ] || { echo "usage: qa-runs.sh <worktree> <runs dir> <prefix> <fast|full> <count> [VAR=value ...]" >&2; exit 2; }
wt=$1; dir=$2; prefix=$3; tier=$4; count=$5; shift 5
case "$tier" in fast|full) ;; *) echo "tier must be fast or full" >&2; exit 2 ;; esac
[[ "$count" =~ ^[0-9]+$ ]] && [ "$count" -ge 1 ] || { echo "count must be a number >= 1" >&2; exit 2; }
[ -x "$wt/Scripts/qa.sh" ] || { echo "no executable $wt/Scripts/qa.sh" >&2; exit 2; }
mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
sum="$dir/$prefix.summary.md"
[ "${QA_RUNS_FRESH:-0}" = 1 ] && rm -rf "$dir/$prefix"-[0-9]* "$sum"
bad=0
{
    echo "# $prefix: Scripts/qa.sh $tier x$count${*:+ ($*)}"
    echo
    echo "| Run | Exit | Summary |"
    echo "|---|---|---|"
} > "$sum"
for i in $(seq 1 "$count"); do
    base="$dir/$prefix-$i"
    if ! grep -q '^QA ' "$base.log" 2>/dev/null || [ ! -f "$base.results" ]; then
        (cd "$wt" && env "$@" QA_KEEP_RESULTS="$base.results" Scripts/qa.sh "$tier" > "$base.log" 2>&1)
        echo "exit $?" >> "$base.log"
    fi
    rc=$(sed -n 's/^exit \([0-9]*\)$/\1/p' "$base.log" | tail -1)
    [ "${rc:-1}" = 0 ] || bad=1
    echo "| $i | ${rc:-?} | $(grep -m1 '^QA ' "$base.log" | sed 's/|/\//g') $(grep -E '^  (XFAIL|FAIL|XPASS|SKIP) ' "$base.log" | awk '{ printf "%s %s; ", $1, $2 }') |" >> "$sum"
done
# Flakes: a scenario whose result differs between runs (SKIP next to a result is a tier difference, not a flake).
# Several tests on one ID: the run's result for the ID is the worst of them (FAIL > XPASS > XFAIL > PASS).
flakes=$(for f in "$dir/$prefix"-*.results; do
        awk 'BEGIN { r["FAIL"] = 4; r["XPASS"] = 3; r["XFAIL"] = 2; r["PASS"] = 1 }
             $2 != "SKIP" && $1 !~ /^ZZ-/ && r[$2] > r[w[$1]] { w[$1] = $2 } END { for (i in w) print i, w[i] }' "$f"
    done | sort -u | awk '{ n[$1]++ } END { for (i in n) if (n[i] > 1) printf "%s ", i }')
{
    echo
    echo "Flakes (result differs between runs): ${flakes:-none}"
    echo "Verdict: $([ $bad = 0 ] && [ -z "$flakes" ] && echo GREEN || echo RED)"
} >> "$sum"
tail -n 2 "$sum"
[ $bad = 0 ] && [ -z "$flakes" ]
