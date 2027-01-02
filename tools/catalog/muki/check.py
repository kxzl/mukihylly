"""`muki check`: schema plus cross-file rules. Also run by `muki build`.

Rules (docs/design/photo-to-catalog.md, Validation):
- schema and unique ids
- no published id disappears; a merged id keeps its file with `replaced_by` naming a live id
- MIN_YEAR <= introduced <= next year; retired >= introduced; value low <= high
- series key exists; each listed side has a processed image; draft_fields empty; no http URL in text fields
"""

from __future__ import annotations

import datetime as dt
import hashlib
import re
from dataclasses import dataclass, field
from pathlib import Path

from jsonschema import Draft202012Validator

from . import credit, joints, model
from .model import MIN_YEAR, ModelError, Mug, Series

URL_ANY = re.compile(r"https?://|\bwww\.", re.IGNORECASE)
URL_HTTP = re.compile(r"http://", re.IGNORECASE)


@dataclass
class Dataset:
    series: list[Series]
    mugs: list[Mug]  # sorted by id, tombstones (replaced_by) included


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    dataset: Dataset | None = None
    published_version: int = 0
    published_catalog: dict | None = None
    published_catalog_bytes: bytes | None = None

    @property
    def ok(self) -> bool:
        return not self.errors


def _jpath(err) -> str:
    return ".".join(str(p) for p in err.absolute_path) or "(file)"


def published_ids(catalog: dict | None) -> set[str]:
    if not catalog:
        return set()
    ids = {m["id"] for m in catalog.get("mugs", []) if isinstance(m, dict) and "id" in m}
    ids |= set(catalog.get("replaced", {}))
    return ids


def run(root: Path, *, today: dt.date | None = None, mugs_dir: str = model.MUGS_DIR,
        series_file: str = model.SERIES_FILE, use_published: bool = True,
        check_images: bool = True) -> Report:
    """Validate the data under `root`. Never raises for bad data; read `Report.errors`."""
    today = today or dt.date.today()
    rep = Report()
    err = rep.errors.append

    # series.yaml
    series: list[Series] = []
    try:
        series = model.load_series(root / series_file)
    except ModelError as exc:
        err(f"{series_file}: {exc}")
    keys = {s.key for s in series}

    # mug files: shape
    validator = Draft202012Validator(model.load_schema("mug.schema.json"))
    mdir = root / mugs_dir
    files = sorted(mdir.iterdir()) if mdir.is_dir() else []
    if not mdir.is_dir():
        err(f"{mugs_dir}/: folder missing")
    valid: list[tuple[Path, dict]] = []
    for path in files:
        rel = f"{mugs_dir}/{path.name}"
        if path.is_dir() or path.name.startswith("."):
            continue
        if path.suffix != ".yaml":
            err(f"{rel}: only *.yaml files belong here")
            continue
        try:
            data = model.load_yaml(path)
        except ModelError as exc:
            err(f"{rel}: {exc}")
            continue
        problems = sorted(validator.iter_errors(data), key=lambda e: list(map(str, e.absolute_path)))
        for p in problems:
            err(f"{rel}: {_jpath(p)}: {p.message}")
        if not problems:
            valid.append((path, data))

    # cross-file rules
    max_year = today.year + 1
    by_id: dict[str, Mug] = {}
    for path, data in valid:
        rel = f"{mugs_dir}/{path.name}"
        mug = Mug.from_dict(data)
        e = lambda msg, rel=rel: err(f"{rel}: {msg}")  # noqa: E731
        if path.stem != mug.id:
            e(f"file name must be {mug.id}.yaml (id and file name match)")
        if mug.id in by_id:
            e(f"duplicate id {mug.id!r}")
        by_id[mug.id] = mug
        if mug.introduced > max_year:
            e(f"introduced {mug.introduced} is after next year ({max_year})")
        if mug.retired is not None:
            if mug.retired < mug.introduced:
                e(f"retired {mug.retired} is before introduced {mug.introduced}")
            if mug.retired > max_year:
                e(f"retired {mug.retired} is after next year ({max_year})")
        if mug.value:
            if mug.value["low"] > mug.value["high"]:
                e(f"value low {mug.value['low']} is above high {mug.value['high']}")
            if mug.value["low"] % 10 or mug.value["high"] % 10:
                rep.warnings.append(f"{rel}: value is not in steps of 10")
        if not model.is_real_date(mug.edited):
            e(f"edited {mug.edited!r} is not a real date")
        elif dt.date.fromisoformat(mug.edited) > today:
            e(f"edited {mug.edited} is in the future")
        if series and mug.series not in keys:
            e(f"series {mug.series!r} is not in {series_file} (have: {', '.join(sorted(keys))})")
        if check_images:
            for side in mug.photo_sides:
                img = root / model.PROCESSED_DIR / f"{mug.id}-{side}.webp"
                if not img.exists():
                    e(f"photo side {side!r} listed but {img.relative_to(root)} does not exist")
        if mug.draft_fields:
            e(f"draft_fields not empty ({', '.join(mug.draft_fields)}): confirm each field, then clear the list")
        for entry in mug.name_joints:
            if wrong := joints.problem(entry, [mug.name, *mug.names.values()]):
                e(wrong)
        if mug.photo_credit is not None and (wrong := credit.problem(mug.photo_credit)):
            e(wrong)
        shipped = [mug.name, *mug.names.values(), *mug.aliases, mug.designer or ""]
        if any(URL_ANY.search(t) for t in shipped):
            e("a URL in a name, aliases or designer: catalog text has no URLs")
        if mug.source_note and URL_HTTP.search(mug.source_note):
            e("source_note has an http:// URL (use https)")

    # merged ids
    for mug in by_id.values():
        if mug.replaced_by is None:
            continue
        rel = f"{mugs_dir}/{mug.id}.yaml"
        target = by_id.get(mug.replaced_by)
        if mug.replaced_by == mug.id:
            err(f"{rel}: replaced_by points to itself")
        elif target is None:
            err(f"{rel}: replaced_by {mug.replaced_by!r} is not a mug id")
        elif target.replaced_by is not None:
            err(f"{rel}: replaced_by {mug.replaced_by!r} is itself replaced; point at the live id")

    # published ids must not disappear
    if use_published:
        try:
            version, manifest, catalog = model.load_published(root)
        except ModelError as exc:
            err(f"published/: {exc}")
        else:
            rep.published_version, rep.published_catalog = version, catalog
            if manifest is not None and catalog is None:
                err("published/catalog.json is missing, so removed ids cannot be checked")
            if manifest is not None and catalog is not None:
                raw = (root / model.PUBLISHED_DIR / "catalog.json").read_bytes()
                rep.published_catalog_bytes = raw
                want = (manifest.get("catalog") or {}).get("sha256")
                if want and hashlib.sha256(raw).hexdigest() != want:
                    err("published/catalog.json does not match the sha256 in published/manifest.json")
            for gone in sorted(published_ids(catalog) - set(by_id)):
                err(
                    f"published id {gone!r} has no {mugs_dir}/{gone}.yaml: ids never disappear. "
                    f"If merged, keep the file and set replaced_by to the live id"
                )

    if rep.ok:
        rep.dataset = Dataset(series=series, mugs=sorted(by_id.values(), key=lambda m: m.id))
    return rep
