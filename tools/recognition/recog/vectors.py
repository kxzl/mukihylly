"""The catalog vector file (`docs/SPEC.md`, section 6, "Catalog vectors"). Little endian.

    magic          4 bytes "MKVC"
    version        u16 = 2
    model id       u16 length, utf-8 bytes (names the model and the preprocessing)
    model bytes    u32, the exact size of the model file these vectors were made with
    model sha256   8 bytes, the first 8 bytes of the SHA-256 of that file (the app checks both before it trusts a model)
    dims           u16 (576)
    dtype          u8: 0 = float32, 1 = float16 (the app reads 0 only)
    count          u32 number of vectors
    id count       u32
    T              f32, auto-add score threshold
    M              f32, auto-add margin
    ids            id count x (u16 length, utf-8 bytes)
    owner          count x u16: the index into ids of the mug each vector belongs to (several vectors per mug)
    twin count     u32
    twins          twin count x (u16, u16): id indexes of two mugs that must never be auto-added
    padding        zero bytes up to the next multiple of 8 from the start of the file
    vectors        count x dims values of dtype, L2-normalised, row by row
"""
from __future__ import annotations

import struct
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

MAGIC = b"MKVC"
VERSION = 2


@dataclass
class VectorFile:
    model_id: str
    ids: list[str]
    owner: np.ndarray  # (count,) int
    vectors: np.ndarray  # (count, dims) float32
    T: float
    M: float
    twins: list[tuple[str, str]] = field(default_factory=list)
    model_bytes: int = 0
    model_sha8: bytes = bytes(8)


def model_fingerprint(path: str | Path) -> tuple[int, bytes]:
    """(size, first 8 bytes of the SHA-256) of a model file."""
    import hashlib

    data = Path(path).read_bytes()
    return len(data), hashlib.sha256(data).digest()[:8]


def write(path: str | Path, vf: VectorFile) -> None:
    if not (np.isfinite(vf.T) and 0 < vf.T <= 1 and np.isfinite(vf.M) and 0 <= vf.M <= 1):
        raise ValueError(f"T {vf.T} and M {vf.M} must be finite, 0 < T <= 1, 0 <= M <= 1")
    count, dims = vf.vectors.shape
    index = {i: n for n, i in enumerate(vf.ids)}
    b = bytearray(MAGIC)
    mid = vf.model_id.encode()
    b += struct.pack("<HH", VERSION, len(mid)) + mid
    b += struct.pack("<I", vf.model_bytes) + bytes(vf.model_sha8)
    b += struct.pack("<HBII", dims, 0, count, len(vf.ids))
    b += struct.pack("<ff", vf.T, vf.M)
    for i in vf.ids:
        e = i.encode()
        b += struct.pack("<H", len(e)) + e
    b += np.asarray(vf.owner, "<u2").tobytes()
    b += struct.pack("<I", len(vf.twins))
    for x, y in vf.twins:
        b += struct.pack("<HH", index[x], index[y])
    b += bytes(-len(b) % 8)
    b += np.asarray(vf.vectors, "<f4").tobytes()
    Path(path).write_bytes(bytes(b))


def read(path: str | Path) -> VectorFile:
    d = Path(path).read_bytes()
    if d[:4] != MAGIC:
        raise ValueError("not a vector file")
    p = 4
    version, n = struct.unpack_from("<HH", d, p); p += 4
    if version != VERSION:
        raise ValueError(f"vector file version {version}")
    model_id = d[p:p + n].decode(); p += n
    (model_bytes,) = struct.unpack_from("<I", d, p); p += 4
    model_sha8 = bytes(d[p:p + 8]); p += 8
    dims, dtype, count, nids = struct.unpack_from("<HBII", d, p); p += 11
    if dtype != 0:
        raise ValueError(f"dtype {dtype}")
    T, M = struct.unpack_from("<ff", d, p); p += 8
    ids = []
    for _ in range(nids):
        (n,) = struct.unpack_from("<H", d, p); p += 2
        ids.append(d[p:p + n].decode()); p += n
    owner = np.frombuffer(d, "<u2", count, p).astype(np.int64); p += 2 * count
    (nt,) = struct.unpack_from("<I", d, p); p += 4
    twins = []
    for _ in range(nt):
        x, y = struct.unpack_from("<HH", d, p); p += 4
        twins.append((ids[x], ids[y]))
    p += -p % 8
    vec = np.frombuffer(d, "<f4", count * dims, p).reshape(count, dims).astype(np.float32)
    return VectorFile(model_id, ids, owner, vec, T, M, twins, model_bytes, model_sha8)
