#!/usr/bin/env python3
"""The runnable check for autorun-clean.py and autorun-note.py: throwaway repos in a temp folder, a
fake `ssh` that serves a local bare repo as github.com, a fake `gh`, and a canned transcript.

  scripts/autorun-selfcheck.py         (the two submodule parts run beside the rest)
"""
import datetime, json, os, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.realpath(__file__))
tmpdir = tempfile.TemporaryDirectory()
T = os.path.realpath(tmpdir.name)
fails = 0


def put(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, mode)


put(f"{T}/bin/ssh", f'''#!/bin/sh
[ "$1" = -G ] && {{ echo "hostname github.com"; exit 0; }}
for last; do :; done
cmd=${{last%% *}}
hub=hub; case "$last" in *lib.git*) hub=lib;; *deep.git*) hub=deep;; esac
exec "$cmd" "{T}/$hub.git"
''', 0o755)
put(f"{T}/bin/gh", f'''#!/usr/bin/env python3
import json, sys
a, hub = sys.argv[1:], json.load(open("{T}/hub.json"))
opt = lambda k: a[a.index(k) + 1] if k in a else None
if hub.get("down"): sys.exit("gh: not logged in")
if a[0] == "api":
    print(hub["me"] if a[1] == "user" else "true" if a[1].split("/")[-1] in hub["protected"] else "false")
elif a[1] == "view": print(json.dumps(next(p for p in hub["prs"] if p["number"] == int(a[2]))))
else: print(json.dumps([p for p in hub["prs"] if p["state"] == opt("--state").upper()
        and opt("--head") in (None, p["headRefName"]) and opt("--base") in (None, p.get("base", "main"))]))
''', 0o755)
put(f"{T}/spy/git", f'''#!/bin/sh
PATH="{T}/bin:{os.environ['PATH']}"
case " $* " in *" ls-remote "*) [ -z "$SPY_RUN" ] || sh -c "$SPY_RUN";; *" worktree remove "*) echo "$*" >{T}/removal;; esac
exec git "$@"
''', 0o755)
put(f"{T}/home/.gitconfig", "[user]\nname=t\nemail=t@example.com\n[init]\ndefaultBranch=main\n[advice]\ndetachedHead=false\n")
ENV = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "CLAUDE", "GH_"))}
ENV.update(HOME=f"{T}/home", PATH=f"{T}/bin:{os.environ['PATH']}", CLAUDE_CONFIG_DIR=f"{T}/home/.claude",
           CLAUDE_CODE_SESSION_ID="sid-1")
LOG = f"{T}/home/.claude/projects/-x/sid-1.jsonl"
hub = {"me": "me", "protected": [], "prs": []}


def sh(cmd, cwd=None):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd or f"{T}/app", env=ENV, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"setup failed: {cmd}\n{r.stderr}")
    return r.stdout.strip()


def note(kind, content, log=LOG, at=None):
    at = at or time.time()
    stamp = datetime.datetime.fromtimestamp(at, datetime.timezone.utc).isoformat().replace("+00:00", "Z")
    os.makedirs(os.path.dirname(log), exist_ok=True)
    with open(log, "a") as f:
        f.write(json.dumps({"type": kind, "timestamp": stamp, "message": {"content": content}}) + "\n")


n = 0
def ran(cmd, log=LOG, ago=0, real=True):
    """Run `cmd` as a Bash call of the session `log` belongs to."""
    global n
    n += 1
    note("assistant", [{"type": "tool_use", "id": f"t{n}", "name": "Bash", "input": {"command": cmd}}], log,
         time.time() - ago)
    if real:
        sh(cmd)
    note("user", [{"type": "tool_result", "tool_use_id": f"t{n}", "content": "ok"}], log, time.time() - ago)


def work(name, where, text="x"):
    """One commit on the branch checked out in `where`; returns its sha."""
    put(f"{where}/{name.replace('/', '-')}.txt", text)
    sh("git add -A . && git commit -qm work", where)
    return sh("git rev-parse HEAD", where)


def pr(number, name, oid, state="MERGED", author="me", fork=False, **more):
    hub["prs"].append(dict(number=number, state=state, headRefName=name, headRefOid=oid, isCrossRepository=fork,
                           author={"login": author}, **more))
    sh(f"git push -q origin {oid}:refs/pull/{number}/head")


def squash(name):
    """What GitHub's squash merge leaves on main: the same change in a new commit."""
    sh(f"git merge -q --squash {name} && git commit -qm 'squash {name}' && git push -q origin main")


def merge(name):
    sh(f"git merge -q --no-ff -m 'merge {name}' {name} && git push -q origin main")


def check(label, want, *args, says="", env=None):
    global fails
    put(f"{T}/hub.json", json.dumps(hub))
    r = subprocess.run([sys.executable, f"{HERE}/autorun-clean.py", *args], env={**ENV, **(env or {})},
                       capture_output=True, text=True, cwd=T)
    out = r.stdout.strip() + r.stderr.strip()
    good = out.startswith(want + " ") and says in out and r.returncode == (want == "KEEP")
    fails += not good
    print(f"{'ok   ' if good else 'FAIL '} {label}" + ("" if good else f"\n      got: {out}"))


def expect(label, cond):
    global fails
    fails += not cond
    print(f"{'ok   ' if cond else 'FAIL '} {label}")


def has(ref):
    return subprocess.run(["git", "-C", f"{T}/app", "rev-parse", "-q", "--verify", ref], env=ENV,
                          capture_output=True).returncode == 0


def on_hub(name):
    return bool(sh(f"git ls-remote origin refs/heads/{name}"))


# --- repo: origin is "work-github:me/app.git", an ssh alias of github.com ------------------------
sh(f"git init -q --bare {T}/hub.git && git init -q {T}/app", T)
put(f"{T}/app/.gitignore", "node_modules/\n.env\nnotes.local\n")
put(f"{T}/app/.env", "KEY=1\n")
sh("git add .gitignore && git commit -qm first && git remote add origin work-github:me/app.git && git push -qu origin main")
APP = f"{T}/app"


# --- worktrees with submodules, one inside the other: app > ext/lib > deep ------------------------
def submodule_checks(part):
    for name in ("deep", "lib"):
        sh(f"git init -q --bare {T}/{name}.git && git init -q {T}/{name}", T)
        put(f"{T}/{name}/.gitignore", "bin/\n*.local\n")
        sh(f"git add . && git commit -qm first && git remote add origin work-github:me/{name}.git", f"{T}/{name}")
        if name == "lib":
            sh("git submodule add -q work-github:me/deep.git deep && git commit -qm deep", f"{T}/{name}")
        sh("git push -qu origin main", f"{T}/{name}")
    sh("git submodule add -q work-github:me/lib.git ext/lib && git commit -qm lib && git push -q origin main")
    SUB = f"{T}/wt-sub"
    LIB, DEEP = f"{SUB}/ext/lib", f"{SUB}/ext/lib/deep"

    def stays(label, says, before, after=None, cwd=SUB):
        """`before` makes the submodule worktree unsafe, `after` puts it back."""
        if before:
            sh(before, cwd)
        check(f"submodules, {label}: stays", "KEEP", "worktree", SUB, "--do", says=says)
        expect("  … it is still there", os.path.exists(f"{DEEP}/.gitignore"))
        if after:
            sh(after, cwd)

    ran(f"git worktree add -q -b feat/sub {SUB}")
    sh("git submodule update -q --init --recursive", SUB)
    refused = subprocess.run(["git", "-C", APP, "worktree", "remove", SUB], env=ENV, capture_output=True, text=True)
    expect("git itself refuses a clean worktree with submodules", "submodules cannot be" in refused.stderr)
    if part == "files":
        for label, at in (("worktree", SUB), ("submodule", LIB), ("nested submodule", DEEP)):
            stays(f"untracked file in the {label}", "uncommitted", "echo x >new.txt", "rm new.txt", at)
            stays(f"changed file in the {label}", "uncommitted", "echo x >>.gitignore", "git checkout -q .gitignore", at)
            stays(f"staged file in the {label}", "uncommitted", "echo x >new.txt; git add new.txt", "git rm -qf new.txt", at)
            stays(f"stash in the {label}", "stash", "echo x >>.gitignore; git stash -q", "git stash drop -q", at)
            stays(f"ignored file only in the {label}", "notes.local", "echo x >notes.local", "rm notes.local", at)
            stays(f"merge under way in the {label}", "under way", 'touch "$(git rev-parse --absolute-git-dir)/MERGE_HEAD"',
                  'rm "$(git rev-parse --absolute-git-dir)/MERGE_HEAD"', at)
            stays(f"cherry-pick under way in the {label}", "under way",
                  'touch "$(git rev-parse --absolute-git-dir)/CHERRY_PICK_HEAD"',
                  'rm "$(git rev-parse --absolute-git-dir)/CHERRY_PICK_HEAD"', at)
            stays(f"rebase under way in the {label}", "under way", 'mkdir "$(git rev-parse --absolute-git-dir)/rebase-merge"',
                  'rmdir "$(git rev-parse --absolute-git-dir)/rebase-merge"', at)
        return
    stays("edit in a submodule hidden by assume-unchanged", "hide edits",
          "git update-index --assume-unchanged .gitignore; echo x >>.gitignore",
          "git update-index --no-assume-unchanged .gitignore; git checkout -q .gitignore", DEEP)
    stays("locked", "locked", f"git worktree lock {SUB}", f"git worktree unlock {SUB}")
    p = subprocess.Popen(["sleep", "60"], cwd=DEEP)
    stays("a process works in one", "is working in it", None)
    p.kill(); p.wait()
    stays("unmerged commit in the worktree", "not provably merged", "git commit -q --allow-empty -m more",
          "git reset -q --hard HEAD~1")
    stays("commit on a submodule's HEAD only", "uncommitted", "git commit -q --allow-empty -m more",
          "git checkout -q HEAD~1; git reflog expire --expire=now --all", DEEP)
    stays("commit on a local branch of a submodule", "is not on its origin",
          "git branch side $(git commit-tree -m side HEAD^{tree})", None, LIB)
    hub["prs"].append(dict(number=70, state="OPEN", headRefName="side", headRefOid=sh("git rev-parse side", LIB)))
    stays("  … also with an open PR of it", "is not on its origin", None)
    hub["prs"][-1]["state"] = "MERGED"
    check("  … but not when a merged PR has it", "REMOVABLE", "worktree", SUB)
    hub["prs"].pop(); sh("git branch -qD side", LIB)
    stays("commit a submodule moved away from", "is not on its origin", "git commit -q --allow-empty -m more; git checkout -q HEAD~1",
          "git reflog expire --expire=now --all", DEEP)
    sh("git push -q origin HEAD:refs/heads/tmp && git commit -q --allow-empty -m more && git push -q origin HEAD:tmp", DEEP)
    sh("git checkout -q HEAD~1 && git fetch -q", DEEP); sh("git update-ref -d refs/heads/tmp", f"{T}/deep.git")
    stays("commit on a branch that is deleted on its origin", "is not on its origin", None,
          "git reflog expire --expire=now --all", DEEP)
    stays("a submodule has its own worktree", "worktrees of its own", f"git worktree add -q --detach {T}/wt-lib",
          f"git worktree remove {T}/wt-lib", LIB)
    stays("origin of a submodule cannot be reached", "origin cannot be reached", f"mv {T}/deep.git {T}/away.git",
          f"mv {T}/away.git {T}/deep.git")
    stays("origin of a submodule is a local folder", "folder on this computer", f"git remote set-url origin {T}/lib.git",
          "git remote set-url origin work-github:me/lib.git", LIB)
    sh("git branch side $(git commit-tree -m side HEAD^{tree})", LIB)
    sh("git submodule deinit -q --all", LIB); sh("git submodule deinit -q --all", SUB)
    check("submodules, commit in one that is no longer checked out: stays", "KEEP", "worktree", SUB, "--do", says="is not on its origin")
    put(f"{LIB}/lost.txt", "x")
    check("submodules, file in the folder of one that is not checked out: stays", "KEEP", "worktree", SUB, "--do", says="has files")
    os.remove(f"{LIB}/lost.txt")
    sh("git submodule update -q --init --recursive", SUB); sh("git branch -qD side", LIB)
    sh("echo x >new.txt && git add new.txt", DEEP)
    sh("git submodule deinit -q -f --all", LIB); sh("git submodule deinit -q -f --all", SUB)
    check("submodules, staged file in one that is no longer checked out: stays", "KEEP", "worktree", SUB, "--do", says="staged changes")
    sh("git submodule update -q --init --recursive", SUB)
    sh("git reset -q --hard", DEEP)
    stays("local branch that the origin's fetch setting would overwrite", "is not on its origin",
          "git config --add remote.origin.fetch +refs/heads/main:refs/heads/side; "
          "git branch side $(git commit-tree -m side HEAD^{tree})", None, LIB)
    stays("  … also when a graft makes it look published", "is not on its origin",
          'echo "$(git rev-parse HEAD) $(git rev-parse side)" >"$(git rev-parse --absolute-git-dir)/info/grafts"',
          'rm "$(git rev-parse --absolute-git-dir)/info/grafts"; git branch -qD side; '
          "git config --unset remote.origin.fetch refs/heads/side", LIB)
    stays("the only other copy of an ignored file is a link to it", "a.local",
          f"echo x >a.local; ln -s {DEEP}/a.local {APP}/ext/lib/deep/a.local", f"rm a.local {APP}/ext/lib/deep/a.local", DEEP)
    stays("a folder git cannot read", "git status", "mkdir shut; echo x >shut/x; chmod 0 shut", "chmod 700 shut; rm -r shut", DEEP)
    spy = {"PATH": f"{T}/spy:{ENV['PATH']}"}
    for what, cmd, undo, says in (
            ("a file", f"echo x >{DEEP}/late.txt", f"rm {DEEP}/late.txt", "uncommitted"),
            ("a commit", f"git -C {SUB} commit -q --allow-empty -m late", f"git -C {SUB} reset -q --hard HEAD~1", "changed during")):
        check(f"submodules, {what} made while it checks: stays", "KEEP", "worktree", SUB, "--do", says=says, env={**spy, "SPY_RUN": f"[ -e {T}/once ] || {{ touch {T}/once; {cmd}; }}"})
        sh(undo); os.remove(f"{T}/once")
    base = sh("git rev-parse HEAD", SUB)
    sh("git submodule update -q --init --recursive")
    sh("git commit -q --allow-empty -m more", f"{SUB}/ext/lib")
    sh("git add ext/lib && git commit -qm 'lib with a commit nobody pushed' && git push -q origin HEAD:main", SUB)
    stays("the worktree is merged and clean, a submodule's HEAD was never pushed", "is not on its origin", None)
    sh(f"git push -qf origin {base}:main && git reset -q --hard {base} && git submodule -q update --recursive", SUB)
    sh("git reflog expire --expire=now --all", LIB)
    other = f"{T}/home/.claude/projects/-x/sid-3.jsonl"
    ran(f"git -C {SUB} status", other)
    stays("another session worked in it today", "session sid-3", None)
    os.utime(other, (1, 1))
    put(f"{DEEP}/bin/x", "built")
    kept = LOG + ".kept"
    os.rename(LOG, kept); note("user", "please review PR #5")
    pr(5, "feat/sub", sh("git rev-parse HEAD", SUB))
    stays("not made by this session", "not made by this session", None)
    check("  … also with a PR it handled: stays", "KEEP", "worktree", SUB, "--pr", "5", "--do", says="not made by this session")
    os.rename(kept, LOG)
    check("submodules, all of it safe, without --do", "REMOVABLE", "worktree", SUB)
    expect("  … it is still there", os.path.exists(f"{DEEP}/.gitignore"))
    check("submodules, all of it safe", "REMOVED", "worktree", SUB, "--do", env=spy)
    expect("  … with force", "worktree remove --force" in open(f"{T}/removal").read())
    expect("  … it is gone", not os.path.exists(SUB))
    expect("  … the main checkout is not", os.path.exists(f"{APP}/ext/lib/.git"))


if sys.argv[1:]:
    submodule_checks(sys.argv[1])
    sys.exit(bool(fails))
parts = [subprocess.Popen([sys.executable, __file__, part], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
         for part in ("files", "commits")]

# merged by a merge commit, made by this session
ran(f"git worktree add -q -b feat/one {T}/wt-one")
work("feat/one", f"{T}/wt-one")
check("worktree with an unmerged commit stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="not provably merged")
sh("git push -q origin feat/one"); merge("feat/one")
pr(1, "feat/one", sh("git rev-parse feat/one"))
check("local branch still checked out in a worktree stays", "KEEP", "branch", APP, "feat/one", "--do", says="checked out in")
check("without --do nothing is removed", "REMOVABLE", "worktree", f"{T}/wt-one")
expect("  … the worktree is still there", os.path.isdir(f"{T}/wt-one"))

put(f"{T}/wt-one/new.txt", "x")
check("untracked file: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="uncommitted")
os.remove(f"{T}/wt-one/new.txt")
put(f"{T}/wt-one/feat-one.txt", "edited")
check("modified file: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="uncommitted")
sh("git update-index --assume-unchanged feat-one.txt", f"{T}/wt-one")
check("edit hidden by assume-unchanged: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="hide edits")
sh("git update-index --no-assume-unchanged feat-one.txt && git checkout -q feat-one.txt", f"{T}/wt-one")
put(f"{T}/wt-one/notes.local", "only here")
check("ignored file that exists only here: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="notes.local")
os.remove(f"{T}/wt-one/notes.local")
put(f"{T}/wt-one/.env", "KEY=2\n")
check("ignored file that differs from the main checkout: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says=".env")
put(f"{T}/wt-one/.env", "KEY=1\n")
put(f"{T}/wt-one/node_modules/x/i.js", "1")
sh(f"git worktree lock {T}/wt-one")
check("locked: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="locked")
sh(f"git worktree unlock {T}/wt-one")
p = subprocess.Popen(["sleep", "60"], cwd=f"{T}/wt-one")
check("a process works in it: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="is working in it")
p.kill(); p.wait()
other = f"{T}/home/.claude/projects/-x/sid-2.jsonl"
ran(f"git -C {T}/wt-one status", other)
check("another session worked in it today: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="session sid-2")
os.utime(other, (1, 1))
check("no transcript for this session: stays", "KEEP", "worktree", f"{T}/wt-one", "--do", says="transcript",
      env={"CLAUDE_CODE_SESSION_ID": "sid-9"})
check("relative path: refused", "KEEP", "worktree", "wt-one", "--do", says="absolute")
check("the main checkout is never removed", "KEEP", "worktree", APP, "--do", says="not a linked worktree")

hub["prs"].append(dict(number=90, state="OPEN", headRefName="stacked", base="feat/one"))
check("remote branch an open PR is based on: stays", "KEEP", "remote-branch", APP, "feat/one", "--do", says="open PR")
hub["prs"].pop(); hub["protected"] = ["feat%2Fone"]
check("protected remote branch: stays", "KEEP", "remote-branch", APP, "feat/one", "--do", says="protected")
hub["protected"] = []; hub["down"] = True
check("gh signed out: remote branch stays", "KEEP", "remote-branch", APP, "feat/one", "--do", says="gh cannot read")
hub["down"] = False
check("remote branch: merged, own PR", "REMOVED", "remote-branch", APP, "feat/one", "--do")
expect("  … it is gone from origin", not on_hub("feat/one"))
check("remote branch already deleted", "GONE", "remote-branch", APP, "feat/one", "--do")
check("worktree: merged, clean (build output and the same .env inside)", "REMOVED", "worktree", f"{T}/wt-one", "--do",
      env={"PATH": f"{T}/spy:{ENV['PATH']}"})
expect("  … without force", "force" not in open(f"{T}/removal").read())
expect("  … it is gone", not os.path.exists(f"{T}/wt-one"))
check("local branch: merged", "REMOVED", "branch", APP, "feat/one", "--do")
expect("  … it is gone", not has("refs/heads/feat/one"))

# squash-merged
ran(f"git worktree add -q -b feat/sq {T}/wt-sq")
tip = work("feat/sq", f"{T}/wt-sq")
sh("git push -q origin feat/sq"); squash("feat/sq")
check("squash merge without a merged PR to show it: stays", "KEEP", "worktree", f"{T}/wt-sq", "--do", says="not provably merged")
pr(2, "feat/sq", tip)
late = work("late", f"{T}/wt-sq")
check("commit made after the squash merge: worktree stays", "KEEP", "worktree", f"{T}/wt-sq", "--do", says="not provably merged")
check("  … and the remote branch stays, work goes on", "KEEP", "remote-branch", APP, "feat/sq", "--do", says="commits the remote one does not")
sh(f"git reset -q --hard {tip}", f"{T}/wt-sq")
check("squash-merged remote branch", "REMOVED", "remote-branch", APP, "feat/sq", "--do")
check("squash-merged worktree", "REMOVED", "worktree", f"{T}/wt-sq", "--do")
check("squash-merged local branch", "REMOVED", "branch", APP, "feat/sq", "--do")

# not this session's
sh(f"git worktree add -q -b other {T}/wt-other"); work("other", f"{T}/wt-other")
sh("git push -q origin other"); merge("other"); pr(3, "other", sh("git rev-parse other"))
check("foreign worktree, clean and merged: stays", "KEEP", "worktree", f"{T}/wt-other", "--do", says="not made by this session")
ran(f"git -C {T}/wt-other status; git worktree list; git log other")
check("  … also after this session looked at it", "KEEP", "worktree", f"{T}/wt-other", "--do", says="not made by this session")
ran(f"git worktree add -b other {T}/wt-other", ago=3600, real=False)
check("  … also when this session named it at another time", "KEEP", "worktree", f"{T}/wt-other", "--do", says="not made by this session")
check("  … also with a PR this session never handled", "KEEP", "worktree", f"{T}/wt-other", "--pr", "3", "--do", says="not made by this session")
check("foreign remote branch: stays", "KEEP", "remote-branch", APP, "other", "--do", says="not made by this session")
sh(f"git worktree remove {T}/wt-other")
check("foreign local branch: stays", "KEEP", "branch", APP, "other", "--do", says="not made by this session")
ran("gh pr view 3 -R me/app", real=False)
check("branch of the merged PR this session handled", "REMOVED", "branch", APP, "other", "--pr", "3", "--do")
hub["prs"][-1]["author"]["login"] = "someone"
check("remote branch of someone else's PR: stays", "KEEP", "remote-branch", APP, "other", "--pr", "3", "--do", says="someone's")
hub["prs"][-1]["author"]["login"] = "me"; hub["prs"][-1]["isCrossRepository"] = True
check("PR from a fork: remote branch stays", "KEEP", "remote-branch", APP, "other", "--pr", "3", "--do", says="fork")
hub["prs"][-1]["isCrossRepository"] = False
check("remote branch of the own PR this session handled", "REMOVED", "remote-branch", APP, "other", "--pr", "3", "--do")

# detached review worktree of a PR
sh("git checkout -q -b rev"); tip = work("rev", APP); sh("git push -q origin rev && git checkout -q main")
note("user", "please review PR #4")
ran(f"git worktree add -q --detach {T}/wt-rev {tip}")
pr(4, "rev", tip, state="OPEN")
check("review worktree of an open PR: stays", "KEEP", "worktree", f"{T}/wt-rev", "--pr", "4", "--do", says="not provably merged")
hub["prs"][-1]["state"] = "MERGED"
check("review worktree of a merged PR", "REMOVED", "worktree", f"{T}/wt-rev", "--pr", "4", "--do")

# shared names, a branch only checked out here, origin that is not GitHub
ran("git branch develop"); sh("git push -q origin develop")
check("shared name, local: stays", "KEEP", "branch", APP, "develop", "--do", says="shared")
check("shared name, remote: stays", "KEEP", "remote-branch", APP, "develop", "--do", says="shared")
check("default branch, remote: stays", "KEEP", "remote-branch", APP, "main", "--do", says="shared")
sh(f"git remote set-url origin {T}/hub.git")
sh("git push -q origin main:refs/heads/theirs && git fetch -q")
ran("git checkout -q theirs"); sh("git checkout -q main")
check("someone's remote branch this session only checked out: stays", "KEEP", "remote-branch", APP, "theirs", "--do", says="not made by this session")
ran("git checkout -q -b mine"); work("mine", APP); sh("git push -q origin mine; git checkout -q main"); merge("mine")
check("no GitHub: own branch contained in the default one", "REMOVED", "remote-branch", APP, "mine", "--do")
sh(f"git remote set-url origin {T}/nowhere.git")
check("origin unreachable: stays", "KEEP", "branch", APP, "mine", "--do", says="origin cannot be reached")


# --- autorun-note.py -----------------------------------------------------------------------------
def tell(*args):
    r = subprocess.run([sys.executable, f"{HERE}/autorun-note.py", *args], env=ENV, input="kept wt-x: unsure\n",
                       capture_output=True, text=True)
    return r.returncode, r.stdout


STATE = f"{T}/home/.claude/session-management"
expect("note: no settings", "decision model: not set\nnotify command: not set" in tell("settings")[1])
code, out = tell("notify", "kept one")
expect("note: nothing configured → recorded, not sent, no error", code == 0 and "nothing sent" in out
       and "kept wt-x" in open(f"{STATE}/autorun/sid-1.md").read())
with open(LOG, "a") as f:
    f.write(json.dumps({"type": "custom-title", "customTitle": "it's \"me\" $(x)"}) + "\n")
put(f"{STATE}/autorun.json", json.dumps({"notify_command": f"{T}/bin/tell --to 'a b'", "decision_model": "opus"}))
put(f"{T}/bin/tell", f'#!/bin/sh\nprintf "%s|" "$@" >{T}/sent; cat >>{T}/sent\n', 0o755)
expect("note: settings are read", "decision model: opus\nnotify command: set" in tell("settings")[1])
code, out = tell("notify", "kept one")
expect("note: command gets title and text, quoted safely", code == 0 and "notification sent" in out
       and open(f"{T}/sent").read() == "--to|a b|it's \"me\" $(x): kept one|kept wt-x: unsure")
put(f"{STATE}/autorun.json", '{"notify_command": "false"}')
code, out = tell("notify", "kept one")
expect("note: failing command is reported, record written", code == 1 and "notification failed" in out)
os.remove(f"{T}/sent"); tell("record")
expect("note: record sends nothing", not os.path.exists(f"{T}/sent"))

for part in parts:
    print(part.communicate()[0], end="")
    fails += part.returncode
print(f"\n{fails} check(s) failed" if fails else "\nall checks passed")
sys.exit(bool(fails))
