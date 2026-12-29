# agents-session-hopper

A skill that teaches Claude to steer [AgentsSessionHopper](https://github.com/roypadina/AgentsSessionHopper),
the Mac and Windows app and CLI that keeps your own Claude accounts side by side and continues the same Claude Code
conversation on another account near a usage limit.

With it, Claude knows:

- whether the session is supervised and on which profile it runs;
- how to switch, cancel a pending move, hold, show usage and the switch log (`sessionhopper status | switch [--cancel] | hold | log`);
- how messaging sessions on other accounts is turned on (`doctor`, `profiles share`);
- what to do about a "High memory use" alert (`sessionhopper doctor` lists the sessions to restart) and how to see that an account is on weekly hold (`sessionhopper status`), AgentsSessionHopper 1.31+;
- what warm-up is and how to read its plan (`sessionhopper warmup status [--json]`), without ever turning it on, off or sending a ping unasked;
- how to list an account's claude.ai cloud jobs (`sessionhopper warmup cloud list <profile>`), never creating, turning off or replacing one unasked;
- how to tell the idle guard that its work is finished or that it waits for you (`sessionhopper guard done|wait|on|off|status`, AgentsSessionHopper 1.30+);
- to end its turn when a move is pending, so the move lands cleanly;
- what to do when a moved session resumes with a `[sessionhopper]` message: redo the interrupted step,
  restart what was running, and carry on;
- never to change settings or enable paid usage unasked.

## Install

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install agents-session-hopper@padina
```

Install it in **every** profile (each Claude account folder has its own plugins). AgentsSessionHopper's
setup does this for you, or run per profile:

```bash
CLAUDE_CONFIG_DIR=~/.claude-work claude plugin marketplace add roypadina/padina-claude-code-plugins
CLAUDE_CONFIG_DIR=~/.claude-work claude plugin install agents-session-hopper@padina
```

The same in PowerShell on Windows:

```powershell
$before = $env:CLAUDE_CONFIG_DIR
$env:CLAUDE_CONFIG_DIR = "$HOME\.claude-work"
claude plugin marketplace add roypadina/padina-claude-code-plugins
claude plugin install agents-session-hopper@padina
$env:CLAUDE_CONFIG_DIR = $before
```

**Requires** AgentsSessionHopper 0.1.8+ (`brew install --cask roypadina/tap/agents-session-hopper`), or
[AgentsSessionHopper for Windows](https://github.com/roypadina/AgentsSessionHopper-Windows). The skill is the same on both.
Not affiliated with Anthropic.
