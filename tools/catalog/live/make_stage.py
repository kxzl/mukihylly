"""Stage folder for the bake: one link `<mug id>.<ext>` per mug that has a source photo, from mapping.json.

    python3 -I make_stage.py CATALOG_DIR PHOTOS_DIR STAGE_DIR

CATALOG_DIR/mapping.json names the photo of every mug in `meta.stage`: {"<mug id>": "<source>/<file name>"}.
The file is PHOTOS_DIR/<source>/<file name>, or PHOTOS_DIR/fan/<source>/img/<file name> when PHOTOS_DIR has no folder
<source>. Mugs in CATALOG_DIR/denylist.json are left out. The cut is seeded by the file name, so the same photos under
the same ids give the same pictures."""

import json
import os
import sys
from pathlib import Path


def make_stage(catalog: Path, photos: Path, out: Path) -> tuple[int, list[str]]:
    """Returns how many links were made and which denylisted mugs were left out."""
    stage = json.loads((catalog / "mapping.json").read_text(encoding="utf-8"))["meta"]["stage"]
    dp = catalog / "denylist.json"
    denied = {d["id"] for d in json.loads(dp.read_text())["entries"]} if dp.is_file() else set()
    links, lost = {}, []
    for mug, key in stage.items():
        if mug in denied:
            continue
        source, name = key.split("/", 1)
        folder = photos / source if (photos / source).is_dir() else photos / "fan" / source / "img"
        photo = (folder / name).resolve()
        if not photo.is_file():
            lost.append(f"{mug}: {photo}")
        links[f"{mug}{photo.suffix.lower()}"] = photo
    if lost:
        sys.exit("photos not found:\n" + "\n".join(lost))
    out.mkdir(parents=True, exist_ok=True)
    old = list(out.iterdir())
    if not all(p.is_symlink() for p in old):
        sys.exit(f"{out} holds files that are not links: not a stage folder, nothing was deleted")
    for p in old:
        p.unlink()
    for name, photo in links.items():
        os.symlink(photo, out / name)
    return len(links), sorted(denied & set(stage))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    n, skipped = make_stage(*map(Path, sys.argv[1:]))
    print(f"{n} stage links in {sys.argv[3]}" + (f"; denylisted, left out: {skipped}" if skipped else ""))
