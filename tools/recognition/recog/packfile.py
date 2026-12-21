"""Reads the image pack (`docs/SPEC.md`, section 6: MKHP, header length, JSON header, entries)."""
from __future__ import annotations

import io
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image


def read_pack(path: str | Path) -> dict[str, np.ndarray]:
    """Entry name without extension -> RGBA uint8."""
    out = {}
    with open(path, "rb") as f:
        if f.read(4) != b"MKHP":
            raise ValueError("not an image pack")
        n = struct.unpack(">I", f.read(4))[0]
        entries = json.loads(f.read(n))["entries"]
        base = 8 + n
        close = [e["name"] for e in entries if e.get("foot")]
        if close:
            # The phone compares a scan in the paper look (lib/logic/cutout_bake.dart), so the references must have it.
            raise ValueError(f"{len(close)} entries are close cuts (key `foot`), the look the app shows: build the "
                             "vectors from the master pack of the paper look (cutout.py bake ... --master-pack)")
        for e in entries:
            f.seek(base + e["offset"])
            out[e["name"].rsplit(".", 1)[0]] = np.array(Image.open(io.BytesIO(f.read(e["length"]))).convert("RGBA"))
    return out


def ids_of_pack(pack: dict[str, np.ndarray], catalog: str | Path | None) -> dict[str, np.ndarray]:
    """Re-key pack entries by catalog mug id (via the mug's `image` file name); without a catalog the stem is the id."""
    if catalog is None:
        return pack
    mugs = json.load(open(catalog))["mugs"]
    by_stem = {m["image"].rsplit(".", 1)[0]: m["id"] for m in mugs if m.get("image")}
    return {by_stem.get(stem, stem): img for stem, img in pack.items()}
