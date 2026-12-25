"""Bakes real mug photos into the pictures of the image pack. One photo in, one 512 px WebP with alpha out.

Two looks:
- `close` (the pack, class [CloseCut], `bake_close`): the china itself, cut at its edge, the handle opening open, a thin
  graphite line, no paper and no shadow. The app draws the shadow where the mug stands (pack entry key `foot`).
- `paper` (style C, class [StyleC], `bake`): a loose scissor cut with a paper margin and a baked shadow. The user's own
  photos look like this, and so do the recognition masters: the phone turns a scan into this very look before it is
  compared, so `catalog.vec` must be built from it whatever the pack shows.

See README.md and docs/SPEC.md section 6 (the pack entry keys `cutout` and `foot`).

    uv run python -I cutout.py bake SRC_DIR OUT_DIR [--pack FILE] [--thresh N] [--jobs N] [--style close|paper]
    uv run python -I cutout.py one SRC OUT.webp [--name ID] [--style close|paper]

Every number of the paper look is in [STYLE] (class [StyleC]). The Dart port (a later pull request) reads the same table;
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
from dataclasses import dataclass, replace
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

    # --- mug only (ribbons, props and other things that are not the mug are dropped)
    isolate: bool = True
    """Keep only the mug body and its handle (see `isolate_mug`)."""
    core_open_frac: float = 0.35
    """Radius of the opening that finds the mug body, as a share of the body's inscribed radius. Thin parts (the
    handle, a hanging ribbon) vanish in it; the convex hull of what is left is the body."""
    handle_reach: float = 1.0
    """The handle is the mask within this many handle thicknesses (plus 2 px) round the handle opening."""

    # --- gentle colour normalisation (white glaze as the reference)
    normalise: bool = True
    glaze_target: float = 238.0
    """The white glaze of the mug (bright, low-chroma pixels) is moved towards this brightness."""
    gain_limits: tuple[float, float] = (0.9, 1.15)
    """Brightness gain is clipped to this range."""
    wb_limit: float = 0.06
    """Per-channel white-balance correction is clipped to +-this share."""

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
MAX_SOURCE = 2400
"""Photos larger than this (longest side) are scaled down when read. Hand edits are drawn in these px."""

EDITS_DIR = Path(__file__).resolve().parent / "masks"
"""Hand edits per pack entry: `masks/<name>.json`, applied after the automatic cut (see `apply_edits`)."""


def load_edits(name: str | None, edits_dir: Path | None = None) -> dict | None:
    if not name:
        return None
    f = (edits_dir or EDITS_DIR) / f"{name}.json"
    return json.loads(f.read_text()) if f.is_file() else None


def _poly_mask(shape, polys) -> np.ndarray:
    out = np.zeros(shape[:2], np.uint8)
    for poly in polys:
        cv2.fillPoly(out, [np.round(np.array(poly, np.float32)).astype(np.int32)], 1)
    return out > 0


MEASURED: dict = {}
"""The last `mirror_handle` numbers (for drawing hand edits)."""


def mirror_handle(rgb: np.ndarray, raw: np.ndarray, st: StyleC = STYLE, thresh: int | None = None, ring: dict | None = None):
    """Rebuilds a handle whose lower half is hidden (a ribbon threaded through it) as the mirror image of its upper
    half, about the row where the opening is widest. Returns (rgb, mask, hole) or None when it finds no opening.

    For a mug with a round or D-shaped handle seen straight from the side (the mini mugs' shop photos). `ring`
    overrides any of the measured numbers (y_top_in, x_in, y_eq, xb, t_top, t_side; photo px) when the ribbon
    hides too much of the opening to measure it."""
    ring = ring or {}
    thresh = st.white_thresh if thresh is None else thresh
    bright = (rgb.min(2) >= thresh) & raw
    bz = _body_zone(raw, bright, st, straight=True)
    if bz is None:
        return None
    body_zone, r_in = bz
    h, w = raw.shape
    ys, xs = np.where(body_zone)
    top, foot, cx = ys.min(), ys.max(), xs.mean()
    enclosed = ((ndi.binary_fill_holes(raw) & ~raw) | bright) & ~(cv2.dilate(body_zone.astype(np.uint8), _disk(3)) > 0)
    enclosed[:, : int(cx)] = False
    lab, n = ndi.label(enclosed)
    areas = np.bincount(lab.ravel(), minlength=n + 1)
    best = None
    for i, sl in enumerate(ndi.find_objects(lab), 1):
        if sl is None or areas[i] < max(20, 0.0005 * raw.size) or not (top <= sl[0].start <= foot):
            continue
        if best is None or sl[0].start < best[1][0].start:
            best = (i, sl)
    if best is None:
        return None
    piece = lab == best[0]
    py, px = np.where(piece)
    y_top_in, x_in = int(py.min()), int(px.max())
    rows = np.unique(py[px >= x_in - 1])
    y_eq = int(np.median(rows))
    # the body's right edge at the widest row of the opening
    xb = int(np.where(body_zone[y_eq])[0].max()) if body_zone[y_eq].any() else int(xs.max())
    # thickness of the top arm (runs up from the opening's top) and of the side arm (runs right from its edge)
    top_cols = [(int(py[px == x].min()), int(x)) for x in range(int(px.min()), x_in + 1, max(1, (x_in - int(px.min())) // 30))
                if (px == x).any()]
    mid = [y for y in range(y_top_in + (y_eq - y_top_in) // 3, y_eq + 1, max(1, (y_eq - y_top_in) // 20))]
    side_rows = [(y, int(px[py == y].max())) for y in mid if (py == y).any()]
    t_top = _run_median(raw, top_cols, -1, 0, int(r_in)) or 0.1 * r_in
    t_side = _run_median(raw, side_rows, 0, 1, int(r_in)) or t_top
    t_side = min(t_side, 1.1 * t_top)
    y_top_in, x_in, y_eq = ring.get("y_top_in", y_top_in), ring.get("x_in", x_in), ring.get("y_eq", y_eq)
    xb, t_top, t_side = ring.get("xb", xb), ring.get("t_top", t_top), ring.get("t_side", t_side)
    if "rel" in ring:  # the ring as shares of the body height, from a mini whose opening could be measured
        hgt = foot - top
        r = ring["rel"]
        y_top_in, y_eq = int(top + r["y_top_in"] * hgt), int(top + r["y_eq"] * hgt)
        x_in, t_top, t_side = int(xb + r["a_in"] * hgt), r["t_top"] * hgt, r["t_side"] * hgt
    MEASURED.update(top=int(top), foot=int(foot), xb=xb, y_top_in=y_top_in, x_in=x_in, y_eq=y_eq, t_top=t_top, t_side=t_side)
    a_in, b_in = max(1, x_in - xb), max(1, y_eq - y_top_in)
    a_out, b_out = a_in + t_side, b_in + t_top
    yy, xx = np.mgrid[0:h, 0:w]
    inner = ((xx - xb) / a_in) ** 2 + ((yy - y_eq) / b_in) ** 2 <= 1
    outer = ((xx - xb) / (a_out + 1.5)) ** 2 + ((yy - y_eq) / (b_out + 1.5)) ** 2 <= 1
    big = np.isin(lab, [i for i in range(1, n + 1) if areas[i] >= max(20, 0.0005 * raw.size)])
    upper = raw & outer & ~inner & ~body_zone & ~big & (xx > xb - 2) & (yy <= y_eq)
    lab, n = ndi.label(upper)
    if n > 1:
        upper = lab == 1 + int(np.argmax(ndi.sum(upper, lab, range(1, n + 1))))
    # a satin ribbon is textured, the glaze is smooth: wide textured patches on the handle are ribbon
    lum = rgb.astype(np.float32).mean(2)
    tex = cv2.GaussianBlur(np.abs(lum - cv2.GaussianBlur(lum, (0, 0), 1.5)), (0, 0), 4)
    rib = cv2.morphologyEx((tex > 3.5).astype(np.uint8), cv2.MORPH_OPEN, _disk(0.015 * (foot - top))) > 0
    rib = cv2.dilate(rib.astype(np.uint8), _disk(0.01 * (foot - top))) > 0  # and its soft edge
    if "rel" in ring:
        # the photo's own outline is not to be trusted here: the ring is drawn, and where the photo has no handle
        # (or a ribbon edge) under it, the colour is painted in from the handle round it
        drawn = ((xx - xb) / a_out) ** 2 + ((yy - y_eq) / b_out) ** 2 <= 1
        drawn &= ~inner & ~body_zone & (xx > xb - 2) & (yy <= y_eq)
        gap = drawn & (~upper | rib)
        upper = drawn
    else:
        gap = upper & rib
    if gap.any():
        rgb = cv2.inpaint(rgb, gap.astype(np.uint8), 5, cv2.INPAINT_TELEA)
    # the lower half: the upper half mirrored about y_eq
    span = min(y_eq, h - 1 - y_eq)
    lower = np.zeros_like(raw)
    src_rows = 2 * y_eq - np.arange(y_eq + 1, y_eq + 1 + span)
    lower[y_eq + 1 : y_eq + 1 + span] = upper[src_rows]
    out = rgb.copy()
    seg = out[y_eq + 1 : y_eq + 1 + span]
    flip = rgb[src_rows]
    sel = lower[y_eq + 1 : y_eq + 1 + span]
    seg[sel] = flip[sel]
    lower &= ~body_zone
    mask = (raw & body_zone) | upper | lower
    return out, mask, np.zeros_like(raw)


def apply_edits(rgb, mask, hole, raw, edits: dict):
    """Hand edits in source photo px (after the EXIF turn), for what the automatic cut gets wrong:

    - `erase`: polygons taken out of the mug (a ribbon beside or under the handle). Inside the cut they show paper.
    - `paint`: polygons repainted from their surroundings (cv2 inpaint), for a ribbon lying across the handle.
    - `keep`: polygons where the photo's own silhouette (`raw`, before isolation) is kept (a handle edge cut off).
    - `hole`: polygons of the handle opening; they replace the automatic opening and show paper.
    - `side: "left"`: the handle is on the left (default right).
    - `handle: "mirror"`: the handle is rebuilt from its upper half (`mirror_handle`); `paint` then repaints the
      upper half before it is mirrored.
    - `close`: read by the close cut only (`bake_close`), so it never changes the paper look or the masters: `thresh`
      (background limit), `scale` (times the common size), `erase`, `hole`, or the whole outline by hand, `body` + `handle` + `hole`.
    - `size`: [w, h] of the photo the polygons were drawn on; another photo under the same name is refused, so stale
      edits never land on a new picture."""
    h, w = mask.shape
    if "size" in edits and list(edits["size"]) != [w, h]:
        raise CutoutError(f"hand edits were drawn on a {edits['size']} photo, this one is {[w, h]}: redraw them")
    if edits.get("handle") == "mirror":
        if edits.get("paint"):  # a ribbon across the upper half goes before that half is mirrored
            rgb = cv2.inpaint(rgb, _poly_mask(mask.shape, edits["paint"]).astype(np.uint8), 7, cv2.INPAINT_TELEA)
        if edits.get("side", "right") == "left":  # the code reads a handle on the right: turn the photo over
            done = mirror_handle(np.ascontiguousarray(rgb[:, ::-1]), np.ascontiguousarray(raw[:, ::-1]), ring=edits.get("ring"))
            done = done and tuple(np.ascontiguousarray(a[:, ::-1]) for a in done)
        else:
            done = mirror_handle(rgb, raw, ring=edits.get("ring"))
        if done is None:
            raise CutoutError("handle mirror: no handle opening found")
        rgb, mask, hole = done
        edits = {k: v for k, v in edits.items() if k not in ("paint", "hole")}
    if edits.get("keep"):
        mask = mask | (raw & _poly_mask(mask.shape, edits["keep"]))
    if "hole" in edits:
        # the drawn handle opening replaces the automatic one: the photo's silhouette comes back where the automatic
        # opening was, then the drawn opening is cut out (it shows paper)
        mask = (mask & ~hole) | (raw & hole & mask & (rgb.min(2) < STYLE.white_thresh))
        mask = mask & ~_poly_mask(mask.shape, edits["hole"])
        hole = np.zeros_like(hole)
    if edits.get("paint"):
        paint = _poly_mask(mask.shape, edits["paint"])
        mask = mask | (raw & paint)
        hole = hole & ~paint
        rgb = cv2.inpaint(rgb, paint.astype(np.uint8), 7, cv2.INPAINT_TELEA)
    if edits.get("erase"):
        erase = _poly_mask(mask.shape, edits["erase"])
        mask = mask & ~erase
        hole = hole & ~erase
    return rgb, mask, hole


def load_rgb_mask(path: Path | str, st: StyleC = STYLE, thresh: int | None = None, edits: dict | None = None):
    """Read a photo (by content, not by extension) and return (rgb uint8 h*w*3, mug mask bool, hole mask bool).

    Uses the photo's own alpha when it has some, else floods the near-white background in from the border. Then keeps
    only the mug (`isolate_mug`) and applies the hand edits, if any (`apply_edits`).
    """
    thresh = st.white_thresh if thresh is None else thresh
    with Image.open(path) as im:
        # phone and shop photos carry an orientation tag: stand the mug upright first
        im = ImageOps.exif_transpose(im).convert("RGBA")
        if max(im.size) > MAX_SOURCE:  # the pack picture is 512 px: more only costs time
            im.thumbnail((MAX_SOURCE, MAX_SOURCE), Image.LANCZOS)
        a = np.array(im)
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
    raw = mask
    if st.isolate:
        bright = (rgb.min(2) >= thresh) & mask
        mask, hole = isolate_mug(mask, hole, bright, st)
    if edits:
        rgb, mask, hole = apply_edits(rgb, mask, hole, raw, edits)
    if st.isolate or edits:
        lab, n = ndi.label(mask)
        if n > 1:  # an erase can leave a crumb behind
            mask = lab == 1 + int(np.argmax(ndi.sum(mask, lab, range(1, n + 1))))
        check_mask(mask, st)
    return rgb, mask, hole & mask


def _disk(r: float) -> np.ndarray:
    r = max(1, int(round(r)))
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def _hull(mask: np.ndarray) -> np.ndarray:
    pts = cv2.findNonZero(mask.astype(np.uint8))
    out = np.zeros(mask.shape, np.uint8)
    if pts is not None:
        cv2.fillConvexPoly(out, cv2.convexHull(pts), 1)
    return out > 0


def _run_median(mask: np.ndarray, starts: list[tuple[int, int]], dy: int, dx: int, cap: int) -> float | None:
    """Median length of the mask runs that start next to the given points and go in direction (dy, dx)."""
    h, w = mask.shape
    runs = []
    for y, x in starts:
        n = 0
        y, x = y + dy, x + dx
        while 0 <= y < h and 0 <= x < w and mask[y, x] and n < cap:
            n += 1
            y, x = y + dy, x + dx
        if n:
            runs.append(n)
    return float(np.median(runs)) if len(runs) >= 3 else None


ISOLATE_MAX = 1200
"""Isolation works on the mask scaled down to this longest side (big disks on a 4000 px photo take minutes)."""


def isolate_mug(mask: np.ndarray, hole: np.ndarray, bright: np.ndarray, st: StyleC = STYLE):
    """`_isolate` on a mask no longer than ISOLATE_MAX px, the answer scaled back and laid on the full mask."""
    h, w = mask.shape
    f = ISOLATE_MAX / max(h, w)
    if f >= 1:
        return _isolate(mask, hole, bright, st)
    size = (max(1, round(w * f)), max(1, round(h * f)))

    def down(m):
        return cv2.resize(m.astype(np.uint8), size, interpolation=cv2.INTER_NEAREST) > 0

    def up(m):
        return cv2.resize(m.astype(np.uint8), (w, h), interpolation=cv2.INTER_LINEAR) > 0

    keep, hole_s = _isolate(down(mask), down(hole), down(bright), st)
    # where the full-size mask has the mug, it decides the edge; the opening comes from the small answer
    keep_full = up(keep) & (mask | up(hole_s))
    hole_full = (up(hole_s) | hole) & keep_full
    return keep_full, hole_full


def _body_zone(mask: np.ndarray, bright: np.ndarray, st: StyleC = STYLE, straight: bool = False):
    """(body zone, inscribed radius) of the mug body, or None. Step 1 of `_isolate`.

    With `straight` the sides are taken as straight lines, fitted on the upper half of the body and drawn down to the
    foot, so a ribbon hanging beside both sides of the lower body is cut off too (the mini mugs)."""
    # the handle opening is part of a flood-filled mask (enclosed white): take it out, or handle and opening
    # make one solid blob that survives the opening. White glaze lost with it comes back with the convex hull.
    # Only white that is enclosed, away from the silhouette's outer edge, is taken out: white on the body's edge (a
    # white print field, a photo with its own alpha) is body.
    solid = ndi.binary_fill_holes(mask)
    edge = solid & ~ndi.binary_erosion(solid, iterations=2)
    lab, n = ndi.label(bright)
    if n and not straight:  # (the mini mugs' mirror mode takes all white out, as it was tuned)
        # and only pieces big enough to be a handle opening: white specks of a print would riddle the core with holes
        sizes = np.bincount(lab.ravel(), minlength=n + 1)
        small = np.where(sizes < max(20, st.hole_min_frac * mask.size))[0]
        bright = bright & ~np.isin(lab, np.concatenate([np.unique(lab[edge & bright]), small]))
    m8 = (mask & ~bright).astype(np.uint8)
    r_in = float(cv2.distanceTransform(m8, cv2.DIST_L2, 5).max())
    core = cv2.morphologyEx(m8, cv2.MORPH_OPEN, _disk(st.core_open_frac * r_in)) > 0
    lab, n = ndi.label(core)
    if n == 0:
        return None
    if n > 1:
        core = lab == 1 + int(np.argmax(ndi.sum(core, lab, range(1, n + 1))))
    r_open = st.core_open_frac * r_in
    hull = _hull(core)
    if straight:
        hull = _symmetric(hull, mask)
        hull = _straight_sides(hull, mask, bright)
    # the opening rounds the body's corners by up to 0.41 r: give them back inside the body's bounding box
    cy, cxs = np.where(core)
    box = np.zeros_like(mask)
    band = int(0.45 * r_open) + 1  # only the rim and foot rows have rounded corners to give back
    box[cy.min() : cy.min() + band, cxs.min() : cxs.max() + 1] = True
    box[max(cy.min(), cy.max() - band) : cy.max() + 1, cxs.min() : cxs.max() + 1] = True
    fine = cv2.morphologyEx(m8, cv2.MORPH_OPEN, _disk(0.1 * r_in)) > 0  # keeps corners, drops a ribbon's end
    corners = fine & box & (cv2.dilate(hull.astype(np.uint8), _disk(0.45 * r_open)) > 0)
    body_zone = cv2.dilate((hull | corners).astype(np.uint8), _disk(2)) > 0
    return body_zone, r_in


def _symmetric(hull: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """A body seen straight from the side is mirror symmetric: what sticks out on one side only (where the handle or
    a ribbon joins the body) is not body. The axis is the median middle of the hull's rows."""
    rows = np.where(hull.any(1))[0]
    mids = [(np.argmax(hull[y]) + hull.shape[1] - 1 - np.argmax(hull[y][::-1])) / 2 for y in rows]
    axis = float(np.median(mids))
    mirror = cv2.warpAffine(hull.astype(np.uint8), np.float32([[-1, 0, 2 * axis], [0, 1, 0]]), (mask.shape[1], mask.shape[0]),
                            flags=cv2.INTER_NEAREST) > 0
    return hull & mirror


def _straight_sides(hull: np.ndarray, mask: np.ndarray, bright: np.ndarray) -> np.ndarray:
    """The body's sides as straight lines (see `_body_zone`, `straight`)."""
    # the side with the handle and the lower body (where a ribbon hangs) are not to be trusted: the axis comes
    # from the rim's top rows, the side from the left edge of the upper body, the right side is its mirror
    rows = np.where(hull.any(1))[0]
    y0, y1 = int(rows.min()), int(rows.max())
    span = y1 - y0
    m = mask & ~bright
    def edges(y):
        xs_ = np.where(m[y])[0]
        return (xs_.min(), xs_.max()) if len(xs_) else None
    rim = [e for e in (edges(y) for y in range(y0, y0 + max(2, int(0.04 * span)))) if e]
    axis2 = float(np.median([l + r for l, r in rim]))
    fit = [y for y in range(y0 + int(0.12 * span), y0 + int(0.5 * span)) if edges(y)]
    bl = np.polyfit(fit, [edges(y)[0] for y in fit], 1)
    yy, xx = np.mgrid[0 : hull.shape[0], 0 : hull.shape[1]]
    left = np.polyval(bl, yy)
    band = (xx >= left - 2) & (xx <= axis2 - left + 2)
    hull &= band
    # the rim: from the photo's first row inside the band down to a fifth of the body, all of it is mug (its
    # white glaze may be joined to the background and left out of the silhouette)
    inband = np.where((band & mask).any(1))[0]
    rim_top = int(inband.min()) if len(inband) else y0
    hull |= band & (yy >= rim_top) & (yy < y0 + 0.2 * span)
    return hull


def _isolate(mask: np.ndarray, hole: np.ndarray, bright: np.ndarray, st: StyleC = STYLE):
    """Only the mug: its body plus the handle round the handle opening. Drops a ribbon threaded through the handle,
    a stand, a spoon or anything else joined to the silhouette that is not body or handle.

    1. The body: open the silhouette with a disk (thin parts vanish), keep the biggest piece, take its convex hull
       (a mug body seen from the side is convex).
    2. The handle opening: background pieces enclosed by the silhouette next to the body, all on one side. Their
       convex hull is the opening (a ribbon through the handle splits it into pieces; the hull joins them again).
    3. The handle: the silhouette within a handle thickness of the opening, on that side, no lower than the foot,
       joined to the body. The thickness is the median run of the silhouette above and beside the opening.
    Without an opening (cup without a handle, handle seen edge on) the body and the pieces beside it that stay
    within its height are kept. Returns (mask, hole)."""
    bz = _body_zone(mask, bright, st)
    if bz is None:
        return mask, hole
    body_zone, r_in = bz
    body = mask & body_zone
    ys, xs = np.where(body)
    top, foot, cx = ys.min(), ys.max(), xs.mean()

    # handle opening candidates: enclosed background, outside the body, touching or near it
    enclosed = (ndi.binary_fill_holes(mask) & ~mask) | bright
    enclosed &= ~(cv2.dilate(body_zone.astype(np.uint8), _disk(3)) > 0)
    near = cv2.dilate(body_zone.astype(np.uint8), _disk(0.3 * r_in)) > 0
    lab, n = ndi.label(enclosed)
    pieces = []
    least = max(20, 0.0002 * mask.size)
    areas = np.bincount(lab.ravel(), minlength=n + 1)
    for i, sl in enumerate(ndi.find_objects(lab), 1):
        if sl is None or areas[i] < least:
            continue
        p = lab[sl] == i
        if (p & near[sl]).any():
            py, px = np.where(p)
            if top - 2 <= py.mean() + sl[0].start <= foot:
                full = np.zeros_like(mask)
                full[sl] = p
                pieces.append((int(areas[i]), px.mean() + sl[1].start > cx, full))
    rest = mask & ~body_zone
    if pieces:
        right = sum(a for a, r, _ in pieces if r) >= sum(a for a, r, _ in pieces if not r)
        opening = np.zeros_like(mask)
        for _, r, p in pieces:
            if r == right:
                opening |= p
        opening = _hull(opening) & ~body_zone
        oy, ox = np.where(opening)
        cap = int(r_in)
        col_tops = [(int(oy[ox == x].min()), int(x)) for x in np.unique(ox)[:: max(1, len(np.unique(ox)) // 40)]]
        step = 1 if right else -1
        row_edge = []
        for y in np.unique(oy)[:: max(1, len(np.unique(oy)) // 40)]:
            xr = ox[oy == y]
            row_edge.append((int(y), int(xr.max() if right else xr.min())))
        runs = [t for t in (_run_median(mask, col_tops, -1, 0, cap), _run_median(mask, row_edge, 0, step, cap)) if t]
        thick = min(runs) if runs else 0.12 * r_in * 2
        zone = cv2.dilate(opening.astype(np.uint8), _disk(st.handle_reach * thick + 2)) > 0
        handle = rest & zone & ~opening
        side = np.zeros_like(mask)
        if right:
            side[:, int(cx):] = True
        else:
            side[:, : int(cx) + 1] = True
        handle &= side
        handle[foot + 1 :] = False
        hole = hole | opening
    else:
        handle = rest.copy()
        handle[foot + 1 :] = False
    # keep the handle pieces joined to the body
    lab, n = ndi.label(handle)
    touch = cv2.dilate(body.astype(np.uint8), _disk(2)) > 0
    joined = np.unique(lab[touch & handle])
    keep = body | np.isin(lab, joined[joined > 0])
    if pieces:
        keep |= opening  # inside the cut; shown as paper through `hole` (a ribbon through the handle goes too)
    return keep, hole & keep


def _white_glaze(edits: dict | None) -> bool:
    """False when the hand edits say {"close": {"normalise": false}}: a cream or hand painted glaze."""
    return (edits or {}).get("close", {}).get("normalise", True)


def normalise_colour(rgb: np.ndarray, mask: np.ndarray, st: StyleC = STYLE) -> np.ndarray:
    """Gentle exposure and white balance: the mug's white glaze (bright, nearly grey pixels) is moved towards a
    neutral `glaze_target`. Gains are clipped (`gain_limits`, `wb_limit`), so the print keeps its own colours."""
    px = rgb[mask].astype(np.float32)
    if len(px) < 100:
        return rgb
    lum = px.mean(1)
    chroma = px.max(1) - px.min(1)
    glaze = px[(chroma < 22) & (lum >= np.percentile(lum, 70))]
    if len(glaze) < 50:
        return rgb
    med = np.median(glaze, 0)
    gain = float(np.clip(st.glaze_target / max(med.mean(), 1.0), *st.gain_limits))
    wb = np.clip(med.mean() / np.maximum(med, 1.0), 1 - st.wb_limit, 1 + st.wb_limit)
    out = rgb.astype(np.float32) * (gain * wb)[None, None, :]
    return np.clip(out, 0, 255).astype(np.uint8)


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
    edits = load_edits(name)
    rgb, hard, hole = load_rgb_mask(src, st, thresh, edits)
    if st.normalise and _white_glaze(edits):
        rgb = normalise_colour(rgb, hard & ~hole, st)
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


# ---------------------------------------------------------------- the close cut (the pack pictures)
@dataclass(frozen=True)
class CloseCut:
    """The look of the pack pictures the app shows: the china itself, cut at its edge, the handle opening open, no
    paper and no shadow (the app draws the shadow where the mug stands). Lengths are in OUT (512 px) units."""

    body_height: float = 384.0
    """Height of the mug body on the canvas: every mug has the same, so they look the same size side by side."""
    max_width: float = 496.0
    """A wide piece (a bowl) is made smaller until body and handle fit this."""
    foot_y: float = 504.0
    """The row the foot stands on, the same for every mug."""
    smooth_px: float = 1.5
    """Gaussian sigma that takes the pixel steps out of the outline."""
    inset_px: float = 0.7
    """The outline moves in by this much, off the mixed pixels of the old background."""
    clean_px: float = 1.6
    """Colours this close to the outline are replaced by the nearest colour further in: no halo."""
    line_px: float = 2.6
    """Width of the graphite line just inside the outline."""
    line_colour: tuple[int, int, int] = (74, 68, 82)
    line_shade: float = 0.72
    """Strength of that line on the shadow side (right and below) ..."""
    line_light: float = 0.26
    """... and on the lit side. White china on cream paper needs it to be seen."""
    body_open: float = 0.3
    """The body is the silhouette opened with a disk of this share of its inscribed radius: the handle vanishes."""
    dent: float = 0.03
    """Dents in the body's edge up to this deep (share of its height) are lost white glaze and are filled."""
    foot_band: float = 0.05
    """The share of the body height, from the foot up, that says where the mug touches the shelf."""


CLOSE = CloseCut()
CLOSE_SS = 2
"""Supersample factor of the close cut (its edge has a soft alpha of its own, so 2 is enough)."""


def _body(solid: np.ndarray, open_frac: float) -> np.ndarray:
    """The mug without its handle: the silhouette opened with a disk wider than the handle, the biggest piece. By
    distances, so a big disk costs nothing."""
    m = np.pad(solid.astype(np.uint8), 1)
    d = cv2.distanceTransform(m, cv2.DIST_L2, 5)
    r = open_frac * float(d.max())
    core = d > r
    out = cv2.distanceTransform((~core).astype(np.uint8), cv2.DIST_L2, 5) <= r
    lab, n = ndi.label(out)
    if n > 1:
        out = lab == 1 + int(np.argmax(ndi.sum(out, lab, range(1, n + 1))))
    return out[1:-1, 1:-1] & solid


def open_handle(rgb: np.ndarray, mask: np.ndarray, hole: np.ndarray, cc: "CloseCut", thresh: int):
    """(mug mask with the handle opening cut out and the body's edge mended, body). The opening is every near-white
    piece that touches the `hole` of the automatic cut, less what lies on the body (a white print is no opening)."""
    solid = mask & ~hole
    hull = _hull(_body(solid, cc.body_open))
    if hole.any():
        lab, _ = ndi.label(((rgb.min(2) >= thresh) & mask) | hole)
        inside = np.bincount(lab[hull & (lab > 0)], minlength=lab.max() + 1)
        area = np.maximum(np.bincount(lab.ravel()), 1)
        ids = np.unique(lab[hole])
        ids = [k for k in ids if k > 0 and inside[k] < 0.5 * area[k]]
        solid = mask & ~np.isin(lab, ids)
    # white glaze that melted into a white background leaves dents in the rim and the foot. A mug body is convex: fill
    # the shallow dents, leave a deep one (the waist over a foot ring) as it is.
    body = _body(solid, cc.body_open)
    hull = _hull(body)
    rows = np.where(body.any(1))[0]
    dents = hull & ~solid
    lab, n = ndi.label(dents)
    if n:
        # how far each dent reaches in from the hull's edge
        deep = ndi.maximum(cv2.distanceTransform(np.pad(hull.astype(np.uint8), 1), cv2.DIST_L2, 5)[1:-1, 1:-1], lab, range(1, n + 1))
        ok = [k for k, v in enumerate(deep, 1) if v <= cc.dent * (rows.max() - rows.min())]
        solid = solid | np.isin(lab, ok)
    return solid, hull


def mend_mirrored(rgb: np.ndarray, solid: np.ndarray, body: np.ndarray, ring: dict, left: bool):
    """For a mug whose handle was rebuilt by `mirror_handle` (`ring`: its MEASURED numbers): the paper margin hid that the
    lower arm stops short of the body and that the ribbon bit into the body's edge. The body becomes the convex hull of
    itself and its mirror image, the lower arm runs on to it, and what is new is painted from the china next to it.
    Returns (rgb, solid, body)."""
    if left:
        out = mend_mirrored(rgb[:, ::-1], solid[:, ::-1], body[:, ::-1], ring, False)
        return tuple(np.ascontiguousarray(a[:, ::-1]) for a in out)
    h, w = solid.shape
    core = body & solid
    rows = np.where(core.any(1))[0]
    ends = np.array([(np.argmax(core[y]), w - 1 - np.argmax(core[y][::-1])) for y in rows], np.float32)
    axis = float(np.median(ends.mean(1)))
    turn = np.float32([[-1, 0, 2 * axis], [0, 1, 0]])
    body = _hull(core | (cv2.warpAffine(core.astype(np.uint8), turn, (w, h), flags=cv2.INTER_NEAREST) > 0))
    yy, xx = np.mgrid[0:h, 0:w]
    dx = np.maximum(xx - ring["xb"], 0)  # left of the ring's middle the arm runs straight on into the body
    a, b = ring["x_in"] - ring["xb"], ring["y_eq"] - ring["y_top_in"]
    dy = yy - ring["y_eq"]
    arm = (dx / (a + ring["t_side"])) ** 2 + (dy / (b + ring["t_top"])) ** 2 <= 1
    arm &= ((dx / a) ** 2 + (dy / b) ** 2 > 1) & (dy > 0.5 * b) & (xx > axis) & (xx < ring["xb"] + 0.45 * a)
    whole = solid | body | arm
    # paint: pixels that were not mug, and the mixed ones at the old edge inside the mended piece
    e = max(2, round(0.008 * h))
    sure = cv2.erode(solid.astype(np.uint8), _disk(e)) > 0
    new = whole & ~solid
    bad = whole & ~sure & (cv2.dilate(new.astype(np.uint8), _disk(2 * e)) > 0)
    if bad.any():
        idx = ndi.distance_transform_edt(~sure, return_distances=False, return_indices=True)
        fill = cv2.GaussianBlur(rgb[idx[0], idx[1]], (0, 0), e / 2)
        rgb = np.where(bad[..., None], fill, rgb)
    return rgb, whole, body


def _round(poly: list) -> np.ndarray:
    """A closed polygon with its corners cut twice (Chaikin): a hand-drawn handle without corners."""
    p = np.array(poly, np.float32)
    for _ in range(2):
        q = np.roll(p, -1, axis=0)
        p = np.stack([0.75 * p + 0.25 * q, 0.25 * p + 0.75 * q], 1).reshape(-1, 2)
    return p


def bake_close(src: Path | str, name: str, cc: CloseCut = CLOSE, thresh: int | None = None):
    """The close cut of the photo at `src`: (512*512*4 uint8 array, foot). `foot` is [left, right, row], where the
    mug touches the shelf, in px of the picture; the pack entry carries it and the app puts the shadow there."""
    st, ss = STYLE, CLOSE_SS
    side = OUT * ss
    edits = load_edits(name) or {}
    edits.pop("note", None)  # words for people, not an edit
    own = edits.pop("close", {})
    size = edits.pop("size", None) if own else None
    thresh = own.get("thresh", thresh) or st.white_thresh
    # isolation rounds the corners of the rim: only for the photos with hand edits, which have a ribbon to lose
    rgb, mask, hole = load_rgb_mask(src, st if edits else replace(st, isolate=False), thresh, edits or None)
    if _white_glaze({"close": own}):
        rgb = normalise_colour(rgb, mask & ~hole, st)
    if size and list(size) != [mask.shape[1], mask.shape[0]]:
        raise CutoutError(f"hand edits were drawn on a {size} photo, this one is {[mask.shape[1], mask.shape[0]]}")
    if "body" in own:
        body = _poly_mask(mask.shape, [own["body"]])
        solid = body | (_poly_mask(mask.shape, [_round(own["handle"])]) & ~_poly_mask(mask.shape, [_round(own["hole"])]))
    else:
        if "erase" in own:
            mask, hole = (m & ~_poly_mask(mask.shape, own["erase"]) for m in (mask, hole))
        solid, body = open_handle(rgb, mask, hole, cc, thresh)
        if edits.get("handle") == "mirror":
            rgb, solid, body = mend_mirrored(rgb, solid, body, dict(MEASURED), edits.get("side") == "left")
        if "hole" in own:
            solid = solid & ~_poly_mask(mask.shape, [_round(own["hole"])])
    ys, xs = np.where(solid)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    by = np.where((body & solid).any(1))[0]
    bh = by.max() + 1 - by.min() if len(by) else y1 - y0
    pad = 8
    cut = np.s_[max(0, y0 - pad) : y1 + pad, max(0, x0 - pad) : x1 + pad]
    x0, x1, y1, y0 = x0 - cut[1].start, x1 - cut[1].start, y1 - cut[0].start, y0 - cut[0].start
    rgb, solid = np.ascontiguousarray(rgb[cut]), solid[cut]
    scale = min(own.get("scale", 1) * cc.body_height / bh, cc.max_width / (x1 - x0), (cc.foot_y - 4) / (y1 - y0)) * ss
    # source px to working px: the piece centred across, its foot on foot_y
    m = np.float32([[scale, 0, side / 2 - (x0 + x1) / 2 * scale], [0, scale, cc.foot_y * ss - y1 * scale]])
    flags = cv2.INTER_CUBIC if scale > 1 else cv2.INTER_AREA
    cr = cv2.warpAffine(rgb, m, (side, side), flags=flags, borderValue=(255, 255, 255)).astype(np.float32)
    ca = cv2.warpAffine(solid.astype(np.float32), m, (side, side), flags=cv2.INTER_LINEAR)
    src_px = max(1.0, scale)  # one source px in working px: a small photo needs a wider clean-up
    piece = cv2.GaussianBlur(ca, (0, 0), max(cc.smooth_px * ss, 0.9 * src_px)) > 0.5
    depth = cv2.distanceTransform(piece.astype(np.uint8), cv2.DIST_L2, 5)
    inset = max(cc.inset_px * ss, 0.8 * src_px)
    alpha = np.clip(depth - inset + 0.5, 0, 1).astype(np.float32)
    piece = alpha > 0.5
    # colours near the outline (and outside it) come from further in
    deep = depth > inset + max(cc.clean_px * ss, 1.6 * src_px)
    idx = ndi.distance_transform_edt(~deep, return_distances=False, return_indices=True)
    cr = np.where(deep[..., None], cr, cv2.GaussianBlur(cr[idx[0], idx[1]], (0, 0), 1.2))
    # the graphite line, heavier where the light does not reach
    soft = cv2.GaussianBlur(piece.astype(np.float32), (0, 0), 3 * ss)
    gy, gx = np.gradient(soft)
    away = (-gx * 0.6 - gy * 0.8) / (np.hypot(gx, gy) + 1e-6)  # 1 on an edge that looks down and right
    shade = np.clip(0.5 + 0.9 * away, 0, 1)
    rng = np.random.default_rng(seed_of(name + "L"))
    press = 0.86 + 0.14 * noise_field(rng, side, 9 * ss)
    d_in = cv2.distanceTransform(piece.astype(np.uint8), cv2.DIST_L2, 5) / ss
    width = cc.line_px * (0.7 + 0.3 * shade)
    line = np.clip((width - d_in) * ss, 0, 1) * (cc.line_light + (cc.line_shade - cc.line_light) * shade) * press
    cr = cr * (1 - line[..., None]) + np.array(cc.line_colour, np.float32) * line[..., None]
    rgba = to_rgba(cr, alpha)
    ys, xs = np.where(rgba[..., 3] > 127)
    low = xs[ys >= ys.max() - cc.foot_band * cc.body_height]
    return rgba, [int(low.min()), int(low.max()) + 1, int(ys.max()) + 1]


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
def write_pack(out: Path | str, entries: list[tuple]) -> None:
    """Writes a pack file (docs/SPEC.md section 6): `MKHP`, header length, JSON header, then the entry bytes.

    `entries` is (name, bytes, cutout) or (name, bytes, cutout, foot), `foot` as `bake_close` returns it. The header entry carries `"cutout": true` only for a cut-out, so a pack
    of plain photos is byte for byte what it was before the flag existed.
    """
    header, offset = [], 0
    for name, data, cutout, *rest in entries:
        item: dict[str, object] = {"name": name, "offset": offset, "length": len(data)}
        if cutout:
            item["cutout"] = True
        if rest and rest[0]:
            item["foot"] = rest[0]
        header.append(item)
        offset += len(data)
    blob = json.dumps({"entries": header}, separators=(",", ":")).encode()
    with open(out, "wb") as f:
        f.write(b"MKHP" + struct.pack(">I", len(blob)) + blob)
        for entry in entries:
            f.write(entry[1])


SOURCE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}


def _bake_one(job: tuple[Path, Path, int | None, Path | None, str]) -> tuple[str, int | str, list[int] | None]:
    """One photo for a worker process: (file name, size in bytes or the reason it was refused, foot). With a master
    path the lossless master is written too, always in the paper look (what the recognition vectors are made of)."""
    src, out, thresh, master, look = job
    try:
        paper = bake(src, src.stem, STYLE, thresh) if look == "paper" or master is not None else None
        if master is not None:
            save_master(paper, master)
        rgba, foot = (paper, None) if look == "paper" else bake_close(src, src.stem, CLOSE, thresh)
        return src.name, save_webp(rgba, out), foot
    except Exception as e:  # any one bad photo must not lose the batch
        return src.name, f"{type(e).__name__}: {e}" if not isinstance(e, CutoutError) else str(e), None


def bake_folder(
    src_dir: Path,
    out_dir: Path,
    pack: Path | None,
    thresh: int | None,
    jobs: int = 1,
    st: StyleC = STYLE,
    master_pack: Path | None = None,
    look: str = "close",
) -> int:
    """Bakes every photo of `src_dir` to `out_dir/<stem>.webp`, `jobs` at a time. Writes `out_dir/index.json` (the
    pack entries) and, with `pack`, the pack file, whatever went wrong with single photos. A photo that cannot be
    cut out, or has the same stem as an earlier one (the pack names must be unique), is reported and left out. A file
    with an unknown suffix is named and ignored. With `master_pack` the lossless masters go to
    `out_dir/master/<stem>.webp` and into a second pack file (same names and order, for `tools/recognition`), in the
    paper look whatever `look` the pack has.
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
        work.append((f, out_dir / f"{f.stem}.webp", thresh, master, look))
    results = []
    if jobs > 1 and len(work) > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(_bake_one, w) for w in work]
            for w, fut in zip(work, futures):
                try:
                    results.append(fut.result())
                except Exception as e:  # a worker killed (memory) breaks the pool
                    results.append((w[0].name, f"worker failed: {type(e).__name__}", None))
    else:
        results = [_bake_one(w) for w in work]
    entries = []
    masters = []
    for (_, out, _, master, _), (name, outcome, foot) in zip(work, results):
        if isinstance(outcome, str):
            print(f"skip {name}: {outcome}", file=sys.stderr)
            failed += 1
            continue
        print(f"{out.name} {outcome // 1024} KiB", flush=True)
        entries.append((out.name, out.read_bytes(), True, foot))
        if master is not None:
            masters.append((out.name, master.read_bytes(), True))
    index = [{"name": n, "length": len(b), "cutout": c} | ({"foot": f} if f else {}) for n, b, c, f in entries]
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
    b.add_argument("--style", choices=("close", "paper"), default="close", help="the look of the pack (see the top)")
    o = sub.add_parser("one", help="bake one photo")
    o.add_argument("--style", choices=("close", "paper"), default="close")
    o.add_argument("src", type=Path)
    o.add_argument("out", type=Path)
    o.add_argument("--name", help="seed name (default: the file stem)")
    o.add_argument("--thresh", type=int)
    args = ap.parse_args(argv)
    if args.cmd == "bake":
        failed = bake_folder(args.src_dir, args.out_dir, args.pack, args.thresh, args.jobs, master_pack=args.master_pack,
                             look=args.style)
        return 1 if failed else 0
    try:
        name = args.name or args.src.stem
        if args.style == "paper":
            rgba = bake(args.src, name, STYLE, args.thresh)
        else:
            rgba, foot = bake_close(args.src, name, CLOSE, args.thresh)
            print(f"foot {foot}")
        save_webp(rgba, args.out)
    except Exception as e:
        print(f"{args.src}: {e}" if isinstance(e, CutoutError) else f"{args.src}: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
