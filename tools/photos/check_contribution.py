"""Check a contributed mug photo before it goes anywhere near the catalog.

    uv run --python 3.12 --extra check python -I check_contribution.py PHOTO MUG_ID --recognition-dir DIR

DIR holds `catalog.vec` and `model.tflite` (the same folder `MUKI_RECOGNITION_DIR` names for the Dart tests; the
environment variable is the default). Checks, in this order:

1. resolution:  the short side is at least `--min-side` px (default 1500), after the camera's rotation tag.
2. background:  a plain light background. A plane is fitted to a band along the photo edge; the score is the share of
                band pixels within `BG_TOL` of it. It also has to be light and nearly colourless.
3. mug only:    the existing cut-out tools (`cutout.load_rgb_mask`: border-joined background, `check_mask`,
                `isolate_mug`) run on the photo with the background flattened to white. Fails when the cut-out
                is refused, when a second object stands in the frame, or when the mug is joined to something big
                that `isolate_mug` has to drop (a saucer, a stand). A thin ribbon or spoon it simply drops.
4. similarity:  the style C cut-out (`cutout.bake`) goes through the phone's model (`recog.embedder`, the 576-d match
                vector). Fails when its best cosine to the curated vectors of MUG_ID is under `--min-similarity`,
                or when another mug (not a twin) matches better than MUG_ID.
5. duplicate:   SHA-256 and a 64-bit difference hash are reported; `--seen FILE` (lines `sha256-or-dhash label`)
                fails on an exact copy or a near copy (Hamming distance of at most 6).

Not checked, so a person must look: watermarks, text on the picture, retouching, whether the photo is the
contributor's own. Exit code: 0 pass, 1 fail, 2 bad usage or unreadable photo, 3 no failure but a check was skipped.
Nothing is uploaded and nothing is written next to the photo.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import sys
import tempfile
from dataclasses import asdict, dataclass, field
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageOps

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))  # -I leaves the script folder off the path
sys.path.insert(1, str(HERE.parent / "recognition"))  # `recog.preprocess` and friends, no torch needed
import cutout  # noqa: E402

MIN_SIDE = 1500
"""Shortest side in px. 1500 px is the README promise; the cut-out is 512 px, the rest is headroom."""
WORK_MAX = 1600
"""The checks run on the photo scaled to this longest side (the cut-out reads at most 2400 px anyway)."""
BAND_FRAC = 0.04
"""The edge band used for the background is this share of the short side wide."""
BG_TOL = 28
"""A band pixel is plain background when every channel is within this of the fitted plane."""
BG_MIN_SCORE = 0.90
"""Share of band pixels that must be plain background."""
BG_MIN_LIGHT = 150
"""The darkest channel of the background must be at least this (white or light grey; not black cloth or wood)."""
BG_MAX_CHROMA = 40
"""Largest channel spread of the background (warm paper passes, a coloured sheet does not)."""
BG_TARGET = 258
"""Flattening scales the fitted background to this, so it clears `StyleC.white_thresh` (250) in spite of noise."""
SECOND_OBJECT_FRAC = 0.10
"""Another piece this large (share of the biggest) next to the mug counts as a second object."""
SECOND_OBJECT_MIN_IMAGE_FRAC = 0.005
MAX_DROPPED = 0.10
"""`isolate_mug` may drop at most this share of the silhouette. A mug alone loses 0 to 5.5 % (18 shop and
collector scans); a saucer or stand is far more."""
MIN_SIMILARITY = 0.85
"""Best cosine to the curated vectors of the same mug. Provisional. 18 collector scans against the shop picture of
the same mug: 0.914 to 0.995 (median 0.980); 54 random other mugs: at most 0.819. Phone photos will score lower:
refit on the first real contributions."""
DUP_HAMMING = 6


@dataclass
class Check:
    name: str
    status: str  # pass | fail | skip | info
    detail: str
    value: float | None = None


@dataclass
class Report:
    photo: str
    mug_id: str
    checks: list[Check] = field(default_factory=list)
    sha256: str = ""
    dhash: str = ""

    @property
    def verdict(self) -> str:
        if any(c.status == "fail" for c in self.checks):
            return "fail"
        return "partial" if any(c.status == "skip" for c in self.checks) else "pass"

    def add(self, name: str, status: str, detail: str, value: float | None = None) -> Check:
        c = Check(name, status, detail, value)
        self.checks.append(c)
        return c

    def to_dict(self) -> dict:
        return {**asdict(self), "verdict": self.verdict}


# ---------------------------------------------------------------- loading
def load_photo(path: Path | str) -> Image.Image:
    """The photo as RGB, stood upright by its orientation tag. Raises ValueError when it is not an image."""
    try:
        with Image.open(path) as im:
            im = ImageOps.exif_transpose(im).convert("RGBA")
        flat = Image.new("RGBA", im.size, (255, 255, 255, 255))  # a transparent photo is a mug on white
        return Image.alpha_composite(flat, im).convert("RGB")
    except OSError as e:  # PIL's UnidentifiedImageError is an OSError
        raise ValueError(f"not a readable image: {e}") from e


def scaled(im: Image.Image, longest: int = WORK_MAX) -> np.ndarray:
    a = np.asarray(im)
    f = longest / max(a.shape[:2])
    if f >= 1:
        return a.copy()
    h, w = a.shape[:2]
    return cv2.resize(a, (max(1, round(w * f)), max(1, round(h * f))), interpolation=cv2.INTER_AREA)


# ---------------------------------------------------------------- 1. resolution
def check_resolution(size: tuple[int, int], min_side: int = MIN_SIDE) -> Check:
    w, h = size
    short = min(w, h)
    ok = short >= min_side
    return Check("resolution", "pass" if ok else "fail",
                 f"{w}x{h} px, short side {short} px" + ("" if ok else f", needs at least {min_side} px"), float(short))


# ---------------------------------------------------------------- 2. background
def edge_band(shape: tuple[int, int]) -> np.ndarray:
    h, w = shape
    t = max(2, round(BAND_FRAC * min(h, w)))
    band = np.zeros((h, w), bool)
    band[:t] = band[-t:] = True
    band[:, :t] = band[:, -t:] = True
    return band


def fit_background(rgb: np.ndarray):
    """(plane model per channel, band mask, share of band pixels within BG_TOL, mean background colour).

    A plane a + b*x + c*y is fitted per channel to the edge band, twice, the second time without the pixels that sat
    far from the first fit, so a bit of mug, shadow or handle at the edge does not drag it."""
    h, w = rgb.shape[:2]
    band = edge_band((h, w))
    yy, xx = np.mgrid[:h, :w]
    x = xx[band] / w
    y = yy[band] / h
    px = rgb[band].astype(np.float64)
    design = np.stack([np.ones_like(x), x, y], 1)
    use = np.ones(len(px), bool)
    coef = np.zeros((3, 3))
    for _ in range(2):
        coef = np.linalg.lstsq(design[use], px[use], rcond=None)[0]
        err = np.abs(design @ coef - px).max(1)
        use = err <= max(BG_TOL, np.percentile(err, 50) * 2)
        if use.sum() < 50:
            break
    err = np.abs(design @ coef - px).max(1)
    score = float((err <= BG_TOL).mean())
    mean = (np.array([1.0, 0.5, 0.5]) @ coef)
    return coef, score, mean


def plane(coef: np.ndarray, shape: tuple[int, int]) -> np.ndarray:
    h, w = shape
    yy, xx = np.mgrid[:h, :w]
    design = np.stack([np.ones((h, w)), xx / w, yy / h], -1)
    return design @ coef


def check_background(rgb: np.ndarray):
    """(Check, flattened rgb or None). The flattened photo has its background lifted to white for the cut-out tools."""
    coef, score, mean = fit_background(rgb)
    lo, chroma = float(mean.min()), float(mean.max() - mean.min())
    reasons = []
    if score < BG_MIN_SCORE:
        reasons.append(f"only {score:.0%} of the photo edge is plain (needs {BG_MIN_SCORE:.0%}): shadows, clutter or a patterned surface")
    if lo < BG_MIN_LIGHT:
        reasons.append(f"background is dark (darkest channel {lo:.0f}, needs {BG_MIN_LIGHT}): use white or light grey paper")
    if chroma > BG_MAX_CHROMA:
        reasons.append(f"background is coloured (channel spread {chroma:.0f}, at most {BG_MAX_CHROMA}): use white or grey")
    detail = f"{score:.0%} of the edge is plain, background rgb ({mean[0]:.0f}, {mean[1]:.0f}, {mean[2]:.0f})"
    if reasons:
        return Check("background", "fail", "; ".join(reasons), score), None
    bg = np.clip(plane(coef, rgb.shape[:2]), 40, 255)
    flat = np.clip(rgb.astype(np.float32) * (BG_TARGET / bg), 0, 255).astype(np.uint8)
    return Check("background", "pass", detail, score), flat


# ---------------------------------------------------------------- 3. mug only
def png_bytes(rgb: np.ndarray) -> bytes:
    b = io.BytesIO()
    Image.fromarray(rgb).save(b, "PNG")
    return b.getvalue()


def silhouette_pieces(flat: np.ndarray, thresh: int = cutout.STYLE.white_thresh):
    """The silhouette as `cutout.load_rgb_mask` first sees it (everything not joined to the border as white), opened
    to kill specks, split into pieces. Returns (label image, areas by label, 0 is background)."""
    from scipy import ndimage as ndi

    lab, _ = ndi.label(flat.min(2) >= thresh)
    edge = np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])
    mask = ~np.isin(lab, np.unique(edge[edge > 0]))
    mask = ndi.binary_opening(mask, structure=np.ones((3, 3)), iterations=1)
    pieces, n = ndi.label(mask)
    areas = np.bincount(pieces.ravel(), minlength=n + 1)
    areas[0] = 0
    return pieces, areas


def check_mug_only(flat: np.ndarray) -> Check:
    """Runs the cut-out tools on the flattened photo and judges what they do."""
    pieces, areas = silhouette_pieces(flat)
    if areas.max() == 0:
        return Check("mug only", "fail", "nothing stands out from the background")
    big = areas.max()
    others = [int(a) for i, a in enumerate(areas) if i != int(areas.argmax()) and a >= SECOND_OBJECT_FRAC * big
              and a >= SECOND_OBJECT_MIN_IMAGE_FRAC * pieces.size]
    if others:
        return Check("mug only", "fail", f"{1 + len(others)} separate objects in the frame; photograph one mug alone")
    try:
        _, mask, _ = cutout.load_rgb_mask(io.BytesIO(png_bytes(flat)))
    except cutout.CutoutError as e:
        return Check("mug only", "fail", f"cut-out refused: {e}")
    raw = pieces == int(areas.argmax())
    dropped = float((raw & ~mask).sum()) / max(1, int(raw.sum()))
    area = float(mask.mean())
    if dropped > MAX_DROPPED:
        return Check("mug only", "fail",
                     f"{dropped:.0%} of the silhouette is not mug or handle (a saucer, a stand or another prop joined to the mug); at most {MAX_DROPPED:.0%}",
                     dropped)
    return Check("mug only", "pass", f"cut-out accepted, mug fills {area:.0%} of the frame, {dropped:.1%} dropped", dropped)


# ---------------------------------------------------------------- 4. similarity
def load_recognition(directory: Path | str):
    """(VectorFile, Embedder) from a folder with catalog.vec and model.tflite. Raises FileNotFoundError, ImportError."""
    from recog import vectors
    from recog.embedder import Embedder

    d = Path(directory)
    for name in ("catalog.vec", "model.tflite"):
        if not (d / name).is_file():
            raise FileNotFoundError(f"{d / name} is missing")
    return vectors.read(d / "catalog.vec"), Embedder(d / "model.tflite")


def match_vector(rgba: np.ndarray, embedder) -> np.ndarray:
    return embedder.vector(rgba)


def judge_similarity(vec: np.ndarray, vf, mug_id: str, threshold: float = MIN_SIMILARITY) -> Check:
    """Compares a match vector with the curated vectors. Pure numpy, so tests need no model."""
    if mug_id not in vf.ids:
        return Check("similarity", "fail", f"mug id {mug_id!r} has no curated vectors (not in catalog.vec)")
    k = vf.ids.index(mug_id)
    sims = vf.vectors @ vec
    own = float(sims[vf.owner == k].max())
    twins = {a if b == mug_id else b for a, b in vf.twins if mug_id in (a, b)}
    best_other, best_id = -1.0, ""
    for i, name in enumerate(vf.ids):
        if i == k or name in twins:
            continue
        s = float(sims[vf.owner == i].max()) if (vf.owner == i).any() else -1.0
        if s > best_other:
            best_other, best_id = s, name
    reasons = []
    if own < threshold:
        reasons.append(f"cosine {own:.3f} to the curated picture is under {threshold:.2f}: it does not look enough like this mug")
    if best_other > own:
        reasons.append(f"it looks more like {best_id} ({best_other:.3f}) than like {mug_id} ({own:.3f})")
    detail = f"cosine {own:.3f} to {mug_id} (threshold {threshold:.2f}); nearest other mug {best_id} {best_other:.3f}"
    if twins:
        detail += f"; twins of {mug_id} ignored: {', '.join(sorted(twins))}"
    return Check("similarity", "fail" if reasons else "pass", "; ".join(reasons) if reasons else detail, own)


def check_similarity(flat: np.ndarray, mug_id: str, directory: Path | str, threshold: float) -> Check:
    try:
        vf, emb = load_recognition(directory)
    except (FileNotFoundError, ImportError) as e:
        return Check("similarity", "skip", f"not checked: {e}")
    with tempfile.TemporaryDirectory(prefix="muki-contrib-") as tmp:
        path = Path(tmp) / "flat.png"
        path.write_bytes(png_bytes(flat))
        try:
            rgba = cutout.bake(path, f"contrib-{mug_id}")  # a name without hand edits
        except cutout.CutoutError as e:
            return Check("similarity", "fail", f"cut-out refused: {e}")
    return judge_similarity(match_vector(rgba, emb), vf, mug_id, threshold)


# ---------------------------------------------------------------- 5. duplicate
def dhash(im: Image.Image) -> str:
    """64-bit difference hash as 16 hex digits."""
    g = np.asarray(im.convert("L").resize((9, 8), Image.LANCZOS), np.int16)
    bits = (g[:, 1:] > g[:, :-1]).flatten()
    return f"{int(''.join('1' if b else '0' for b in bits), 2):016x}"


def hamming(a: str, b: str) -> int:
    return bin(int(a, 16) ^ int(b, 16)).count("1")


def check_duplicate(sha: str, dh: str, seen: Path | str | None) -> Check:
    if seen is None:
        return Check("duplicate", "info", f"not compared, no --seen list given; sha256 {sha[:16]}..., dhash {dh}")
    for line in Path(seen).read_text().splitlines():
        parts = line.split(None, 1)
        if not parts or parts[0].startswith("#"):
            continue
        key, label = parts[0].lower(), (parts[1] if len(parts) > 1 else "an earlier photo")
        if key == sha:
            return Check("duplicate", "fail", f"exact copy of {label}")
        if len(key) == 16 and hamming(key, dh) <= DUP_HAMMING:
            return Check("duplicate", "fail", f"near copy of {label} (hash distance {hamming(key, dh)})")
    return Check("duplicate", "pass", f"not in the seen list; sha256 {sha[:16]}..., dhash {dh}")


# ---------------------------------------------------------------- driver
def run(photo: Path, mug_id: str, recognition_dir: Path | str | None, min_side: int = MIN_SIDE,
        min_similarity: float = MIN_SIMILARITY, seen: Path | str | None = None) -> Report:
    rep = Report(str(photo), mug_id)
    rep.sha256 = hashlib.sha256(Path(photo).read_bytes()).hexdigest()
    im = load_photo(photo)
    rep.dhash = dhash(im)
    rep.checks.append(check_resolution(im.size, min_side))
    bg, flat = check_background(scaled(im))
    rep.checks.append(bg)
    if flat is None:
        rep.add("mug only", "skip", "needs a plain background first")
        rep.add("similarity", "skip", "needs a plain background first")
    else:
        rep.checks.append(check_mug_only(flat))
        if recognition_dir is None:
            rep.add("similarity", "skip", "not checked: no --recognition-dir (or MUKI_RECOGNITION_DIR)")
        else:
            rep.checks.append(check_similarity(flat, mug_id, recognition_dir, min_similarity))
    rep.checks.append(check_duplicate(rep.sha256, rep.dhash, seen))
    return rep


def render(rep: Report) -> str:
    mark = {"pass": "PASS", "fail": "FAIL", "skip": "SKIP", "info": "INFO"}
    lines = [f"{rep.photo}  mug {rep.mug_id}"]
    lines += [f"  {mark[c.status]}  {c.name:<11} {c.detail}" for c in rep.checks]
    lines.append(f"  Not checked, look yourself: watermark, text on the photo, retouching, who took it.")
    lines.append(f"Result: {rep.verdict.upper()}" + ("  (a check was skipped)" if rep.verdict == "partial" else ""))
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Check a contributed mug photo.")
    ap.add_argument("photo", type=Path)
    ap.add_argument("mug_id", help="catalog mug id, for example m-12")
    ap.add_argument("--recognition-dir", default=os.environ.get("MUKI_RECOGNITION_DIR"),
                    help="folder with catalog.vec and model.tflite (default: $MUKI_RECOGNITION_DIR)")
    ap.add_argument("--min-side", type=int, default=MIN_SIDE)
    ap.add_argument("--min-similarity", type=float, default=MIN_SIMILARITY)
    ap.add_argument("--seen", type=Path, help="file of `sha256-or-dhash label` lines for the duplicate check")
    ap.add_argument("--json", action="store_true", help="print the report as JSON")
    a = ap.parse_args(argv)
    try:
        rep = run(a.photo, a.mug_id, a.recognition_dir, a.min_side, a.min_similarity, a.seen)
    except (OSError, ValueError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    print(json.dumps(rep.to_dict(), indent=2) if a.json else render(rep))
    return {"pass": 0, "fail": 1, "partial": 3}[rep.verdict]


if __name__ == "__main__":
    raise SystemExit(main())
