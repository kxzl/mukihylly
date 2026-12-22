#!/usr/bin/env python3
"""Render the scenes of the hand engine into the app.

    python tools/pencil/hand/build.py [--out DIR] snowy_yard [more scenes]

Needs Python 3 with Pillow, and Chrome (it bakes the SVG with its noise filter; CHROME=<path> to choose one). A scene is
a module here with ID, TITLE (for a new scene), QUALITY and draw(night) -> {layer: svg}. Layers, back to front: `sky`, then the strips in dict
order; the last one is the front strip at the page bottom. All are drawn on one stage, 411 units wide, y = 340 on the
crease. Writes sky-tall, strip-<n> and shadow-<n> (evening: `-dark`) to assets/scenes/<ID>/, the two blocks in
scenes.json and the file list in pubspec.yaml. --out writes only the pictures and entry.json to DIR/<ID>/.

The rules it keeps:
  * The scene is one rigid picture: every strip stands on the crease (`y` 0) at the scale of the page, so nothing drifts
    when a page shows less of the stage. The window: Shelf 329 units high, short pages 238 (y > 102), Settings
    192 (y > 148), the mug page 466 (y > -126).
  * The sky ends in loose strokes, so the block says `"open": true` and the app draws no frame round it.
  * Only the nearest strips (RIMMED) get a paper rim, about 1.4 dp, and
    only by day (RIM): in the dark an edge should disappear.
  * The front strip is at most 32 units high: then it never reaches the 20 % limit (`SceneDiorama.frontMaxReach`) and
    is never drawn a second time on the stage.
"""
import argparse
import importlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent)]
import engine  # noqa: E402
from popup_edges import MASKS_BUDGET, SHADOW_INK, STRIPS_BUDGET, dilate, noise_mask, smooth  # noqa: E402

ROOT = HERE.parents[2]
CHROME = os.environ.get('CHROME', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
PX, UNIT, CREASE = 720, 411, 340        # file width, stage width in units, the crease
SKY_PX = 1560                           # the sky is as tall as a page
ZOOM = 1.5                              # drawn larger, then scaled down
RIM = 2.5                               # px at 720 wide
SKY_BUDGET = 140_000


def bake(layers, tall=()):
    """{name: svg} -> {name: RGBA at 720 px wide}, all on the crease. A strip has room for 411 units, a tall one for 570
    (it shows on the mug page); empty room is cut off later."""
    k, heights = ZOOM, {n: SKY_PX if n == 'sky' else 1000 if n in tall else PX for n in layers}
    html = '<body style="margin:0"><svg width=0 height=0 style="position:absolute">' + engine.DEFS + '</svg>'
    for n, svg in layers.items():
        h = heights[n] * UNIT / PX
        html += (f'<svg viewBox="0 {CREASE - h} {UNIT} {h}" width="{PX * k:.0f}" height="{heights[n] * k:.0f}" '
                 f'style="display:block;overflow:hidden">{svg}</svg>')
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page, shot = Path(tmp) / 'p.html', Path(tmp) / 'p.png'
        page.write_text(html)
        cmd = [CHROME, '--headless=new', '--no-first-run', '--hide-scrollbars', '--force-device-scale-factor=1',
               f'--window-size={PX * k:.0f},{sum(heights.values()) * k:.0f}', '--default-background-color=00000000',
               f'--screenshot={shot}', page.as_uri()]
        # On a loaded machine Chrome writes the shot and then fails while it closes: the shot counts, not the exit code.
        for i in range(3):
            run = subprocess.run([*cmd, f'--user-data-dir={tmp}/profile{i}'], capture_output=True)
            if shot.exists() and b'IEND' in shot.read_bytes()[-12:]:
                break
        else:
            raise SystemExit(run.stderr.decode()[-2000:])
        img = Image.open(shot).convert('RGBA')
    if img.size != (PX * k, sum(heights.values()) * k):
        raise SystemExit(f'Chrome gave {img.size}')
    out, y = {}, 0
    for n, h in heights.items():
        out[n] = img.crop((0, round(y), img.width, round(y + h * k))).resize((PX, h), Image.LANCZOS)
        y += h * k
    return out


def rim(img, paper, seed):
    """A thin die-cut edge: the shape grown by RIM in paper. The foot and the page sides stay straight."""
    w, h = img.size
    pad = 8
    big = Image.new('RGBA', (w + 2 * pad, h + 2 * pad))
    big.paste(img.crop((0, 0, 1, h)).resize((pad, h)), (0, pad))
    big.paste(img.crop((w - 1, 0, w, h)).resize((pad, h)), (w + pad, pad))
    big.paste(img, (pad, pad))
    solid = big.getchannel('A').point(lambda v: 0 if v < 90 else min(255, (v - 90) * 3))
    grown = Image.composite(dilate(solid, RIM + .5), dilate(solid, RIM - .5), noise_mask(solid.size, seed))
    edge = Image.new('RGBA', big.size, engine_rgb(paper) + (0,))
    edge.putalpha(smooth(grown, .6))
    return Image.alpha_composite(edge, big).crop((pad, pad, pad + w, pad + h))


def engine_rgb(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def shadow(img, strength):
    """The flat mask the app lays behind the strip: half size, one ink, `strength` for how far the piece stands."""
    a = img.getchannel('A').point(lambda v: 0 if v < 110 else min(255, (v - 110) * 4))
    a = a.resize(((img.width + 1) // 2, (img.height + 1) // 2), Image.BOX)
    m = Image.new('RGBA', a.size, SHADOW_INK + (0,))
    # sixteen steps are enough for an edge and pack much smaller
    m.putalpha(a.point(lambda v: round(round(v / 17) * 17 * strength)))
    return m


def webp(img, quality, alpha=15):
    """the pencil tooth makes a busy alpha: a low alpha quality halves the file and does not show"""
    buf = io.BytesIO()
    img.save(buf, 'WEBP', quality=quality, method=6, alpha_quality=alpha)
    return buf.getvalue()


def alike(a, b):
    """True when one mask can serve day and evening: the same box, and hardly a pixel differs"""
    return a.size == b.size and ImageStat.Stat(ImageChops.difference(a.getchannel('A'), b.getchannel('A'))).mean[0] < 1.5


def bounds(img):
    return img.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()


def trim(img, other):
    """Cut the empty top and sides off; the strip keeps its foot on the crease. The sides also leave room for `other`,
    the same strip at the other time of day: a mode switch changes colour, not layout. Returns (picture, left)."""
    box, more = bounds(img), bounds(other)
    left = min(box[0], more[0]) // 2 * 2
    right = min(img.width, (max(box[2], more[2]) + 1) // 2 * 2)
    return img.crop((left, box[1], right, img.height)), left


def build(mod):
    """(files, {block: art}) of one scene."""
    files, blocks, masks, drawn = {}, {}, {}, {}
    for night in (False, True):
        drawn[night] = bake(mod.draw(night), getattr(mod, 'TALL', ()))
        for i, n in enumerate(mod.RIMMED if mod.RIM[night] else ()):
            drawn[night][n] = rim(drawn[night][n], mod.RIM[night], i)
    for night in (False, True):
        tail = '-dark' if night else ''
        pics = drawn[night]
        names = [n for n in pics if n != 'sky']
        q = mod.QUALITY
        sky = pics['sky'].resize((mod.SKY_WIDTH, SKY_PX * mod.SKY_WIDTH // PX), Image.LANCZOS)
        files[f'sky-tall{tail}.webp'] = webp(sky, q['sky'])
        art = {'sky': f'{mod.ID}/sky-tall{tail}.webp', 'open': True, 'strips': [], 'front': len(names) - 1}
        for i, n in enumerate(names, 1):
            img, left = trim(pics[n], drawn[not night][n])
            files[f'strip-{i}{tail}.webp'] = webp(img, q[n])
            name, mask = f'shadow-{i}.webp', shadow(img, mod.SHADOW.get(n, 1))
            if not night or not alike(masks[i], mask):
                name, masks[i] = f'shadow-{i}{tail}.webp', mask
                files[name] = webp(mask, 50)
            art['strips'].append({'file': f'{mod.ID}/strip-{i}{tail}.webp', 'shadow': f'{mod.ID}/{name}',
                                  'anchor': 'bottom', 'y': 0.0, 'x': round(left / PX, 5), 'w': round(img.width / PX, 5)})
        front = img.height * UNIT / PX
        if front > 32.5:
            raise SystemExit(f'{mod.ID}: the front strip is {front:.0f} units high, at most 32')
        blocks['diorama_dark' if night else 'diorama'] = art
        strips = sum(len(v) for k, v in files.items() if re.fullmatch(rf'strip-\d+{tail}\.webp', k))
        if strips > STRIPS_BUDGET or len(files[f'sky-tall{tail}.webp']) > SKY_BUDGET:
            raise SystemExit(f'{mod.ID}{tail}: over the size budget')
    if sum(len(v) for k, v in files.items() if k.startswith('shadow')) > MASKS_BUDGET:
        raise SystemExit(f'{mod.ID}: masks over the size budget')
    return files, blocks


def install(mod, files, blocks):
    """Put the scene in the app: pictures, scenes.json, pubspec.yaml. Other files in the folder stay."""
    home = ROOT / 'assets/scenes' / mod.ID
    pub = ROOT / 'pubspec.yaml'
    text = pub.read_text()
    old = re.findall(rf'    - assets/scenes/{mod.ID}/(.+)\n', text)
    home.mkdir(parents=True, exist_ok=True)
    before = sum((home / f).stat().st_size for f in old)
    for f in old:
        (home / f).unlink()
    for f, data in files.items():
        (home / f).write_bytes(data)
    lines = ''.join(f'    - assets/scenes/{mod.ID}/{f}\n' for f in sorted(files))
    # a new scene goes to the end of the list
    at = text.index(f'    - assets/scenes/{mod.ID}/') if old else text.rindex('    - assets/scenes/')
    at = at if old else text.index('\n', at) + 1
    text = re.sub(rf'    - assets/scenes/{mod.ID}/.+\n', '', text)
    pub.write_text(text[:at] + lines + text[at:])
    path = ROOT / 'assets/scenes/scenes.json'
    scenes = json.loads(path.read_text())
    if not any(s['id'] == mod.ID for s in scenes):
        scenes.append({'id': mod.ID, 'title': mod.TITLE, 'style': 'pencil'})
    next(s for s in scenes if s['id'] == mod.ID).update(blocks)
    path.write_text(json.dumps(scenes, indent=2, ensure_ascii=False) + '\n')
    return before


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('scenes', nargs='+')
    ap.add_argument('--out', type=Path)
    args = ap.parse_args()
    for name in args.scenes:
        mod = importlib.import_module(name)
        files, blocks = build(mod)
        if args.out:
            home = args.out / mod.ID
            home.mkdir(parents=True, exist_ok=True)
            for f, data in files.items():
                (home / f).write_bytes(data)
            (home / 'entry.json').write_text(json.dumps({'id': mod.ID, **blocks}, indent=1))
            before = 0
        else:
            before = install(mod, files, blocks)
        print(f'{mod.ID}: {before} -> {sum(map(len, files.values()))} bytes')
        for f in sorted(files):
            print(f'  {f} {len(files[f])}')


if __name__ == '__main__':
    main()
