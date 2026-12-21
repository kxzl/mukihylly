import json
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "live"))
from finish import finish  # noqa: E402
from make_stage import make_stage  # noqa: E402


def pack(names):
    header = json.dumps({"entries": [{"name": n, "offset": i, "length": 1} for i, n in enumerate(names)]}).encode()
    return b"MKHP" + struct.pack(">I", len(header)) + header + b"x" * len(names)


def test_make_stage_links_photos_and_leaves_denylisted_mugs_out(tmp_path):
    photos, src, out = tmp_path / "photos", tmp_path / "src", tmp_path / "stage"
    (photos / "shop").mkdir(parents=True)
    (photos / "fan/club/img").mkdir(parents=True)
    (photos / "shop/a.JPG").write_bytes(b"a")
    (photos / "fan/club/img/b.png").write_bytes(b"b")
    src.mkdir()
    (src / "mapping.json").write_text(
        json.dumps({"meta": {"stage": {"one": "shop/a.JPG", "two": "club/b.png", "gone": "shop/a.JPG"}}})
    )
    (src / "denylist.json").write_text(json.dumps({"entries": [{"id": "gone"}]}))
    assert make_stage(src, photos, out) == (2, ["gone"])
    assert make_stage(src, photos, out) == (2, ["gone"])  # a second run replaces the links
    assert sorted(p.name for p in out.iterdir()) == ["one.jpg", "two.png"]
    assert (out / "two.png").read_bytes() == b"b"
    (out / "keep.txt").write_text("mine")
    with pytest.raises(SystemExit, match="not a stage folder"):
        make_stage(src, photos, out)
    assert (out / "keep.txt").exists()


def test_finish_writes_images_and_manifest_and_stops_on_a_mismatch(tmp_path):
    cat = {"schema": 1, "version": 7, "updated": "2026-12-01", "mugs": [{"id": "one"}, {"id": "two"}]}
    (tmp_path / "catalog.json").write_text(json.dumps(cat))
    (tmp_path / "images.pack").write_bytes(pack(["one.webp"]))
    finish(tmp_path)
    mugs = json.loads((tmp_path / "catalog.json").read_text())["mugs"]
    assert mugs == [{"id": "one", "image": "one.webp"}, {"id": "two"}]
    before = (tmp_path / "manifest.json").read_bytes()
    assert json.loads(before)["files"]["images"]["version"] == 2
    (tmp_path / "images.pack").write_bytes(pack(["stray.webp"]))
    with pytest.raises(SystemExit, match="no mug"):
        finish(tmp_path)
    assert (tmp_path / "manifest.json").read_bytes() == before
