"""Bakes real mug photos into the style C paper cut-out of the image pack.

One photo in, one 512 px WebP with alpha out: the mug cut free of its background, a loose scissor cut round it
with a paper-toned margin, a lighter fibre rim, a thin pencil edge line and a flat hard-edged shadow. The app draws
the result bare (no print card). See README.md and docs/SPEC.md section 6 (the pack entry flag `cutout`).

    uv run python -I cutout.py bake SRC_DIR OUT_DIR [--pack FILE] [--thresh N] [--jobs N]
    uv run python -I cutout.py one SRC OUT.webp [--name ID]

Every number of the look is in [STYLE] (class [StyleC]). The Dart port (a later pull request) reads the same table;
change a number there, in the README table and in the Dart constants together.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage as ndi

OUT = 512  # output size in px, always square
SS = 3  # supersample factor of the working canvas
W = OUT * SS


@dataclass(frozen=True)
class StyleC:
    """The whole style C look. Lengths are in OUT (512 px) units unless it says otherwise."""

    # --- background removal
    white_thresh: int = 250
    """A pixel is background when its darkest channel is at least this and it is joined to the image border."""
    hole_white: int = 254
    """Pure white this close inside the mug (and enclosed) counts as a handle opening, shown as paper."""
    hole_min_frac: float = 0.0005
    """Smallest handle opening, as a share of the source image area (about 2000 px of a 2048 px photo)."""
    min_background_frac: float = 0.02
    """Below this share of border-joined background the photo is refused (no plain background found)."""
    alpha_present_frac: float = 0.01
    """When more than this share of the source is not opaque, its own alpha is used and no flood fill runs."""
    max_border_touch_frac: float = 0.02
    """Refused when the mug mask covers more than this share of the image border: the mug is cut off by the frame,
    or a floor or shadow band reaches the edge and was taken for part of the mug."""
    min_area_frac: float = 0.03
    max_area_frac: float = 0.90
    """Refused when the mask covers less or more than this share of the image (a speck, or nearly the whole frame)."""
    max_aspect: float = 4.0
    """Refused when the mask's bounding box is longer than this many times its short side."""
    matte_erode_px: int = 3
    """The mug mask shrinks by this much (source photo px, before scaling) to drop the white fringe."""
    matte_blur_sigma: float = 0.9
    """Gaussian sigma of the soft matte, working px."""
    crop_pad_px: int = 6
    """Source px kept round the mug bounding box before scaling."""

    # --- placement
    mug_size: int = 436
    """The longest side of the mug (handle included) on the 512 canvas, before margin and shadow. The 38 px left
    each side of a wide mug hold margin 25, wobble 6.5 and shadow 5."""
    foot_gap_px: float = 35.0
    """Gap between the foot of the mug and the bottom of the canvas (margin, shadow and a little air). The mug
    stands on the foot of its box like a pencil mug, so a wide mug sits low in the square, not in the middle. A mug
    as tall as it is wide already has about this much."""

    # --- loose scissor cut
    margin_px: float = 25.0
    """Paper margin round the mug (distance of the cut from the mug)."""
    wobble_px: float = 6.5
    """How far the margin wanders (smooth noise, two scales 26 px and 9 px)."""
    simplify_px: float = 5.5
    """Polygon simplification: the cut is a polygon with straight scissor runs."""
    vertex_jitter_px: float = 1.3
    """Random shift of every polygon vertex."""
    snips: int = 6
    """How many straight shortcuts are cut across corners."""
    snip_len_px: float = 80.0
    """Length of one shortcut."""
    fibre_jitter_px: float = 0.7
    """Fine roughness added to the edge (edges split every 7 px, each point shifted by up to this)."""
    close_px: float = 7.0
    """Scissors skip concavities smaller than this (morphological close of the mug before offsetting)."""
    keep_rim_px: float = 3.0
    """The cut never comes closer to the mug than this."""

    # --- paper
    paper: tuple[int, int, int] = (233, 225, 207)
    """Paper tone (sRGB). The margin and the handle opening show it."""
    grain: float = 3.4
    """Paper grain strength in 0..255 units."""
    fibres: int = 40
    """Count of faint fibre strokes in the paper."""

    # --- edges
    rim_px: float = 3.2
    """Width of the lighter torn-fibre rim at the cut edge."""
    rim_colour: tuple[int, int, int] = (248, 244, 233)
    """Colour of the fibre rim."""
    rim_gap: float = 0.55
    """Rim strength where the noise is low (the rim is patchy between this and 1.0)."""
    line_px: float = 1.3
    """Width of the pencil edge line, inside the cut."""
    line_colour: tuple[int, int, int] = (92, 90, 98)
    """Pencil grey of the edge line."""
    line_alpha: float = 0.6
    """Strength of the edge line (before its own wobble, 0.62 to 1.0 of this)."""

    # --- shadow
    shadow_dx: float = 5.0
    shadow_dy: float = 7.0
    """Flat shadow offset, right and down. Never blurred."""
    shadow_colour: tuple[int, int, int] = (46, 40, 56)
    shadow_alpha: float = 0.38
    """One fixed ink alpha (owner decision D4)."""

    # --- file
    webp_quality: int = 80
    """Lossy WebP quality of the pack pictures (owner decision 2026-12-19, "Balanced": 80, was 88)."""
    webp_alpha_quality: int = 60
    """Lossy alpha quality; 60 looks the same as 100 and saves 1.5 to 2 KB per picture."""
    webp_sharp_yuv: bool = True
    """Sharper colour conversion (cwebp `-sharp_yuv`). Pillow cannot set it, so the pack is encoded with `cwebp`
    (`brew install webp`); without cwebp Pillow encodes the same settings without it (about 0.8 ssimulacra2 worse)."""


STYLE = StyleC()


class CutoutError(Exception):
    """The photo cannot be cut out (no plain background, nothing left after cleanup)."""


def seed_of(name: str) -> int:
    return int(hashlib.sha1(name.encode()).hexdigest()[:8], 16)


# ---------------------------------------------------------------- segmentation
def load_rgb_mask(path: Path | str, st: StyleC = STYLE, thresh: int | None = None):
    """Read a photo (by content, not by extension) and return (rgb uint8 h*w*3, mug mask bool, hole mask bool).

    Uses the photo's own alpha when it has some, else floods the near-white background in from the border.
    """
    thresh = st.white_thresh if thresh is None else thresh
    with Image.open(path) as im:
        # phone and shop photos carry an orientation tag: stand the mug upright first
        a = np.array(ImageOps.exif_transpose(im).convert("RGBA"))
    rgb = a[..., :3].copy()
    alpha = a[..., 3].astype(np.float32) / 255.0
    hole = np.zeros(alpha.shape, bool)
    if (alpha < 0.99).mean() > st.alpha_present_frac:
        mask = alpha > 0.5
        rgb[alpha < 0.05] = 255
    else:
        mn = rgb.min(2)
        lab, _ = ndi.label(mn >= thresh)
        edge = np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])
        bg = np.isin(lab, np.unique(edge[edge > 0]))
        if bg.mean() < st.min_background_frac:
            raise CutoutError("no plain background joined to the border")
        mask = ~bg
        enclosed = (mn >= st.hole_white) & mask
        l2, n2 = ndi.label(enclosed)
        if n2:
            areas = ndi.sum(enclosed, l2, range(1, n2 + 1))
            least = st.hole_min_frac * mask.size
            for i, area in enumerate(areas, 1):
                if area >= least:
                    hole |= l2 == i
    # clean up: open to kill specks, keep the biggest piece
    mask = ndi.binary_opening(mask, structure=np.ones((3, 3)), iterations=1)
    lab, n = ndi.label(mask)
    if n > 1:
        areas = ndi.sum(mask, lab, range(1, n + 1))
        mask = lab == (1 + int(np.argmax(areas)))
    if not mask.any():
        raise CutoutError("nothing left after cleanup")
    check_mask(mask, st)
    return rgb, mask, hole & mask


def check_mask(mask: np.ndarray, st: StyleC = STYLE) -> None:
    """Refuses a mask that cannot be a whole mug on a plain background. A wrong picture is worse than none."""
    border = np.concatenate([mask[0], mask[-1], mask[:, 0], mask[:, -1]])
    if border.mean() > st.max_border_touch_frac:
        raise CutoutError(f"the mug touches the edge of the photo ({border.mean():.0%} of the border)")
    area = mask.mean()
    if area < st.min_area_frac:
        raise CutoutError(f"the mug fills only {area:.1%} of the photo")
    if area > st.max_area_frac:
        raise CutoutError(f"the mug fills {area:.0%} of the photo: no plain background found")
    ys, xs = np.where(mask)
    w, h = xs.max() - xs.min() + 1, ys.max() - ys.min() + 1
    if max(w, h) / min(w, h) > st.max_aspect:
        raise CutoutError(f"the cut is {w}x{h} px, too long and thin for a mug")


def finish_matte(hard: np.ndarray, st: StyleC) -> np.ndarray:
    """Soft matte from the hard mask: erode a little (kills the white fringe), blur."""
    m = hard
    if st.matte_erode_px > 0:
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * st.matte_erode_px + 1,) * 2)
        m = cv2.erode(m.astype(np.uint8), k) > 0
    return cv2.GaussianBlur(m.astype(np.float32), (0, 0), st.matte_blur_sigma)


# ---------------------------------------------------------------- helpers
def noise_field(rng, size: int, sigma: float) -> np.ndarray:
    n = rng.standard_normal((size, size)).astype(np.float32)
    n = cv2.GaussianBlur(n, (0, 0), sigma)
    n /= np.abs(n).max() + 1e-6
    return n


def _ellipse(px: float) -> np.ndarray:
    r = int(px * SS)
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def place(rgb, hard, hole, st: StyleC):
    """Crop to the mug, scale its longest side to `mug_size`, centre it across the working canvas (W*W) and stand it
    `foot_gap_px` above the bottom.

    Returns the canvas rgb (float, white outside), the soft alpha and the handle-opening alpha.
    """
    ys, xs = np.where(hard)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    pad = st.crop_pad_px
    cy0, cx0 = max(0, y0 - pad), max(0, x0 - pad)
    cy1, cx1 = min(hard.shape[0], y1 + pad), min(hard.shape[1], x1 + pad)
    crop = rgb[cy0:cy1, cx0:cx1]
    soft = finish_matte(hard, st)[cy0:cy1, cx0:cx1]
    holec = hole[cy0:cy1, cx0:cx1].astype(np.float32)
    scale = st.mug_size * SS / max(x1 - x0, y1 - y0)
    nw, nh = round(crop.shape[1] * scale), round(crop.shape[0] * scale)
    r = np.array(Image.fromarray(crop).resize((nw, nh), Image.LANCZOS)).astype(np.float32)
    s = cv2.resize(soft, (nw, nh), interpolation=cv2.INTER_AREA)
    h = cv2.resize(holec, (nw, nh), interpolation=cv2.INTER_AREA)
    cr = np.full((W, W, 3), 255, np.float32)
    ca = np.zeros((W, W), np.float32)
    ch = np.zeros((W, W), np.float32)
    foot = round((y1 - cy0) * scale)  # the foot of the mug inside the scaled crop, not the crop's padding
    ox, oy = W // 2 - nw // 2, W - round(st.foot_gap_px * SS) - foot
    cr[oy : oy + nh, ox : ox + nw] = r
    ca[oy : oy + nh, ox : ox + nw] = s
    ch[oy : oy + nh, ox : ox + nw] = h
    return cr, ca, ch


def polygon_cut(base: np.ndarray, rng, st: StyleC) -> np.ndarray:
    """The hand cut outline round the boolean mask `base` (W*W), as a boolean mask of the paper piece."""
    loose = cv2.morphologyEx(base.astype(np.uint8), cv2.MORPH_CLOSE, _ellipse(st.close_px))
    dist = cv2.distanceTransform((1 - loose).astype(np.uint8), cv2.DIST_L2, 5)
    n = noise_field(rng, W, 26 * SS) * 0.8 + noise_field(rng, W, 9 * SS) * 0.4
    n /= max(1.0, np.abs(n).max())
    region = (dist <= (st.margin_px + st.wobble_px * n) * SS).astype(np.uint8)
    region = ndi.binary_fill_holes(region).astype(np.uint8)
    contours, _ = cv2.findContours(region, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(contours, key=cv2.contourArea)
    pts = list(map(tuple, cv2.approxPolyDP(c, st.simplify_px * SS, True)[:, 0, :].astype(np.float32)))
    for _ in range(st.snips):
        count = len(pts)
        if count < 12:
            break
        i = int(rng.integers(0, count))
        j, acc = i, 0.0
        while acc < st.snip_len_px * SS and (j - i) < count // 3:
            a, b = pts[j % count], pts[(j + 1) % count]
            acc += math.hypot(b[0] - a[0], b[1] - a[1])
            j += 1
        if j - i >= 3:
            dropped = {x % count for x in range(i + 1, j)}
            pts = [p for x, p in enumerate(pts) if x not in dropped]
    arr = np.array(pts, np.float32)
    arr += rng.normal(0, st.vertex_jitter_px * SS, arr.shape).astype(np.float32)
    rough = []
    for a, b in zip(arr, np.roll(arr, -1, axis=0)):
        steps = max(1, int(float(np.hypot(*(b - a))) / (7 * SS)))
        for t in range(steps):
            rough.append(a + (b - a) * (t / steps) + rng.normal(0, st.fibre_jitter_px * SS, 2))
    canvas = np.zeros((W, W), np.uint8)
    cv2.fillPoly(canvas, [np.round(np.array(rough, np.float32)).astype(np.int32)], 255, lineType=cv2.LINE_8)
    keep = cv2.dilate(base.astype(np.uint8), _ellipse(st.keep_rim_px)) > 0
    return (canvas > 0) | keep


def aa(mask: np.ndarray) -> np.ndarray:
    return cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 0.7)


def shifted(mask: np.ndarray, dx: float, dy: float) -> np.ndarray:
    m = np.float32([[1, 0, dx * SS], [0, 1, dy * SS]])
    return cv2.warpAffine(mask, m, (W, W), flags=cv2.INTER_LINEAR)


def paper_texture(rng, st: StyleC) -> np.ndarray:
    tex = np.zeros((W, W, 3), np.float32) + np.array(st.paper, np.float32)
    g = rng.standard_normal((W // 2, W // 2)).astype(np.float32)
    g = cv2.resize(cv2.GaussianBlur(g, (0, 0), 0.7), (W, W), interpolation=cv2.INTER_LINEAR)
    tex += (g * st.grain + noise_field(rng, W, 30 * SS) * 1.6)[..., None]
    fib = np.zeros((W, W), np.float32)
    for _ in range(st.fibres):
        x, y = rng.integers(0, W, 2)
        ang = rng.uniform(0, math.pi)
        length = rng.uniform(6, 22) * SS
        end = (int(x + length * math.cos(ang)), int(y + length * math.sin(ang)))
        cv2.line(fib, (int(x), int(y)), end, 1.0, 1, cv2.LINE_AA)
    return tex - (fib * 5.0)[..., None]


def over(dst_rgb, dst_a, src_rgb, src_a):
    """Straight-alpha 'over'."""
    oa = src_a + dst_a * (1 - src_a)
    orgb = (src_rgb * src_a[..., None] + dst_rgb * (dst_a * (1 - src_a))[..., None]) / np.maximum(oa[..., None], 1e-6)
    return orgb, oa


def to_rgba(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Working canvas (straight alpha) down to 512 px RGBA uint8, averaged in premultiplied space."""
    prem = cv2.resize(rgb * alpha[..., None], (OUT, OUT), interpolation=cv2.INTER_AREA)
    al = cv2.resize(alpha, (OUT, OUT), interpolation=cv2.INTER_AREA)
    out_rgb = np.where(al[..., None] > 1e-4, prem / np.maximum(al[..., None], 1e-4), 0)
    return np.dstack([np.clip(out_rgb, 0, 255), np.clip(al * 255, 0, 255)]).astype(np.uint8)


# ---------------------------------------------------------------- the bake
def bake(src: Path | str, name: str, st: StyleC = STYLE, thresh: int | None = None) -> np.ndarray:
    """The style C cut-out of the photo at `src` as a 512*512*4 uint8 array.

    `name` (the pack entry or mug id) seeds the cut, so the same photo always gives the same paper.
    """
    rgb, hard, hole = load_rgb_mask(src, st, thresh)
    rng = np.random.default_rng(seed_of(name + "C"))
    cr, ca, ch = place(rgb, hard, hole, st)

    piece = polygon_cut(ca > 0.5, rng, st)
    piece_a = aa(piece)
    # the handle opening shows paper, not the white of the photo
    photo_a = ca * (1 - np.clip(ch * 1.2, 0, 1))
    body_rgb, body_a = over(paper_texture(rng, st), piece_a, cr, photo_a)

    # lighter fibre rim, as on a roughly cut page edge
    inner = cv2.erode(piece.astype(np.uint8), _ellipse(st.rim_px)) > 0
    patch = noise_field(rng, W, 3 * SS) > -0.2
    rim = np.clip(piece_a - aa(inner), 0, 1) * (st.rim_gap + (1 - st.rim_gap) * patch)
    body_rgb = body_rgb * (1 - rim[..., None]) + np.array(st.rim_colour, np.float32) * rim[..., None]

    # thin pencil-grey edge line on the inside of the cut
    inner = cv2.erode(piece.astype(np.uint8), _ellipse(st.line_px)) > 0
    line = np.clip(piece_a - aa(inner), 0, 1)
    line *= 0.62 + 0.38 * (noise_field(rng, W, 4 * SS) * 0.5 + 0.5)
    line *= st.line_alpha
    body_rgb = body_rgb * (1 - line[..., None]) + np.array(st.line_colour, np.float32) * line[..., None]

    # flat hard-edged shadow, no blur
    shadow_a = shifted(piece_a, st.shadow_dx, st.shadow_dy) * st.shadow_alpha
    out_rgb, out_a = over(np.zeros_like(body_rgb) + np.array(st.shadow_colour, np.float32), shadow_a, body_rgb, body_a)
    return to_rgba(out_rgb, out_a)


def save_webp(rgba: np.ndarray, out: Path | str, st: StyleC = STYLE) -> int:
    """Writes the lossy WebP of the pack (colour `webp_quality`, alpha `webp_alpha_quality`, `-sharp_yuv` when
    cwebp is installed) and returns its size in bytes."""
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    cwebp = shutil.which("cwebp") if st.webp_sharp_yuv else None
    if cwebp:
        with tempfile.TemporaryDirectory() as t:
            png = Path(t) / "in.png"
            Image.fromarray(rgba, "RGBA").save(png)
            cmd = [cwebp, "-quiet", "-q", str(st.webp_quality), "-alpha_q", str(st.webp_alpha_quality), "-m", "6",
                   "-sharp_yuv", str(png), "-o", str(out)]
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode:
                raise RuntimeError(f"cwebp failed: {r.stderr.strip()}")
    else:
        Image.fromarray(rgba, "RGBA").save(
            out, "WEBP", quality=st.webp_quality, alpha_quality=st.webp_alpha_quality, method=6
        )
    return out.stat().st_size


def save_master(rgba: np.ndarray, out: Path | str) -> int:
    """Writes the lossless 512 px WebP master (what `tools/recognition` builds vectors from; no generation loss)."""
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(out, "WEBP", lossless=True, quality=100, method=6)
    return out.stat().st_size


# ---------------------------------------------------------------- pack file
def write_pack(out: Path | str, entries: list[tuple[str, bytes, bool]]) -> None:
    """Writes a pack file (docs/SPEC.md section 6): `MKHP`, header length, JSON header, then the entry bytes.

    `entries` is (name, bytes, cutout). The header entry carries `"cutout": true` only for a cut-out, so a pack
    of plain photos is byte for byte what it was before the flag existed.
    """
    header, offset = [], 0
    for name, data, cutout in entries:
        item: dict[str, object] = {"name": name, "offset": offset, "length": len(data)}
        if cutout:
            item["cutout"] = True
        header.append(item)
        offset += len(data)
    blob = json.dumps({"entries": header}, separators=(",", ":")).encode()
    with open(out, "wb") as f:
        f.write(b"MKHP" + struct.pack(">I", len(blob)) + blob)
        for _, data, _ in entries:
            f.write(data)


SOURCE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}


def _bake_one(job: tuple[Path, Path, int | None, Path | None]) -> tuple[str, int | str]:
    """One photo for a worker process: (file name, size in bytes or the reason it was refused). With a master
    path the lossless master is written too."""
    src, out, thresh, master = job
    try:
        rgba = bake(src, src.stem, STYLE, thresh)
        if master is not None:
            save_master(rgba, master)
        return src.name, save_webp(rgba, out)
    except Exception as e:  # any one bad photo must not lose the batch
        return src.name, f"{type(e).__name__}: {e}" if not isinstance(e, CutoutError) else str(e)


def bake_folder(
    src_dir: Path,
    out_dir: Path,
    pack: Path | None,
    thresh: int | None,
    jobs: int = 1,
    st: StyleC = STYLE,
    master_pack: Path | None = None,
) -> int:
    """Bakes every photo of `src_dir` to `out_dir/<stem>.webp`, `jobs` at a time. Writes `out_dir/index.json` (the
    pack entries) and, with `pack`, the pack file, whatever went wrong with single photos. A photo that cannot be
    cut out, or has the same stem as an earlier one (the pack names must be unique), is reported and left out. A file
    with an unknown suffix is named and ignored. With `master_pack` the lossless masters go to
    `out_dir/master/<stem>.webp` and into a second pack file (same names and order, for `tools/recognition`).
    Returns how many were left out."""
    failed, work, stems = 0, [], {}
    for f in sorted(src_dir.iterdir()):
        if f.is_dir() or f.name.startswith("."):
            continue
        if f.suffix.lower() not in SOURCE_SUFFIXES:
            print(f"ignored {f.name}: not a .jpg, .png or .webp photo", file=sys.stderr)
            continue
        key = f.stem.lower()  # case-insensitive disks would write one file for two names
        if key in stems:
            print(f"skip {f.name}: same name as {stems[key]} (pack names must be unique)", file=sys.stderr)
            failed += 1
            continue
        stems[key] = f.name
        master = out_dir / "master" / f"{f.stem}.webp" if master_pack else None
        work.append((f, out_dir / f"{f.stem}.webp", thresh, master))
    results = []
    if jobs > 1 and len(work) > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(_bake_one, w) for w in work]
            for w, fut in zip(work, futures):
                try:
                    results.append(fut.result())
                except Exception as e:  # a worker killed (memory) breaks the pool
                    results.append((w[0].name, f"worker failed: {type(e).__name__}"))
    else:
        results = [_bake_one(w) for w in work]
    entries = []
    masters = []
    for (_, out, _, master), (name, outcome) in zip(work, results):
        if isinstance(outcome, str):
            print(f"skip {name}: {outcome}", file=sys.stderr)
            failed += 1
            continue
        print(f"{out.name} {outcome // 1024} KiB", flush=True)
        entries.append((out.name, out.read_bytes(), True))
        if master is not None:
            masters.append((out.name, master.read_bytes(), True))
    index = [{"name": n, "length": len(b), "cutout": c} for n, b, c in entries]
    (out_dir / "index.json").write_text(json.dumps({"entries": index}, indent=1) + "\n")
    if pack is not None:
        write_pack(pack, entries)
    if master_pack is not None:
        write_pack(master_pack, masters)
    print(f"{len(entries)} baked, {failed} left out", file=sys.stderr)
    return failed


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("bake", help="bake a folder of photos")
    b.add_argument("src_dir", type=Path)
    b.add_argument("out_dir", type=Path)
    b.add_argument("--pack", type=Path, help="also write a pack file with every entry flagged cutout")
    b.add_argument("--master-pack", type=Path, help="also write a pack of lossless 512 px masters (for tools/recognition)")
    b.add_argument("--thresh", type=int, help=f"background brightness threshold (default {STYLE.white_thresh})")
    b.add_argument("--jobs", type=int, default=1, help="photos baked at a time (one process each)")
    o = sub.add_parser("one", help="bake one photo")
    o.add_argument("src", type=Path)
    o.add_argument("out", type=Path)
    o.add_argument("--name", help="seed name (default: the file stem)")
    o.add_argument("--thresh", type=int)
    args = ap.parse_args(argv)
    if args.cmd == "bake":
        failed = bake_folder(args.src_dir, args.out_dir, args.pack, args.thresh, args.jobs, master_pack=args.master_pack)
        return 1 if failed else 0
    try:
        save_webp(bake(args.src, args.name or args.src.stem, STYLE, args.thresh), args.out)
    except Exception as e:
        print(f"{args.src}: {e}" if isinstance(e, CutoutError) else f"{args.src}: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
