# ntfybar

A skill that teaches Claude Code and Codex the command line of [NtfyBar](https://github.com/roypadina/NtfyBar), the ntfy client for the
Mac menu bar and the [Windows system tray](https://github.com/roypadina/NtfyBar-Windows). One skill for both systems.

With it, an agent can:

- say whether NtfyBar is connected, paused or muted, and what is wrong with a server;
- change settings and the settings of a topic, mute and pause, add topics and servers, test a connection;
- prepare rules: one that only shows something can start at once, one that runs, opens, sends or copies something, or has a regular expression, waits, switched off, for you;
- count messages, and read or send them only for the topics you open for it.

What it cannot do without you: read a message, see a full topic name or a sign-in, send, start a command, allow a plugin. The switches are in
NtfyBar's Settings, off at first, and no command can turn them on. They guide agents that use the command; a program that runs under your
account can still read NtfyBar's files.

No hooks, no MCP server, nothing that runs in the background.

## Install

```
/plugin marketplace add roypadina/padina-claude-code-plugins
/plugin install ntfybar@padina
```

**Requires** NtfyBar 1.18.0 on the Mac, 1.17.1 on Windows, or newer. Mac: Settings › General › Command line shows the line that makes `ntfybar` available in your
terminal. Windows: the installer does it.
