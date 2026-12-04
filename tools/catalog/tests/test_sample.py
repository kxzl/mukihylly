"""`build --sample` writes app fixtures. It must use only the invented `sample/` data."""

import json
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator

from muki import build
from muki.model import load_schema

from conftest import REPO, TODAY, write_mug


def sample(root):
    return json.loads(build.build_sample(root, today=TODAY))


def test_sample_validates_and_is_image_free(root):
    data = sample(root)
    Draft202012Validator(load_schema("catalog.schema.json")).validate(data)
    assert data["version"] == 1 and data["schema"] == 2
    assert len(data["mugs"]) == 12
    text = json.dumps(data)
    for key in ("image", "source_url", "photo", "source_note"):
        assert key not in text
    for m in data["mugs"]:
        assert m["year"] == m["introduced"]  # schema 1 apps keep working


def test_sample_never_reads_the_real_catalog(root):
    write_mug(root, "vd-1994-realname", name="REAL CATALOG NAME")
    (root / "mugs" / "vd-1994-lamplight.yaml").write_text("not even valid yaml: [")
    blob = build.build_sample(root, today=TODAY).decode()
    assert "REAL CATALOG NAME" not in blob and "Lamplight" not in blob


def test_sample_names_are_exactly_the_invented_sample_sources(root):
    want = {yaml.safe_load(p.read_text())["name"] for p in (REPO / "sample" / "mugs").glob("*.yaml")}
    got = {m["name"] for m in sample(root)["mugs"]}
    assert got == want and len(want) == 12


def test_sample_is_deterministic(root):
    assert build.build_sample(root, today=TODAY) == build.build_sample(root, today=TODAY)


def test_sample_sources_have_no_urls():
    for p in (REPO / "sample").rglob("*.yaml"):
        assert "http" not in p.read_text(), p


def test_cli_sample_writes_file(root, tmp_path, capsys):
    from muki import cli

    out = tmp_path / "out" / "sample.json"
    assert cli.main(["--root", str(root), "build", "--sample", "--out", str(out)]) == 0
    assert json.loads(out.read_text())["mugs"][0]["id"] == "vd-1991-lantern"
    assert not (root / "dist").exists()
