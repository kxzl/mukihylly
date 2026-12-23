#!/usr/bin/env python3
"""The Google Play store graphics: docs/play/graphics/icon-512.png and feature-1024x500.png.

Run from anywhere: `python3 tools/store-art/build.py`. It needs macOS with Google Chrome, like the app icon
generator it borrows from. Only our own art goes in: the icon mug (tools/app-icon), the pencil harbour scene
(assets/scenes, made by tools/pencil) and the bundled font. No mug photos and no Moomin art.
"""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/play/graphics"
sys.path.insert(0, str(ROOT / "tools/app-icon"))
sys.dont_write_bytecode = True
import build_icons as icons  # noqa: E402

SCENE = ROOT / "assets/scenes/pencil-harbour-morning"
FONT = ROOT / "assets/fonts/PatrickHand-Regular.ttf"


def shot(body: str, out: Path, width: int, height: int, tmp: Path, alpha: bool = False):
    """Headless Chrome screenshot of the HTML body at exactly width x height. Chrome's viewport is smaller than
    its window, so the window is taller, the picture sits in its middle and `sips` cuts the middle out."""
    pad = 200
    page = tmp / (out.stem + ".html")
    page.write_text(f'<!doctype html><meta charset="utf-8"><body style="margin:0;overflow:hidden">'
                    f'<div style="position:absolute;left:0;top:{pad}px;width:{width}px;height:{height}px;'
                    f'overflow:hidden">{body}</div>')
    subprocess.run([icons.CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    "--force-device-scale-factor=1", "--allow-file-access-from-files",
                    f"--default-background-color={'00000000' if alpha else 'ffffffff'}",
                    f"--window-size={width},{height + 2 * pad}", f"--screenshot={out}", page.as_uri()],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run(["sips", "-c", str(height), str(width), str(out)], check=True, stdout=subprocess.DEVNULL)


def strip(name, x, w):
    """One layer of the scene, anchored at the bottom, x and w as parts of the width (scenes.json)."""
    return (f'<img src="{(SCENE / name).as_uri()}" style="position:absolute;bottom:0;'
            f'left:{x * 100}%;width:{w * 100}%">')


def feature_html():
    # The icon's own mug, without its square of paper.
    mug = icons.svg(icons.fg_body(), vb="22 20 68 68", size=330)
    layers = "".join([
        strip("strip-1.webp", 0.0, 1.0),
        strip("strip-2.webp", 0.13611, 0.86389),
        strip("strip-3.webp", 0.0, 0.18056),
        strip("strip-4.webp", 0.0, 1.0),
    ])
    return f'''<style>
@font-face {{ font-family: hand; src: url("{FONT.as_uri()}"); }}
.sky {{ position: absolute; left: 0; top: 0; width: 1024px; height: 500px; object-fit: cover; }}
.mug {{ position: absolute; left: 96px; top: 70px; }}
.name {{ position: absolute; left: 448px; top: 92px; font: 128px/1 hand; color: {icons.INK};
  background: {icons.CARD}; border: 5px solid {icons.INK}; border-radius: 26px 22px 28px 20px;
  padding: 14px 38px 26px; box-shadow: 10px 11px 0 rgba(46,42,58,.22); transform: rotate(-1.5deg); }}
</style><img class="sky" src="{(SCENE / "sky-tall.webp").as_uri()}">{layers}
<div class="mug">{mug}</div><div class="name">Mukihylly</div>'''


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        # The icon: the square of the iOS source at 512 px (Play rounds the corners itself). Play asks for a
        # 32-bit PNG; Chrome writes the alpha channel only when a pixel is not quite opaque, hence .998.
        svg = (icons.SRC / "ios-1024.svg").read_text().replace('width="1024" height="1024"',
                                                               'width="512" height="512" style="display:block;opacity:.998"', 1)
        shot(svg, OUT / "icon-512.png", 512, 512, tmp, alpha=True)
        shot(feature_html(), OUT / "feature-1024x500.png", 1024, 500, tmp)
    for f in sorted(OUT.glob("*.png")):
        print(f, f.stat().st_size)


if __name__ == "__main__":
    main()
