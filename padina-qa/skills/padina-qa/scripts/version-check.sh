#!/bin/bash
# Phase 0: is the padina-qa this session loaded the installed one? After an update Claude Code can keep serving an
# older cached copy of the skill until /reload-plugins (SmartHiddenBar round 1 ran 0.1.1 with 0.2.0 installed).
# Usage: version-check.sh [installed_plugins.json]. Exit 0 = same version, 1 = mismatch (stop and reload), 2 = unknown.
set -uo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)   # plugin root (…/padina-qa/<version>)
loaded=$(sed -nE 's/^[[:space:]]*"version":[[:space:]]*"([^"]+)".*/\1/p' "$root/.claude-plugin/plugin.json" | head -n 1)
file=${1:-${CLAUDE_CODE_PLUGIN_CACHE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins}/installed_plugins.json}
installed=$(python3 -c 'import json, sys
d = json.load(open(sys.argv[1])).get("plugins", {})
v = [e.get("version", "") for k, es in d.items() if k.split("@")[0] == "padina-qa" for e in es]
print(max(v, key=lambda s: [int(x) if x.isdigit() else 0 for x in s.split(".")]) if v else "")' "$file" 2>/dev/null)
if [ -z "$loaded" ] || [ -z "$installed" ]; then
    echo "padina-qa version: loaded ${loaded:-?}, installed ${installed:-?} (could not compare: $file)"; exit 2
fi
if [ "$loaded" != "$installed" ]; then
    echo "padina-qa version MISMATCH: this session loaded $loaded, $installed is installed. Stop: run /reload-plugins, then start the skill again."
    exit 1
fi
echo "padina-qa version: $loaded (loaded = installed)"
