import hashlib
import json

import pytest

from muki import build
from muki.model import load_schema

from conftest import TODAY, mug_catalog, write_mug, write_published


def dist_bytes(root):
    res = build.build(root, today=TODAY)
    build.write_dist(root, res.files)
    return {p.name: p.read_bytes() for p in sorted((root / "dist").iterdir())}


def test_determinism_same_input_same_bytes(root, tmp_path_factory):
    first = dist_bytes(root)
    second = dist_bytes(root)
    assert first == second
    # an independent copy of the same data gives the same bytes too
    import shutil

    other = tmp_path_factory.mktemp("other")
    for name in ("series.yaml", "mugs"):
        src = root / name
        shutil.copytree(src, other / name) if src.is_dir() else shutil.copy(src, other / name)
    assert dist_bytes(other) == first


def test_no_timestamps_and_sorted_keys(root):
    files = dist_bytes(root)
    cat = files["catalog.v1.json"].decode()
    assert cat.endswith("\n")
    obj = json.loads(cat)
    assert json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")) + "\n" == cat


def test_manifest_matches_catalog(root):
    files = dist_bytes(root)
    m = json.loads(files["manifest.json"])
    cat = files[m["catalog"]["url"]]
    assert m["catalog"]["sha256"] == hashlib.sha256(cat).hexdigest()
    assert m["catalog"]["bytes"] == len(cat)
    assert (m["schema"], m["version"], m["min_app"], m["embeddings"]) == (2, 1, "1.0.0", None)
    assert m["updated"] == "2026-12-03"


def test_kill_switch_fields_present(root):
    m = json.loads(dist_bytes(root)["manifest.json"])
    assert m["images"] == {"enabled": False, "index": None, "total_bytes": 0, "hidden": []}


def test_updated_is_newest_edit_date(root):
    # examples have edits on 2026-12-03 and 2026-11-20
    write_mug(root, "vd-x-new", edited="2026-12-01")
    assert json.loads(dist_bytes(root)["catalog.v1.json"])["updated"] == "2026-12-03"
    (root / "mugs" / "vd-1994-lamplight.yaml").unlink()
    (root / "mugs" / "wl-2016-snowlantern.yaml").unlink()
    assert json.loads(dist_bytes(root)["catalog.v1.json"])["updated"] == "2026-12-01"


def test_version_is_published_plus_one_and_previous_kept(root):
    write_published(root, mug_catalog("vd-1994-lamplight"), version=41)
    files = dist_bytes(root)
    assert set(files) == {"catalog.v42.json", "catalog.v41.json", "manifest.json", "_headers"}
    assert json.loads(files["manifest.json"])["version"] == 42
    assert files["catalog.v41.json"] == (root / "published" / "catalog.json").read_bytes()


def test_year_mirrors_introduced_and_source_note_never_ships(root):
    write_mug(root, "vd-x-secret", introduced=2001, source_note="private note SECRET-XYZ", draft_fields=[])
    files = dist_bytes(root)
    cat = json.loads(files["catalog.v1.json"])
    for m in cat["mugs"]:
        assert m["year"] == m["introduced"]
    assert b"SECRET-XYZ" not in files["catalog.v1.json"]
    assert b"source_note" not in files["catalog.v1.json"]
    assert b"draft_fields" not in files["catalog.v1.json"]
    assert b"photo" not in files["catalog.v1.json"]


def test_series_shape_for_schema_1_and_2(root):
    cat = json.loads(dist_bytes(root)["catalog.v1.json"])
    m = next(x for x in cat["mugs"] if x["id"] == "vd-1994-lamplight")
    assert m["series"] == "Valley Days" and m["series_id"] == "valley-days"
    assert m["value_hint"] == m["value"] == {"low": 30, "high": 50, "currency": "EUR", "as_of": "2026-11"}
    assert [s["id"] for s in cat["series"]] == ["valley-days", "sea-breeze", "winter-lights", "night-garden"]
    assert [m["id"] for m in cat["mugs"]] == ["vd-1994-lamplight", "sb-2008-lighthouse-blue", "wl-2016-snowlantern"]


def test_merged_mug_moves_to_replaced_map(root):
    write_mug(root, "vd-1994-old-dup", replaced_by="vd-1994-lamplight")
    cat = json.loads(dist_bytes(root)["catalog.v1.json"])
    assert cat["replaced"] == {"vd-1994-old-dup": "vd-1994-lamplight"}
    assert "vd-1994-old-dup" not in [m["id"] for m in cat["mugs"]]


def test_catalog_validates_against_schema(root):
    from jsonschema import Draft202012Validator

    cat = json.loads(dist_bytes(root)["catalog.v1.json"])
    Draft202012Validator(load_schema("catalog.schema.json")).validate(cat)
    cat["mugs"][0]["source_note"] = "leak"
    assert list(Draft202012Validator(load_schema("catalog.schema.json")).iter_errors(cat))


def test_headers_file(root):
    h = dist_bytes(root)["_headers"].decode()
    assert "/manifest.json\n  Cache-Control: public, max-age=300" in h
    assert "immutable" in h


def test_build_refuses_bad_data_and_writes_nothing(root):
    write_mug(root, "vd-x-bad", introduced=1800)
    with pytest.raises(build.BuildError):
        build.build(root, today=TODAY)
    assert not (root / "dist").exists()


def test_build_fails_on_empty_catalog(root):
    for p in (root / "mugs").glob("*.yaml"):
        p.unlink()
    with pytest.raises(build.BuildError, match="no mugs"):
        build.build(root, today=TODAY)
