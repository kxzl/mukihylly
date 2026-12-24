#!/usr/bin/env python3
"""Publish one version: Google Play's closed test, then the same app on GitHub Releases.

    tools/release/publish.py --dry-run   check, show the plan, send nothing
    tools/release/publish.py             do it; run it again after a stop, it goes on where it was
    tools/release/publish.py --apk FILE  only GitHub, with the APK downloaded by hand from the Play Console

Only the closed track is possible here, never production. Setup, daily use and undo:
docs/release.md. Python standard library only.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = Path.home() / ".config" / "mukihylly-release"
PACKAGE = "no.slob.mukihylly"
TRACK = "alpha"  # the closed test; publish() refuses any other
GITHUB = "kxzl/mukihylly"
WORKFLOW = "check.yml"  # in .github/workflows; must pass on main
PLAY = "https://androidpublisher.googleapis.com"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
LANGUAGES = ("en-US", "no-NO")
NOTE_LIMIT = 500  # Google Play's, per language
APK_TRIES, APK_WAIT = 20, 30  # ten minutes for Google to make the APK


class Stop(Exception):
    """A reason to stop, in words for the owner."""


# The outside world: two functions, replaced by fakes in the tests.


def run(args, stream=False, env=None):
    """Runs a command and returns its output. [stream] lets the output through instead."""
    pipe = None if stream else subprocess.PIPE
    done = subprocess.run(args, cwd=ROOT, text=True, env={**os.environ, **(env or {})}, stdout=pipe, stderr=pipe)
    if done.returncode != 0:
        raise Stop(f"'{' '.join(map(str, args[:3]))}' failed.\n{(done.stderr or '').strip()}")
    return done.stdout or ""


def http(method, url, token=None, body=None, upload=None, save=None):
    """One request. JSON in and out, or a file sent ([upload]) or written ([save])."""
    request = urllib.request.Request(url, method=method)
    if token:
        # Unredirected: never follows a redirect to another host.
        request.add_unredirected_header("Authorization", token)
    source = None
    if upload:
        source = open(upload, "rb")
        request.data = source
        request.add_header("Content-Type", "application/octet-stream")
        request.add_header("Content-Length", str(os.path.getsize(upload)))
    elif body is not None:
        request.data = json.dumps(body).encode()
        request.add_header("Content-Type", "application/json")
    elif method in ("POST", "PUT"):
        request.data = b""
    try:
        with urllib.request.urlopen(request, timeout=600) as reply:
            if save:
                with open(save, "wb") as out:
                    shutil.copyfileobj(reply, out)
                return None
            return json.loads(reply.read() or b"{}")
    except urllib.error.HTTPError as e:
        text = e.read().decode(errors="replace")
        try:
            detail = json.loads(text)
            error = detail.get("error")
            text = error.get("message", text) if isinstance(error, dict) else detail.get("message", text)
        except (ValueError, AttributeError):
            pass
        raise Stop(f"{method} {url.split('?')[0]} answered {e.code}: {text[:600]}") from None
    except OSError as e:
        raise Stop(f"No answer from {url.split('?')[0]}: {e}") from None
    finally:
        if source:
            source.close()


# Reading and checking.


def version():
    match = re.search(r"^version: *(\d+\.\d+\.\d+)\+(\d+)\s*$", (ROOT / "pubspec.yaml").read_text(), re.M)
    if not match:
        raise Stop("pubspec.yaml has no line like 'version: 0.2.1+2026'.")
    return match[1], int(match[2])


def read_notes(name):
    path = ROOT / "tools" / "release" / "notes" / f"{name}.txt"
    if not path.exists():
        raise Stop(f"Write what is new in {path.relative_to(ROOT)} first (see the other files there).")
    text = path.read_text()
    notes = {}
    for language in LANGUAGES:
        match = re.search(rf"<{language}>(.*?)</{language}>", text, re.S)
        note = match[1].strip() if match else ""
        if not note:
            raise Stop(f"{path.name} has no text between <{language}> and </{language}>.")
        if len(note) > NOTE_LIMIT:
            raise Stop(f"{path.name}: {language} has {len(note)} characters, Google Play takes {NOTE_LIMIT}.")
        notes[language] = note
    return notes


def secret(name):
    path = CONFIG / name
    if not path.exists():
        raise Stop(f"{path} is missing. See docs/release.md, 'Once'.")
    if path.stat().st_mode & 0o077:
        raise Stop(f"Others can read {path}. Run: chmod 600 {path}")
    return path.read_text().strip()


def record_file(code):
    """Which commit a version code was built from. Outside build/, which may be cleaned."""
    return CONFIG / "releases" / f"{code}.json"


def read_record(code):
    path = record_file(code)
    return json.loads(path.read_text()) if path.exists() else {}


def check_source(code, by_hand):
    """The checkout is exactly main, with nothing changed. Returns (commit, may main be further on)."""
    run(["git", "fetch", "--quiet", "origin", "main"])
    if run(["git", "status", "--porcelain"]).strip():
        raise Stop("There are files here that are not committed. Use a clean checkout of main.")
    commit = run(["git", "rev-parse", "HEAD"]).strip()
    # A version that was begun, or sent to Google by hand, may be finished after main has moved on.
    record = read_record(code)
    if by_hand and record and record["commit"] != commit:
        raise Stop(f"Version code {code} was built from {record['commit'][:8]}. "
                   f"Run: git checkout --detach {record['commit']}")
    begun = by_hand or record.get("commit") == commit
    if begun:
        run(["git", "merge-base", "--is-ancestor", commit, "origin/main"])
    elif commit != run(["git", "rev-parse", "origin/main"]).strip():
        raise Stop("This is not the newest main. Run: git fetch origin && git checkout --detach origin/main")
    return commit, begun


def check_github(commit, begun):
    """GitHub's main has this commit, and its own checks have passed for exactly this commit."""
    # "identical": it is GitHub's newest main. "ahead": main has moved on since.
    wait = f"GitHub's main does not have {commit[:8]} as its newest yet. Wait for the sync, then try again."
    try:
        place = json.loads(run(["gh", "api", f"repos/{GITHUB}/compare/{commit}...main?per_page=1"]))["status"]
    except Stop as e:
        raise Stop(f"{wait}\n{e}") from None
    if place != "identical" and not (begun and place == "ahead"):
        raise Stop(wait)

    # The whole workflow counts, so a job can get another name. Only runs on main: a pull request from
    # anyone can start the workflow too.
    found = json.loads(run(["gh", "api",
                            f"repos/{GITHUB}/actions/workflows/{WORKFLOW}/runs?head_sha={commit}&branch=main"]))
    runs = [r for r in found["workflow_runs"] if r["head_sha"] == commit and r["event"] in ("push", "workflow_dispatch")]
    if not runs:
        raise Stop(f"The checks ({WORKFLOW}) have not run on GitHub for {commit[:8]}. Nothing says that it works.")
    last = max(runs, key=lambda r: r["run_number"])
    if last["status"] != "completed":
        raise Stop(f"The checks are still running: {last['html_url']}")
    if last["conclusion"] != "success":
        raise Stop(f"The checks did not pass ({last['conclusion']}): {last['html_url']}")

    # CodeQL and the like are worth a look, but do not stop a release.
    others = json.loads(run(["gh", "api", f"repos/{GITHUB}/commits/{commit}/check-runs?per_page=100"]))["check_runs"]
    for check in others:
        if check["conclusion"] not in ("success", "neutral", "skipped"):
            say(f"Look at this, it does not stop the release: {check['name']}: "
                f"{check['conclusion'] or check['status']} {check['html_url']}")


def github_release(tag):
    """The release with this tag, also a draft, or None."""
    for release in json.loads(run(["gh", "api", f"repos/{GITHUB}/releases?per_page=100"])):
        if release["tag_name"] == tag:
            return release
    return None


def check_tag(tag, commit):
    """The version is new, or it is this commit's own release from an earlier run."""
    out = json.loads(run(["gh", "api", f"repos/{GITHUB}/git/matching-refs/tags/{tag}"]))
    for ref in out:
        if ref["ref"] == f"refs/tags/{tag}" and ref["object"]["sha"] != commit:
            raise Stop(f"{tag} is already on GitHub for another commit. Raise the version in pubspec.yaml.")
    release = github_release(tag)
    if release and release["target_commitish"] != commit:
        raise Stop(f"GitHub already has a release {tag} for other code. Raise the version in pubspec.yaml.")
    return release


# Google Play.


class Play:
    """The few calls this tool needs. An edit is Google's word for a set of changes."""

    def __init__(self):
        self.made, self.kept = 0, ""
        self.app = f"{PLAY}/androidpublisher/v3/applications/{PACKAGE}"

    @property
    def token(self):
        # They last 15 minutes, and a build can take longer than that.
        if not self.kept or time.monotonic() - self.made > 300:
            self.kept, self.made = "Bearer " + play_token(), time.monotonic()
        return self.kept

    def call(self, method, path, body=None, **more):
        return http(method, self.app + path, self.token, body, **more)

    def open(self):
        return self.call("POST", "/edits")["id"]

    def drop(self, edit):
        self.call("DELETE", f"/edits/{edit}")

    def bundles(self, edit):
        found = self.call("GET", f"/edits/{edit}/bundles").get("bundles") or []
        return {b["versionCode"]: b["sha256"] for b in found}

    def releases(self, edit):
        return self.call("GET", f"/edits/{edit}/tracks/{TRACK}").get("releases") or []

    def upload(self, edit, aab):
        url = f"{PLAY}/upload/androidpublisher/v3/applications/{PACKAGE}/edits/{edit}/bundles?uploadType=media"
        return http("POST", url, self.token, upload=aab)

    def publish(self, edit, release, cancel_review, track=TRACK):
        if track != TRACK:
            raise Stop(f"This tool publishes to the closed test only, not to '{track}'.")
        self.call("PUT", f"/edits/{edit}/tracks/{track}", {"track": track, "releases": [release]})
        self.call("POST", f"/edits/{edit}:validate")
        behaviour = "CANCEL_IN_REVIEW_AND_SUBMIT" if cancel_review else "ERROR_IF_IN_REVIEW"
        self.call("POST", f"/edits/{edit}:commit?changesInReviewBehavior={behaviour}")

    def universal(self, code):
        """(download id, certificate) of the APK with Google's signature, or None when not made yet."""
        found = [g for g in self.call("GET", f"/generatedApks/{code}").get("generatedApks") or []
                 if g.get("generatedUniversalApk")]
        if len(found) > 1:
            raise Stop("Google Play lists more than one signing key for this version. Look in the Play Console.")
        return (found[0]["generatedUniversalApk"]["downloadId"], found[0]["certificateSha256Hash"]) if found else None

    def download(self, code, download_id, path):
        self.call("GET", f"/generatedApks/{code}/downloads/{download_id}:download?alt=media", save=path)


def play_token():
    """A 15 minute token of the service account, made from the owner's gcloud login. No key file."""
    account = secret("play-service-account")
    login = run(["gcloud", "auth", "print-access-token"]).strip()
    url = f"https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/{account}:generateAccessToken"
    return http("POST", url, "Bearer " + login, {"scope": [SCOPE], "lifetime": "900s"})["accessToken"]


# Files.


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        while block := f.read(1 << 20):
            digest.update(block)
    return digest.hexdigest()


def build_tool(name):
    """The newest [name] of the Android SDK that Flutter builds with."""
    props = ROOT / "android" / "local.properties"
    match = re.search(r"^sdk\.dir=(.+)$", props.read_text(), re.M) if props.exists() else None
    sdk = match[1].strip() if match else os.environ.get("ANDROID_HOME", "")
    number = lambda p: [int(n) for n in re.findall(r"\d+", p.parent.name)]
    found = sorted(Path(sdk or "/nowhere").glob(f"build-tools/*/{name}"), key=number)
    if not found:
        raise Stop(f"{name} is not in the Android SDK build-tools, so the APK cannot be checked.")
    return str(found[-1])


def java():
    """The environment for a tool that needs Java: macOS has only a stub (see make_upload_key.sh)."""
    for home in (os.environ.get("JAVA_HOME"), "/opt/homebrew/opt/openjdk@21", "/opt/homebrew/opt/openjdk@17"):
        if home and Path(home, "bin", "java").exists():
            return {"JAVA_HOME": home, "PATH": f"{home}/bin:{os.environ.get('PATH', '')}"}
    raise Stop("No Java found, so the signature cannot be checked. Run: brew install openjdk@17")


def check_apk(apk, name, code, certificate):
    """The file is this version, has Google's signature and runs without Google Play."""
    try:
        with zipfile.ZipFile(apk) as z:
            protected = any(b"com/pairip/" in z.read(n) for n in z.namelist()
                            if n.endswith(".dex") or n == "AndroidManifest.xml")
    except zipfile.BadZipFile:
        raise Stop("What Google Play sent is not an APK. Run the same command again.") from None
    if protected:
        raise Stop(
            "This APK has Google Play's installer check: outside Google Play it only says 'Get this app from "
            "Play'. It was not put on GitHub.\nTurn the check off (docs/release.md, 'Once'), raise the version and "
            "publish again: Google adds the check when a bundle is uploaded.")
    badging = run([build_tool("aapt2"), "dump", "badging", str(apk)]).splitlines()[0]
    for want in (f"name='{PACKAGE}'", f"versionCode='{code}'", f"versionName='{name}'"):
        if want not in badging:
            raise Stop(f"The APK from Google Play is not {name} ({code}): {badging}")
    signed = run([build_tool("apksigner"), "verify", "--print-certs", str(apk)], env=java()).lower()
    if certificate.replace(":", "").lower() not in signed:
        raise Stop("The APK is not signed with the key that Google Play names. It was not put on GitHub.")


def google_certificate():
    """The fingerprint of Google's app signing key, copied by the owner from the Play Console."""
    text = secret("play-certificate").replace(":", "").lower()
    if not re.fullmatch(r"[0-9a-f]{64}", text):
        raise Stop(f"{CONFIG / 'play-certificate'} is not a SHA-256 fingerprint (32 pairs like AB:12).")
    return text


def github_notes(name, notes, apk_name, digest, certificate):
    return f"""## Norsk

{notes['no-NO']}

**Uten Google Play:** last ned `{apk_name}` under, åpne filen på telefonen og svar ja til å installere. Har du appen
fra Google Play, kan du bytte uten å fjerne den.

## English

{notes['en-US']}

**Without Google Play:** download `{apk_name}` below, open it on the phone and allow the install. If you have the app
from Google Play, you can switch without removing it.

SHA-256 of the file: `{digest}`
SHA-256 of the signing certificate: `{certificate}`
"""


# The steps.


def say(text):
    print(text, flush=True)


def to_play(play, name, code, notes, commit, work, options):
    """Puts the version in the closed test, unless an earlier run already did."""
    record = read_record(code)
    if record and record["commit"] != commit:
        raise Stop(f"Version code {code} was built from {record['commit'][:8]}, and this is {commit[:8]}. "
                   "Raise the version in pubspec.yaml.")
    aab = work / "app-release.aab"
    edit = play.open()
    committed = False
    try:
        known, releases = play.bundles(edit), play.releases(edit)
        if code in known and known[code] != record.get("sha256"):
            raise Stop(f"Google Play already has version code {code}, from another build. Raise it in pubspec.yaml.")
        mine = [r for r in releases if str(code) in r.get("versionCodes", [])]
        if mine and (mine[0]["status"] == "completed" or options.draft):
            say(f"Google Play already has {name} ({code}): {mine[0]['status']}.")
            return
        if mine and mine[0]["status"] != "draft":
            raise Stop(f"{name} ({code}) is '{mine[0]['status']}' on Google Play. Decide in the Play Console.")
        highest = max([c for c in known if c != code], default=0)
        if code < highest:
            raise Stop(f"Version code {code} is not higher than {highest}, the last on Google Play.")
        others = [r for r in releases if r not in mine and r["status"] in ("draft", "inProgress")]
        if others:
            raise Stop(f"The closed test has an unfinished release ({others[0].get('name')}). "
                       "Finish or discard it in the Play Console first.")
        if code not in known:
            if not (record and aab.exists() and sha256(aab) == record["sha256"]):
                # The edit can go stale during a build, so the build comes first.
                play.drop(edit)
                edit = None
                build(name, code, aab)
                record = {"commit": commit, "sha256": sha256(aab)}
                record_file(code).parent.mkdir(parents=True, exist_ok=True)
                record_file(code).write_text(json.dumps(record))
                edit = play.open()
            say("Uploading to Google Play.")
            sent = play.upload(edit, aab)
            if sent["versionCode"] != code or sent["sha256"] != record["sha256"]:
                raise Stop("Google Play received something else than what was built. Nothing was published.")
        play.publish(edit, {
            "name": f"{name} ({code})",
            "versionCodes": [str(code)],
            "status": "draft" if options.draft else "completed",
            "releaseNotes": [{"language": k, "text": v} for k, v in notes.items()],
        }, options.cancel_review)
        committed = True
        say("Sent to the closed test. Google may review it before testers get it."
            if not options.draft else "A draft is in the closed test. Nobody gets it yet.")
    finally:
        if edit and not committed:
            try:
                play.drop(edit)
            except Stop:
                pass  # Google throws an unused edit away by itself.


def build(name, code, aab):
    say("Building. This takes some minutes.")
    run([str(ROOT / "tools/release/build_aab.sh"), name, str(code)], stream=True)
    if run(["git", "status", "--porcelain"]).strip():
        raise Stop("The build changed files in the checkout, so it is not exactly main. Look at: git status")
    shutil.copyfile(ROOT / "build/app/outputs/bundle/release/app-release.aab", aab)


def fetch_apk(play, name, code, work):
    """Google's universal APK, checked. Returns (file, certificate)."""
    for left in reversed(range(APK_TRIES)):
        found = play.universal(code)
        if found:
            break
        if not left:
            raise Stop("Google has not made the APK yet. Run the same command again later, it goes on from here.")
        say("Waiting for Google to make the APK.")
        time.sleep(APK_WAIT)
    download_id, certificate = found
    apk = work / f"mukihylly-{name}.apk"
    play.download(code, download_id, apk)
    check_apk(apk, name, code, certificate)
    return apk, certificate


def to_github(tag, name, notes, commit, apk, certificate, release, work):
    """A draft first, so nobody sees a release without its files."""
    digest = sha256(apk)
    sums = work / f"{apk.name}.sha256"
    sums.write_text(f"{digest}  {apk.name}\n")
    text = work / "github-notes.md"
    text.write_text(github_notes(name, notes, apk.name, digest, certificate))
    if not release:
        run(["gh", "release", "create", tag, "-R", GITHUB, "--draft", "--target", commit,
             "--title", f"Mukihylly {name}", "--notes-file", str(text)])
    run(["gh", "release", "upload", tag, "-R", GITHUB, "--clobber", str(apk), str(sums)])
    run(["gh", "release", "edit", tag, "-R", GITHUB, "--notes-file", str(text), "--draft=false", "--latest"])


def main(argv=None):
    parser = argparse.ArgumentParser(description="Publish to Google Play's closed test and to GitHub Releases.")
    parser.add_argument("--dry-run", action="store_true", help="check and show the plan, build and send nothing")
    parser.add_argument("--draft", action="store_true", help="only make a draft on Google Play, for a first try")
    parser.add_argument("--cancel-review", action="store_true",
                        help="replace a version that Google is still reviewing")
    parser.add_argument("--apk", type=Path, metavar="FILE",
                        help="only make the GitHub release, from the universal APK of the Play Console")
    options = parser.parse_args(argv)
    if options.apk and (options.draft or options.cancel_review):
        parser.error("--apk does not talk to Google Play, so --draft and --cancel-review do not go with it")

    name, code = version()
    tag = f"v{name}"
    notes = read_notes(name)
    commit, begun = check_source(code, bool(options.apk))
    check_github(commit, begun)
    release = check_tag(tag, commit)
    say(f"{name} ({code}) from {commit[:8]}: main is clean and its checks are green.")
    if options.apk:
        if not options.apk.is_file():
            raise Stop(f"There is no file {options.apk}.")
        certificate = google_certificate()
        check_apk(options.apk, name, code, certificate)
        say(f"The APK is {name} ({code}), has Google's signature and no installer check.\n"
            f"{tag} will point to {commit}. That must be the code the bundle was built from: "
            "the file cannot tell.")
        if options.dry_run:
            say(f"A real run would now make the release {tag} on github.com/{GITHUB}. Nothing was sent.")
            return

    if options.dry_run:
        say(f"\nA real run would now:\n"
            f"1. Ask Google Play for the last version code ({code} must be higher).\n"
            f"2. Build the signed bundle.\n"
            f"3. Upload it to the closed test ({TRACK}) as "
            f"{'a draft, and stop there' if options.draft else 'a full release'}.")
        if not options.draft:
            say(f"4. Fetch the APK that Google signed, and check it.\n"
                f"5. Make the release {tag} on github.com/{GITHUB} with mukihylly-{name}.apk and its SHA-256.")
        for language, note in notes.items():
            say(f"\nWhat is new, {language}:\n{note}")
        say("\nNothing was sent.")
        return

    if release and not release["draft"]:
        say(f"Already published: {release['html_url']}")
        return
    if not options.apk and not (ROOT / "android/key.properties").exists():
        raise Stop("android/key.properties is not in this checkout, so the bundle cannot be signed. "
                   "It is in the worktree 'release' (docs/release.md).")
    work = ROOT / "build" / "publish" / str(code)
    work.mkdir(parents=True, exist_ok=True)
    if options.apk:
        apk = work / f"mukihylly-{name}.apk"
        if options.apk.resolve() != apk.resolve():
            shutil.copyfile(options.apk, apk)
    else:
        play = Play()
        to_play(play, name, code, notes, commit, work, options)
        if options.draft:
            return
        apk, certificate = fetch_apk(play, name, code, work)
    to_github(tag, name, notes, commit, apk, certificate, release, work)
    say(f"Published: https://github.com/{GITHUB}/releases/tag/{tag}")


if __name__ == "__main__":
    try:
        main()
    except Stop as stop:
        sys.exit(f"STOPPED: {stop}")
    except KeyboardInterrupt:
        sys.exit("STOPPED by you. Run the same command to go on.")
