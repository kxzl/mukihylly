"""`muki build`: deterministic catalog, manifest and `_headers` in dist/.

Same input, same bytes: sorted keys, no timestamps. `updated` is the newest `edited`
date in the data. `version` is the published version + 1.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from jsonschema import Draft202012Validator

from . import check, model
from .model import SCHEMA

MIN_APP = "1.0.0"
DIST = "dist"

HEADERS = """\
/manifest.json
  Cache-Control: public, max-age=300
/catalog.v*
  Cache-Control: public, max-age=31536000, immutable
/images.v*
  Cache-Control: public, max-age=31536000, immutable
/img/*
  Cache-Control: public, max-age=31536000, immutable
"""


class BuildError(Exception):
    """The data does not pass `check`; `errors` has the lines."""

    def __init__(self, errors: list[str]):
        super().__init__("\n".join(errors))
        self.errors = errors


@dataclass
class BuildResult:
    version: int
    updated: str
    files: dict[str, bytes] = field(default_factory=dict)
    report: check.Report | None = None


def dumps(obj, *, indent: int | None = None) -> bytes:
    """Canonical JSON: sorted keys, UTF-8, trailing newline."""
    sep = (",", ":") if indent is None else (",", ": ")
    text = json.dumps(obj, sort_keys=True, ensure_ascii=False, indent=indent, separators=sep)
    return (text + "\n").encode("utf-8")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def make_catalog(ds: check.Dataset, version: int) -> dict:
    if not ds.mugs:
        raise BuildError(["no mugs: add at least one mugs/<id>.yaml"])
    names = {s.key: s.name for s in ds.series}
    by_key = {s.key: s for s in ds.series}
    order = {s.key: i for i, s in enumerate(ds.series)}
    live = [m for m in ds.mugs if m.replaced_by is None]
    live.sort(key=lambda m: (order[m.series], m.introduced, m.id))
    catalog = {
        "schema": SCHEMA,
        "version": version,
        "updated": max(m.edited for m in ds.mugs),
        "series": [{"id": s.key, "name": s.name, **{f"name_{c}": n for c, n in s.names.items()}} for s in ds.series],
        "mugs": [m.to_catalog(names[m.series], by_key[m.series].names) for m in live],
        "replaced": {m.id: m.replaced_by for m in ds.mugs if m.replaced_by is not None},
    }
    problems = list(Draft202012Validator(model.load_schema("catalog.schema.json")).iter_errors(catalog))
    if problems:  # a bug in the tool, not in the data
        raise RuntimeError("built catalog breaks catalog.schema.json: " + problems[0].message)
    return catalog


def make_manifest(catalog: dict, catalog_bytes: bytes, min_app: str) -> dict:
    v = catalog["version"]
    return {
        "schema": SCHEMA,
        "version": v,
        "updated": catalog["updated"],
        "min_app": min_app,
        "catalog": {"url": f"catalog.v{v}.json", "sha256": sha256(catalog_bytes), "bytes": len(catalog_bytes)},
        # Kill switch fields stay present. Phase 1 ships no images.
        "images": {"enabled": False, "index": None, "total_bytes": 0, "hidden": []},
        "embeddings": None,
    }


def build(root: Path, *, today: dt.date | None = None, min_app: str = MIN_APP) -> BuildResult:
    """Check, then assemble the dist/ files in memory. Raises BuildError if check fails."""
    rep = check.run(root, today=today)
    if not rep.ok or rep.dataset is None:
        raise BuildError(rep.errors)
    version = rep.published_version + 1
    catalog = make_catalog(rep.dataset, version)
    cbytes = dumps(catalog)
    files = {
        f"catalog.v{version}.json": cbytes,
        "manifest.json": dumps(make_manifest(catalog, cbytes, min_app)),
        "_headers": HEADERS.encode("utf-8"),
    }
    if rep.published_version > 0 and rep.published_catalog_bytes is not None:
        # keep the live catalog next to the new one so apps mid-update get no 404
        files[f"catalog.v{rep.published_version}.json"] = rep.published_catalog_bytes
    return BuildResult(version=version, updated=catalog["updated"], files=files, report=rep)


def write_dist(root: Path, files: dict[str, bytes]) -> Path:
    out = root / DIST
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for name, data in files.items():
        (out / name).write_bytes(data)
    return out


def build_sample(root: Path, *, today: dt.date | None = None) -> bytes:
    """Image-free sample for the app's assets/catalog/sample.json.

    Reads only `sample/` (invented names), never `mugs/`, so real catalog names cannot leak
    into app fixtures. Version 1, indented for review.
    """
    rep = check.run(
        root, today=today, mugs_dir="sample/mugs", series_file="sample/series.yaml",
        use_published=False, check_images=False,
    )
    if not rep.ok or rep.dataset is None:
        raise BuildError(rep.errors)
    return dumps(make_catalog(rep.dataset, 1), indent=2)
