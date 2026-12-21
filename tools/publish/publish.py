"""Publish the built local catalog to the public host, roll back, take a picture down.

    uv run --extra r2 python -I publish.py publish   --src DIR [--dry-run]
    uv run --extra r2 python -I publish.py rollback  [--to N] [--dry-run]
    uv run --extra r2 python -I publish.py takedown  MUG_ID --src DIR [--reason TEXT] [--no-publish]
    uv run --extra r2 python -I publish.py images    on|off
    uv run --extra r2 python -I publish.py status

Layout on the host (every object but `manifest.json`, `denylist.json` and `releases/` is immutable):

    catalog.vN.json           the catalog, with `version` N inside (the app adopts only a higher version)
    images.<sha12>.pack       the image pack, named by its content
    catalog.<sha12>.vec       the quick-scan vectors
    model.<sha12>.tflite      the quick-scan model
    sponsors.<sha12>.json     the names for the app's "Thank you, sponsors" page (optional, from SRC/sponsors.json)
    scenes.<sha12>.pack       the free scene pack (optional, from SRC/scenes.pack, built by tools/scenes/build_pack.py)
    releases/vN.json          the manifest of release N plus facts needed to roll back or take down
    denylist.json             mug ids whose picture must never be published again
    manifest.json             written last

Order of a publish: check the local folder, upload new objects, read every one back (through the public URL when
given), write `releases/vN.json` and `denylist.json`, write `manifest.json` last, read it back, prune. A failure
before the manifest write leaves the live manifest untouched. A failed read-back of the manifest restores the old one.

Credentials: the standard secret folder `~/.config/mukihylly-r2/` (files `account_id`, `access_key_id`,
`secret_access_key`), or the environment variables MUKI_R2_ACCOUNT_ID, MUKI_R2_ACCESS_KEY_ID,
MUKI_R2_SECRET_ACCESS_KEY. Nothing is printed. Bucket and public URL: `--bucket` / `--public-url` or MUKI_R2_BUCKET /
MUKI_PUBLIC_URL.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import struct
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

DEFAULT_BUCKET = "mukihylly-catalog-public"
KEEP = 10
MIN_AGE = 60  # seconds: a file changed more recently means a rebake may be running
CACHE_FOREVER = "public, max-age=31536000, immutable"
CACHE_MANIFEST = "public, max-age=60, must-revalidate"
CACHE_NONE = "no-cache"
JSON = "application/json"
BIN = "application/octet-stream"


class PublishError(Exception):
    pass


def sha256(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def dumps(obj) -> bytes:
    """Compact, deterministic JSON bytes for the catalog and manifest."""
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode()


# ---------------------------------------------------------------- stores


class DirStore:
    """A folder as a host. Used by the tests and for a staging run (`--store dir:PATH`)."""

    def __init__(self, root: Path):
        self.root = Path(root)

    def _p(self, key: str) -> Path:
        return self.root / key

    def get(self, key: str) -> bytes | None:
        p = self._p(key)
        return p.read_bytes() if p.is_file() else None

    def put(self, key: str, data: bytes, content_type: str = BIN, cache_control: str = CACHE_NONE) -> None:
        p = self._p(key)
        p.parent.mkdir(parents=True, exist_ok=True)
        tmp = p.with_name(p.name + ".part")
        tmp.write_bytes(data)
        tmp.replace(p)

    def size(self, key: str) -> int | None:
        p = self._p(key)
        return p.stat().st_size if p.is_file() else None

    def delete(self, key: str) -> None:
        self._p(key).unlink(missing_ok=True)

    def list(self, prefix: str = "") -> list[str]:
        if not self.root.exists():
            return []
        keys = [p.relative_to(self.root).as_posix() for p in self.root.rglob("*") if p.is_file()]
        return sorted(k for k in keys if k.startswith(prefix))


class S3Store:
    """An R2 (or other S3 compatible) bucket. boto3 is imported here only."""

    def __init__(self, bucket: str, endpoint: str, key_id: str, secret: str):
        import boto3
        from botocore.config import Config

        self.bucket = bucket
        self.s3 = boto3.client(
            "s3",
            endpoint_url=endpoint,
            aws_access_key_id=key_id,
            aws_secret_access_key=secret,
            region_name="auto",
            config=Config(signature_version="s3v4", retries={"max_attempts": 5, "mode": "standard"}),
        )

    @staticmethod
    def _missing(e: Exception) -> bool:
        code = getattr(e, "response", {}).get("Error", {}).get("Code", "")
        return code in ("404", "NoSuchKey", "NotFound")

    def get(self, key: str) -> bytes | None:
        try:
            return self.s3.get_object(Bucket=self.bucket, Key=key)["Body"].read()
        except Exception as e:
            if self._missing(e):
                return None
            raise

    def put(self, key: str, data: bytes, content_type: str = BIN, cache_control: str = CACHE_NONE) -> None:
        self.s3.put_object(Bucket=self.bucket, Key=key, Body=data, ContentType=content_type, CacheControl=cache_control)

    def size(self, key: str) -> int | None:
        try:
            return self.s3.head_object(Bucket=self.bucket, Key=key)["ContentLength"]
        except Exception as e:
            if self._missing(e):
                return None
            raise

    def delete(self, key: str) -> None:
        self.s3.delete_object(Bucket=self.bucket, Key=key)

    def list(self, prefix: str = "") -> list[str]:
        keys: list[str] = []
        token = None
        while True:
            kw = {"Bucket": self.bucket, "Prefix": prefix}
            if token:
                kw["ContinuationToken"] = token
            r = self.s3.list_objects_v2(**kw)
            keys += [o["Key"] for o in r.get("Contents", [])]
            if not r.get("IsTruncated"):
                return sorted(keys)
            token = r["NextContinuationToken"]


def _secret(name: str, env: str) -> str:
    v = os.environ.get(env)
    if v:
        return v.strip()
    p = Path.home() / ".config/mukihylly-r2" / name
    if p.is_file():
        return p.read_text().strip()
    raise PublishError(
        f"no credentials: put the file {p} (or set {env}). See docs/plans/catalog-auto-m0-m1.md, 'Owner steps'."
    )


def open_store(spec: str | None, bucket: str) -> DirStore | S3Store:
    if spec and spec.startswith("dir:"):
        return DirStore(Path(spec[4:]))
    account = _secret("account_id", "MUKI_R2_ACCOUNT_ID")
    return S3Store(
        bucket,
        f"https://{account}.r2.cloudflarestorage.com",
        _secret("access_key_id", "MUKI_R2_ACCESS_KEY_ID"),
        _secret("secret_access_key", "MUKI_R2_SECRET_ACCESS_KEY"),
    )


def http_fetcher(base: str) -> Callable[[str], bytes | None]:
    """Reads an object through the public URL, anonymously, like the app does."""
    base = base.rstrip("/") + "/"

    def fetch(key: str) -> bytes | None:
        # A query string on the manifest keeps a cache from answering with the old one.
        url = base + key + (f"?cb={time.time_ns()}" if key == "manifest.json" else "")
        req = urllib.request.Request(url, headers={"User-Agent": "mukihylly-publish/1", "Cache-Control": "no-cache"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            raise PublishError(f"GET {base + key}: HTTP {e.code}") from e
        except OSError as e:
            raise PublishError(f"GET {base + key}: {e}") from e

    return fetch


# ---------------------------------------------------------------- local inputs


def read_pack_names(pack: bytes) -> list[dict]:
    if pack[:4] != b"MKHP":
        raise PublishError("the image pack does not start with MKHP")
    n = struct.unpack(">I", pack[4:8])[0]
    return json.loads(pack[8 : 8 + n])["entries"]


def pack_without(pack: bytes, drop: set[str]) -> bytes:
    """The same pack with some entries left out (offsets rewritten, other bytes unchanged)."""
    n = struct.unpack(">I", pack[4:8])[0]
    entries = json.loads(pack[8 : 8 + n])["entries"]
    base = 8 + n
    kept, blobs, off = [], [], 0
    for e in entries:
        if e["name"] in drop:
            continue
        blob = pack[base + e["offset"] : base + e["offset"] + e["length"]]
        kept.append({**e, "offset": off, "length": len(blob)})
        blobs.append(blob)
        off += len(blob)
    header = json.dumps({"entries": kept}, ensure_ascii=False, separators=(",", ":")).encode()
    return b"MKHP" + struct.pack(">I", len(header)) + header + b"".join(blobs)


@dataclass
class VecInfo:
    model_id: str
    model_bytes: int
    model_sha8: bytes
    count: int
    ids: list[str]


def parse_vec(b: bytes) -> VecInfo:
    try:
        if b[:4] != b"MKVC" or struct.unpack("<H", b[4:6])[0] != 2:
            raise PublishError("catalog.vec is not a version 2 vector file")
        p = 6
        (n,) = struct.unpack("<H", b[p : p + 2])
        p += 2
        model_id = b[p : p + n].decode()
        p += n
        (model_bytes,) = struct.unpack("<I", b[p : p + 4])
        p += 4
        sha8 = b[p : p + 8]
        p += 8
        p += 3  # dims u16, dtype u8
        count, id_count = struct.unpack("<II", b[p : p + 8])
        p += 8 + 8  # count, id count, T, M
        ids = []
        for _ in range(id_count):
            (n,) = struct.unpack("<H", b[p : p + 2])
            p += 2
            ids.append(b[p : p + n].decode())
            p += n
        return VecInfo(model_id, model_bytes, sha8, count, ids)
    except (struct.error, UnicodeDecodeError, IndexError) as e:
        raise PublishError(f"catalog.vec is cut off or damaged: {e}") from e


def core_sha(catalog: dict) -> str:
    """Hash of the catalog without `version` and `updated`: tells whether anything changed."""
    core = {k: v for k, v in catalog.items() if k not in ("version", "updated")}
    return sha256(json.dumps(core, sort_keys=True, ensure_ascii=False).encode())


@dataclass
class Local:
    catalog: dict
    pack: bytes
    vec: bytes | None
    model: bytes | None
    denylist: list[dict]
    images_version: int = 1  # from the local manifest: the first publish continues what phones were given by hand
    sponsors: bytes | None = None  # SRC/sponsors.json, checked; None when the folder has none
    scenes: bytes | None = None  # SRC/scenes.pack, checked; None when the folder has none
    warnings: list[str] = field(default_factory=list)


def check_sponsors(b: bytes, where: str = "sponsors.json") -> None:
    """The list the app shows: schema 1, a list of {name: text}. A bad one is never published."""
    try:
        doc = json.loads(b)
    except (json.JSONDecodeError, UnicodeDecodeError) as e:
        raise PublishError(f"{where} is not JSON: {e}") from e
    items = doc.get("sponsors") if isinstance(doc, dict) else None
    if not isinstance(doc, dict) or doc.get("schema") != 1 or not isinstance(items, list):
        raise PublishError(f"{where}: expected schema 1 and a sponsors list")
    if len(b) > MAX_SPONSORS_BYTES:
        raise PublishError(f"{where} is {len(b)} bytes, over {MAX_SPONSORS_BYTES}")
    for i in items:
        if not isinstance(i, dict) or not isinstance(i.get("name"), str) or not i["name"].strip():
            raise PublishError(f"{where}: every sponsor needs a name")


SCENE_INDEX = "scenes-pack.json"
MAX_SCENES_BYTES = 60_000_000
SCENE_STYLES = ("pencil", "ink")


def check_scene_pack(b: bytes, where: str = "scenes.pack") -> list[str]:
    """The free scene pack: an MKHP pack whose `scenes-pack.json` entry lists scenes like assets/scenes/scenes.json,
    and whose other entries are exactly the files those scenes name, each under `<scene id>/`. Returns the scene ids.
    A bad pack is never published: the app would refuse it anyway, so the row would only fail."""
    if len(b) > MAX_SCENES_BYTES:
        raise PublishError(f"{where} is {len(b)} bytes, over {MAX_SCENES_BYTES}")
    try:
        if b[:4] != b"MKHP":
            raise PublishError(f"{where} does not start with MKHP")
        n = struct.unpack(">I", b[4:8])[0]
        entries = json.loads(b[8 : 8 + n])["entries"]
        base = 8 + n
        by_name = {e["name"]: e for e in entries}
        if len(by_name) != len(entries):
            raise PublishError(f"{where}: repeated entry name")
        for e in entries:
            if e["offset"] < 0 or e["length"] < 0 or base + e["offset"] + e["length"] > len(b):
                raise PublishError(f"{where}: entry {e['name']} is outside the file")
        idx = by_name.get(SCENE_INDEX)
        if idx is None:
            raise PublishError(f"{where} has no {SCENE_INDEX}")
        doc = json.loads(b[base + idx["offset"] : base + idx["offset"] + idx["length"]])
    except PublishError:
        raise
    except (ValueError, KeyError, TypeError, struct.error) as e:
        raise PublishError(f"{where} is damaged: {e}") from e
    scenes = doc.get("scenes") if isinstance(doc, dict) else None
    if not isinstance(doc, dict) or doc.get("schema") != 1 or not isinstance(scenes, list) or not scenes:
        raise PublishError(f"{where}: {SCENE_INDEX} needs schema 1 and a scenes list")
    ids, named = [], {SCENE_INDEX}
    for sc in scenes:
        sid = sc.get("id") if isinstance(sc, dict) else None
        if not isinstance(sid, str) or not sid or not all(c.isascii() and (c.isalnum() or c == "-") for c in sid):
            raise PublishError(f"{where}: a scene has no plain id")
        if sid in ids:
            raise PublishError(f"{where}: scene {sid} is listed twice")
        ids.append(sid)
        if not isinstance(sc.get("title"), str) or not sc["title"].strip() or sc.get("style") not in SCENE_STYLES:
            raise PublishError(f"{where}: scene {sid} needs a title and a style ({'/'.join(SCENE_STYLES)})")
        for block in ("diorama", "diorama_dark"):
            art = sc.get(block)
            if not isinstance(art, dict) or not isinstance(art.get("sky"), str) or not isinstance(art.get("strips"), list):
                raise PublishError(f"{where}: scene {sid} has no {block} block with a sky and strips")
            files = [art["sky"]]
            for st in art["strips"]:
                if not isinstance(st, dict) or not isinstance(st.get("file"), str):
                    raise PublishError(f"{where}: scene {sid} has a strip with no file")
                files.append(st["file"])
                if st.get("shadow") is not None:
                    files.append(st["shadow"])
            for f in files:
                if not isinstance(f, str) or not f.startswith(f"{sid}/") or ".." in f.split("/"):
                    raise PublishError(f"{where}: scene {sid} names {f!r}, outside its own folder")
                if f not in by_name:
                    raise PublishError(f"{where}: scene {sid} names {f}, which the pack does not hold")
                named.add(f)
    extra = sorted(set(by_name) - named)
    if extra:
        raise PublishError(f"{where}: entries no scene names: {extra[:5]}")
    return ids


def load_local(src: Path, *, min_age: float = MIN_AGE, recognition: bool = True, now: float | None = None) -> Local:
    """Reads and checks the build folder. Refuses a folder a rebake may be rewriting."""
    src = Path(src)
    warnings: list[str] = []
    need = ["catalog.json", "images.pack", "manifest.json"]
    rec = src / "recognition"
    if recognition:
        need += ["recognition/catalog.vec", "recognition/model.tflite"]
    for n in need:
        if not (src / n).is_file():
            raise PublishError(f"missing {src / n}")
    now = time.time() if now is None else now
    optional = [n for n in ("sponsors.json", "scenes.pack") if (src / n).is_file()]
    young = [n for n in need + optional if now - (src / n).stat().st_mtime < min_age]
    if young:
        raise PublishError(f"changed in the last {min_age:.0f} s, a rebake may be running: {', '.join(young)}")
    cat_b = (src / "catalog.json").read_bytes()
    pack = (src / "images.pack").read_bytes()
    man = json.loads((src / "manifest.json").read_bytes())
    files = man.get("files", {})
    if files.get("catalog", {}).get("sha256") != sha256(cat_b) or files.get("images", {}).get("sha256") != sha256(pack):
        raise PublishError(
            "local manifest.json does not match catalog.json and images.pack (sha256): a rebake is mid-way or "
            "finish.py was not run"
        )
    catalog = json.loads(cat_b)
    mugs = catalog.get("mugs")
    if catalog.get("schema") not in (1, 2) or not isinstance(mugs, list) or not isinstance(catalog.get("version"), int):
        raise PublishError("catalog.json: unexpected schema, mugs or version")
    ids = [m["id"] for m in mugs]
    if len(set(ids)) != len(ids):
        raise PublishError("catalog.json: repeated mug id")
    names = {e["name"] for e in read_pack_names(pack)}
    wanted = {m["image"] for m in mugs if m.get("image")}
    if wanted - names:
        raise PublishError(f"catalog images missing from the pack: {sorted(wanted - names)[:5]}")
    if names - wanted:
        raise PublishError(f"pack entries no mug points at: {sorted(names - wanted)[:5]}")
    deny = []
    dp = src / "denylist.json"
    if dp.is_file():
        deny = json.loads(dp.read_text())["entries"]
    blocked = {d["id"] for d in deny}
    bad = [m["id"] for m in mugs if m["id"] in blocked and m.get("image")]
    if bad:
        raise PublishError(f"denylisted mugs still have a picture: {bad}")
    vec = model = None
    if recognition:
        vec = (rec / "catalog.vec").read_bytes()
        model = (rec / "model.tflite").read_bytes()
        info = parse_vec(vec)
        if info.model_bytes != len(model) or info.model_sha8 != hashlib.sha256(model).digest()[:8]:
            raise PublishError("catalog.vec was made with another model than recognition/model.tflite")
        unknown = sorted(set(info.ids) - set(ids))
        if unknown:
            raise PublishError(f"catalog.vec names mugs the catalog does not have: {unknown[:5]}")
        lacking = sorted(wanted_ids(mugs) - set(info.ids))
        if lacking:
            warnings.append(f"{len(lacking)} mugs with a picture have no vector (quick scan cannot find them): {lacking[:5]}")
    iv = files.get("images", {}).get("version")
    sponsors = None
    sp = src / "sponsors.json"
    if sp.is_file():
        sponsors = sp.read_bytes()
        check_sponsors(sponsors, str(sp))
    scenes = None
    sc = src / "scenes.pack"
    if sc.is_file():
        scenes = sc.read_bytes()
        check_scene_pack(scenes, str(sc))
    return Local(
        catalog, pack, vec, model, deny, iv if isinstance(iv, int) and iv > 0 else 1, sponsors, scenes, warnings
    )


def wanted_ids(mugs: list[dict]) -> set[str]:
    return {m["id"] for m in mugs if m.get("image")}


# ---------------------------------------------------------------- the host


def kind_of(key: str) -> tuple[str, str]:
    """(content type, cache control) for a key."""
    if key == "manifest.json":
        return JSON, CACHE_MANIFEST
    if key == "denylist.json" or key.startswith("releases/"):
        return JSON, CACHE_NONE
    return (JSON if key.endswith(".json") else BIN), CACHE_FOREVER


OBJECT_PATTERNS = (
    ("catalog.v", ".json"), ("images.", ".pack"), ("catalog.", ".vec"), ("model.", ".tflite"), ("sponsors.", ".json"),
    ("scenes.", ".pack"),
)
MAX_SPONSORS_BYTES = 200_000


def is_release_object(key: str) -> bool:
    return "/" not in key and any(key.startswith(a) and key.endswith(b) for a, b in OBJECT_PATTERNS)


class Host:
    """The store plus the public read path."""

    def __init__(self, store, fetch: Callable[[str], bytes | None] | None = None):
        self.store = store
        self.fetch = fetch or store.get

    def manifest(self) -> dict | None:
        b = self.store.get("manifest.json")
        return json.loads(b) if b else None

    def releases(self) -> dict[int, dict]:
        out = {}
        for k in self.store.list("releases/"):
            b = self.store.get(k)
            if b:
                r = json.loads(b)
                out[r["version"]] = r
        return dict(sorted(out.items()))

    def denylist(self) -> list[dict]:
        b = self.store.get("denylist.json")
        return json.loads(b)["entries"] if b else []


def merge_deny(a: list[dict], b: list[dict]) -> list[dict]:
    seen, out = set(), []
    for e in a + b:
        if e["id"] not in seen:
            seen.add(e["id"])
            out.append(e)
    return sorted(out, key=lambda e: e["id"])


@dataclass
class Release:
    """Everything one publish writes."""

    version: int
    manifest: dict
    objects: dict[str, bytes]  # content objects (immutable)
    record: dict
    deny: list[dict]


def today() -> str:
    return dt.date.today().isoformat()


def build_release(
    catalog: dict,
    pack: bytes,
    vec: bytes | None,
    model: bytes | None,
    *,
    version: int,
    images_version: int,
    images_enabled: bool,
    deny: list[dict],
    updated: str | None = None,
    sponsors: bytes | None = None,
    scenes: bytes | None = None,
    scenes_version: int = 1,
) -> Release:
    cat = {**catalog, "version": version, "updated": updated or today()}
    cat_b = dumps(cat)
    objects = {f"catalog.v{version}.json": cat_b}
    files = {"catalog": {"url": f"catalog.v{version}.json", "sha256": sha256(cat_b), "bytes": len(cat_b)}}
    pk = f"images.{sha256(pack)[:12]}.pack"
    objects[pk] = pack
    files["images"] = {"url": pk, "sha256": sha256(pack), "bytes": len(pack), "version": images_version}
    if vec is not None and model is not None:
        vk, mk = f"catalog.{sha256(vec)[:12]}.vec", f"model.{sha256(model)[:12]}.tflite"
        objects[vk], objects[mk] = vec, model
        files["vectors"] = {"url": vk, "sha256": sha256(vec), "bytes": len(vec)}
        files["model"] = {"url": mk, "sha256": sha256(model), "bytes": len(model)}
    if sponsors is not None:
        sk = f"sponsors.{sha256(sponsors)[:12]}.json"
        objects[sk] = sponsors
        files["sponsors"] = {"url": sk, "sha256": sha256(sponsors), "bytes": len(sponsors)}
    if scenes is not None:
        ck = f"scenes.{sha256(scenes)[:12]}.pack"
        objects[ck] = scenes
        files["scenes"] = {"url": ck, "sha256": sha256(scenes), "bytes": len(scenes), "version": scenes_version}
    manifest = {
        "schema": 1,
        "version": version,
        "updated": cat["updated"],
        "images_enabled": images_enabled,
        "files": files,
    }
    record = {
        "version": version,
        "published": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "manifest": manifest,
        "image_names": sorted(e["name"] for e in read_pack_names(pack)),
        "content": {"catalog_core": core_sha(catalog), "images": sha256(pack)}
        | ({"vectors": sha256(vec), "model": sha256(model)} if vec is not None and model is not None else {})
        | ({"sponsors": sha256(sponsors)} if sponsors is not None else {})
        | ({"scenes": sha256(scenes)} if scenes is not None else {}),
        "mugs": len(catalog["mugs"]),
    }
    return Release(version, manifest, objects, record, deny)


def content_of(manifest_or_record: dict) -> dict:
    return manifest_or_record.get("content", {})


def verify_roundtrip(host: Host, rel: Release) -> None:
    """Reads every file of the manifest the way the app does and checks size and sha256. Parses the catalog."""
    m_bytes = host.fetch("manifest.json")
    if m_bytes is None:
        raise PublishError("manifest.json cannot be read back")
    m = json.loads(m_bytes)
    if m["version"] != rel.version:
        raise PublishError(f"manifest.json reads back as version {m['version']}, expected {rel.version}")
    for name, f in m["files"].items():
        b = host.fetch(f["url"])
        if b is None:
            raise PublishError(f"{name}: {f['url']} cannot be read")
        if sha256(b) != f["sha256"] or ("bytes" in f and len(b) != f["bytes"]):
            raise PublishError(f"{name}: {f['url']} reads back with another hash or size")
        if name == "sponsors":
            check_sponsors(b, f["url"])
        if name == "scenes":
            check_scene_pack(b, f["url"])
        if name == "catalog":
            cat = json.loads(b)
            if cat["version"] != m["version"]:
                raise PublishError("catalog.version differs from manifest.version")
            if m["files"]["images"]:
                names = set(rel.record["image_names"])
                miss = [x["image"] for x in cat["mugs"] if x.get("image") and x["image"] not in names]
                if miss:
                    raise PublishError(f"catalog images missing in the pack: {miss[:5]}")


def release(host: Host, rel: Release, *, keep: int = KEEP, log=print) -> None:
    """Uploads, verifies, flips the manifest last, prunes."""
    store = host.store
    old_manifest_b = store.get("manifest.json")
    for key, data in rel.objects.items():
        immutable_content = not key.startswith("catalog.v")
        if immutable_content and store.size(key) == len(data):
            log(f"  have   {key}")
            continue
        ct, cc = kind_of(key)
        store.put(key, data, ct, cc)
        log(f"  put    {key} ({len(data)} bytes)")
    for key, data in rel.objects.items():
        got = host.fetch(key)
        if got is None or sha256(got) != sha256(data):
            raise PublishError(f"{key} does not read back as uploaded; the manifest was not changed")
    store.put(f"releases/v{rel.version}.json", dumps(rel.record), *kind_of("releases/x"))
    store.put("denylist.json", dumps({"entries": rel.deny}), *kind_of("denylist.json"))
    m_b = dumps(rel.manifest)
    store.put("manifest.json", m_b, *kind_of("manifest.json"))
    log(f"  put    manifest.json (version {rel.version})")
    try:
        verify_roundtrip(host, rel)
    except Exception as e:
        if old_manifest_b is not None:
            store.put("manifest.json", old_manifest_b, *kind_of("manifest.json"))
            raise PublishError(f"round trip failed ({e}); the previous manifest.json was restored") from e
        store.delete("manifest.json")
        raise PublishError(f"round trip failed ({e}); manifest.json was removed (first publish)") from e
    prune(host, keep=keep, log=log)


def prune(host: Host, *, keep: int = KEEP, log=print) -> None:
    """Drops release records beyond the last `keep`, then objects no kept release uses."""
    store = host.store
    rels = host.releases()
    for v in sorted(rels)[:-keep] if keep else []:
        store.delete(f"releases/v{v}.json")
        del rels[v]
    used = set()
    for r in rels.values():
        used |= {f["url"] for f in r["manifest"]["files"].values()}
    cur = host.manifest()
    if cur:
        used |= {f["url"] for f in cur["files"].values()}
    for k in store.list(""):
        if is_release_object(k) and k not in used:
            store.delete(k)
            log(f"  prune  {k}")


def live_sponsors(host: Host, live: dict | None) -> bytes | None:
    """The sponsors file the live manifest names, so a publish without a new list keeps the old one."""
    f = (live or {}).get("files", {}).get("sponsors")
    if not f:
        return None
    b = host.store.get(f["url"])
    if b is None or sha256(b) != f["sha256"]:
        raise PublishError(f"the live sponsors file {f['url']} is gone or damaged")
    return b


def live_scenes(host: Host, live: dict | None) -> bytes | None:
    """The scene pack the live manifest names, so a publish without SRC/scenes.pack keeps the old one."""
    f = (live or {}).get("files", {}).get("scenes")
    if not f:
        return None
    b = host.store.get(f["url"])
    if b is None or sha256(b) != f["sha256"]:
        raise PublishError(f"the live scene pack {f['url']} is gone or damaged")
    return b


def next_scenes_version(host: Host, pack_sha: str, live: dict | None) -> int:
    """The scene pack version: unchanged bytes keep it, new bytes get one more than any used (the app offers an
    update only when this goes up)."""
    def of(m: dict | None) -> dict:
        return (m or {}).get("files", {}).get("scenes") or {}

    if of(live).get("sha256") == pack_sha:
        return of(live)["version"]
    seen = [of(r["manifest"]).get("version") for r in host.releases().values()] + [of(live).get("version")]
    seen = [v for v in seen if isinstance(v, int)]
    return max(seen) + 1 if seen else 1


def next_images_version(host: Host, pack_sha: str, live: dict | None, floor: int = 1) -> int:
    """The pack version for the next manifest: unchanged bytes keep it, new bytes get one more than any used."""
    if live and live["files"].get("images", {}).get("sha256") == pack_sha:
        return live["files"]["images"]["version"]
    seen = [r["manifest"]["files"]["images"]["version"] for r in host.releases().values()]
    if live:
        seen.append(live["files"]["images"]["version"])
    return max(max(seen) + 1, floor) if seen else floor


def plan_text(host: Host, rel: Release, live: dict | None) -> str:
    lines = [f"version {live['version'] if live else '-'} -> {rel.version}", "objects:"]
    for k, d in rel.objects.items():
        have = host.store.size(k) == len(d) and not k.startswith("catalog.v")
        lines.append(f"  {'have' if have else 'UPLOAD':6} {k}  {len(d):>10} bytes")
    lines.append(f"  UPLOAD releases/v{rel.version}.json, denylist.json ({len(rel.deny)} entries)")
    lines.append(f"  UPLOAD manifest.json (last), images_enabled={rel.manifest['images_enabled']}")
    return "\n".join(lines)


# ---------------------------------------------------------------- commands


def cmd_publish(host: Host, a, log=print) -> int:
    loc = load_local(Path(a.src), min_age=a.min_age, recognition=not a.no_recognition)
    for w in loc.warnings:
        log(f"warning: {w}")
    live = host.manifest()
    version = max(live["version"] if live else 0, loc.catalog["version"]) + 1
    deny = merge_deny(host.denylist(), loc.denylist)
    enabled = live["images_enabled"] if live else True
    sponsors = loc.sponsors if loc.sponsors is not None else live_sponsors(host, live)
    scenes = loc.scenes if loc.scenes is not None else live_scenes(host, live)
    rel = build_release(
        loc.catalog, loc.pack, loc.vec, loc.model,
        version=version,
        images_version=next_images_version(host, sha256(loc.pack), live, loc.images_version),
        images_enabled=enabled, deny=deny, sponsors=sponsors,
        scenes=scenes, scenes_version=next_scenes_version(host, sha256(scenes), live) if scenes else 1,
    )
    if live and not a.force:
        recs = host.releases()
        last = recs.get(live["version"])
        if last and content_of(last) == rel.record["content"] and deny == host.denylist():
            log(f"nothing changed since version {live['version']}; not publishing (use --force)")
            return 0
    log(plan_text(host, rel, live))
    if a.dry_run:
        log("dry run: nothing was written")
        return 0
    release(host, rel, keep=a.keep, log=log)
    log(f"published version {rel.version}")
    return 0


def cmd_rollback(host: Host, a, log=print) -> int:
    live = host.manifest()
    if not live:
        raise PublishError("nothing is published")
    recs = host.releases()
    cur = recs.get(live["version"])
    if not cur:
        raise PublishError(f"no release record for the live version {live['version']}")
    if a.to is not None:
        target = recs.get(a.to)
        if not target:
            raise PublishError(f"version {a.to} is not kept; kept: {sorted(recs)}")
    else:
        def core(r):  # the sponsors list and the scene pack are not rolled back: not a "different" release
            return {k: v for k, v in r["content"].items() if k not in ("sponsors", "scenes")}

        older = [r for v, r in sorted(recs.items(), reverse=True) if v < live["version"] and core(r) != core(cur)]
        if not older:
            raise PublishError("no older release with other content is kept")
        target = older[0]
    deny = merge_deny(host.denylist(), [])
    blocked = {d["id"] for d in deny}
    tm = target["manifest"]
    cat_b = host.store.get(tm["files"]["catalog"]["url"])
    if cat_b is None or sha256(cat_b) != tm["files"]["catalog"]["sha256"]:
        raise PublishError(f"catalog of version {target['version']} is gone or damaged")
    cat = json.loads(cat_b)
    pictured = [m["id"] for m in cat["mugs"] if m["id"] in blocked and m.get("image")]
    if pictured:
        raise PublishError(f"version {target['version']} would bring back denylisted pictures: {pictured}")
    for name in ("images", "vectors", "model"):
        f = tm["files"].get(name)
        if f and host.store.size(f["url"]) is None:
            raise PublishError(f"{f['url']} of version {target['version']} is gone")
    pack = host.store.get(tm["files"]["images"]["url"])
    vec = host.store.get(tm["files"]["vectors"]["url"]) if "vectors" in tm["files"] else None
    model = host.store.get(tm["files"]["model"]["url"]) if "model" in tm["files"] else None
    version = live["version"] + 1
    scenes = live_scenes(host, live)
    rel = build_release(
        cat, pack, vec, model,
        version=version,
        images_version=next_images_version(host, sha256(pack), live),
        images_enabled=live["images_enabled"], deny=deny, sponsors=live_sponsors(host, live),
        scenes=scenes, scenes_version=next_scenes_version(host, sha256(scenes), live) if scenes else 1,
    )
    log(f"rollback to the content of version {target['version']}, published as version {version}")
    log(plan_text(host, rel, live))
    if a.dry_run:
        log("dry run: nothing was written")
        return 0
    release(host, rel, keep=a.keep, log=log)
    log(f"published version {version}")
    return 0


def cmd_images(host: Host, a, log=print) -> int:
    """The kill switch: only `images_enabled` changes. The version stays, so no phone refetches the catalog."""
    live = host.manifest()
    if not live:
        raise PublishError("nothing is published")
    want = a.state == "on"
    if live["images_enabled"] == want:
        log(f"images_enabled is already {want}")
        return 0
    m = {**live, "images_enabled": want}
    if a.dry_run:
        log(f"would set images_enabled={want}")
        return 0
    host.store.put("manifest.json", dumps(m), *kind_of("manifest.json"))
    log(f"images_enabled={want} written; phones see it within 24 h (or on a manual refresh)")
    return 0


def cmd_takedown(host: Host, a, log=print) -> int:
    src = Path(a.src)
    cat_path, pack_path, man_path = src / "catalog.json", src / "images.pack", src / "manifest.json"
    # The same checks as a publish, so a half-baked folder is not edited.
    load_local(src, min_age=a.min_age, recognition=False)
    catalog = json.loads(cat_path.read_text())
    mug = next((m for m in catalog["mugs"] if m["id"] == a.mug_id), None)
    if mug is None:
        raise PublishError(f"no mug {a.mug_id} in {cat_path}")
    image = mug.get("image")
    dp = src / "denylist.json"
    deny = json.loads(dp.read_text())["entries"] if dp.is_file() else []
    entry = {"id": a.mug_id, "image": image, "date": today(), "reason": a.reason or ""}
    if a.dry_run:
        log(f"would drop the picture of {a.mug_id} ({image}), add it to the denylist, republish")
        return 0
    pack = pack_path.read_bytes()
    if image:
        pack_hash = sha256(pack)
        mug.pop("image")
        new_pack = pack_without(pack, {image})
        entry["pack_sha256_before"] = pack_hash
        cat_path.write_text(json.dumps(catalog, indent=1, ensure_ascii=False))
        pack_path.write_bytes(new_pack)
        man = json.loads(man_path.read_text())
        man["files"]["catalog"]["sha256"] = sha256(cat_path.read_bytes())
        im = man["files"]["images"]
        im.update(sha256=sha256(new_pack), bytes=len(new_pack), version=im.get("version", 0) + 1)
        man_path.write_text(json.dumps(man))
        log(f"local: dropped {image} from catalog.json and images.pack")
    deny = merge_deny(deny, [entry])
    dp.write_text(json.dumps({"entries": deny}, indent=1))
    log(f"local: {dp} now lists {len(deny)} mugs")
    others = sorted(p.name for p in src.glob("*.pack") if p.name != "images.pack" and image and image.encode() in p.read_bytes()[:200000])
    if others:
        log(f"WARNING: these local files still hold the picture, remove it there too: {', '.join(others)}")
    if a.no_publish:
        return 0
    a2 = argparse.Namespace(**{**vars(a), "force": True, "min_age": 0, "keep": a.keep, "no_recognition": a.no_recognition, "dry_run": False})
    cmd_publish(host, a2, log)
    # Old packs that still hold the picture: delete them, and the release records that point to them.
    new_live = host.manifest()
    new_pack_key = new_live["files"]["images"]["url"]
    purged = []
    if image:
        for v, r in host.releases().items():
            key = r["manifest"]["files"]["images"]["url"]
            if image in r["image_names"] and key != new_pack_key:
                host.store.delete(key)
                host.store.delete(f"releases/v{v}.json")
                purged.append(key)
        prune(host, keep=a.keep, log=log)
    log(f"host: purged old pack objects {sorted(set(purged))}")
    log("TODO by hand: purge the CDN cache for those URLs (custom domain), delete the source photo and master, "
        "answer the notice, keep the hash and date.")
    return 0


def cmd_status(host: Host, a, log=print) -> int:
    live = host.manifest()
    if not live:
        log("nothing is published")
        return 0
    log(f"live: version {live['version']}, updated {live['updated']}, images_enabled {live['images_enabled']}")
    for name, f in live["files"].items():
        log(f"  {name:8} {f['url']}  {f.get('bytes', '?')} bytes")
    for v, r in sorted(host.releases().items(), reverse=True):
        log(f"  release v{v}: {r['published']}, {r['mugs']} mugs, pack v{r['manifest']['files']['images']['version']}")
    log(f"denylist: {[d['id'] for d in host.denylist()]}")
    return 0


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--store", help="dir:PATH for a folder host (staging); default is the R2 bucket")
    p.add_argument("--bucket", default=os.environ.get("MUKI_R2_BUCKET", DEFAULT_BUCKET))
    p.add_argument("--public-url", default=os.environ.get("MUKI_PUBLIC_URL"), help="read back through this URL")
    p.add_argument("--keep", type=int, default=KEEP, help="releases to keep")
    sub = p.add_subparsers(dest="cmd", required=True)

    def src_args(s):
        s.add_argument("--src", required=True, help="the local catalog folder")
        s.add_argument("--min-age", type=float, default=MIN_AGE)
        s.add_argument("--no-recognition", action="store_true", help="leave the vectors and model out")

    s = sub.add_parser("publish")
    src_args(s)
    s.add_argument("--dry-run", action="store_true")
    s.add_argument("--force", action="store_true")
    s = sub.add_parser("rollback")
    s.add_argument("--to", type=int)
    s.add_argument("--dry-run", action="store_true")
    s = sub.add_parser("takedown")
    s.add_argument("mug_id")
    src_args(s)
    s.add_argument("--reason", default="")
    s.add_argument("--no-publish", action="store_true")
    s.add_argument("--dry-run", action="store_true")
    s = sub.add_parser("images")
    s.add_argument("state", choices=["on", "off"])
    s.add_argument("--dry-run", action="store_true")
    sub.add_parser("status")
    a = p.parse_args(argv)
    try:
        store = open_store(a.store, a.bucket)
        fetch = http_fetcher(a.public_url) if a.public_url else None
        host = Host(store, fetch)
        return {"publish": cmd_publish, "rollback": cmd_rollback, "takedown": cmd_takedown,
                "images": cmd_images, "status": cmd_status}[a.cmd](host, a)
    except PublishError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
