# agents-monitor

Your agent can ask [Agents Monitor](https://github.com/roypadina/AgentsMonitor) which account has room left, read limits and history, and
change accounts, alerts and settings, on a Mac and on Windows.

**Requires** Agents Monitor 1.26.0 on a Mac, 1.25.8 on Windows, or newer: it has the command `agents-monitor` (Settings › General › Command line).

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install agents-monitor@padina
```

Then ask, for example:

- "Which of my accounts has room for two hours of work?"
- "How much of the weekly limit did I use each day last week?"
- "Hide the account Sandbox in the menu bar."

## What it does and does not do

- One skill, no hooks, no server, nothing in the background. Everything goes through the command, and the app does the work.
- Signing in, keys, ntfy topics and tokens stay in the app. The command never shows them.
- Turning alerts off, raising limits, changing where alerts go and removing things are refused until you turn on **Let commands change
  protected settings** in the app. This guards against mistakes; it is no wall against a program that edits the app's files.
- E-mail addresses show only when you ask for them.
