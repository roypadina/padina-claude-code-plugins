#!/usr/bin/env python3
"""Self-test of win-release: a made-up app, a throwaway key, a fake GitHub. Needs git, openssl@3 and Sparkle's sign_update.
Reads no Keychain and no network. Usage: scripts/win-release-selftest.py"""
import base64, hashlib, importlib.machinery, importlib.util, json, os, pathlib, shutil, signal, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
loader = importlib.machinery.SourceFileLoader("win_release", str(here / "win-release"))
wr = importlib.util.module_from_spec(importlib.util.spec_from_loader("win_release", loader))
loader.exec_module(wr)

REPO = "roypadina/Harbor-Windows"
FEED_ADDRESS = f"https://github.com/{REPO}/releases/latest/download/appcast.xml"
SETUP = "Harbor-Setup.exe"


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
                          check=True, capture_output=True, text=True).stdout.strip()


class FakeGitHub(wr.GitHub):
    """Keeps releases in a folder, and what was asked for in a list."""
    def __init__(self, slug, root):
        self.slug, self.root, self.calls, self.releases, self.spoil, self.waited = slug, root, [], {}, None, []

    def read(self, *args, **more):
        self.calls.append(args)
        if args[:2] == ("release", "download"):
            for f in (self.root / args[2]).iterdir():
                shutil.copy(f, args[4])
            return ""
        if args[:2] == ("release", "create"):
            folder = self.root / args[2]; folder.mkdir()
            for f in args[args.index("--notes-file") + 2:]:
                shutil.copy(f, folder)
            if self.spoil:
                self.spoil(folder)
            self.releases[args[2]] = "draft"
            return ""
        if args[:2] == ("release", "edit"):
            self.releases[args[2]] = "draft" if "--draft=true" in args else "live"
            return ""
        if args[:2] == ("workflow", "run"):
            if self.starts: self.runs.insert(0, self.starts)
            return ""
        raise AssertionError(args)

    runs, artifacts, starts = [], {}, None

    def api(self, path):
        if path.startswith("releases"):
            return [{"tag_name": t, "draft": how == "draft", "prerelease": False, "assets": [{"name": wr.FEED}] if how != "old" else []}
                    for t, how in self.releases.items()]
        if path.endswith("/artifacts"):
            return {"artifacts": [{"name": self.artifacts.get(int(path.split("/")[2]), "windows-release"), "expired": int(path.split("/")[2]) in self.expired}]}
        if path.startswith("actions/runs/"):
            self.waited.append(int(path.split("/")[-1]))
            if self.lost:
                self.lost -= 1
                raise wr.Refused("read: operation timed out")
            for r in self.runs: r["status"] = "completed"
            return {"status": "completed"}
        return {"workflow_runs": [dict(r) for r in self.runs]}

    expired, lost = (), 0


class WinRelease(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = pathlib.Path(tempfile.mkdtemp())
        cls.public = {}
        openssl = wr.tool("OPENSSL", ["/opt/homebrew/opt/openssl@3/bin/openssl"])
        for name in "right", "wrong":
            der = subprocess.run([openssl, "genpkey", "-algorithm", "ed25519", "-outform", "DER"], check=True, capture_output=True).stdout
            pub = subprocess.run([openssl, "pkey", "-inform", "DER", "-pubout", "-outform", "DER"], input=der, check=True, capture_output=True).stdout
            (cls.keys / name).write_text(base64.b64encode(der[-32:]).decode())
            cls.public[name] = base64.b64encode(pub[-32:]).decode()

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.keys)

    def setUp(self):
        self.addCleanup(lambda real=wr.time.sleep: setattr(wr.time, "sleep", real)); wr.time.sleep = lambda s: None
        self.root = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.repo = self.root / "Harbor-Windows"
        git(self.root, "init", "-q", "-b", "main", str(self.repo))
        self.remote = self.root / "github" / f"{REPO}.git"
        git(self.root, "init", "-q", "--bare", "-b", "main", str(self.remote))
        git(self.repo, "remote", "add", "origin", str(self.remote))
        self.write("setup.iss", '#define AppName "Harbor"\n#define AppSlug "harbor-windows"\n#define AppFolder "Harbor"\n#define AppId "{A}"\n'
                   f'#define RepoUrl "https://github.com/{REPO}"\n#include "external\\padina.iss"\n')
        self.version("1.2.0")
        self.write("CHANGELOG.md", "# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-12-28\n### Added\n- **Boats** keep their [place](https://example.com) & <name>.\n\n## [1.1.0]\n- Old.\n")
        git(self.repo, "add", "."); git(self.repo, "commit", "-qm", "x")
        self.live = {}
        self.fetch, wr.fetch = wr.fetch, lambda address: self.live.get(address)
        self.addCleanup(lambda: setattr(wr, "fetch", self.fetch))
        self.github = FakeGitHub(REPO, self.root / "hub"); (self.root / "hub").mkdir()
        self.folder = self.root / "work"; self.folder.mkdir()

    def write(self, name, text):
        (self.repo / name).parent.mkdir(parents=True, exist_ok=True)
        (self.repo / name).write_text(text)

    def version(self, version):
        self.write("Directory.Build.props", f"<Project><PropertyGroup><Version>{version}</Version></PropertyGroup></Project>")

    def app(self):
        for f in ["setup.iss"]:
            git(self.repo, "add", f)
        return wr.read_app(self.repo, sample=False)

    def built(self, **other):
        """What CI leaves: a setup and build.json."""
        setup = b"MZ" + os.urandom(3000)
        (self.folder / SETUP).write_bytes(setup)
        data = {"repo": REPO, "commit": "c" * 40, "slug": "harbor-windows", "version": "1.2.0", "file": SETUP, "length": len(setup),
                "sha256": hashlib.sha256(setup).hexdigest(), "key": self.public["right"], "feed": FEED_ADDRESS} | other
        (self.folder / "build.json").write_text(json.dumps(data))
        return data

    def release(self, key="right"):
        app, built = self.app(), self.built()
        wr.check_build(app, "c" * 40, self.folder, self.public["right"])
        notes = wr.changelog(self.repo, "1.2.0")
        signature = wr.sign(self.folder / SETUP, None, self.keys / key)
        (self.folder / wr.FEED).write_text(wr.make_feed(app, built, signature, notes, wr.history(self.repo, "1.2.0")))
        (self.folder / wr.SIGNATURE).write_text(wr.sign(self.folder / wr.FEED, None, self.keys / key))
        return app

    def check(self):
        return wr.verify(self.folder, REPO, self.public["right"], "harbor-windows", "1.2.0")

    def refused(self, words, action, *args):
        with self.assertRaises(wr.Refused) as caught:
            action(*args)
        self.assertIn(words, str(caught.exception))

    # ----- the repo -----
    def test_only_windows_repos(self):
        for slug in "roypadina/Harbor", "roypadina/homebrew-tap", "roypadina/PadinaDesignSystem", "someone/Harbor-Windows":
            git(self.repo, "remote", "set-url", "origin", f"github-padina:{slug}.git")
            self.refused("not a Windows app's repo", self.app)
            self.refused("nothing is written there", FakeGitHub(slug, self.root).write, "release", "create", "v1")
        git(self.repo, "remote", "set-url", "origin", str(self.remote))
        self.assertEqual("harbor-windows", self.app()["slug"])
        self.write("Package.swift", "")
        self.refused("Mac project", self.app)

    def test_setup_script_must_fit_the_repo(self):
        text = (self.repo / "setup.iss").read_text()
        self.write("setup.iss", text.replace("harbor-windows", "harbor"))
        self.refused("no -windows ending", self.app)
        self.write("setup.iss", text.replace(REPO, "roypadina/Harbor"))
        self.refused("not this repo", self.app)

    def test_versions_with_an_ending(self):
        for bad in "1.2.0-beta", "1.2", "v1.2.0", "1.2.0+4":
            self.version(bad)
            self.refused("could never update again", self.app)

    def test_the_feed_has_the_news_of_every_version(self):
        self.release()
        item = wr.ET.parse(self.folder / wr.FEED).find("channel/item")
        words = item.find(f"{{{wr.KIT}}}changelog").text
        self.assertTrue(words.startswith("## [1.2.0] - 2026-12-28") and words.endswith("## [1.1.0]\n- Old."), words)
        self.assertIn("(https://example.com) & <name>", words)
        self.assertNotIn("Old", item.find("description").text)
        self.assertEqual("", wr.history(self.repo, "1.3.0"))
        self.assertNotIn("1.1.0", wr.history(self.repo, "1.2.0", limit=len(words.encode())))
        self.assertNotIn("changelog", wr.make_feed(self.app(), {"file": SETUP, "length": 1}, "x", "- a"))

    def test_the_support_card_is_never_announced(self):
        self.write("CHANGELOG.md", "## [1.2.0]\n- The support card waits.\n")
        self.refused("never announced", wr.changelog, self.repo, "1.2.0")
        self.refused("no text for 1.3.0", wr.changelog, self.repo, "1.3.0")

    # ----- what is live -----
    def test_a_dry_run_before_the_version_has_its_text(self):
        log = self.repo / "CHANGELOG.md"; log.write_text("# Changelog\n\n## [Unreleased]\n\n### Added\n- Boats.\n\n## [1.1.0]\n- Old.\n")
        with self.assertRaisesRegex(wr.Refused, "no text for 1.2.0"): wr.changelog(self.repo, "1.2.0")
        self.assertEqual("### Added\n- Boats.", wr.changelog(self.repo, "1.2.0", dry=True))
        self.assertEqual("- Old.", wr.changelog(self.repo, "1.1.0", dry=True))

    def test_older_than_the_live_feed(self):
        app = self.app()
        self.assertIsNone(wr.check_newer(app, self.github))
        for live, fine in ("1.1.9", True), ("1.2.0", False), ("1.10.0", False), ("1.2.0.1", False):
            self.live[FEED_ADDRESS] = wr.make_feed(app | {"version": live}, {"file": SETUP, "length": 1}, "x", "- a").encode()
            self.github.releases = {f"v{live}": "live"} if fine else {}
            if not fine: self.github.releases = {f"v{live}": "live", "v0.1.0": "old"}
            if fine: self.assertEqual(live, wr.check_newer(app, self.github))
            else: self.refused("not above the live feed", wr.check_newer, app, self.github)
        # The public address can be late: then nobody knows, and nothing is published.
        self.live[FEED_ADDRESS] = wr.make_feed(app | {"version": "1.1.0"}, {"file": SETUP, "length": 1}, "x", "- a").encode()
        self.github.releases = {"v1.1.0": "live", "v1.3.0": "live"}
        self.refused("GitHub's releases say 1.3.0", wr.check_newer, app, self.github)
        self.live.clear()
        self.refused("says nothing", wr.check_newer, app, self.github)
        self.github.releases = {"v1.2.0": "draft"}
        self.refused("is there already", wr.check_newer, app, self.github)
        self.github.releases = {"v1.3.0": "old"}
        self.refused("is newer", wr.check_newer, app, self.github)
        self.github.releases = {"v0.9.0": "old"}
        self.assertIsNone(wr.check_newer(app, self.github))
        git(self.repo, "tag", "v1.2.0"); git(self.repo, "push", "-q", "origin", "v1.2.0")
        self.refused("is there without a release", wr.check_newer, app, self.github)

    # ----- the build -----
    def test_a_build_of_something_else(self):
        app = self.app()
        for field, value in ("repo", "roypadina/Harbor"), ("commit", "d" * 40), ("version", "1.1.0"), ("key", self.public["wrong"]), \
                ("feed", "http://127.0.0.1:1/appcast.xml"), ("slug", "other-windows"):
            self.built(**{field: value})
            self.refused(f"built with {field}", wr.check_build, app, "c" * 40, self.folder, self.public["right"])
        self.built(version="1.2.0+" + "d" * 40)
        self.refused("built with version", wr.check_build, app, "c" * 40, self.folder, self.public["right"])
        self.built(version="1.2.0+" + "c" * 40)
        wr.check_build(app, "c" * 40, self.folder, self.public["right"])
        self.built(file="My Harbor-Setup.exe")
        self.refused("without spaces", wr.check_build, app, "c" * 40, self.folder, self.public["right"])
        self.built()
        (self.folder / SETUP).write_bytes(b"MZ other")
        self.refused("was changed", wr.check_build, app, "c" * 40, self.folder, self.public["right"])

    def test_which_build_is_taken(self):
        self.write(".github/workflows/ci.yml", "uses: ./x/windows-app.yml\n"); app = self.app()
        def one(id_, how="success", status="completed", sha="c" * 40): return {"id": id_, "conclusion": how, "status": status, "head_sha": sha}
        self.github.runs, self.github.expired, self.github.artifacts = [one(5, "failure"), one(4), one(3), one(2)], (4,), {3: "windows-setup"}
        self.assertEqual(2, wr.build(app, "c" * 40, self.github))          # 5 failed, 4's setup is gone, 3 was no release build
        self.github.runs = [one(6, status="in_progress")]
        self.assertEqual(6, wr.build(app, "c" * 40, self.github))
        self.github.runs, self.github.starts = [one(4)], one(7)
        self.assertEqual(7, wr.build(app, "c" * 40, self.github))
        self.github.runs, self.github.starts = [one(4)], one(8, "failure")
        self.refused("failed, or left no setup", wr.build, app, "c" * 40, self.github)

    # ----- signatures -----
    def test_a_good_release(self):
        self.release()
        self.assertEqual("1.2.0", self.check()["version"])
        self.assertIn("• Boats keep their place & <name>.", (self.folder / wr.FEED).read_text())

    def test_unsigned_or_changed_files(self):
        self.release(); feed, signature, setup = ((self.folder / f) for f in (wr.FEED, wr.SIGNATURE, SETUP))
        good = [f.read_bytes() for f in (feed, signature, setup)]
        def again():
            for f, data in zip((feed, signature, setup), good): f.write_bytes(data)
        def sign_feed(text):
            feed.write_text(text); signature.write_text(wr.sign(feed, None, self.keys / "right"))
        body = bytearray(good[2]); body[100] ^= 1; setup.write_bytes(body)
        self.refused("changed after signing", self.check); again()
        setup.write_bytes(good[2] + b"0"); self.refused("another size", self.check); again()
        setup.write_bytes(b"PK" + good[2][2:]); self.refused("no Windows program", self.check); again()
        feed.write_bytes(good[0].replace(b"1.2.0", b"1.3.0")); self.refused("feed is not signed", self.check); again()
        signature.write_text(""); self.refused("feed is not signed", self.check); again()
        signature.unlink(); self.refused("missing", self.check); again()
        text = good[0].decode()
        import re
        sign_feed(re.sub(r' sparkle:edSignature="[^"]+"', "", text)); self.refused("unsigned", self.check)
        sign_feed(text.replace("Harbor-Windows/releases", "Harbor/releases")); self.refused("not in this release", self.check)
        sign_feed(text.replace('kit:app="harbor-windows"', 'kit:app="harbor"')); self.refused("is for 'harbor'", self.check)
        sign_feed(text.replace("length=", 'sparkle:os="macos" length=')); self.refused("names a system", self.check)
        sign_feed(text.replace("<title>1.2.0</title>", "<sparkle:version>9.0.0</sparkle:version>")); self.refused("second version", self.check)
        sign_feed(text.replace("<channel>", "<!--" + "x" * 2_100_000 + "--><channel>")); self.refused("over 2 MB", self.check)
        self.assertFalse(wr.is_version("1.2.2147483648")); self.assertFalse(wr.is_version("1.2.٣")); self.assertFalse(wr.is_version("1.2.0\n"))
        again(); self.check()

    def test_another_key(self):
        self.release(key="wrong")
        self.refused("not signed with this key", self.check)

    # ----- publishing -----
    def publish(self, app):
        notes = self.folder / "notes.md"; notes.write_text("SHA-256: x\n")
        wr.publish(app, "c" * 40, self.folder, notes, self.check(), self.public["right"], True, self.github, wr.digest(self.folder, SETUP))

    def test_publishing(self):
        app = self.release()
        self.live = type("Live", (dict,), {"get": lambda me, a: (self.folder / a.split("/")[-1]).read_bytes() if self.github.releases.get("v1.2.0") == "live" else None})()
        self.publish(app)
        self.assertEqual({"v1.2.0": "live"}, self.github.releases)
        create, edit = [c for c in self.github.calls if c[1] in ("create", "edit")]
        self.assertIn("--draft", create); self.assertIn("Harbor 1.2.0 (Beta)", create)
        self.assertIn("--prerelease=false", edit)
        self.assertNotIn("cask", str(self.github.calls).lower())

    def test_a_spoiled_upload_stays_a_draft(self):
        app = self.release()
        self.github.spoil = lambda folder: (folder / SETUP).write_bytes(b"MZ")
        self.refused("another size", self.publish, app)
        self.assertEqual({"v1.2.0": "draft"}, self.github.releases)

    def test_a_release_that_came_first(self):
        app = self.release()
        self.github.spoil = lambda folder: self.github.releases.update({"v1.2.1": "live"}) or self.live.update({FEED_ADDRESS: wr.make_feed(app | {"version": "1.2.1"}, {"file": SETUP, "length": 1}, "x", "- a").encode()})
        self.refused("went live meanwhile", self.publish, app)
        self.assertEqual("draft", self.github.releases["v1.2.0"])

    def test_a_release_is_taken_back(self):
        app = self.release()
        self.refused("there is no release v1.2.0", wr.take_back, app, "1.2.0", self.github)
        feed = (self.folder / wr.FEED).read_bytes()
        older = wr.make_feed(app | {"version": "1.1.0"}, {"file": SETUP, "length": 1}, "x", "- a").encode()
        self.github.releases = {"v1.1.0": "live", "v1.2.0": "live"}
        self.live = type("Live", (dict,), {"get": lambda me, a: feed if self.github.releases["v1.2.0"] == "live" else older})()
        for _ in range(2):  # a second try after a stop takes nothing else
            wr.take_back(app, "1.2.0", self.github)
            self.assertEqual({"v1.1.0": "live", "v1.2.0": "draft"}, self.github.releases)
        # A broken feed is a reason to take a release back, not one to refuse it.
        self.github.releases["v1.2.0"] = "live"
        self.live = type("Live", (dict,), {"get": lambda me, a: b"<broken" if self.github.releases["v1.2.0"] == "live" else None})()
        wr.take_back(app, "1.2.0", self.github)
        self.assertEqual("draft", self.github.releases["v1.2.0"])

    def test_other_files_than_the_proved_ones(self):
        app = self.release()
        proved = wr.digest(self.folder, SETUP)
        (self.folder / wr.SIGNATURE).write_text((self.folder / wr.SIGNATURE).read_text() + "\n")
        self.refused("not the proved ones", wr.publish, app, "c" * 40, self.folder, self.folder / wr.FEED, self.check(), self.public["right"], True, self.github, proved)
        self.assertEqual({"v1.2.0": "draft"}, self.github.releases)

    def test_the_try_on_windows(self):
        app = self.release()
        title = f"{REPO} 1.2.0 before it is public"
        self.addCleanup(lambda real=wr.secrets.token_hex: setattr(wr.secrets, "token_hex", real)); wr.secrets.token_hex = lambda n: "abcd"
        for conclusion in "success", "failure":
            kit = FakeGitHub(wr.KIT_REPO, self.root)
            # An older try, and another one of the same version that starts in the same moment, are not this one.
            kit.runs = [{"id": n, "display_title": f"{title} {mark}", "conclusion": "success", "status": "completed"} for n, mark in ((1, "1234"), (2, "5678"))]
            kit.starts = {"id": 3, "display_title": f"{title} abcd", "conclusion": conclusion, "status": "queued"}
            try_it = lambda: wr.trial(app, "c" * 40, self.public["right"], kit, self.folder, 77)
            try_it() if conclusion == "success" else self.refused("the test of the release failed", try_it)
            started = next(c for c in kit.calls if c[0] == "workflow")
            self.assertIn("build=77", started)
            self.assertIn("feed=" + base64.b64encode((self.folder / wr.FEED).read_bytes()).decode(), started)
            self.assertEqual([3], kit.waited)
        kit.lost, kit.waited = 9, []
        wr.wait_for(kit, 3)
        self.assertEqual(10, len(kit.waited))
        kit.lost = 10
        self.refused("timed out", wr.wait_for, kit, 3)

    # ----- the key's backup: a fake bw and a fake Keychain, everything they are told is logged. No real clipboard -----
    def backup_tools(self, spoil="", key="right", breaks=False, login="", before="unauthenticated"):
        bin_ = self.root / "bin"; bin_.mkdir(exist_ok=True)
        (bin_ / "security").write_text(f'#!/bin/sh\necho "security $*" >> "{self.root}/log"\ncat "{self.keys}/{key}"\n')
        (bin_ / "bw").write_text(f'''#!{sys.executable}
import base64, json, os, pathlib, sys, time
root = pathlib.Path("{self.root}"); store = root / "vault.json"; a = sys.argv[1:]
own = pathlib.Path(os.environ.get("BITWARDENCLI_APPDATA_DIR") or sys.exit("the normal sign-in was used"))
if own.stat().st_mode & 0o777 != 0o700: sys.exit("others can read the folder")
if any(k in os.environ for k in ("BW_PASSWORD", "BW_CLIENTID")) or os.environ.get("BW_SESSION", "a-session") != "a-session": sys.exit("a setting of the other account came along")
open(root / "log", "a").write("bw " + " ".join(a) + "\\n"); open(root / "folders", "a").write(str(own) + "\\n")
signed_in = own / "data.json"
if a[0] == "status": print(json.dumps({{"status": "unlocked", "userEmail": "me@example.com"}} if signed_in.exists() else {{"status": "{before}"}}))
if a[0] == "login":
    if "{login}" == "wait": print("waiting", file=sys.stderr, flush=True); signed_in.write_text("half a sign-in"); time.sleep(20)
    if "{login}": sys.exit("{login}")
    signed_in.write_text("a sign-in"); print("a-session")
if a[0] == "logout": signed_in.unlink()
if a[0] == "list": print("[" + (store.read_text() if store.exists() else "") + "]")
if a[0] == "create":
    item = json.loads(base64.b64decode(sys.stdin.read())) | {{"id": "1"}}
    if {breaks}: sys.exit("bad item: " + json.dumps(item))
    if {bool(spoil)}: item["fields"][0]["value"] = "cut"
    store.write_text(json.dumps(item)); print(json.dumps(item))
if a[0] == "get": print(store.read_text())
''')
        sign = bin_ / "sign_update"; sign.write_text(f'#!/bin/sh\necho "sign $*" >> "{self.root}/log"\n')
        for f in bin_.iterdir(): f.chmod(0o755)
        self.key_file = self.root / "key.json"
        self.key_file.write_text(json.dumps({"account": "padina-windows", "publicKey": self.public["right"], "savedInBitwarden": False}))
        return os.environ | {"PATH": f"{bin_}:{os.environ['PATH']}", "WIN_KEY_FILE": str(self.key_file), "WIN_KEY_TEST": "1", "SIGN_UPDATE": str(sign),
                             "WIN_KEY_PASTEBOARD": self.root.name, "BW_SESSION": "the other account's", "BW_PASSWORD": "x", "BW_CLIENTID": "x"}

    def backup(self, answers="\ny\n", **how):
        done = subprocess.run([str(here / "win-key-backup")], capture_output=True, text=True, input=answers, env=self.backup_tools(**how))
        self.no_traces(done.stdout + done.stderr)
        return done

    def no_traces(self, shown):
        for folder in (self.root / "folders").read_text().split(): self.assertFalse(os.path.exists(folder), "the sign-in stayed on disk")
        self.assertNotIn((self.keys / "right").read_text().strip(), shown + self.log())

    def saved(self): return json.loads(self.key_file.read_text())["savedInBitwarden"]
    def log(self): return (self.root / "log").read_text()

    def test_the_key_is_saved_and_never_shown(self):
        for again in False, True:
            done = self.backup()
            self.assertEqual("", done.stderr); self.assertIn("read back and compared", done.stdout); self.assertIn("Signed in as me@example.com", done.stdout)
            self.assertTrue(self.saved())
        secret, log = (self.keys / "right").read_text().strip(), self.log()
        for text in done.stdout, log, self.key_file.read_text(): self.assertNotIn(secret, text)
        self.assertEqual(secret, json.loads((self.root / "vault.json").read_text())["fields"][0]["value"])
        self.assertEqual(1, log.count("bw create")); self.assertEqual(2, log.count("bw logout"))
        self.assertNotIn("bw unlock", log); self.assertNotIn("bw config", log)

    def test_a_backup_that_went_wrong_is_not_marked(self):
        self.assertIn("something else", self.backup(spoil="yes").stderr)
        self.assertFalse(self.saved())
        self.assertIn("does not belong", self.backup(key="wrong").stderr)
        (self.root / "vault.json").unlink()
        done = self.backup(breaks=True)
        self.assertIn("did not work", done.stderr); self.assertNotIn((self.keys / "right").read_text().strip(), done.stderr + done.stdout)
        self.assertFalse(self.saved())

    def test_the_account_is_the_users_choice(self):
        for answers in "\n\n", "\nn\n", "\n":
            self.assertIn("Nothing was marked", self.backup(answers).stderr)
        (self.root / "log").write_text("")
        self.assertIn("another sign-in", self.backup(before="locked").stderr)
        self.assertEqual("bw status\n", self.log(), "somebody else's sign-in was touched")
        done = self.backup(login="No providers available for this client.")
        self.assertIn("No providers available", done.stderr); self.assertIn("--by-hand", done.stderr)
        self.assertNotIn("security", self.log()); self.assertNotIn("bw create", self.log()); self.assertFalse(self.saved())
        self.assertEqual("", self.backup("mars\neu\ny\n").stderr)
        self.assertIn("bw config server https://vault.bitwarden.eu\nbw login", self.log())

    def test_ctrl_c_while_bitwarden_asks(self):
        run = subprocess.Popen([str(here / "win-key-backup")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                               env=self.backup_tools(login="wait"), start_new_session=True)
        run.stdin.write("\n"); run.stdin.flush()
        self.assertEqual("waiting\n", run.stderr.readline())
        for _ in range(3): os.killpg(run.pid, signal.SIGINT)  # as a terminal does: to bw too
        shown, errors = run.communicate(timeout=20)
        self.assertIn("Nothing was marked", errors); self.no_traces(shown + errors); self.assertFalse(self.saved())

    def board(self, script):
        return subprocess.run(["osascript", "-l", "JavaScript", "-e", f'ObjC.import("AppKit"); const b = $.NSPasteboard.pasteboardWithName("{self.root.name}"); {script}'],
                              check=True, capture_output=True, text=True).stdout.strip()

    def by_hand(self):
        env = self.backup_tools()
        run = subprocess.Popen([str(here / "win-key-backup"), "--by-hand"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        self.addCleanup(lambda: run.poll() is None and run.kill())
        run.stdin.write("\n"); run.stdin.flush()
        self.told = ""
        self.until(run, "Ctrl-C stops.")
        self.secret = (self.keys / "right").read_text().strip()
        self.assertEqual(self.secret, self.board('b.stringForType("public.utf8-plain-text").js'))
        self.assertIn("org.nspasteboard.ConcealedType", self.board("ObjC.deepUnwrap(b.types).join()"))
        return run

    def until(self, run, words):
        while words not in self.told:
            line = run.stdout.readline()
            self.assertTrue(line, f"ended without '{words}': {self.told}")
            self.told += line

    def put(self, text): self.board(f'b.clearContents; b.setStringForType("{text}", "public.utf8-plain-text")')

    def test_by_hand(self):
        run = self.by_hand()
        self.put("the name of the note"); self.until(run, "That was not the key")
        self.put(self.secret)
        rest, errors = run.communicate("\ny\n", timeout=20)  # a bare Enter is no answer
        self.assertEqual("", errors); self.assertIn("without the mark for secrets", rest); self.assertIn("read back and compared", rest)
        self.assertNotIn(self.secret, self.told + rest + self.log()); self.assertNotIn("bw ", self.log())
        self.assertTrue(self.saved()); self.assertEqual("true", self.board('b.stringForType("public.utf8-plain-text").isNil()'))

    def test_by_hand_in_the_wrong_account(self):
        run = self.by_hand()
        self.put(self.secret)
        self.assertIn("Nothing was marked", run.communicate("n\n", timeout=20)[1]); self.assertFalse(self.saved())

    def test_by_hand_stopped(self):
        for how in signal.SIGINT, signal.SIGHUP:
            run = self.by_hand()
            run.send_signal(how)
            rest, errors = run.communicate(timeout=20)
            self.assertIn("Nothing was marked", errors); self.assertNotIn(self.secret, self.told + rest + errors); self.assertFalse(self.saved())
            self.assertEqual("true", self.board('b.stringForType("public.utf8-plain-text").isNil()'))

    def test_the_command_line(self):
        def told(*args):
            done = subprocess.run([str(here / "win-release"), *args], capture_output=True, text=True, env=os.environ | {"PYTHONDONTWRITEBYTECODE": "1"})
            self.assertNotEqual(0, done.returncode)
            return done.stderr
        self.assertIn("a test cannot publish", told(str(self.repo), "--publish", "--test-key", "x"))
        self.assertIn("a test cannot publish", told(str(self.repo), "--publish", "--sample"))
        self.assertIn("unrecognized arguments: --p", told(str(self.repo), "--p"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
