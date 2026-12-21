"""After a bake: set the catalog `image` of every pack entry and write the manifest.json that publish.py checks.

    python3 -I finish.py CATALOG_DIR [PACK]      (PACK default: CATALOG_DIR/images.pack)

An `image` is never cleared or renamed here: a catalog image that the pack lacks, or a pack entry that is no mug,
stops it before anything is written."""

import hashlib
import json
import struct
import sys
from pathlib import Path


def write(path: Path, data: bytes) -> None:
    tmp = path.with_name(path.name + ".part")
    tmp.write_bytes(data)
    tmp.replace(path)


def finish(folder: Path, pack: Path | None = None) -> str:
    b = (pack or folder / "images.pack").read_bytes()
    if b[:4] != b"MKHP":
        sys.exit("the image pack does not start with MKHP")
    n = struct.unpack(">I", b[4:8])[0]
    names = {e["name"] for e in json.loads(b[8 : 8 + n])["entries"]}
    cat = json.loads((folder / "catalog.json").read_text(encoding="utf-8"))
    for m in cat["mugs"]:
        if m["id"] + ".webp" in names:
            m["image"] = m["id"] + ".webp"
    images = {m["image"] for m in cat["mugs"] if m.get("image")}
    if images != names:
        sys.exit(f"catalog images not in the pack: {sorted(images - names)}; "
                 f"pack entries that are no mug: {sorted(names - images)}")
    cb = json.dumps(cat, indent=1, ensure_ascii=False).encode()
    # The pack version phones already have is the floor for publish.py, so keep what the folder says.
    mp = folder / "manifest.json"
    old = json.loads(mp.read_text())["files"]["images"] if mp.is_file() else {}
    man = {"schema": 1, "version": cat["version"], "updated": cat["updated"], "images_enabled": True, "files": {
        "catalog": {"url": f"catalog.v{cat['version']}.json", "sha256": hashlib.sha256(cb).hexdigest()},
        "images": {"url": "images.pack", "sha256": hashlib.sha256(b).hexdigest(), "bytes": len(b),
                   "version": old.get("version", 2)},
    }}
    write(folder / "catalog.json", cb)
    write(mp, json.dumps(man).encode())
    return f"{len(names)} pack entries; {len(images)} catalog images; pack {len(b)} bytes"


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    print(finish(*map(Path, sys.argv[1:])))
