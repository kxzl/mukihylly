import hashlib
import json
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import publish as P  # noqa: E402


def make_pack(entries: dict[str, bytes]) -> bytes:
    off, ents, blobs = 0, [], []
    for name, b in entries.items():
        ents.append({"name": name, "offset": off, "length": len(b), "cutout": True})
        blobs.append(b)
        off += len(b)
    h = json.dumps({"entries": ents}).encode()
    return b"MKHP" + struct.pack(">I", len(h)) + h + b"".join(blobs)


def make_vec(ids: list[str], model: bytes) -> bytes:
    mid = b"test-model"
    head = b"MKVC" + struct.pack("<H", 2) + struct.pack("<H", len(mid)) + mid
    head += struct.pack("<I", len(model)) + hashlib.sha256(model).digest()[:8]
    head += struct.pack("<HBII", 576, 2, len(ids), len(ids)) + struct.pack("<ff", 0.8, 0.04)
    for i in ids:
        head += struct.pack("<H", len(i)) + i.encode()
    return head + b"\0" * 64


def write_local(d: Path, *, version=9002, ids=("m-1", "m-2", "m-3"), tag="a") -> Path:
    """A finished local catalog folder like local-catalog/, with a manifest that agrees."""
    d.mkdir(parents=True, exist_ok=True)
    (d / "recognition").mkdir(exist_ok=True)
    mugs = [{"id": i, "name": f"Mug {i}", "image": f"{i}.webp"} for i in ids]
    cat = {"schema": 1, "version": version, "updated": "2026-12-01", "mugs": mugs}
    cb = json.dumps(cat, indent=1).encode()
    pack = make_pack({f"{i}.webp": f"pic-{i}-{tag}".encode() * 10 for i in ids})
    model = f"model-{tag}".encode() * 50
    vec = make_vec(list(ids), model)
    (d / "catalog.json").write_bytes(cb)
    (d / "images.pack").write_bytes(pack)
    (d / "recognition/catalog.vec").write_bytes(vec)
    (d / "recognition/model.tflite").write_bytes(model)
    man = {"schema": 1, "version": version, "files": {
        "catalog": {"url": f"catalog.v{version}.json", "sha256": P.sha256(cb)},
        "images": {"url": "images.v2.pack", "sha256": P.sha256(pack), "bytes": len(pack), "version": 2}}}
    (d / "manifest.json").write_text(json.dumps(man))
    return d


@pytest.fixture
def local(tmp_path):
    return write_local(tmp_path / "local")


@pytest.fixture
def host(tmp_path):
    return P.Host(P.DirStore(tmp_path / "host"))


def run(host, *argv):
    """Runs a command against `host` with the CLI parser, no clock wait."""
    import argparse

    ns = {
        "publish": P.cmd_publish, "rollback": P.cmd_rollback, "takedown": P.cmd_takedown,
        "images": P.cmd_images, "status": P.cmd_status,
    }
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd")
    for name in ns:
        s = sub.add_parser(name)
        s.add_argument("--src")
        s.add_argument("--min-age", type=float, default=0)
        s.add_argument("--no-recognition", action="store_true")
        s.add_argument("--dry-run", action="store_true")
        s.add_argument("--force", action="store_true")
        s.add_argument("--allow-removals", action="store_true")
        s.add_argument("--credit-ok", action="append", default=[])
        s.add_argument("--to", type=int)
        s.add_argument("--reason", default="")
        s.add_argument("--no-publish", action="store_true")
        s.add_argument("--keep", type=int, default=10)
        s.add_argument("mug_id", nargs="?")
        s.add_argument("state", nargs="?")
    a = p.parse_args(argv)
    if a.cmd == "images":
        a.state = a.mug_id
    lines: list[str] = []
    rc = ns[a.cmd](host, a, log=lines.append)
    return rc, lines
