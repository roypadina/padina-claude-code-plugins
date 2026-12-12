#!/usr/bin/env python3
"""padina-qa round report: one self-contained HTML page per QA round plus a cumulative index.

Usage: qa-report.py <run dir>/round.json --history <dir>

Reads the lead's small round record (references/report-format.md), the test plan and the kept runner results
(`QA_KEEP_RESULTS` files + their `.notes`), freezes all of it into <history>/round-NN.json, then re-renders
every round-NN.html and index.html in <history> (so an older round shows what later rounds fixed).
Exit 1 when the record is invalid, a judgement is above what the results allow, or the HTML fails the
privacy check. Python 3 stdlib only.
"""
import glob, html, json, os, re, sys
from collections import Counter

ID = r"[A-Z]+-[0-9]+[a-z]?"
HEADER = re.compile(rf"^#### ({ID}) \|\s*(P[0-9])\s*\|\s*([^|]*?)\s*\|\s*([A-Z-]+)\s*\|\s*(.*)$")
LEVELS = ["too-buggy", "not-ready", "beta", "real-users", "stable"]
LEVEL_LABEL = {"too-buggy": "Too buggy", "not-ready": "Not ready", "beta": "Ready for beta",
               "real-users": "Ready for real users", "stable": "Stable"}
RECS = {"keep-testing": ("Keep testing", None), "back-to-dev": ("Back to dev", None),
        "beta": ("Ready for beta users", "beta"), "ga": ("Ready for GA", "real-users")}
# status -> (label, css class, sort rank: problems first)
STATUS = {"FAIL": ("Fail", "bad", 0), "BROKEN": ("Broken test", "bad", 0), "XPASS": ("Fixed, label not flipped", "bad", 1),
          "NORESULT": ("No result", "bad", 1), "FLAKY": ("Flaky", "bad", 1), "XFAIL": ("Known bug (open)", "warn", 2),
          "DECISION": ("Open decision", "warn", 3), "SKIP": ("Skipped", "muted", 4), "DEFERRED": ("Not built (deferred)", "muted", 5),
          "PASS": ("Pass", "ok", 6), "NOTINPLAN": ("Not built yet", "muted", 7)}
RED = {"FAIL", "BROKEN", "XPASS", "NORESULT", "FLAKY"}
PRIVACY = [(re.compile(r"\b(gh[pousr]_|github_pat_|xox[abpr]-|sk-(ant-)?|tk_)[A-Za-z0-9_-]{8,}"), "[redacted]"),
           (re.compile(r"(?i)bearer\s+[A-Za-z0-9._~+/=-]{8,}"), "Bearer [redacted]"),
           (re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"), "[email]"),
           (re.compile(r"/Users/[^/\s\"'<>]+"), "~")]


def die(msg):
    print(f"qa-report: {msg}", file=sys.stderr)
    sys.exit(1)


def scrub(v):
    """Scrub every string of a JSON value: home paths, tokens, emails."""
    if isinstance(v, str):
        for rx, rep in PRIVACY:
            v = rx.sub(rep, v)
        return v
    if isinstance(v, list):
        return [scrub(x) for x in v]
    if isinstance(v, dict):
        return {k: scrub(x) for k, x in v.items()}
    return v


# ---------------------------------------------------------------- reading the artifacts

def parse_plan(text):
    """Scenario headers + their bullets. Steps = Given/When/Then/And/HARNESS bullets; the rest are details."""
    sc, cur, area, last = {}, None, "", None
    for line in text.splitlines():
        m = HEADER.match(line)
        if m:
            sid, prio, layer, label, title = m.groups()
            cur = sc[sid] = {"id": sid, "priority": prio, "layer": layer, "label": label, "title": title.strip(),
                             "area": area, "steps": [], "details": []}
            continue
        if line.startswith("#"):
            cur = None
            a = re.match(r"^###\s+([A-Z]+)\s+[—-]\s+(.*)", line)
            if a:
                area = f"{a.group(1)} — {a.group(2).strip()}"
            continue
        if cur is None or not line.strip():
            continue
        b = re.match(r"^- ([^:]{1,40}):\s*(.*)$", line.replace("**", ""))
        if b:
            key, txt = b.group(1).strip(), b.group(2).strip()
            kind = "steps" if re.match(r"(Given|When|Then|And|HARNESS)", key) else "details"
            last = {"key": key, "text": txt}
            cur[kind].append(last)
        elif last is not None and last in cur["steps"] + cur["details"]:   # continuation of the last bullet
            last["text"] += " " + line.strip()
    return sc


def read_run(path):
    """{id: result}, {id: [notes]} from a QA_KEEP_RESULTS file and its .notes."""
    res, notes = {}, {}
    for line in open(path, encoding="utf-8", errors="replace"):
        p = line.split()
        if len(p) >= 2 and not p[0].startswith("ZZ-"):
            res[p[0]] = p[1]
    if os.path.exists(path + ".notes"):
        for line in open(path + ".notes", encoding="utf-8", errors="replace"):
            p = line.rstrip("\n").split("\t", 2)
            if len(p) == 3:
                notes.setdefault(p[0], []).append({"at": p[1], "msg": p[2]})
    return res, notes


def runs_of(base, patterns):
    out = []
    for pat in patterns:
        files = sorted(glob.glob(os.path.join(base, pat)))
        if not files:
            die(f"no run file matches {pat}")
        for f in files:
            res, notes = read_run(f)
            out.append({"file": os.path.relpath(f, base), "results": res, "notes": notes})
    return out


def evidence(base, items):
    """Embed evidence files: images as data URIs, text bounded to 4 KB."""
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


def freeze(round_path):
    base = os.path.dirname(os.path.abspath(round_path))
    r = json.load(open(round_path, encoding="utf-8"))
    for k in ("app", "round", "date", "plan", "before", "after", "recommendation"):
        if k not in r:
            die(f"round.json: missing '{k}'")
    for side in ("before", "after"):
        if r[side].get("judgement") not in LEVELS:
            die(f"round.json: {side}.judgement must be one of {LEVELS}")
    if r["recommendation"] not in RECS:
        die(f"round.json: recommendation must be one of {list(RECS)}")
    plan = parse_plan(open(os.path.join(base, r["plan"]), encoding="utf-8").read())
    if not plan:
        die("no scenario headers in the plan")
    for side in ("before", "after"):
        r[side]["runs"] = runs_of(base, r[side]["runs"])
    r["scenarios"] = plan
    r["evidence"] = {k: evidence(base, v) for k, v in r.get("evidence", {}).items()}
    return scrub(r)


# ---------------------------------------------------------------- deriving outcomes

def outcome(sid, scen, runs, missing="NORESULT"):
    """Combined status of one scenario over the runs of one side, plus per-run results and notes.
    missing: status of a built scenario with no result (before the fixes, a test added later did not exist yet)."""
    got = [x["results"].get(sid) for x in runs]
    notes = [n for x in runs for n in x["notes"].get(sid, [])]
    seen = [g for g in got if g]
    if any(g != "SKIP" for g in seen):   # slow-tier tests skip in fast runs and run in full: not flaky
        seen = [g for g in seen if g != "SKIP"]
    if not seen:
        st = "DEFERRED" if scen["label"] == "DEFERRED" else missing
    elif len(set(seen)) > 1:
        st = "FLAKY"
    else:
        st = seen[0]
        if st == "FAIL" and any("HARNESS:" in n["msg"] for n in notes):
            st = "BROKEN"
        if st == "XFAIL" and scen["label"] == "DECISION":
            st = "DECISION"
    # unique notes, in order
    uniq, keys = [], set()
    for n in notes:
        if (n["at"], n["msg"]) not in keys:
            keys.add((n["at"], n["msg"]))
            uniq.append(n)
    return {"status": st, "per_run": got, "notes": uniq}


def side(r, name):
    missing = "NOTINPLAN" if name == "before" else "NORESULT"
    return {sid: outcome(sid, s, r[name]["runs"], missing) for sid, s in r["scenarios"].items()}


def bug_state(bug, after, nruns):
    if bug.get("status") != "fixed":
        return bug.get("status", "open")
    ok = all(after.get(s, {}).get("status") == "PASS" for s in bug.get("scenarios", []))
    return "fixed, verified" if ok and nruns else "fixed, NOT verified"


def assess(r, res, bugs):
    """Exit criteria and the highest judgement the results allow."""
    sc = r["scenarios"]
    red = [i for i, o in res.items() if o["status"] in RED]
    flaky = [i for i, o in res.items() if o["status"] == "FLAKY"]
    openb = {p: [i for i, o in res.items() if o["status"] == "XFAIL" and sc[i]["priority"] == p] for p in ("P0", "P1", "P2")}
    decisions = [i for i, o in res.items() if o["status"] == "DECISION"]
    unverified = [b["id"] for b in bugs if b["state"] == "fixed, NOT verified"]
    unreviewed = [b["id"] for b in bugs if b.get("status") == "fixed" and not b.get("review")]
    deferred = [i for i, o in res.items() if o["status"] == "DEFERRED"]
    nruns = len(r["after"]["runs"])
    crit = [("No failing, broken or result-less test", red),
            ("No flaky test across the runs", flaky),
            ("No open P0 bug", openb["P0"]), ("No open P1 bug", openb["P1"]),
            ("Every fix re-tested and passing", unverified), ("Every fix reviewed", unreviewed),
            ("No open product decision", decisions), ("No open P2 bug", openb["P2"]),
            ("Nothing deferred or not covered", deferred + (["not-covered list"] if r.get("notCovered") else [])),
            ("Stabilised: 3 or more runs", [] if nruns >= 3 else [f"{nruns} run(s)"])]
    if red or openb["P0"]:
        cap = "not-ready"
    elif openb["P1"] or unverified or unreviewed or any(sc[i]["priority"] == "P0" for i in decisions):
        cap = "beta"
    elif openb["P2"] or decisions or deferred or r.get("notCovered") or nruns < 3:
        cap = "real-users"
    else:
        cap = "stable"
    return crit, cap


# ---------------------------------------------------------------- HTML

E = html.escape
CSS = """
:root{color-scheme:light dark;--ok:#1a7f37;--bad:#cf222e;--warn:#9a6700;--muted:#6e7781;--line:#d0d7de;--bg2:#f6f8fa}
@media (prefers-color-scheme:dark){:root{--ok:#3fb950;--bad:#ff7b72;--warn:#d29922;--muted:#8b949e;--line:#30363d;--bg2:#161b22}}
body{font:15px/1.45 -apple-system,system-ui,sans-serif;max-width:1100px;margin:24px auto;padding:0 16px}
h1{font-size:1.5em;margin:0 0 4px}h2{font-size:1.15em;margin:28px 0 8px;border-bottom:1px solid var(--line);padding-bottom:4px}
.sub{color:var(--muted);margin:0 0 16px}table{border-collapse:collapse;width:100%;margin:6px 0}
th,td{border:1px solid var(--line);padding:4px 8px;text-align:left;vertical-align:top}th{background:var(--bg2)}
.b{display:inline-block;padding:0 7px;border-radius:10px;border:1px solid currentColor;font-size:.85em;white-space:nowrap}
.ok{color:var(--ok)}.bad{color:var(--bad)}.warn{color:var(--warn)}.muted{color:var(--muted)}
.verdict{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}.card{border:1px solid var(--line);border-radius:8px;padding:10px}
.card .k{color:var(--muted);font-size:.85em}.card .v{font-size:1.2em;font-weight:600}
details{border:1px solid var(--line);border-radius:6px;margin:4px 0;padding:0 8px}details[open]{padding-bottom:8px}
summary{cursor:pointer;padding:5px 0}summary .id{font-family:ui-monospace,monospace;font-weight:600}
details details{margin-left:8px}code,pre{font-family:ui-monospace,monospace;font-size:.88em}
pre{white-space:pre-wrap;background:var(--bg2);padding:6px;border-radius:4px;max-height:320px;overflow:auto}
img{max-width:100%;border:1px solid var(--line)}.note{color:var(--muted);font-size:.9em}
"""


def badge(st, extra=""):
    lab, cls, _ = STATUS[st]
    return f'<span class="b {cls}">{E(lab + extra)}</span>'


def link(t):
    u = t.get("url", "") if isinstance(t, dict) else ""
    lab = E(t.get("label", u) if isinstance(t, dict) else str(t))
    return f'<a href="{E(u)}">{lab}</a>' if re.match(r"^https?://", u) else lab


def page(title, body):
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
            f"<title>{E(title)}</title><style>{CSS}</style></head><body>{body}</body></html>\n")


def flaky_text(o):
    c = Counter(g or "no result" for g in o["per_run"])
    return " (" + ", ".join(f"{k} {v}×" for k, v in c.items()) + ")" if o["status"] == "FLAKY" else ""


def comment(sid, s, o, ob, bug):
    if o["notes"]:
        return o["notes"][0]["msg"][:140]
    if ob and ob["status"] == "NOTINPLAN" and o["status"] == "PASS":
        return "New this round" + (f" (guard for {bug['id']})" if bug else "")
    if ob and ob["status"] != o["status"] and o["status"] == "PASS":
        return f"Fixed this round ({STATUS[ob['status']][0].lower()} before)" + (f", {bug['id']}" if bug else "")
    for d in s["details"]:
        if d["key"] in ("Today", "Was") and o["status"] != "PASS":
            return d["text"][:140]
    return ""


def step_result(step, o):
    """Per-step results are not recorded by the test helpers; derive what is honest from the test outcome."""
    st, harness = o["status"], any("HARNESS:" in n["msg"] for n in o["notes"])
    if st in ("DEFERRED", "SKIP", "NORESULT", "NOTINPLAN"):
        return "not run", "muted", []
    if step["key"].startswith("HARNESS"):
        return ("fail", "bad", [n for n in o["notes"] if "HARNESS:" in n["msg"]]) if harness else ("ok (setup check held)", "ok", [])
    if step["key"].startswith(("Given", "When")):
        return ("ran", "muted", []) if st != "BROKEN" else ("not reached?", "muted", [])
    if st == "PASS":
        return "pass", "ok", []
    if st in ("XFAIL", "DECISION"):
        return "fail (expected: open bug)", "warn", [n for n in o["notes"] if "HARNESS:" not in n["msg"]]
    if st == "FLAKY":
        return "pass in some runs, fail in others", "bad", o["notes"]
    return "fail", "bad", [n for n in o["notes"] if "HARNESS:" not in n["msg"]]


def notes_html(notes):
    return "".join(f"<pre>{E(n['at'])}  {E(n['msg'])}</pre>" for n in notes)


def evid_html(items):
    out = ""
    for e in items:
        out += f"<p class=note>{E(e['caption'])}</p>"
        out += f'<img alt="{E(e["caption"])}" src="{E(e["image"])}">' if "image" in e else f"<pre>{E(e['text'])}</pre>"
    return out


def later_text(sid, n, rounds, now):
    if now == "PASS":
        for lr in rounds:
            if lr["round"] > n and sid in lr["_after"] and lr["_after"][sid]["status"] != "PASS":
                return f"Regressed in round {lr['round']}: {STATUS[lr['_after'][sid]['status']][0].lower()}"
        last = [lr["round"] for lr in rounds if lr["round"] > n and sid in lr["_after"]]
        return f"Still passing in round {last[-1]}" if last else "No later round yet"
    for lr in rounds:
        if lr["round"] <= n or sid not in lr["_after"]:
            continue
        st = lr["_after"][sid]["status"]
        fixed_by = [b["id"] for b in lr.get("bugs", []) if sid in b.get("scenarios", []) and b.get("status") == "fixed"]
        if st == "PASS":
            return f"Fixed in round {lr['round']}" + (f" ({', '.join(fixed_by)})" if fixed_by else "")
    later = [lr for lr in rounds if lr["round"] > n and sid in lr["_after"]]
    if later:
        return f"Still {STATUS[later[-1]['_after'][sid]['status']][0].lower()} in round {later[-1]['round']}"
    return "No later round yet"


def render_round(r, rounds, prev):
    n, sc, after, before = r["round"], r["scenarios"], r["_after"], r["_before"]
    bugs = r.get("bugs", [])
    bug_of = {s: b for b in bugs for s in b.get("scenarios", [])}
    crit, cap = r["_crit"], r["_cap"]
    h = f"<h1>{E(r['app'])}: QA round {n}</h1>"
    h += f"<p class=sub>{E(r['date'])} · {E(r.get('build', ''))}" + (f" · {E(r['scope'])}" if r.get("scope") else "") + "</p>"
    rec_label, _ = RECS[r["recommendation"]]
    h += "<div class=verdict>"
    for k, lab in (("before", "Before this round"), ("after", "After this round")):
        h += f"<div class=card><div class=k>{lab}</div><div class=v>{E(LEVEL_LABEL[r[k]['judgement']])}</div><div>{E(r[k].get('why', ''))}</div></div>"
    area = f" ({r['backToDev']})" if r["recommendation"] == "back-to-dev" and r.get("backToDev") else ""
    h += f"<div class=card><div class=k>Recommendation</div><div class=v>{E(rec_label + area)}</div><div>{E(r.get('recommendationWhy', ''))}</div></div></div>"
    h += f"<p class=note>Highest judgement the results allow: <b>{E(LEVEL_LABEL[cap])}</b>."
    if r.get("capOverride"):
        h += f" <span class=bad>Lead judged above it: {E(r['capOverride'])}</span>"
    h += "</p>"

    # counts before / after
    cb, ca = Counter(o["status"] for o in before.values()), Counter(o["status"] for o in after.values())
    h += "<h2>Results</h2><table><tr><th>Outcome</th><th>Before</th><th>After</th></tr>"
    for st in ("PASS", "XFAIL", "DECISION", "FAIL", "BROKEN", "XPASS", "FLAKY", "NORESULT", "SKIP", "DEFERRED", "NOTINPLAN"):
        if cb[st] or ca[st]:
            h += f"<tr><td>{badge(st)}</td><td>{cb[st]}</td><td>{ca[st]}</td></tr>"
    built = sum(1 for o in after.values() if o["status"] != "DEFERRED")
    h += f"</table><p class=note>{ca['PASS']}/{built} built scenarios pass after the round, over {len(r['after']['runs'])} run(s): "
    h += ", ".join(E(x["file"]) for x in r["after"]["runs"]) + ". Before: " + ", ".join(E(x["file"]) for x in r["before"]["runs"]) + "."
    h += "</p>"

    h += "<h2>Exit criteria</h2><table><tr><th>Criterion</th><th>Met</th><th>Open items</th></tr>"
    for name, items in crit:
        h += f"<tr><td>{E(name)}</td><td>{'<span class=ok>yes</span>' if not items else '<span class=bad>no</span>'}</td><td>{E(', '.join(items))}</td></tr>"
    h += "</table>"

    # tests
    h += "<h2>Tests</h2><p class=note>Problems first. Open a row for the steps (from the test plan), evidence, bug, root cause and fix.</p>"
    order = sorted(sc, key=lambda i: (STATUS[after[i]["status"]][2], i))
    for sid in order:
        s, o, ob, bug = sc[sid], after[sid], before.get(sid), bug_of.get(sid)
        bst = ob["status"] if ob else "NOTINPLAN"
        delta = f"{STATUS[bst][0]} → {STATUS[o['status']][0]}" if bst != o["status"] else "unchanged"
        h += f"<details><summary>{badge(o['status'], flaky_text(o))} <span class=id>{E(sid)}</span> <span class=muted>{E(s['priority'])}</span> {E(s['title'])}"
        c = comment(sid, s, o, ob, bug)
        h += (f" <span class=note>— {E(c)}</span>" if c else "") + "</summary>"
        h += f"<p class=note>Plan label {E(s['label'])} · layer {E(s['layer'])} · {E(s['area'])} · before → after: {E(delta)}"
        if o["status"] != "PASS" or bug:
            h += f" · later rounds: {E(later_text(sid, n, rounds, o["status"]))}"
        h += f" · per run: {E(' '.join(g or '-' for g in o['per_run']))}</p>"
        ev = r.get("evidence", {}).get(sid, [])
        h += "<b>Steps</b>"
        for step in s["steps"]:
            res, cls, ns = step_result(step, o)
            sev = [e for e in ev if e.get("step") and step["key"].startswith(e["step"])]
            h += f"<details><summary><b>{E(step['key'])}:</b> {E(step['text'][:160])}{'…' if len(step['text']) > 160 else ''} — <span class={cls}>{E(res)}</span></summary>"
            h += (f"<p>{E(step['text'])}</p>" if len(step["text"]) > 160 else "") + notes_html(ns) + evid_html(sev)
            if not ns and not sev:
                h += "<p class=note>No evidence recorded for this step.</p>"
            h += "</details>"
        if not s["steps"]:
            h += "<p class=note>The plan has no Given/When/Then for this scenario.</p>"
        rest = [e for e in ev if not e.get("step")]
        if rest or o["notes"]:
            h += "<b>Evidence</b>" + notes_html([x for x in o["notes"] if not s["steps"]]) + evid_html(rest)
        for d in s["details"]:
            h += f"<p><b>{E(d['key'])}:</b> {E(d['text'])}</p>"
        if bug:
            h += (f"<p><b>Bug {E(bug['id'])}</b> ({E(bug.get('severity', s['priority']))}, {E(bug.get('category', 'product'))}): {E(bug.get('title', ''))}"
                  f" · status: <b>{E(bug['state'])}</b>" + (f" · ticket: {link(bug['ticket'])}" if bug.get("ticket") else " · no ticket") + "</p>")
            h += f"<p><b>Root cause:</b> {E(bug.get('rootCause', '—'))}</p><p><b>Fix:</b> {E(bug.get('fix', 'not fixed yet'))}"
            if bug.get("commits"):
                h += " · commits " + ", ".join(f"<code>{E(c)}</code>" for c in bug["commits"])
            h += (f" · review: {E(bug['review'])}" if bug.get("review") else "") + "</p>"
        h += "</details>"

    if bugs:
        h += "<h2>Bugs this round</h2><table><tr><th>Bug</th><th>Sev.</th><th>Title</th><th>Scenarios</th><th>Status</th><th>Root cause</th><th>Fix</th><th>Ticket</th></tr>"
        for b in bugs:
            h += (f"<tr><td>{E(b['id'])}</td><td>{E(b.get('severity', ''))}</td><td>{E(b.get('title', ''))}</td><td>{E(', '.join(b.get('scenarios', [])))}</td>"
                  f"<td>{E(b['state'])}</td><td>{E(b.get('rootCause', ''))}</td><td>{E(b.get('fix', ''))} {' '.join('<code>' + E(c) + '</code>' for c in b.get('commits', []))}</td>"
                  f"<td>{link(b['ticket']) if b.get('ticket') else '—'}</td></tr>")
        h += "</table>"
    if r.get("decisions"):
        h += "<h2>Product decisions</h2><table><tr><th>PD</th><th>Question</th><th>Default the tests assert</th><th>Status</th><th>Scenarios</th></tr>"
        for d in r["decisions"]:
            h += f"<tr><td>{E(d.get('id', ''))}</td><td>{E(d.get('question', ''))}</td><td>{E(d.get('default', ''))}</td><td>{E(d.get('status', ''))}</td><td>{E(', '.join(d.get('scenarios', [])))}</td></tr>"
        h += "</table>"

    # variances against the previous round's plan
    h += "<h2>Changes to the plan</h2><ul>"
    if prev:
        added = sorted(set(sc) - set(prev["scenarios"]))
        dropped = sorted(set(prev["scenarios"]) - set(sc))
        h += f"<li>Added since round {prev['round']}: {E(', '.join(added) or 'none')}</li><li>Removed: {E(', '.join(dropped) or 'none')}</li>"
    else:
        h += "<li>First round: the whole plan is new.</li>"
    for st, lab in (("DEFERRED", "Deferred (no test yet)"), ("SKIP", "Skipped")):
        ids = [i for i, o in after.items() if o["status"] == st]
        h += f"<li>{lab}: {E(', '.join(ids) or 'none')}</li>"
    h += "</ul>"
    for key, title in (("risks", "Residual risks"), ("notCovered", "Not covered"), ("manualChecks", "Manual checks for the owner")):
        if r.get(key):
            h += f"<h2>{title}</h2><ul>" + "".join(f"<li>{E(x)}</li>" for x in r[key]) + "</ul>"
    h += ("<p class=note>Step results are derived from the test outcome: the helpers record one result per test and its "
          "failure messages, not a result per step (Given/When steps show \"ran\"). Generated by padina-qa qa-report.py. "
          f"<a href=\"index.html\">All rounds</a></p>")
    return page(f"{r['app']} QA round {n}", h)


def render_index(rounds):
    app = rounds[-1]["app"]
    h = f"<h1>{E(app)}: QA rounds</h1><p class=sub>{len(rounds)} round(s). Each round page is generated from its frozen record; this index is rebuilt every round.</p>"
    h += "<h2>Rounds</h2><table><tr><th>Round</th><th>Date</th><th>Build</th><th>Pass</th><th>Known bugs</th><th>Open decisions</th><th>Red</th><th>Before → after</th><th>Recommendation</th></tr>"
    for r in rounds:
        c = Counter(o["status"] for o in r["_after"].values())
        built = sum(1 for o in r["_after"].values() if o["status"] != "DEFERRED")
        red = sum(c[s] for s in RED)
        h += (f"<tr><td><a href=\"round-{r['round']:02d}.html\">Round {r['round']}</a></td><td>{E(r['date'])}</td><td>{E(r.get('build', ''))}</td>"
              f"<td>{c['PASS']}/{built}</td><td>{c['XFAIL']}</td><td>{c['DECISION']}</td><td class={'bad' if red else 'ok'}>{red}</td>"
              f"<td>{E(LEVEL_LABEL[r['before']['judgement']])} → <b>{E(LEVEL_LABEL[r['after']['judgement']])}</b></td><td>{E(RECS[r['recommendation']][0])}</td></tr>")
    h += "</table>"
    ids = sorted({i for r in rounds for i in r["scenarios"]})
    h += "<h2>Scenario history</h2><table><tr><th>Scenario</th><th>Title (latest)</th>" + "".join(f"<th>R{r['round']}</th>" for r in rounds) + "</tr>"
    for i in ids:
        title = next(r["scenarios"][i]["title"] for r in reversed(rounds) if i in r["scenarios"])
        h += f"<tr><td><code>{E(i)}</code></td><td>{E(title)}</td>"
        for r in rounds:
            h += f"<td>{badge(r['_after'][i]['status']) if i in r['_after'] else '<span class=muted>—</span>'}</td>"
        h += "</tr>"
    h += "</table>"
    allbugs = {}
    for r in rounds:
        for b in r.get("bugs", []):
            e = allbugs.setdefault(b["id"], {"bug": b, "found": r["round"], "states": {}})
            e["bug"] = b
            e["states"][r["round"]] = b["state"]
    if allbugs:
        h += "<h2>Bugs across rounds</h2><table><tr><th>Bug</th><th>Title</th><th>Scenarios</th><th>First seen</th>" + "".join(f"<th>R{r['round']}</th>" for r in rounds) + "<th>Ticket</th></tr>"
        for bid, e in allbugs.items():
            b = e["bug"]
            h += f"<tr><td>{E(bid)}</td><td>{E(b.get('title', ''))}</td><td>{E(', '.join(b.get('scenarios', [])))}</td><td>R{e['found']}</td>"
            h += "".join(f"<td>{E(e['states'].get(r['round'], '—'))}</td>" for r in rounds)
            h += f"<td>{link(b['ticket']) if b.get('ticket') else '—'}</td></tr>"
        h += "</table>"
    return page(f"{app} QA rounds", h)


def check_private(path, text):
    for rx, _ in PRIVACY:
        m = rx.search(re.sub(r'src="data:[^"]+"', "", text))
        if m:
            die(f"{path}: private-looking text left after scrubbing: {m.group(0)[:30]}")


def main():
    a = sys.argv[1:]
    if len(a) != 3 or a[1] != "--history":
        die("usage: qa-report.py <round.json> --history <dir>")
    hist = a[2]
    new = freeze(a[0])
    rounds = [json.load(open(f, encoding="utf-8")) for f in glob.glob(os.path.join(hist, "round-*.json"))]
    rounds = sorted([r for r in rounds if int(r["round"]) != int(new["round"])] + [new], key=lambda r: int(r["round"]))
    for r in rounds:
        r["round"] = int(r["round"])
        r["_before"], r["_after"] = side(r, "before"), side(r, "after")
        for b in r.get("bugs", []):
            b["state"] = bug_state(b, r["_after"], len(r["after"]["runs"]))
        r["_crit"], r["_cap"] = assess(r, r["_after"], r.get("bugs", []))
        _, bcap = assess(r, r["_before"], [])
        for k, c in (("after", r["_cap"]), ("before", bcap)):
            if LEVELS.index(r[k]["judgement"]) > LEVELS.index(c) and not r.get("capOverride"):
                die(f"round {r['round']}: {k} judgement '{r[k]['judgement']}' is above what the results allow ('{c}'); lower it or set capOverride with the reason")
        need = RECS[r["recommendation"]][1]
        if need and LEVELS.index(r["after"]["judgement"]) < LEVELS.index(need):
            die(f"round {r['round']}: recommendation '{r['recommendation']}' needs an after judgement of at least '{need}'")
    # Validated: only now freeze the new record (a refused round leaves nothing behind).
    os.makedirs(hist, exist_ok=True)
    keep = json.loads(json.dumps({k: v for k, v in new.items() if not k.startswith("_")}))
    for b in keep.get("bugs", []):
        b.pop("state", None)
    json.dump(keep, open(os.path.join(hist, f"round-{int(new['round']):02d}.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    written = []
    for idx, r in enumerate(rounds):
        out = os.path.join(hist, f"round-{r['round']:02d}.html")
        text = render_round(r, rounds, rounds[idx - 1] if idx else None)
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
