"""`name_joints`: the good places to break the long words of a mug's names, such as `Sail|boat`.

Stdlib only: i18n/apply_i18n.py imports it too. tools/publish/publish.py has its own copy of the rule
(another uv project). The app side is lib/logic/word_breaks.dart.
"""
from __future__ import annotations

import re

_GAP = re.compile(r"[\s-]+")
_EDGES = re.compile(r"^[\W\d_]+|[\W\d_]+$")


def words(name: str) -> set[str]:
    """The words the app may break: split at space and hyphen, punctuation and digits around them cut off."""
    return {w for part in _GAP.split(name) if (w := _EDGES.sub("", part))}


def problem(entry: object, names: list[str]) -> str | None:
    """Why `entry` is not a joint entry for a mug with these names, or None."""
    if not isinstance(entry, str) or "|" not in entry:
        return f"joint {entry!r}: needs a word with a | at the joint"
    if not all(len(p) >= 2 and p.isalpha() for p in entry.split("|")):
        return f"joint {entry!r}: every part needs two letters or more, and only letters"
    word = entry.replace("|", "")
    if not any(word in words(n) for n in names):
        return f"joint {entry!r}: {word!r} is not a word in a name of this mug"
    return None
