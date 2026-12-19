"""Reference metrics of the style C bake on one synthetic mug, for the Dart test `test/logic/cutout_bake_test.dart`.

The Dart bake (lib/logic/cutout_bake.dart) cannot match this tool pixel for pixel (different random generators), so the
Dart test compares geometry and coverage: how much of the canvas the paper piece covers, the boxes of the piece, of
everything visible and of the mug itself. The input is made of integer shapes, so both sides see the same mask.

    uv run python -I ref_metrics.py            # print the metrics
    uv run python -I ref_metrics.py --write ../../test/fixtures/cutout_ref_metrics.json
"""

from __future__ import annotations

import argparse
import json
import sys
import tempfile
from dataclasses import replace
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))  # -I leaves the script folder off the path
import cutout  # noqa: E402

SIZE = 400
MUG = (200, 80, 60)
SEED = "ref-mug"


def synthetic_mug() -> np.ndarray:
    """RGBA 400x400: a body (x 100..259, y 120..319) and a ring handle (centre 290,220, radius 30 to 55, right of x 260).

    Integer geometry only, so the Dart test builds the identical mask (`syntheticMug` in the test)."""
    out = np.zeros((SIZE, SIZE, 4), np.uint8)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE]
    body = (xs >= 100) & (xs < 260) & (ys >= 120) & (ys < 320)
    d2 = (xs - 290) ** 2 + (ys - 220) ** 2
    handle = (xs >= 260) & (d2 <= 55 * 55) & (d2 >= 30 * 30)
    mug = body | handle
    out[mug] = (*MUG, 255)
    return out


def box(mask: np.ndarray) -> list[int]:
    ys, xs = np.where(mask)
    return [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]


def metrics_of(rgba: np.ndarray) -> dict:
    """Coverage and boxes of a 512 px bake. 'mug' pixels are opaque and clearly red (r - b > 90): the paper, rim, line
    and shadow colours are all below that."""
    r, b, a = (rgba[..., i].astype(int) for i in (0, 2, 3))
    piece = a > 127
    mug = (a > 200) & (r - b > 90)
    seen = a > 0
    return {
        "pieceCover": round(float(piece.mean()), 4),
        "pieceBox": box(piece),
        "seenBox": box(seen),
        "mugCover": round(float(mug.mean()), 4),
        "mugBox": box(mug),
    }


def reference() -> dict:
    # matte_erode_px 0: the Dart bake takes the segmenter's mask as it is (no erosion of a white fringe). Mug-only
    # isolation and colour normalisation are pack-only steps (shop photos); the Dart bake of the user's own photo
    # does neither, so the shared look is compared without them.
    st = replace(cutout.STYLE, matte_erode_px=0, isolate=False, normalise=False)
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "mug.png"
        Image.fromarray(synthetic_mug(), "RGBA").save(src)
        rgba = cutout.bake(src, SEED, st)
    return {"seed": SEED, "seedValue": cutout.seed_of(SEED + "C"), **metrics_of(rgba)}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--write", type=Path, help="write the JSON here")
    args = ap.parse_args()
    text = json.dumps(reference(), indent=1) + "\n"
    if args.write:
        args.write.write_text(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
