"""Make sponsors.json (the names on the app's "Thank you, sponsors" page) and fill the README section.

    python3 -I fetch_sponsors.py --out SRC/sponsors.json [--manual names.txt] [--readme ../../README.md]
    python3 -I fetch_sponsors.py --input sponsors.json --readme ../../README.md     # no GitHub call

Names come from the PUBLIC GitHub sponsors of the user `kxzl`, read with the machine's logged-in `gh` (its token is
never read or printed). `includePrivate: false` is asked explicitly, so a private sponsor is neither listed nor
counted. `--manual FILE` adds one-time supporters from other places (one name per line; `#` starts a comment).

sponsors.json: {"schema":1,"updated":"YYYY-MM-DD","sponsors":[{"name":"...","login":"..."}]}. `login` is left out
for a manual name. `updated` only moves when the list changes, so a re-run does not look like news to publish.py.

README: the text between `<!-- sponsors:start -->` and `<!-- sponsors:end -->` is replaced.
Standard library only.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Callable

USER = "kxzl"
SPONSOR_URL = f"https://github.com/sponsors/{USER}"
START, END = "<!-- sponsors:start -->", "<!-- sponsors:end -->"
MAX_NAME = 60
EMPTY_TEXT = "No sponsors yet. You could be the first."

QUERY = """
query($login: String!, $after: String) {
  user(login: $login) {
    hasSponsorsListing
    sponsorshipsAsMaintainer(first: 100, after: $after, includePrivate: false, activeOnly: true) {
      pageInfo { hasNextPage endCursor }
      nodes {
        sponsorEntity {
          __typename
          ... on User { login name }
          ... on Organization { login name }
        }
      }
    }
  }
}
"""


class SponsorsError(Exception):
    pass


GhRunner = Callable[[list[str]], str]


def run_gh(args: list[str]) -> str:
    """Runs `gh` and returns its stdout. The token stays inside gh."""
    try:
        p = subprocess.run(["gh", *args], capture_output=True, text=True, timeout=60, check=False)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise SponsorsError(f"gh could not run: {e}") from e
    if p.returncode != 0:
        raise SponsorsError(f"gh failed: {(p.stderr or p.stdout).strip()[:300]}")
    return p.stdout


def clean_name(raw: object) -> str:
    """One line of plain text: no control characters, spaces collapsed, at most MAX_NAME characters."""
    if not isinstance(raw, str):
        return ""
    s = re.sub(r"[\x00-\x1f\x7f\u200b-\u200f\u202a-\u202e\u2066-\u2069]", " ", raw)
    s = re.sub(r"\s+", " ", s).strip()
    return s[:MAX_NAME].rstrip()


def fetch_github(gh: GhRunner = run_gh, user: str = USER) -> tuple[list[dict], bool]:
    """(public sponsors, has_listing). Each sponsor is {"name", "login"}."""
    out: list[dict] = []
    after: str | None = None
    listing = False
    for _ in range(100):  # 10 000 sponsors is far more than a page of thanks needs
        args = ["api", "graphql", "-f", f"query={QUERY}", "-f", f"login={user}"]
        if after:
            args += ["-f", f"after={after}"]
        try:
            reply = json.loads(gh(args))
        except json.JSONDecodeError as e:
            raise SponsorsError(f"gh answered with something that is not JSON: {e}") from e
        if reply.get("errors"):
            raise SponsorsError(f"GitHub: {reply['errors'][0].get('message', 'unknown error')}")
        u = (reply.get("data") or {}).get("user")
        if not u:
            raise SponsorsError(f"GitHub has no user {user!r}")
        listing = bool(u.get("hasSponsorsListing"))
        page = u.get("sponsorshipsAsMaintainer") or {}
        for node in page.get("nodes") or []:
            ent = (node or {}).get("sponsorEntity") or {}
            login = ent.get("login")
            name = clean_name(ent.get("name")) or clean_name(login)
            if name:
                out.append({"name": name, "login": login if isinstance(login, str) else None})
        info = page.get("pageInfo") or {}
        after = info.get("endCursor")
        if not info.get("hasNextPage") or not after:
            break
    return out, listing


def read_manual(path: Path) -> list[dict]:
    names = []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0]
        name = clean_name(line)
        if name:
            names.append({"name": name, "login": None})
    return names


def merge(*groups: list[dict]) -> list[dict]:
    """One list, sorted by name, no repeats (same login, or the same name in another case)."""
    seen_login: set[str] = set()
    seen_name: set[str] = set()
    out = []
    for group in groups:
        for s in group:
            login = (s.get("login") or "").lower()
            key = s["name"].casefold()
            if (login and login in seen_login) or key in seen_name:
                continue
            if login:
                seen_login.add(login)
            seen_name.add(key)
            out.append(s)
    return sorted(out, key=lambda s: (s["name"].casefold(), s["name"]))


def build(sponsors: list[dict], previous: dict | None, today: str) -> dict:
    items = [{"name": s["name"], **({"login": s["login"]} if s.get("login") else {})} for s in sponsors]
    updated = today
    if previous and previous.get("schema") == 1 and previous.get("sponsors") == items and previous.get("updated"):
        updated = previous["updated"]
    return {"schema": 1, "updated": updated, "sponsors": items}


def dumps(doc: dict) -> str:
    return json.dumps(doc, ensure_ascii=False, indent=1) + "\n"


def load_doc(path: Path) -> dict:
    try:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        raise SponsorsError(f"cannot read {path}: {e}") from e
    if not isinstance(doc, dict) or doc.get("schema") != 1 or not isinstance(doc.get("sponsors"), list):
        raise SponsorsError(f"{path} is not a sponsors.json of schema 1")
    return doc


_MD = re.compile(r"([\\`*_{}\[\]<>()#+\-.!|~&:@])")


def md_escape(text: str) -> str:
    return _MD.sub(r"\\\1", text)


def readme_block(doc: dict) -> str:
    names = [s["name"] for s in doc["sponsors"]]
    lines = ["Mukihylly is free. Sponsors cover the store fees and the hosting. Thank you!", ""]
    lines += [f"- {md_escape(n)}" for n in names] if names else [EMPTY_TEXT]
    lines += ["", f"[Become a sponsor]({SPONSOR_URL}). Sponsoring unlocks nothing in the app."]
    return "\n".join(lines)


def fill_readme(text: str, doc: dict) -> str:
    a, b = text.find(START), text.find(END)
    if a < 0 or b < 0 or b < a:
        raise SponsorsError(f"the README needs {START} and {END} (in that order)")
    return text[: a + len(START)] + "\n" + readme_block(doc) + "\n" + text[b:]


def main(argv: list[str] | None = None, gh: GhRunner = run_gh, today: str | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", type=Path, help="write sponsors.json here")
    p.add_argument("--input", type=Path, help="use this sponsors.json instead of asking GitHub")
    p.add_argument("--manual", type=Path, help="names.txt: one-time supporters, one name per line")
    p.add_argument("--readme", type=Path, help="fill the sponsors section of this README")
    a = p.parse_args(argv)
    try:
        if a.input:
            if a.manual:
                raise SponsorsError("--manual goes with a GitHub fetch, not with --input")
            doc = load_doc(a.input)
        else:
            sponsors, listing = fetch_github(gh)
            if not listing:
                print("note: the GitHub Sponsors profile is not live yet, so the list is empty", file=sys.stderr)
            merged = merge(sponsors, read_manual(a.manual) if a.manual else [])
            previous = None
            if a.out and a.out.is_file():
                try:
                    previous = json.loads(a.out.read_text(encoding="utf-8"))
                except json.JSONDecodeError:
                    previous = None
            doc = build(merged, previous, today or dt.date.today().isoformat())
        if a.out and not a.input:
            a.out.write_text(dumps(doc), encoding="utf-8")
            print(f"wrote {a.out}: {len(doc['sponsors'])} sponsors")
        if a.readme:
            a.readme.write_text(fill_readme(a.readme.read_text(encoding="utf-8"), doc), encoding="utf-8")
            print(f"filled {a.readme}")
        if not a.out and not a.readme:
            sys.stdout.write(dumps(doc))
    except SponsorsError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
