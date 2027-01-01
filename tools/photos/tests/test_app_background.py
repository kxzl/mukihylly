"""The app's background check (`lib/logic/photo_checks.dart`) gives the same verdict as this tool's. Both read the
fixtures of `test/fixtures/photo_background.json`; `test/logic/photo_checks_test.dart` is the other half."""

import json
from pathlib import Path

import numpy as np
import pytest

import check_contribution as cc

DATA = json.loads((Path(__file__).resolve().parents[3] / "test" / "fixtures" / "photo_background.json").read_text())


def picture(fx):
    w, h = DATA["width"], DATA["height"]
    a = np.empty((h, w, 3), np.int16)
    a[:] = fx["background"]
    for x, y, rw, rh, *rgb in fx["rects"]:
        a[y:y + rh, x:x + rw] = rgb
    a -= (fx["ramp"] * np.arange(w) // (w - 1)).astype(np.int16)[None, :, None]
    return np.clip(a, 0, 255).astype(np.uint8)


@pytest.mark.parametrize("fx", DATA["fixtures"], ids=lambda f: f["name"])
def test_same_verdict_as_the_app(fx):
    rgb = picture(fx)
    _, score, mean = cc.fit_background(rgb)
    want = fx["expect"]
    assert score == pytest.approx(want["share"], abs=0.005)
    assert (score < cc.BG_MIN_SCORE) == want["busy"]
    assert (mean.min() < cc.BG_MIN_LIGHT - 1e-6) == want["dark"]
    assert (mean.max() - mean.min() > cc.BG_MAX_CHROMA + 1e-6) == want["coloured"]
    assert (cc.check_background(rgb)[0].status == "pass") == (not (want["busy"] or want["dark"] or want["coloured"]))
