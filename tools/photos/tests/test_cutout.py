"""Style C baking on synthetic photos: white background, a red mug body with a handle ring. No real photos."""

import json
import struct
from pathlib import Path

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


def test_save_webp_without_cwebp_still_writes_the_same_settings(baked, tmp_path, monkeypatch):
    _, out = baked
    monkeypatch.setattr(cutout.shutil, "which", lambda _: None)
    f = tmp_path / "x.webp"
    size = cutout.save_webp(out, f)
    assert 0 < size < 120_000 and Image.open(f).size == (512, 512)


def test_balanced_settings_are_smaller_than_the_old_q88_alpha100(baked, tmp_path):
    _, out = baked
    f = tmp_path / "x.webp"
    new = cutout.save_webp(out, f)
    old = tmp_path / "old.webp"
    Image.fromarray(out, "RGBA").save(old, "WEBP", quality=88, alpha_quality=100, method=6)
    assert new < old.stat().st_size


def test_master_is_lossless_and_alpha_exact(baked, tmp_path):
    _, out = baked
    f = tmp_path / "m.webp"
    cutout.save_master(out, f)
    back = np.array(Image.open(f).convert("RGBA"))
    assert np.array_equal(back[..., 3], out[..., 3])
    solid = out[..., 3] > 0
    assert np.array_equal(back[solid], out[solid])


def test_bake_folder_writes_a_master_pack_with_the_same_entries(tmp_path):
    src, out = tmp_path / "src", tmp_path / "out"
    src.mkdir()
    synthetic().convert("RGB").save(src / "good-mug.jpg")
    cutout.bake_folder(src, out, tmp_path / "p.pack", None, master_pack=tmp_path / "m.pack")
    assert (out / "master" / "good-mug.webp").exists()

    def names(path):
        raw = path.read_bytes()
        n = struct.unpack(">I", raw[4:8])[0]
        return [e["name"] for e in json.loads(raw[8:8 + n])["entries"]]

    assert names(tmp_path / "m.pack") == names(tmp_path / "p.pack") == ["good-mug.webp"]
    assert (tmp_path / "m.pack").stat().st_size > (tmp_path / "p.pack").stat().st_size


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


def test_same_stem_is_refused_not_written_twice(tmp_path, capsys):
    src, out = tmp_path / "src", tmp_path / "out"
    src.mkdir()
    synthetic().save(src / "dup.png")
    synthetic().convert("RGB").save(src / "dup.jpg")
    synthetic().convert("RGB").save(src / "Other.jpg")
    synthetic().convert("RGB").save(src / "other.png")
    failed = cutout.bake_folder(src, out, tmp_path / "p.pack", None, jobs=2)
    names = [e["name"] for e in json.loads((out / "index.json").read_text())["entries"]]
    assert failed == 2
    assert len(names) == len({n.lower() for n in names}) == 2
    err = capsys.readouterr().err
    assert "same name as" in err and "must be unique" in err


def test_one_bad_photo_does_not_lose_the_batch(tmp_path, monkeypatch, capsys):
    src, out = tmp_path / "src", tmp_path / "out"
    src.mkdir()
    synthetic().convert("RGB").save(src / "a-good.jpg")
    (src / "b-garbage.jpg").write_bytes(b"not an image at all")
    synthetic().convert("RGB").save(src / "c-good.jpg")
    (src / "notes.txt").write_text("hello")
    real = cutout.bake

    def flaky(path, name, *args, **kw):
        if name == "c-good":
            raise ValueError("odd colour mode")
        return real(path, name, *args, **kw)

    monkeypatch.setattr(cutout, "bake", flaky)
    failed = cutout.bake_folder(src, out, tmp_path / "p.pack", None, jobs=1)
    index = json.loads((out / "index.json").read_text())
    assert [e["name"] for e in index["entries"]] == ["a-good.webp"]
    assert (tmp_path / "p.pack").read_bytes()[:4] == b"MKHP"
    assert failed == 2
    err = capsys.readouterr().err
    assert "b-garbage.jpg" in err and "c-good.jpg: ValueError: odd colour mode" in err
    assert "ignored notes.txt" in err


def test_one_command_prints_a_clean_error(tmp_path, capsys):
    bad = tmp_path / "bad.jpg"
    bad.write_bytes(b"nope")
    assert cutout.main(["one", str(bad), str(tmp_path / "o.webp")]) == 1
    err = capsys.readouterr().err
    assert "bad.jpg" in err and "Traceback" not in err


def test_exif_orientation_is_applied(tmp_path):
    # a wide mug stored on its side, with the tag that says "turn it clockwise"
    sideways = synthetic().convert("RGB").rotate(90, expand=True)
    exif = Image.Exif()
    exif[0x0112] = 6
    path = tmp_path / "phone.jpg"
    sideways.save(path, exif=exif)
    out = cutout.bake(path, "phone")
    ys, xs = np.where(red_pixels(out))
    assert xs.max() - xs.min() > ys.max() - ys.min()


def photo_with(draw):
    im = Image.new("RGB", (640, 640), (255, 255, 255))
    draw(ImageDraw.Draw(im))
    return im


@pytest.mark.parametrize(
    "why, draw",
    [
        ("edge", lambda d: d.rectangle([0, 200, 400, 500], fill=RED)),  # cut off by the frame
        ("floor", lambda d: (d.rectangle([0, 450, 639, 520], fill=(235, 235, 235)), d.rectangle([200, 200, 420, 450], fill=RED))),
        ("speck", lambda d: d.rectangle([300, 300, 330, 330], fill=RED)),
        ("thin", lambda d: d.rectangle([100, 300, 540, 320], fill=RED)),
        ("filled", lambda d: d.rectangle([5, 5, 634, 634], fill=RED)),
    ],
)
def test_a_cut_that_cannot_be_a_mug_is_refused(tmp_path, why, draw):
    path = tmp_path / f"{why}.png"
    photo_with(draw).save(path)
    with pytest.raises(cutout.CutoutError):
        cutout.bake(path, why)


def test_style_is_one_frozen_table():
    with pytest.raises(Exception):
        cutout.STYLE.margin_px = 1  # type: ignore[misc]


def test_dart_reference_metrics_are_current():
    """test/fixtures/cutout_ref_metrics.json is what the Dart test compares against: it must match this tool.

    Same spirit as the Dart side: the seed is exact, coverage within 0.002 and box edges within 1 px, so a numpy or
    scipy update that moves one pixel does not fail the suite."""
    import ref_metrics

    path = Path(__file__).resolve().parents[3] / "test" / "fixtures" / "cutout_ref_metrics.json"
    stored, fresh = json.loads(path.read_text()), ref_metrics.reference()
    stale = "stale: uv run python -I ref_metrics.py --write ../../test/fixtures/cutout_ref_metrics.json"
    assert stored["seed"] == fresh["seed"] and stored["seedValue"] == fresh["seedValue"], stale
    for key in ("pieceCover", "mugCover"):
        assert abs(stored[key] - fresh[key]) <= 0.002, f"{key}: {stale}"
    for key in ("pieceBox", "seenBox", "mugBox"):
        assert all(abs(a - b) <= 1 for a, b in zip(stored[key], fresh[key])), f"{key}: {stale}"


# ---------------------------------------------------------------- mug only
def _with_ribbon(path):
    """The synthetic mug with a ribbon: a thin strip through the handle opening, out to the right and down past the
    foot, and a second strip hanging off the left of the body."""
    im = synthetic()
    d = ImageDraw.Draw(im)
    d.polygon([(420, 330), (600, 560), (585, 575), (405, 345)], fill=(205, 205, 210, 255))
    d.polygon([(125, 420), (30, 600), (45, 610), (140, 430)], fill=(205, 205, 210, 255))
    im.save(path, "PNG")


def test_ribbon_is_cut_off_and_body_and_handle_stay(tmp_path):
    src = tmp_path / "ribbon.png"
    _with_ribbon(src)
    _, mask, _ = cutout.load_rgb_mask(src)
    assert not mask[560:600, 560:600].any(), "ribbon end right of the handle"
    assert not mask[560:610, 30:60].any(), "ribbon end left of the body"
    assert mask[260:300, 380:530].mean() > 0.5, "top of the handle"
    assert mask[400:440, 380:530].mean() > 0.3, "bottom of the handle"
    assert mask[220:480, 140:380].all(), "body"


def test_isolation_leaves_a_clean_mug_alone(tmp_path):
    from dataclasses import replace

    src = tmp_path / "clean.png"
    synthetic().save(src, "PNG")
    _, on, _ = cutout.load_rgb_mask(src)
    _, off, _ = cutout.load_rgb_mask(src, replace(cutout.STYLE, isolate=False))
    assert (on ^ off).mean() < 0.002


def test_hand_edits_erase_and_refuse_another_photo(tmp_path):
    src = tmp_path / "mug.png"
    synthetic().save(src, "PNG")
    edits = {"size": [640, 640], "erase": [[[120, 200], [200, 200], [200, 260], [120, 260]]]}
    _, mask, _ = cutout.load_rgb_mask(src, edits=edits)
    assert not mask[205:255, 125:195].any()
    with pytest.raises(cutout.CutoutError, match="redraw"):
        cutout.load_rgb_mask(src, edits={"size": [641, 640]})


def test_edits_are_found_by_pack_name(tmp_path):
    (tmp_path / "m-1.json").write_text(json.dumps({"erase": []}))
    assert cutout.load_edits("m-1", tmp_path) == {"erase": []}
    assert cutout.load_edits("m-2", tmp_path) is None


def test_mirror_rebuilds_a_hidden_lower_handle(tmp_path):
    im = np.array(synthetic())
    rng = np.random.default_rng(1)
    band = (slice(395, 470), slice(400, 600))  # a textured grey ribbon over the lower arm and out to the right
    im[band][..., :3] = (rng.integers(150, 230, im[band].shape[:2]))[..., None]
    im[band][..., 3] = 255
    src = tmp_path / "ribbon.png"
    Image.fromarray(im, "RGBA").save(src)
    rgb, mask, _ = cutout.load_rgb_mask(src, edits={"handle": "mirror"})
    arm = mask[410:440, 420:520]
    assert arm.mean() > 0.3, "lower arm comes back"
    red = rgb[410:440, 420:520][arm]
    assert (red[:, 0] > red[:, 2] + 80).mean() > 0.9, "in the handle's colour, not the ribbon's"
    assert not mask[440:470, 560:600].any(), "the ribbon end is gone"
