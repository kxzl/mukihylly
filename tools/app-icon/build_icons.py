#!/usr/bin/env python3
"""Generator for the Mukihylly app icon (bold mug with a hand-lettered "m").

Run from anywhere: `python3 tools/app-icon/build_icons.py`. It needs macOS with Google Chrome (headless render of the
SVG, the only renderer that applies the pencil filters) and `sips` (resize). No other dependency.

Steps:
1. Writes the SVG sources to tools/app-icon/src/ (108 dp adaptive canvas; art inside the 66 dp safe circle):
   background, foreground, monochrome (flat one-colour mug with the "m" cut out), and the opaque 1024 iOS square.
2. Renders the PNGs into android/app/src/main/res/mipmap-* (adaptive layers, legacy square and round) and
   ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-1024.png (opaque, no alpha).

Original art only: a mug, paper, pencil strokes. No Moomin characters or marks. Output is deterministic.
Edit the shapes here, never the generated SVG or PNG.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "tools/app-icon/src"
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

INK = "#2E2A3A"; CARD = "#FBF8F1"; LAV = "#8C88B5"; LAMP = "#E8B04A"; COT = "#B8473A"

DEFS = '''
<filter id="pen" filterUnits="userSpaceOnUse" x="0" y="0" width="108" height="108">
  <feTurbulence type="fractalNoise" baseFrequency="0.06" numOctaves="2" seed="4" result="w"/>
  <feDisplacementMap in="SourceGraphic" in2="w" scale="1.0" xChannelSelector="R" yChannelSelector="G" result="d"/>
  <feTurbulence type="fractalNoise" baseFrequency="1.3" numOctaves="2" seed="8" result="g"/>
  <feColorMatrix in="g" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  3.2 0 0 0 -0.7" result="ga"/>
  <feComposite in="d" in2="ga" operator="in"/>
</filter>
<filter id="soft" filterUnits="userSpaceOnUse" x="0" y="0" width="108" height="108">
  <feTurbulence type="fractalNoise" baseFrequency="0.05" numOctaves="2" seed="5" result="w"/>
  <feDisplacementMap in="SourceGraphic" in2="w" scale="0.7" xChannelSelector="R" yChannelSelector="G"/>
</filter>
<filter id="paper" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="3" seed="2" result="n"/>
  <feColorMatrix in="n" type="matrix" values="0 0 0 0 0.45  0 0 0 0 0.38  0 0 0 0 0.3  0 0 0 0.10 0" result="t"/>
  <feComposite in="t" in2="SourceGraphic" operator="in"/>
</filter>
<filter id="blur" filterUnits="userSpaceOnUse" x="0" y="0" width="108" height="108"><feGaussianBlur stdDeviation="1.1"/></filter>
'''

BODY = "M31,34 H69 V62 Q69,79 53,79 H47 Q31,79 31,62 Z"
HANDLE = "M69,41 H73 Q82,41 82,50.5 Q82,60 73,60 H68"
# hand-lettered "m", drawn at the origin (about 19 x 13)
M_PATH = ("M0,13 C.5,8 -.4,4 0,0 M0,5 C1,-.5 9.5,-1.5 9.5,5.5 C9.5,8 9.5,10 9.7,13 "
          "M9.5,5.5 C10.5,-.5 19,-1.5 19,5.5 C19,8 19,10 19.3,13")
M_AT = "translate(43.3,48.5)"
# steam: two short waves, kept inside the 66 dp safe circle (radius 33 around 54,54)
STEAM = "M44,31 q-2.2,-1.8 0,-3.5 q2.2,-1.8 0,-3.5 M56,31 q-2.2,-1.8 0,-3.5 q2.2,-1.8 0,-3.5"


def hatch(x0, y0, x1, y1, step, color, w, slope, seed):
    import random
    r = random.Random(seed)
    out = []
    h = y1 - y0
    x = x0 - h * slope
    while x < x1:
        j = r.uniform(-0.4, 0.4)
        out.append(f"M{x+j:.1f},{y1:.1f} L{x+h*slope+j:.1f},{y0:.1f}")
        x += step
    return f'<path d="{" ".join(out)}" stroke="{color}" stroke-width="{w}" stroke-linecap="round" fill="none"/>'


def bg_body():
    return (f'<rect width="108" height="108" fill="{LAMP}"/>'
            '<rect width="108" height="108" fill="#000" filter="url(#paper)"/>'
            + hatch(-10, 0, 118, 108, 3.4, "#F3CB7A", 0.9, 0.8, 21)
            + hatch(-10, 0, 118, 108, 9, "#D89B35", 0.5, 0.8, 22))


def fg_body():
    return f'''
<path d="{BODY}" fill="#7B5410" opacity=".35" transform="translate(3,3.5)" filter="url(#blur)"/>
<g filter="url(#soft)">
  <path d="{HANDLE}" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>
  <path d="{HANDLE}" fill="none" stroke="{CARD}" stroke-width="3.6" stroke-linecap="round"/>
  <path d="{BODY}" fill="{CARD}" stroke="{INK}" stroke-width="3.2" stroke-linejoin="round"/>
</g>
<path d="{BODY}" fill="#000" filter="url(#paper)" opacity=".8"/>
<g filter="url(#soft)">
  <path d="M34,38 H66" stroke="#E9E2D0" stroke-width="2.4" stroke-linecap="round"/>
  <g transform="{M_AT}" fill="none" stroke="{COT}" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round"><path d="{M_PATH}"/></g>
  <path d="M41,69 Q50,72.5 63,69" fill="none" stroke="{LAV}" stroke-width="1.6" stroke-linecap="round" opacity=".8"/>
</g>
<g filter="url(#soft)" fill="none" stroke="{INK}" stroke-linecap="round"><path d="{STEAM}" stroke-width="1.8"/></g>'''


def mono_body():
    """Flat single-colour mug for Android 13 themed icons: only the alpha channel is used."""
    return f'''
<mask id="cut" maskUnits="userSpaceOnUse" x="0" y="0" width="108" height="108">
  <rect width="108" height="108" fill="#fff"/>
  <g transform="{M_AT}" fill="none" stroke="#000" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round"><path d="{M_PATH}"/></g>
  <path d="{HANDLE}" fill="none" stroke="#000" stroke-width="3.2" stroke-linecap="round"/>
</mask>
<g mask="url(#cut)" fill="#000" stroke="#000" stroke-linejoin="round" stroke-linecap="round">
  <path d="{BODY}" stroke-width="1"/>
  <path d="{HANDLE}" fill="none" stroke-width="8"/>
</g>
<path d="{STEAM}" fill="none" stroke="#000" stroke-width="2.2" stroke-linecap="round"/>'''


def svg(body, vb="0 0 108 108", size=108, defs=DEFS, extra=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="{vb}">'
            f'<defs>{defs}{extra}</defs>{body}</svg>\n')


def write_sources():
    SRC.mkdir(parents=True, exist_ok=True)
    (SRC / "background.svg").write_text(svg(bg_body()))
    (SRC / "foreground.svg").write_text(svg(fg_body()))
    (SRC / "monochrome.svg").write_text(svg(mono_body()))
    (SRC / "ios-1024.svg").write_text(svg(bg_body() + fg_body(), vb="18 18 72 72", size=1024))


def chrome_render(svg_path, out_png, px, transparent):
    """Headless Chrome screenshot of an SVG at px x px."""
    bgc = "00000000" if transparent else "ffffffff"
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    f"--default-background-color={bgc}", f"--window-size={px},{px}",
                    f"--screenshot={out_png}", f"file://{svg_path}"],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def resize(src, dst, px):
    subprocess.run(["sips", "-s", "format", "png", "-z", str(px), str(px), str(src), "--out", str(dst)],
                   check=True, stdout=subprocess.DEVNULL)


def sized(path, px):
    """Copy of an SVG whose width/height attributes are px (Chrome renders the root at that size)."""
    text = path.read_text().replace('width="108" height="108"', f'width="{px}" height="{px}"', 1)
    out = Path(tempfile.mkdtemp()) / path.name
    out.write_text(text)
    return out


def legacy_svg(shape):
    """Legacy launcher icon (API < 26): the visible 72 dp window, clipped to a rounded square or a circle."""
    clip = ('<clipPath id="lc"><rect x="18" y="18" width="72" height="72" rx="15"/></clipPath>' if shape == "square"
            else '<clipPath id="lc"><circle cx="54" cy="54" r="36"/></clipPath>')
    return svg(f'<g clip-path="url(#lc)">{bg_body()}{fg_body()}</g>', vb="18 18 72 72", size=1024, extra=clip)


ADAPTIVE = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
LEGACY = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

ADAPTIVE_XML = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
'''


def main():
    write_sources()
    tmp = Path(tempfile.mkdtemp())
    # Android adaptive layers: render at 432, downscale for the other densities.
    for name, fname, transparent in (("background", "ic_launcher_background", False),
                                     ("foreground", "ic_launcher_foreground", True),
                                     ("monochrome", "ic_launcher_monochrome", True)):
        big = tmp / f"{name}-432.png"
        chrome_render(sized(SRC / f"{name}.svg", 432), big, 432, transparent)
        for dens, px in ADAPTIVE.items():
            d = RES / f"mipmap-{dens}"
            d.mkdir(parents=True, exist_ok=True)
            if px == 432:
                shutil.copy(big, d / f"{fname}.png")
            else:
                resize(big, d / f"{fname}.png", px)
    # Legacy square and round PNGs.
    for shape, fname in (("square", "ic_launcher"), ("round", "ic_launcher_round")):
        s = tmp / f"legacy-{shape}.svg"
        s.write_text(legacy_svg(shape))
        big = tmp / f"legacy-{shape}-1024.png"
        chrome_render(s, big, 1024, True)
        for dens, px in LEGACY.items():
            resize(big, RES / f"mipmap-{dens}" / f"{fname}.png", px)
    any26 = RES / "mipmap-anydpi-v26"
    any26.mkdir(parents=True, exist_ok=True)
    (any26 / "ic_launcher.xml").write_text(ADAPTIVE_XML)
    (any26 / "ic_launcher_round.xml").write_text(ADAPTIVE_XML)
    # iOS: one opaque 1024 square (the project uses the single-size icon).
    chrome_render(SRC / "ios-1024.svg", IOS / "Icon-1024.png", 1024, False)
    print("icons written")


if __name__ == "__main__":
    main()
