#!/usr/bin/env python3
"""Publish one version: Google Play's closed test, then the same app on GitHub Releases.

    tools/release/publish.py --dry-run   check, show the plan, send nothing
    tools/release/publish.py             to Google Play; run it again after a stop, it goes on where it was
    tools/release/publish.py --github    then to GitHub, when you have tried the app on your phone

Only the closed track is possible here, never production. Setup, daily use and undo:
docs/release.md. Python standard library only.
"""

import argparse
import contextlib
import fcntl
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
CANCEL_REVIEW = ("Takes EVERY change of the app that Google is reviewing out of review and sends all of them again, "
                 "also store texts, pictures and forms.")
# All that a build gets to see. Nothing that build_aab.sh or Gradle could take as a setting.
BUILD_VARIABLES = ("HOME", "PATH", "USER", "LOGNAME", "SHELL", "TMPDIR", "TERM", "LANG", "LC_ALL",
                   "JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT", "PUB_CACHE")


class Stop(Exception):
    """A reason to stop, in words for the owner."""


# The outside world: two functions, replaced by fakes in the tests.


def run(args, stream=False, env=None):
    """Runs a command and returns its output. [stream] lets the output through instead.
    [env] is the whole environment, when it is not this one."""
    pipe = None if stream else subprocess.PIPE
    done = subprocess.run(args, cwd=ROOT, text=True, env=env, stdout=pipe, stderr=pipe)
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


def write_record(code, record):
    path = record_file(code)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.with_suffix(".new").write_text(json.dumps(record))
    path.with_suffix(".new").replace(path)


def check_source(code, options):
    """The checkout is exactly main, with nothing changed. Returns (commit, may main be further on)."""
    run(["git", "fetch", "--quiet", "origin", "main"])
    if run(["git", "status", "--porcelain"]).strip():
        raise Stop("There are files here that are not committed. Use a clean checkout of main.")
    commit = run(["git", "rev-parse", "HEAD"]).strip()
    built_from = read_record(code).get("commit")
    if not built_from and (options.apk or options.github):
        raise Stop(f"This tool has not built version code {code}, so nothing says which code is in the file. "
                   "Build with it first (docs/release.md).")
    if built_from and built_from != commit:
        raise Stop(f"Version code {code} was built from {built_from[:8]}, and this is {commit[:8]}. To finish it, run: "
                   f"git checkout --detach {built_from}\nFor newer code, raise the version in pubspec.yaml.")
    # A version that was built may be finished after main has moved on.
    begun = built_from == commit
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


def check_tag(tag, commit):
    """The version is new. Returns this commit's own release from an earlier run (maybe a draft), or None."""
    for ref in json.loads(run(["gh", "api", f"repos/{GITHUB}/git/matching-refs/tags/{tag}"])):
        if ref["ref"] == f"refs/tags/{tag}" and ref["object"]["sha"] != commit:
            raise Stop(f"{tag} is already on GitHub for another commit. Raise the version in pubspec.yaml.")
    releases = json.loads(run(["gh", "api", f"repos/{GITHUB}/releases?per_page=100"]))
    number = lambda t: [int(n) for n in t[1:].split(".")]
    numbered = [r["tag_name"] for r in releases if re.fullmatch(r"v\d+\.\d+\.\d+", r["tag_name"])]
    newest = max(numbered, key=number, default=tag)
    if number(newest) > number(tag):
        raise Stop(f"GitHub already has {newest}, which is newer than {tag}. Raise the version in pubspec.yaml.")
    release = next((r for r in releases if r["tag_name"] == tag), None)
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

    def tracks(self, edit):
        found = self.call("GET", f"/edits/{edit}/tracks").get("tracks") or []
        return {t["track"]: t.get("releases") or [] for t in found}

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


def android_sdk():
    """The Android SDK that Flutter builds with."""
    props = ROOT / "android" / "local.properties"
    match = re.search(r"^sdk\.dir=(.+)$", props.read_text(), re.M) if props.exists() else None
    # Flutter writes the file at its first build. Before that: the usual places.
    return Path(match[1].strip() if match else os.environ.get("ANDROID_HOME") or next(
        (p for p in ("/opt/homebrew/share/android-commandlinetools", Path.home() / "Library/Android/sdk")
         if Path(p).exists()), "/nowhere"))


def build_tool(name):
    """The newest [name] of that SDK."""
    number = lambda p: [int(n) for n in re.findall(r"\d+", p.parent.name)]
    found = sorted(android_sdk().glob(f"build-tools/*/{name}"), key=number)
    if not found:
        raise Stop(f"{name} is not in the Android SDK build-tools, so the APK cannot be checked.")
    return str(found[-1])


def java():
    """The environment for a tool that needs Java: macOS has only a stub (see make_upload_key.sh)."""
    for home in (os.environ.get("JAVA_HOME"), "/opt/homebrew/opt/openjdk@21", "/opt/homebrew/opt/openjdk@17"):
        if home and Path(home, "bin", "java").exists():
            return {**os.environ, "JAVA_HOME": home, "PATH": f"{home}/bin:{os.environ.get('PATH', '')}"}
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


def own_run():
    """Two runs at once would build into the same folder and undo each other's edit."""
    CONFIG.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock = open(CONFIG / "lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        lock.close()
        raise Stop("This tool is already running in another window.") from None
    return lock


def check_tools(options):
    """Everything a later step needs is here now, before minutes of building."""
    google = not (options.apk or options.github or options.build_only)
    for command, get in [("gh", "gh")] + ([("gcloud", "--cask gcloud-cli")] if google else []):
        if not shutil.which(command):
            raise Stop(f"{command} is not installed. Run: brew install {get}")
    java()
    build_tool("aapt2")
    build_tool("apksigner")
    if not (options.apk or options.github) and not (ROOT / "android/key.properties").exists():
        raise Stop("android/key.properties is not in this checkout, so the bundle cannot be signed. "
                   "It is in the worktree 'release' (docs/release.md).")
    if google:
        play_token()


def look(play, edit, code, record):
    """What Google Play has. Stops if [code] may not go there. Returns (is it uploaded, its release or None)."""
    known, tracks = play.bundles(edit), play.tracks(edit)
    on = {t: [int(c) for r in found for c in r.get("versionCodes", [])] for t, found in tracks.items()}
    highest = max([c for c in [*known, *sum(on.values(), [])] if c != code], default=0)
    say(f"On Google Play: highest other version code {highest}; "
        + "; ".join(f"{t}: {', '.join(map(str, codes)) or 'nothing'}" for t, codes in on.items()))
    releases, here = tracks.get(TRACK, []), on.get(TRACK, [])
    if not here:
        raise Stop(f"The track '{TRACK}' has no release, so it is not the closed test that people are in.")
    if code < highest:
        raise Stop(f"Version code {code} is not higher than {highest}, the last on Google Play.")
    if code not in here and highest not in here:
        raise Stop(f"The newest version on Google Play ({highest}) is not on the track '{TRACK}'. "
                   "Is the closed test still there? Look in the Play Console.")
    if code in known and known[code] != record.get("sha256"):
        raise Stop(f"Google Play already has version code {code}, from another build. Raise it in pubspec.yaml.")
    mine = next((r for r in releases if str(code) in r.get("versionCodes", [])), None)
    if mine and mine["status"] not in ("completed", "draft"):
        raise Stop(f"Version code {code} is '{mine['status']}' on Google Play. Decide in the Play Console.")
    others = [r for r in releases if r is not mine and r["status"] in ("draft", "inProgress")]
    if others and not (mine and mine["status"] == "completed"):
        raise Stop(f"The closed test has an unfinished release ({others[0].get('name')}). "
                   "Finish or discard it in the Play Console first.")
    return code in known, mine


@contextlib.contextmanager
def edit_of(play):
    """An edit that is thrown away, unless it was committed (then Google has closed it)."""
    edit = play.open()
    try:
        yield edit
    finally:
        try:
            play.drop(edit)
        except Stop:
            pass  # Committed, or gone by itself.


def built(name, code, commit, work):
    """The bundle of this version, from an earlier run or built now. Returns (file, record)."""
    record, aab = read_record(code), work / "app-release.aab"
    if record and aab.exists() and sha256(aab) == record["sha256"]:
        return aab, record
    say("Building. This takes some minutes.")
    # Only these variables: an exported CATALOG_URL or the like must not end up in a release.
    clean = {k: os.environ[k] for k in BUILD_VARIABLES if k in os.environ}
    run([str(ROOT / "tools/release/build_aab.sh"), name, str(code)], stream=True, env=clean)
    if run(["git", "rev-parse", "HEAD"]).strip() != commit or run(["git", "status", "--porcelain"]).strip():
        raise Stop(f"The checkout changed during the build, so the bundle is not exactly {commit[:8]}. "
                   "Look at: git status. Then start again.")
    shutil.copyfile(ROOT / "build/app/outputs/bundle/release/app-release.aab", aab)
    record = {"commit": commit, "sha256": sha256(aab)}
    write_record(code, record)
    return aab, record


def to_play(play, name, code, notes, commit, work, options):
    """Puts the version in the closed test, unless an earlier run already did."""

    def there(mine):
        if mine and (mine["status"] == "completed" or options.draft):
            say(f"Google Play already has {name} ({code}): {mine['status']}.")
            return True

    with edit_of(play) as edit:  # Only to look: a build is long, and an edit can go stale.
        uploaded, mine = look(play, edit, code, read_record(code))
        if there(mine):
            return
    if uploaded:
        aab, record = None, read_record(code)
    else:
        aab, record = built(name, code, commit, work)
    with edit_of(play) as edit:
        # Again, in the edit that counts: something may have changed meanwhile.
        uploaded, mine = look(play, edit, code, record)
        if there(mine):
            return
        if not uploaded:
            if not aab:
                raise Stop(f"Google Play no longer has version code {code}. Run the same command again.")
            say("Uploading to Google Play.")
            sent = play.upload(edit, aab)
            if sent["versionCode"] != code or sent["sha256"] != record["sha256"]:
                raise Stop("Google Play received something else than what was built. Nothing was published.")
        if options.cancel_review:
            say(CANCEL_REVIEW)
        play.publish(edit, {
            "name": f"{name} ({code})",
            "versionCodes": [str(code)],
            "status": "draft" if options.draft else "completed",
            "releaseNotes": [{"language": k, "text": v} for k, v in notes.items()],
        }, options.cancel_review)
    say("A draft is in the closed test. Nobody gets it yet." if options.draft
        else "Sent to the closed test. Google may review it before testers get it.")


def fetch_apk(play, name, code, apk):
    """Google's universal APK, checked. Returns its certificate."""
    for left in reversed(range(APK_TRIES)):
        found = play.universal(code)
        if found:
            break
        if not left:
            raise Stop("Google has not made the APK yet. Run the same command again later, it goes on from here.")
        say("Waiting for Google to make the APK.")
        time.sleep(APK_WAIT)
    download_id, certificate = found
    play.download(code, download_id, apk)
    check_apk(apk, name, code, certificate)
    return certificate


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
    say(f"Published: https://github.com/{GITHUB}/releases/tag/{tag}")


def try_it(apk, then):
    adb = shutil.which("adb") or android_sdk() / "platform-tools" / "adb"  # often not on the PATH
    say(f"\nNow look at it on your own phone, before everyone can get it from GitHub. No check has run this file.\n"
        f"1. Install it over the app you have (your mugs stay):  {adb} install -r {apk}\n"
        f"   Or update from the test on Google Play, when it is there.\n"
        f"2. Open it. Look at My mugs, one mug and the camera.\n"
        f"3. Is it good? Then run:  {then}")


def options_of(argv):
    parser = argparse.ArgumentParser(description="Publish to Google Play's closed test, then to GitHub Releases.")
    step = parser.add_mutually_exclusive_group()
    step.add_argument("--github", action="store_true",
                      help="make the GitHub release, from the APK that you have tried on your phone")
    step.add_argument("--build-only", action="store_true",
                      help="only build the bundle, for an upload by hand in the Play Console")
    step.add_argument("--apk", type=Path, metavar="FILE",
                      help="make the GitHub release after an upload by hand, from the universal APK of the Play Console")
    parser.add_argument("--dry-run", action="store_true", help="check and show the plan, build and send nothing")
    parser.add_argument("--draft", action="store_true", help="only make a draft on Google Play, for a first try")
    parser.add_argument("--cancel-review", action="store_true", help=CANCEL_REVIEW)
    options = parser.parse_args(argv)
    if (options.apk or options.github or options.build_only) and (options.draft or options.cancel_review):
        parser.error("--draft and --cancel-review are only for the upload to Google Play")
    return options


def main(argv=None):
    options = options_of(argv)
    with own_run():
        publish(options)


def publish(options):
    name, code = version()
    tag = f"v{name}"
    notes = read_notes(name)
    check_tools(options)
    commit, begun = check_source(code, options)
    check_github(commit, begun)
    release = check_tag(tag, commit)
    say(f"{name} ({code}) from {commit[:8]}: main is clean and its checks are green.")
    if release and not release["draft"]:
        say(f"Already published: {release['html_url']}")
        return
    work = ROOT / "build" / "publish" / str(code)
    apk = work / f"mukihylly-{name}.apk"
    record = read_record(code)

    if options.apk:
        if not options.apk.is_file():
            raise Stop(f"There is no file {options.apk}.")
        certificate = google_certificate()
        check_apk(options.apk, name, code, certificate)
        say(f"The APK is {name} ({code}), has Google's signature and no installer check.")
        if options.dry_run:
            try_it(options.apk, f"tools/release/publish.py --apk {options.apk}")
            say("\nNothing was sent.")
            return
        work.mkdir(parents=True, exist_ok=True)
        if options.apk.resolve() != apk.resolve():
            shutil.copyfile(options.apk, apk)
        to_github(tag, name, notes, commit, apk, certificate, release, work)
        return

    if options.github:
        if "apk" not in record or not apk.exists() or sha256(apk) != record["apk"]:
            raise Stop("The APK from Google that you tried is not here. Run tools/release/publish.py first.")
        check_apk(apk, name, code, record["certificate"])
        if options.dry_run:
            say(f"A real run would now make the release {tag} on github.com/{GITHUB}. Nothing was sent.")
            return
        to_github(tag, name, notes, commit, apk, record["certificate"], release, work)
        return

    if options.dry_run:
        say("\nA real run would now build the signed bundle" + (" and stop." if options.build_only else
            f",\nupload it to the closed test ({TRACK}) as {'a draft' if options.draft else 'a full release'}"
            + (", and stop." if options.draft else
               ",\nfetch the APK that Google signed and check it, and stop for you to try it.\n"
               f"The release {tag} on github.com/{GITHUB} comes after that, with --github.")))
        if options.cancel_review:
            say(CANCEL_REVIEW)
        for language, note in notes.items():
            say(f"\nWhat is new, {language}:\n{note}")
        if not options.build_only:
            say("\nReading what Google Play has.")
            play = Play()
            with edit_of(play) as edit:
                look(play, edit, code, record)
        say("\nNothing was sent.")
        return

    work.mkdir(parents=True, exist_ok=True)
    if options.build_only:
        aab, _ = built(name, code, commit, work)
        say(f"\nUpload this file in the Play Console: {aab}\n"
            f"Leave this checkout as it is until the GitHub release is made (docs/release.md, 'Upload by hand').")
        return
    play = Play()
    to_play(play, name, code, notes, commit, work, options)
    if options.draft:
        return
    certificate = fetch_apk(play, name, code, apk)
    write_record(code, {**read_record(code), "apk": sha256(apk), "certificate": certificate})
    try_it(apk, "tools/release/publish.py --github")


if __name__ == "__main__":
    try:
        main()
    except Stop as stop:
        sys.exit(f"STOPPED: {stop}")
    except KeyboardInterrupt:
        sys.exit("STOPPED by you. docs/release.md says how to go on.")
