#!/usr/bin/env python3
"""Remove ONE merged worktree, local branch or remote branch of this session, or say why not.

`/finish-session autorun` works with nobody watching, so the proof lives here and not in the
model's judgement. Without --do it only reports. Anything it cannot prove is kept.

  autorun-clean.py worktree      <absolute path>           [--pr N] [--do]
  autorun-clean.py branch        <absolute repo path> NAME [--pr N] [--do]
  autorun-clean.py remote-branch <absolute repo path> NAME [--pr N] [--do]     (remote: origin)

Clean the remote branch first, then the worktree, then the local branch: the local branch's
reflog is what proves this session made it.

--pr N: the pull request this session handled. It lets a branch or worktree that this session
did not create through, when it is that PR's own head, and finds the PR of a detached worktree.

Removed only when all of this holds:
  - own: git's creation time of the worktree or branch falls inside a tool call of this session
    that created it by name, or it is the head of the PR this session handled (--pr);
  - merged: its tip is contained in origin's default branch as it is now, or in the head of a
    merged PR (squash and rebase merges). No commit is newer than that, so none is unpushed;
  - worktree: a linked one, clean, not locked, no rebase or merge under way, no process working in
    it, no other session that ran something on it in the last day, and no ignored file that would be lost (build output, or the same file in the main checkout);
  - remote branch: not a shared or protected one. On GitHub it is the head of a merged PR that the
    signed-in user opened from this same repository, not from a fork, and no open PR uses it.
    Elsewhere this session created it, not checked out an existing one.

A worktree with checked-out submodules is the only one removed with --force, because git refuses it
otherwise, also when it is clean. For that one this session must have made the worktree itself (--pr is not
enough), and right before the removal, in it and in every submodule, nested ones too:
  - nothing changed, staged, untracked or stashed, no lost ignored file, no operation under way;
  - every commit of a submodule (HEAD, where HEAD has been, all local refs) is on its origin as it is
    now, or in the head of a merged PR of that branch. An origin on this computer does not count.
Any other worktree goes without --force, so `git worktree remove` refuses again by itself, and the
remote delete carries a lease on the exact commit that was checked. Exit 0 = removable, removed or already gone;
1 = kept (the line says why).
"""
import argparse, datetime, filecmp, glob, json, os, re, subprocess, sys, time

SHARED = re.compile(r"(main|master|trunk|dev|devel|develop|development|next|stag(e|ing)|qa|test|"
                    r"prod|production|release|stable|gh-pages)$|(release|releases|hotfix|support)/", re.I)
REBUILT = {"node_modules", ".venv", "venv", "bin", "obj", "dist", "build", ".build", "out", "target",
           "DerivedData", "Pods", "__pycache__", ".next", ".turbo", ".cache", ".gradle", ".swiftpm",
           "coverage", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".DS_Store"}
ENV = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") or k.startswith("GIT_SSH")}
# Local grafts and replace refs can make a commit look published. The path never exists.
ENV.update(GIT_NO_REPLACE_OBJECTS="1", GIT_GRAFT_FILE="/dev/null/none")


class Keep(Exception):
    pass


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, env=ENV, timeout=120, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Keep(f"{cmd[0]} did not run: {e}")


def git(repo, *args, why=None):
    r = run("git", "-C", repo, *args)
    if r.returncode:
        raise Keep(why or f"git {args[0]} failed: {(r.stderr.strip() or 'no output').splitlines()[-1]}")
    return r.stdout.strip()


def contains(repo, tip, whole):
    return run("git", "-C", repo, "merge-base", "--is-ancestor", tip, whole).returncode == 0


# --- this session's own transcript: what it ran and when -----------------------------------------

def session_files():
    sid = os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if not re.fullmatch(r"[\w-]+", sid):
        raise Keep("this session's id is unknown, so nothing can be proved to be its own")
    root = os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "projects")
    files = glob.glob(f"{root}/*/{sid}.jsonl") + glob.glob(f"{root}/*/{sid}/**/*.jsonl", recursive=True)
    if not files:
        raise Keep("this session's transcript was not found, so nothing can be proved to be its own")
    return root, files


def history():
    """([(tool, input text, start, end)], [text the user typed]) of this session and its subagents."""
    calls, ends, typed = {}, {}, []
    for f in session_files()[1]:
        for line in open(f, encoding="utf-8", errors="replace"):
            try:
                rec = json.loads(line)
                at = datetime.datetime.fromisoformat(rec["timestamp"].replace("Z", "+00:00")).timestamp()
                content = rec["message"]["content"]
            except (ValueError, KeyError, TypeError, AttributeError):
                continue
            if isinstance(content, str):
                content = [{"type": "text", "text": content}]
            for b in content:
                if b.get("type") == "tool_use":
                    calls[b["id"]] = (b["name"], b["input"], at)
                elif b.get("type") == "tool_result":
                    ends[b["tool_use_id"]] = at
                elif b.get("type") == "text" and rec.get("type") == "user":
                    typed.append(b["text"])
    out = []
    for i, (name, inp, at) in calls.items():
        text = inp.get("command", "") if name == "Bash" else json.dumps(inp, ensure_ascii=False)
        if "autorun-clean.py" not in text:  # asking about a thing is no proof of having made it
            out.append((name, text, at, ends.get(i, at)))
    return out, typed


def made_here(created, name, verbs):
    """A call of this session that names it and creates such things was running when git made it."""
    word = re.compile(rf"(?<![\w.-]){re.escape(name)}(?![\w-]|\.\w)")
    return any(start - 2 <= created <= end + 2 and word.search(text)
               and (tool == "EnterWorktree" or re.search(verbs, text))
               for tool, text, start, end in history()[0])


def handled(pr):
    calls, typed = history()
    rx = re.compile(rf"(?:pull/|\bpr\s+(?:[a-z-]+\s+)?#?){pr}\b", re.I)
    return any(rx.search(t) for t in typed) or any(rx.search(c[1]) for c in calls)


# --- origin and its pull requests ----------------------------------------------------------------

class Origin:
    def __init__(self, repo):
        self.repo = repo
        head = git(repo, "ls-remote", "--symref", "origin", "HEAD", why="origin cannot be reached")
        m = re.search(r"^ref: refs/heads/(\S+)\s+HEAD$\n^([0-9a-f]{40,})\s+HEAD$", head, re.M)
        if not m:
            raise Keep("origin has no default branch")
        self.default, self.tip = m.groups()
        git(repo, "fetch", "-q", "--refmap=", "--no-tags", "--no-write-fetch-head", "origin", f"refs/heads/{self.default}")
        self.slug = self.github()

    def github(self):
        """[HOST/]OWNER/REPO for gh, or None when origin is not GitHub."""
        url = git(self.repo, "remote", "get-url", "origin")
        m = re.match(r"(?:https?://|ssh://)?(?:[^@/]+@)?([^/:]+)(?::\d+)?[:/]([^/]+/[^/]+?)(?:\.git)?/?$", url)
        if not m or url.startswith(("/", ".", "file:")):
            return None
        host, slug = m.groups()
        if not url.startswith("http"):  # an ssh alias (Host work-github) hides the real host
            real = re.search(r"^hostname (\S+)", run("ssh", "-G", host).stdout, re.M)
            host = real.group(1) if real else host
        if host in ("github.com", "ssh.github.com"):
            return slug
        return f"{host}/{slug}" if "github" in host else None

    def gh(self, *args):
        r = run("gh", *args)
        if r.returncode:
            raise Keep(f"gh cannot read {self.slug} (signed out, or the wrong account?)")
        return r.stdout.strip()

    def api(self, what, jq):
        host = ["--hostname", self.slug.split("/")[0]] if self.slug.count("/") == 2 else []
        return self.gh("api", *host, what, "--jq", jq)

    def prs(self, *args):
        return json.loads(self.gh("pr", "list", "-R", self.slug, "--json", "number", *args))

    def merged_pr(self, name, tip, number):
        """The merged PR whose head contains `tip`: PR `number`, else one from branch `name`."""
        fields = "number,state,headRefName,headRefOid,isCrossRepository,author"
        if not self.slug:
            return None
        if number:
            found = [json.loads(self.gh("pr", "view", str(number), "-R", self.slug, "--json", fields))]
        elif name:
            found = json.loads(self.gh("pr", "list", "-R", self.slug, "--head", name, "--state", "merged",
                                       "--json", fields))
        else:
            return None
        for pr in found:
            if pr["state"] != "MERGED" or (name and pr["headRefName"] != name):
                continue
            if pr["headRefOid"] != tip:
                run("git", "-C", self.repo, "fetch", "-q", "--refmap=", "--no-tags", "--no-write-fetch-head", "origin",
                    f"refs/pull/{pr['number']}/head")
                if not contains(self.repo, tip, pr["headRefOid"]):
                    continue
            return pr
        return None

    def proof(self, name, tip, number):
        """(how it is merged, its merged PR or None); Keep when it is not provably merged."""
        inside = contains(self.repo, tip, self.tip)
        pr = self.merged_pr(name, tip, number) if number or not inside else None
        if not inside and not pr:
            raise Keep(f"not provably merged: {tip[:9]} is not in origin/{self.default}, and no merged PR contains it")
        return (f"in PR #{pr['number']}, merged" if pr else f"contained in origin/{self.default}"), pr


# --- the three things it can remove --------------------------------------------------------------

def worktrees(repo):
    out = []
    for block in git(repo, "worktree", "list", "--porcelain").split("\n\n"):
        w = dict((line.split(" ", 1) + [""])[:2] for line in block.splitlines())
        out.append(w)
    return out


def working_in(path):
    """"name (pid N)" of a process whose working directory is in `path`, else None."""
    if os.path.isdir("/proc/self"):
        seen = [(p.split("/")[2], "process", p) for p in glob.glob("/proc/[0-9]*/cwd")]
        dirs = []
        for pid, name, link in seen:
            try:
                dirs.append((pid, name, os.readlink(link)))
            except OSError:
                pass
    else:
        dirs, pid, name = [], "", ""
        r = run("lsof", "-w", "-d", "cwd", "-Fpcn")
        for line in r.stdout.splitlines():
            if line[0] == "p":
                pid = line[1:]
            elif line[0] == "c":
                name = line[1:]
            elif line[0] == "n":
                dirs.append((pid, name, line[1:]))
        if not dirs or r.returncode:
            raise Keep("cannot tell whether a process works in it (lsof failed)")
    return next((f"{n} (pid {p})" for p, n, d in dirs if d == path or d.startswith(path + "/")), None)


def other_session(path):
    """Another session, active in the last day, that ran something on `path`, else None."""
    root, own = session_files()
    for f in glob.glob(f"{root}/**/*.jsonl", recursive=True):
        try:
            if f in own or time.time() - os.path.getmtime(f) > 86400:
                continue
            with open(f, "rb") as fh:
                if any(path.encode() in line and b'"tool_use"' in line for line in fh):
                    return os.path.basename(f)[:-6]
        except OSError:
            continue
    return None


def idle(gitdir):
    if any(os.path.exists(f"{gitdir}/{x}") for x in ("rebase-merge", "rebase-apply", "MERGE_HEAD",
                                                     "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG")):
        raise Keep("a rebase, merge, cherry-pick or bisect is under way in it")


def clean(path, main, doomed=None):
    """Keep when the checkout at `path` holds a file that git or the checkout at `main` does not.

    `doomed`: the folder that --force will delete; then a warning of git or a copy in there counts too."""
    r = run("git", "-C", path, "status", "--porcelain", "-z", "--untracked-files=normal", "--ignored=traditional",
            "--ignore-submodules=none")
    if r.returncode or (doomed and r.stderr.strip()):
        raise Keep(f"git status: {(r.stderr.strip() or 'failed').splitlines()[-1]}")
    lost = []
    for entry in filter(None, r.stdout.split("\0")):
        if not entry.startswith("!! "):
            raise Keep("it has uncommitted or untracked files")
        rel = entry[3:].rstrip("/")
        a, b = f"{path}/{rel}", f"{main}/{rel}"
        if os.path.basename(rel) in REBUILT or rel.endswith(".pyc"):
            continue
        if not (os.path.isfile(a) and os.path.isfile(b) and filecmp.cmp(a, b, shallow=False)) or (
                doomed and os.path.realpath(b).startswith(doomed + "/")):
            lost.append(rel)
    if lost:
        raise Keep(f"ignored files exist only here: {', '.join(lost[:5])}{' …' if len(lost) > 5 else ''}")
    hidden = [f[2:] for f in git(path, "ls-files", "-v", "-z").split("\0") if f[:1].islower() or f[:1] == "S"]
    if any(os.path.lexists(f"{path}/{f}") for f in hidden):
        raise Keep("files marked assume-unchanged or skip-worktree may hide edits")


# --- submodules: git removes their worktree only with --force, so nothing is left to git here ----

def submodules(path, gitdir):
    """({checked out submodule: its repository}, [every submodule repository]) of a worktree, nested too.

    A repository can outlive its checkout (deinit, a branch without the submodule)."""
    def unreadable(e):
        raise Keep(f"cannot read {e.filename}")

    repos, checkouts, todo = [], {}, [""]
    kept = f"{gitdir}/modules"
    for at, dirs, files in os.walk(kept, onerror=unreadable) if os.path.lexists(kept) else ():
        if {"HEAD", "objects"} & {*dirs, *files}:
            repos.append(at)
            dirs[:] = [d for d in dirs if d == "modules"]
    while todo:
        tree = todo.pop()
        for entry in git(f"{path}/{tree}", "ls-files", "-s", "-z").split("\0"):
            if not entry.startswith("160000 "):
                continue
            rel = tree + entry.split("\t", 1)[1]
            sub = f"{path}/{rel}"
            if os.path.lexists(f"{sub}/.git"):
                repo = os.path.realpath(git(sub, "rev-parse", "--absolute-git-dir"))
                if repo not in repos:
                    raise Keep(f"submodule {rel} keeps its repository in an unusual place")
                checkouts[rel] = repo
                todo.append(f"{rel}/")
            elif os.path.lexists(sub) and (not os.path.isdir(sub) or os.listdir(sub)):
                raise Keep(f"submodule {rel} is not checked out, but its folder has files")
    return checkouts, repos


def unpublished(repo, tips, *commits):
    """A commit reachable from `commits` and from none of `tips`, or ""."""
    return git(repo, "rev-list", "-n1", *commits, "--not", *tips)


def published(repo):
    """The commits that the origin of submodule repository `repo` has now, by their tips."""
    url = git(repo, "remote", "get-url", "origin")
    if not re.match(r"(https?|ssh|git)://|(?!file:)[^/:]+:(?!//)", url):
        raise Keep("its origin is a folder on this computer")
    refs = dict(reversed(line.split("\t")) for line in
                git(repo, "ls-remote", "--heads", "--tags", "--refs", "origin", why="its origin cannot be reached").splitlines())
    if not refs:
        raise Keep("its origin is empty")
    git(repo, "fetch", "-q", "--refmap=", "--no-tags", "--no-write-fetch-head", "--recurse-submodules=no", "origin", *refs)
    tips = list(refs.values())
    for line in git(repo, "for-each-ref", "--format=%(objectname) %(refname:lstrip=2)", "refs/heads").splitlines():
        tip, name = line.split(" ", 1)
        if unpublished(repo, tips, tip):
            found = Origin(repo).merged_pr(name, tip, None)
            if found:
                tips.append(found["headRefOid"])
    return tips


def nothing_only_here(repo, tips):
    idle(repo)
    if git(repo, "for-each-ref", "refs/stash"):
        raise Keep("it has a stash")
    if git(repo, "ls-files", "-s"):  # empty after a switch to a branch without the submodule
        git(repo, "diff-index", "--cached", "--quiet", "HEAD", "--", why="it has staged changes")
    if len(worktrees(repo)) > 1:
        raise Keep("it has worktrees of its own")
    been = git(repo, "rev-list", "-g", "HEAD").split() if os.path.exists(f"{repo}/logs/HEAD") else []
    commit = unpublished(repo, tips, "HEAD", "--exclude=refs/remotes/*", "--all", *been)
    if commit:
        raise Keep(f"commit {commit[:9]} is not on its origin")


def inside(rel, check, *args):
    try:
        return check(*args)
    except Keep as e:
        raise Keep(f"submodule {rel}: {e}")


def worktree(path, pr, do):
    if not os.path.isabs(path):
        raise Keep("give the literal absolute path")
    if not os.path.isdir(path):
        raise Keep("no such folder")
    path = os.path.realpath(path)
    trees = worktrees(path)
    me = next((w for w in trees[1:] if os.path.realpath(w["worktree"]) == path), None)
    if not me:
        raise Keep("not a linked worktree")
    if "locked" in me:
        raise Keep("locked")
    main = trees[0]["worktree"]
    gitdir = git(path, "rev-parse", "--absolute-git-dir")
    idle(gitdir)

    own = made_here(os.path.getmtime(f"{gitdir}/commondir"), os.path.basename(path), r"\bworktree\s+add\b")
    if not own and not (pr and handled(pr)):
        raise Keep("not made by this session")

    clean(path, main)
    checkouts, repos = submodules(path, os.path.realpath(gitdir))
    if repos and not own:
        raise Keep("not made by this session, and it has submodules")

    branch = me.get("branch", "").removeprefix("refs/heads/")
    how, found = Origin(path).proof(branch, me["HEAD"], pr)
    if not own and not found:
        raise Keep(f"not made by this session, and not the head of PR #{pr}")
    names = {repo: rel for rel, repo in checkouts.items()}
    tips = {repo: inside(names.get(repo, os.path.basename(repo)), published, repo) for repo in repos}
    other = other_session(path)
    if other:
        raise Keep(f"session {other} worked in it in the last day")
    busy = working_in(path)
    if busy:
        raise Keep(f"{busy} is working in it")
    if repos:  # --force skips git's own checks, so all of them again, last, after the slow ones above
        if submodules(path, os.path.realpath(gitdir)) != (checkouts, repos) or git(path, "rev-parse", "HEAD") != me["HEAD"]:
            raise Keep("it changed during the check")
        stashes = git(main, "stash", "list", "--format=%gs").splitlines()
        if any(re.match(rf"(WIP on|On) {re.escape(branch or '(no branch)')}: ", s) for s in stashes):
            raise Keep("it has a stash")
        idle(gitdir)
        for repo in repos:
            inside(names.get(repo, os.path.basename(repo)), nothing_only_here, repo, tips[repo])
        for rel in checkouts:
            inside(rel, clean, f"{path}/{rel}", f"{main}/{rel}", path)
        clean(path, main, path)
    if do:
        git(main, "worktree", "remove", *(["--force"] if repos else []), path)
    return f"worktree {path} ({branch or 'detached'} at {me['HEAD'][:9]}, {how})"


def branch_made_here(repo, name, new=False):
    """This session created local branch `name`; with `new`, not as a copy of an existing remote one."""
    common = git(repo, "rev-parse", "--path-format=absolute", "--git-common-dir")
    try:
        first = open(f"{common}/logs/refs/heads/{name}", encoding="utf-8", errors="replace").readline()
        created = int(re.search(r"> (\d+) [+-]\d{4}\t", first).group(1))
    except (OSError, AttributeError):
        return False
    if new and re.search(rf"(/{re.escape(name)}|FETCH_HEAD|storing head)$", first.rstrip()):
        return False
    return made_here(created, name, r"\b(checkout|switch|branch|worktree\s+add)\b")


def tip_of(repo, name):
    r = run("git", "-C", repo, "rev-parse", "-q", "--verify", f"refs/heads/{name}^{{commit}}")
    return r.stdout.strip() if r.returncode == 0 else None


def refuse_shared(name, default):
    if name == default or SHARED.match(name):
        raise Keep("a shared branch")


def branch(repo, name, pr, do):
    tip = tip_of(repo, name)
    if not tip:
        return None
    refuse_shared(name, None)
    used = next((w["worktree"] for w in worktrees(repo) if w.get("branch") == f"refs/heads/{name}"), None)
    if used:
        raise Keep(f"checked out in {used}")
    own = branch_made_here(repo, name)
    if not own and not (pr and handled(pr)):
        raise Keep("not made by this session")
    origin = Origin(repo)
    refuse_shared(name, origin.default)
    how, found = origin.proof(name, tip, pr)
    if not own and not found:
        raise Keep(f"not made by this session, and not the head of PR #{pr}")
    if do:  # -D, because -d does not know squash merges; the proof above is the stricter check
        git(repo, "branch", "-D", "--", name)
    return f"local branch {name} in {repo} (was {tip}, {how})"


def remote_branch(repo, name, pr, do):
    refuse_shared(name, None)
    origin = Origin(repo)
    refuse_shared(name, origin.default)
    line = git(repo, "ls-remote", "origin", f"refs/heads/{name}")
    if not line:
        return None
    tip = line.split()[0]
    git(repo, "fetch", "-q", "--refmap=", "--no-tags", "--no-write-fetch-head", "origin", f"refs/heads/{name}")
    local = tip_of(repo, name)
    if local and not contains(repo, local, tip):
        raise Keep("the local branch has commits the remote one does not")
    own = local and branch_made_here(repo, name, new=True)
    how, found = origin.proof(name, tip, pr)
    if origin.slug:
        found = found or origin.merged_pr(name, tip, pr)
        if not found:
            raise Keep("no merged PR has it as its head")
        if found["isCrossRepository"]:
            raise Keep("its PR came from a fork")
        if found["author"]["login"] != origin.api("user", ".login"):
            raise Keep(f"PR #{found['number']} is {found['author']['login']}'s, not the signed-in user's")
        own = own or handled(found["number"])
        if origin.prs("--state", "open", "--head", name) or origin.prs("--state", "open", "--base", name):
            raise Keep("an open PR still uses it")
        repo_path = "/".join(origin.slug.split("/")[-2:])
        if origin.api(f"repos/{repo_path}/branches/{name.replace('/', '%2F')}", ".protected") != "false":
            raise Keep("a protected branch")
    if not own:
        raise Keep("not made by this session")
    if do:
        git(repo, "push", "-q", f"--force-with-lease=refs/heads/{name}:{tip}", "origin", f":refs/heads/{name}")
    return f"remote branch origin/{name} of {repo} (was {tip}, {how})"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("kind", choices=["worktree", "branch", "remote-branch"])
    ap.add_argument("path")
    ap.add_argument("name", nargs="?")
    ap.add_argument("--pr", type=int)
    ap.add_argument("--do", action="store_true")
    a = ap.parse_args()
    if (a.kind == "worktree") == bool(a.name):
        ap.error("worktree takes a path only; branch and remote-branch take a repo path and a name")
    what = a.name or a.path
    try:
        if a.kind == "worktree":
            done = worktree(a.path, a.pr, a.do)
        else:
            if not os.path.isabs(a.path):
                raise Keep("give the literal absolute repo path")
            done = (branch if a.kind == "branch" else remote_branch)(a.path, a.name, a.pr, a.do)
    except Exception as e:  # unknown state of any kind means keep
        print(f"KEEP {a.kind} {what}: {e if isinstance(e, Keep) else f'check failed ({type(e).__name__}: {e})'}")
        return 1
    print(f"GONE {a.kind} {what}: already deleted" if done is None else
          f"{'REMOVED' if a.do else 'REMOVABLE'} {done}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
