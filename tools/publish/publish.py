"""Publish the built local catalog to the public host, roll back, take a picture down.

    uv run --extra r2 python -I publish.py publish   --src DIR [--dry-run]
    uv run --extra r2 python -I publish.py rollback  [--to N] [--dry-run]
    uv run --extra r2 python -I publish.py takedown  MUG_ID --src DIR [--reason TEXT] [--no-publish]
    uv run --extra r2 python -I publish.py images    on|off
    uv run --extra r2 python -I publish.py status

Layout on the host (every object but `manifest.json`, `denylist.json` and `releases/` is immutable):

    catalog.vN.json           the catalog, with `version` N inside (the app adopts only a higher version)
    images.<sha12>.pack       the image pack, named by its content (a `photo_credit` is also written into the header
                              entry of its picture, so a changed name is a new pack)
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

Prune also removes every old image pack that holds a denylisted picture, and the release records that point at it.
A version number is never used twice: the next one is above every version seen on the host, published or not.
A run stops when another one changed the manifest after it planned. That is no lock: do not run two on purpose.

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
import re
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


# ---------------------------------------------------------------- the denylist


def pack_hashes(pack: bytes) -> dict[str, str]:
    """sha256 of every picture in a pack, by entry name."""
    base = 8 + struct.unpack(">I", pack[4:8])[0]
    return {
        e["name"]: sha256(pack[base + e["offset"] : base + e["offset"] + e["length"]]) for e in read_pack_names(pack)
    }


def banned_names(pack: bytes, deny: list[dict]) -> set[str]:
    """Pack entries that are a denylisted picture: by mug id, by the recorded file name, or by the very bytes."""
    ids = {d["id"] for d in deny}
    names = {d.get("image") for d in deny}
    hashes = {h for d in deny for h in d.get("pictures", [])}
    return {n for n, h in pack_hashes(pack).items() if n in names or n.rsplit(".", 1)[0] in ids or h in hashes}


def banned_mugs(catalog: dict, pack: bytes, deny: list[dict]) -> list[str]:
    ids = {d["id"] for d in deny}
    names = banned_names(pack, deny) | {d.get("image") for d in deny}
    return [m["id"] for m in catalog["mugs"] if m.get("image") and (m["id"] in ids or m["image"] in names)]


def strip_banned(catalog: dict, pack: bytes, deny: list[dict]) -> tuple[dict, bytes, list[str]]:
    """The same catalog and pack without the denylisted pictures, and what was dropped."""
    mugs = set(banned_mugs(catalog, pack, deny))
    names = banned_names(pack, deny) | {m["image"] for m in catalog["mugs"] if m["id"] in mugs}
    def keep(m: dict) -> dict:
        gone = m["id"] in mugs or m.get("image") in names
        return {k: v for k, v in m.items() if not (gone and k in ("image", "photo_credit"))}

    cat = {**catalog, "mugs": [keep(m) for m in catalog["mugs"]]}
    held = names & set(pack_hashes(pack))
    dropped = sorted(held | {m["image"] for m in catalog["mugs"] if m["id"] in mugs})
    return cat, pack_without(pack, held) if held else pack, dropped


def check_denied(catalog: dict, pack: bytes, deny: list[dict]) -> None:
    mugs, names = banned_mugs(catalog, pack, deny), banned_names(pack, deny)
    if mugs or names:
        raise PublishError(
            f"denylisted pictures would be published: mugs {mugs}, pack entries {sorted(names)}. "
            "`takedown MUG --src DIR` removes a picture from the folder."
        )


def read_deny(path: Path) -> list[dict]:
    return json.loads(path.read_text())["entries"] if path.is_file() else []


def public_deny(deny: list[dict]) -> list[dict]:
    """The denylist as the public host gets it: `reason` may name a person and stays in SRC."""
    return [{k: v for k, v in e.items() if k != "reason"} for e in deny]


def write_file(path: Path, data: bytes) -> None:
    """All of the new bytes or none: an interrupted run never leaves half a file."""
    tmp = path.with_name(path.name + ".part")
    tmp.write_bytes(data)
    tmp.replace(path)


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


def check_joints(mugs: list[dict]) -> None:
    """`name_joints` entries (`Sail|boat`): parts of two letters or more that give back a word of a name of the mug.
    The same rule as tools/catalog/muki/joints.py."""
    for m in mugs:
        names = [m.get(k) or "" for k in ("name", "name_nb", "name_fi", "name_sv")]
        words = {re.sub(r"^[\W\d_]+|[\W\d_]+$", "", w) for n in names for w in re.split(r"[\s-]+", n)}
        entries = m.get("name_joints", [])
        if not isinstance(entries, list):
            raise PublishError(f"catalog.json: name_joints of {m['id']} is not a list")
        for e in entries:
            parts = e.split("|") if isinstance(e, str) else []
            if len(parts) < 2 or not all(len(p) >= 2 and p.isalpha() for p in parts) or "".join(parts) not in words:
                raise PublishError(f"catalog.json: name_joints of {m['id']}: {e!r} does not spell a word of its names")


def check_credits(mugs: list[dict]) -> None:
    """`photo_credit` is a stranger's text: the rule of tools/catalog/muki/credit.py."""
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "catalog"))
    from muki import credit

    for m in mugs:
        if "photo_credit" not in m:
            continue
        if wrong := credit.problem(m["photo_credit"]):
            raise PublishError(f"catalog.json: {m['id']}: {wrong}")
        if not m.get("image"):
            raise PublishError(
                f"catalog.json: {m['id']}: photo_credit on a mug with no `image`. Take `photo_credit` out, or bake the "
                "picture first."
            )


def stamp_credits(pack: bytes, mugs: list[dict]) -> bytes:
    """The pack with `"credit"` on the header entry of every picture that is a collector's photo, as the catalog says,
    and on no other. The app shows a name only under an entry that carries it: the catalog reaches a phone by itself,
    the pack only when the user downloads it. A pack that already says so is returned byte for byte."""
    n = struct.unpack(">I", pack[4:8])[0]
    entries = json.loads(pack[8 : 8 + n])["entries"]
    credits: dict[str, str | None] = {}
    for m in mugs:
        if name := m.get("image"):
            if credits.setdefault(name, m.get("photo_credit")) != m.get("photo_credit"):
                raise PublishError(f"catalog.json: mugs that share the picture {name} differ in photo_credit")
    stamped = []
    for e in entries:
        credit = credits.get(e["name"])
        new = {k: v for k, v in e.items() if k != "credit"}
        if credit is not None:
            # The app says "Background removed" with the name: true for a cut-out only.
            if not e.get("cutout"):
                raise PublishError(f"images.pack: {e['name']} has a photo_credit but is not a cut-out")
            new["credit"] = credit
        stamped.append(new)
    if stamped == entries:
        return pack
    header = json.dumps({"entries": stamped}, ensure_ascii=False, separators=(",", ":")).encode()
    return b"MKHP" + struct.pack(">I", len(header)) + header + pack[8 + n :]


def check_credit_pictures(host: Host, live: dict | None, mugs: list[dict], pack: bytes, ok: set[str]) -> None:
    """Nothing in the folder ties a name to its picture, so both are compared with the live release: a name that came
    or changed under the same picture, or stayed under another one, stops the publish. `ok` (`--credit-ok`) lists the
    mugs the maintainer has looked at."""
    credited = [m for m in mugs if "photo_credit" in m and m["id"] not in ok]
    if not live or not credited:
        return
    bad: list[str] = []
    try:
        was = {m["id"]: m for m in json.loads(live_object(host, live, "catalog"))["mugs"]}
        was_bytes = pack_hashes(live_object(host, live, "images"))
    except (PublishError, ValueError, KeyError, TypeError, struct.error) as e:
        bad = [f"{m['id']}: cannot compare, the live release cannot be read ({e})" for m in credited]
    else:
        now_bytes = pack_hashes(pack)
        for m in credited:
            old = was.get(m["id"], {})
            same = "image" in old and was_bytes.get(old["image"]) == now_bytes[m["image"]]
            had, new = old.get("photo_credit"), m["photo_credit"]
            # A name changed to "" is a withdrawal: always allowed.
            if same and new != had and (new or had is None):
                bad.append(f"{m['id']}: photo_credit is new or changed, but the picture is the live one")
            elif not same and new == had:
                bad.append(f"{m['id']}: the picture changed, but photo_credit is the live one")
    if bad:
        raise PublishError(
            f"photo_credit may be on the wrong picture ({len(bad)}):\n  " + "\n  ".join(bad) + "\n"
            "Look at each picture in images.pack. If the name is right for it, run again with `--credit-ok MUG` (once "
            "per mug). If not, fix or take out `photo_credit` in SRC/catalog.json, or bake the right picture."
        )


def withdraw_names(catalog: dict, live: dict | None) -> tuple[dict, list[str]]:
    """The catalog of an older release, without the names the live one does not show: a name taken back since must
    not return. Such a credit becomes "" ("a collector"), all of them when `live` (the catalog) is None. Also returns
    the ids of the blanked mugs."""
    now = {m["id"]: m.get("photo_credit") for m in (live or {"mugs": []})["mugs"]}

    def picture(m: dict) -> str:  # mugs that share a picture carry one name
        return m.get("image") or m["id"]

    gone = {picture(m) for m in catalog["mugs"] if m.get("photo_credit") and now.get(m["id"]) != m["photo_credit"]}
    blanked = [m["id"] for m in catalog["mugs"] if m.get("photo_credit") and picture(m) in gone]
    mugs = [{**m, "photo_credit": ""} if m["id"] in blanked else m for m in catalog["mugs"]]
    return {**catalog, "mugs": mugs}, blanked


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
            "tools/catalog/live/finish.py was not run"
        )
    catalog = json.loads(cat_b)
    mugs = catalog.get("mugs")
    if catalog.get("schema") not in (1, 2) or not isinstance(mugs, list) or not isinstance(catalog.get("version"), int):
        raise PublishError("catalog.json: unexpected schema, mugs or version")
    ids = [m["id"] for m in mugs]
    if len(set(ids)) != len(ids):
        raise PublishError("catalog.json: repeated mug id")
    check_joints(mugs)
    check_credits(mugs)
    names = {e["name"] for e in read_pack_names(pack)}
    wanted = {m["image"] for m in mugs if m.get("image")}
    if wanted - names:
        raise PublishError(f"catalog images missing from the pack: {sorted(wanted - names)[:5]}")
    if names - wanted:
        raise PublishError(f"pack entries no mug points at: {sorted(names - wanted)[:5]}")
    pack = stamp_credits(pack, mugs)
    deny = read_deny(src / "denylist.json")
    check_denied(catalog, pack, deny)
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


# ---------------------------------------------------------------- fact checks (publish only, never takedown or rollback)

TOOLS = Path(__file__).resolve().parent.parent
RULES = TOOLS / "publish/checks.json"  # what is allowed or accepted in writing, and the open questions
FI_NAMES = TOOLS / "catalog/i18n/fi.json"
FACTS = TOOLS / "catalog/live/facts.json"
VISIBLE = ("name", "year", "retired", "series", "edition", "size_l", "image")


def _json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8")) if path.is_file() else {}


def check_facts(catalog: dict, src: Path) -> None:
    """Stops a publish on doubtful facts. All problems are listed at once. checks.json lifts them one by one."""
    rules, fi, facts = _json(RULES), _json(FI_NAMES).get("mugs", {}), _json(FACTS).get("mugs", {})
    mapping = _json(Path(src) / "mapping.json").get("meta", {})
    stage, urls = mapping.get("stage", {}), mapping.get("stage_url", {})
    mugs = {m["id"]: m for m in catalog["mugs"]}
    minis = {v for i, v in urls.items() if mugs.get(i, {}).get("extra") == "mini"}
    minis |= {v for i, v in stage.items() if mugs.get(i, {}).get("extra") == "mini"}
    bad: list[str] = []
    for i, m in mugs.items():
        if (m.get("year") or 0) >= 2024 and i not in rules.get("fi_name_accepted", {}):
            row = fi.get(i)
            if not row or row.get("source") == "translated":
                bad.append(f"{i}: {m['year']} mug, Finnish name not confirmed ({'translated' if row else 'none'})")
        if (m.get("series") == "Other cups" and m.get("size_l") in (0.3, 0.4)
                and i not in rules.get("other_cups_allowed", {})):
            bad.append(f"{i}: {m['size_l']} L mug in Other cups")
        sources = [s for s in (stage.get(i), urls.get(i)) if s]
        if m.get("size_l") == 0.3 and any("mini" in s.rsplit("/", 1)[-1].lower() or s in minis for s in sources):
            bad.append(f"{i}: 0.3 L mug whose picture comes from a mini file")
    questions = {(i, f): f"fact marked {how}" for i, e in facts.items()
                 for f, how in e.get("sure", {}).items() if how != "certain"}
    for q in rules.get("open_questions", []):
        key = (q["id"], q["field"])
        if q.get("accepted"):
            questions.pop(key, None)
        else:
            questions[key] = q["question"]
    for (i, f), why in sorted(questions.items()):
        if f in VISIBLE and mugs.get(i, {}).get(f) is not None:
            bad.append(f"{i}: open question on {f}: {why}")
    if bad:
        raise PublishError(f"{len(bad)} fact checks stop this publish (see tools/publish/checks.json):\n  "
                           + "\n  ".join(bad))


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
    """One entry per mug id. The first one wins; what it lacks is filled in, and the picture hashes are joined."""
    out: dict[str, dict] = {}
    for e in a + b:
        cur = out.get(e["id"])
        if cur is None:
            out[e["id"]] = dict(e)
            continue
        hashes = sorted(set(cur.get("pictures", [])) | set(e.get("pictures", [])))
        cur.update({k: v for k, v in e.items() if not cur.get(k)})
        if hashes:
            cur["pictures"] = hashes
    return [out[k] for k in sorted(out)]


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
    check_denied(catalog, pack, deny)
    cat = {**catalog, "version": version, "updated": updated or today()}
    # `notes` are working notes about sources: they stay in the local file and are not uploaded
    cat["mugs"] = [{k: v for k, v in m.items() if k != "notes"} for m in cat["mugs"]]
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


def urls(manifest: dict | None) -> set[str]:
    return {f["url"] for f in manifest["files"].values()} if manifest else set()


def carry(rel: Release, records: dict[int, dict], live: dict | None) -> None:
    """Writes into the new record every version `rollback` must never pick: what the live record already lists, and
    every record above the live version, which never went live. The newest record thus holds the whole list."""
    top = live["version"] if live else 0
    gone = set(records.get(top, {}).get("rolled_back", [])) | set(rel.record.get("rolled_back", []))
    gone |= {v for v in records if v > top and v != rel.version}
    if gone:
        rel.record["rolled_back"] = sorted(gone)


def release(host: Host, rel: Release, live: dict | None, *, keep: int = KEEP, log=print) -> None:
    """Uploads, verifies, flips the manifest last, prunes. `live` is the manifest the release was planned from."""
    store = host.store

    def check_unchanged() -> None:
        now = host.manifest()
        if now and live and {**now, "images_enabled": live["images_enabled"]} == live:
            rel.manifest["images_enabled"] = now["images_enabled"]  # `images off` meanwhile stays off
        elif now != live:
            raise PublishError("another run changed manifest.json meanwhile; nothing went live, run it again")

    check_unchanged()
    if store.size(rel.manifest["files"]["catalog"]["url"]) is not None:
        raise PublishError(f"version {rel.version} is taken by another run; nothing went live, run it again")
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
            check_unchanged()  # another run's clean-up takes uploads that no release names yet
            raise PublishError(f"{key} does not read back as uploaded; the manifest was not changed")
    # Uploads take time: look again, and at the denylist too, which a takedown writes before its manifest.
    check_unchanged()
    old_manifest_b = store.get("manifest.json")
    rel.deny = merge_deny(rel.deny, host.denylist())
    files = rel.manifest["files"]
    check_denied(json.loads(rel.objects[files["catalog"]["url"]]), rel.objects[files["images"]["url"]], rel.deny)
    carry(rel, host.releases(), live)
    record_key = f"releases/v{rel.version}.json"
    store.put(record_key, dumps(rel.record), *kind_of(record_key))
    store.put("denylist.json", dumps({"entries": public_deny(rel.deny)}), *kind_of("denylist.json"))
    try:
        store.put("manifest.json", dumps(rel.manifest), *kind_of("manifest.json"))
        log(f"  put    manifest.json (version {rel.version})")
        verify_roundtrip(host, rel)
    except Exception as e:
        now = host.manifest()
        if now and {**now, "images_enabled": None} != {**rel.manifest, "images_enabled": None} and now != live:
            raise PublishError(f"round trip failed ({e}); another run has written manifest.json, left as it is") from e
        if old_manifest_b is not None:
            old = json.loads(old_manifest_b)
            if now and now["images_enabled"] != rel.manifest["images_enabled"]:
                old["images_enabled"] = now["images_enabled"]
            store.put("manifest.json", dumps(old), *kind_of("manifest.json"))
            done = "the previous manifest.json was restored"
        else:
            store.delete("manifest.json")
            done = "manifest.json was removed (first publish)"
        # Kept, so that its version numbers are not used again and rollback never picks it.
        store.put(record_key, dumps({**rel.record, "failed": True}), *kind_of(record_key))
        raise PublishError(f"round trip failed ({e}); {done}") from e
    try:
        # Phones hold the replaced manifest for up to a day: its files stay, with or without a record.
        prune(host, keep=keep, log=log, spare=urls(live))
    except Exception as e:
        raise PublishError(
            f"version {rel.version} IS live, only the clean-up failed ({e}). Run `publish` (or the same `takedown`) "
            "again to finish it. Do not run `rollback` again."
        ) from e


def prune_plan(
    host: Host, records: dict[int, dict], live: dict | None, deny: list[dict], keep: int, spare: set[str] = frozenset()
) -> tuple[list[str], list[str]]:
    """What to delete: release records beyond the last `keep` good ones or holding a denylisted picture, then objects
    no kept release uses and every image pack that holds such a picture. Never deleted: the live manifest's files and
    record, and anything numbered above the live version (its numbers must stay taken)."""
    store = host.store
    current = urls(live)
    top = live["version"] if live else 0
    keys = store.list("")
    bad: set[str] = set()
    if deny:
        for k in keys:
            if k.startswith("images.") and k.endswith(".pack") and is_release_object(k):
                try:
                    if banned_names(store.get(k), deny):
                        bad.add(k)
                except (PublishError, ValueError, KeyError, TypeError, struct.error):
                    bad.add(k)  # a pack nothing can read may hold anything
    names = {d.get("image") for d in deny} | {f"{d['id']}.webp" for d in deny}
    unused = set(records.get(top, {}).get("rolled_back", [])) | {v for v, r in records.items() if r.get("failed")}
    good = sorted(v for v in records if v == top or (v < top and v not in unused))
    first = good[-keep] if keep and len(good) > keep else 0
    kept = {v: r for v, r in records.items() if v >= first or v >= top}
    for v, r in list(kept.items()):
        pack = r["manifest"]["files"]["images"]["url"]
        if v < top and (pack in bad or names & set(r["image_names"])):
            del kept[v]
    used = current | spare | {f["url"] for r in kept.values() for f in r["manifest"]["files"].values()}
    used |= {k for k in keys if (n := catalog_number(k)) is not None and n > top}
    dead_records = [f"releases/v{v}.json" for v in sorted(records) if v not in kept]
    dead = [k for k in keys if is_release_object(k) and k not in current and (k not in used or k in bad)]
    return dead_records, dead


def prune(host: Host, *, keep: int = KEEP, log=print, spare: set[str] = frozenset()) -> None:
    records, objects = prune_plan(host, host.releases(), host.manifest(), host.denylist(), keep, spare)
    for k in records + objects:
        host.store.delete(k)
        log(f"  prune  {k}")


def catalog_number(key: str) -> int | None:
    """N of `catalog.vN.json`."""
    n = key[len("catalog.v") : -len(".json")]
    return int(n) if key.startswith("catalog.v") and key.endswith(".json") and n.isdigit() else None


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


def plan_text(host: Host, rel: Release, live: dict | None, keep: int = KEEP) -> str:
    carry(rel, host.releases(), live)
    lines = [f"version {live['version'] if live else '-'} -> {rel.version}", "objects:"]
    for k, d in rel.objects.items():
        have = host.store.size(k) == len(d) and not k.startswith("catalog.v")
        lines.append(f"  {'have' if have else 'UPLOAD':6} {k}  {len(d):>10} bytes")
    lines.append(f"  UPLOAD releases/v{rel.version}.json, denylist.json ({len(rel.deny)} entries)")
    lines.append(f"  UPLOAD manifest.json (last), images_enabled={rel.manifest['images_enabled']}")
    after = {**host.releases(), rel.version: rel.record}
    records, objects = prune_plan(host, after, rel.manifest, rel.deny, keep, urls(live))
    lines += [f"  DELETE {k}" for k in records + objects]
    return "\n".join(lines)


def next_version(host: Host, live: dict | None, floor: int = 0) -> int:
    """Above every version the host has seen, so that no number ever names two different catalogs."""
    used = [floor, live["version"] if live else 0, *host.releases()]
    used += [n for k in host.store.list("catalog.v") if (n := catalog_number(k)) is not None]
    return max(used) + 1


def live_object(host: Host, live: dict, name: str) -> bytes | None:
    f = live["files"].get(name)
    if not f:
        return None
    b = host.store.get(f["url"])
    if b is None or sha256(b) != f["sha256"]:
        raise PublishError(f"the live file {f['url']} is gone or damaged")
    return b


def merged_into(replaced: dict, mug: str) -> list[str]:
    """`mug` and every id it was merged on to, per the catalog's `replaced` map."""
    seen = [mug]
    while (nxt := replaced.get(seen[-1])) and nxt not in seen:
        seen.append(nxt)
    return seen


def mugs_gone(old: dict, new: dict) -> list[str]:
    """Ids in `old` that `new` neither has nor merges into a mug it has."""
    have = {m["id"] for m in new["mugs"]}
    replaced = new.get("replaced") or {}
    return sorted(m["id"] for m in old["mugs"] if not have & set(merged_into(replaced, m["id"])))


# ---------------------------------------------------------------- commands


def cmd_publish(host: Host, a, log=print) -> int:
    loc = load_local(Path(a.src), min_age=a.min_age, recognition=not a.no_recognition)
    check_facts(loc.catalog, Path(a.src))
    for w in loc.warnings:
        log(f"warning: {w}")
    live = host.manifest()
    old = {"mugs": []}
    if live:
        try:
            old = json.loads(live_object(host, live, "catalog"))
        except PublishError as e:
            if not a.allow_removals:
                raise
            log(f"warning: {e}; cannot tell which mugs would go")
    gone = mugs_gone(old, loc.catalog)
    empty = not loc.catalog["mugs"]
    if (gone or empty) and not a.allow_removals:
        what = "the catalog is empty" if empty else f"{len(gone)} live mugs are missing"
        raise PublishError(f"{what}; would go: {gone}. Use --allow-removals if this is meant.")
    if gone:
        log(f"removing {len(gone)} live mugs: {gone}")
    check_credit_pictures(host, live, loc.catalog["mugs"], loc.pack, set(a.credit_ok))
    version = next_version(host, live, loc.catalog["version"])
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
        if last and content_of(last) == rel.record["content"] and public_deny(deny) == host.denylist():
            log(f"nothing changed since version {live['version']}; not publishing (use --force)")
            if a.dry_run:
                records, objects = prune_plan(host, recs, live, deny, a.keep)
                for k in records + objects:
                    log(f"  DELETE {k}")
            else:
                prune(host, keep=a.keep, log=log)  # finishes a clean-up that was cut short
            return 0
    log(plan_text(host, rel, live, a.keep))
    if a.dry_run:
        log("dry run: nothing was written")
        return 0
    release(host, rel, live, keep=a.keep, log=log)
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
        if target.get("failed") or a.to > live["version"]:
            raise PublishError(f"version {a.to} never went live")
    else:
        def core(r):  # the sponsors list and the scene pack are not rolled back: not a "different" release
            return {k: v for k, v in r["content"].items() if k not in ("sponsors", "scenes")}

        skip = set(cur.get("rolled_back", [])) | {v for v, r in recs.items() if r.get("failed")}
        older = [
            r for v, r in sorted(recs.items(), reverse=True)
            if v < live["version"] and v not in skip and core(r) != core(cur)
        ]
        if not older:
            raise PublishError("no older release with other content is kept")
        target = older[0]
    deny = merge_deny(host.denylist(), [])
    tm = target["manifest"]
    cat_b = host.store.get(tm["files"]["catalog"]["url"])
    if cat_b is None or sha256(cat_b) != tm["files"]["catalog"]["sha256"]:
        raise PublishError(f"catalog of version {target['version']} is gone or damaged")
    cat = json.loads(cat_b)
    for name in ("images", "vectors", "model"):
        f = tm["files"].get(name)
        if f and host.store.size(f["url"]) is None:
            raise PublishError(f"{f['url']} of version {target['version']} is gone")
    pack = host.store.get(tm["files"]["images"]["url"])
    vec = host.store.get(tm["files"]["vectors"]["url"]) if "vectors" in tm["files"] else None
    model = host.store.get(tm["files"]["model"]["url"]) if "model" in tm["files"] else None
    try:  # a damaged live catalog is a reason to roll back, not to stop
        live_cat = json.loads(live_object(host, live, "catalog"))
    except PublishError as e:
        log(f"warning: {e}")
        live_cat = None
    cat, blanked = withdraw_names(cat, live_cat)
    if blanked:
        log(f"names not in the live catalog, published as \"a collector\": {blanked}")
    pack = stamp_credits(pack, cat["mugs"])
    version = next_version(host, live)
    scenes = live_scenes(host, live)
    rel = build_release(
        cat, pack, vec, model,
        version=version,
        images_version=next_images_version(host, sha256(pack), live),
        images_enabled=live["images_enabled"], deny=deny, sponsors=live_sponsors(host, live),
        scenes=scenes, scenes_version=next_scenes_version(host, sha256(scenes), live) if scenes else 1,
    )
    # Everything after the target is what is being undone: no later rollback goes back to it.
    rel.record["rolled_back"] = [v for v in recs if target["version"] < v <= live["version"]]
    log(f"rollback to the content of version {target['version']}, published as version {version}")
    if live_cat and (gone := mugs_gone(live_cat, cat)):
        log(f"mugs that go with it: {gone}")
    log(plan_text(host, rel, live, a.keep))
    if a.dry_run:
        log("dry run: nothing was written")
        return 0
    release(host, rel, live, keep=a.keep, log=log)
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
    """Removes one mug's picture from the live release (never from local work), then from the local folder.
    Every step can be repeated: the denylist is written first and carries what to look for."""
    src = Path(a.src)
    if not (src / "catalog.json").is_file():
        raise PublishError(f"missing {src / 'catalog.json'}")
    dp = src / "denylist.json"
    live = host.manifest()
    deny = merge_deny(host.denylist(), read_deny(dp))
    listed = next((d for d in deny if d["id"] == a.mug_id), None)

    # Where the picture is: the live release, the local folder and every pack still on the host.
    found: list[dict] = []
    packs: list[bytes] = []
    replaced: dict = {}
    live_cat = live_pack = None
    try:
        local_cat = json.loads((src / "catalog.json").read_bytes())
        found += [m for m in local_cat["mugs"] if m["id"] == a.mug_id]
        replaced.update(local_cat.get("replaced") or {})
        packs.append((src / "images.pack").read_bytes())
    except (OSError, ValueError, KeyError) as e:
        log(f"WARNING: cannot read the local catalog or pack: {e}")
    if live:
        live_cat = json.loads(live_object(host, live, "catalog"))
        live_pack = live_object(host, live, "images")
        found = [m for m in live_cat["mugs"] if m["id"] == a.mug_id] + found  # the live name first
        replaced.update(live_cat.get("replaced") or {})
        packs.append(live_pack)
    if not found and not listed and a.mug_id not in replaced:
        raise PublishError(f"no mug {a.mug_id}, neither live nor in {src}")
    packs += [host.store.get(k) for k in host.store.list("images.") if k.endswith(".pack")]
    hashed: list[dict[str, str]] = []
    for pack in packs:
        try:
            hashed.append(pack_hashes(pack))
        except (PublishError, ValueError, KeyError, TypeError, struct.error) as e:
            log(f"WARNING: a pack cannot be read: {e}")
    # A mug merged into this one is the same mug: older packs hold its picture under the old id.
    for mug in [a.mug_id, *sorted(o for o in replaced if o != a.mug_id and a.mug_id in merged_into(replaced, o))]:
        known = [m["image"] for m in found if m.get("image")] if mug == a.mug_id else []
        old = next((d.get("image") for d in deny if d["id"] == mug), None)
        images = set(known) | {old or f"{mug}.webp"}
        entry = {"id": mug, "image": (known or sorted(images))[0], "date": today(), "reason": a.reason or ""}
        hashes = {h for by_name in hashed for n, h in by_name.items() if n in images}
        if hashes:
            entry["pictures"] = sorted(hashes)
        deny = merge_deny(deny, [entry])
    image = next(d["image"] for d in deny if d["id"] == a.mug_id)

    if a.dry_run:
        log(f"would write {dp}" + ("" if a.no_publish else " and UPLOAD denylist.json") + f" ({len(deny)} entries)")
    else:
        write_file(dp, json.dumps({"entries": deny}, indent=1).encode())
        log(f"local: {dp} now lists {len(deny)} mugs")
        if not a.no_publish:
            # On the host before the release: from here on nothing can publish or roll back to the picture.
            public = dumps({"entries": public_deny(deny)})
            host.store.put("denylist.json", public, *kind_of("denylist.json"))

    if not a.no_publish:
        rel = None
        if live and (banned_mugs(live_cat, live_pack, deny) or banned_names(live_pack, deny)):
            cat, pack, dropped = strip_banned(live_cat, live_pack, deny)
            scenes = live_scenes(host, live)
            rel = build_release(
                cat, pack, live_object(host, live, "vectors"), live_object(host, live, "model"),
                version=next_version(host, live),
                images_version=next_images_version(host, sha256(pack), live),
                images_enabled=live["images_enabled"], deny=deny, sponsors=live_sponsors(host, live),
                scenes=scenes, scenes_version=next_scenes_version(host, sha256(scenes), live) if scenes else 1,
            )
            log(f"live: dropping {dropped}; nothing else changes")
        else:
            log("live: the picture is not in the live release")
        if a.dry_run:
            if rel:
                log(plan_text(host, rel, live, a.keep))
            else:
                records, objects = prune_plan(host, host.releases(), live, deny, a.keep)
                for k in records + objects:
                    log(f"  DELETE {k}")
        elif rel:
            release(host, rel, live, keep=a.keep, log=log)
            log(f"published version {rel.version}")
        else:
            prune(host, keep=a.keep, log=log)

    clean_local(src, deny, dry_run=a.dry_run, log=log)
    if a.dry_run:
        log(f"dry run: nothing was written; would denylist {a.mug_id} ({image})")
    elif a.no_publish:
        log("NOT published: the picture is still live until the next `publish` or `takedown` without --no-publish")
    else:
        log("TODO by hand: purge the CDN cache for the deleted URLs (custom domain), delete the source photo and "
            "master, answer the notice.")
    return 0


def clean_local(src: Path, deny: list[dict], *, dry_run: bool, log=print) -> None:
    """Drops denylisted pictures from catalog.json and images.pack, and fixes their hashes in manifest.json."""
    try:
        catalog = json.loads((src / "catalog.json").read_bytes())
        pack = (src / "images.pack").read_bytes()
        man = json.loads((src / "manifest.json").read_bytes())
        cat, new_pack, dropped = strip_banned(catalog, pack, deny)
        if dry_run:
            if dropped:
                log(f"local: would drop {dropped} from catalog.json and images.pack")
        elif dropped:
            old_cat_b = (src / "catalog.json").read_bytes()
            cat_b = old_cat_b if cat == catalog else json.dumps(cat, indent=1, ensure_ascii=False).encode()
            files = man["files"]
            im = files["images"]
            # The manifest is rewritten only for a folder that agreed with it, so a rebake that is mid-way stays
            # refused. It is written first: a run cut short here leaves files that the next run turns into a match.
            if files["catalog"]["sha256"] == sha256(old_cat_b) and im["sha256"] == sha256(pack):
                files["catalog"]["sha256"] = sha256(cat_b)
                if new_pack != pack:
                    im.update(sha256=sha256(new_pack), bytes=len(new_pack), version=im.get("version", 0) + 1)
                write_file(src / "manifest.json", json.dumps(man).encode())
            if cat != catalog:
                write_file(src / "catalog.json", cat_b)
            if new_pack != pack:
                write_file(src / "images.pack", new_pack)
            log(f"local: dropped {dropped} from catalog.json and images.pack")
    except (PublishError, OSError, ValueError, KeyError, TypeError, struct.error) as e:
        log(f"WARNING: the local folder was not cleaned ({e}); rebuild it before the next publish")
    others = []
    for p in sorted(src.glob("*.pack")):
        if p.name == "images.pack":
            continue
        try:
            if banned_names(p.read_bytes(), deny):
                others.append(p.name)
        except (PublishError, ValueError, KeyError, TypeError, struct.error):
            pass
    if others:
        log(f"WARNING: these local files still hold a denylisted picture, remove it there too: {', '.join(others)}")


def cmd_status(host: Host, a, log=print) -> int:
    live = host.manifest()
    if not live:
        log("nothing is published")
        return 0
    log(f"live: version {live['version']}, updated {live['updated']}, images_enabled {live['images_enabled']}")
    for name, f in live["files"].items():
        log(f"  {name:8} {f['url']}  {f.get('bytes', '?')} bytes")
    records = host.releases()
    gone = set(records.get(live["version"], {}).get("rolled_back", []))
    for v, r in sorted(records.items(), reverse=True):
        mark = (" (failed)" if r.get("failed") else " (never live)" if v > live["version"]
                else " (rollback skips it)" if v in gone else "")
        pv = r["manifest"]["files"]["images"]["version"]
        log(f"  release v{v}: {r['published']}, {r['mugs']} mugs, pack v{pv}{mark}")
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
    s.add_argument("--allow-removals", action="store_true", help="publish with live mugs missing or none left")
    s.add_argument("--credit-ok", action="append", default=[], metavar="MUG",
                   help="the photo_credit of this mug is right for its picture (repeat per mug)")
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
