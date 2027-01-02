"""Data model: YAML loading, id rules, the Mug record and its catalog form.

Source of truth is `mugs/<id>.yaml` plus `series.yaml`. Shape checks live in
`schema/mug.schema.json`; cross-file rules live in `check.py`.
"""

from __future__ import annotations

import datetime as dt
import json
import re
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml

SCHEMA = 2
MIN_YEAR = 1990
ID_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
EDITIONS = ("regular", "seasonal", "limited", "special", "exclusive")
SEASONS = ("spring", "summer", "autumn", "winter")
SIDES = ("a", "b")
LANGS = ("nb", "fi", "sv")  # shown-name languages besides English; the app falls back to English

HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parent
SCHEMA_DIR = "schema"
MUGS_DIR = "mugs"
SERIES_FILE = "series.yaml"
PUBLISHED_DIR = "published"
PROCESSED_DIR = Path("build") / "processed"  # phase 2 writes <id>-<side>.webp here


class ModelError(Exception):
    """A file could not be read or has the wrong shape."""


class _Loader(yaml.SafeLoader):
    """SafeLoader that keeps dates as plain strings and rejects duplicate keys."""


_Loader.yaml_implicit_resolvers = {
    ch: [(tag, rx) for tag, rx in resolvers if tag != "tag:yaml.org,2002:timestamp"]
    for ch, resolvers in yaml.SafeLoader.yaml_implicit_resolvers.items()
}


def _construct_mapping(loader: _Loader, node: yaml.MappingNode, deep: bool = False) -> dict:
    seen: set[Any] = set()
    for key_node, _ in node.value:
        key = loader.construct_object(key_node, deep=True)
        if key in seen:
            raise yaml.constructor.ConstructorError(
                None, None, f"duplicate key {key!r}", key_node.start_mark
            )
        seen.add(key)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)


_Loader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping)


def load_yaml(path: Path) -> Any:
    try:
        return yaml.load(path.read_text(encoding="utf-8"), Loader=_Loader)
    except (OSError, UnicodeDecodeError) as exc:
        raise ModelError(f"cannot read: {exc}") from exc
    except yaml.YAMLError as exc:
        raise ModelError(f"bad YAML: {str(exc).replace(chr(10), ' ')}") from exc


def load_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ModelError(f"cannot read JSON {path.name}: {exc}") from exc


def load_schema(name: str) -> dict:
    return load_json(DEFAULT_ROOT / SCHEMA_DIR / name)


@dataclass(frozen=True)
class Series:
    key: str
    name: str
    prefix: str
    names: dict[str, str] = field(default_factory=dict)  # language code -> display name


@dataclass(frozen=True)
class Mug:
    id: str
    name: str
    introduced: int
    series: str
    edition: str
    photo_sides: tuple[str, ...]
    photo_source: str  # own or borrowed
    edited: str
    aliases: tuple[str, ...] = ()
    retired: int | None = None
    designer: str | None = None
    season: str | None = None
    volume_dl: float | None = None
    value: dict | None = None
    source_note: str | None = None
    draft_fields: tuple[str, ...] = ()
    replaced_by: str | None = None
    names: dict[str, str] = field(default_factory=dict)  # language code -> name (name_nb, name_fi, name_sv)
    name_joints: tuple[str, ...] = ()
    photo_credit: str | None = None  # the name shown with a contributed photo; "" = no name given

    @classmethod
    def from_dict(cls, d: dict) -> Mug:
        """Build from a dict that already passed mug.schema.json."""
        photo = d["photo"]
        return cls(
            id=d["id"],
            name=d["name"],
            introduced=d["introduced"],
            series=d["series"],
            edition=d["edition"],
            photo_sides=tuple(photo["sides"]),
            photo_source=photo["credit"],
            photo_credit=d.get("photo_credit"),
            edited=d["edited"],
            aliases=tuple(d.get("aliases") or ()),
            retired=d.get("retired"),
            designer=d.get("designer"),
            season=d.get("season"),
            volume_dl=d.get("volume_dl"),
            value=dict(d["value"]) if d.get("value") else None,
            source_note=d.get("source_note"),
            draft_fields=tuple(d.get("draft_fields") or ()),
            replaced_by=d.get("replaced_by"),
            names={c: d[f"name_{c}"] for c in LANGS if d.get(f"name_{c}")},
            name_joints=tuple(d.get("name_joints") or ()),
        )

    def to_catalog(self, series_name: str, series_names: dict[str, str] | None = None) -> dict:
        """The shipped form. Left out: source_note, photo, draft_fields, edited, replaced_by."""
        out: dict[str, Any] = {
            "id": self.id,
            "name": self.name,
            "introduced": self.introduced,
            "year": self.introduced,  # schema 1 mirror
            "series": series_name,  # schema 1 shape: the display name
            "series_id": self.series,
            "edition": self.edition,
        }
        for c in LANGS:
            if c in self.names:
                out[f"name_{c}"] = self.names[c]
            if series_names and c in series_names:
                out[f"series_{c}"] = series_names[c]
        if self.name_joints:
            out["name_joints"] = list(self.name_joints)
        if self.photo_credit is not None:
            out["photo_credit"] = self.photo_credit
        if self.aliases:
            out["aliases"] = list(self.aliases)
        if self.retired is not None:
            out["retired"] = self.retired
        if self.designer:
            out["designer"] = self.designer
        if self.season:
            out["season"] = self.season
        if self.volume_dl is not None:
            out["volume_dl"] = self.volume_dl
        if self.value:
            out["value"] = dict(self.value)
            out["value_hint"] = dict(self.value)  # schema 1 mirror
        return out


def parse_series(data: Any) -> list[Series]:
    """Parse series.yaml content. Raises ModelError with a plain message."""
    if not isinstance(data, dict) or set(data) != {"series"} or not isinstance(data["series"], list):
        raise ModelError("must be a mapping with one key, `series`, holding a list")
    out: list[Series] = []
    keys: set[str] = set()
    prefixes: set[str] = set()
    for i, item in enumerate(data["series"]):
        where = f"series[{i}]"
        allowed = {"key", "name", "prefix", *(f"name_{c}" for c in LANGS)}
        if not isinstance(item, dict) or not {"key", "name", "prefix"} <= set(item) <= allowed:
            raise ModelError(f"{where}: needs key, name, prefix, and may have {', '.join(sorted(allowed - {'key', 'name', 'prefix'}))}")
        key, name, prefix = item["key"], item["name"], item["prefix"]
        names = {c: item[f"name_{c}"].strip() for c in LANGS if isinstance(item.get(f"name_{c}"), str) and item[f"name_{c}"].strip()}
        if any(f"name_{c}" in item and c not in names for c in LANGS):
            raise ModelError(f"{where}: a translated name must be a non-empty string")
        if not (isinstance(key, str) and ID_RE.match(key)):
            raise ModelError(f"{where}: bad key {key!r}")
        if not (isinstance(name, str) and name.strip()):
            raise ModelError(f"{where}: empty name")
        if not (isinstance(prefix, str) and re.fullmatch(r"[a-z0-9]{1,6}", prefix)):
            raise ModelError(f"{where}: prefix must be 1 to 6 characters of a-z0-9, got {prefix!r}")
        if key in keys:
            raise ModelError(f"{where}: duplicate key {key!r}")
        if prefix in prefixes:
            raise ModelError(f"{where}: duplicate prefix {prefix!r}")
        keys.add(key)
        prefixes.add(prefix)
        out.append(Series(key, name.strip(), prefix, names))
    return out


def load_series(path: Path) -> list[Series]:
    return parse_series(load_yaml(path))


def slugify(text: str) -> str:
    """ASCII slug of [a-z0-9-]. Nordic letters fold to their plain form."""
    text = text.replace("æ", "ae").replace("Æ", "AE").replace("ø", "o").replace("Ø", "O")
    text = text.replace("ß", "ss").replace("đ", "d").replace("ł", "l")
    text = unicodedata.normalize("NFKD", text)
    text = "".join(c for c in text if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def suggest_id(name: str, year: int, series: Series | None, existing: set[str]) -> str:
    """`<prefix>-<year>-<slug>`, with -2, -3 ... when taken. Edit it by hand to shorten."""
    slug = slugify(name)
    if not slug:
        raise ModelError("name has no letters or digits to build an id from")
    parts = [series.prefix] if series else []
    base = "-".join([*parts, str(year), slug])
    candidate, n = base, 2
    while candidate in existing:
        candidate = f"{base}-{n}"
        n += 1
    return candidate


def scaffold_yaml(mug_id: str, name: str, year: int, series_key: str, edited: str) -> str:
    """Text of a fresh mugs/<id>.yaml. Strings are JSON-quoted, which is valid YAML."""
    q = lambda s: json.dumps(s, ensure_ascii=False)  # noqa: E731
    return (
        f"id: {mug_id}\n"
        f"name: {q(name)}\n"
        f"aliases: []              # other-language names, for search\n"
        f"introduced: {year}\n"
        f"retired: null            # last year sold; null = still sold\n"
        f"designer: null\n"
        f"series: {series_key}\n"
        f"edition: regular         # regular|seasonal|limited|special|exclusive\n"
        f"season: null             # spring|summer|autumn|winter|null\n"
        f"volume_dl: null\n"
        f"value: null              # {{low: 30, high: 50, currency: EUR, as_of: 2026-11}}\n"
        f"photo: {{sides: [], credit: own}}   # sides: [a, b] once photos are processed\n"
        f"source_note: null        # never shipped: where you checked the facts\n"
        f"draft_fields: []         # must be empty to build\n"
        f"replaced_by: null        # set when this id is merged into another\n"
        f"edited: {edited}\n"
    )


def is_real_date(text: str) -> bool:
    try:
        dt.date.fromisoformat(text)
    except ValueError:
        return False
    return True


def load_published(root: Path) -> tuple[int, dict | None, dict | None]:
    """(version, manifest, catalog) of the last live state; (0, None, None) if never published."""
    pdir = root / PUBLISHED_DIR
    mpath, cpath = pdir / "manifest.json", pdir / "catalog.json"
    if not mpath.exists():
        return 0, None, None
    manifest = load_json(mpath)
    if not isinstance(manifest, dict) or not isinstance(manifest.get("version"), int):
        raise ModelError("published/manifest.json has no integer `version`")
    catalog = load_json(cpath) if cpath.exists() else None
    return manifest["version"], manifest, catalog
