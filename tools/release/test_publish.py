"""publish.py against a fake Google Play, a fake GitHub and fake commands. Nothing leaves the machine.

    python3 -m unittest discover -s tools/release
"""

import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent))
import changelog  # noqa: E402
import publish  # noqa: E402

COMMIT = "a" * 40
CERT = "AB:CD:" + "12:" * 29 + "34"
SECRETS = ("login-secret", "play-secret")


class World:
    """What git, gh, gcloud and Google Play answer, and what was asked of them."""

    def __init__(self, root):
        self.root = root
        self.dirty = ""
        self.main = COMMIT
        self.place = "identical"
        self.runs = [{"head_sha": COMMIT, "event": "push", "run_number": 5, "status": "completed",
                      "conclusion": "success", "html_url": "https://example.org/run"}]
        self.others = [{"name": "CodeQL", "status": "completed", "conclusion": "success", "html_url": "x"}]
        self.release = None  # on GitHub
        self.older = []  # other releases there
        self.files = []
        self.tags = []
        self.bundles = {2025: "old"}
        self.releases = [{"name": "0.2.0 (2025)", "versionCodes": ["2025"], "status": "completed"}]
        self.elsewhere = []  # releases on another track
        self.head = COMMIT
        self.building = lambda: None  # what else happens during a build
        self.edit = None
        self.apk_after = 0  # how many times Google says "not yet"
        self.apk_code = b"dex"
        self.apk_version = "2026"
        self.signed = CERT
        self.fail = None  # a piece of a call that fails once
        self.builds = 0
        self.log = []

    def _maybe_fail(self, call):
        if self.fail and self.fail in call:
            self.fail = None
            raise publish.Stop("the line went dead")

    def run(self, args, stream=False, env=None):
        call = " ".join(map(str, args))
        self.log.append(call)
        self._maybe_fail(call)
        if call.startswith("git status"):
            return self.dirty
        if call == "git rev-parse HEAD":
            return self.head + "\n"
        if call == "git rev-parse origin/main":
            return self.main + "\n"
        if "build_aab.sh" in call:
            self.builds += 1
            self.build_env = env
            out = self.root / "build/app/outputs/bundle/release/app-release.aab"
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(b"bundle %d" % self.builds)
            self.building()
        if call.startswith("gcloud"):
            return "login-secret\n"
        if "/check-runs" in call:
            return json.dumps({"check_runs": self.others})
        if "/compare/" in call:
            return json.dumps({"status": self.place})
        if "/actions/workflows/check.yml/runs" in call:
            return json.dumps({"workflow_runs": self.runs})
        if "matching-refs" in call:
            return json.dumps(self.tags)
        if "/releases?" in call:
            return json.dumps(([self.release] if self.release else []) + self.older)
        if "release create" in call:
            self.release = {"tag_name": args[3], "target_commitish": args[args.index("--target") + 1],
                            "draft": True, "html_url": "https://example.org/r"}
        if "release upload" in call:
            self.files = [Path(a).name for a in args[-2:]]
        if "release edit" in call:
            assert len(self.files) == 2, "made public without its files"
            self.release["draft"] = False
        if "badging" in call:
            return f"package: name='no.slob.mukihylly' versionCode='{self.apk_version}' versionName='0.2.1' x\n"
        if "apksigner" in call:
            return "certificate SHA-256 digest: " + self.signed.replace(":", "").lower()
        return ""

    def http(self, method, url, token=None, body=None, upload=None, save=None):
        self.log.append(f"{method} {url}")
        self._maybe_fail(f"{method} {url}")
        if "generateAccessToken" in url:
            assert body["scope"] == [publish.SCOPE]
            return {"accessToken": "play-secret"}
        assert token == "Bearer play-secret"
        if url.endswith("/edits"):
            self.edit = {"bundles": dict(self.bundles), "releases": None}
            return {"id": "7"}
        if "/upload/" in url:
            self.edit["bundles"][2026] = publish.sha256(upload)
            return {"versionCode": 2026, "sha256": publish.sha256(upload)}
        if url.endswith("/bundles"):
            return {"bundles": [{"versionCode": c, "sha256": s} for c, s in self.bundles.items()]}
        if url.endswith("/tracks"):
            return {"tracks": [{"track": "alpha", "releases": self.releases},
                               {"track": "internal", "releases": self.elsewhere}]}
        if "/tracks/" in url:
            assert method == "PUT" and url.endswith("/tracks/alpha")
            self.edit["releases"] = body["releases"]
        if ":commit" in url:
            self.bundles = self.edit["bundles"]
            # Google replaces a release of the same version, and a full one the last full one.
            new = self.edit["releases"][0]
            self.releases = [new] + [r for r in self.releases if r["versionCodes"] != new["versionCodes"]
                                     and not (new["status"] == r["status"] == "completed")]
            self.behaviour = url.split("=")[-1]
        if url.endswith("/generatedApks/2026"):
            self.apk_after -= 1
            made = {"certificateSha256Hash": CERT, "generatedUniversalApk": {"downloadId": "d"}}
            return {"generatedApks": [made] if self.apk_after < 0 else [{"certificateSha256Hash": CERT}]}
        if save:
            with zipfile.ZipFile(save, "w") as z:
                z.writestr("classes2.dex", self.apk_code)
        return {}


class PublishTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "repo"
        self.config = Path(tmp.name) / "config"
        for path, text in {
            "repo/pubspec.yaml": "name: x\nversion: 0.2.1+2026\n",
            "repo/android/key.properties": "",
            "repo/tools/release/notes/0.2.1.txt": "<en-US>\nNew.\n</en-US>\n<no-NO>\nNytt på norsk.\n</no-NO>\n",
            "config/play-service-account": "bot@example.org\n",
            "config/play-certificate": CERT + "\n",
        }.items():
            file = Path(tmp.name) / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(text)
            file.chmod(0o600)
        self.world = World(self.root)
        for name, value in {"ROOT": self.root, "CONFIG": self.config, "run": self.world.run,
                            "http": self.world.http, "build_tool": lambda n: n, "java": dict}.items():
            patch = mock.patch.object(publish, name, value)
            patch.start()
            self.addCleanup(patch.stop)
        sleep = mock.patch.object(publish.time, "sleep")
        self.sleep = sleep.start()
        self.addCleanup(sleep.stop)
        which = mock.patch.object(publish.shutil, "which", lambda name: name)
        which.start()
        self.addCleanup(which.stop)

    def all(self):
        """Both steps, as the owner does them."""
        return self.publish() + self.publish("--github")

    def publish(self, *args):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            publish.main(list(args))
        return out.getvalue()

    def stops(self, words, *args):
        with self.assertRaisesRegex(publish.Stop, words):
            self.publish(*args)

    def sent(self):
        """The calls that change something somewhere."""
        return [c for c in self.world.log
                if re.match(r"PUT |POST .*(/upload/|:validate|:commit)|gh release (create|upload|edit)", c)
                or "build_aab" in c]

    def test_whole_run(self):
        out = self.publish()
        w = self.world
        self.assertIsNone(w.release)  # a person looks first
        self.assertIn("adb install -r", out)
        self.assertIn("publish.py --github", out)
        out += self.publish("--github")
        self.assertEqual(w.releases, [{
            "name": "0.2.1 (2026)", "versionCodes": ["2026"], "status": "completed",
            "releaseNotes": [{"language": "en-US", "text": "New."}, {"language": "no-NO", "text": "Nytt på norsk."}],
        }])
        self.assertEqual(w.behaviour, "ERROR_IF_IN_REVIEW")
        self.assertEqual(w.files, ["mukihylly-0.2.1.apk", "mukihylly-0.2.1.apk.sha256"])
        self.assertFalse(w.release["draft"])
        work = self.root / "build/publish/2026"
        digest = publish.sha256(work / "mukihylly-0.2.1.apk")
        self.assertEqual((work / "mukihylly-0.2.1.apk.sha256").read_text(), f"{digest}  mukihylly-0.2.1.apk\n")
        text = (work / "github-notes.md").read_text()
        for part in ("Nytt på norsk.", "New.", digest):
            self.assertIn(part, text)
        for secret in SECRETS:
            self.assertNotIn(secret, out + " ".join(w.log))

    def test_dry_run_sends_nothing(self):
        out = self.publish("--dry-run")
        self.assertIn("Nothing was sent", out)
        self.assertIn("Nytt på norsk.", out)
        self.assertIn("highest other version code 2025", out)
        self.assertEqual(self.sent(), [])
        edits = [c.split()[0] for c in self.world.log if re.search(r"/edits(/7)?$", c)]
        self.assertEqual(edits, ["POST", "DELETE"])

    def test_dry_run_reports_that_google_says_no(self):
        self.world.fail = "/edits"
        self.stops("dead", "--dry-run")
        self.assertEqual(self.sent(), [])

    def test_goes_on_after_a_stop_anywhere(self):
        for step in ("build_aab", "/upload/", "PUT", ":validate", ":commit", "/generatedApks/2026",
                     ":download", "release create", "release upload", "release edit"):
            with self.subTest(step):
                self.setUp()
                self.world.fail = step
                self.assertRaises(publish.Stop, self.all)
                self.all()
                self.assertFalse(self.world.release["draft"])
                created = [c for c in self.world.log if "release create" in c]
                self.assertEqual(len(created), 2 if step == "release create" else 1)
                self.assertEqual(self.world.builds, 1)
                commits = [c for c in self.world.log if ":commit" in c]
                self.assertEqual(len(commits), 2 if step == ":commit" else 1)

    def test_published_already(self):
        self.all()
        before = self.sent()
        self.assertIn("Already published", self.publish())
        self.assertEqual(self.sent(), before)

    def test_production_is_refused(self):
        with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
            publish.main(["--track", "production"])
        with self.assertRaisesRegex(publish.Stop, "closed test only"):
            publish.Play().publish("7", {}, False, track="production")
        self.assertEqual(self.world.log, [])

    def test_source_must_be_clean_main(self):
        self.world.dirty = " M lib/app.dart"
        self.stops("not committed")
        self.world.dirty = ""
        self.world.main = "b" * 40
        self.stops("not the newest main")
        self.assertEqual(self.sent(), [])

    def test_checks_must_be_green(self):
        good = self.world.runs[0]
        for runs, words in (([], "have not run"),
                            ([{**good, "head_sha": "b" * 40}], "have not run"),
                            ([{**good, "event": "pull_request"}], "have not run"),
                            ([{**good, "status": "in_progress", "conclusion": None}], "still running"),
                            ([{**good, "conclusion": "failure"}], "did not pass"),
                            ([{**good, "conclusion": "cancelled", "run_number": 6}, good], "did not pass")):
            self.world.runs = runs
            self.stops(words)
        self.assertEqual(self.sent(), [])

    def test_github_must_have_the_same_main(self):
        for place in ("ahead", "behind", "diverged"):
            self.world.place = place
            self.stops("Wait for the sync")
        self.world.fail = "/compare/"
        self.stops("Wait for the sync")
        self.assertEqual(self.sent(), [])

    def test_codeql_is_told_but_does_not_stop(self):
        self.world.others[0]["conclusion"] = "failure"
        self.assertIn("does not stop the release: CodeQL: failure", self.publish("--dry-run"))

    def by_hand(self):
        file = self.root.parent / "from-console.apk"
        with zipfile.ZipFile(file, "w") as z:
            z.writestr("classes.dex", self.world.apk_code)
        return str(file)

    def test_an_apk_by_hand_never_calls_google(self):
        self.assertIn("Upload this file", self.publish("--build-only"))
        self.assertEqual(self.sent(), [c for c in self.world.log if "build_aab" in c])
        self.world.log.clear()
        (self.config / "play-service-account").unlink()
        (self.root / "android/key.properties").unlink()
        self.world.main, self.world.place = "b" * 40, "ahead"  # main has moved on
        file = self.by_hand()
        self.assertIn("Nothing was sent", self.publish("--apk", file, "--dry-run"))
        self.assertEqual(self.sent(), [])
        self.world.fail = "release upload"
        self.stops("dead", "--apk", file)
        self.publish("--apk", file)
        self.assertEqual(self.world.release["target_commitish"], COMMIT)
        self.assertEqual(self.world.files, ["mukihylly-0.2.1.apk", "mukihylly-0.2.1.apk.sha256"])
        self.assertFalse(self.world.release["draft"])
        self.assertEqual([c for c in self.world.log if "google" in c or "gcloud" in c or "build_aab" in c], [])

    def test_an_apk_by_hand_gets_the_same_checks(self):
        for field, value, words in (("apk_code", b"..Lcom/pairip/licensecheck/X;", "installer check"),
                                    ("apk_version", "2025", "is not 0.2.1"),
                                    ("signed", "ff" * 32, "not signed with")):
            with self.subTest(field):
                self.setUp()
                setattr(self.world, field, value)
                self.publish("--build-only")
                self.stops(words, "--apk", self.by_hand())
                self.assertIsNone(self.world.release)
        self.setUp()
        file = self.by_hand()
        self.stops("has not built version code 2026", "--apk", file)
        self.publish("--build-only")
        self.stops("no file", "--apk", file + "x")
        good = (self.config / "releases/2026.json").read_text()
        (self.config / "releases/2026.json").write_text(json.dumps({"commit": "b" * 40, "sha256": "x"}))
        self.stops("was built from bbbbbbbb", "--apk", file)
        (self.config / "releases/2026.json").write_text(good)
        (self.config / "play-certificate").write_text("AB:CD")
        self.stops("not a SHA-256 fingerprint", "--apk", file)

    def test_version_must_be_new(self):
        self.world.bundles[2030] = "newer"
        self.stops("not higher than 2030")
        self.world.bundles = {2026: "someone else's"}
        self.stops("from another build")
        self.world.tags = [{"ref": "refs/tags/v0.2.1", "object": {"sha": "b" * 40}}]
        self.stops("already on GitHub")
        self.assertEqual(self.world.builds, 0)

    def test_same_code_from_other_source(self):
        self.world.fail = "/upload/"
        self.stops("dead")
        record = self.config / "releases/2026.json"
        record.write_text(record.read_text().replace(COMMIT, "b" * 40))
        self.stops("was built from bbbbbbbb")

    def test_a_begun_version_can_be_finished_when_main_has_moved(self):
        self.world.fail = ":download"
        self.stops("dead")
        self.world.main = "b" * 40
        self.world.place = "ahead"
        self.all()
        self.assertFalse(self.world.release["draft"])

    def test_unfinished_release_is_left_alone(self):
        self.world.releases.append({"name": "mine", "versionCodes": ["2024"], "status": "draft"})
        self.stops("unfinished release")
        self.assertEqual(self.world.builds, 0)

    def test_draft_first_then_for_real(self):
        self.publish("--draft")
        self.assertEqual(self.world.releases[0]["status"], "draft")
        self.assertIsNone(self.world.release)
        self.all()
        self.assertEqual(self.world.releases[0]["status"], "completed")
        self.assertEqual(self.world.builds, 1)

    def test_apk_that_takes_time(self):
        self.world.apk_after = 3
        self.publish()
        self.assertEqual(self.sleep.call_count, 3)

    def test_apk_that_never_comes(self):
        self.world.apk_after = 1000
        self.stops("later")
        self.assertIsNone(self.world.release)

    def test_apk_that_must_not_go_out(self):
        for field, value, words in (("apk_code", b"..Lcom/pairip/licensecheck/X;", "installer check"),
                                    ("apk_version", "2025", "is not 0.2.1"),
                                    ("signed", "ff" * 32, "not signed with")):
            with self.subTest(field):
                self.setUp()
                setattr(self.world, field, value)
                self.stops(words)
                self.assertIsNone(self.world.release)

    def test_notes(self):
        file = self.root / "tools/release/notes/0.2.1.txt"
        text = file.read_text()
        file.write_text(text.replace("New.", "x" * 501))
        self.stops("501 characters")
        file.write_text(text.replace("no-NO", "nb"))
        self.stops("no text between <no-NO>")
        file.unlink()
        self.stops("Write what is new")

    def test_blocks_for_the_app_only_do_not_go_to_google_play(self):
        file = self.root / "tools/release/notes/0.2.1.txt"
        with mock.patch.object(publish, "ROOT", self.root):
            file.write_text(file.read_text() + "<fi-FI>\nUutta.\n</fi-FI>\n<sv-SE>\nNytt.\n</sv-SE>\n")
            self.assertEqual(sorted(publish.read_notes("0.2.1")), ["en-US", "no-NO"])

    def test_open_secret_file_is_refused(self):
        (self.config / "play-service-account").chmod(0o644)
        self.stops("chmod 600")


    def test_the_track_must_be_the_live_one(self):
        self.world.releases = []
        self.stops("has no release")
        self.world.releases = [{"name": "old", "versionCodes": ["2020"], "status": "completed"}]
        self.world.elsewhere = [{"name": "new", "versionCodes": ["2025"], "status": "completed"}]
        self.stops("not on the track 'alpha'")
        self.assertEqual(self.sent(), [])

    def test_a_version_older_than_the_newest_on_github(self):
        self.world.older = [{"tag_name": "v0.10.0", "target_commitish": "b" * 40, "draft": False}]
        for mode in ((), ("--build-only",), ("--dry-run",)):
            self.stops("already has v0.10.0", *mode)
        self.world.older = [{"tag_name": "v0.2.0", "target_commitish": "b" * 40, "draft": False}]
        self.all()

    def test_the_checkout_must_not_change_during_the_build(self):
        for field, value in (("dirty", " M pubspec.lock"), ("head", "b" * 40)):
            with self.subTest(field):
                self.setUp()
                self.world.building = lambda: setattr(self.world, field, value)
                self.stops("changed during the build")
                self.assertFalse((self.config / "releases/2026.json").exists())
                self.assertEqual([c for c in self.sent() if "build_aab" not in c], [])

    def test_the_build_sees_no_exported_settings(self):
        with mock.patch.dict(os.environ, {"CATALOG_URL": "https://example.org/x", "MUKI_LIVE_SEG": "false",
                                          "ORG_GRADLE_PROJECT_x": "1", "BASH_ENV": "/x", "HOME": "/home/x"}):
            self.publish("--build-only")
        self.assertEqual(self.world.build_env["HOME"], "/home/x")
        self.assertLessEqual(set(self.world.build_env), set(publish.BUILD_VARIABLES))

    def test_the_install_line_finds_adb_when_it_is_not_on_the_path(self):
        (self.root / "android/local.properties").write_text("sdk.dir=/sdk\n")
        with mock.patch.object(publish.shutil, "which", lambda n: None if n == "adb" else n):
            self.assertIn("/sdk/platform-tools/adb install -r", self.publish())

    def test_one_run_at_a_time(self):
        with publish.own_run():
            self.stops("already running")
        self.assertEqual(self.world.log, [])
        self.publish()

    def test_cancel_review_says_what_it_does(self):
        self.assertIn("EVERY change", self.publish("--cancel-review"))
        self.assertEqual(self.world.behaviour, "CANCEL_IN_REVIEW_AND_SUBMIT")
        out = io.StringIO()
        with self.assertRaises(SystemExit), contextlib.redirect_stdout(out):
            publish.main(["--help"])
        self.assertIn("EVERY change", out.getvalue())

    def test_changes_at_google_during_the_build(self):
        draft = {"name": "by hand", "versionCodes": ["2025"], "status": "draft"}
        newer = {"name": "by hand", "versionCodes": ["2030"], "status": "completed"}
        for change, words in ((lambda: self.world.releases.append(draft), "unfinished release"),
                              (lambda: self.world.releases.append(newer), "not higher than 2030"),
                              (lambda: self.world.bundles.update({2026: "other"}), "from another build")):
            with self.subTest(words):
                self.setUp()
                self.world.building = change
                self.stops(words)
                self.assertEqual(self.world.builds, 1)
                self.assertEqual([c for c in self.sent() if "build_aab" not in c], [])

    def test_missing_tools_stop_before_the_build(self):
        def gone(*_):
            raise publish.Stop("tool is gone")
        for name in ("java", "build_tool", "play_token"):
            for mode in ((), ("--dry-run",)):
                with self.subTest((name, mode)), mock.patch.object(publish, name, gone):
                    self.stops("tool is gone", *mode)
        for name in ("gh", "gcloud"):
            with self.subTest(name), mock.patch.object(publish.shutil, "which", lambda n: None if n == name else n):
                self.stops(f"{name} is not installed")
        self.assertEqual(self.world.builds, 0)

    def test_only_the_apk_that_was_tried_goes_to_github(self):
        self.stops("has not built", "--github")
        self.publish("--build-only")
        self.stops("that you tried is not here", "--github")
        self.publish()
        (self.root / "build/publish/2026/mukihylly-0.2.1.apk").write_bytes(b"something else")
        self.stops("that you tried is not here", "--github")
        self.assertIsNone(self.world.release)


class MakeRobotTest(unittest.TestCase):
    """make_robot.sh with a fake gcloud that keeps its projects and accounts in files."""

    GCLOUD = r'''#!/bin/bash
cd "$FAKE"
echo "$*" >> log
case "$*" in
  "config get-value account") echo owner@example.org ;;
  "projects list"*) cat projects 2>/dev/null; true ;;
  "projects create"*) echo "$3" >> projects ;;
  "iam service-accounts list"*) cat robots 2>/dev/null; true ;;
  "iam service-accounts create"*) echo "publisher@$(cat projects).iam.gserviceaccount.com" > robots ;;
  *add-iam-policy-binding*) [ -e known ] || { touch known; echo "does not exist" >&2; exit 1; } ;;
esac
'''

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        for name, text in {"gcloud": self.GCLOUD, "sleep": "#!/bin/bash\n"}.items():
            (self.dir / name).write_text(text)
            (self.dir / name).chmod(0o755)

    def robot(self, home):
        done = subprocess.run(["/bin/bash", str(Path(publish.__file__).parent / "make_robot.sh")], text=True,
                              capture_output=True, env={"HOME": str(self.dir / home), "FAKE": str(self.dir),
                                                        "PATH": f"{self.dir}:/usr/bin:/bin"})
        return done, self.dir / home / ".config/mukihylly-release/play-service-account"

    def test_waits_for_the_account_and_a_second_mac_finds_it(self):
        done, address = self.robot("first")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("Trying again", done.stdout)
        self.assertEqual(address.stat().st_mode & 0o777, 0o600)
        done, again = self.robot("second")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(again.read_text(), address.read_text())
        log = (self.dir / "log").read_text()
        self.assertEqual((log.count("projects create"), log.count("service-accounts create")), (1, 1))

    def test_two_projects_need_a_person(self):
        (self.dir / "projects").write_text("mukihylly-release-1\nmukihylly-release-2\n")
        done, address = self.robot("home")
        self.assertNotEqual(done.returncode, 0)
        self.assertFalse(address.exists())


class NotesFilesTest(unittest.TestCase):
    def test_the_files_in_the_repository_are_right(self):
        for file in (publish.ROOT / "tools/release/notes").glob("*.txt"):
            publish.read_notes(file.stem)

    def test_every_block_is_one_the_app_reads_and_is_closed(self):
        for file in (publish.ROOT / "tools/release/notes").glob("*.txt"):
            text = file.read_text()
            blocks = re.findall(r"<([a-z]{2}-[A-Z]{2})>(.*?)</\1>", text, re.S)
            self.assertEqual(len(re.findall(r"<[^>]*>", text)), 2 * len(blocks), file.name)
            for language, note in blocks:
                self.assertIn(language, ("en-US", "no-NO", "fi-FI", "sv-SE"), file.name)
                self.assertTrue(0 < len(note.strip()) <= publish.NOTE_LIMIT, f"{file.name}: {language}")

    def test_the_changelog_is_up_to_date(self):
        self.assertEqual((publish.ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), changelog.changelog(),
                         "Run: python3 tools/release/changelog.py")

    def test_every_block_is_one_the_app_reads_and_is_closed(self):
        for file in (publish.ROOT / "tools/release/notes").glob("*.txt"):
            text = file.read_text()
            blocks = re.findall(r"<([a-z]{2}-[A-Z]{2})>(.*?)</\1>", text, re.S)
            self.assertEqual(len(re.findall(r"<[^>]*>", text)), 2 * len(blocks), file.name)
            for language, note in blocks:
                self.assertIn(language, ("en-US", "no-NO", "fi-FI", "sv-SE"), file.name)
                self.assertTrue(0 < len(note.strip()) <= publish.NOTE_LIMIT, f"{file.name}: {language}")

    def test_the_changelog_is_up_to_date(self):
        self.assertEqual((publish.ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), changelog.changelog(),
                         "Run: python3 tools/release/changelog.py")


if __name__ == "__main__":
    unittest.main()
