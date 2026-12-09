#!/usr/bin/env python3
"""Compose phone-tall diorama assets from the header-sized scene layers.

Needs Python 3 and Pillow (no numpy). uv is not installed on the dev Mac, so use a venv:

    python3 -m venv /private/tmp/claude-501/s/541945733703/scratchpad/venv
    /private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/pip install pillow
    /private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/compose_scenes.py

(any venv path works; the one above is the one used so far.)

For every scene in assets/scenes/scenes.json it writes into assets/scenes/<id>/:
  sky-tall.webp   720x1560 opaque. Layer 0 sits at the bottom (ground included); the sky is continued
                  upward. Pencil scenes: hatching is resynthesised from clean sky rows (random row
                  chunks, random horizontal roll, 180 degree turn) on top of the continued top colour,
                  fading to lighter, calmer, more bare paper toward the page top (AIRY_* constants).
                  Scenes with "calm" in CFG (Meadow Day) use calm_extension instead: the stroke layer thins out into
                  scattered streaks and the colour lightens to a pale sky (CALM_* constants), the paper grain stays. The sky
                  rows of layer 0 itself are calmed the same way (calm_layer0, CALM_T0 at the ground line; clouds and
                  the last rows above the ground as drawn) in the output only: layer-0.webp is never changed.
                  Flat (ink) scenes: flat colour. Clouds and stars of layer 0 are cut out and scattered
                  over the new area, so the tall sky is not empty.
  strip-<n>.webp  layer n (1..) cropped to its non-transparent box, alpha kept.
and a "diorama" block in scenes.json. Previews go to --preview-dir as <id>.png and <id>-ui.png (390x844).

Budgets: sky under 140 KB (quality is lowered until it fits), strips of one scene under 200 KB in total.
Re-running is safe: files are overwritten and the diorama block is replaced. Existing fields stay as they are.
"""
import argparse
import json
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

PAGE_W, PAGE_H = 720, 1560
LAYER_H = 440
EXT = PAGE_H - LAYER_H          # rows of new sky above layer 0
FRONT_MAX = 0.14                # front layer may cover at most this fraction of the page height
SKY_BUDGET = 140_000
STRIPS_BUDGET = 200_000
WEBP = dict(quality=80, method=6)
PAPER = (246, 241, 231)         # style guide paper colour
AIRY_STROKES = 0.72             # share of hatching contrast removed at the page top
AIRY_PAPER = 0.38               # share of bare paper mixed into the sky colour at the page top
# Calm recipe (CFG "calm"): strokes thin out into scattered streaks, the colour lightens, the paper grain stays.
CALM_WASH = 0.58                # share of CALM_PALE in the sky colour at the page top
CALM_PALE = (232, 239, 241)     # pale sky: lighter than the sky, still bluer than paper, so white clouds stay visible
CALM_RISE = 650                 # rows above the join over which the sky lightens and calms
CALM_GRAIN = 0.85               # share of the fine paper grain kept at the page top
CALM_STROKE_AMP = 0.50          # stroke contrast left in a surviving streak at the page top
CALM_T0 = 0.35                  # calm level at the horizon (0 = layer 0 as drawn, 1 = page top): the drawn band calms too

REPO = Path(__file__).resolve().parents[2]
SCENES = REPO / "assets" / "scenes"

# Per-scene overrides. "sprite_rows": rows of layer 0 searched for clouds/stars.
CFG = {
    # Meadow Day read as open sea (art pass 3, finding 4): its tall sky gets the calm recipe (see calm_extension).
    "pencil-meadow-day": {"calm": True},
    "ink-starry-verandah": {"sprite_rows": 185},   # below that there is a dither band, not stars
}


# ---------- small helpers ----------

def row_means(img):
    return img.resize((1, img.height), Image.BOX)


def mean_colour(img):
    return img.resize((1, 1), Image.BOX).getpixel((0, 0))


def ground_start(layer0):
    """First ground row: the biggest jump of the row mean, or None when the layer is all sky."""
    p = row_means(layer0)
    best, row = 0, None
    for y in range(layer0.height - 1):
        d = sum(abs(a - b) for a, b in zip(p.getpixel((0, y)), p.getpixel((0, y + 1))))
        if d > best:
            best, row = d, y + 1
    return row if best >= 20 else None


def components(mask, min_px=3):
    """8-connected blobs of a mode-L mask (255 = set). Returns bboxes (l, t, r, b)."""
    w, h = mask.size
    data = mask.tobytes()
    seen = bytearray(w * h)
    boxes = []
    for start in range(w * h):
        if not data[start] or seen[start]:
            continue
        stack = [start]
        seen[start] = 1
        l = r = start % w
        t = b = start // w
        n = 0
        while stack:
            i = stack.pop()
            n += 1
            x, y = i % w, i // w
            l, r, t, b = min(l, x), max(r, x), min(t, y), max(b, y)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < w and 0 <= yy < h:
                        j = yy * w + xx
                        if data[j] and not seen[j]:
                            seen[j] = 1
                            stack.append(j)
        if n >= min_px:
            boxes.append((l, t, r + 1, b + 1))
    return boxes


def sprite_mask(sky, flat):
    """Soft mask of things that are not plain sky (clouds, stars)."""
    if flat:
        base = mean_colour(sky.crop((0, 0, sky.width, 4)))
        diff = ImageChops.difference(sky, Image.new("RGB", sky.size, base))
        r, g, b = diff.split()
        diff = ImageChops.lighter(ImageChops.lighter(r, g), b)
        return diff.point(lambda v: 255 if v > 7 else 0)
    lum = sky.convert("L").filter(ImageFilter.GaussianBlur(4))
    hist = lum.histogram()
    total, acc, med = sum(hist), 0, 0
    for i, c in enumerate(hist):
        acc += c
        if acc >= total / 2:
            med = i
            break
    return lum.point(lambda v: 255 if v > med + 28 else 0)


def find_sprites(layer0, rows, flat):
    sky = layer0.crop((0, 0, PAGE_W, rows))
    mask = sprite_mask(sky, flat)
    # merge a cloud and its shadow / a star and its glint
    grown = mask.filter(ImageFilter.MaxFilter(5 if flat else 9))
    out = []
    for l, t, r, b in components(grown, 6):
        if l <= 0 or r >= PAGE_W:
            continue        # cut off by the layer edge: would look chopped when moved
        pad = 6
        box = (max(0, l - pad), max(0, t - pad), min(PAGE_W, r + pad), min(rows, b + pad))
        soft = grown.crop(box).filter(ImageFilter.GaussianBlur(3 if not flat else 0.6))
        if not flat:
            # keep the paper hatching out of the cut-out: use the real mask, softened
            soft = mask.crop(box).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(3))
        out.append((sky.crop(box), soft))
    return out


# ---------- sky ----------

def clean_band(layer0, rows, sprites_mask_grown):
    """Longest run of full-width rows that hold no cloud, as (top, bottom)."""
    m = sprites_mask_grown.resize((1, rows), Image.BOX)
    clean = [m.getpixel((0, y)) == 0 for y in range(rows)]
    best, cur_start, run = (0, 0), None, None
    for y in range(rows + 1):
        ok = y < rows and clean[y]
        if ok and cur_start is None:
            cur_start = y
        if not ok and cur_start is not None:
            if y - cur_start > best[1] - best[0]:
                best = (cur_start, y)
            cur_start = None
    return best


def sub128(a, b):
    return ImageChops.subtract(a, b, 1.0, 128)


def add128(a, b):
    return ImageChops.add(a, b, 1.0, -128)


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def streak_field(seed, rows):
    """rows by PAGE_W of 0..255: wide, low streaks (long in x, short in y), values spread over the whole range."""
    r = random.Random(f"streaks-{seed}")
    small = Image.new("L", (6, 60))
    small.putdata([r.randint(0, 255) for _ in range(6 * 60)])
    f = small.resize((PAGE_W, rows), Image.BICUBIC)
    lo, hi = f.getextrema()
    return f.point(lambda v: round(255 * (v - lo) / max(1, hi - lo)))


def stroke_amp(field, y0, horizon):
    """L image of the share of the strokes that survive, for the field rows y0.. (page rows), see calm_extension.
    horizon: page row of the ground line. Calm is CALM_T0 there and 1 at CALM_RISE rows above the layer 0 top."""
    rows = field.height - y0
    fdata = field.tobytes()
    adata = bytearray(PAGE_W * rows)
    reach = CALM_RISE + (horizon - EXT)
    for row in range(rows):
        t = CALM_T0 + (1 - CALM_T0) * smoothstep((horizon - (y0 + row)) / reach)
        thr = -0.15 + 1.15 * t ** 0.45        # share of the field that is bare paper
        top = 1.0 - (1.0 - CALM_STROKE_AMP) * t
        base = (y0 + row) * PAGE_W
        for x in range(PAGE_W):
            v = fdata[base + x] / 255
            adata[row * PAGE_W + x] = round(255 * top * smoothstep((v - thr) / 0.25))
    amp = Image.new("L", (PAGE_W, rows))
    amp.frombytes(bytes(adata))
    return amp.filter(ImageFilter.GaussianBlur(3))


def calm_layer0(layer0, g, scene_id):
    """Layer 0 with calmer sky strokes above the ground line g (the drawn band between the clouds and the trees
    read as a lake): same stroke/grain split and same amplitude function as the extension, so the two match at the
    join. The clouds and the last rows above the ground are kept as drawn."""
    sky = layer0.crop((0, 0, PAGE_W, g))
    grown = sprite_mask(sky, False).filter(ImageFilter.MaxFilter(21))
    md = grown.tobytes()
    chans = [c.tobytes() for c in sky.split()]
    means = [Image.new("L", (PAGE_W, g)) for _ in chans]
    for ci, data in enumerate(chans):
        rowsb = bytearray(PAGE_W * g)
        for row in range(g):
            xs = [x for x in range(PAGE_W) if not md[row * PAGE_W + x]]
            m = sum(data[row * PAGE_W + x] for x in xs) / len(xs) if xs else None
            for x in range(PAGE_W):
                rowsb[row * PAGE_W + x] = round(m) if m is not None else data[row * PAGE_W + x]
        means[ci].frombytes(bytes(rowsb))
    base = Image.merge("RGB", means)
    detail = sub128(sky, base)
    strokes = detail.resize((PAGE_W // 8, g), Image.BOX).resize((PAGE_W, g), Image.BILINEAR)
    grain = sub128(detail, strokes)
    field = streak_field(scene_id, EXT + g)
    amp = stroke_amp(field, EXT, EXT + g)
    gray = Image.new("RGB", (PAGE_W, g), (128, 128, 128))
    calmed = add128(base, add128(Image.composite(strokes, gray, amp), grain))
    keep = grown.filter(ImageFilter.GaussianBlur(5))
    feather = Image.new("L", (PAGE_W, g), 0)
    ramp = Image.linear_gradient("L").resize((PAGE_W, 14))
    feather.paste(ramp, (0, g - 14))
    keep = ImageChops.lighter(keep, feather)
    out = layer0.copy()
    out.paste(Image.composite(sky, calmed, keep), (0, 0))
    return out


def calm_extension(base, detail_tall, scene_id, horizon):
    """Calm recipe: the stroke layer (long horizontal marks) thins out into a few scattered streaks and loses
    contrast toward the page top; the fine paper grain stays, so it is still pencil on paper; the colour lightens."""
    gray = Image.new("RGB", (PAGE_W, EXT), (128, 128, 128))
    # strokes = detail averaged along x (long horizontal marks survive, speckle does not); grain = the rest
    strokes = detail_tall.resize((PAGE_W // 8, EXT), Image.BOX).resize((PAGE_W, EXT), Image.BILINEAR)
    grain = sub128(detail_tall, strokes)
    amp = stroke_amp(streak_field(scene_id, horizon), 0, horizon).crop((0, 0, PAGE_W, EXT))
    strokes = Image.composite(strokes, gray, amp)
    ramp = Image.new("L", (1, EXT))
    for row in range(EXT):
        t = smoothstep((EXT - 1 - row) / CALM_RISE)
        ramp.putpixel((0, row), round(255 * t))
    ramp = ramp.resize((PAGE_W, EXT))
    grain = Image.composite(gray, grain, ramp.point(lambda v: round(v * (1 - CALM_GRAIN))))
    base = Image.composite(Image.new("RGB", (PAGE_W, EXT), CALM_PALE), base, ramp.point(lambda v: round(v * CALM_WASH)))
    return add128(base, add128(strokes, grain))


def hatch_extension(layer0, rows, rng, calm=None):
    """EXT rows of pencil sky continuing the top of layer 0. calm: scene id for the calm recipe, else None."""
    sky = layer0.crop((0, 0, PAGE_W, rows))
    mask = sprite_mask(sky, False).filter(ImageFilter.MaxFilter(21))
    t0, t1 = clean_band(layer0, rows, mask)
    if t1 - t0 < 80:
        raise SystemExit("no clean sky band of 80 rows to take hatching from")
    band = sky.crop((0, t0, PAGE_W, t1))
    # detail = band minus its own row means (so no vertical colour drift is copied)
    rm = row_means(band).resize(band.size, Image.NEAREST)
    detail = sub128(band, rm)
    # continued base colour: top colour of layer 0, held constant upward
    top = mean_colour(layer0.crop((0, 0, PAGE_W, 10)))
    base = Image.new("RGB", (PAGE_W, EXT), top)
    detail_tall = Image.new("RGB", (PAGE_W, EXT), (128, 128, 128))
    y = EXT
    while y > 0:
        h = rng.randint(44, 80)
        h = min(h, y)
        sy = rng.randint(0, detail.height - h)
        chunk = detail.crop((0, sy, PAGE_W, sy + h))
        shift = rng.randint(0, PAGE_W - 1)
        chunk = ImageChops.offset(chunk, shift, 0)
        if rng.random() < 0.5:
            chunk = chunk.transpose(Image.ROTATE_180)
        y -= h
        detail_tall.paste(chunk, (0, y))
    if calm:
        return calm_extension(base, detail_tall, calm, EXT + rows + 8)
    # Storybook feel: calmer and lighter toward the top of the page, more bare paper, fewer strokes.
    # t = 0 at the join with layer 0, 1 at the page top (smoothstep over the first 650 rows).
    ramp = Image.new("L", (1, EXT))
    for row in range(EXT):
        t = min(1.0, (EXT - 1 - row) / 650)
        t = t * t * (3 - 2 * t)
        ramp.putpixel((0, row), round(255 * t))
    ramp = ramp.resize((PAGE_W, EXT))
    fade = ramp.point(lambda v: round(v * AIRY_STROKES))
    wash = ramp.point(lambda v: round(v * AIRY_PAPER))
    detail_tall = Image.composite(Image.new("RGB", (PAGE_W, EXT), (128, 128, 128)), detail_tall, fade)
    base = Image.composite(Image.new("RGB", (PAGE_W, EXT), PAPER), base, wash)
    return add128(base, detail_tall)


def flat_extension(layer0):
    return Image.new("RGB", (PAGE_W, EXT), mean_colour(layer0.crop((0, 0, PAGE_W, 4))))


def scatter(ext, sprites, rng, flat):
    """Paste cloud and star sprites over the new sky."""
    clouds = [s for s in sprites if s[0].width >= 40]
    stars = [s for s in sprites if s[0].width < 40]
    if clouds:
        n = 4
        seg = (EXT - 260) / n
        for k in range(n):
            im, m = rng.choice(clouds)
            sc = rng.uniform(0.8, 1.2)
            size = (max(1, int(im.width * sc)), max(1, int(im.height * sc)))
            im2 = im.resize(size, Image.LANCZOS)
            m2 = m.resize(size, Image.LANCZOS)
            if rng.random() < 0.5:
                im2 = im2.transpose(Image.FLIP_LEFT_RIGHT)
                m2 = m2.transpose(Image.FLIP_LEFT_RIGHT)
            cy = int(150 + seg * k + rng.uniform(0.1, 0.9) * seg)
            cx = rng.randint(0, PAGE_W - size[0])
            ext.paste(im2, (cx, min(max(0, cy), EXT - size[1])), m2)
    if stars:
        # same star density as layer 0
        n = int(len(stars) * EXT / 185 * 0.85)
        for _ in range(n):
            im, m = rng.choice(stars)
            x = rng.randint(0, PAGE_W - im.width)
            y = rng.randint(0, EXT - im.height)
            ext.paste(im, (x, y), m)


def save_webp_fit(img, path, budget, **kw):
    q = kw.pop("quality", 80)
    while True:
        img.save(path, "WEBP", quality=q, **kw)
        if path.stat().st_size <= budget or q <= 30:
            return q
        q -= 5


def build_sky(scene, layer0, rng):
    cfg = CFG.get(scene["id"], {})
    g = ground_start(layer0)
    flat = scene["style"] == "ink"
    sky_rows = g if g else LAYER_H
    if flat:
        ext = flat_extension(layer0)
    else:
        ext = hatch_extension(layer0, sky_rows - 8, rng, scene["id"] if cfg.get("calm") else None)
    sprites = find_sprites(layer0, cfg.get("sprite_rows", sky_rows), flat)
    scatter(ext, sprites, rng, flat)
    tall = Image.new("RGB", (PAGE_W, PAGE_H))
    tall.paste(ext, (0, 0))
    tall.paste(calm_layer0(layer0, g, scene["id"]) if cfg.get("calm") and g else layer0, (0, EXT))
    # soften the join: blend 8 rows over it, pencil only (flat colour needs none)
    if not flat:
        join = 8
        a = tall.crop((0, EXT - join, PAGE_W, EXT))
        b = tall.crop((0, EXT, PAGE_W, EXT + join))
        ramp = Image.linear_gradient("L").resize((PAGE_W, join))
        tall.paste(Image.composite(b, a, ramp), (0, EXT - join))
    return tall


# ---------- strips ----------

def build_strip(layer):
    """Returns (image, bbox, is_post): the layer cropped to its pixels, and whether it is a narrow upright
    cut by the layer top (a post), which main() leaves out."""
    layer = layer.convert("RGBA")
    l, t, r, b = layer.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    is_post = t == 0 and (r - l) < PAGE_W * 0.1
    return layer.crop((l, t, r, b)), (l, t, r, b), is_post


def save_strip(strip, path, q):
    strip.save(path, "WEBP", quality=q, method=6, alpha_quality=100)


# ---------- previews ----------

def compose_page(scene_dir, block):
    page = Image.open(scene_dir.parent / block["sky"]).convert("RGBA")
    parts = []
    for i, s in enumerate(block["strips"]):
        im = Image.open(scene_dir.parent / s["file"]).convert("RGBA")
        w = round(s["w"] * PAGE_W)
        h = round(im.height * w / im.width)
        im = im.resize((w, h), Image.LANCZOS) if (w, h) != im.size else im
        x = round(s["x"] * PAGE_W)
        bottom = PAGE_H - round(s["y"] * PAGE_H)
        parts.append((i, im, (x, bottom - h)))
    return page, parts


def phone(img):
    s = 390 / PAGE_W
    out = img.resize((390, round(PAGE_H * s)), Image.LANCZOS)
    return out.crop((0, 0, 390, 844)).convert("RGB")


def put(page, im, pos):
    layer = Image.new("RGBA", page.size, (0, 0, 0, 0))
    layer.paste(im, pos)
    page.alpha_composite(layer)


def render_preview(scene_dir, block, out_png, ui):
    page, parts = compose_page(scene_dir, block)
    front = block["front"]
    for i, im, pos in parts:
        if i != front:
            put(page, im, pos)
    if ui:
        d = ImageDraw.Draw(page, "RGBA")
        k = PAGE_W / 390
        grey, edge = (200, 200, 200, 235), (110, 110, 110, 255)

        def rect(x0, y0, x1, y1, r=10):
            d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), r * k, fill=grey, outline=edge, width=3)

        d.line((195 * k, 0, 195 * k, 14 * k), fill=edge, width=3)
        rect(110, 14, 280, 62)                              # title tag
        top, bot = 0.20 * 844, 0.85 * 844
        n, gap = 4, 10
        ch = (bot - top - gap * (n - 1)) / n
        for c in range(n):
            y0 = top + c * (ch + gap)
            rect(16, y0, 374, y0 + ch)                       # cards
    for i, im, pos in parts:
        if i == front:
            put(page, im, pos)
    if ui:
        d = ImageDraw.Draw(page, "RGBA")
        d.rounded_rectangle((12 * k, (844 - 64) * k, 378 * k, (844 - 12) * k), 14 * k, fill=grey, outline=edge, width=3)
    phone(page).save(out_png)


# ---------- main ----------

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--preview-dir", default="/private/tmp/claude-501/s/541945733703/scratchpad/scenes")
    ap.add_argument("--only", help="scene id")
    ap.add_argument("--seed", type=int, default=7)
    args = ap.parse_args()

    manifest = SCENES / "scenes.json"
    scenes = json.loads(manifest.read_text())
    prev = Path(args.preview_dir)
    prev.mkdir(parents=True, exist_ok=True)
    report = []

    for scene in scenes:
        sid = scene["id"]
        if args.only and sid != args.only:
            continue
        d = SCENES / sid
        rng = random.Random(f"{args.seed}-{sid}")
        layers = [Image.open(SCENES / p) for p in scene["layers"]]
        layer0 = layers[0].convert("RGB")
        if layer0.size != (PAGE_W, LAYER_H):
            raise SystemExit(f"{sid}: layer 0 is {layer0.size}, expected 720x440")

        tall = build_sky(scene, layer0, rng)
        sky_q = save_webp_fit(tall, d / "sky-tall.webp", SKY_BUDGET, method=6)

        strips, notes = [], []
        built = []
        for n, layer in enumerate(layers[1:], start=1):
            strip, bbox, is_post = build_strip(layer)
            if is_post:
                # A narrow upright cut by the layer top (the verandah post): on a phone taller than the page
                # it stops short of the top and reads as a layout bug down the left edge (art pass, 16).
                notes.append(f"layer {n} is a narrow post: left out")
                continue
            built.append((n, strip, bbox))
        q = 80
        while True:
            total = 0
            for n, strip, bbox in built:
                p = d / f"strip-{n}.webp"
                save_strip(strip, p, q)
                total += p.stat().st_size
            if total <= STRIPS_BUDGET or q <= 40:
                break
            q -= 5
        for idx, (n, strip, (l, t, r, b)) in enumerate(built):
            y = (LAYER_H - b) / PAGE_H
            is_front = idx == len(built) - 1
            h = strip.height
            if is_front and h > FRONT_MAX * PAGE_H:
                y = FRONT_MAX - h / PAGE_H
                notes.append(f"front shifted down {round((h - FRONT_MAX * PAGE_H))}px (y={y:.4f})")
            w = (r - l) / PAGE_W
            x = l / PAGE_W
            strips.append({
                "file": f"{sid}/strip-{n}.webp",
                "anchor": "bottom",
                "y": round(y, 5),
                "x": round(x, 5),
                "w": round(w, 5),
            })
        scene["diorama"] = {"sky": f"{sid}/sky-tall.webp", "strips": strips, "front": len(strips) - 1}
        sky_kb = (d / "sky-tall.webp").stat().st_size / 1024
        report.append(f"{sid}: sky {sky_kb:.0f} KB (q{sky_q}), strips {total / 1024:.0f} KB (q{q}) {'; '.join(notes)}")

        render_preview(d, scene["diorama"], prev / f"{sid}.png", False)
        render_preview(d, scene["diorama"], prev / f"{sid}-ui.png", True)

    manifest.write_text(json.dumps(scenes, indent=2, ensure_ascii=False) + "\n")
    print("\n".join(report))


if __name__ == "__main__":
    sys.exit(main())
