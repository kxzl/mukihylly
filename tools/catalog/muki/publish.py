"""`muki publish --dry-run`: diff dist/ against the last live state and print the deploy command.

Phase 1 never deploys. There is no Cloudflare account yet. The live site will be
https://catalog.mukihylly.app/ ; `published/` is only written by a real publish (later phase).
"""

from __future__ import annotations

import json
import shlex
from dataclasses import dataclass, field
from pathlib import Path
from typing import TextIO

from . import model
from .build import DIST, sha256

PROJECT = "mukihylly-catalog"
WRANGLER = ["npx", "wrangler", "pages", "deploy", DIST, "--project-name", PROJECT]
LIVE_URL = "https://catalog.mukihylly.app/manifest.json"


class PublishError(Exception):
    pass


@dataclass
class Diff:
    added: list[str] = field(default_factory=list)
    changed: dict[str, list[str]] = field(default_factory=dict)  # id -> changed field names
    removed: list[str] = field(default_factory=list)  # gone from `mugs` without a merge
    merged: dict[str, str] = field(default_factory=dict)  # old id -> live id, new since last time

    @property
    def empty(self) -> bool:
        return not (self.added or self.changed or self.removed or self.merged)


def diff_catalogs(old: dict | None, new: dict) -> Diff:
    d = Diff()
    old_mugs = {m["id"]: m for m in (old or {}).get("mugs", [])}
    new_mugs = {m["id"]: m for m in new["mugs"]}
    old_replaced = (old or {}).get("replaced", {})
    d.added = sorted(set(new_mugs) - set(old_mugs))
    for mid in sorted(set(new_mugs) & set(old_mugs)):
        fields = sorted(k for k in set(new_mugs[mid]) | set(old_mugs[mid]) if new_mugs[mid].get(k) != old_mugs[mid].get(k))
        if fields:
            d.changed[mid] = fields
    d.merged = {k: v for k, v in sorted(new["replaced"].items()) if old_replaced.get(k) != v}
    d.removed = sorted(set(old_mugs) - set(new_mugs) - set(new["replaced"]))
    return d


def _read_dist(root: Path) -> tuple[dict, dict, dict[str, int]]:
    dist = root / DIST
    mpath = dist / "manifest.json"
    if not mpath.exists():
        raise PublishError("dist/manifest.json missing: run `muki build` first")
    manifest = model.load_json(mpath)
    cat_path = dist / manifest["catalog"]["url"]
    if not cat_path.exists():
        raise PublishError(f"dist/{cat_path.name} missing: run `muki build` again")
    raw = cat_path.read_bytes()
    if sha256(raw) != manifest["catalog"]["sha256"] or len(raw) != manifest["catalog"]["bytes"]:
        raise PublishError("dist/ is damaged: catalog sha256 or size differs from manifest.json. Run `muki build`")
    sizes = {p.relative_to(dist).as_posix(): p.stat().st_size for p in sorted(dist.rglob("*")) if p.is_file()}
    return manifest, json.loads(raw), sizes


def dry_run(root: Path, out: TextIO) -> int:
    """Print what a publish would change. Returns a process exit code. Writes nothing."""
    p = lambda s="": print(s, file=out)  # noqa: E731
    try:
        manifest, catalog, sizes = _read_dist(root)
        live_version, live_manifest, live_catalog = model.load_published(root)
    except (PublishError, model.ModelError, KeyError) as exc:
        p(f"error: {exc}")
        return 1
    if manifest["version"] != live_version + 1:
        p(f"error: dist/ is version {manifest['version']} but the live version is {live_version}. Run `muki build` again.")
        return 1
    if live_manifest is not None and live_catalog is None:
        p("error: published/catalog.json is missing, cannot diff")
        return 1

    d = diff_catalogs(live_catalog, catalog)
    p(f"Dry run: version {live_version} -> {manifest['version']}  (updated {manifest['updated']}, schema {manifest['schema']})")
    p(f"Mugs: {len(catalog['mugs'])} live, {len(catalog['replaced'])} merged away")
    names = {m["id"]: m["name"] for m in catalog["mugs"]}
    if d.empty:
        p("No mug changes since the live catalog.")
    for mid in d.added:
        p(f"  added    {mid}  {names[mid]}")
    for mid, fields in d.changed.items():
        p(f"  changed  {mid}  ({', '.join(fields)})")
    for old, new in d.merged.items():
        p(f"  merged   {old} -> {new}")
    for mid in d.removed:
        p(f"  REMOVED  {mid}  (check should have blocked this)")
    img = manifest["images"]
    p(f"Images: enabled={str(img['enabled']).lower()}, hidden={len(img['hidden'])}")
    p(f"Files: {len(sizes)}, {sum(sizes.values())} bytes")
    for name, size in sizes.items():
        p(f"  {size:>9}  {name}")
    p()
    p("Deploy command (not run, phase 1 never deploys):")
    p("  " + " ".join(shlex.quote(a) for a in WRANGLER))
    p(f"Live URL once the Cloudflare project and domain exist: {LIVE_URL}")
    return 0
