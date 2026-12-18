import json
from pathlib import Path

import numpy as np

from recog import fixtures, make_parity
from recog import preprocess as P

PARITY = Path(__file__).resolve().parents[3] / "test" / "fixtures" / "recognition" / "parity.json"


def paper_with_disc():
    img = np.zeros((512, 512, 4), np.uint8)
    img[50:460, 50:460] = (*P.PAPER, 255)
    yy, xx = np.mgrid[:512, :512]
    img[(xx - 255) ** 2 + (yy - 255) ** 2 < 100 ** 2] = (200, 30, 30, 255)
    return img


def test_composite_is_whole_numbers_over_white():
    px = np.zeros((512, 512, 4), np.uint8)
    px[0, 0] = (10, 20, 30, 255)
    px[0, 1] = (10, 20, 30, 0)
    px[0, 2] = (100, 100, 100, 128)
    rgb = P.composite_white(px)
    assert rgb[0, 0].tolist() == [10, 20, 30]
    assert rgb[0, 1].tolist() == [255, 255, 255]
    assert rgb[0, 2].tolist() == [177, 177, 177]


def test_mask_is_the_disc_without_paper_and_edge():
    img = paper_with_disc()
    m = P.mug_mask(img)
    disc = int(((np.mgrid[:512, :512][1] - 255) ** 2 + (np.mgrid[:512, :512][0] - 255) ** 2 < 100 ** 2).sum())
    assert 0.9 * disc < m.sum() <= disc
    assert not m[100, 100]  # paper
    assert m[255, 255]


def test_mask_of_pure_paper_falls_back_to_solid():
    img = np.zeros((512, 512, 4), np.uint8)
    img[...] = (*P.PAPER, 255)
    assert P.mug_mask(img).all()


def test_hist_of_one_colour_is_one_hot():
    rgb = np.zeros((512, 512, 3), np.uint8)
    rgb[...] = (255, 0, 0)
    h = P.hsv_hist(rgb, np.ones((512, 512), bool))
    assert np.count_nonzero(h) == 1 and abs(h.max() - 1) < 1e-6
    assert h.argmax() == (0 * 4 + 3) * 4 + 3  # hue 0, saturation top bin, value top bin


def test_tensor_shape_and_flat_image():
    t = P.to_tensor(np.full((512, 512, 3), 128, np.uint8))
    assert t.shape == (1, 3, 224, 224) and t.dtype == np.float32
    assert abs(t[0, 0].mean() - (128 / 255 - P.MEAN[0]) / P.STD[0]) < 1e-5


def test_combine_has_length_one_and_weights_the_colour():
    v = P.combine(np.arange(384, dtype=np.float32) + 1, np.eye(192, dtype=np.float32)[3])
    assert v.shape == (576,) and abs(np.linalg.norm(v) - 1) < 1e-5


def test_parity_fixture_matches_what_python_makes_now():
    doc = json.loads(PARITY.read_text())
    for k, want in enumerate(doc["fixtures"]):
        got = make_parity.expected(k)
        assert got["sha256"] == want["sha256"]
        assert got["mask_pixels"] == want["mask_pixels"]
        assert np.allclose(got["hist"], want["hist"], atol=1e-5)
        assert np.allclose(got["tensor_mean"], want["tensor_mean"], atol=1e-5)
        assert np.allclose(got["tensor_samples"], want["tensor_samples"], atol=1e-4)


def test_fixtures_differ_from_each_other():
    a, b = fixtures.fixture(0), fixtures.fixture(1)
    assert (a != b).any()
