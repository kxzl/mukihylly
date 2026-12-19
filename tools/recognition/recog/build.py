"""One command: model + catalog vectors (+ the fitted auto-add rule) for the app.

    uv run python -m recog.build --pack images.pack --catalog catalog.json --out OUT \
        [--queries cross=DIR,JSON --queries synth=DIR,JSON] [--precision int8w] [--dtype int8]

Writes OUT/model.tflite and OUT/catalog.vec (never committed; push both with tools/recognition/push.sh).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np

from . import export_model, fit, packfile, vectors
from . import preprocess as P
from . import rule as R
from .augment import augment
from .embedder import Embedder

MODEL_ID = "dinov2-small-cls224-hsv03-{precision}-v1"
TWIN_CUTOFF = 0.92  # best cross cosine; the spike's 0.926 (m-10 / m-134) and 0.934 (Dive) pairs are in, 0.90 is out
DEFAULT_T, DEFAULT_M = 0.864, 0.048  # the spike's fp32 numbers; used only when no --queries are given


def reference_vectors(emb: Embedder, pack: dict[str, np.ndarray]):
    ids = sorted(pack)
    vecs, owner = [], []
    for n, i in enumerate(ids):
        rgba = pack[i]
        rgb = P.composite_white(rgba)
        mask = P.mug_mask(rgba)
        vecs.append(emb.vector(rgba)); owner.append(n)
        for copy in augment(rgb, i):
            vecs.append(emb.vector_of_copy(copy, mask)); owner.append(n)
    return ids, np.stack(vecs), np.array(owner)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pack", required=True, help="image pack (MKHP) of style C cut-outs")
    ap.add_argument("--catalog", help="catalog.json, to name the pack entries by mug id (else the file stem)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--precision", default="int8w", choices=["fp32", "int8w"])
    ap.add_argument("--model", help="use this .tflite instead of exporting one")
    ap.add_argument("--hf", default=export_model.HF_ID, help="Hugging Face id or folder of dinov2-small")
    ap.add_argument("--queries", action="append", default=[], help="NAME=DIR,JSON, see recog/fit.py; fits T and M")
    ap.add_argument("--twin-cutoff", type=float, default=TWIN_CUTOFF)
    ap.add_argument("--dtype", default="float32", choices=sorted(vectors.DTYPES),
                    help="how catalog.vec stores the vectors (the app reads all three; int8 is 4x smaller, same matches)")
    ap.add_argument("--T", type=float); ap.add_argument("--M", type=float)
    a = ap.parse_args(argv)

    out = Path(a.out); out.mkdir(parents=True, exist_ok=True)
    # One file per precision, so a run with another precision never reuses (or mislabels) the wrong one.
    # Delete out/model-*.tflite after changing --hf.
    model = Path(a.model) if a.model else out / f"model-{a.precision}.tflite"
    if not model.exists():
        print(f"exporting {a.precision} model ...", flush=True)
        export_model.make(model, a.precision, a.hf)
    if model != out / "model.tflite":
        (out / "model.tflite").write_bytes(model.read_bytes())
    model = out / "model.tflite"
    emb = Embedder(model)
    pack = packfile.ids_of_pack(packfile.read_pack(a.pack), a.catalog)
    print(f"embedding {len(pack)} references x 4 ...", flush=True)
    ids, vecs, owner = reference_vectors(emb, pack)
    # Twins are found on the exact (unquantised) vectors; T and M below on the quantised ones.
    pairs = R.find_twins(vecs, owner, ids, a.twin_cutoff)
    dtype = vectors.DTYPES[a.dtype]
    # T and M are fitted on the rows as the app reads them back, not on the exact floats.
    vecs = vectors.quantize(vecs, dtype)[1]
    for x, c, y in pairs:
        print(f"twin {c:.3f} {x} {y}")
    size, sha8 = vectors.model_fingerprint(model)
    vf = vectors.VectorFile(MODEL_ID.format(precision=a.precision), ids, owner, vecs,
                            DEFAULT_T if a.T is None else a.T, DEFAULT_M if a.M is None else a.M,
                            [(x, y) for x, _, y in pairs], size, sha8)
    fitted_on = "spike defaults, not fitted for this model"

    report = {"model_id": vf.model_id, "twins": [[x, round(c, 4), y] for x, c, y in pairs], "model_bytes": model.stat().st_size}
    if a.queries:
        qs = sum((fit.load_queries(s) for s in a.queries), [])
        print(f"embedding {len(qs)} queries ...", flush=True)
        Q = fit.embed_queries(emb, qs, out / "queries.cache.npz", model)
        rows = fit.table(Q, [t for _, _, t, _ in qs], [s for s, *_ in qs], vf)
        res = fit.run(rows, sorted({s for s, *_ in qs}))
        report["fit"] = res
        if res["T"] is not None:
            if a.T is None:
                vf.T = res["T"]
            if a.M is None:
                vf.M = res["M"]
            fitted_on = ", ".join(sorted({s for s, *_ in qs}))
        print(json.dumps(res, indent=1))
    report.update(dtype=a.dtype, T=vf.T, M=vf.M, fitted_on=fitted_on, fitted_on_real_photos="real" in fitted_on.split(", "))
    if not report["fitted_on_real_photos"]:
        print("WARNING: T and M are not fitted on real photos (name a query set 'real'); do not ship them.")
    vectors.write(out / "catalog.vec", vf, dtype)
    (out / "build-report.json").write_text(json.dumps(report, indent=1))
    print(f"wrote {out / 'catalog.vec'} ({(out / 'catalog.vec').stat().st_size} bytes), T={vf.T:.4f} M={vf.M:.4f}")


if __name__ == "__main__":
    sys.exit(main())
