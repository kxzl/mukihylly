"""Image to vector preprocessing. The Dart side (`lib/logic/mug_features.dart`) copies every step.

Input: the 512x512 RGBA style C cut-out the app makes (`tools/photos/cutout.py`, `lib/logic/cutout_bake.dart`).

1. Composite over flat white: out = (rgb * alpha + 255 * (255 - alpha) + 127) ~/ 255, whole numbers.
2. Resize 512 -> 224 by area (exact box average with fractional edges, OpenCV INTER_AREA).
3. x / 255, minus the ImageNet mean, divided by the ImageNet std, RGB, NCHW float32.
4. The embedder gives a 384-d CLS vector. L2-normalise.
5. Colour block: HSV histogram of the mug pixels (see `mug_mask`), 12x4x4 = 192 bins, sqrt, L2-normalise, times 0.3.
6. Vector = L2-normalise(concat(cls, 0.3 * hist)), 576 floats. Match = dot product.
"""
from __future__ import annotations

import io
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

SIZE = 512
NET = 224
MEAN = np.array([0.485, 0.456, 0.406], np.float32)
STD = np.array([0.229, 0.224, 0.225], np.float32)
H_BINS, S_BINS, V_BINS = 12, 4, 4
HIST_DIMS = H_BINS * S_BINS * V_BINS
CLS_DIMS = 384
DIMS = CLS_DIMS + HIST_DIMS
HIST_WEIGHT = 0.3

# The mug mask, derived from the finished cut-out (the matcher gets only that, not the segmenter's mask).
PAPER = (233, 225, 207)  # StyleC.paper
PAPER_TOL = 6  # a pixel within this of the paper colour (every channel) is paper
ALPHA_SOLID = 230  # alpha >= this counts as solid (0.9 of 255, rounded up)
ERODE = 7  # box erode of the solid area: drops the rim, the pencil line and the soft edge
MIN_MUG_PX = 50


def load_rgba(src: str | Path | bytes) -> np.ndarray:
    """Any image file or bytes -> RGBA uint8, 512x512 (resized by area if it is not)."""
    im = Image.open(io.BytesIO(src) if isinstance(src, bytes) else src).convert("RGBA")
    a = np.array(im)
    if a.shape[:2] != (SIZE, SIZE):
        a = cv2.resize(a, (SIZE, SIZE), interpolation=cv2.INTER_AREA)
    return a


def composite_white(rgba: np.ndarray) -> np.ndarray:
    a = rgba[..., 3:4].astype(np.int32)
    return ((rgba[..., :3].astype(np.int32) * a + 255 * (255 - a) + 127) // 255).astype(np.uint8)


def mug_mask(rgba: np.ndarray) -> np.ndarray:
    """Bool mask of the mug pixels of a finished cut-out: solid, not within PAPER_TOL of the paper colour, and with
    every pixel of its ERODExERODE box solid (pixels outside the picture count as not solid)."""
    solid = (rgba[..., 3] >= ALPHA_SOLID).astype(np.uint8)
    inner = cv2.erode(solid, np.ones((ERODE, ERODE), np.uint8), borderType=cv2.BORDER_CONSTANT, borderValue=0) > 0
    d = np.abs(rgba[..., :3].astype(np.int32) - np.array(PAPER, np.int32)).max(axis=2)
    mask = inner & (d > PAPER_TOL)
    if mask.sum() < MIN_MUG_PX:  # nearly paper coloured: take every solid pixel
        mask = solid > 0
    return mask


def to_tensor(rgb: np.ndarray) -> np.ndarray:
    """RGB uint8 512x512 -> float32 (1, 3, 224, 224)."""
    x = cv2.resize(rgb, (NET, NET), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
    return ((x - MEAN) / STD).transpose(2, 0, 1)[None].copy()


def hsv_hist(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """192-bin HSV histogram of the masked pixels, sqrt, L2 = 1. Float64 arithmetic, same formulas as the Dart side."""
    px = rgb[mask].astype(np.float64)
    r, g, b = px[:, 0], px[:, 1], px[:, 2]
    v = px.max(axis=1)
    d = v - px.min(axis=1)
    with np.errstate(divide="ignore", invalid="ignore"):
        h = np.where(
            d == 0, 0.0,
            np.where(v == r, 60.0 * (g - b) / d,
                     np.where(v == g, 120.0 + 60.0 * (b - r) / d, 240.0 + 60.0 * (r - g) / d)),
        )
        s = np.where(v == 0, 0.0, d / v)
    h = np.where(h < 0, h + 360.0, h)
    hb = np.floor(h / 30.0).astype(np.int64) % H_BINS
    sb = np.minimum(np.floor(s * S_BINS).astype(np.int64), S_BINS - 1)
    vb = v.astype(np.int64) // 64
    idx = (hb * S_BINS + sb) * V_BINS + vb
    hist = np.bincount(idx, minlength=HIST_DIMS).astype(np.float64)
    hist = np.sqrt(hist / max(hist.sum(), 1.0))
    return (hist / (np.linalg.norm(hist) + 1e-9)).astype(np.float32)


def l2(v: np.ndarray) -> np.ndarray:
    return (v / (np.linalg.norm(v) + 1e-12)).astype(np.float32)


def combine(cls: np.ndarray, hist: np.ndarray) -> np.ndarray:
    return l2(np.concatenate([l2(cls), HIST_WEIGHT * hist]))
