#!/usr/bin/env python3
"""Give every scene a second version for the other colour mode (style guide section 2, "Scene assets").

Needs Python 3 and Pillow only (no numpy). Use the venv of compose_scenes.py:

    /private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/evening_scenes.py [--only <id>]
        [--preview-dir DIR] [--no-write]

Day scenes (pencil-*, ink-spruce-wood, ink-sea-rocks, ink-meadow-day) get an evening version:
  sky-tall-dark.webp, strip-<n>-dark.webp and a `diorama_dark` block in scenes.json.
The night scene (ink-starry-verandah) keeps its current files as the dark version (`diorama_dark`) and gets
  sky-tall-day.webp, strip-<n>-day.webp, and `diorama` is pointed at them.
Sizes, positions and alpha of every strip are those of the original, so a mode switch changes colour only.
Existing files are never changed. Re-running is safe (new files are overwritten, the blocks are replaced).
Previews: <id>.png (day page left, dark page right, 390x844 each) and all.png in --preview-dir.

Recipe, evening:
  sky    new hatched sky: #232838 at the top easing to #3A3F5C at the horizon. Pencil scenes: fine, slightly
         rising pencil strokes (light blue-violet and dark), paper speckle, hand-drawn stars, a crescent or round moon
         with a soft halo, two or three clouds recoloured to pale lavender-grey. Ink scenes: flat colour in ordered-dither
         bands (like the dither band of the verandah), the verandah's own star sprites, a flat moon.
  land   strips and layer-0 ground: per pixel HSV grade (hue warped to blue-violet and muted greens, saturation and
         value lowered, tone curve), neutrals (snow, sand) pulled through a lavender ramp. The texture and line detail
         stay. Warm yellow windows, lanterns and kettle stripes are found by colour and set to lamp yellow #E8B04A
         with a small halo. A faint moon glint (short light dashes) lies on the water under the moon.
Recipe, day (verandah): flat pale-blue to cream dithered sky with clouds, hue and tone tables toward daylight,
  warm wood for the deck, lights off.
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import compose_scenes as C  # noqa: E402

PAGE_W, PAGE_H, LAYER_H, EXT = C.PAGE_W, C.PAGE_H, C.LAYER_H, C.EXT
SCENES = C.SCENES
LAMP = (232, 176, 74)
NIGHT_TOP = (35, 40, 56)        # #232838
NIGHT_HOR = (58, 63, 92)        # #3A3F5C
CREAM = (241, 234, 216)         # #F1EAD8
PREV = "/private/tmp/claude-501/s/541945733703/scratchpad/evening"


def hx(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# ---------- colour grading (HSV tables, ramps) ----------

def hue_lut(table):
    """table: (degrees in, degrees out) pairs, out unwrapped; returns a 256 LUT for Pillow's H channel."""
    pts = sorted(table)
    lut = []
    for i in range(256):
        d = i * 360 / 256
        for (d0, o0), (d1, o1) in zip(pts, pts[1:]):
            if d0 <= d <= d1:
                o = o0 + (o1 - o0) * (d - d0) / (d1 - d0)
                break
        else:
            o = pts[-1][1]
        lut.append(int(round((o % 360) * 256 / 360)) % 256)
    return lut


def ramp_lut(stops):
    """stops: [(pos 0..255, (r, g, b))] -> three 256 LUTs."""
    out = [[], [], []]
    for i in range(256):
        for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
            if p0 <= i <= p1:
                c = lerp(c0, c1, (i - p0) / max(1, p1 - p0))
                break
        else:
            c = stops[0][1] if i < stops[0][0] else stops[-1][1]
        for k in range(3):
            out[k].append(int(round(c[k])))
    return out


def ramp_image(gray, stops):
    r, g, b = ramp_lut(stops)
    return Image.merge("RGB", (gray.point(r), gray.point(g), gray.point(b)))


def band_mask(ch, lo, hi):
    return ch.point(lambda x: 255 if lo <= x <= hi else 0)


def grade(im, P):
    """Per pixel HSV grade of an RGBA image. Alpha is kept."""
    im = im.convert("RGBA")
    a = im.getchannel("A")
    rgb = im.convert("RGB")
    gray = rgb.convert("L")
    h0, s0, v0 = rgb.convert("HSV").split()
    h = h0.point(hue_lut(P["hue"]))
    s = s0.point([max(0, min(255, int(x * P["s_mul"] + P["s_add"]))) for x in range(256)])
    gam, lo, hi = P["v_gamma"], P["v_lo"], P["v_hi"]
    v = v0.point([int(255 * (lo + (hi - lo) * (x / 255) ** gam)) for x in range(256)])
    out = Image.merge("HSV", (h, s, v)).convert("RGB")
    if P.get("low"):
        t0, t1 = P.get("low_range", (20, 70))
        m = s0.point(lambda x: 255 if x <= t0 else (0 if x >= t1 else int(255 * (t1 - x) / (t1 - t0))))
        out = Image.composite(ramp_image(gray, P["low"]), out, m)
    if P.get("ramp"):
        out = Image.blend(out, ramp_image(gray, P["ramp"]), P.get("ramp_mix", 1.0))
    if P.get("glow"):
        out = windows(out, h0, s0, v0, a, P["glow"])
    out.putalpha(a)
    return out


def windows(out, h0, s0, v0, a, G):
    """Warm yellow areas (lit windows, lantern, kettle stripe) become lamp yellow with a small halo."""
    hl, hh = G.get("hue", (12, 46))
    m = ImageChops.multiply(band_mask(h0, hl, hh), s0.point(lambda x: 255 if x >= G.get("s", 120) else 0))
    m = ImageChops.multiply(m, v0.point(lambda x: 255 if x >= G.get("v", 170) else 0))
    m = ImageChops.multiply(m, a.point(lambda x: 255 if x > 200 else 0))
    if not m.getbbox():
        return out
    core = m.filter(ImageFilter.MaxFilter(3))
    if G.get("off"):
        # day version of a lit window or lamp: pale cream glass, no glow
        return Image.composite(Image.new("RGB", out.size, (244, 234, 200)), out, core)
    lamp = Image.new("RGB", out.size, LAMP)
    # keep a little of the original texture inside the lit area
    tex = v0.point(lambda x: 200 + x // 5)
    lamp = ImageChops.multiply(lamp, Image.merge("RGB", (tex, tex, tex)))
    r = G.get("halo", 7)
    halo = core.filter(ImageFilter.GaussianBlur(r)).point(lambda x: min(255, int(x * G.get("halo_k", 1.0))))
    halo = ImageChops.multiply(halo, a)
    halo_col = Image.new("RGB", out.size, tuple(int(c) for c in lerp(LAMP, (120, 90, 60), 0.35)))
    out = Image.composite(halo_col, out, halo.point(lambda x: int(x * 0.42)))
    return Image.composite(lamp, out, core)


# ---------- grading tables ----------

EVENING_HUE = [(0, -10), (15, -30), (30, -70), (50, -100), (70, -165), (100, -185), (120, -185), (140, -170),
               (160, -140), (185, -128), (210, -125), (240, -120), (270, -105), (300, -75), (330, -45), (360, -10)]
PENCIL_EVENING = dict(
    hue=EVENING_HUE, s_mul=0.7, s_add=10, v_gamma=1.5, v_lo=0.08, v_hi=0.56,
    low=[(0, hx("#1E2233")), (120, hx("#3E4668")), (210, hx("#7F88B0")), (255, hx("#A0A8CC"))], low_range=(10, 34),
    ramp=[(0, hx("#141828")), (110, hx("#363E64")), (200, hx("#6E78A8")), (255, hx("#98A1CA"))], ramp_mix=0.38,
    glow=dict(hue=(12, 46), s=130, v=175, halo=8),
)
INK_EVENING = dict(
    hue=EVENING_HUE, s_mul=0.72, s_add=4, v_gamma=1.35, v_lo=0.09, v_hi=0.58,
    low=[(0, hx("#1B1F2B")), (120, hx("#313859")), (210, hx("#5F698F")), (255, hx("#8993BA"))], low_range=(8, 26),
    glow=dict(hue=(12, 46), s=110, v=170, halo=6),
)

# ---------- skies ----------

def sky_colour(y, h, top=NIGHT_TOP, hor=NIGHT_HOR):
    return lerp(top, hor, smooth(y / max(1, h - 1)) ** 1.15)


def gradient_image(w, h, top, hor):
    col = Image.new("RGB", (1, h))
    for y in range(h):
        col.putpixel((0, y), tuple(int(round(c)) for c in sky_colour(y, h, top, hor)))
    return col.resize((w, h))


def hatch_sky(w, h, rng, top=NIGHT_TOP, hor=NIGHT_HOR, light=(126, 134, 190), dark=(18, 20, 34),
              n_light=4400, n_dark=2600, ss=2):
    """Night sky of fine, slightly rising pencil strokes on a smooth gradient, with paper speckle."""
    base = gradient_image(w * ss, h * ss, top, hor)
    d = ImageDraw.Draw(base, "RGBA")
    for kind, n in (("dark", n_dark), ("light", n_light)):
        for _ in range(n):
            # calmer at the top of the page: fewer strokes there
            while True:
                y = rng.uniform(0, h)
                if rng.random() < 0.38 + 0.62 * smooth(y / h):
                    break
            x = rng.uniform(-60, w)
            ln = rng.uniform(50, 230)
            ang = math.radians(rng.gauss(-1.4, 0.9))
            pts = []
            for k in range(5):
                t = k / 4
                pts.append(((x + ln * t * math.cos(ang)) * ss,
                            (y + ln * t * math.sin(ang) + rng.gauss(0, 0.35)) * ss))
            base_c = sky_colour(y, h, top, hor)
            if kind == "light":
                c = lerp(base_c, light, rng.uniform(0.3, 0.8))
                al = rng.randint(60, 165)
            else:
                c = lerp(base_c, dark, rng.uniform(0.3, 0.7))
                al = rng.randint(50, 120)
            d.line(pts, fill=tuple(int(v) for v in c) + (al,), width=rng.choice((1, 2, 2, 3)), joint="curve")
    img = base.resize((w, h), Image.LANCZOS)
    return speckle(img, rng, 0.16)


def speckle(img, rng, gain):
    """Paper grain: gaussian noise added to the picture, a little blurred so it reads as tooth, not static."""
    n = Image.effect_noise(img.size, 42).filter(ImageFilter.GaussianBlur(0.55))
    n = n.point(lambda v: max(0, min(255, int(128 + (v - 128) * gain * 2.2))))
    return C.add128(img, Image.merge("RGB", (n, n, n)))


def dither_gradient(w, h, stops, levels=8):
    """Flat ink-print sky: the gradient quantised to a few flat colours with ordered-dither transitions."""
    col = Image.new("L", (1, h))
    for y in range(h):
        col.putpixel((0, y), int(round(255 * smooth(y / max(1, h - 1)) ** 1.1)))
    g = col.resize((w, h))
    step = 255 / levels
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    tile = Image.new("L", (4, 4))
    for yy in range(4):
        for xx in range(4):
            tile.putpixel((xx, yy), int(bayer[yy][xx] / 16 * step))
    pattern = Image.new("L", (w, h))
    for yy in range(0, h, 4):
        for xx in range(0, w, 4):
            pattern.paste(tile, (xx, yy))
    q = ImageChops.add(g, pattern, 1.0, 0).point(lambda v: min(levels, int(v / step)))
    cols = [lerp(stops[0], stops[1], i / levels) for i in range(levels + 1)]
    rr = [int(round(cols[min(i, levels)][0])) for i in range(256)]
    gg = [int(round(cols[min(i, levels)][1])) for i in range(256)]
    bb = [int(round(cols[min(i, levels)][2])) for i in range(256)]
    return Image.merge("RGB", (q.point(rr), q.point(gg), q.point(bb)))


def star_dots(img, rng, n, region, avoid=(), ss=4, lamp_share=0.06, big=14):
    """Hand-drawn pencil stars: small round dots, a few with thin cross rays, a few lamp yellow."""
    w, h = img.size
    layer = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = region
    made = 0
    tries = 0
    while made < n and tries < n * 40:
        tries += 1
        x = rng.uniform(x0, x1)
        # more stars higher up, fewer near the horizon
        y = y0 + (y1 - y0) * rng.random() ** 1.3
        if any(math.hypot(x - ax, y - ay) < ar for ax, ay, ar in avoid):
            continue
        made += 1
        col = LAMP if rng.random() < lamp_share else CREAM
        r = rng.choice((0.7, 0.85, 1.0, 1.2, 1.5)) * ss
        al = rng.randint(200, 255)
        cx, cy = x * ss, y * ss
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col + (al,))
        if made <= big:
            L = rng.uniform(3.5, 7) * ss
            for dx, dy in ((1, 0), (0, 1)):
                d.line((cx - dx * L, cy - dy * L, cx + dx * L, cy + dy * L), fill=col + (int(al * 0.75),),
                       width=max(1, int(0.8 * ss)))
    small = layer.resize((w, h), Image.LANCZOS)
    glow = small.filter(ImageFilter.GaussianBlur(1.6))
    glow.putalpha(glow.getchannel("A").point(lambda v: int(v * 0.5)))
    out = img.convert("RGBA")
    out.alpha_composite(glow)
    out.alpha_composite(small)
    return out.convert("RGB")


def ink_stars(img, rng, n, region, avoid=(), ss=4):
    """Flat ink-print stars: round dots and a few four-point sparkles, cream white, no glow."""
    w, h = img.size
    layer = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = region
    made = 0
    while made < n:
        x = rng.uniform(x0, x1)
        y = y0 + (y1 - y0) * rng.random() ** 1.25
        if any(math.hypot(x - ax, y - ay) < ar for ax, ay, ar in avoid):
            continue
        made += 1
        cx, cy = x * ss, y * ss
        if made % 7 == 0:
            L, t = rng.uniform(5, 8) * ss, 1.1 * ss
            d.polygon([(cx, cy - L), (cx + t, cy - t), (cx + L, cy), (cx + t, cy + t),
                       (cx, cy + L), (cx - t, cy + t), (cx - L, cy), (cx - t, cy - t)], fill=(250, 246, 232, 255))
        else:
            r = rng.choice((1.0, 1.3, 1.6, 1.9)) * ss
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(246, 240, 222, 255))
    out = img.convert("RGBA")
    out.alpha_composite(layer.resize((w, h), Image.LANCZOS))
    return out.convert("RGB")


def clean_clouds(layer0, rows, flat):
    """Cloud sprites with a tight mask (no growth) so ink clouds keep their clean outline."""
    out = []
    for im, soft in C.find_sprites(layer0, rows, flat):
        if im.width < 40:
            continue
        if flat:
            bg = im.getpixel((0, 0))
            diff = ImageChops.difference(im, Image.new("RGB", im.size, bg))
            r, g, b = diff.split()
            soft = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v > 6 else 0)
            soft = soft.filter(ImageFilter.GaussianBlur(0.6))
        out.append((im, soft))
    return out


def wobbly_disc(cx, cy, r, rng, n=48, amp=0.012):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        rr = r * (1 + rng.uniform(-amp, amp))
        pts.append((cx + rr * math.cos(t), cy + rr * math.sin(t)))
    return pts


def draw_moon(img, rng, x, y, r, kind, pencil=True, halo=True):
    """Soft crescent or round moon, drawn on a 4x layer; pencil scenes get hatching and a soft halo."""
    ss = 4
    w, h = img.size
    out = img.convert("RGBA")
    if halo:
        hl = Image.new("L", (w, h), 0)
        ImageDraw.Draw(hl).ellipse((x - r * 1.5, y - r * 1.5, x + r * 1.5, y + r * 1.5), fill=70)
        hl = hl.filter(ImageFilter.GaussianBlur(r * 0.9))
        out.paste(Image.new("RGB", (w, h), (150, 156, 205)), (0, 0), hl.point(lambda v: int(v * 0.55)))
    pad = int(r * 2)
    bw = pad * 2
    big = Image.new("L", (bw * ss, bw * ss), 0)
    d = ImageDraw.Draw(big)
    c = bw * ss / 2
    d.polygon(wobbly_disc(c, c, r * ss, rng, 64, 0.006 if pencil else 0), fill=255)
    if kind == "crescent":
        off = r * 0.62 * ss
        cut = Image.new("L", big.size, 0)
        ImageDraw.Draw(cut).polygon(wobbly_disc(c + off, c - off * 0.35, r * 0.9 * ss, rng, 64, 0.006 if pencil else 0), fill=255)
        big = ImageChops.subtract(big, cut)
    mask = big.resize((bw, bw), Image.LANCZOS)
    body = Image.new("RGB", (bw, bw), CREAM)
    if pencil:
        # pale pencil hatching over the moon
        bd = ImageDraw.Draw(body, "RGBA")
        for i in range(int(r * 2.2)):
            yy = rng.uniform(0, bw)
            xx = rng.uniform(0, bw * 0.6)
            bd.line((xx, yy, xx + rng.uniform(r * 0.6, r * 1.6), yy + rng.uniform(-1, 1)),
                    fill=(214, 206, 186, rng.randint(40, 120)), width=1)
        if kind == "round":
            for _ in range(5):
                bx, by = bw / 2 + rng.uniform(-r, r) * 0.6, bw / 2 + rng.uniform(-r, r) * 0.6
                br = rng.uniform(r * 0.12, r * 0.25)
                bd.ellipse((bx - br, by - br, bx + br, by + br), fill=(214, 204, 178, 90))
    out.paste(body, (int(x - bw / 2), int(y - bw / 2)), mask)
    if not pencil:
        # flat ink print: a darker offset rim under the moon, like the cloud shadows of the ink scenes
        sh = Image.new("L", (bw, bw), 0)
        sh.paste(mask, (2, 3))
        sh = ImageChops.subtract(sh, mask)
        out.paste(Image.new("RGB", (bw, bw), (70, 78, 125)), (int(x - bw / 2), int(y - bw / 2)), sh)
    return out.convert("RGB")


def cloud_tint(sprite, ramp):
    gray = sprite.convert("L")
    return ramp_image(gray, ramp)


def scatter_clouds(sky, sprites, rng, spots, ramp, alpha, flat):
    """spots: [(cx, cy, scale)], page coords. Sprites are recoloured through `ramp` and pasted with softened masks."""
    if not sprites:
        return
    for cx, cy, sc in spots:
        im, m = sprites[rng.randrange(len(sprites))]
        size = (max(1, int(im.width * sc)), max(1, int(im.height * sc)))
        im2 = cloud_tint(im.resize(size, Image.LANCZOS), ramp)
        m2 = m.resize(size, Image.LANCZOS).point(lambda v: int(v * alpha))
        if rng.random() < 0.5:
            im2 = im2.transpose(Image.FLIP_LEFT_RIGHT)
            m2 = m2.transpose(Image.FLIP_LEFT_RIGHT)
        sky.paste(im2, (int(cx - size[0] / 2), int(cy - size[1] / 2)), m2)


# ---------- water glint ----------

def glint_layer(rect, cx, rng, light=(222, 224, 240), flat=False):
    """Short horizontal light dashes in a column under the moon, wider toward the viewer. Page-size RGBA."""
    x0, y0, x1, y1 = rect
    ss = 3
    lay = Image.new("RGBA", (PAGE_W * ss, PAGE_H * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    y = y0
    while y < y1:
        t = (y - y0) / max(1, y1 - y0)
        half = 8 + 46 * t
        n = 2 + int(t * 3)
        for _ in range(n):
            ln = rng.uniform(8, 16 + 24 * t)
            xx = cx + rng.uniform(-half, half) - ln / 2
            al = int(rng.uniform(110, 230) * (1 - 0.35 * t))
            d.line((xx * ss, y * ss, (xx + ln) * ss, (y + rng.uniform(-0.4, 0.4)) * ss), fill=light + (al,),
                   width=int((1.2 if flat else 1.4 + 1.2 * t) * ss))
        y += rng.uniform(3.5, 6.5) * (0.85 if flat else 1.0)
    return lay.resize((PAGE_W, PAGE_H), Image.LANCZOS)


# ---------- per-scene configuration ----------

def evening_cfg():
    return {
        "pencil-snowy-pond": dict(
            kind="pencil", grade=PENCIL_EVENING,
            moon=(540, 470, 52, "crescent"),
            glint=dict(rect=(380, 1434, 700, 1508), cx=540, strips=(2,), pred=(0, 255, 4, 100, 235)),
            clouds=[(150, 640, 1.6), (520, 960, 1.4), (230, 1170, 1.5)],
        ),
        "pencil-meadow-day": dict(
            kind="pencil", grade=dict(PENCIL_EVENING, s_mul=0.78),
            moon=(170, 440, 50, "round"),
            clouds=[(520, 700, 1.0), (180, 960, 0.9), (560, 1100, 0.8)],
        ),
        "pencil-sea-rocks": dict(
            kind="pencil", grade=dict(PENCIL_EVENING, s_mul=0.72, s_add=12),
            moon=(340, 430, 52, "crescent"),
            glint=dict(rect=(180, 1362, 480, 1480), cx=340, strips=(1,), pred=(90, 150, 7, 60, 255)),
            clouds=[(180, 620, 1.0), (470, 900, 0.9), (200, 1090, 0.8)],
        ),
        "ink-spruce-wood": dict(
            kind="ink", grade=INK_EVENING,
            moon=(520, 400, 48, "crescent"),
            clouds=[],
        ),
        "ink-sea-rocks": dict(
            kind="ink", grade=INK_EVENING,
            moon=(330, 420, 46, "round"),
            glint=dict(rect=(190, 1362, 470, 1500), cx=330, strips=(1,)),
            clouds=[(170, 650, 1.0), (470, 950, 0.9)],
        ),
        "ink-meadow-day": dict(
            kind="ink", grade=INK_EVENING,
            moon=(190, 440, 48, "crescent"),
            clouds=[(500, 640, 1.0), (170, 980, 0.9)],
        ),
    }


def day_hue(water=195):
    """Night blue-violet back to daylight: blues to `water`, warm hues stay."""
    return [(0, 0), (30, 30), (60, 60), (120, 125), (180, 180), (200, water), (225, water), (250, water + 8),
            (275, 250), (300, 300), (360, 360)]


GREEN_HUE = [(0, 0), (30, 30), (60, 60), (120, 125), (180, 140), (200, 135), (240, 135), (270, 140), (300, 300),
             (360, 360)]
WATER_DAY = dict(hue=day_hue(192), s_mul=0.95, s_add=0, v_gamma=0.62, v_lo=0.34, v_hi=1.0)
HILL_DAY = dict(hue=GREEN_HUE, s_mul=0.55, s_add=0, v_gamma=0.75, v_lo=0.24, v_hi=1.0)
SPRUCE_DAY = dict(hue=GREEN_HUE, s_mul=0.85, s_add=0, v_gamma=1.0, v_lo=0.10, v_hi=0.80)
WOOD_RAMP = [(0, hx("#4B382C")), (90, hx("#8A6444")), (170, hx("#C9A579")), (255, hx("#EEDDB8"))]
WOOD_DAY = dict(hue=day_hue(), s_mul=1.0, s_add=0, v_gamma=1.0, v_lo=0.0, v_hi=1.0, ramp=WOOD_RAMP, ramp_mix=1.0)
OBJ_DAY = dict(hue=day_hue(200), s_mul=0.8, s_add=0, v_gamma=0.7, v_lo=0.30, v_hi=1.0,
               glow=dict(hue=(12, 46), s=110, v=170, off=True))
GRASS_DAY = dict(hue=GREEN_HUE, s_mul=0.8, s_add=0, v_gamma=0.8, v_lo=0.20, v_hi=0.95)


def day_cfg():
    return {
        "ink-starry-verandah": dict(
            kind="ink",
            sky=(hx("#A9D3E4"), hx("#E4EEDF")),
            clouds=[(170, 420, 1.1), (520, 700, 1.0), (200, 1000, 0.9)],
            ground=WATER_DAY,
            grade=WATER_DAY,
            strips={
                1: dict(grade=WATER_DAY, regions=[(0, 84, HILL_DAY)]),
                2: dict(grade=SPRUCE_DAY),
                3: dict(grade=OBJ_DAY, regions=[(139, 244, WOOD_DAY)]),
                4: dict(grade=WOOD_DAY, regions=[(66, 88, GRASS_DAY)]),
                5: dict(grade=WOOD_DAY),
            },
        ),
    }


# ---------- building one scene ----------

def open_rgba(rel):
    return Image.open(SCENES / rel).convert("RGBA")


def strip_page_box(st, im):
    x = round(st["x"] * PAGE_W)
    bottom = PAGE_H - round(st["y"] * PAGE_H)
    return x, bottom - im.height


def graded_strip(im, st_cfg):
    out = grade(im, st_cfg["grade"])
    for r0, r1, P in st_cfg.get("regions", []):
        part = grade(im, P)
        m = Image.new("L", im.size, 0)
        ImageDraw.Draw(m).rectangle((0, r0, im.width, r1 - 1), fill=255)
        out = Image.composite(part, out, m)
        out.putalpha(im.getchannel("A"))
    return out


def water_pred(im, pred):
    """Mask of water-like pixels of the ORIGINAL strip: hue band (Pillow units 0..255), min saturation, value band."""
    hl, hh, smin, vmin, vmax = pred
    h, s, v = im.convert("RGB").convert("HSV").split()
    m = ImageChops.multiply(band_mask(h, hl, hh), s.point(lambda x: 255 if x >= smin else 0))
    m = ImageChops.multiply(m, band_mask(v, vmin, vmax))
    return ImageChops.multiply(m, im.getchannel("A")).filter(ImageFilter.MinFilter(3))


def build_evening_sky(scene, cfg, rng):
    layer0 = open_rgba(scene["layers"][0]).convert("RGB")
    flat = cfg["kind"] == "ink"
    g = C.ground_start(layer0)
    sky_h = EXT + (g if g else LAYER_H)
    if flat:
        sky = dither_gradient(PAGE_W, sky_h, (NIGHT_TOP, NIGHT_HOR))
    else:
        sky = hatch_sky(PAGE_W, sky_h, rng)
    mx, my, mr, mk = cfg["moon"]
    if flat:
        sky = ink_stars(sky, rng, 62, (0, 0, PAGE_W, sky_h - 140), avoid=[(mx, my, mr * 2.2)])
    else:
        sky = star_dots(sky, rng, 120, (0, 0, PAGE_W, sky_h - 90), avoid=[(mx, my, mr * 2.4)])
    sky = draw_moon(sky, rng, mx, my, mr, mk, pencil=not flat)
    sprites = clean_clouds(layer0, g - 8 if g else LAYER_H, flat)
    ramp = ([(0, hx("#3A3F5C")), (185, hx("#464D76")), (255, hx("#7E86B2"))] if not flat
            else [(0, hx("#3E4570")), (120, hx("#434A76")), (200, hx("#505A88")), (255, hx("#5A6494"))])
    scatter_clouds(sky, sprites, rng, cfg.get("clouds", []), ramp, 0.75 if not flat else 1.0, flat)
    tall = Image.new("RGB", (PAGE_W, PAGE_H))
    tall.paste(sky, (0, 0))
    if g:
        tall.paste(grade(layer0.crop((0, g, PAGE_W, LAYER_H)), cfg["grade"]).convert("RGB"), (0, EXT + g))
    return tall


def build_day_sky(scene, cfg, rng):
    """Day version of a night scene: flat pale-blue to cream dithered sky, borrowed ink clouds, graded ground."""
    layer0 = open_rgba(scene["layers"][0]).convert("RGB")
    g = C.ground_start(layer0)
    sky = dither_gradient(PAGE_W, EXT + g, cfg["sky"])
    donor = Image.open(SCENES / "ink-meadow-day" / "layer-0.webp").convert("RGB")
    sprites = clean_clouds(donor, C.ground_start(donor) - 8, True)
    for cx, cy, sc in cfg["clouds"]:
        im, m = sprites[rng.randrange(len(sprites))]
        size = (int(im.width * sc), int(im.height * sc))
        im2, m2 = im.resize(size, Image.LANCZOS), m.resize(size, Image.LANCZOS)
        if rng.random() < 0.5:
            im2, m2 = im2.transpose(Image.FLIP_LEFT_RIGHT), m2.transpose(Image.FLIP_LEFT_RIGHT)
        sky.paste(im2, (int(cx - size[0] / 2), int(cy - size[1] / 2)), m2)
    tall = Image.new("RGB", (PAGE_W, PAGE_H))
    tall.paste(sky, (0, 0))
    tall.paste(grade(layer0.crop((0, g, PAGE_W, LAYER_H)), cfg["ground"]).convert("RGB"), (0, EXT + g))
    return tall


def build_scene(scene, mode, cfg, suffix, report):
    sid = scene["id"]
    d = SCENES / sid
    rng = random.Random(f"evening-{sid}")
    if mode == "evening":
        src = scene["diorama"]
        tall = build_evening_sky(scene, cfg, rng)
    else:
        src = scene.get("diorama_dark") or scene["diorama"]
        tall = build_day_sky(scene, cfg, rng)
    sky_name = f"sky-tall-{suffix}.webp"
    sky_q = C.save_webp_fit(tall, d / sky_name, C.SKY_BUDGET, method=6)

    gl = cfg.get("glint")
    glint_page = glint_layer(gl["rect"], gl["cx"], random.Random(f"glint-{sid}"), flat=cfg["kind"] == "ink") if gl else None
    built = []
    for n, st in enumerate(src["strips"], start=1):
        im = open_rgba(st["file"])
        scfg = dict(cfg.get("strips", {}).get(n, {}))
        scfg.setdefault("grade", cfg["grade"])
        out = graded_strip(im, scfg)
        if gl and n in gl["strips"]:
            x, y = strip_page_box(st, im)
            lay = glint_page.crop((x, y, x + im.width, y + im.height))
            lm = ImageChops.multiply(lay.getchannel("A"), water_pred(im, gl.get("pred", (0, 255, 20, 50, 255))))
            rgb = Image.composite(Image.new("RGB", im.size, gl.get("light", (214, 218, 240))), out.convert("RGB"),
                                  lm.point(lambda v: int(v * 0.85)))
            rgb.putalpha(im.getchannel("A"))
            out = rgb
        built.append((n, out))
    q = 80
    while True:
        total = 0
        for n, out in built:
            p = d / f"strip-{n}-{suffix}.webp"
            C.save_strip(out, p, q)
            total += p.stat().st_size
        if total <= C.STRIPS_BUDGET or q <= 40:
            break
        q -= 5
    strips = []
    for n, st in enumerate(src["strips"], start=1):
        s2 = dict(st)
        s2["file"] = f"{sid}/strip-{n}-{suffix}.webp"
        strips.append(s2)
    report.append(f"{sid} ({suffix}): sky {(d / sky_name).stat().st_size / 1024:.0f} KB (q{sky_q}), "
                  f"strips {total / 1024:.0f} KB (q{q})")
    return {"sky": f"{sid}/{sky_name}", "strips": strips, "front": src["front"]}


# ---------- previews ----------

def render_block(block):
    """Phone-size (390x844) render of a block."""
    page = Image.open(SCENES / block["sky"]).convert("RGBA")
    for s in block["strips"]:
        im = Image.open(SCENES / s["file"]).convert("RGBA")
        C.put(page, im, (round(s["x"] * PAGE_W), PAGE_H - round(s["y"] * PAGE_H) - im.height))
    return C.phone(page)


def side_by_side(day_block, dark_block):
    W = Image.new("RGB", (390 * 2 + 6, 844), (255, 255, 255))
    W.paste(render_block(day_block), (0, 0))
    W.paste(render_block(dark_block), (396, 0))
    return W


def overview(images, out_png):
    """All pairs in one grid: 4 columns of pairs at half size."""
    cols = 4
    w, h = images[0].size
    sw, sh = w // 2, h // 2
    rows = (len(images) + cols - 1) // cols
    grid = Image.new("RGB", (cols * (sw + 8), rows * (sh + 8)), (255, 255, 255))
    for i, im in enumerate(images):
        grid.paste(im.resize((sw, sh), Image.LANCZOS), ((i % cols) * (sw + 8), (i // cols) * (sh + 8)))
    grid.save(out_png)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", help="scene id")
    ap.add_argument("--preview-dir", default=PREV)
    args = ap.parse_args()
    manifest = SCENES / "scenes.json"
    scenes = json.loads(manifest.read_text())
    prev = Path(args.preview_dir)
    prev.mkdir(parents=True, exist_ok=True)
    ev, dy = evening_cfg(), day_cfg()
    report, pairs = [], []
    for scene in scenes:
        sid = scene["id"]
        if args.only and sid != args.only:
            continue
        if sid in ev:
            scene["diorama_dark"] = build_scene(scene, "evening", ev[sid], "dark", report)
        elif sid in dy:
            dark_block = scene.get("diorama_dark") or scene["diorama"]
            day_block = build_scene(scene, "day", dy[sid], "day", report)
            scene["diorama_dark"], scene["diorama"] = dark_block, day_block
        else:
            continue
        pair = side_by_side(scene["diorama"], scene["diorama_dark"])
        pair.save(prev / f"{sid}.png")
        pairs.append(pair)
    manifest.write_text(json.dumps(scenes, indent=2, ensure_ascii=False) + "\n")
    if not args.only:
        overview(pairs, prev / "all.png")
    print("\n".join(report))


if __name__ == "__main__":
    sys.exit(main())
