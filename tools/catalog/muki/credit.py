"""`photo_credit`: the name shown with a contributed photo. It is text from a stranger.

No imports of other muki files, so tools/publish uses the same rule. An empty string means the photographer gave no
name: the app then says "a collector".
"""

from __future__ import annotations

import re
import unicodedata

MAX_LENGTH = 60  # code points, as the relay takes it

# A scheme, www., an e-mail address or a bare domain with a common ending.
LINK = re.compile(
    r"://|\bwww\.|[^\s@]@[^\s@]+\.[^\s@]|\b[\w-]+\.(?:com|net|org|info|shop|io|app|me|ly|no|fi|se|dk|de|uk)\b",
    re.IGNORECASE,
)


def problem(value: object) -> str | None:
    """What is wrong with a `photo_credit`, or None."""
    if not isinstance(value, str):
        return "photo_credit must be text"
    if len(value) > MAX_LENGTH:
        return f"photo_credit is longer than {MAX_LENGTH} characters"
    # C*: control, format (direction marks, zero width), surrogate, private, unassigned. Zl, Zp: line breaks.
    for c in value:
        category = unicodedata.category(c)
        if category[0] == "C" or category in ("Zl", "Zp"):
            return f"photo_credit has a control or direction character (U+{ord(c):04X})"
    if value != value.strip():
        return "photo_credit starts or ends with a space"
    if LINK.search(value):
        return "photo_credit has a link or an address: a name only"
    return None
