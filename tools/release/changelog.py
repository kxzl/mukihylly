#!/usr/bin/env python3
"""Write CHANGELOG.md from tools/release/notes/, English only, newest first.

    python3 tools/release/changelog.py

A test fails when the file is out of date. Python standard library only.
"""

import publish

HEAD = """# Changelog

What is new in each version of Mukihylly.

This file is made from `tools/release/notes/` by `python3 tools/release/changelog.py`. Do not edit it by hand.
"""


def changelog():
    names = [file.stem for file in (publish.ROOT / "tools/release/notes").glob("*.txt")]
    parts = [HEAD]
    for name in sorted(names, key=lambda v: tuple(map(int, v.split("."))), reverse=True):
        lines = publish.read_notes(name)["en-US"].splitlines()
        points = [f"- {line.strip().removeprefix('•').strip()}" for line in lines if line.strip()]
        parts.append(f"## {name}\n\n" + "\n".join(points) + "\n")
    return "\n".join(parts)


if __name__ == "__main__":
    (publish.ROOT / "CHANGELOG.md").write_text(changelog(), encoding="utf-8")
