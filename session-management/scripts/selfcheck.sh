#!/usr/bin/env bash
#
# The one runnable check for close-own-pane.sh, against a fake `cmux` that serves a canned tree
# and logs every close call, and a fake `ps` that puts $FAKE_TTY on the caller's ancestor chain.
# No framework — run it and read the output.
#
#   scripts/selfcheck.sh
#
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/cmux" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    *"tree --all --json"*) cat "$FAKE_TREE" ;;
    close-surface*) echo "$*" >>"$FAKE_LOG"
        [ -e "$FAKE_LOG.new" ] && { echo "OK surface:9 workspace:9"; exit 0; }
        case "$FAKE_CLOSE" in
            ok) echo "OK surface:9 workspace:9" ;;
            last) echo "Error: invalid_state: Cannot close the last surface"; exit 1 ;;
            *) echo "Error: not_found: Surface not found"; exit 1 ;;
        esac ;;
    close-workspace*) echo "$*" >>"$FAKE_LOG"
        grep -q '"pinned":true' "$FAKE_TREE" &&
            { echo "Error: protected: Pinned workspaces can't be closed while pinned."; exit 1; }
        [ -z "${FAKE_WS_FAIL:-}" ] || { echo "Error: $FAKE_WS_FAIL"; exit 1; }
        echo "OK workspace:9" ;;
    new-surface*) echo "$*" >>"$FAKE_LOG"; touch "$FAKE_LOG.new"; echo "OK surface:10" ;;
    *) exit 2 ;;
esac
EOF
cat >"$tmp/ghostex" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    sessions) cat "$FAKE_GX" ;;
    kill) echo "kill $2" >>"$FAKE_LOG"
        [ -z "${FAKE_GX_KILL_FAIL:-}" ] || { echo "Error: $FAKE_GX_KILL_FAIL"; exit 1; }
        echo "Killed $2" ;;
    pin-session) echo "pin $2 $3" >>"$FAKE_LOG" ;;
    *) exit 2 ;;
esac
EOF
# Fake ps answers every query with "1 $FAKE_TTY": ppid 1, and $FAKE_TTY as the tty or command.
printf '#!/usr/bin/env bash\necho "1 $FAKE_TTY"\n' >"$tmp/ps"
chmod +x "$tmp/cmux" "$tmp/ghostex" "$tmp/ps"
unset GHOSTEX_SESSION_ID
export PATH="$tmp:$PATH" FAKE_TREE="$tmp/tree.json" FAKE_LOG="$tmp/log" FAKE_GX="$tmp/gx.json" \
    GHOSTEX_CLI_EXECUTABLE="$tmp/ghostex"

# gxlist [!]<provider name>:<title> ... -> canned `ghostex sessions --json --full`. "!" pins it.
gxlist() {
    printf '%s\n' "$@" | jq -Rsc '{sessions: [split("\n")[] | select(. != "") | split(":") |
        {providerSessionName: (.[0] | ltrimstr("!")), sessionId: ("id-" + (.[0] | ltrimstr("!"))), alias: 1,
         globalRef: ("g:" + (.[0] | ltrimstr("!"))), title: .[1], isPinned: (.[0] | startswith("!"))}]}' >"$FAKE_GX"
}

# tree [!]<workspace>:<surface>,<surface> ... -> canned `tree --json`. "!" pins the workspace.
# Surface X has tty "tty-X"; a surface named "notty" has none.
tree() {
    local ws=() w
    for w in "$@"; do
        ws+=("$(jq -nc --arg w "${w%%:*}" --arg s "${w#*:}" \
            '{id:($w | ltrimstr("!")), pinned:($w | startswith("!")),
              panes:[{id:("p-" + ($w | ltrimstr("!"))), surfaces:[$s | split(",")[] |
                  {id:., tty:(if . == "notty" then null else "tty-\(.)" end)}]}]}')")
    done
    printf '%s\n' "${ws[@]}" | jq -sc '{windows:[{workspaces:.}]}' >"$FAKE_TREE"
}

fails=0
check() { # check <what> <close mode> <expected exit> <expected close calls, ";"-joined>
    : >"$FAKE_LOG"
    rm -f "$FAKE_LOG.new"
    FAKE_CLOSE=$2 bash "$here/close-own-pane.sh" ${ARGS:-} >/dev/null 2>&1
    local rc=$? calls
    calls=$(paste -sd ';' "$FAKE_LOG")
    if [ "$rc" = "$3" ] && [ "$calls" = "$4" ]; then
        printf 'ok    %s\n' "$1"
    else
        printf 'FAIL  %s\n        expected rc=%s [%s]\n        got      rc=%s [%s]\n' "$1" "$3" "$4" "$rc" "$calls"
        fails=$((fails + 1))
    fi
}

# The 2026-10-05 incident: the pane was moved out of the parent's workspace P into its own
# workspace C, but its env still says P.
export CMUX_SURFACE_ID=me CMUX_WORKSPACE_ID=P FAKE_TTY=tty-me
tree P:parent C:me
check "moved pane, alone in its workspace: closes its own workspace, never the stale one" last 0 \
    "close-surface --workspace C --surface me;close-workspace --workspace C"
check "cmux refuses with any other error: closes nothing more" notfound 1 \
    "close-surface --workspace C --surface me"
FAKE_WS_FAIL=boom check "close-workspace fails: reports it, exit 1" last 1 \
    "close-surface --workspace C --surface me;close-workspace --workspace C"
tree P:parent C:me,other
check "pane shares its workspace: closes only its own surface" ok 0 \
    "close-surface --workspace C --surface me"
check "cmux says last surface but the tree shows two: closes no workspace" last 1 \
    "close-surface --workspace C --surface me"
tree P:parent C:other
check "pane not found in the tree: closes nothing" ok 1 ""
tree P:me C:me
check "pane found in two workspaces: closes nothing" ok 1 ""
tree P:parent C:me
CMUX_SURFACE_ID='' check "not inside cmux: closes nothing" ok 0 ""

# $CMUX_SURFACE_ID leaked from another pane: its tty is not on this process's ancestor chain.
FAKE_TTY=tty-parent check "env names a pane whose tty isn't ours: closes nothing" last 1 ""
tree P:parent C:notty
CMUX_SURFACE_ID=notty FAKE_TTY=?? check "pane has no tty: closes nothing" last 1 ""

# Pinned workspaces can't be closed; never unpin one. Keep it with a fresh shell instead.
tree P:parent '!C:me'
check "pinned workspace, pane alone: opens a fresh shell there, closes only its own tab" last 0 \
    "close-surface --workspace C --surface me;new-surface --workspace C --pane p-C;close-surface --workspace C --surface me"
tree P:parent '!C:me,other'
check "pinned workspace, pane shares it: closes only its own surface" ok 0 \
    "close-surface --workspace C --surface me"

tree P:parent C:me
ARGS=--dry-run check "dry run: closes nothing, exit 0" last 0 ""
ARGS=--dry-run FAKE_TTY=tty-parent check "dry run, not our pane: exit 1" last 1 ""

# Ghostex: the session's `zmx run <name>` must be on our ancestor chain and select only itself.
export CMUX_SURFACE_ID='' GHOSTEX_SESSION_ID=gx-me FAKE_TTY="/x/zmx run gx-me -d"
gxlist "gx-me:my work" "gx-other:other work"
check "ghostex: kills its own session" ok 0 "kill gx-me"
ARGS=--dry-run check "ghostex dry run: closes nothing, exit 0" ok 0 ""
FAKE_GX_KILL_FAIL=boom check "ghostex kill fails: reports it, exit 1" ok 1 "kill gx-me"
FAKE_TTY="/x/zmx run gx-other -d" check "ghostex env leaked from another session: closes nothing" ok 0 ""
gxlist "gx-me:my work" "gx-other:gx-me"
check "ghostex name also another session's title: closes nothing" ok 1 ""
gxlist "gx-other:other work"
check "ghostex session not listed: closes nothing" ok 1 ""
# A closed pinned session stays in its sidebar folder as a dead row (maddada/Ghostex#435): unpin first.
gxlist "!gx-me:my work" "gx-other:other work"
check "ghostex pinned: unpins, then kills" ok 0 "pin gx-me false;kill gx-me"
ARGS=--dry-run check "ghostex pinned dry run: changes nothing" ok 0 ""
FAKE_GX_KILL_FAIL=boom check "ghostex pinned, kill fails: re-pins, exit 1" ok 1 "pin gx-me false;kill gx-me;pin gx-me true"
unset GHOSTEX_SESSION_ID

# close-trigger.sh (UserPromptSubmit hook): fires only on a whole-message session-close reply.
fires() { jq -nc --arg p "$1" '{prompt: $p}' | env -u CLAUDE_PLUGIN_ROOT bash "$here/close-trigger.sh" |
    jq -e '.hookSpecificOutput.additionalContext | test("close-own-pane.sh\" --dry-run")' >/dev/null 2>&1; }
for m in close 'Close.' 'close it' '1,3 then close' 'ok, close it' 'all, close' 'close it please' 'close, thanks'; do
    if fires "$m"; then printf 'ok    trigger fires on "%s"\n' "$m"; else
        printf 'FAIL  trigger should fire on "%s"\n' "$m"; fails=$((fails + 1)); fi
done
for m in 'close the PR' 'close RD-123' '/finish-session close' 'please close the file' 'closed' 'enclose it'; do
    if fires "$m"; then printf 'FAIL  trigger should not fire on "%s"\n' "$m"; fails=$((fails + 1))
    else printf 'ok    trigger ignores "%s"\n' "$m"; fi
done

# The injected text: the whole close step and nothing of the others, runnable paths, the path of the full
# file, and well under the 10,000 characters where Claude Code cuts hook text to a preview.
ok() { if eval "$2"; then echo "ok    $1"; else fails=$((fails + 1)); echo "FAIL  $1"; fi; }
text() { jq -nc '{prompt: "close"}' | env -u CLAUDE_PLUGIN_ROOT bash "$1/scripts/close-trigger.sh" |
    jq -r '.hookSpecificOutput.additionalContext'; }
root=$(cd "$here/.." && pwd)
body=$(text "$root")
step=$(sed -n '/^## 5\. Close/,$p' "$root/commands/finish-session.md" | sed "s|\${CLAUDE_PLUGIN_ROOT}|$root|g")
ok "trigger text: ends with the whole close step" '[ -n "$step" ] && [ "${body%"$step"}" != "$body" ]'
ok "trigger text: no other step" '[ "$(grep -c "^## " <<<"$body")" = 1 ]'
ok "trigger text: names the full command file" 'grep -qF "$root/commands/finish-session.md" <<<"$body"'
ok "trigger text: ${#body} characters, at most 8000" '[ "${#body}" -le 8000 ]'
mkdir -p "$tmp/plug/scripts" "$tmp/plug/commands"
cp "$here/close-trigger.sh" "$tmp/plug/scripts/"
printf '%s\n' '# x' '## 5. Something else' 'text' >"$tmp/plug/commands/finish-session.md"
body=$(text "$tmp/plug")
ok "trigger text, heading gone: says to read the file" \
    'grep -q "read the whole file" <<<"$body" && grep -qF "plug/commands/finish-session.md" <<<"$body"'

# session-procs.sh against a canned process table: claude is 100, its Bash tool shells are 200-220.
mkdir "$tmp/procs"
cat >"$tmp/procs/ps" <<'EOF'
#!/usr/bin/env bash
sh='/bin/zsh -c source /x/shell-snapshots/snapshot-zsh-1.sh && eval'
printf '%s\n' "  100     1 02:00:00 claude" "  200   100    10:00 $sh 'npm run dev'" "  201   200    10:00 node server.js" \
    "  210   100    10:00 $sh '\"/x/pullping\" live listen'" "  220   100    05:00 node /x/some-mcp-server.js" \
    "  300     1    05:00 $sh 'sleep 9'"
EOF
chmod +x "$tmp/procs/ps"
got=$(PATH="$tmp/procs:$PATH" CLAUDE_PID=100 bash "$here/session-procs.sh")
if [ "$got" = $'200 10:00 npm run dev\n201 10:00 node server.js' ]; then
    echo "ok    session-procs: own shells and children; no plugin monitor, MCP server or other session"
else fails=$((fails + 1)); printf 'FAIL  session-procs: got\n%s\n' "$got"; fi

# agent-state.sh against canned subagent transcripts
sa="$tmp/cfg/projects/-x/sid-1/subagents"; mkdir -p "$sa"
u='{"type":"user","timestamp":"2026-01-01T00:00:00.000Z","message":{"content":"go"}}'
call='{"type":"assistant","timestamp":"2026-01-01T00:00:01.000Z","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"sleep 99;\n echo x"}}]}}'
res='{"type":"user","timestamp":"2026-01-01T00:00:02.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"t1"}]}}'
txt='{"type":"assistant","timestamp":"2026-01-01T00:00:03.000Z","message":{"content":[{"type":"text","text":"done"}]}}'
printf '%s\n' "$u" "$call" >"$sa/agent-a1.jsonl"; echo '{}' >"$sa/agent-a1.meta.json"
printf '%s\n' "$u" "$call" "$res" >"$sa/agent-a2.jsonl"; echo '{"name":"two"}' >"$sa/agent-a2.meta.json"
printf '%s\n' "$u" "$call" "$res" "$txt" >"$sa/agent-a3.jsonl"; echo '{"name":"three"}' >"$sa/agent-a3.meta.json"
printf '%s\n' "$u" "$txt" >"$sa/agent-a4.jsonl"; echo '{"finished":true}' >"$sa/agent-a4.meta.json"
st() { CLAUDE_CONFIG_DIR="$tmp/cfg" CLAUDE_CODE_SESSION_ID=sid-1 bash "$here/agent-state.sh" "$@" | sed 's/ [0-9]*s / Ns /'; }
want=$'a1 - in-tool Ns Bash: sleep 99; echo x\na2 two thinking Ns \na3 three idle Ns '
if [ "$(st)" = "$want" ]; then echo "ok    agent-state: in-tool / thinking / idle, finished hidden"
else fails=$((fails + 1)); printf 'FAIL  agent-state: got\n%s\n' "$(st)"; fi
if st --all | grep -q '^a4 - finished '; then echo "ok    agent-state --all lists finished"
else fails=$((fails + 1)); echo "FAIL  agent-state --all misses finished"; fi

if [ "$fails" != 0 ]; then
    printf '\n%s check(s) failed\n' "$fails"
    exit 1
fi
printf '\nall checks passed\n'
