"""check_contribution on synthetic photos: no real mug, no model file, no network."""

import json

import numpy as np
import pytest
from PIL import Image, ImageDraw

import check_contribution as cc
from recog.vectors import VectorFile

RED = (200, 40, 40)


def mug_photo(size=640, bg=(255, 255, 255), second=False, saucer=False, gradient=0):
    """A red mug with a handle ring on a plain background, like tests/test_cutout.py; optional extras."""
    im = Image.new("RGB", (size, size), bg)
    if gradient:  # a soft light fall-off from left to right
        ramp = np.linspace(0, gradient, size, dtype=np.float32)[None, :, None]
        im = Image.fromarray(np.clip(np.asarray(im, np.float32) - ramp, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    d.rectangle([120, 200, 400, 500], fill=RED)
    d.ellipse([340, 250, 540, 450], fill=RED)
    d.ellipse([390, 300, 490, 400], fill=bg)
    d.rectangle([380, 290, 400, 410], fill=RED)
    if second:
        d.rectangle([20, 30, 140, 150], fill=(30, 90, 200))
    if saucer:  # a wide plate the mug stands on, joined to it
        d.rectangle([40, 500, 600, 560], fill=(90, 120, 90))
    return im


def save(im, tmp_path, name="p.png"):
    p = tmp_path / name
    im.save(p)
    return p


def status(rep, name):
    return next(c for c in rep.checks if c.name == name).status


def test_resolution():
    assert cc.check_resolution((2000, 1600)).status == "pass"
    bad = cc.check_resolution((3000, 1200))
    assert bad.status == "fail" and "1200" in bad.detail and "1500" in bad.detail


def test_good_photo_passes_everything_it_can_without_a_model(tmp_path):
    rep = cc.run(save(mug_photo(), tmp_path), "m-1", None, min_side=600)
    assert [(c.name, c.status) for c in rep.checks] == [
        ("resolution", "pass"), ("background", "pass"), ("mug only", "pass"),
        ("similarity", "skip"), ("duplicate", "info"),
    ]
    assert rep.verdict == "partial"


def test_light_grey_background_with_a_gradient_passes(tmp_path):
    rep = cc.run(save(mug_photo(bg=(228, 228, 230), gradient=25), tmp_path), "m-1", None, min_side=600)
    assert status(rep, "background") == "pass" and status(rep, "mug only") == "pass"


def test_dark_background_fails_and_skips_the_rest(tmp_path):
    rep = cc.run(save(mug_photo(bg=(40, 40, 40)), tmp_path), "m-1", None, min_side=600)
    assert status(rep, "background") == "fail" and status(rep, "mug only") == "skip"
    assert "dark" in next(c for c in rep.checks if c.name == "background").detail
    assert rep.verdict == "fail"


def test_coloured_background_fails(tmp_path):
    rep = cc.run(save(mug_photo(bg=(150, 220, 160)), tmp_path), "m-1", None, min_side=600)
    assert status(rep, "background") == "fail"


def test_patterned_background_fails(tmp_path):
    im = mug_photo()
    a = np.asarray(im).copy()
    a[(np.arange(640) // 8) % 2 == 0] = (120, 120, 120)  # wide stripes, like a checked cloth
    rep = cc.run(save(Image.fromarray(a), tmp_path), "m-1", None, min_side=600)
    assert status(rep, "background") == "fail"


def test_two_objects_fail(tmp_path):
    rep = cc.run(save(mug_photo(second=True), tmp_path), "m-1", None, min_side=600)
    mug = next(c for c in rep.checks if c.name == "mug only")
    assert mug.status == "fail" and "separate objects" in mug.detail


def test_a_joined_saucer_fails(tmp_path):
    rep = cc.run(save(mug_photo(saucer=True), tmp_path), "m-1", None, min_side=600)
    mug = next(c for c in rep.checks if c.name == "mug only")
    assert mug.status == "fail", mug.detail


def test_mug_cut_off_by_the_frame_fails(tmp_path):
    im = mug_photo()
    ImageDraw.Draw(im).rectangle([200, 480, 262, 639], fill=RED)  # the foot runs out of the photo
    rep = cc.run(save(im, tmp_path), "m-1", None, min_side=600)
    mug = next(c for c in rep.checks if c.name == "mug only")
    assert mug.status == "fail" and "edge" in mug.detail


def test_transparent_png_is_a_mug_on_white(tmp_path):
    im = mug_photo().convert("RGBA")
    a = np.asarray(im).copy()
    a[(a[..., :3] == 255).all(-1), 3] = 0
    rep = cc.run(save(Image.fromarray(a), tmp_path), "m-1", None, min_side=600)
    assert status(rep, "background") == "pass" and status(rep, "mug only") == "pass"


def test_exif_rotation_is_applied(tmp_path):
    im = mug_photo(size=800).crop((0, 0, 800, 600))  # landscape pixels
    exif = Image.Exif()
    exif[0x0112] = 6  # the camera was turned: show it rotated
    p = tmp_path / "r.jpg"
    im.save(p, exif=exif)
    assert cc.load_photo(p).size == (600, 800)


# ---------------------------------------------------------------- similarity, with made-up vectors
def unit(*xs):
    v = np.array(xs, np.float32)
    return v / np.linalg.norm(v)


def vecs(twins=()):
    rows = [unit(1, 0, 0), unit(0.9, 0.1, 0), unit(0, 0, 1), unit(0.6, 0.8, 0)]
    return VectorFile("test", ["m-1", "m-2", "m-3"], np.array([0, 0, 1, 2]), np.stack(rows), 0.9, 0.02, list(twins))


def test_similarity_passes_close_vector():
    c = cc.judge_similarity(unit(0.95, 0.05, 0), vecs(), "m-1", 0.8)
    assert c.status == "pass" and c.value > 0.99


def test_similarity_fails_below_threshold():
    c = cc.judge_similarity(unit(0.5, 0.5, 0.7), vecs(), "m-1", 0.8)
    assert c.status == "fail" and "under 0.80" in c.detail


def test_similarity_fails_when_another_mug_is_nearer():
    c = cc.judge_similarity(unit(0.55, 0.85, 0), vecs(), "m-1", 0.5)
    assert c.status == "fail" and "more like m-3" in c.detail


def test_similarity_ignores_twins():
    v = unit(0.6, 0.8, 0)  # exactly the picture of m-3, which looks like m-1's twin
    assert cc.judge_similarity(v, vecs(), "m-1", 0.5).status == "fail"
    c = cc.judge_similarity(v, vecs(twins=[("m-1", "m-3")]), "m-1", 0.5)
    assert 0.5 < c.value < 0.7 and "twins of m-1 ignored: m-3" in c.detail


def test_similarity_unknown_id_fails():
    assert cc.judge_similarity(unit(1, 0, 0), vecs(), "m-99").status == "fail"


def test_missing_recognition_files_skip(tmp_path):
    c = cc.check_similarity(np.zeros((8, 8, 3), np.uint8), "m-1", tmp_path, 0.8)
    assert c.status == "skip" and "catalog.vec" in c.detail


# ---------------------------------------------------------------- duplicates
def test_duplicate_checks(tmp_path):
    p = save(mug_photo(), tmp_path)
    im = cc.load_photo(p)
    sha = cc.hashlib.sha256(p.read_bytes()).hexdigest()
    dh = cc.dhash(im)
    near = f"{int(dh, 16) ^ 0b111:016x}"  # three bits off
    far = f"{int(dh, 16) ^ ((1 << 20) - 1):016x}"  # twenty bits off
    seen = tmp_path / "seen.txt"
    seen.write_text(f"# comment\n{far} other mug\n")
    assert cc.check_duplicate(sha, dh, seen).status == "pass"
    seen.write_text(f"{sha.upper()} issue 12\n")
    assert "exact copy of issue 12" in cc.check_duplicate(sha, dh, seen).detail
    seen.write_text(f"{near} issue 7\n")
    d = cc.check_duplicate(sha, dh, seen)
    assert d.status == "fail" and "near copy of issue 7" in d.detail
    assert cc.hamming(dh, near) == 3


def test_dhash_survives_a_resize_and_not_a_different_photo(tmp_path):
    im = mug_photo()
    small = im.resize((320, 320), Image.LANCZOS)
    assert cc.hamming(cc.dhash(im), cc.dhash(small)) <= 2
    assert cc.hamming(cc.dhash(im), cc.dhash(mug_photo(second=True, saucer=True).transpose(Image.FLIP_TOP_BOTTOM))) > 6


# ---------------------------------------------------------------- command line
def test_cli_exit_codes_and_json(tmp_path, capsys):
    good = save(mug_photo(), tmp_path)
    assert cc.main([str(good), "m-1", "--min-side", "600"]) == 3  # similarity skipped
    assert "Result: PARTIAL" in capsys.readouterr().out
    assert cc.main([str(good), "m-1"]) == 1  # 640 px is under 1500
    capsys.readouterr()
    assert cc.main([str(good), "m-1", "--min-side", "600", "--json"]) == 3
    out = json.loads(capsys.readouterr().out)
    assert out["verdict"] == "partial" and out["checks"][0]["name"] == "resolution" and len(out["sha256"]) == 64
    junk = tmp_path / "junk.jpg"
    junk.write_bytes(b"not an image")
    assert cc.main([str(junk), "m-1"]) == 2
    assert cc.main([str(tmp_path / "missing.jpg"), "m-1"]) == 2


def test_cli_leaves_no_file_next_to_the_photo(tmp_path):
    p = save(mug_photo(), tmp_path)
    cc.main([str(p), "m-1", "--min-side", "600"])
    assert [f.name for f in tmp_path.iterdir()] == ["p.png"]
