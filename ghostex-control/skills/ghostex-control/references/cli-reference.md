# Ghostex CLI reference

Every command in `ghostex --help` of Ghostex 10.40.0 (agent rows and new verbs re-checked on 12.0.0, 2026-11-25, and on 13.0.0, 2026-12-10; changed rows re-read against the 13.10.1 help on 2026-12-21 and the 14.1.0 help on 2026-12-25), grouped, with a risk class. `gx` is the same
binary. `ghostex <command> --help` prints that command's usage and runs nothing (help gate in
`server/src/ghostex_cli/mod.rs`); the commands with their own help pages are listed at the end.

Risk: **R** read-only · **W** changes Ghostex state, not the window · **UI** acts on the visible app
(focus, open, switch) · **X** closes, deletes or kills · **N** network, account or install side
effects. Only **R** runs without a reason; **UI**, **X** and **N** need the user's request.

`<sel>` = selector: global ref (`S…:P…:G…`, preferred), session id, zmx name, agent session id,
`project:title`, title (exact, then case-insensitive substring) or a numeric alias from the last
printed `gx sessions` list.

## Sessions: list, find, lifecycle

| Command | Risk | Notes |
|---|---|---|
| `sessions \| s \| ls [--ungrouped\|-u] [--json [--full]] [--mobile-summary]` | R | `--json` → `{ok, sessions[]}`: `globalRef,title,status,projectId,projectName,projectPath,agentName,agentSessionId,zmxName`. The human list also rewrites the numeric alias cache |
| `state \| dump-state` | R | Sidebar state JSON: `projects`, `sessions`, `product` |
| `session-groups [--project-id id] [--json]` | R | `groups[] {groupId,projectId,title,sessionIds}` |
| `previous-sessions [--query t] [--limit n] [--cursor c] [--project-id id] [--json]` | R | Closed sessions, newest first |
| `create-session [title] [--input text] [--start] [--project-id id \| --no-project] [--group-id id] [--cwd path]` | W | Terminal session (`--no-project`: No project, home folder). `--input` runs once, after `.zshrc`, from the first precmd — **refused from an agent session since 12.0.0** (`Only your own devices can supply a raw launch plan or startup command.`). `--start` makes the pty live. Result `{ok, session{projectId,sessionId,…}, provider}` |
| `terminal \| t [--cwd path] [--title t] [-- command...]` | W | Quick terminal record, **not started** (13.0.0: `status: unknown`, the command never runs, the user sees nothing); registers a project for an unknown `--cwd` |
| `create-agent <agentId> (--project-id id \| --no-project) [--group-id id] [--model m] [--effort e] [--first-input-draft t] [--run-on loc] [--account n\|email] [--defer-start] [--replace-empty-sessions] [--allow-hidden]` | W | Agent session with a per-session model/effort |
| `run-agent <agentId> [--allow-hidden]` | UI | Clicks a configured agent button |
| `rename-session <sessionId> <title> [--json]` | W | Sidebar title |
| `rename-command <sel> <title>` | W | The agent's own rename command; wakes a sleeping session to deliver it |
| `tag-session <id> <tag\|none>` | W | One tag per session |
| `session-note read\|save --session-id id [--project-id id] [--note t] [--json]` | R / W | Note on the agent conversation |
| `sleep <sel\|all> [--json]`, `wake <sel\|all> [--json]` | W | Never `all` |
| `sleep-session\|pin-session <id> [true\|false]`, `park-session <sel> [true\|false] --json` | W | Raw flags. `pin-session <id> true --sidebar-order <n>` pins at a place (lower first) |
| `kill \| k <sel\|all> [--json]` | X | Ends the process and any unfinished agent turn. Never `all` |
| `close-session\|restart-session\|fork-session\|reload-session <id>` | X / W | Lifecycle by raw id |
| `restore-previous-session --project-id id --session-id id [--json]` | W | Brings a closed session back as a new one |
| `close-after-done <id>` | W | Toggle: close the pane when its command exits. Optional extension since 12.x, off by default (`closeAfterDoneEnabled`, Settings > Extensions > Built-in on 13.10.1, agents may `settings set` it), refused while off, not in `--help` |
| `delayed-send <id> (--delay-ms n \| --when-agent-finishes \| --when-all-agents-finish) \| --cancel` | W | Arms an Enter trigger. Optional extension, off by default (`delayedSendEnabled`, Settings > Extensions > Built-in on 13.10.1) |
| `move-session-to-project <sel> --to <project> --json` | W | Moves a No project chat into a project |
| `bring-back-fork <sel> [--json]` | W | Sends a fork's new turns back into its parent conversation |
| `mark-session-unread <sel>` | W | |
| `acknowledge-session-attention <sel>` | W | Marks the attention event seen |
| `export-transcript <sel> [--project-id id] [--json]` | R | Writes a Markdown file, prints its path |

## Session groups

| Command | Risk | Notes |
|---|---|---|
| `create-session-group --project-id id [--title t] [--json]` | W | Prints the group id |
| `rename-session-group --project-id id --group-id id --title t [--json]` | W | |
| `delete-session-group --project-id id --group-id id [--json]` | X | Closes every session in it |
| `move-session-to-group <sel> --group-id id [--json]`, `remove-session-from-group <sel> [--json]` | W | |
| `focus-group <groupId>` | UI | |

Group edits go through the running app (Ghostex 10.36+).

## Input and output

| Command | Risk | Notes |
|---|---|---|
| `send-text <sel> <text>` | W | Types, no Enter, never signed |
| `send-enter <sel>`, `send-key <sel> <key>` | W | Keys: `enter`, `ctrl-c`, `escape`, `tab`, arrows |
| `send-message \| message \| msg <sel> <text>` | W | Text + Enter. From an agent session it appends a sender block; an unmatched first argument is taken as an agent id |
| `read-text \| read-messages \| read-thread <sel> [--lines n \| --all] [--visible] [--json]` | R | Terminal text (default last 40 lines) |
| `wait-for-text <sel> <regex> [--timeout-seconds n] [--interval-seconds n] [--lines n] [--json]` | R | Exit 1 on timeout or dead session |
| `run-in-terminal --project-id id [--session-id id\|--cwd path] [--paste] [--json] (--command t \| -- cmd...)` | W | Runs in the project's Commands panel terminal, not in a session; `--paste` types without Enter |

## Session chat (agent sessions)

| Command | Risk | Notes |
|---|---|---|
| `read-session-chat <sel> [--last n] [--all] [--grep t] [--role r] [--context n] [--since d] [--until d] [--format text\|json] [--history-mode turns\|detail] [--subagent s] [--wait-ms n --fingerprint f]` | R | Conversation, not screen. Does not wake a sleeping session |
| `read-session-chat-queue <sel> --json`, `read-session-chat-skills`, `read-session-chat-files`, `read-session-files-links`, `read-session-details <sel> [--refresh] --json` | R | |
| `send-session-chat-message <sel> <text>` | W | Signed from an agent session |
| `queue-session-chat-prompt <sel> <text>` and the `update-/remove-/reorder-/send-session-chat-queued-prompt` family | W | The prompt queue |
| `answer-session-chat-prompt <sel> --answer-json json` | W | Answers a pending question or approval: only when the user decided the answer |
| `interrupt-session-chat <sel>` | W | Agent-aware interrupt |
| `rewind-session-chat <sel> --message-id uuid --json` | X | Drops the conversation after that prompt |
| `select-session-chat-model <sel> [--model m --effort e] [--scope session\|default] [--mode m] [--fast-mode on\|off] [--permissions …] [--defer] --json` | W | `--scope default` changes the agent's default |
| `handoff-session-chat-draft <sel>`, `set-session-chat-draft …`, `send-session-chat-key …`, `switch-draft-agent …` | W | Composer draft |
| `search-agent-prompts [--query t] [--agents a,b] [--project p] [--limit n] --json`, `read-agent-prompt-text --key k --json` | R | Every prompt sent from this machine |
| `toggle-agent-prompt-favorite`, `resolve-agent-prompt-launch` | W / R | |
| `session-chat-rpc <method> --params-base64 b64` | W | Remote chat clients |

## Agents and coordinators (own help pages)

| Command | Risk | Notes |
|---|---|---|
| `agents whoami [--json]` | R | The calling session, from the environment |
| `agents types [--json]`, `agents list [--all] [--json]` | R | |
| `agents create <agentId> [--title t] [--project-id id \| --path dir] [--task t \| --body-file p\|-] [--model m] [--effort e] [--chrome] [--role line] [--lead ref\|self] [--allow-hidden] [--standalone] [--computer name]` | W | Returns `globalRef`; `--path` adds the folder as a project (net-new). The agent-session launcher from an agent since 12.0.0 |
| `agents send <ref> <text> \| --body-file p\|- [--interrupt \| --queue \| --with-next] [--request-id id]` | W | Signed; states `delivered/accepted/pending/queued/held`. `--with-next` holds an FYI until the recipient's next message. `--as-user` is refused inside a Ghostex session |
| `agents send --main-coordinator (--project-id id \| --path dir) [--computer n] [--if-none create\|session] …` | W | Reach another project's main coordinator |
| `agents wait-reply <ref> [--contains t] [--timeout s] [--after id\|now] [--json]` | R | Blocks until the next reply; exit 1 on timeout (default 600 s) |
| `agents held [<ref>]`, `agents unhold <ref> (<req-id>… \| --all)` | R / W | `--with-next` notes |
| `agents role set\|show\|clear [--session ref]` | W | Standing role line re-injected after `/clear` or compaction |
| `agents close <ref>` | X | One agent session; no bulk mode |
| `agents switch-account <ref> --account n\|email [--force] [--user-named] [--json]`, `agents reload <ref> [--json]` | X | `--force` and `reload` lose the current turn; `--user-named` only when the user named a manual-only account |
| `accounts [--all] [--refresh] [--json]`, `accounts status` | R | Claude and Codex accounts, usage, resets |
| `accounts use-reset <number\|email> [--agent claude\|codex] [--reset n] [--json]` | N | Spends a limit reset: only when the user asks |
| `coordinator create\|promote\|list\|status\|start-thread\|link\|unlink\|rename-self\|rename\|resolve\|reopen\|…` | W | See `ghostex coordinator --help` and `ghostex coordinator guide`. Also `item`, `board`, `remember`, `set-goal`, `playbook`, `make-main` |
| `computers [--json]` | R | Connected computers (`add\|remove\|access`: the user's own terminal only); `--computer <name>` on sessions/agents/coordinator verbs |

## User-facing helpers (12.0.0, 13.0.0)

| Command | Risk | Notes |
|---|---|---|
| `needs-you add "<what>" [--detail t] [--command t] [--answer label]… [--recommended label] [--answer-detail label=text]… [--free-text] \| list [--all] \| done Q<n> \| drop Q<n>\|S<n>` | W | A step only the user can do, above the chat box; answer arrives as `Q<n>: Done`. Titles that start with run/type/paste… need a ``` block, link or `code` in `--detail`; questions need `--answer`; 100 open per session (`needs-you --help`) |
| `needs-you status "<what happened>" [--detail markdown (≤4000 chars)] [--link url] [--session ref]`; also `needs-you answer "<headline>" --detail markdown` | W | A short report that asks nothing, under Statuses in the Inbox (`S<n>`). In an ordinary chat only when the user asked |
| `reminder add "<message>" (--in 30m\|2h\|1h30m\|3d \| --at "09:00"\|"tomorrow 08:30"\|ISO) [--session ref] \| list [--all] \| cancel R<n>` | W | The message arrives in this chat at that time (wakes or reopens the session) |
| `question show <Q12\|G….Q12> [--json]` | R | One question whole by its tag |
| `shown-command open <id>` | UI | Opens a No project terminal with a fixed Ghostex command typed in, not run (ids: `ghAuthLogin`, `claudeSwapInstall`, …; `shown-command --help`) |
| `secret request --label t --reason t [--placeholder t] [--timeout-minutes N (default 10, max 60)] [--ask-again] [--session ref]` | W | Private card (chat view only); returns `{status:"saved", file, keep, next}` (`declined`/`timedOut`/`cancelled` exit 1; in a coordinator thread the card also shows in the coordinator's chat) — read the file only inside the command; kept with no expiry unless the user picks 1 week / 1 month; a saved answer is reused for the same label within an hour; at most 4 waiting per session [source 13.0.0]; `secret guide` |
| `secret providers list\|add\|remove\|check` | R / N | 1Password accounts |
| `message show <M12\|G….M12> \| list [--last N] [--grep t]` | R | The user's numbered messages |
| `work item …`, `work topic`, `work next-tag` | W | Work panel items (`ghostex work --help`) |
| `clear-command <sel> [--timeout s] [--no-wait] [--json]` | X | The agent's own `/clear`; refused while it works, waits on you or has queued messages |
| `compact-command <sel> [--timeout s] [--no-wait] [--json]` | X | The agent's own `/compact` (Claude Code, Codex), waits for it to finish; same refusals as `clear-command` (13.6+) |
| `link add\|remove\|pin\|list …`, `link-session <sel> …` | W | Link a session to PRs / issues / tickets |
| `project status [--computer n \| --all-computers] [--project-id id] [--json]` | R | Git state of the project on every computer |
| `autopilot [status\|on\|off\|log …]` | R / W | Keeps sessions going while the user is away; only on request |
| `help ask "<question>" [--new] [--json]` | W | Asks a Ghostex Help session |

## Projects and workspaces

| Command | Risk | Notes |
|---|---|---|
| `switch-project (--project-id\|--path\|--name) v` | UI | |
| `project-folder add\|remove\|main <folder> (--project-id\|--path\|--name)` | W | A project's extra folders; only on request |
| `relocate-project --project-id id --path dir` | W | Repoints a project whose folder is missing |
| `add-project <path> [--name n] [--create-if-missing] [--workspace w]` | W | Net-new sidebar project |
| `remove-project (--project-id\|--path\|--name) v` | X | Deletes session records; close sessions first |
| `move-project`, `group-project`, `restore-recent-project` | W | |
| `workspace list \| instructions <w> \| create \| rename \| move-project \| delete` | R / W / X | Changes are refused from agent sessions and Ghostex panes (Settings > Workspaces only) |
| `projects [--all] [--json] [--computer n]`, `rename-project`, `relocate-project`, `move-project-folder` | R / W | `move-project-folder` only when the user asked |
| `clone-repository <url> <dest> [--workspace w] --json` | N | Clones and registers |
| `browse-directories`, `discover-source-control --json`, `lookup-repository … --json` | R | |
| `read-sidebar-project-collections --json`, `read-sidebar-spaces --json`, `read-custom-session-tags --json` | R | The `update-*` counterparts replace the whole state: avoid |

## Files, UI, notifications

| Command | Risk | Notes |
|---|---|---|
| `open \| o <path...>`, `ghostex <path>` | UI | Opens in Ghostex |
| `edit \| e [--wait] [--goto] <file...>` | UI | Embedded Code view; `--goto file:line` |
| `focus <sel> [--json]`, `focus --agent-session-id id --agent a --if-running`, `focus-session <id\|--index n>` | UI | |
| `attach \| a \| resume \| r [sel]` | UI | Attaches the current terminal to the session |
| `floating-editor \| fe -- <editor> [args]`, `floating-monaco-editor \| fme <file>`, `toggle-sidebar` | UI | |
| `notify --title t [--body b] [--session-id id]` | W | Bell row; defaults to the calling session |
| `show <file.html> [--title t] [--replaces page]… [--json] [--allow-broken --reason t]`, `visual check …`, `visual build <spec.json> [--out page.html]` | W / R | Chat cards: `ghostex visual guide visuals\|forms\|pages`. `show` checks six sizes and refuses a broken page (`--no-check` is refused); `page retire <page>…` retires published pages |
| `screenshot [out.png]`, `bundle [dir]` | R | Capture the Ghostex window |
| `logs [--file f] [--lines n] [--grep t] [--json]` | R | |

## Settings, extensions, server, setup

| Command | Risk | Notes |
|---|---|---|
| `guide [overview\|features\|settings\|hotkeys]` | R | The built-in manual |
| `settings list [--json] [--writable] [--tab id]`, `settings get <key> [--json]` | R | |
| `settings set\|reset <key> …`, `settings hotkeys set\|reset …` | W | Through the running app; only on request |
| `settings open [<key>]` | UI | |
| `theme [read\|set k=v …\|undo\|redo\|history]` | R / W | Look settings as one change; only on request |
| `extensions list\|catalog [--json]`, `extensions state <id> [--json]` | R | |
| `extensions install\|install-local\|uninstall <id>`, `extensions state <id> --set k=v` | N / W | |
| `server restart [--json]` | X | Never from a session to fix a problem |
| `server status [--json]`, `server version`, `ports [--json]`, `resources [--json]` | R | |
| `server start`, `server stop` | W | Control plane only |
| `server stop-all` | X | Kills every tracked session |
| `server endpoint` | R | Prints the auth token: never in a transcript |
| `agent-sync status\|plan [--json]` | R | `apply` rewrites agent folders |
| `agent-cli status`, `app-update status\|check`, `tailcat status`, `android-check` | R | Their install/enable verbs are **N** |
| `account-login`, `app-update install\|auto`, `agent-cli install\|update`, `tailcat enable\|disable` | N | |

## Automations, actions, board, issues, team

Help pages: `ghostex automations --help`, `ghostex quick-actions --help`. Read verbs
(`automation-state`, `issues status`, `board` reads, `team status`) are **R**; saving, running,
deleting, posting to Slack, creating tickets and `team deploy` are **W/N**. Route to the
`ghostex board guide` and `ghostex --help` (the bundled ghostex-cli / ghostex-manage-beads skills are gone since 12.0.0).

## Commands with their own help page

`account-login accounts agent-cli agentbox agents app-update claude-cloud coordinator orchestrator
automations bd beads board browser browser-use computer-use spaceo cli editor-daemon extensions
feedback find f agents-orchestration generate-title guide manage-beads notify visual history h
move-codex-session paired-device-seen ports resources quick-actions previous-sessions
restore-previous-session saved-prompts session-chat-rpc server settings tailcat voice web
needs-you reminder secret shown-command chief lead role cleanup docs media connectors wait work cloud agent-hooks acp-agents import-chats`

For these, `--help` is handled by the command itself, not by the global gate. Pass a bare
`<command> --help`, never `--help` mixed into a real invocation.

## Global flags

`--port <n>`, `--timeout <ms>`, `--token-stdin` (temporary remote token from stdin). Never use
`--token <t>`: argv is visible to other processes.
