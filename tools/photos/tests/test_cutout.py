"""Style C baking on synthetic photos: white background, a red mug body with a handle ring. No real photos."""

import json
import struct

import numpy as np
from scipy import ndimage as ndi
import pytest
from PIL import Image, ImageDraw

import cutout

RED = (200, 40, 40)


def synthetic(size=640, alpha=False):
    """A mug on white (or on transparent): body, and a handle ring whose opening is the background."""
    bg = (255, 255, 255, 0) if alpha else (255, 255, 255, 255)
    im = Image.new("RGBA", (size, size), bg)
    d = ImageDraw.Draw(im)
    d.rectangle([120, 200, 400, 500], fill=RED + (255,))
    d.ellipse([340, 250, 540, 450], fill=RED + (255,))  # handle, outer
    d.ellipse([390, 300, 490, 400], fill=bg)  # handle opening, joined to nothing but the mug
    d.rectangle([380, 290, 400, 410], fill=RED + (255,))  # close the ring against the body
    return im


@pytest.fixture(scope="module")
def baked(tmp_path_factory):
    path = tmp_path_factory.mktemp("src") / "mug.jpg"  # a PNG named .jpg, as some real inputs are
    synthetic().save(path, "PNG")
    return path, cutout.bake(path, "test-mug")


def test_shape_and_corners_are_transparent(baked):
    _, out = baked
    assert out.shape == (512, 512, 4) and out.dtype == np.uint8
    assert out[:6, :6, 3].max() == 0 and out[-6:, -6:, 3].max() == 0


def red_pixels(out):
    r, g, b, a = (out[..., i].astype(int) for i in range(4))
    return (a == 255) & (r > 150) & (g < 90) & (b < 90)


def test_mug_is_centred_across_and_stands_on_its_foot(baked):
    _, out = baked
    ys, xs = np.where(red_pixels(out))
    assert len(xs) > 20_000
    assert abs((xs.min() + xs.max()) / 2 - 256) < 10
    # the mug is wider than tall: it sits low, its foot `foot_gap_px` above the bottom edge
    assert abs((512 - cutout.STYLE.foot_gap_px) - ys.max()) < 8
    assert ys.min() > 100


def test_handle_opening_shows_paper_not_white(baked):
    _, out = baked
    paper = np.array(cutout.STYLE.paper)
    near = (np.abs(out[..., :3].astype(int) - paper).max(axis=2) < 25) & (out[..., 3] == 255)
    lab, n = ndi.label(near)
    sizes = sorted(ndi.sum(near, lab, range(1, n + 1)), reverse=True)
    # the margin ring round the mug, and the opening of the handle as a piece of its own
    assert len(sizes) >= 2 and sizes[1] > 1500
    white = (out[..., :3].min(axis=2) > 250) & (out[..., 3] == 255)
    assert white.sum() < 200


def test_piece_is_cut_with_a_margin(baked):
    _, out = baked
    alpha = out[..., 3] > 128
    ys, xs = np.where(alpha)
    # the mug is 444 px on its longest side; margin both sides and the shadow add to that, but stay inside 512
    assert xs.max() - xs.min() > 444 and ys.max() - ys.min() > 300
    assert xs.min() >= 0 and xs.max() <= 511


def test_flat_shadow_is_hard_and_lower_right(baked):
    _, out = baked
    alpha = out[..., 3]
    # partly transparent shadow pixels (alpha near 0.38 * 255) exist and are dark; there are more of them below/right
    shadow = (alpha > 80) & (alpha < 115)
    assert shadow.sum() > 500
    assert out[shadow][:, :3].mean() < 90
    ys, xs = np.where(shadow)
    assert (ys > 256).sum() > (ys < 256).sum() and (xs > 256).sum() > (xs < 256).sum()


def test_same_name_same_pixels_other_name_other_cut(baked):
    path, out = baked
    again = cutout.bake(path, "test-mug")
    assert np.array_equal(out, again)
    other = cutout.bake(path, "another-mug")
    assert (other != out).any()


def test_existing_alpha_is_used(tmp_path):
    path = tmp_path / "cut.webp"
    synthetic(alpha=True).save(path, "WEBP", lossless=True)
    out = cutout.bake(path, "alpha-mug")
    assert out.shape == (512, 512, 4)
    assert red_pixels(out).sum() > 20_000


def test_photo_without_background_is_refused(tmp_path):
    path = tmp_path / "full.png"
    Image.new("RGB", (200, 200), (30, 80, 40)).save(path)
    with pytest.raises(cutout.CutoutError):
        cutout.bake(path, "full")


def test_save_webp_keeps_alpha(baked, tmp_path):
    _, out = baked
    f = tmp_path / "x.webp"
    size = cutout.save_webp(out, f)
    assert 0 < size < 120_000
    back = Image.open(f)
    assert back.size == (512, 512) and back.mode == "RGBA"
    assert np.array(back)[0, 0, 3] == 0


def test_pack_header_marks_cutouts(tmp_path):
    f = tmp_path / "t.pack"
    cutout.write_pack(f, [("a.webp", b"AAAA", True), ("b.webp", b"BB", False)])
    raw = f.read_bytes()
    assert raw[:4] == b"MKHP"
    (n,) = struct.unpack(">I", raw[4:8])
    header = json.loads(raw[8 : 8 + n])
    assert header == {
        "entries": [
            {"name": "a.webp", "offset": 0, "length": 4, "cutout": True},
            {"name": "b.webp", "offset": 4, "length": 2},
        ]
    }
    assert raw[8 + n :] == b"AAAABB"


def test_bake_folder_writes_webp_index_and_pack(tmp_path):
    src, out = tmp_path / "src", tmp_path / "out"
    src.mkdir()
    synthetic().convert("RGB").save(src / "good-mug.jpg")
    Image.new("RGB", (100, 100), (10, 10, 10)).save(src / "bad-mug.png")
    failed = cutout.bake_folder(src, out, tmp_path / "p.pack", None)
    assert failed == 1
    assert (out / "good-mug.webp").exists() and not (out / "bad-mug.webp").exists()
    index = json.loads((out / "index.json").read_text())
    assert [e["name"] for e in index["entries"]] == ["good-mug.webp"]
    assert index["entries"][0]["cutout"] is True
    assert (tmp_path / "p.pack").read_bytes()[:4] == b"MKHP"


def test_bake_folder_with_jobs_gives_the_same_files(tmp_path):
    src = tmp_path / "src"
    src.mkdir()
    for name in ("a-mug", "b-mug"):
        synthetic().convert("RGB").save(src / f"{name}.jpg")
    cutout.bake_folder(src, tmp_path / "one", None, None, jobs=1)
    cutout.bake_folder(src, tmp_path / "two", None, None, jobs=2)
    for name in ("a-mug.webp", "b-mug.webp", "index.json"):
        assert (tmp_path / "one" / name).read_bytes() == (tmp_path / "two" / name).read_bytes()


def test_style_is_one_frozen_table():
    with pytest.raises(Exception):
        cutout.STYLE.margin_px = 1  # type: ignore[misc]
