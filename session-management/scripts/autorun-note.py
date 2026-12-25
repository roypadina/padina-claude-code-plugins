#!/usr/bin/env python3
"""Settings, record and notification of `/finish-session autorun`.

  autorun-note.py settings                      the user's autorun settings and this session's name
  autorun-note.py record           <<'NOTE'     append the note to this session's record
  autorun-note.py notify "<title>" <<'NOTE'     the same, then send it with the user's notify command

Settings: ~/.claude/session-management/autorun.json, both keys optional:
  {"notify_command": "~/bin/notify-me", "decision_model": "opus"}
notify_command is a shell command line; it gets the title as its last argument and the text on
stdin. Record: ~/.claude/session-management/autorun/<session id>.md. Nothing configured: `notify`
records, says so and exits 0. Exit 1 = the command failed (the record is still written).
"""
import datetime, glob, json, os, re, subprocess, sys

HOME = os.path.expanduser("~/.claude/session-management")


def session_name(sid):
    """The name the user or Claude gave this session, else the start of its id."""
    root = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    names = {}
    for f in glob.glob(f"{root}/projects/*/{sid}.jsonl"):
        for line in open(f, encoding="utf-8", errors="replace"):
            if '"custom-title"' in line or '"ai-title"' in line:
                try:
                    rec = json.loads(line)
                except ValueError:
                    continue
                names[rec.get("type")] = rec.get("customTitle") or rec.get("aiTitle")
    return names.get("custom-title") or names.get("ai-title") or sid[:8]


def main():
    args = sys.argv[1:]
    if args[:1] not in (["settings"], ["record"], ["notify"]) or len(args) != (2 if args[0] == "notify" else 1):
        sys.exit(__doc__)
    sid = re.sub(r"[^\w-]", "", os.environ.get("CLAUDE_CODE_SESSION_ID", "")) or "unknown-session"
    conf = {}
    try:
        conf = json.load(open(f"{HOME}/autorun.json", encoding="utf-8"))
    except FileNotFoundError:
        pass
    except ValueError as e:
        print(f"{HOME}/autorun.json is not valid JSON ({e}); using no settings")
    command, model = conf.get("notify_command"), conf.get("decision_model")
    if args[0] == "settings":
        print(f"session name: {session_name(sid)}")
        print(f"decision model: {model or 'not set'}")
        print(f"notify command: {'set' if command else 'not set'}")
        return 0

    note = sys.stdin.read().strip()
    title = f"{session_name(sid)}: {args[1]}" if args[0] == "notify" else ""
    os.makedirs(f"{HOME}/autorun", exist_ok=True)
    record = f"{HOME}/autorun/{sid}.md"
    with open(record, "a", encoding="utf-8") as f:
        f.write(f"## {datetime.datetime.now():%Y-%m-%d %H:%M} {title or session_name(sid)}\n\n{note}\n\n")
    print(f"recorded in {record}")
    if not title:
        return 0
    if not command:
        print("no notify command set: nothing sent")
        return 0
    try:
        r = subprocess.run(["sh", "-c", command + ' "$1"', "sh", title], input=note, text=True,
                           capture_output=True, timeout=60)
        failed = r.returncode and (r.stderr.strip() or r.stdout.strip() or f"exit {r.returncode}")
    except subprocess.TimeoutExpired:
        failed = "no answer in 60 s"
    print(f"notification failed: {failed}" if failed else "notification sent")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
