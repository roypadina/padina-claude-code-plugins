#!/usr/bin/env python3
"""padina-qa round report: one HTML page per QA round plus an index across rounds.

Usage: qa-report.py <run dir>/round.json --history <dir> [--keep-evidence N]

Reads the lead's round record (references/report-format.md), the test plan and the kept runner output
(`QA_KEEP_RESULTS` files with their .notes and .evidence/, or qa.sh summary logs), validates everything in memory,
then freezes the round into <history>/round-NN.json (+ round-NN/evidence/), re-renders every round-NN.html and
index.html, and drops the evidence files of rounds older than the newest N (default 5).
Exit 1: invalid record, a judgement above what the results allow, or private-looking text left after scrubbing.
Python 3 stdlib only; the pages use no external assets (evidence files are linked relative to the page).
"""
import glob, html, json, os, re, shutil, subprocess, sys, urllib.parse
from collections import Counter, OrderedDict

ID = r"[A-Z]+-[0-9]+[a-z]?"
HEADER = re.compile(rf"^#### ({ID}) \|\s*(P[0-9])\s*\|\s*([^|]*?)\s*\|\s*([A-Z-]+)\s*\|\s*(.*)$")
TOPIC = re.compile(r"^###\s+(?:[0-9.]+\s+)?([A-Z]{1,3})\s*(?:—|–|-|:)\s+(.*)$")
LEVELS = ["too-buggy", "not-ready", "beta", "real-users", "stable"]
LEVEL_LABEL = {"too-buggy": "Too buggy", "not-ready": "Not ready", "beta": "Ready for beta",
               "real-users": "Ready for real users", "stable": "Stable", "not-recorded": "Not recorded"}
RECS = {"keep-testing": ("Keep testing", None), "back-to-dev": ("Back to dev", None),
        "beta": ("Ready for beta users", "beta"), "ga": ("Ready for GA", "real-users"),
        "not-recorded": ("Not recorded", None)}
# status -> (icon, word, css class, sort rank: problems first)
STATUS = {"FAIL": ("❌", "Failed", "bad", 0), "BROKEN": ("🛠️", "Test broken", "bad", 0),
          "XPASS": ("❗", "Fixed, still marked as a known bug", "bad", 1), "NORESULT": ("❔", "No result", "bad", 1),
          "FLAKY": ("🔀", "Flaky", "bad", 1), "XFAIL": ("🐞", "Known bug", "warn", 2),
          "DECISION": ("⚖️", "Waits on a decision", "warn", 3), "WAITING": ("👀", "Waits for inspection", "warn", 3),
          "SKIP": ("⏭️", "Skipped", "muted", 4), "NOTRUN": ("🧪", "Not run by the suite", "muted", 5),
          "DEFERRED": ("🗓️", "Planned, not built", "muted", 5), "PASS": ("✅", "Passed", "ok", 6),
          "NOTINPLAN": ("➕", "Added later", "muted", 7)}
RED = {"FAIL", "BROKEN", "XPASS", "NORESULT", "FLAKY"}
WORST = {"FAIL": 5, "XPASS": 4, "XFAIL": 3, "PASS": 2, "SKIP": 1}   # several tests on one ID: the worst wins
EXTERNAL = {"live": "Automated (live tier, outside qa.sh)", "screen": "On-screen (only with the owner's OK)", "agent": "Agent-inspected", "manual": "Manual"}
STEP_KIND = [(re.compile(r"^(HARNESS)", re.I), "setup check"), (re.compile(r"^(Given|Setup|Arrange|Precondition)", re.I), "setup"),
             (re.compile(r"^(When|Action|Act|Steps?|Do)\b", re.I), "action"),
             (re.compile(r"^(Then|Expect|Expected|Assert|Result|Verify)", re.I), "check")]
PRIVACY = [(re.compile(r"\b(gh[pousr]_|github_pat_|xox[abpr]-|sk-(ant-)?|tk_)[A-Za-z0-9_-]{8,}"), "[redacted]"),
           (re.compile(r"(?i)bearer\s+[A-Za-z0-9._~+/=-]{8,}"), "Bearer [redacted]"),
           (re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"), "[email]"),
           (re.compile(r"(?<![\w.~-])(?:/System/Volumes/Data|/Volumes/[^/\s\"'<>]+)?/(Users|home)/[^/\s\"'<>]+"), "~")]   # anchored: repo dirs like Models/Users/ or pages/home/ stay
FILE_CAP, ROUND_CAP = 256 * 1024, 50 * 1024 * 1024


def git(repo, *args):
    try:
        p = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, timeout=30,
                           env={**os.environ, "GIT_TERMINAL_PROMPT": "0"})
        return p.stdout.strip() if p.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        return None


_PUSHED, _FETCHED = {}, set()


def pushed(src):
    """Is the round's commit on a remote branch? Checked live when the local repo still exists (one fetch per repo
    per run), else the answer frozen with the round. Unknown = not pushed: never link a commit GitHub may not have."""
    repo, full = os.path.expanduser(src.get("localRepo", "")), src.get("commitFull", "")
    if repo and full and os.path.isdir(repo):
        if (repo, full) not in _PUSHED:
            if repo not in _FETCHED:
                git(repo, "fetch", "-q", "--all")
                _FETCHED.add(repo)
            _PUSHED[(repo, full)] = bool(git(repo, "branch", "-r", "--contains", full))
        return _PUSHED[(repo, full)]
    return bool(src.get("pushed"))


def die(msg):
    print(f"qa-report: {msg}", file=sys.stderr)
    sys.exit(1)


def scrub(v):
    if isinstance(v, str):
        for rx, rep in PRIVACY:
            v = rx.sub(rep, v)
        return v
    if isinstance(v, list):
        return [scrub(x) for x in v]
    if isinstance(v, dict):
        return {k: scrub(x) for k, x in v.items()}
    return v


def plain(t):
    """Plan text without code marks, for the first view."""
    return re.sub(r"\s+", " ", re.sub(r"`([^`]*)`", r"\1", t or "")).strip()


def letters(sid):
    return sid.split("-")[0]


# ---------------------------------------------------------------- reading the artifacts

def parse_plan(text):
    """Scenarios (header + bullets), topics (### <LETTERS> — name), product-decision table."""
    sc, topics, cur, last, pd, pd_cols = OrderedDict(), OrderedDict(), None, None, [], None
    for line in text.splitlines():
        m = HEADER.match(line)
        if m:
            sid, prio, layer, label, title = m.groups()
            cur = sc[sid] = {"id": sid, "priority": prio, "layer": layer, "label": label, "title": title.strip(),
                             "steps": [], "details": []}
            last = None
            topics.setdefault(letters(sid), {"name": "", "about": ""})
            continue
        if line.startswith("#"):
            cur = last = None
            t = TOPIC.match(line)
            if t:
                topics.setdefault(t.group(1), {"name": "", "about": ""})["name"] = plain(t.group(2))
            continue
        if line.startswith("|"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if cells and cells[0] == "PD":
                pd_cols = [c.lower() for c in cells]
            elif pd_cols and re.match(r"^PD-\d+$", cells[0]) and len(cells) == len(pd_cols):
                row = dict(zip(pd_cols, cells))
                default = next((v for k, v in row.items() if "default" in k), "")
                pd.append({"id": cells[0], "question": row.get("question", ""), "default": default,
                           "scenarios": re.findall(ID, next((v for k, v in row.items() if "scenario" in k), ""))})
            continue
        if cur is None or not line.strip():
            continue
        b = re.match(r"^- ([^:]{1,40}):\s*(.*)$", line.replace("**", ""))
        if b:
            key, txt = b.group(1).strip(), b.group(2).strip()
            kind = next((k for rx, k in STEP_KIND if rx.match(key)), None)
            if key.lower().startswith("and") and cur["steps"]:
                kind = cur["steps"][-1]["kind"]
            last = {"key": key, "text": txt, "kind": kind} if kind else {"key": key, "text": txt}
            cur["steps" if kind else "details"].append(last)
        elif last is not None:   # continuation of the last bullet
            last["text"] += " " + line.strip()
    return sc, topics, pd


def external(s):
    return s["layer"] in EXTERNAL


def read_run(path, plan):
    """One run: per-ID results (worst of its tests), tests, notes, counts, evidence dir, run details."""
    run = {"file": path, "results": {}, "tests": {}, "notes": {}, "summaryOnly": False, "counts": None,
           "evidenceSrc": None, "details": None, "complete": True}
    if path.endswith(".log"):   # qa.sh summary only: per-ID only where it is safe
        run["summaryOnly"], counts, lists, complete = True, {}, {}, True
        for line in open(path, encoding="utf-8", errors="replace"):
            m = re.match(r"^\s+(PASS|XFAIL|XPASS|FAIL|SKIP)\s+(\d+)(.*)$", line)
            if m:
                k, n, rest = m.group(1), int(m.group(2)), m.group(3)
                counts[k] = n
                if k != "PASS":
                    ids = re.findall(ID, rest.split("(")[0])
                    if "..." in rest or len(ids) != n:
                        complete = False
                    else:
                        lists[k] = ids
            e = re.match(r"^QA \S+: .*exit (\d+)\)", line)
            if e:
                counts["exit"] = int(e.group(1))
        run["counts"] = counts
        for k, ids in lists.items():
            for i in ids:
                run["results"][i] = k
        built = [i for i, s in plan.items() if s["label"] != "DEFERRED" and not external(s) and i not in run["results"]]
        if complete and len(built) == counts.get("PASS", -1):
            run["results"].update({i: "PASS" for i in built})
        else:
            run["complete"] = False
        return run
    for line in open(path, encoding="utf-8", errors="replace"):
        p = line.split(None, 2)
        if len(p) >= 2 and not p[0].startswith("ZZ-"):
            sid, res = p[0], p[1]
            run["tests"].setdefault(sid, []).append([p[2].strip() if len(p) > 2 else sid, res])
            if WORST.get(res, 0) > WORST.get(run["results"].get(sid), 0):
                run["results"][sid] = res
    if os.path.exists(path + ".notes"):
        for line in open(path + ".notes", encoding="utf-8", errors="replace"):
            p = line.rstrip("\n").split("\t", 2)
            if len(p) == 3:
                run["notes"].setdefault(p[0], []).append({"at": p[1], "msg": p[2]})
    ev = path + ".evidence"
    if os.path.isdir(ev):
        run["evidenceSrc"] = ev
        if os.path.exists(os.path.join(ev, "run.json")):
            try:
                run["details"] = json.load(open(os.path.join(ev, "run.json"), encoding="utf-8"))
            except ValueError:
                run["details"] = {"error": "run.json unreadable"}
    return run


def runs_of(base, patterns, plan):
    out = []
    for pat in patterns:
        files = sorted(glob.glob(os.path.join(base, pat)))
        if not files:
            die(f"no run file matches {pat}")
        out += [read_run(f, plan) for f in files]
    return out


def attachments(base, items):
    """The lead's own evidence (round.json): images embedded, text bounded to 4 KB."""
    import base64, mimetypes
    out = []
    for e in items:
        f = os.path.join(base, e["file"])
        if not os.path.exists(f):
            die(f"evidence file missing: {e['file']}")
        mime = mimetypes.guess_type(f)[0] or "text/plain"
        item = {"caption": e.get("caption", os.path.basename(f)), "step": e.get("step", ""), "name": os.path.basename(f)}
        if mime.startswith("image/"):
            item["image"] = f"data:{mime};base64," + base64.b64encode(open(f, "rb").read()).decode()
        else:
            t = open(f, encoding="utf-8", errors="replace").read()
            item["text"] = t if len(t) <= 4096 else t[:4096] + "\n… (cut at 4 KB)"
        out.append(item)
    return out


def load(round_path):
    """Read and validate the round in memory; nothing is written here."""
    base = os.path.dirname(os.path.abspath(round_path))
    r = json.load(open(round_path, encoding="utf-8"))
    for k in ("app", "round", "date", "plan", "before", "after", "recommendation"):
        if k not in r:
            die(f"round.json: missing '{k}'")
    allowed = LEVELS + (["not-recorded"] if r.get("import") else [])
    for side in ("before", "after"):
        if r[side].get("judgement") not in allowed:
            die(f"round.json: {side}.judgement must be one of {allowed} ('not-recorded' only with \"import\": true)")
    if r["recommendation"] not in RECS or (r["recommendation"] == "not-recorded" and not r.get("import")):
        die(f"round.json: recommendation must be one of {[k for k in RECS if k != 'not-recorded']}")
    plan, topics, pd = parse_plan(open(os.path.join(base, r["plan"]), encoding="utf-8").read())
    if not plan:
        die("no scenario headers in the plan")
    for k, v in r.get("topics", {}).items():
        topics.setdefault(k, {"name": "", "about": ""}).update({x: y for x, y in v.items() if y})
    r["scenarios"], r["topics"] = plan, topics
    if not r.get("decisions") and pd:
        r["decisions"], r["decisionsFromPlan"] = pd, True
    for side in ("before", "after"):
        r[side]["runs"] = runs_of(base, r[side]["runs"], plan)
    r["attachments"] = {k: attachments(base, v) for k, v in r.get("evidence", {}).items()}
    r.pop("evidence", None)
    locs = {}
    for run in r["before"]["runs"] + r["after"]["runs"]:
        tsv = os.path.join(run["evidenceSrc"] or "", "tests.tsv")
        if run["evidenceSrc"] and os.path.exists(tsv):
            for line in open(tsv, encoding="utf-8", errors="replace"):
                p = line.rstrip("\n").split("\t")
                if len(p) == 3 and [p[1], p[2]] not in locs.setdefault(p[0], []):
                    locs[p[0]].append([p[1], p[2]])
    r["locations"] = locs
    src = r.setdefault("source", {})
    if not src.get("commit"):
        src["commit"] = next((x["details"].get("commit") for x in r["after"]["runs"] if x["details"]), "") or ""
    # The repo the tests live in (source.repo, else the plan's git worktree): full sha + whether it is pushed.
    top = git(os.path.join(base, src["repo"]) if src.get("repo") else os.path.dirname(os.path.join(base, r["plan"])),
              "rev-parse", "--show-toplevel")
    full = top and src.get("commit") and git(top, "rev-parse", "--verify", "--quiet", src["commit"] + "^{commit}")
    if full:
        src["commitFull"], src["localRepo"] = full, top
        src["pushed"] = pushed(src)
    return r


def plan_evidence(r, hist):
    """Which evidence files to copy: the first run of each side, plus every run where the ID was not a pass."""
    n, jobs = int(r["round"]), []
    for side in ("before", "after"):
        for k, run in enumerate(r[side]["runs"]):
            src = run.pop("evidenceSrc", None)
            if not src:
                continue
            stem = os.path.basename(run["file"]).replace(".results", "")
            rel = f"round-{n:02d}/evidence/{side}-{stem}"
            # Only scenario-ID dirs, only plain files: a helper may write other dirs (e.g. floor/<ID>/) there.
            keep = {i for i in os.listdir(src) if re.fullmatch(ID, i) and os.path.isdir(os.path.join(src, i))}
            if k:
                keep = {i for i in keep if run["results"].get(i) != "PASS"}
            files = {i: sorted(f for f in os.listdir(os.path.join(src, i)) if os.path.isfile(os.path.join(src, i, f)))
                     for i in sorted(keep)}
            run["evidence"] = {"dir": rel, "ids": files, "trimmed": os.path.exists(os.path.join(src, "TRIMMED.txt"))}
            jobs.append((src, os.path.join(hist, rel), files))
    return jobs


def copy_evidence(jobs):
    total, cut = 0, False
    for src, dst, files in jobs:
        os.makedirs(dst, exist_ok=True)
        for f in ("run.json", "tests.tsv", "TRIMMED.txt"):
            if os.path.exists(os.path.join(src, f)):
                open(os.path.join(dst, f), "w", encoding="utf-8").write(scrub(open(os.path.join(src, f), encoding="utf-8", errors="replace").read()))
        for sid, names in files.items():
            os.makedirs(os.path.join(dst, sid), exist_ok=True)
            for name in names:
                s, d = os.path.join(src, sid, name), os.path.join(dst, sid, name)
                size = os.path.getsize(s)
                if total + min(size, FILE_CAP) > ROUND_CAP:
                    cut = True
                    continue
                if name.lower().endswith((".png", ".jpg", ".jpeg")):
                    if size <= 2 * 1024 * 1024:
                        shutil.copyfile(s, d)
                        total += size
                else:
                    t = open(s, encoding="utf-8", errors="replace").read(FILE_CAP)
                    t = scrub(t) + ("\n… (cut at 256 KB)" if size > FILE_CAP else "")
                    open(d, "w", encoding="utf-8").write(t)
                    total += len(t)
    return cut


# ---------------------------------------------------------------- deriving outcomes

def outcome(sid, scen, runs, inspections, missing):
    got = [x["results"].get(sid) for x in runs]
    notes, tests = [], {}
    for k, x in enumerate(runs):
        notes += x["notes"].get(sid, [])
        for name, res in x["tests"].get(sid, []):
            tests.setdefault(name, [None] * len(runs))[k] = res
    seen = [g for g in got if g]
    if any(g != "SKIP" for g in seen):   # slow-tier tests skip in fast runs and run in full: not flaky
        seen = [g for g in seen if g != "SKIP"]
    insp = inspections.get(sid) if external(scen) else None
    if insp:
        st = "PASS" if str(insp.get("result", "")).lower() == "pass" else "FAIL"
    elif not seen:
        st = ("DEFERRED" if scen["label"] == "DEFERRED" else
              "WAITING" if scen["layer"] in ("agent", "manual") else "NOTRUN" if external(scen) else missing)
    elif len(set(seen)) > 1:
        st = "FLAKY"
    else:
        st = seen[0]
        if st == "FAIL" and any("HARNESS:" in n["msg"] for n in notes):
            st = "BROKEN"
        if st == "XFAIL" and scen["label"] == "DECISION":
            st = "DECISION"
        if st == "PASS" and scen["layer"] == "agent":
            st = "WAITING"   # the test collected the evidence; an agent still has to judge it
    uniq, keys = [], set()
    for n in notes:
        if (n["at"], n["msg"]) not in keys:
            keys.add((n["at"], n["msg"]))
            uniq.append(n)
    return {"status": st, "per_run": got, "notes": uniq, "tests": tests, "inspection": insp}


def side(r, name):
    missing = "NOTINPLAN" if name == "before" else "NORESULT"
    insp = r.get("inspections", {}) if name == "after" else {}
    return {sid: outcome(sid, s, r[name]["runs"], insp, missing) for sid, s in r["scenarios"].items()}


def bug_state(bug, after):
    if bug.get("status") != "fixed":
        return bug.get("status", "open")
    ok = all(after.get(s, {}).get("status") == "PASS" for s in bug.get("scenarios", []))
    return "fixed, verified" if ok else "fixed, NOT verified"


def assess(r, res, bugs, runs):
    sc = r["scenarios"]
    red = [i for i, o in res.items() if o["status"] in RED]
    for x in runs:   # a summary-only run whose failing IDs were not recorded still counts
        c = x["counts"] or {}
        known = sum(1 for v in x["results"].values() if v in ("FAIL", "XPASS"))
        if x["summaryOnly"] and c.get("FAIL", 0) + c.get("XPASS", 0) > known:
            red.append(f"{os.path.basename(x['file'])}: {c.get('FAIL', 0) + c.get('XPASS', 0)} failing (IDs not recorded)")
    flaky = [i for i, o in res.items() if o["status"] == "FLAKY"]
    openb = {p: [i for i, o in res.items() if o["status"] == "XFAIL" and sc[i]["priority"] == p] for p in ("P0", "P1", "P2")}
    decisions = [i for i, o in res.items() if o["status"] == "DECISION"]
    unverified = [b["id"] for b in bugs if b["state"] == "fixed, NOT verified"]
    unreviewed = [b["id"] for b in bugs if b.get("status") == "fixed" and not b.get("review")]
    gaps = [i for i, o in res.items() if o["status"] in ("DEFERRED", "NOTRUN", "WAITING")]
    clean = [x for x in runs if not (x["counts"] or {}).get("FAIL") and not (x["counts"] or {}).get("XPASS")
             and not any(v in ("FAIL", "XPASS") for v in x["results"].values())]
    crit = [("No failing, broken or result-less test", red),
            ("No flaky test across the runs", flaky),
            ("No open P0 bug", openb["P0"]), ("No open P1 bug", openb["P1"]),
            ("Every fix re-tested and passing", unverified), ("Every fix reviewed", unreviewed),
            ("No open product decision", decisions), ("No open P2 bug", openb["P2"]),
            ("Every check run (nothing deferred, live, manual or waiting for inspection)", gaps + (["not-covered list"] if r.get("notCovered") else [])),
            ("Stabilised: 3 or more runs", [] if len(clean) >= 3 else [f"{len(clean)} clean run(s)"])]
    if red or openb["P0"]:
        cap = "not-ready"
    elif openb["P1"] or unverified or unreviewed or any(sc[i]["priority"] == "P0" for i in decisions):
        cap = "beta"
    elif openb["P2"] or decisions or gaps or r.get("notCovered") or len(clean) < 3:
        cap = "real-users"
    else:
        cap = "stable"
    return crit, cap


# ---------------------------------------------------------------- HTML

E = html.escape
CSS = """
:root{color-scheme:light dark;--fg:#1f2328;--mut:#59636e;--line:#d1d9e0;--bg:#fff;--bg2:#f6f8fa;
--ok:#1a7f37;--okb:#dafbe1;--bad:#cf222e;--badb:#ffebe9;--warn:#9a6700;--warnb:#fff8c5;--mutb:#eff2f5;--link:#0969da}
@media (prefers-color-scheme:dark){:root{--fg:#e6edf3;--mut:#9198a1;--line:#3d444d;--bg:#0d1117;--bg2:#151b23;
--ok:#3fb950;--okb:#12261e;--bad:#ff7b72;--badb:#2d1214;--warn:#d29922;--warnb:#2b2111;--mutb:#1c2128;--link:#4493f8}}
*{box-sizing:border-box}body{font:16px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",system-ui,sans-serif;color:var(--fg);background:var(--bg);max-width:960px;margin:32px auto;padding:0 20px}
a{color:var(--link)}h1{font-size:1.7em;margin:0 0 6px;line-height:1.25}h2{font-size:1.3em;margin:40px 0 12px;padding-bottom:6px;border-bottom:1px solid var(--line)}
h3{font-size:1.1em;margin:28px 0 8px}.sub{color:var(--mut);margin:0 0 20px}.note{color:var(--mut);font-size:.92em}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px;margin:12px 0}
.card{border:1px solid var(--line);border-radius:10px;padding:12px 14px;background:var(--bg2)}
.card .k{color:var(--mut);font-size:.85em}.card .v{font-size:1.35em;font-weight:650;margin:2px 0}.card p{margin:4px 0 0;font-size:.92em}
.big .v{font-size:1.15em}
.b{display:inline-block;padding:1px 9px;border-radius:999px;font-size:.85em;font-weight:600;white-space:nowrap}
.b.ok{color:var(--ok);background:var(--okb)}.b.bad{color:var(--bad);background:var(--badb)}.b.warn{color:var(--warn);background:var(--warnb)}.b.muted{color:var(--mut);background:var(--mutb)}
.ok{color:var(--ok)}.bad{color:var(--bad)}.warn{color:var(--warn)}.muted{color:var(--mut)}
table{border-collapse:collapse;width:100%;margin:8px 0}th,td{border-bottom:1px solid var(--line);padding:7px 8px;text-align:left;vertical-align:top}
th{font-size:.85em;color:var(--mut);font-weight:600}
details.t{border:1px solid var(--line);border-radius:10px;margin:8px 0;background:var(--bg)}
details.t>summary{cursor:pointer;padding:10px 14px;display:flex;gap:10px;align-items:baseline;flex-wrap:wrap;list-style-position:outside}
details.t>summary .nm{flex:1 1 300px;font-weight:600}details.t>summary .meta{color:var(--mut);font-size:.88em;white-space:nowrap}
details.t[open]>summary{border-bottom:1px solid var(--line)}details.t .body{padding:4px 16px 14px}
.lead{margin:10px 0}.box{border-left:3px solid var(--line);padding:6px 12px;margin:12px 0;background:var(--bg2);border-radius:0 6px 6px 0}
.box.bug{border-color:var(--warn)}.box.fixed{border-color:var(--ok)}.box.insp{border-color:var(--link)}
table.steps td:last-child{white-space:nowrap}details.ev{margin-top:4px}details.ev summary,details.tech summary{cursor:pointer;color:var(--link);font-size:.9em}
details.tech{margin-top:14px;border-top:1px dashed var(--line);padding-top:8px}details.tech .in{font-size:.9em}
code,pre{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:.85em}pre{white-space:pre-wrap;background:var(--bg2);padding:8px;border-radius:6px;max-height:300px;overflow:auto}
img{max-width:100%;border:1px solid var(--line);border-radius:6px}a.id{font-family:ui-monospace,Menlo,monospace;font-size:.9em;text-decoration:none}
.topic{display:flex;justify-content:space-between;align-items:baseline;gap:12px;flex-wrap:wrap}
.plan-s{border-top:1px solid var(--line);padding:10px 0}.plan-s:target{background:var(--warnb)}
.tab{display:none}.tab:target,.tab:has(:target){display:block}
body:not(:has(:target)) #tab-summary{display:block}
nav.tabs{position:sticky;top:0;z-index:5;display:flex;gap:4px;flex-wrap:wrap;background:var(--bg);border-bottom:1px solid var(--line);padding:8px 0;margin:0 0 8px}
nav.tabs a{padding:6px 14px;border-radius:8px;text-decoration:none;color:var(--fg);font-weight:600;font-size:.95em}
nav.tabs a:hover{background:var(--bg2)}
body:not(:has(:target)) nav.tabs a[href="#tab-summary"],body:has(#tab-summary:target,#tab-summary :target) nav.tabs a[href="#tab-summary"],
body:has(#tab-tests:target,#tab-tests :target) nav.tabs a[href="#tab-tests"],body:has(#tab-bugs:target,#tab-bugs :target) nav.tabs a[href="#tab-bugs"],
body:has(#tab-plan:target,#tab-plan :target) nav.tabs a[href="#tab-plan"],body:has(#tab-evidence:target,#tab-evidence :target) nav.tabs a[href="#tab-evidence"]{background:var(--link);color:var(--bg)}
tr.plan-s:target td{background:var(--warnb)}table.kv th{text-align:left;font-weight:600;padding-right:12px;white-space:nowrap}table.kv td{word-break:break-word}details.evf>summary{cursor:pointer}.fbar{display:flex;flex-wrap:wrap;gap:6px;align-items:center;margin:8px 0 12px}.fbar select,.fbar input,.fbar button{font:inherit;padding:3px 6px}.flat .grp{display:none}[hidden]{display:none!important}details.evf pre{max-height:24em;overflow:auto}:target{scroll-margin-top:64px}tr.plan-s td:first-child{white-space:nowrap}table.plan details summary{cursor:pointer;font-weight:600}
@media print{.tab{display:block!important}nav.tabs{display:none}}
ul.files{margin:4px 0;padding-left:20px}
"""


def badge(st, extra=""):
    icon, word, cls, _ = STATUS[st]
    return f'<span class="b {cls}">{icon} {E(word + extra)}</span>'


def link(t):
    u = t.get("url", "") if isinstance(t, dict) else ""
    lab = E(t.get("label", u) if isinstance(t, dict) else str(t))
    return f'<a href="{E(u)}">{lab}</a>' if re.match(r"^https?://", u) else lab


def page(title, body):
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
            f"<title>{E(title)}</title><style>{CSS}</style></head><body>{body}</body></html>\n")


class Ctx:
    """Per-page helpers: names and ID links."""
    def __init__(self, r, prefix=""):
        self.r, self.prefix = r, prefix

    def topic_name(self, sid):
        t = self.r["topics"].get(letters(sid), {})
        return f"{letters(sid)} — {t.get('name') or 'no topic name in the plan'}"

    def name(self, sid):
        s = self.r["scenarios"].get(sid)
        t = self.r.get("tests", {}).get(sid, {})
        return t.get("name") or (plain(s["title"]) if s else sid)

    def idlink(self, sid):
        if sid not in self.r["scenarios"]:
            return f'<span class="id muted">{E(sid)}</span>'
        tip = f"{self.topic_name(sid)}: {self.name(sid)}"
        return f'<a class="id" href="{self.prefix}#plan-{E(sid)}" title="{E(tip)}">{E(sid)}</a>'

    def idlinks(self, ids):
        return ", ".join(self.idlink(i) for i in ids)


def how_it_runs(s):
    return EXTERNAL.get(s["layer"], "Automated")


def facets(sid, s, status=None):
    """data-* attributes the filter bar reads (the page works without them)."""
    how = s["layer"] if s["layer"] in EXTERNAL else "auto"
    st = f" data-status='{status}' data-rank='{STATUS[status][3]}'" if status else ""
    return f" data-p='{E(s['priority'])}' data-how='{how}' data-topic='{E(letters(sid))}'{st}"


# Filter bar + sorting for the Tests and Test plan tabs: progressive enhancement (no script = everything shown);
# state in the query string (?st=FAIL&p=P0&sort=status) so reloads and links keep it; the #hash stays the tab.
FILTER_JS = r"""
(function () {
  var HOW = {auto: "Automated", live: "Automated (live)", screen: "On-screen", agent: "Agent-inspected", manual: "Manual"};
  var q = new URLSearchParams(location.search);
  function opts(rows, key, label) {
    var seen = {}, out = [];
    rows.forEach(function (r) { var v = r.dataset[key]; if (v && !seen[v]) { seen[v] = 1; out.push(v); } });
    return out.sort().map(function (v) { return "<option value='" + v + "'>" + (label ? label(v) : v) + "</option>"; }).join("");
  }
  function setup(tab, sel, withStatus, unit) {
    var sec = document.getElementById(tab);
    if (!sec) return;
    var rows = [].slice.call(sec.querySelectorAll(sel));
    if (!rows.length) return;
    var home = rows.map(function (r) { return [r, r.parentNode, r.nextSibling]; });
    var bar = document.createElement("div");
    bar.className = "fbar";
    var stLabel = function (v) { var r = sec.querySelector(sel + "[data-status='" + v + "'] .b"); return r ? r.textContent.trim() : v; };
    bar.innerHTML = (withStatus ? "<select data-k='st' aria-label='Status'><option value=''>Any status</option>" + opts(rows, "status", stLabel) + "</select>" : "") +
      "<select data-k='p' aria-label='Priority'><option value=''>Any priority</option>" + opts(rows, "p") + "</select>" +
      "<select data-k='how' aria-label='How it runs'><option value=''>Any way it runs</option>" + opts(rows, "how", function (v) { return HOW[v] || v; }) + "</select>" +
      "<select data-k='topic' aria-label='Topic'><option value=''>Any topic</option>" + opts(rows, "topic", function (v) { var h = document.querySelector("#topic-" + v + " h3, #plan-topic-" + v); return h ? h.textContent : v; }) + "</select>" +
      "<input data-k='q' type='search' placeholder='Search name or ID' aria-label='Search'>" +
      (withStatus ? "<select data-k='sort' aria-label='Sort'><option value=''>Sort: by topic</option><option value='status'>Sort: problems first</option><option value='p'>Sort: priority</option><option value='id'>Sort: ID</option><option value='name'>Sort: name</option></select>" : "") +
      "<button type='button'>Clear</button><span class=note></span>";
    var after = sec.querySelector("h2 + p.note") || sec.querySelector("h2");
    sec.insertBefore(bar, after ? after.nextSibling : sec.firstChild);
    var flat = document.createElement("div");
    bar.parentNode.insertBefore(flat, bar.nextSibling);
    var ctl = [].slice.call(bar.querySelectorAll("[data-k]"));
    var pre = withStatus ? "" : "plan_";
    ctl.forEach(function (c) { c.value = q.get(pre + c.dataset.k) || ""; c.addEventListener(c.tagName === "INPUT" ? "input" : "change", apply); });
    bar.querySelector("button").addEventListener("click", function () { ctl.forEach(function (c) { c.value = ""; }); apply(); });
    function apply() {
      var f = {};
      ctl.forEach(function (c) { f[c.dataset.k] = c.value.trim(); if (c.value.trim()) q.set(pre + c.dataset.k, c.value.trim()); else q.delete(pre + c.dataset.k); });
      var n = 0, words = (f.q || "").toLowerCase();
      rows.forEach(function (r) {
        var ok = (!f.st || r.dataset.status === f.st) && (!f.p || r.dataset.p === f.p) && (!f.how || r.dataset.how === f.how) &&
                 (!f.topic || r.dataset.topic === f.topic) && (!words || (r.querySelector('summary') || r).textContent.toLowerCase().indexOf(words) >= 0 ||
                 (r.id || "").toLowerCase().indexOf(words) >= 0);
        r.hidden = !ok; if (ok) n++;
      });
      if (f.sort) {
        var key = {status: function (r) { return [+r.dataset.rank, r.dataset.id]; }, p: function (r) { return [r.dataset.p, r.dataset.id]; },
                   id: function (r) { return [r.dataset.id, ""]; }, name: function (r) { return [r.querySelector(".nm").textContent.toLowerCase(), ""]; }}[f.sort];
        rows.slice().sort(function (a, b) { var x = key(a), y = key(b); return x[0] < y[0] ? -1 : x[0] > y[0] ? 1 : x[1] < y[1] ? -1 : x[1] > y[1] ? 1 : 0; })
            .forEach(function (r) { flat.appendChild(r); });
        sec.classList.add("flat");
      } else {
        home.forEach(function (h) { h[1].insertBefore(h[0], h[2] && h[2].parentNode === h[1] ? h[2] : null); });
        sec.classList.remove("flat");
      }
      [].slice.call(sec.querySelectorAll(".grp")).forEach(function (g) { g.hidden = !g.querySelector(sel + ":not([hidden])"); });
      bar.querySelector(".note").textContent = n + " of " + rows.length + " " + unit;
      var s = q.toString();
      history.replaceState(null, "", location.pathname + (s ? "?" + s : "") + location.hash);
    }
    apply();
  }
  setup("tab-tests", "details.t", true, "tests");
  setup("tab-plan", "tr.plan-s", false, "scenarios");
})();
"""


def fallback_summary(o, ob, nruns):
    st = o["status"]
    runs = f"{nruns} run{'s' if nruns != 1 else ''}"
    text = {"PASS": f"Passed in every run that had it ({runs}).",
            "XFAIL": "Still fails as expected: a known bug that is not fixed yet.",
            "DECISION": "Checks the recommended answer to an open product question; it fails until that answer is built.",
            "FAIL": "Failed. The steps below show where; the failure message is under Technical details.",
            "BROKEN": "The test's own setup failed, so the app was not really checked.",
            "XPASS": "The bug looks fixed, but the test is still marked as a known bug: the label must be updated.",
            "FLAKY": "Passed in some runs and failed in others.",
            "NORESULT": "Has a plan entry but produced no result in these runs.",
            "SKIP": "Skipped in these runs.",
            "NOTRUN": "Not decided by the automatic suite: it runs as a separate live, on-screen or manual check.",
            "WAITING": "Its evidence is collected; an agent or the owner still has to judge it.",
            "DEFERRED": "Planned; no test written yet."}.get(st, "")
    if ob and ob["status"] not in ("PASS", "NOTINPLAN") and st == "PASS":
        text += f" Fixed this round (before: {STATUS[ob['status']][1].lower()})."
    return text


def step_rows(s, o, given, ev_for_step):
    """Plain steps: the lead's lines when given, else the plan's steps without code marks. Never invents a result."""
    rows = []
    if given:
        for st in given:
            kind = next((k for rx, k in STEP_KIND if rx.match(st.get("kind", ""))), "action")
            rows.append({"kind": kind, "label": st.get("kind", ""), "text": st.get("text", ""), "expected": st.get("expected", ""),
                         "actual": st.get("actual", "")})
    else:
        for st in s["steps"]:
            t = plain(st["text"])
            rows.append({"kind": st["kind"], "label": st["key"], "text": t if st["kind"] != "check" else "",
                         "expected": t if st["kind"] == "check" else "", "actual": ""})
    out = ""
    harness = [n for n in o["notes"] if "HARNESS:" in n["msg"]]
    fails = [n for n in o["notes"] if "HARNESS:" not in n["msg"]]
    why = lambda: re.sub(r"^.*?failed:?\s*", "", fails[0]["msg"])[:160] if fails else ""
    for row in rows:
        stt = o["status"]
        if stt in ("DEFERRED", "SKIP", "NORESULT", "NOTINPLAN", "NOTRUN", "WAITING"):
            icon, word, actual = "⚪", "not run", ""
        elif row["kind"] in ("setup", "action"):
            icon, word, actual = "⚪", "done", "" if stt != "BROKEN" else "setup failed before the check"
        elif row["kind"] == "setup check":
            icon, word, actual = ("❌", "failed", "the test's own setup check failed") if harness else ("✅", "held", "")
        elif stt == "PASS":
            icon, word, actual = "✅", "as expected", "As expected (from the test result)"
        elif stt in ("XFAIL", "DECISION"):
            icon, word, actual = "🐞", "known bug", "Not yet: " + (why() or "the check fails as expected")
        elif stt == "FLAKY":
            icon, word, actual = "🔀", "flaky", "Differs between runs"
        else:
            icon, word, actual = "❌", "failed", why() or "Did not happen"
        actual = row["actual"] or actual
        evs = ev_for_step(row["label"])
        evh = f'<details class="ev"><summary>Evidence</summary>{"".join(evs)}</details>' if evs else ""
        step = E(row["label"].split()[0].capitalize() if row["label"] else "")
        out += (f"<tr><td><b>{step}</b> {E(row['text'])}{evh}</td><td>{E(row['expected']) or '<span class=muted>—</span>'}</td>"
                f"<td>{E(actual) or '<span class=muted>—</span>'}</td><td>{icon} {E(word)}</td></tr>")
    if not out:
        return "<p class=note>The plan lists no steps for this scenario.</p>"
    return "<table class=steps><tr><th>Step</th><th>Expected</th><th>Actual</th><th>Result</th></tr>" + out + "</table>"


def evidence_links(r, sid, kinds, hist_ok):
    """Linked evidence files of this ID across the frozen runs, keyed by step prefix ('' = whole test)."""
    out = {}
    for sname in ("before", "after"):
        for run in r[sname]["runs"]:
            ev = run.get("evidence")
            if not ev or sid not in ev["ids"]:
                continue
            for f in ev["ids"][sid]:
                if f.startswith("test-") and f.endswith(".json"):
                    continue
                href = f"{ev['dir']}/{sid}/{f}"
                tag = f"{sname}, {os.path.basename(run['file']).replace('.results', '')}"
                if not hist_ok(ev["dir"]):
                    item = f"<li class=muted>{E(f)} ({E(tag)}): rotated out</li>"
                elif f.lower().endswith((".png", ".jpg", ".jpeg")):
                    item = f'<li>{E(f)} <span class=note>({E(tag)}) · <a href="{E(href)}">open</a></span><br><img loading="lazy" alt="{E(f)}" src="{E(href)}"></li>'
                else:
                    item = (f'<li><details class=evf><summary>{E(f)} <span class=note>({E(tag)})</span></summary>'
                            f'{readable(os.path.join(r.get("_hist", ""), href))}<span class=note><a href="{E(href)}">raw file</a></span></details></li>')
                pre = f.split("-")[0].lower() if "-" in f else ""
                out.setdefault(pre if pre in kinds else "", []).append(item)
    return out


INLINE_CAP = 4 * 1024


def kv_table(d):
    return "<table class=kv>" + "".join(f"<tr><th>{E(str(k))}</th><td>{E(v if isinstance(v, str) else json.dumps(v, ensure_ascii=False))}</td></tr>" for k, v in d.items()) + "</table>"


def readable(path):
    """An evidence text file for a reader: JSON as a table, anything else as a capped <pre>."""
    try:
        size = os.path.getsize(path)
        t = open(path, encoding="utf-8", errors="replace").read(INLINE_CAP)
    except OSError:
        return "<p class=muted>file not found</p>"
    if path.endswith(".json"):
        try:
            d = json.loads(open(path, encoding="utf-8", errors="replace").read())
            if isinstance(d, dict):
                return kv_table(d)
        except ValueError:
            pass
    more = f"\n… {(size - INLINE_CAP) // 1024 + 1} KB more in the raw file" if size > INLINE_CAP else ""
    return f"<pre>{E(t)}{E(more)}</pre>"


def run_details(d, ev, ok):
    """run.json for a reader: what ran, where, how long; the removed variables only as a count."""
    if not d:
        return "—"
    n = len((d.get("scrubbed") or "").split())
    secs = d.get("seconds")
    rows = OrderedDict([("Command", d.get("command", "")), ("Tier", d.get("tier", "")), ("Started", d.get("started", "")),
                        ("Duration", f"{secs // 60}m {secs % 60:02d}s" if isinstance(secs, int) else ""),
                        ("Exit code", str(d.get("testExit", ""))), ("Commit", d.get("commit", "")), ("App build", d.get("build", "")),
                        ("OS", d.get("os", "")), ("Workers", str(d.get("workers", ""))),
                        ("Session variables removed", f"{n} agent/session variables removed before the run" if n else "none")])
    raw = f' <a href="{E(ev["dir"])}/run.json">raw JSON</a>' if ev and ok else ""
    return f"{kv_table({k: v for k, v in rows.items() if v})}<span class=note>{raw}</span>"


def attach_html(a):
    if "image" in a:
        return f"<li>{E(a['caption'])}<br><img alt='{E(a['caption'])}' src='{E(a['image'])}'></li>"
    return f"<li>{E(a['caption'])}<pre>{E(a['text'])}</pre></li>"


def source_link(r, path):
    path = re.sub(r"^\./", "", path)
    p, _, line = path.rpartition(":")
    src = r.get("source", {})
    txt = f"<code>{E(path)}</code>"
    if not p:
        return txt
    if re.match(r"^https?://", src.get("url", "")) and src.get("commitFull") and pushed(src):
        url = f"{src['url'].rstrip('/')}/blob/{src['commitFull']}/{p}#L{line}"
        return txt + f' · <a href="{E(url)}">on GitHub at {E(src["commitFull"][:7])}</a>'
    local = os.path.join(os.path.expanduser(src.get("localRepo", "")), p)
    href = urllib.parse.quote(os.path.relpath(local, r["_hist"])) if src.get("localRepo") and os.path.isfile(local) and r.get("_hist") else ""
    if href and scrub(href) == href:   # a relative path that passes through a home dir is not shown
        return txt + f' · <a href="{E(href)}">local file</a> <span class=note>(local, not pushed yet: line {E(line)})</span>'
    return txt + " <span class=note>(not pushed yet)</span>" if src.get("commit") else txt


def later_text(sid, n, rounds, now):
    later = [lr for lr in rounds if lr["round"] > n and sid in lr["_after"]]
    if not later:
        return ""
    if now == "PASS":
        bad = next((lr for lr in later if lr["_after"][sid]["status"] != "PASS"), None)
        return f"Regressed in round {bad['round']}: {STATUS[bad['_after'][sid]['status']][1].lower()}." if bad else f"Still passing in round {later[-1]['round']}."
    for lr in later:
        if lr["_after"][sid]["status"] == "PASS":
            by = [b["id"] for b in lr.get("bugs", []) if sid in b.get("scenarios", []) and b.get("status") == "fixed"]
            return f"Fixed in round {lr['round']}" + (f" ({', '.join(by)})." if by else ".")
    return f"Still {STATUS[later[-1]['_after'][sid]['status']][1].lower()} in round {later[-1]['round']}."


def test_row(ctx, sid, o, ob, bug, rounds, nruns, hist_ok):
    r, s = ctx.r, ctx.r["scenarios"][sid]
    t = r.get("tests", {}).get(sid, {})
    flaky = ""
    if o["status"] == "FLAKY":
        c = Counter(g or "no result" for g in o["per_run"])
        flaky = f" ({c.get('PASS', 0)} of {sum(c.values())} passed)"
    h = (f"<details class=t id='test-{E(sid)}' data-id='{E(sid)}'{facets(sid, s, o['status'])}><summary>{badge(o['status'], flaky)}"
         f"<span class=nm>{E(ctx.name(sid))}</span><span class=meta>{E(s['priority'])} · {E(how_it_runs(s))} · {ctx.idlink(sid)}</span></summary><div class=body>")
    h += f"<p class=lead>{E(t.get('summary') or fallback_summary(o, ob, nruns))}</p>"
    if ob and ob["status"] != o["status"]:
        h += f"<p class=note>Before this round: {E(STATUS[ob['status']][1])} → now {E(STATUS[o['status']][1])}.</p>"
    later = later_text(sid, r["round"], rounds, o["status"])
    if later:
        h += f"<p class=note>{E(later)}</p>"
    labels = [st.get("kind", "") for st in t.get("steps", [])] or [st["key"] for st in s["steps"]]
    kinds = {x.split()[0].lower() for x in labels if x}
    evs = evidence_links(r, sid, kinds, hist_ok)
    att = r.get("attachments", {}).get(sid, [])

    def ev_for_step(label):
        k = label.split()[0].lower() if label else ""
        items = list(evs.get(k, [])) + [attach_html(a) for a in att if a.get("step") and label.lower().startswith(a["step"].lower())]
        out = [f"<ul class=files>{''.join(items)}</ul>"] if items else []
        if k == "harness":
            out += [f"<pre>{E(x['msg'])}</pre>" for x in o["notes"] if "HARNESS:" in x["msg"]]
        return out
    h += step_rows(s, o, t.get("steps"), ev_for_step)
    if o.get("inspection"):
        i = o["inspection"]
        h += f"<div class='box insp'>👀 Checked by {E(i.get('by', 'agent'))}: <b>{E(str(i.get('result', '')))}</b>. {E(i.get('note', ''))}</div>"
    if bug:
        cls = "fixed" if bug["state"] == "fixed, verified" else "bug"
        h += (f"<div class='box {cls}'>🐞 <b>Bug {E(bug['id'])}</b> ({E(bug.get('severity', s['priority']))}): {E(bug.get('title', ''))} · <b>{E(bug['state'])}</b>"
              + (f" · ticket {link(bug['ticket'])}" if bug.get("ticket") else "") +
              f"<br><b>Cause:</b> {E(bug.get('rootCause', 'not found yet'))}<br><b>Fix:</b> {E(bug.get('fix', 'not fixed yet'))}</div>")
    rest = evs.get("", []) + [attach_html(a) for a in att if not a.get("step")]
    if rest:
        h += f"<details class=ev><summary>Evidence for the whole test ({len(rest)})</summary><ul class=files>{''.join(rest)}</ul></details>"
    tech = f"<table><tr><th>Scenario</th><td>{E(sid)} · {E(ctx.topic_name(sid))}</td></tr><tr><th>Plan title</th><td>{E(s['title'])}</td></tr>"
    tech += f"<tr><th>Plan label · layer</th><td>{E(s['label'])} · {E(s['layer'])}</td></tr>"
    tech += f"<tr><th>Result per run</th><td>{E(' '.join(g or '-' for g in o['per_run']))}</td></tr>"
    for name, res in o["tests"].items():
        tech += f"<tr><th>Test</th><td><code>{E(name)}</code>: {E(' '.join(x or '-' for x in res))}</td></tr>"
    for path, _ in r.get("locations", {}).get(sid, []):
        tech += f"<tr><th>Source</th><td>{source_link(r, path)}</td></tr>"
    tech += "</table>"
    if o["notes"]:
        tech += "<b>Failure messages</b>" + "".join(f"<pre>{E(x['at'])}  {E(x['msg'])}</pre>" for x in o["notes"])
    for d in s["steps"] + s["details"]:
        tech += f"<p><b>{E(d['key'])}:</b> {E(d['text'])}</p>"
    if bug:
        tech += f"<p><b>Commits:</b> {' '.join('<code>' + E(c) + '</code>' for c in bug.get('commits', [])) or '—'} · <b>Review:</b> {E(bug.get('review', '—'))} · <b>Independent check:</b> {E(bug.get('check', '—'))}</p>"
    return h + f"<details class=tech><summary>Technical details</summary><div class=in>{tech}</div></details></div></details>"


def plan_table(ctx):
    r, sc = ctx.r, ctx.r["scenarios"]
    groups = OrderedDict()
    for sid in sc:
        groups.setdefault(letters(sid), []).append(sid)
    h = "<p class=note>The plan as it stood at the end of this round, by topic. Open a row for purpose, steps and the expected result. Every scenario ID in this report links here.</p>"
    for top, ids in groups.items():
        about = r["topics"].get(top, {}).get("about")
        h += f"<div class=grp><h3 id='plan-topic-{E(top)}'>{E(ctx.topic_name(ids[0]))}</h3>" + (f"<p class=note>{E(about)}</p>" if about else "")
        h += "<table class=plan><tr><th>ID</th><th>Scenario (open for details)</th><th>How it runs</th><th>Implemented by</th></tr>"
        for sid in ids:
            s, t = sc[sid], r.get("tests", {}).get(sid, {})
            locs = r.get("locations", {}).get(sid, [])
            tests = sorted({name for x in r["after"]["runs"] + r["before"]["runs"] for name, _ in x["tests"].get(sid, [])})
            if locs:
                impl = "<br>".join(f"{E(name)} ({source_link(r, path)})" for path, name in locs)
            elif tests:
                impl = "<br>".join(f"<code>{E(x)}</code>" for x in tests) + " <span class=note>(no file location recorded)</span>"
            elif s["label"] == "DEFERRED" or external(s):
                impl = "<span class=note>no test in the automatic suite</span>"
            else:
                impl = "—"
            body = ""
            purpose = t.get("purpose") or next((plain(d["text"]) for d in s["details"] if d["key"].lower().startswith(("purpose", "evidence", "why"))), "")
            if purpose:
                body += f"<p class=note><b>Purpose:</b> {E(purpose)}</p>"
            if s["steps"]:
                body += "<ul>" + "".join(f"<li><b>{E(st['key'])}:</b> {E(plain(st['text']))}</li>" for st in s["steps"]) + "</ul>"
            exp = [plain(st["text"]) for st in s["steps"] if st["kind"] == "check"]
            if exp:
                body += f"<p class=note><b>Expected:</b> {E(' '.join(exp))}</p>"
            body += f"<p class=note><a href='#test-{E(sid)}'>Result in this round</a></p>"
            # the anchor sits on the row (always visible), never inside the closed details
            h += (f"<tr class=plan-s id='plan-{E(sid)}' data-id='{E(sid)}'{facets(sid, s)}><td><b>{E(sid)}</b></td><td><details><summary>{E(ctx.name(sid))} "
                  f"<span class=note>· {E(s['priority'])}</span></summary>{body}</details></td><td>{E(how_it_runs(s))}</td><td>{impl}</td></tr>")
        h += "</table></div>"
    return h


def fixed_in(b, rounds):
    for lr in rounds:
        if any(x["id"] == b["id"] and x.get("status") == "fixed" for x in lr.get("bugs", [])):
            return f"round {lr['round']}"
    return b.get("status", "open")


def render_round(r, rounds, prev, hist):
    n, sc, after, before = r["round"], r["scenarios"], r["_after"], r["_before"]
    ctx = Ctx(r)
    bugs = r.get("bugs", [])
    bug_of = {}
    for b in bugs:
        for s in b.get("scenarios", []):
            bug_of.setdefault(s, b)
    hist_ok = lambda rel: os.path.isdir(os.path.join(hist, rel))
    ca = Counter(o["status"] for o in after.values())
    built = sum(1 for o in after.values() if o["status"] not in ("DEFERRED", "NOTRUN", "WAITING"))
    fixed_now = [i for i in sc if before.get(i, {}).get("status") not in (None, "PASS", "NOTINPLAN") and after[i]["status"] == "PASS"]
    open_bugs = [b for b in bugs if b["state"] in ("open", "fixed, NOT verified")]
    reds = sum(ca[s] for s in RED)
    nruns = len(r["after"]["runs"])
    groups = OrderedDict()
    for sid in sc:
        groups.setdefault(letters(sid), []).append(sid)

    # ---- Summary
    h = f"<h1>{E(r['app'])}: QA report, round {n}</h1><p class=sub>{E(r['date'])} · {E(r.get('build', ''))}</p>"
    if r.get("scope"):
        h += f"<p>{E(r['scope'])}</p>"
    if r.get("import"):
        h += "<p class=note>Historical import: built from the artifacts of a run made before this report existed. Anything marked reconstructed was rebuilt, not recorded.</p>"
    h += "<div class='cards big'>"
    for k, lab in (("before", "Before this round"), ("after", "After this round")):
        h += f"<div class=card><div class=k>{lab}</div><div class=v>{E(LEVEL_LABEL[r[k]['judgement']])}</div><p>{E(r[k].get('why', ''))}</p></div>"
    area = f" ({r['backToDev']})" if r["recommendation"] == "back-to-dev" and r.get("backToDev") else ""
    h += f"<div class=card><div class=k>Recommendation</div><div class=v>{E(RECS[r['recommendation']][0] + area)}</div><p>{E(r.get('recommendationWhy', ''))}</p></div></div>"
    h += f"<p class=note>The results allow at most: <b>{E(LEVEL_LABEL[r['_cap']])}</b>."
    if r.get("capOverride"):
        h += f" <span class=bad>Judged above that: {E(r['capOverride'])}</span>"
    h += "</p>"
    cards = [("Passed", f"{ca['PASS']} of {built}", "ok"), ("Failed or flaky", str(reds), "bad" if reds else "ok"),
             ("Known bugs still failing", str(ca["XFAIL"] + ca["DECISION"]), "warn" if ca["XFAIL"] + ca["DECISION"] else "ok"),
             ("Fixed this round", str(len(fixed_now)), "ok"), ("Open bug reports", str(len(open_bugs)), "warn" if open_bugs else "ok"),
             ("Not run by the suite", str(ca["NOTRUN"] + ca["WAITING"] + ca["DEFERRED"]), "muted")]
    h += "<div class=cards>" + "".join(f"<div class=card><div class=k>{k}</div><div class='v {c}'>{E(v)}</div></div>" for k, v, c in cards) + "</div>"
    h += "<h2>Exit criteria</h2><table><tr><th>Criterion</th><th>Met</th><th>Open items</th></tr>"
    for name, items in r["_crit"]:
        cell = ", ".join(ctx.idlink(i) if i in sc else E(i) for i in items)
        h += f"<tr><td>{E(name)}</td><td>{'✅ yes' if not items else '❌ no'}</td><td>{cell}</td></tr>"
    h += "</table>"
    if bugs:
        h += "<h2>Bugs found and fixed</h2><ul>"
        for b in bugs:
            h += f"<li><b>{E(b['id'])}</b> {E(b.get('title', ''))} · {E(b['state'])} · fixed in: {E(fixed_in(b, rounds))}</li>"
        h += "</ul><p class=note>Details: <a href='#tab-bugs'>Bugs &amp; fixes</a>.</p>"
    if r.get("decisions"):
        h += "<h2>Product decisions</h2>" + ("<p class=note>From the test plan's decision table.</p>" if r.get("decisionsFromPlan") else "")
        h += "<table><tr><th>Decision</th><th>Question</th><th>Answer the tests expect</th><th>Status</th><th>Tests</th></tr>"
        for d in r["decisions"]:
            h += (f"<tr><td>{E(d.get('id', ''))}</td><td>{E(plain(d.get('question', '')))}</td><td>{E(plain(d.get('default', '')))}</td>"
                  f"<td>{E(d.get('status', 'see the tests'))}</td><td>{ctx.idlinks(d.get('scenarios', []))}</td></tr>")
        h += "</table>"
    for key, title in (("risks", "Residual risks"), ("notCovered", "Not covered"), ("manualChecks", "Manual checks for the owner")):
        if r.get(key):
            h += f"<h2>{title}</h2><ul>" + "".join(f"<li>{E(x)}</li>" for x in r[key]) + "</ul>"
    summary = h

    # ---- Tests
    h = "<h2>Tests by topic</h2><p class=note>Problems first in each topic. Open a test for its steps, evidence, bug and technical details.</p>"
    for top, ids in groups.items():
        c = Counter(after[i]["status"] for i in ids)
        parts = [f"{c[s]} {STATUS[s][1].lower()}" for s in sorted(c, key=lambda s: STATUS[s][3])]
        h += f"<div class=grp><div class=topic id='topic-{E(top)}'><h3>{E(ctx.topic_name(ids[0]))}</h3><span class=note>{E(' · '.join(parts))}</span></div>"
        if r["topics"].get(top, {}).get("about"):
            h += f"<p class=note>{E(r['topics'][top]['about'])}</p>"
        for sid in sorted(ids, key=lambda i: (STATUS[after[i]["status"]][3], i)):
            h += test_row(ctx, sid, after[sid], before.get(sid), bug_of.get(sid), rounds, nruns, hist_ok)
        h += "</div>"
    tests = h

    # ---- Bugs & fixes
    h = "<h2>Bugs &amp; fixes</h2>"
    if bugs:
        h += ("<table><tr><th>Bug</th><th>Priority</th><th>Root cause</th><th>Fix commits</th><th>Fixed in</th><th>Review</th><th>Independent check</th></tr>")
        for b in bugs:
            tk = f" · ticket {link(b['ticket'])}" if b.get("ticket") else ""
            commits = " ".join(f"<code>{E(c)}</code>" for c in b.get("commits", [])) or "—"
            h += (f"<tr id='bug-{E(b['id'])}'><td><b>{E(b['id'])}</b> {E(b.get('title', ''))}<br><span class=note>{E(b['state'])} · tests {ctx.idlinks(b.get('scenarios', []))}{tk}</span></td>"
                  f"<td>{E(b.get('severity', '—'))}</td><td>{E(b.get('rootCause', '—'))}<br><span class=note>Fix: {E(b.get('fix', '—'))}</span></td><td>{commits}</td>"
                  f"<td>{E(fixed_in(b, rounds))}</td><td>{E(b.get('review', '—'))}</td><td>{E(b.get('check', '—'))}</td></tr>")
        h += "</table>"
    else:
        h += "<p class=note>No bugs recorded in this round.</p>"
    bugs_tab = h

    # ---- Test plan
    h = "<h2>Test plan</h2>" + plan_table(ctx)
    h += "<h2>Changes to the plan</h2><ul>"
    if prev:
        added = [i for i in sc if i not in prev["scenarios"]]
        dropped = [i for i in prev["scenarios"] if i not in sc]
        h += f"<li>Added since round {prev['round']}: {ctx.idlinks(added) or 'none'}</li><li>Removed: {E(', '.join(dropped)) or 'none'}</li>"
    else:
        h += "<li>First round: the whole plan is new.</li>"
    for st in ("DEFERRED", "SKIP", "NOTRUN", "WAITING"):
        ids = [i for i, o in after.items() if o["status"] == st]
        if ids:
            h += f"<li>{E(STATUS[st][1])}: {ctx.idlinks(ids)}</li>"
    h += "</ul>"
    plan_tab = h

    # ---- Evidence & runs
    h = "<h2>Runs behind these results</h2><table><tr><th>Side</th><th>Run</th><th>Kind</th><th>Command</th><th>Started</th><th>Duration</th><th>Exit</th><th>Commit</th></tr>"
    more = ""
    for sname in ("before", "after"):
        for run in r[sname]["runs"]:
            d = run.get("details") or {}
            kind = ("summary only" + ("" if run["complete"] else ", per-test results not recoverable")) if run["summaryOnly"] else "per-test results"
            if run.get("evidence"):
                ev = run["evidence"]
                kind += "" if hist_ok(ev["dir"]) else " · evidence rotated out"
                kind += " · evidence trimmed at the size cap" if ev.get("trimmed") else ""
            ex = d.get("testExit", (run["counts"] or {}).get("exit", ""))
            secs = d.get("seconds")
            dur = f"{secs // 60}m {secs % 60:02d}s" if isinstance(secs, int) else ""
            h += (f"<tr><td>{sname}</td><td>{E(os.path.basename(run['file']))}</td><td>{kind}</td><td>{E(d.get('command', ''))}</td>"
                  f"<td>{E(d.get('started', ''))}</td><td>{E(dur)}</td><td>{E(str(ex))}</td><td><code>{E(d.get('commit', ''))}</code></td></tr>")
            if d:
                more += (f"<details class=evf><summary>{sname}: {E(os.path.basename(run['file']))}</summary>"
                         f"{run_details(d, run.get('evidence'), run.get('evidence') and hist_ok(run['evidence']['dir']))}</details>")
    h += "</table>" + (f"<h3>Run details</h3>{more}" if more else "") + "<p class=note>The runner removes agent and session variables before each run (only their count is shown; never their values). Per-test evidence is in the rows of the <a href='#tab-tests'>Tests</a> tab.</p>"
    evidence_tab = h

    tabs = [("summary", "Summary", summary), ("tests", f"Tests ({len(sc)})", tests), ("bugs", f"Bugs &amp; fixes ({len(bugs)})", bugs_tab),
            ("plan", "Test plan", plan_tab), ("evidence", "Evidence &amp; runs", evidence_tab)]
    out = "<nav class=tabs>" + "".join(f"<a href='#tab-{k}'>{lab}</a>" for k, lab, _ in tabs) + "</nav><main>"
    out += "".join(f"<section class=tab id='tab-{k}'>{body}</section>" for k, _, body in tabs) + "</main>"
    out += ("<p class=note>Step results come from the test result: the test records one result plus its failure messages, "
            "not a result per step. Generated by padina-qa qa-report.py. <a href=\"index.html\">All rounds</a></p>")
    return page(f"{r['app']} QA round {n}", out + f"<script>{FILTER_JS}</script>")


def render_index(rounds):
    app = rounds[-1]["app"]
    h = f"<h1>{E(app)}: QA rounds</h1><p class=sub>{len(rounds)} round(s). Each round page comes from its frozen record; this index is rebuilt every round.</p>"
    h += "<h2>Rounds</h2><table><tr><th>Round</th><th>Date</th><th>Passed</th><th>Known bugs</th><th>Failed or flaky</th><th>Before → after</th><th>Recommendation</th></tr>"
    for r in rounds:
        c = Counter(o["status"] for o in r["_after"].values())
        built = sum(1 for o in r["_after"].values() if o["status"] not in ("DEFERRED", "NOTRUN", "WAITING"))
        red = sum(c[s] for s in RED)
        h += (f"<tr><td><a href=\"round-{r['round']:02d}.html\">Round {r['round']}</a></td><td>{E(r['date'])}</td>"
              f"<td>{c['PASS']} of {built}</td><td>{c['XFAIL'] + c['DECISION']}</td><td class={'bad' if red else 'ok'}>{red}</td>"
              f"<td>{E(LEVEL_LABEL[r['before']['judgement']])} → <b>{E(LEVEL_LABEL[r['after']['judgement']])}</b></td><td>{E(RECS[r['recommendation']][0])}</td></tr>")
    h += "</table>"
    ids = list(OrderedDict.fromkeys(i for r in rounds for i in r["scenarios"]))
    h += "<h2>Scenario history</h2><table><tr><th>Scenario</th><th>Name</th>" + "".join(f"<th>R{r['round']}</th>" for r in rounds) + "</tr>"
    for i in sorted(ids, key=lambda x: (letters(x), x)):
        holder = next(r for r in reversed(rounds) if i in r["scenarios"])
        hc = Ctx(holder, prefix=f"round-{holder['round']:02d}.html")
        h += f"<tr><td>{hc.idlink(i)}</td><td>{E(hc.name(i))}</td>"
        h += "".join(f"<td>{badge(r['_after'][i]['status']) if i in r['_after'] else '<span class=muted>—</span>'}</td>" for r in rounds)
        h += "</tr>"
    h += "</table>"
    allbugs = OrderedDict()
    for r in rounds:
        for b in r.get("bugs", []):
            e = allbugs.setdefault(b["id"], {"found": r["round"], "states": {}})
            e["bug"], e["ctx"] = b, Ctx(r, prefix=f"round-{r['round']:02d}.html")
            e["states"][r["round"]] = b["state"]
    if allbugs:
        h += "<h2>Bugs across rounds</h2><table><tr><th>Bug</th><th>What was wrong</th><th>Tests</th><th>First seen</th>" + "".join(f"<th>R{r['round']}</th>" for r in rounds) + "<th>Ticket</th></tr>"
        for bid, e in allbugs.items():
            b = e["bug"]
            h += f"<tr><td>{E(bid)}</td><td>{E(b.get('title', ''))}</td><td>{e['ctx'].idlinks(b.get('scenarios', []))}</td><td>R{e['found']}</td>"
            h += "".join(f"<td>{E(e['states'].get(r['round'], '—'))}</td>" for r in rounds)
            h += f"<td>{link(b['ticket']) if b.get('ticket') else '—'}</td></tr>"
        h += "</table>"
    return page(f"{app} QA rounds", h)


def check_private(path, text):
    for rx, _ in PRIVACY:
        m = rx.search(re.sub(r'src=["\']data:[^"\']+["\']', "", text))
        if m:
            die(f"{path}: private-looking text left after scrubbing: {m.group(0)[:30]}")


def prepare(r):
    r["round"] = int(r["round"])
    r["_before"], r["_after"] = side(r, "before"), side(r, "after")
    for b in r.get("bugs", []):
        b["state"] = bug_state(b, r["_after"])
    r["_crit"], r["_cap"] = assess(r, r["_after"], r.get("bugs", []), r["after"]["runs"])
    _, bcap = assess(r, r["_before"], [], r["before"]["runs"])
    for k, c in (("after", r["_cap"]), ("before", bcap)):
        j = r[k]["judgement"]
        if j != "not-recorded" and LEVELS.index(j) > LEVELS.index(c) and not r.get("capOverride"):
            die(f"round {r['round']}: {k} judgement '{j}' is above what the results allow ('{c}'); lower it or set capOverride with the reason")
    need, j = RECS[r["recommendation"]][1], r["after"]["judgement"]
    if need and j != "not-recorded" and LEVELS.index(j) < LEVELS.index(need):
        die(f"round {r['round']}: recommendation '{r['recommendation']}' needs an after judgement of at least '{need}'")


def main():
    a = sys.argv[1:]
    keep = 5
    if "--keep-evidence" in a:
        i = a.index("--keep-evidence")
        keep = int(a[i + 1])
        del a[i:i + 2]
    if len(a) != 3 or a[1] != "--history":
        die("usage: qa-report.py <round.json> --history <dir> [--keep-evidence N]")
    hist = a[2]
    new = load(a[0])
    jobs = plan_evidence(new, hist)
    new = scrub(new)
    rounds = [json.load(open(f, encoding="utf-8")) for f in glob.glob(os.path.join(hist, "round-*.json"))]
    rounds = sorted([x for x in rounds if int(x["round"]) != int(new["round"])] + [json.loads(json.dumps(new))], key=lambda x: int(x["round"]))
    for r in rounds:
        prepare(r)
    # Validated: only now write anything (a refused round leaves nothing behind).
    os.makedirs(hist, exist_ok=True)
    stale = os.path.join(hist, f"round-{int(new['round']):02d}", "evidence")
    if os.path.isdir(stale):
        shutil.rmtree(stale)
    if copy_evidence(jobs):
        new["evidenceCut"] = True
    json.dump(new, open(os.path.join(hist, f"round-{int(new['round']):02d}.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    for r in (rounds[:-keep] if keep > 0 else rounds):   # rotation: evidence files of older rounds go, their records stay
        d = os.path.join(hist, f"round-{r['round']:02d}", "evidence")
        if os.path.isdir(d):
            shutil.rmtree(d)
    written = []
    for idx, r in enumerate(rounds):
        out = os.path.join(hist, f"round-{r['round']:02d}.html")
        r["_hist"] = os.path.abspath(hist)
        text = render_round(r, rounds, rounds[idx - 1] if idx else None, hist)
        check_private(out, text)
        open(out, "w", encoding="utf-8").write(text)
        written.append(out)
    out = os.path.join(hist, "index.html")
    text = render_index(rounds)
    check_private(out, text)
    open(out, "w", encoding="utf-8").write(text)
    print("\n".join(written + [out]))


if __name__ == "__main__":
    main()
