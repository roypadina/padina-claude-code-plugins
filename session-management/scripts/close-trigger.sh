#!/usr/bin/env bash
#
# UserPromptSubmit hook. When the user's whole message is a session-close reply ("close",
# "1,3 then close", "ok, close it"), hand Claude the close step of /finish-session, so `close`
# still works after /compact dropped the command text. Any other prompt: prints nothing.
# Only that step, cut out by its heading, and the path of the rest: Claude Code replaces hook text
# over 10,000 characters with a 2,000 character preview. selfcheck.sh checks the size.
# Fails soft — any error prints nothing and exits 0, so it can never block a prompt.
#
p=$(jq -r '.prompt // empty' 2>/dev/null) || exit 0
shopt -s nocasematch
sep='[[:space:][:punct:]]'
word='(ok|okay|yes|please|thanks|thx|then|and|done|go|all|none|[0-9]+)'
re="^${sep}*(${word}${sep}+)*close([[:space:]]+(it|this|session|pane|out))?(${sep}+${word})*${sep}*$"
[[ $p =~ $re ]] || exit 0

root=$(cd "$(dirname "$0")/.." && pwd) || exit 0  # self-located: don't rely on the hook's env
f="$root/commands/finish-session.md"
[ -r "$f" ] || exit 0
body=$(awk '/^## / { on = /^## [0-9]+\. Close/ } on' "$f")
body=${body//'${CLAUDE_PLUGIN_ROOT}'/$root}
[ -n "$body" ] || body="Its close step was not found by its heading: read the whole file and follow the step that closes the session."
jq -n --arg c "The user's message looks like a reply to close this session. Below is the close step of /finish-session; \
its Trigger rule decides. If \`close\` plainly answers something else you just asked, ignore this.
The other steps are in $f (there \${CLAUDE_PLUGIN_ROOT} is $root). Unless that text is still in this conversation, \
read the file before you act: steps 2-3 (check the real state, verdict, the \`After the close:\` list), \
step 4 when the reply has picks, \"Autorun\" when an autorun was under way.

$body" '{hookSpecificOutput: {hookEventName: "UserPromptSubmit", additionalContext: $c}}' 2>/dev/null || exit 0
