"""Shared helpers. Every test works on a throwaway copy of the catalog folder: no test touches the real one."""

import datetime as dt
import json
import shutil
from pathlib import Path

import pytest
import yaml

REPO = Path(__file__).resolve().parent.parent
TODAY = dt.date(2026, 12, 3)

BASE_MUG = {
    "id": "vd-1994-lamplight",
    "name": "Lamplight Porch",
    "introduced": 1994,
    "series": "valley-days",
    "edition": "regular",
    "photo": {"sides": [], "credit": "own"},
    "edited": "2026-12-03",
}


@pytest.fixture
def root(tmp_path: Path) -> Path:
    """A copy of series.yaml, schema-free data folders and the 3 example mugs."""
    shutil.copy(REPO / "series.yaml", tmp_path / "series.yaml")
    shutil.copytree(REPO / "mugs", tmp_path / "mugs")
    shutil.copytree(REPO / "sample", tmp_path / "sample")
    return tmp_path


def write_mug(root: Path, mug_id: str | None = None, folder: str = "mugs", **overrides) -> Path:
    data = {**BASE_MUG, **overrides}
    if mug_id is not None:
        data["id"] = mug_id
    data = {k: v for k, v in data.items() if v is not ...}  # `key=...` drops a key
    path = root / folder / f"{data['id']}.yaml"
    path.write_text(yaml.safe_dump(data, sort_keys=False, allow_unicode=True), encoding="utf-8")
    return path


def write_published(root: Path, catalog: dict, version: int = 1) -> None:
    """Fake a live state: published/catalog.json and a matching manifest."""
    import hashlib

    raw = (json.dumps(catalog, sort_keys=True, ensure_ascii=False, separators=(",", ":")) + "\n").encode()
    pdir = root / "published"
    pdir.mkdir(exist_ok=True)
    (pdir / "catalog.json").write_bytes(raw)
    manifest = {"version": version, "catalog": {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}}
    (pdir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")


def mug_catalog(*ids: str, replaced: dict | None = None) -> dict:
    return {"mugs": [{"id": i, "name": i} for i in ids], "replaced": replaced or {}}


def errors(root: Path, **kw) -> list[str]:
    from muki import check

    return check.run(root, today=TODAY, **kw).errors
