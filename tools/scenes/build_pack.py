#!/usr/bin/env python3
"""Build the free scene pack from scene folders laid out like assets/scenes.

    python3 -I tools/scenes/build_pack.py --assets DIR --ids ID[,ID...] --out SRC [--extract DIR]
    python3 -I tools/scenes/build_pack.py --assets DIR --all --out SRC

DIR holds a `scenes.json` (the same entries as assets/scenes/scenes.json) and one folder per scene. The scenes named
by --ids (or every scene with --all) go into `SRC/scenes.pack`, which `tools/publish/publish.py publish --src SRC`
uploads as `scenes.<sha12>.pack` (manifest entry `scenes`).

The pack uses the image pack format (MKHP, docs/SPEC.md section 6). Its first entry is `scenes-pack.json`:

    {"schema": 1, "scenes": [{"id", "title", "style", "diorama", "diorama_dark"}, ...]}

with the `diorama` and `diorama_dark` blocks copied from scenes.json, file paths unchanged (`<id>/sky-tall.webp`).
The other entries are exactly the files those blocks name, under the same paths. Fields the app does not read for a
pack scene (`header`, `splash`, `layers`, `unlock`) are left out. A copy of the index is written to
`SRC/scenes-pack.json` for people to read; the publisher ignores it.

The output is deterministic: the same scenes and files give the same bytes, so an unchanged pack publishes nothing.
--extract DIR also unpacks the pack into DIR the way the app does (`DIR/scenes-pack.json`, `DIR/<id>/...`), for the
web preview (`?scenes=local`) and for checking by eye. Standard library only.
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
from pathlib import Path

INDEX = "scenes-pack.json"
KEEP = ("id", "title", "style", "diorama", "diorama_dark")


class BuildError(Exception):
    pass


def files_of(scene: dict) -> list[str]:
    """Every file a scene's two diorama blocks name, in order, each once."""
    out: list[str] = []
    for block in ("diorama", "diorama_dark"):
        art = scene.get(block)
        if not isinstance(art, dict) or not isinstance(art.get("sky"), str):
            raise BuildError(f"scene {scene.get('id')} has no {block} block")
        names = [art["sky"]]
        for strip in art.get("strips") or []:
            names.append(strip["file"])
            if strip.get("shadow"):
                names.append(strip["shadow"])
        for n in names:
            if n not in out:
                out.append(n)
    return out


def pack_bytes(entries: list[tuple[str, bytes]]) -> bytes:
    off, head, blobs = 0, [], []
    for name, data in entries:
        head.append({"name": name, "offset": off, "length": len(data)})
        blobs.append(data)
        off += len(data)
    h = json.dumps({"entries": head}, ensure_ascii=False, separators=(",", ":")).encode()
    return b"MKHP" + struct.pack(">I", len(h)) + h + b"".join(blobs)


def build(assets: Path, ids: list[str] | None) -> tuple[bytes, dict]:
    """The pack bytes and its index for the scenes `ids` of `assets` (every scene when `ids` is None)."""
    listed = json.loads((assets / "scenes.json").read_text())
    by_id = {s["id"]: s for s in listed}
    wanted = [s["id"] for s in listed] if ids is None else ids
    missing = [i for i in wanted if i not in by_id]
    if missing:
        raise BuildError(f"not in {assets / 'scenes.json'}: {missing}")
    if len(set(wanted)) != len(wanted):
        raise BuildError("a scene id is named twice")
    scenes = [{k: by_id[i][k] for k in KEEP if k in by_id[i]} for i in wanted]
    entries: list[tuple[str, bytes]] = []
    for scene in scenes:
        for name in files_of(scene):
            if not name.startswith(scene["id"] + "/") or ".." in name.split("/"):
                raise BuildError(f"scene {scene['id']} names {name}, outside its own folder")
            path = assets / name
            if not path.is_file():
                raise BuildError(f"missing {path}")
            entries.append((name, path.read_bytes()))
    index = {"schema": 1, "scenes": scenes}
    index_b = json.dumps(index, ensure_ascii=False, separators=(",", ":")).encode()
    return pack_bytes([(INDEX, index_b)] + entries), index


def write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    part = path.with_name(path.name + ".part")
    part.write_bytes(data)
    part.replace(path)


def extract(pack: bytes, out: Path) -> None:
    n = struct.unpack(">I", pack[4:8])[0]
    base = 8 + n
    for e in json.loads(pack[8:base])["entries"]:
        write(out / e["name"], pack[base + e["offset"] : base + e["offset"] + e["length"]])


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--assets", required=True, type=Path, help="folder with scenes.json and the scene folders")
    g = p.add_mutually_exclusive_group(required=True)
    g.add_argument("--ids", help="comma-separated scene ids, in the order the app lists them")
    g.add_argument("--all", action="store_true", help="every scene of scenes.json")
    p.add_argument("--out", required=True, type=Path, help="the local catalog folder (SRC of publish.py)")
    p.add_argument("--extract", type=Path, help="also unpack the pack into this folder")
    a = p.parse_args(argv)
    try:
        ids = None if a.all else [i.strip() for i in a.ids.split(",") if i.strip()]
        pack, index = build(a.assets, ids)
    except (BuildError, OSError, KeyError, ValueError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    write(a.out / "scenes.pack", pack)
    write(a.out / INDEX, json.dumps(index, ensure_ascii=False, indent=1).encode())
    if a.extract:
        extract(pack, a.extract)
    print(f"{a.out / 'scenes.pack'}: {len(index['scenes'])} scenes, {len(pack)} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
