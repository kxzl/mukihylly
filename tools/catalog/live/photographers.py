"""Write the photographers list of the README from the `photo_credit` fields of the catalog.

    python3 -I photographers.py CATALOG_JSON README

Names are a stranger's text: every punctuation mark is written as a character reference, so GitHub shows it as typed
and makes no markup, link or mention of it. A photo with no name (`""`) is not listed.
"""

import json
import sys
from pathlib import Path

START, END = "<!-- photographers:start -->", "<!-- photographers:end -->"
NOBODY = "No contributed photos yet. Yours could be the first."

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from muki import credit  # noqa: E402


def plain(text: str) -> str:
    return "".join(c if c.isalnum() or c == " " else f"&#{ord(c)};" for c in text)


def listed(catalog: dict) -> str:
    names = set()
    for m in catalog["mugs"]:
        if "photo_credit" not in m:
            continue
        if wrong := credit.problem(m["photo_credit"]):
            sys.exit(f"{m['id']}: {wrong}")
        if m["photo_credit"]:
            names.add(m["photo_credit"])
    return "\n".join(f"- {plain(n)}" for n in sorted(names, key=lambda n: (n.casefold(), n))) or NOBODY


def write(catalog: Path, readme: Path) -> None:
    body = listed(json.loads(catalog.read_text(encoding="utf-8")))
    text = readme.read_text(encoding="utf-8")
    head, start, rest = text.partition(START)
    _, end, tail = rest.partition(END)
    if not start or not end:
        sys.exit(f"{readme}: the photographers markers are missing")
    readme.write_text(f"{head}{START}\n{body}\n{END}{tail}", encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    write(Path(sys.argv[1]), Path(sys.argv[2]))
