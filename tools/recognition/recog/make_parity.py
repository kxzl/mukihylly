"""Writes the parity fixture the Dart test reads: what Python makes of the three invented cut-outs.

    uv run python -m recog.make_parity --model OUT/model.tflite --out ../../test/fixtures/recognition/parity.json

The picture hash, the mask size, the colour histogram and the network input do not depend on the model; the CLS and
match vectors do, so the file names the model id and the Dart test compares those only when its model is the same file.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from . import fixtures
from . import preprocess as P


def expected(k: int, embedder=None) -> dict:
    rgba = fixtures.fixture(k)
    rgb = P.composite_white(rgba)
    mask = P.mug_mask(rgba)
    t = P.to_tensor(rgb)[0]
    flat = t.reshape(-1)
    out = {
        "sha256": hashlib.sha256(rgba.tobytes()).hexdigest(),
        "mask_pixels": int(mask.sum()),
        "hist": [round(float(v), 6) for v in P.hsv_hist(rgb, mask)],
        "tensor_mean": [round(float(c.mean()), 6) for c in t],
        "tensor_samples": [round(float(flat[i]), 5) for i in range(0, flat.size, 997)],
    }
    if embedder is not None:
        cls = embedder.cls(rgb)
        out["cls"] = [round(float(v), 6) for v in cls]
        out["vector"] = [round(float(v), 6) for v in P.combine(cls, P.hsv_hist(rgb, mask))]
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model")
    ap.add_argument("--model-id", default="")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    emb = None
    if a.model:
        from .embedder import Embedder
        emb = Embedder(a.model)
    doc = {"model_id": a.model_id if emb else None, "fixtures": [expected(k, emb) for k in range(3)]}
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(json.dumps(doc))
    print("wrote", a.out)


if __name__ == "__main__":
    main()
