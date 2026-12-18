"""Three extra reference copies per mug, so a warm lamp, a cool window or a shaky hand still lands near the reference."""
from __future__ import annotations

import hashlib

import cv2
import numpy as np


def _rng(key: str) -> np.random.Generator:
    return np.random.default_rng(int(hashlib.sha1(key.encode()).hexdigest()[:8], 16))


def _rotate(rgb: np.ndarray, deg: float) -> np.ndarray:
    h, w = rgb.shape[:2]
    m = cv2.getRotationMatrix2D((w / 2, h / 2), deg, 1.0)
    return cv2.warpAffine(rgb, m, (w, h), flags=cv2.INTER_LINEAR, borderValue=(255, 255, 255))


def _blur_noise(rgb: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    out = cv2.GaussianBlur(rgb, (0, 0), rng.uniform(1.2, 2.5)).astype(np.float32)
    out += rng.normal(0, rng.uniform(4, 9), out.shape)
    out = np.clip(out, 0, 255).astype(np.uint8)
    _, buf = cv2.imencode(".jpg", out[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, int(rng.integers(50, 75))])
    return cv2.imdecode(buf, cv2.IMREAD_COLOR)[..., ::-1].copy()


def augment(rgb: np.ndarray, key: str) -> list[np.ndarray]:
    """Warm, cool, and rotate (+-5 deg) + blur + noise + JPEG. Deterministic for one key (the mug id)."""
    rng = _rng(key + "|refaug")
    f = rgb.astype(np.float32)
    warm = np.clip(f * np.array([1.1, 1.0, 0.88]), 0, 255).astype(np.uint8)
    cool = np.clip(f * np.array([0.9, 1.0, 1.1]), 0, 255).astype(np.uint8)
    shaky = _blur_noise(_rotate(rgb, rng.uniform(-5, 5)), rng)
    return [warm, cool, shaky]
