#!/usr/bin/env python3
"""Tests for popup_edges.py (no network). Needs Pillow, same venv as the script:

    /private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python -m unittest discover -s tools/pencil -p 'test_*.py'

The synthetic tests run the script on a small scene in a temp folder. The repo test checks the committed
assets/scenes against the budgets.
"""
import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "popup_edges.py"
SCENES = HERE.parents[1] / "assets" / "scenes"
BLOCKS = ("diorama", "diorama_dark")


def blob(w, h, fill=(60, 120, 60)):
    """An opaque hill that touches the bottom, with a transparent top."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((10, 10, w - 10, h * 2), fill=fill + (255,))
    return im


def make_scene(root, style):
    sid = f"{style}-test"
    d = root / sid
    d.mkdir()
    sky = Image.new("RGB", (720, 1560), (170, 200, 230))
    sky.save(d / "sky-tall.webp", quality=80)
    sky.save(d / "sky-tall-dark.webp", quality=80)
    strips = [("strip-1", 0.0, 1.0, 0.1, 720, 120), ("strip-2", 0.2, 0.5, 0.05, 360, 90)]
    blocks = {}
    for b, suffix in (("diorama", ""), ("diorama_dark", "-dark")):
        items = []
        for name, x, w, y, pw, ph in strips:
            blob(pw, ph).save(d / f"{name}{suffix}.webp", quality=80, alpha_quality=100)
            items.append({"file": f"{sid}/{name}{suffix}.webp", "anchor": "bottom", "y": y, "x": x, "w": w})
        blocks[b] = {"sky": f"{sid}/sky-tall{suffix}.webp", "strips": items, "front": 1}
    entry = {"id": sid, "title": "T", "style": style, **blocks}
    (d / "entry.json").write_text(json.dumps(entry, indent=2) + "\n")
    return d


def run(folder):
    return subprocess.run([sys.executable, str(SCRIPT), "--scene-dir", str(folder)],
                          capture_output=True, text=True, check=True).stdout


def digest(folder):
    h = hashlib.sha256()
    for p in sorted(folder.iterdir()):
        h.update(p.name.encode())
        h.update(p.read_bytes())
    return h.hexdigest()


class SyntheticScene(unittest.TestCase):
    def check_style(self, style):
        with tempfile.TemporaryDirectory() as tmp:
            folder = make_scene(Path(tmp), style)
            before = json.loads((folder / "entry.json").read_text())
            first = run(folder)
            self.assertNotIn("skipped", first)
            entry = json.loads((folder / "entry.json").read_text())
            for b in BLOCKS:
                total = 0
                for old, s in zip(before[b]["strips"], entry[b]["strips"]):
                    self.assertEqual(list(s)[:2], ["file", "shadow"])
                    n = 1 if "strip-1" in s["file"] else 2
                    self.assertEqual(s["shadow"], f"{entry['id']}/shadow-{n}.webp")
                    for k in ("anchor", "y", "file"):
                        self.assertEqual(s[k], old[k])
                    img = Image.open(Path(tmp) / s["file"])
                    mask = Image.open(Path(tmp) / s["shadow"])
                    self.assertEqual(mask.size, ((img.width + 1) // 2, (img.height + 1) // 2))
                    total += (Path(tmp) / s["file"]).stat().st_size
                    if n == 1:      # full width: sides flush, only the top grows; x and w unchanged
                        self.assertEqual((s["x"], s["w"]), (0.0, 1.0))
                        self.assertEqual(img.size, (720, 120 + 8))
                    else:           # free sides: 8 px more on each side and on top
                        self.assertEqual(img.size, (360 + 16, 90 + 8))
                        self.assertAlmostEqual(s["x"], 0.2 - 8 * 0.5 / 360, places=4)
                        self.assertAlmostEqual(s["w"], 376 * 0.5 / 360, places=4)
                    # the bottom row stays straight: opaque wherever the hill is opaque, nothing added beside it
                    self.assertEqual(img.getchannel("A").getpixel((img.width // 2, img.height - 1)), 255)
                self.assertLess(total, 200_000)
            masks = sum((folder / f"shadow-{n}.webp").stat().st_size for n in (1, 2))
            self.assertLess(masks, 40_000)
            # the ring: just outside the hill the strip is paper coloured and opaque
            img = Image.open(Path(tmp) / entry["diorama"]["strips"][0]["file"]).convert("RGBA")
            self.assertGreater(img.getchannel("A").getbbox()[3], 0)
            night = Image.open(Path(tmp) / entry["diorama_dark"]["strips"][1]["file"]).convert("RGBA")
            ring = [night.getpixel((x, 90)) for x in range(8, 18)]
            self.assertTrue(any(p[3] > 200 and abs(p[0] - 0x2E) < 40 and abs(p[2] - 0x48) < 40 for p in ring), ring)
            # idempotent: a second run reports a skip and changes no byte
            snapshot = digest(folder)
            second = run(folder)
            self.assertIn("skipped", second)
            self.assertEqual(digest(folder), snapshot)

    def test_pencil(self):
        self.check_style("pencil")

    def test_ink(self):
        self.check_style("ink")

    def test_deterministic(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            fa, fb = make_scene(Path(a), "pencil"), make_scene(Path(b), "pencil")
            run(fa)
            run(fb)
            self.assertEqual(digest(fa), digest(fb))

    def test_pencil_wobbles_ink_does_not(self):
        with tempfile.TemporaryDirectory() as tmp:
            fp, fi = make_scene(Path(tmp), "pencil"), make_scene(Path(tmp), "ink")
            run(fp)
            run(fi)
            ap = Image.open(fp / "shadow-1.webp").getchannel("A").tobytes()
            ai = Image.open(fi / "shadow-1.webp").getchannel("A").tobytes()
            self.assertNotEqual(ap, ai)


class DifferentNight(unittest.TestCase):
    def test_night_with_other_size_gets_its_own_mask(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = make_scene(Path(tmp), "ink")
            blob(360, 92).save(folder / "strip-2-dark.webp", quality=80, alpha_quality=100)
            run(folder)
            entry = json.loads((folder / "entry.json").read_text())
            self.assertEqual(entry["diorama"]["strips"][1]["shadow"], "ink-test/shadow-2.webp")
            self.assertEqual(entry["diorama_dark"]["strips"][1]["shadow"], "ink-test/shadow-2-dark.webp")
            self.assertEqual(entry["diorama"]["strips"][0]["shadow"], entry["diorama_dark"]["strips"][0]["shadow"])
            for b in BLOCKS:
                self.assertTrue((Path(tmp) / entry[b]["strips"][1]["shadow"]).is_file())


class RepoScenes(unittest.TestCase):
    def test_budgets_and_entries(self):
        scenes = json.loads((SCENES / "scenes.json").read_text())
        self.assertTrue(scenes)
        for e in scenes:
            masks = set()
            for b in BLOCKS:
                total = 0
                for s in e[b]["strips"]:
                    self.assertIn("shadow", s, f"{e['id']} {s['file']}")
                    self.assertTrue((SCENES / s["shadow"]).is_file(), s["shadow"])
                    masks.add(s["shadow"])
                    total += (SCENES / s["file"]).stat().st_size
                self.assertLess(total, 200_000, f"{e['id']} {b}")
            self.assertLess(sum((SCENES / m).stat().st_size for m in masks), 40_000, e["id"])


if __name__ == "__main__":
    unittest.main()
