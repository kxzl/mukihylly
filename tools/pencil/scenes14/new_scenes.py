#!/usr/bin/env python3
"""Fourteen pencil backdrops, day and night, made by script (style guide section 2, "Scene assets").

Built on pencil_lib.py (the Midsummer Night generator: cut paper, wash, grainy hatching, 2x render). The night
version is the same drawing with every colour graded toward blue-violet dusk (lamps, windows and the moon keep their
light), a night sky with stars and a moon, and lamp glows.

usage: new_scenes.py OUTDIR [scene id ...]
Writes OUTDIR/<id>/ (sky-tall[-dark].webp, strip-1..3[-dark].webp, entry.json, preview.png). Then
install.py runs tools/pencil/popup_edges.py (die-cut rims, shadow masks) and copies the files into assets/scenes.
Needs numpy and Pillow. No characters or franchise art: plain countryside, houses, boats, plain mugs.
"""
import colorsys
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pencil_lib as pl  # noqa: E402
from pencil_lib import (G, Layer, Xf, blob, birch, bush, cloud, cottage, dashes, hatch_cov, mix, piece,  # noqa: E402
                        rock, smooth, soft_glow, spruce, strokes, tooth, wob)

PW, PH = pl.PW, pl.PH
BASE = dict(pl.PAL['light'])
NIGHT = False
LAMP = '#E8B04A'
# Colours that keep their light at night (windows, lanterns, candles, fire).
LAMPS = {'#F5CD72', '#E3A94E', '#E8B04A', '#F6C453', '#EE8A3C', '#FBE3A6'}
NIGHT_SKY = [(0.0, '!#1F2333'), (0.35, '!#252A3E'), (0.55, '!#2A2F47'), (0.75, '!#343852'), (0.9, '!#3E4160'), (1.0, '!#4A4566')]
_rgb, _hexc = pl.rgb, pl.hexc


def nightify(c):
    """Grade one colour (0..255 array) to dusk: hue toward blue-violet, less saturation, much less value."""
    r, g, b = (float(v) / 255 for v in c)
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    target = 0.64
    d = ((target - h + 0.5) % 1.0) - 0.5
    warm = h < 0.17 or h > 0.85
    h = (h + d * (0.06 if warm else 0.35)) % 1.0
    s = s * 0.55 + 0.06
    v = 0.15 + v * 0.40
    return np.array([x * 255 for x in colorsys.hsv_to_rgb(h, s, v)], dtype=np.float32)


def rgb(h):
    """pencil_lib.rgb with the night grade: '!#xxxxxx' is a raw colour, LAMPS keep their light."""
    if isinstance(h, str):
        if h.startswith('!'):
            return _rgb(h[1:])
        if NIGHT and h.upper() in LAMPS:
            return _rgb(LAMP)
        return nightify(_rgb(h)) if NIGHT else _rgb(h)
    return np.asarray(h, dtype=np.float32)


def hexc(c):
    return ('!' if NIGHT else '') + _hexc(c)


pl.rgb, pl.hexc = rgb, hexc


def pal(**kw):
    p = dict(BASE)
    p.update(kw)
    if NIGHT:
        p.update(dark=True, night=True, skypaper=(0.0, 0.0), sky=kw.get('night_sky', NIGHT_SKY))
    return p


def sky_stops(day):
    return NIGHT_SKY if NIGHT else day


def moon(x, y, r):
    return (x, y, r) if NIGHT else None


def stars(n):
    return n if NIGHT else 0


def glow(g, x, y, rx, ry=None, op=0.5):
    if NIGHT:
        soft_glow(g, x, y, rx, ry or rx, '!' + LAMP, op)


def night_sky_extras(g, y0, y1, mx=None, my=None, mr=22, n=70):
    """Stars and a crescent moon over a sky_field (sky_water draws its own)."""
    if not NIGHT:
        return
    st = []
    for _ in range(n):
        x, y = g.r.uniform(12, PW - 12), g.r.uniform(y0, y1)
        r = g.r.choice((0.9, 1.1, 1.4, 2.4))
        st.append([(x - r, y), (x + r, y)])
        st.append([(x, y - r), (x, y + r)])
    strokes(g, st, '!#F1EAD8', width=1.1, op=0.8, tooth_lo=0.5)
    if mx is not None:
        soft_glow(g, mx, my, mr * 3, mr * 3, '!#5A5F86', 0.45)
        c1 = [(mx + math.cos(a) * mr, my + math.sin(a) * mr) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
        c2 = [(mx + mr * .55 + math.cos(a) * mr * .92, my - mr * .3 + math.sin(a) * mr * .92)
              for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
        piece(g, [(c1, 'add'), (c2, 'sub')], '!#F1EAD8', ['!#FBF6E8', '!#D9D0BC'], rim=0, gap=2.2, op=.55, seg=(5, 16),
              wash=0.0)


# ------------------------------------------------------------------ shared pieces

def sky_field(g, stops, paper_top=0.5, paper_low=0.25, hz=None, strokes_on=True):
    """Opaque sky (or wall) field from colour stops over rows 0..hz, hatched with long near-flat strokes."""
    L = g.L
    w, h = L.w, L.h
    hz = (hz or PH) * pl.SS
    ys = np.arange(h, dtype=np.float32) + 0.5
    t = np.clip(ys / hz, 0, 1)
    F = np.zeros((h, 3), np.float32)
    for (o0, c0), (o1, c1) in zip(stops, stops[1:]):
        sel = (t >= o0) & (t <= o1)
        k = ((t[sel] - o0) / max(1e-6, o1 - o0))[:, None]
        F[sel] = rgb(c0) * (1 - k) + rgb(c1) * k
    pm = paper_low + (paper_top - paper_low) * (1 - t) ** 1.4
    if NIGHT:
        pm = pm * 0.15
    F = F * (1 - pm[:, None]) + rgb(pl.PAPER) * pm[:, None]

    F = np.repeat(F[:, None, :], w, axis=1)
    L.rgb[:] = F
    L.a[:] = 1
    if not strokes_on:
        return
    T = tooth(g, h, w)
    covs = hatch_cov(g, w, h, 4, 3.0, 1.7, (22, 100), -1.5, density=0.9, weights=[3, 4, 2, 1.5],
                     row_density=lambda y: 0.45 + 0.5 * min(1.0, y / h))
    variants = [F * 0.86, F * 0.97, mix(F, '#FFFFFF', 0.5), np.roll(F, 160, axis=0) * 0.96]
    for cov, col, o in zip(covs, variants, [0.8, 0.85, 0.7, 0.6]):
        a = cov * o * T
        L.rgb[:] = L.rgb * (1 - a[..., None]) + col * a[..., None]


def hills(g, y0, amp, col, hcol, lit, n=10, x0=-20, x1=PW + 20, depth=200, seed_phase=0.0, rim=2.4, op=0.55):
    pts = [(x0, y0 + depth)]
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        y = y0 - amp * (0.5 + 0.5 * math.sin(i * 1.3 + seed_phase)) + g.r.uniform(-amp * .15, amp * .15)
        pts.append((x, y))
    pts.append((x1, y0 + depth))
    piece(g, smooth(pts, 5), col, [hcol, lit, mix(col, '#FFFFFF', .15)], rim=rim, gap=2.5, op=op, angle=-6,
          seg=(8, 30), wash=0.22)
    return pts


def band(g, y_top, col, hcol, lit, wave=6, rows=170, cross=True):
    """Front band across the page (local coords: top edge near y_top, runs to rows)."""
    pts = [(-12, rows)]
    n = 24
    for i in range(n + 1):
        x = -12 + (PW + 24) * i / n
        pts.append((x, y_top + math.sin(i / n * math.pi * 2.3 + 0.4) * wave + g.r.uniform(-2, 2)))
    pts.append((PW + 12, rows))
    piece(g, smooth(pts, 4), col, [hcol, lit, mix(hcol, g.p['ink'], .15)], rim=3.0, gap=2.6, op=.55, angle=-12,
          seg=(5, 16), wash=0.3, cross=(35, 3.6, 1.1, .35, mix(hcol, g.p['ink'], .2)) if cross else None)


def grass_tufts(g, x0, x1, y0, y1, col, n):
    segs = []
    for _ in range(n):
        x = g.r.uniform(x0, x1)
        base = g.r.uniform(y0, y1)
        for k in range(g.r.randint(2, 4)):
            hh = g.r.uniform(5, 12)
            segs.append([(x + k * 1.5, base), (x + k * 1.5 + g.r.uniform(-3, 3), base - hh)])
    strokes(g, segs, col, width=1.2, op=0.75)


def flowers(g, x0, x1, y0, y1, n, cols, stem):
    for _ in range(n):
        x, y = g.r.uniform(x0, x1), g.r.uniform(y0, y1)
        c = g.r.choice(cols)
        rr = g.r.uniform(2.2, 3.4)
        strokes(g, [[(x, y), (x + .3, y + rr * 3.4)]], stem, width=1.0, op=0.8)
        ring = [(x + math.cos(a) * rr, y + math.sin(a) * rr) for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
        piece(g, ring, c, [mix(c, g.p['ink'], .2)], rim=1.0, gap=1.4, op=.3, seg=(1, 3), wash=0.0)


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def plain_mug(g, x, base, size, col):
    """A plain enamel mug (no decoration), the app's hidden detail."""
    old = g.p['mug']
    g.p['mug'] = col
    pl.mug(g, x, base, size)
    g.p['mug'] = old


def gulls(g, items):
    segs = []
    for x, y, s in items:
        segs.append([(x - s, y - s * .2), (x - s * .45, y - s * .55), (x, y)])
        segs.append([(x, y), (x + s * .45, y - s * .55), (x + s, y - s * .2)])
    strokes(g, segs, g.p['ink'], width=1.3, op=0.7)


def boathouse(g, x, base, w, h, col, hcol, roof):
    p = g.p
    wall = wob(g, rect(x, base - h, x + w, base), 0.5)
    piece(g, wall, col, [hcol, mix(col, '#FFFFFF', .18), mix(hcol, p['ink'], .2)], rim=3.0, gap=2.4, op=.62,
          angle=-82, seg=(6, 16), wash=0.18, cross=(-20, 3.0, 1.1, 0.4, mix(hcol, p['ink'], .3)))
    strokes(g, [[(x + i, base - h + 3), (x + i + g.r.uniform(-.4, .4), base - 2)] for i in np.arange(6, w - 3, 6.5)],
            hcol, width=0.9, op=0.45)
    rh = h * 0.55
    rf = wob(g, [(x - w * .08, base - h + 3), (x + w * .5, base - h - rh), (x + w * 1.08, base - h + 3)], .5)
    piece(g, rf, roof, [mix(roof, '#FFFFFF', .22), mix(roof, p['ink'], .3)], rim=3.0, gap=2.4, op=.6, angle=-30,
          seg=(5, 18), wash=0.2)
    dw = w * .34
    door = rect(x + w / 2 - dw / 2, base - h * .62, x + w / 2 + dw / 2, base)
    piece(g, door, mix(col, p['ink'], .35), [mix(col, p['ink'], .5)], rim=2.0, rimcol=p['trim'], gap=2.0, op=.5,
          angle=-80, seg=(3, 8), wash=0.1)
    strokes(g, [[(x + w / 2, base - h * .62), (x + w / 2, base)]], p['trim'], width=1.4, op=.9, tooth_lo=.6)
    gw = w * .16
    glow(g, x + w / 2, base - h - rh * .38, w * .3, w * .22, 0.55)
    piece(g, rect(x + w / 2 - gw / 2, base - h - rh * .55, x + w / 2 + gw / 2, base - h - rh * .2), p['window'],
          [p['windowdark']], rim=1.8, rimcol=p['trim'], gap=1.8, op=.5, seg=(2, 6), wash=0.25)


def lantern(g, x, base, s, lit=True):
    p = g.p
    body = rect(x - s * .32, base - s, x + s * .32, base - s * .15)
    strokes(g, [[(x - s * .2, base - s), (x, base - s * 1.25), (x + s * .2, base - s)]], p['ink'], width=1.2, op=.7)
    if lit:
        soft_glow(g, x, base - s * .55, s * 1.4, s * 1.2, p['window'], 0.35)
    piece(g, body, p['window'], [p['windowdark'], mix(p['window'], '#FFFFFF', .4)], rim=1.8, rimcol=p['ink'], gap=1.6,
          op=.5, seg=(2, 6), wash=0.1)
    piece(g, rect(x - s * .4, base - s * .17, x + s * .4, base), mix(p['ink'], p['wood'], .5), [p['ink']], rim=1.0,
          gap=1.6, op=.5, seg=(2, 6), wash=0.1)


def snowflakes(g, n, y0, y1, col='#FFFFFF'):
    segs = []
    for _ in range(n):
        x, y = g.r.uniform(8, PW - 8), g.r.uniform(y0, y1)
        r = g.r.choice((1.2, 1.6, 2.0, 2.6))
        segs.append([(x - r, y), (x + r, y)])
        segs.append([(x, y - r), (x, y + r)])
    strokes(g, segs, col, width=1.3, op=0.9, tooth_lo=0.5)


# ------------------------------------------------------------------ scenes
# Each returns (sky Layer, [strip layers], front index). World page 720 x 1560; the action is in rows 860..1560.

def harbour_morning(seed=31):
    p = pal(sky=[(0.0, '#BCD3DC'), (0.5, '#CFDDDA'), (0.8, '#EFE2C4'), (1.0, '#F7E4B4')], skypaper=(0.6, 0.3),
            sunhalo='#FBEBC0', sun='#F6CF78', water_top='#D6E2DC', water='#9DBACB', water_deep='#86A6BE',
            waterdark='#6F90AA', cloud='#F3EEE6', cloudhatch='#C9D3DC', far='#8FA3A8', far2='#7F949C',
            farhatch='#62787F', farlit='#B5C4C4', horizon_shore='#93A8AE')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    pl.sky_water(g0, PW, PH, 1070, 560, 26, clouds=[(170, 930, 170), (540, 990, 130), (660, 880, 70)],
                 moon=moon(600, 960, 18), stars=stars(70))
    gulls(g0, [(250, 1000, 12), (310, 975, 9), (420, 1030, 10)])
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 1110), p, seed + 1)
    pl.islands(g1, [(-14, 300, 46, p['far'], 0.8, None), (420, 734, 36, p['far2'], 0.5, None)])
    # lighthouse on the right island
    lx, ly = 640, -30
    piece(g1, [(lx - 9, ly), (lx - 6, ly - 58), (lx + 6, ly - 58), (lx + 9, ly)], '#FBF8F1', ['#D9D0BC'], rim=2.0,
          rimcol=p['ink'], gap=2.0, op=.5, seg=(3, 8), wash=0.1)
    piece(g1, rect(lx - 7.5, ly - 30, lx + 7.5, ly - 20), '#B8473A', ['#8E3226'], rim=0, gap=1.8, op=.6, seg=(2, 6))
    piece(g1, [(lx - 8, ly - 58), (lx, ly - 70), (lx + 8, ly - 58)], '#B8473A', ['#8E3226'], rim=1.6, rimcol=p['ink'],
          gap=1.8, op=.6, seg=(2, 6))
    glow(g1, lx, ly - 52, 22, 14, 0.7)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(0.75, 0, 1210), p, seed + 2)
    # pier on posts and four boathouses (sjøbu), red and ochre
    posts = [[(x, 250), (x + g2.r.uniform(-.6, .6), 300)] for x in range(14, 960, 46)]
    strokes(g2, posts, p['woodhatch'], width=5.0, op=0.95, tooth_lo=0.45)
    deck = [(-10, 242), (970, 236), (970, 254), (-10, 262)]
    piece(g2, deck, p['woodlit'], [p['woodhatch'], p['wood']], rim=2.6, gap=2.0, op=.6, angle=-1, seg=(8, 30), wash=0.15)
    houses = [(18, 150, 120, '#B8473A', '#8E3226'), (176, 120, 104, '#D9A441', '#A87A2A'),
              (318, 160, 126, '#B8473A', '#8E3226'), (510, 130, 108, '#E8DFC9', '#B9AE96'),
              (680, 150, 118, '#3E6B8A', '#2C4E66'), (850, 110, 98, '#B8473A', '#8E3226')]
    for x, w, h, c, hc in houses:
        boathouse(g2, x, 244, w, h, c, hc, '#4A4250')
    # fishing boat in front of the pier
    boat = [(420, 306), (450, 300), (640, 298), (676, 290), (650, 330), (446, 334)]
    piece(g2, boat, '#FBF8F1', [mix('#FBF8F1', p['ink'], .15)], rim=2.6, rimcol=p['ink'], gap=2.2, op=.55, seg=(5, 16),
          wash=0.1)
    strokes(g2, [[(436, 316), (662, 310)]], '#3E6B8A', width=3.0, op=.9, tooth_lo=.6)
    piece(g2, rect(540, 262, 596, 300), '#E8DFC9', ['#B9AE96'], rim=2.2, rimcol=p['ink'], gap=1.8, op=.5, seg=(3, 8))
    strokes(g2, [[(520, 300), (520, 200)], [(520, 210), (470, 296)]], p['ink'], width=1.6, op=.75)
    items = []
    for xa, xb, col in ((18, 950, '#B8473A'), (420, 676, '#3E6B8A'), (0, 960, p['woodhatch'])):
        for _ in range(40):
            yy = g2.r.uniform(300, 340)
            items.append((g2.r.uniform(xa, xb), yy, g2.r.uniform(4, 14), mix(col, p['water'], .35), 0.5))
    dashes(g2, items, width=1.6)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 70, '#C9B79A', '#A08A6A', '#E3D6BC', rows=170)
    # planks, a rope coil, a fish crate, two buoys
    strokes(g3, [[(x, 80), (x + 6, 170)] for x in range(30, 720, 58)], '#A08A6A', width=1.1, op=.5)
    for cx in (96, 600):
        ring = [(cx + math.cos(a) * 22, 112 + math.sin(a) * 9) for a in np.linspace(0, 2 * math.pi, 30, endpoint=False)]
        piece(g3, ring, '#D9C29A', ['#A8875A'], rim=2.0, gap=1.6, op=.6, angle=20, seg=(3, 8), wash=0.15)
    piece(g3, rect(470, 92, 548, 128), p['woodlit'], [p['woodhatch']], rim=2.4, gap=2.0, op=.6, angle=-4, seg=(5, 14))
    for bx, c in ((640, '#B8473A'), (668, '#F1EAD8')):
        piece(g3, blob(g3, bx, 104, 11, 13, n=12, jit=.05), c, [mix(c, p['ink'], .25)], rim=2.0, gap=1.6, op=.55, seg=(2, 6))
    plain_mug(g3, 190, 112, 16, '#3E6B8A')
    return sky, [s1, s2, s3], 2


def autumn_lake(seed=41):
    p = pal(sky=[(0.0, '#C9D2DE'), (0.55, '#DCD9D9'), (0.85, '#F1D8BE'), (1.0, '#F4CFA4')], skypaper=(0.58, 0.3),
            sunhalo='#F7DDB0', sun='#EFB45E', water_top='#E6D3C2', water='#A9B4C6', water_deep='#8E9CB6',
            waterdark='#76839F', cloud='#EFE6E0', cloudhatch='#CDBFC4', far='#9A8F84', far2='#8C8478',
            farhatch='#6E655C', farlit='#C2B39E', horizon_shore='#A09488',
            leaf='#E1A93F', leafhatch='#C0702E', leaflit='#F3D27A', grass='#B49A5E', grasshatch='#8E7740',
            grasslit='#D6C48A', spruce='#4C6656', sprucehatch='#34493E', boat='#E3CFC2', boatband='#3E6B8A')
    sky = Layer(PW, PH)
    pl.sky_water(G(sky, Xf(), p, seed), PW, PH, 1090, 210, 24, clouds=[(500, 950, 180), (150, 1000, 110)],
                 moon=moon(560, 930, 20), stars=stars(70))
    gulls(G(sky, Xf(), p, seed + 9), [(470, 1030, 8), (510, 1015, 6)])
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 1125), p, seed + 1)
    pl.islands(g1, [(-14, 420, 64, p['far'], 1.1, (300, 12)), (500, 734, 40, p['far2'], 0.7, None)])
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(1, 0, 1062), p, seed + 2)
    top = [(380, 410), (420, 352), (480, 320), (560, 300), (650, 290), (740, 282)]
    bottom = [(740, 420), (600, 424), (480, 420), (400, 418)]
    piece(g2, smooth(top + bottom, 5), p['grass'], [p['grasshatch'], p['grasslit']], rim=3.0, gap=2.6, op=.6, angle=-72,
          seg=(4, 11), wash=0.28)
    spruce(g2, 708, 300, 190, 86)
    birch(g2, 640, 300, 270, lean=-0.03, crown=1.15, trunk_w=11)
    birch(g2, 540, 312, 220, lean=0.04, crown=0.95, trunk_w=9)
    birch(g2, 455, 340, 170, lean=0.02, crown=0.8, trunk_w=8)
    bush(g2, 600, 318, 56, 22)
    # rowboat pulled up on the shore, and a red cabin far left
    boat = [(420, 402), (440, 398), (560, 396), (582, 392), (560, 418), (446, 420)]
    piece(g2, boat, p['boat'], [mix(p['boat'], p['ink'], .2)], rim=2.6, gap=2.2, op=.55, seg=(5, 16), wash=0.2)
    strokes(g2, [[(432, 407), (570, 404)]], p['boatband'], width=2.6, op=0.9, tooth_lo=0.6)
    for x0, x1 in ((0, 140),):
        piece(g2, smooth([(x0 - 10, 420), (x0 - 10, 360), (60, 344), (140, 352), (200, 380), (230, 420)], 5),
              p['grass'], [p['grasshatch'], p['grasslit']], rim=3.0, gap=2.6, op=.6, angle=-72, seg=(4, 11), wash=0.28)
    glow(g2, 76, 330, 60, 40, 0.4)
    cottage(g2, 30, 356, 92, 54)
    birch(g2, 160, 372, 150, lean=0.05, crown=0.7, trunk_w=7)
    # falling leaves over the water
    items = [(g2.r.uniform(160, 700), g2.r.uniform(120, 400), g2.r.uniform(3, 6),
              g2.r.choice([p['leaf'], p['leafhatch'], '#B8473A']), 0.85) for _ in range(40)]
    dashes(g2, items, width=2.6)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 68, '#B9A07A', '#8E7552', '#D7C49E', rows=170)
    for (fx, w_) in ((0.08, 70), (0.3, 40), (0.86, 82)):
        rock(g3, PW * fx, 126, w_, w_ * .46)
    items = [(g3.r.uniform(0, PW), g3.r.uniform(78, 160), g3.r.uniform(4, 7),
              g3.r.choice([p['leaf'], p['leafhatch'], '#B8473A', '#8E7740']), 0.9) for _ in range(120)]
    dashes(g3, items, width=3.0)
    # three mushrooms
    for mx, s in ((420, 1.0), (446, 0.7), (520, 0.85)):
        strokes(g3, [[(mx, 122), (mx, 108 - 4 * s)]], '#F1EAD8', width=5 * s, op=1, tooth_lo=.7)
        cap = [(mx - 11 * s, 108), (mx - 8 * s, 98 - 6 * s), (mx, 95 - 8 * s), (mx + 8 * s, 98 - 6 * s), (mx + 11 * s, 108)]
        piece(g3, smooth(cap, 4), '#A8633A', ['#7E4A2C'], rim=1.8, gap=1.6, op=.55, seg=(2, 6), wash=0.15)
    return sky, [s1, s2, s3], 2


def snowy_yard(seed=51):
    p = pal(sky=[(0.0, '#B9C3DA'), (0.6, '#CED3E2'), (0.9, '#E8DCE0'), (1.0, '#F2E1D6')], skypaper=(0.55, 0.3),
            grass='#F4F1EC', grasshatch='#B9BCD3', grasslit='#FFFFFF', spruce='#3F5F57', sprucehatch='#2F4A45')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1100)
    night_sky_extras(g0, 860, 1120, 560, 930, 20)
    snowflakes(g0, 160, 860, 1420)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 0), p, seed + 1)
    for x in range(10, 720, 34):
        spruce(g1, x + g1.r.uniform(-8, 8), 1150, g1.r.uniform(60, 110), 34, col='#8FA0B2', hcol='#6E7F96', rim=1.6)
    hills(g1, 1150, 18, '#EEF0F5', '#B9BCD3', '#FFFFFF', depth=120)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(1, 0, 1100), p, seed + 2)
    hills(g2, 340, 26, '#F6F4F0', '#BFC2D6', '#FFFFFF', depth=110, seed_phase=1.2)
    spruce(g2, 70, 330, 200, 96)
    spruce(g2, 150, 330, 140, 70)
    cottage(g2, 300, 320, 170, 96)
    # snow on the roof
    roof_snow = [(288, 230), (385, 166), (482, 230), (470, 236), (385, 178), (300, 236)]
    piece(g2, roof_snow, '#FFFFFF', ['#C9CCDF'], rim=2.4, rimcol=p['ink'], gap=2.2, op=.4, seg=(4, 12), wash=0.0)
    for wx in (300 + 170 * .13 + 15, 300 + 170 * .66 + 15):
        soft_glow(g2, wx, 255, 28, 22, p['window'], 0.45)
    spruce(g2, 640, 334, 220, 104)
    birch(g2, 560, 336, 150, lean=-0.04, crown=0.0001, trunk_w=8)
    # sled and a little snowman, a lantern by the door
    strokes(g2, [[(500, 336), (560, 336), (568, 328)], [(508, 336), (508, 326)], [(552, 336), (552, 326)]],
            '#8E3226', width=2.4, op=.9)
    piece(g2, rect(500, 320, 556, 327), '#B8473A', ['#8E3226'], rim=1.6, gap=1.6, op=.6, seg=(3, 8))
    for cx, cy, r in ((220, 330, 18), (220, 302, 13), (220, 282, 9)):
        piece(g2, blob(g2, cx, cy, r, r * .92, n=14, jit=.05), '#FFFFFF', ['#C9CCDF'], rim=2.0, rimcol=p['ink'],
              gap=2.0, op=.4, seg=(3, 8), wash=0.0)
    strokes(g2, [[(214, 280), (210, 280)], [(226, 280), (230, 280)]], p['ink'], width=2.2, op=.8)
    strokes(g2, [[(220, 284), (232, 286)]], '#E3A94E', width=2.4, op=.9)
    glow(g2, 385, 262, 110, 70, 0.3)
    lantern(g2, 395, 334, 18)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 70, '#F7F5F1', '#BFC2D6', '#FFFFFF', rows=170)
    # footprints and a picket fence at the sides
    fp = [(x + (8 if i % 2 else 0), 150 - i * 9) for i, x in enumerate(range(330, 440, 14))]
    dashes(g3, [(x, y, 5, '#A9ADC6', 0.8) for x, y in fp], width=3.2)
    for x0, x1 in ((0, 200), (540, 720)):
        strokes(g3, [[(x, 120), (x, 74)] for x in range(x0 + 10, x1, 22)], p['woodhatch'], width=4.0, op=.9)
        strokes(g3, [[(x0, 88), (x1, 86)], [(x0, 106), (x1, 104)]], p['wood'], width=3.0, op=.85)
        strokes(g3, [[(x, 74), (x + 8, 72)] for x in range(x0 + 6, x1, 22)], '#FFFFFF', width=4.0, op=.95, tooth_lo=.7)
    return sky, [s1, s2, s3], 2


def blueberry_forest(seed=61):
    p = pal(sky=[(0.0, '#D5E0D2'), (0.6, '#E4E6D2'), (1.0, '#F2E9C8')], skypaper=(0.6, 0.35),
            leaf='#8DAE70', leafhatch='#5F8752', leaflit='#CBD48E')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1200)
    # sun rays through the trees: pale long strokes
    if not NIGHT:
        strokes(g0, [[(420 + i * 30, 880), (300 + i * 50, 1400)] for i in range(5)], '#FBF3D6', width=10, op=0.35,
                tooth_lo=0.4)
    night_sky_extras(g0, 860, 1150, 200, 940, 18)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 0), p, seed + 1)
    for x in range(-10, 740, 46):
        spruce(g1, x + g1.r.uniform(-10, 10), 1250, g1.r.uniform(150, 230), 70, col='#9DB3A2', hcol='#7C9688',
               lit='#C2D0C0', rim=1.8)
    hills(g1, 1250, 14, '#B6C49E', '#93A57C', '#D6DEB8', depth=140)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(1, 0, 1000), p, seed + 2)
    for x, h, w in ((40, 330, 130), (200, 270, 100), (560, 300, 110), (690, 350, 140)):
        spruce(g2, x, 470, h, w)
    birch(g2, 440, 480, 260, lean=0.02, crown=0.85, trunk_w=9)
    # moss ground with a path
    ground = smooth([(-20, 560), (-20, 456), (160, 446), (360, 462), (560, 448), (740, 452), (740, 560)], 5)
    piece(g2, ground, '#93AE6E', ['#6C9056', '#C1CF8E'], rim=3.0, gap=2.6, op=.6, angle=-12, seg=(5, 14), wash=0.28)
    path = smooth([(300, 560), (330, 500), (356, 470), (380, 462), (392, 470), (400, 500), (420, 560)], 4)
    piece(g2, path, '#D9C6A4', ['#B49A7A'], rim=0, gap=2.6, op=.5, angle=-10, seg=(4, 12), wash=0.3)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 170), p, seed + 3)
    band(g3, 62, '#86A866', '#5F8752', '#B6CB86', rows=180)
    # blueberry bushes with berries, a basket, chanterelles
    for cx in (60, 170, 560, 680):
        bush(g3, cx, 112, 120, 50)
        items = [(cx + g3.r.uniform(-50, 50), g3.r.uniform(72, 108), 3.4, g3.r.choice(['#3E4A7A', '#525E92']), 1.0)
                 for _ in range(26)]
        dashes(g3, items, width=4.0, tooth_lo=0.6)
    bx = 360
    piece(g3, [(bx - 44, 96), (bx + 44, 96), (bx + 36, 140), (bx - 36, 140)], '#C99A5C', ['#9A6E3C', '#E2C08A'],
          rim=2.4, gap=2.0, op=.6, angle=-60, seg=(3, 8), wash=0.2, cross=(30, 2.6, 1.0, .5, '#7A5236'))
    strokes(g3, [[(bx - 40, 98), (bx - 30, 58), (bx, 48), (bx + 30, 58), (bx + 40, 98)]], '#9A6E3C', width=3.0, op=.9)
    dashes(g3, [(bx - 34 + g3.r.uniform(0, 60), g3.r.uniform(88, 96), 4, '#3E4A7A', 1.0) for _ in range(30)], width=4.4)
    for mx in (460, 476, 494):
        cap = [(mx - 8, 124), (mx - 6, 114), (mx, 111), (mx + 6, 114), (mx + 8, 124), (mx + 2, 134), (mx - 2, 134)]
        piece(g3, smooth(cap, 3), '#E8A73A', ['#C07A22'], rim=1.6, gap=1.4, op=.55, seg=(2, 5), wash=0.15)
    return sky, [s1, s2, s3], 2


def rainy_window(seed=71):
    """Indoor, spring rain: the wall and the view are the sky; the frame, sill and tulips stand up."""
    p = pal(leaf='#8DAE70', leafhatch='#5F8752', leaflit='#CBD48E')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    # wallpaper: warm sage with a faint sprig print, then the window view in grey blue rain
    sky_field(g0, [(0.0, '#D8DCC4'), (1.0, '#D2D8BC')], paper_top=0.45, paper_low=0.35)
    sprigs = []
    for row, y in enumerate(range(40, PH, 70)):
        for x in range(20 + (35 if row % 2 else 0), PW, 70):
            sprigs.append([(x, y + 8), (x + 2, y - 6)])
            sprigs.append([(x + 1, y), (x + 7, y - 4)])
    strokes(g0, sprigs, '#A9B890', width=1.2, op=0.45)
    glow(g0, 620, 1300, 220, 200, 0.35)
    X0, Y0, X1, Y1 = 130, 960, 590, 1320
    view = Layer(PW, PH)
    gv = G(view, Xf(), p, seed + 5)
    sky_field(gv, sky_stops([(0.0, '#AEB9C8'), (0.6, '#BCC6CF'), (1.0, '#C9D1C8')]), paper_top=0.3, paper_low=0.25)
    hills(gv, 1240, 24, '#9DB09A', '#7C927C', '#BCCBB4', depth=200)
    for x in (180, 260, 480, 550):
        spruce(gv, x, 1240, 100, 42, col='#7F9A8C', hcol='#627E70', rim=1.4)
    birch(gv, 380, 1270, 190, crown=0.75)
    strokes(gv, [[(x, y), (x - 6, y + 34)] for x, y in
                 ((gv.r.uniform(X0, X1), gv.r.uniform(Y0, Y1)) for _ in range(260))], '#E8EEF2', width=1.2, op=0.8)
    # copy the view into the window opening of the wall
    S = pl.SS
    sky.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S] = view.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S]
    # raindrops on the glass: short white strokes with dark undersides
    drops = [(g0.r.uniform(X0 + 8, X1 - 8), g0.r.uniform(Y0 + 8, Y1 - 8)) for _ in range(90)]
    strokes(g0, [[(x, y), (x + .4, y + g0.r.uniform(3, 12))] for x, y in drops], '#FFFFFF', width=2.4, op=0.85,
            tooth_lo=0.6)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    F = 18
    frame = [(rect(X0 - F, Y0 - F, X1 + F, Y1 + F), 'add'), (rect(X0, Y0, X1, Y1), 'sub')]
    piece(g1, frame, '#F4F0E6', ['#D9D0BC', '#FFFFFF'], rim=2.6, rimcol=p['ink'], gap=2.6, op=.45, angle=-80,
          seg=(6, 20), wash=0.05)
    mx, my = (X0 + X1) / 2, (Y0 + Y1) / 2 - 30
    piece(g1, rect(mx - 6, Y0, mx + 6, Y1), '#F4F0E6', ['#D9D0BC'], rim=1.8, rimcol=p['ink'], gap=2.2, op=.45, seg=(5, 14))
    piece(g1, rect(X0, my - 6, X1, my + 6), '#F4F0E6', ['#D9D0BC'], rim=1.8, rimcol=p['ink'], gap=2.2, op=.45, seg=(5, 14))
    # curtains, gathered, in a small check
    for cx, side in ((X0 - 30, -1), (X1 + 30, 1)):
        cur = smooth([(cx - 46, Y0 - 50), (cx + 46, Y0 - 50), (cx + 30 * -side + 10, my + 40), (cx + 50 * side, Y1 + 60),
                      (cx - 50 * side, Y1 + 60), (cx - 20 * side, my + 60)], 5)
        piece(g1, cur, '#E3B7A8', ['#C98C7C', '#F4D8CC'], rim=2.6, gap=3.0, op=.55, angle=-85, seg=(10, 40), wash=0.25,
              cross=(5, 6.0, 1.2, .45, '#B86E62'))
    strokes(g1, [[(X0 - 90, Y0 - 52), (X1 + 90, Y0 - 52)]], p['woodhatch'], width=5, op=.9)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    # sill, three tulip pots, a mug
    sill = rect(X0 - 50, Y1 + 18, X1 + 50, Y1 + 46)
    piece(g2, sill, '#F4F0E6', ['#D9D0BC', '#FFFFFF'], rim=2.6, rimcol=p['ink'], gap=2.4, op=.45, angle=-2, seg=(8, 30))
    for px, c in ((170, '#D9707A'), (300, '#F4DE78'), (520, '#B8473A')):
        stems = [[(px + dx, Y1 + 2), (px + dx * 1.6, Y1 - 56 - abs(dx) * 2)] for dx in (-8, 0, 8)]
        strokes(g2, stems, '#5F8752', width=2.4, op=.9)
        for dx in (-8, 0, 8):
            tx, ty = px + dx * 1.6, Y1 - 56 - abs(dx) * 2
            piece(g2, smooth([(tx - 8, ty), (tx - 7, ty - 16), (tx - 2, ty - 10), (tx, ty - 18), (tx + 2, ty - 10),
                               (tx + 7, ty - 16), (tx + 8, ty), (tx, ty + 6)], 3), c, [mix(c, p['ink'], .25)],
                  rim=1.8, gap=1.6, op=.55, seg=(2, 6), wash=0.2)
        for side in (-1, 1):
            piece(g2, [(px, Y1 - 4), (px + side * 22, Y1 - 46), (px + side * 6, Y1 - 10)], p['leaf'], [p['leafhatch']],
                  rim=1.4, gap=1.8, op=.55, seg=(3, 8), wash=0.2)
        pot = [(px - 22, Y1 - 6), (px + 22, Y1 - 6), (px + 17, Y1 + 18), (px - 17, Y1 + 18)]
        piece(g2, pot, '#C8784E', ['#A0583A', '#E0A07A'], rim=2.2, gap=2.0, op=.55, angle=-70, seg=(3, 8), wash=0.2)
    plain_mug(g2, 400, Y1 + 18, 26, '#3E6B8A')
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    # a wooden bench edge with a knitted cushion and books
    piece(g3, rect(-12, 80, PW + 12, 170), '#B48A5E', ['#8A6440', '#D2AE84'], rim=3.0, gap=2.6, op=.55, angle=-3,
          seg=(10, 40), wash=0.2)
    for i, (w_, c) in enumerate(((150, '#7E8FB4'), (130, '#C9A44A'), (110, '#B8473A'))):
        y = 78 - i * 16
        piece(g3, rect(40 + i * 8, y - 16, 40 + i * 8 + w_, y), c, [mix(c, p['ink'], .25)], rim=2.2, gap=2.0, op=.55,
              seg=(5, 16))
    piece(g3, blob(g3, 600, 66, 80, 30, n=14, jit=.06, flat_bottom=84), '#D9B4C8',
          ['#B68AA4', '#EED6E2'], rim=2.6, gap=3.0, op=.55, angle=60, seg=(3, 8), wash=0.25, cross=(-60, 3.0, 1.2, .5, '#9A6E88'))
    return sky, [s1, s2, s3], 2


def kitchen_table(seed=81):
    """Indoor: the kitchen wall with a plate rail and a sunny window; table, kettle, bread, jug of flowers, mugs."""
    p = pal()
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, [(0.0, '#F1E2C4'), (1.0, '#EBD9B6')], paper_top=0.5, paper_low=0.35)
    # tongue and groove boards in the lower wall
    strokes(g0, [[(x, 1250), (x + g0.r.uniform(-1, 1), PH)] for x in range(0, PW, 26)], '#CDB48A', width=1.2, op=.6)
    piece(g0, rect(-10, 1230, PW + 10, 1256), '#E0C79A', ['#C2A472'], rim=0, gap=2.4, op=.5, angle=-2, seg=(8, 30))
    X0, Y0, X1, Y1 = 250, 940, 470, 1180
    view = Layer(PW, PH)
    gv = G(view, Xf(), p, seed + 5)
    sky_field(gv, sky_stops([(0.0, '#BFD6E2'), (1.0, '#E3ECD8')]), paper_top=0.35, paper_low=0.3)
    night_sky_extras(gv, 940, 1080, 430, 990, 12, n=20)
    hills(gv, 1140, 30, '#A9C484', '#86A86A', '#CFDDA2', depth=200)
    birch(gv, 310, 1160, 160, crown=0.6)
    cottage(gv, 390, 1135, 56, 32)
    S = pl.SS
    sky.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S] = view.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S]
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    F = 16
    piece(g1, [(rect(X0 - F, Y0 - F, X1 + F, Y1 + F), 'add'), (rect(X0, Y0, X1, Y1), 'sub')], '#7E9C8A',
          ['#5E7C6A', '#A4BCAA'], rim=2.6, rimcol=p['ink'], gap=2.4, op=.5, angle=-80, seg=(6, 20), wash=0.1)
    piece(g1, rect((X0 + X1) / 2 - 5, Y0, (X0 + X1) / 2 + 5, Y1), '#7E9C8A', ['#5E7C6A'], rim=1.6, rimcol=p['ink'],
          gap=2.0, op=.5, seg=(5, 14))
    # gingham half curtain
    cur = rect(X0 - 8, Y0 + 150, X1 + 8, Y1 + 6)
    piece(g1, wob(g1, cur, 1.0), '#E9B0A6', ['#D98E82', '#F4D2CA'], rim=2.4, gap=3.0, op=.5, angle=-85, seg=(8, 24),
          wash=0.35)
    strokes(g1, [[(x, Y0 + 152), (x, Y1 + 4)] for x in range(X0, X1 + 8, 18)], '#C96E62', width=2.2, op=.5)
    # plate rail on the left with three plates, a clock on the right
    strokes(g1, [[(20, 1060), (180, 1060)]], p['woodhatch'], width=6, op=.95)
    for i, c in enumerate(('#7E8FB4', '#E3B7A8', '#C9A44A')):
        cx = 50 + i * 52
        ring = [(cx + math.cos(a) * 22, 1034 + math.sin(a) * 22) for a in np.linspace(0, 2 * math.pi, 30, endpoint=False)]
        piece(g1, ring, '#FBF8F1', [c], rim=2.0, rimcol=p['ink'], gap=3.0, op=.4, seg=(3, 8), wash=0.0)
        inner = [(cx + math.cos(a) * 12, 1034 + math.sin(a) * 12) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
        piece(g1, inner, c, [mix(c, p['ink'], .2)], rim=0, gap=2.0, op=.45, seg=(2, 6), wash=0.2)
    ring = [(610 + math.cos(a) * 34, 1030 + math.sin(a) * 34) for a in np.linspace(0, 2 * math.pi, 32, endpoint=False)]
    piece(g1, ring, '#FBF8F1', ['#D9D0BC'], rim=3.0, rimcol=p['ink'], gap=3.0, op=.4, seg=(3, 8), wash=0.0)
    strokes(g1, [[(610, 1030), (610, 1006)], [(610, 1030), (626, 1038)]], p['ink'], width=2.2, op=.85)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    TY = 1400
    glow(g2, 360, TY - 40, 260, 120, 0.3)
    # table top
    piece(g2, [(-20, TY), (PW + 20, TY), (PW + 20, TY + 90), (-20, TY + 90)], '#C99A6A', ['#A0744A', '#E2BE8E'],
          rim=3.0, gap=2.6, op=.55, angle=-3, seg=(12, 50), wash=0.2)
    # kettle
    kx = 120
    body = smooth([(kx - 50, TY + 6), (kx - 56, TY - 40), (kx - 30, TY - 82), (kx + 30, TY - 82), (kx + 56, TY - 40),
                   (kx + 50, TY + 6)], 4)
    piece(g2, body, '#B8473A', ['#8E3226', '#D9776A'], rim=2.8, gap=2.4, op=.55, angle=-30, seg=(4, 12), wash=0.2,
          cross=(30, 3.0, 1.1, .45, '#7A2A20'))
    strokes(g2, [[(kx - 34, TY - 88), (kx - 20, TY - 118), (kx + 20, TY - 118), (kx + 34, TY - 88)]], p['ink'],
            width=3.0, op=.8)
    strokes(g2, [[(kx + 54, TY - 30), (kx + 86, TY - 58), (kx + 96, TY - 62)]], '#B8473A', width=9, op=1, tooth_lo=.7)
    # bread on a board
    piece(g2, rect(210, TY - 8, 340, TY + 6), '#D2AE84', ['#A0744A'], rim=2.2, gap=2.0, op=.55, seg=(6, 20))
    loaf = smooth([(222, TY - 8), (226, TY - 40), (270, TY - 56), (318, TY - 44), (330, TY - 8)], 4)
    piece(g2, loaf, '#D9A45E', ['#B07A3A', '#ECC88A'], rim=2.4, gap=2.4, op=.55, angle=-40, seg=(4, 10), wash=0.2)
    strokes(g2, [[(250 + i * 22, TY - 46), (262 + i * 22, TY - 30)] for i in range(3)], '#8E5A2A', width=1.6, op=.8)
    # jug of flowers
    jx = 450
    jug = smooth([(jx - 30, TY + 4), (jx - 36, TY - 40), (jx - 24, TY - 76), (jx + 24, TY - 76), (jx + 36, TY - 40),
                  (jx + 30, TY + 4)], 4)
    stems = [[(jx + dx, TY - 70), (jx + dx * 3, TY - 150 - abs(dx) * 2)] for dx in (-12, -6, 0, 6, 12)]
    strokes(g2, stems, '#5F8752', width=2.0, op=.9)
    for dx in (-12, -6, 0, 6, 12):
        flowers(g2, jx + dx * 3 - 4, jx + dx * 3 + 4, TY - 160 - abs(dx) * 2, TY - 146 - abs(dx) * 2, 3,
                ['#FBF8F1', '#F4DE78', '#B9A3D9', '#D9707A'], '#5F8752')
    piece(g2, jug, '#7E8FB4', ['#5E6E98', '#A8B6D4'], rim=2.6, gap=2.2, op=.55, angle=-30, seg=(4, 10), wash=0.2)
    # two plain mugs
    plain_mug(g2, 560, TY + 2, 34, '#3E6B8A')
    plain_mug(g2, 630, TY + 2, 30, '#D9A441')
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    # the table cloth edge hanging over the front, in a check
    cloth = [(-12, 64)] + [(x, 64 + (6 if (x // 60) % 2 else 0)) for x in range(0, PW + 60, 60)] + [(PW + 12, 170), (-12, 170)]
    piece(g3, wob(g3, cloth, 1.0), '#C9D3E6', ['#A8B6D4', '#E3E9F2'], rim=3.0, gap=3.0, op=.5, angle=-10, seg=(10, 40),
          wash=0.35)
    strokes(g3, [[(x, 70), (x + 2, 170)] for x in range(0, PW, 30)], '#7E8FB4', width=2.4, op=.45)
    scallops = []
    for x in range(-12, PW + 24, 24):
        scallops.append([(x, 86), (x + 12, 94), (x + 24, 86)])
    strokes(g3, scallops, '#5E6E98', width=1.4, op=.7)
    return sky, [s1, s2, s3], 2


def house(g, x, base, w, h, col, hcol, roof, windows=2):
    """A plain wooden house front with white trim and lit windows at night."""
    p = g.p
    wall = wob(g, rect(x, base - h, x + w, base), 0.5)
    piece(g, wall, col, [hcol, mix(col, '#FFFFFF', .2)], rim=3.0, gap=2.4, op=.6, angle=-82, seg=(6, 16), wash=0.2,
          cross=(-20, 3.0, 1.1, 0.35, mix(hcol, p['ink'], .3)))
    strokes(g, [[(x + i, base - h + 3), (x + i, base - 2)] for i in np.arange(7, w - 3, 7)], hcol, width=0.9, op=.4)
    rh = h * .5
    piece(g, wob(g, [(x - w * .06, base - h + 2), (x + w * .5, base - h - rh), (x + w * 1.06, base - h + 2)], .5), roof,
          [mix(roof, '#FFFFFF', .2), mix(roof, p['ink'], .3)], rim=3.0, gap=2.4, op=.6, angle=-30, seg=(5, 18), wash=0.2)
    ww = w * .16
    for k in range(windows):
        wx = x + w * (0.18 + 0.5 * k / max(1, windows - 1)) if windows > 1 else x + w * .42
        wy = base - h * .72
        glow(g, wx + ww / 2, wy + ww / 2, ww * 1.6, ww * 1.4, 0.45)
        piece(g, rect(wx, wy, wx + ww, wy + ww), p['window'], [p['windowdark']], rim=2.2, rimcol=p['trim'], gap=2.0,
              op=.5, seg=(3, 7), wash=0.2)
        strokes(g, [[(wx + ww / 2, wy), (wx + ww / 2, wy + ww)], [(wx, wy + ww / 2), (wx + ww, wy + ww / 2)]], p['trim'],
                width=1.2, op=.9, tooth_lo=.6)


def summer_verandah(seed=91):
    """Summer afternoon: a yellow house with a white verandah, a laundry line, strawberries."""
    p = pal(sky=[(0.0, '#BFD8E6'), (0.7, '#D9E6E4'), (1.0, '#EEF0D8')], skypaper=(0.6, 0.3))
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1200)
    night_sky_extras(g0, 860, 1120, 600, 930, 18)
    for cx, cy, cw in ((180, 930, 160), (520, 990, 120)):
        cloud(g0, cx, cy, cw)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    hills(g1, 1230, 30, '#A9C484', '#86A86A', '#CFDDA2', depth=200)
    for x in (80, 640, 700):
        birch(g1, x, 1250, 170, crown=0.7)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    house(g2, 330, 1420, 300, 190, '#E8C766', '#C49A3A', '#8E3226', windows=2)
    # verandah: floor, posts, railing with balusters
    piece(g2, rect(300, 1404, 660, 1424), '#F4F0E6', ['#D9D0BC'], rim=2.4, rimcol=p['ink'], gap=2.2, op=.45, seg=(8, 24))
    strokes(g2, [[(x, 1406), (x, 1300)] for x in (310, 420, 540, 650)], '#F4F0E6', width=7, op=1, tooth_lo=.8)
    strokes(g2, [[(x, 1406), (x, 1300)] for x in (310, 420, 540, 650)], '#B9AE96', width=1.2, op=.6)
    strokes(g2, [[(300, 1362), (660, 1362)], [(300, 1300), (660, 1300)]], '#F4F0E6', width=6, op=1, tooth_lo=.8)
    strokes(g2, [[(x, 1364), (x, 1404)] for x in range(318, 650, 14)], '#F4F0E6', width=3, op=.95, tooth_lo=.7)
    strokes(g2, [[(x, 1364), (x, 1404)] for x in range(318, 650, 14)], '#B9AE96', width=.8, op=.5)
    # strawberries in a bowl on the rail
    piece(g2, [(470, 1352), (520, 1352), (512, 1362), (478, 1362)], '#F4F0E6', ['#7E8FB4'], rim=1.8, rimcol=p['ink'],
          gap=2.0, op=.5, seg=(3, 8))
    dashes(g2, [(474 + g2.r.uniform(0, 38), g2.r.uniform(1344, 1352), 4, '#C8443A', 1.0) for _ in range(14)], width=4.2)
    # laundry line with sheets between two poles on the left
    strokes(g2, [[(40, 1440), (40, 1290)], [(270, 1440), (270, 1290)]], p['woodhatch'], width=4, op=.95)
    strokes(g2, [[(40, 1296), (155, 1306), (270, 1296)]], p['ink'], width=1.2, op=.7)
    for x0, w_, c in ((60, 52, '#FBF8F1'), (124, 40, '#E3B7A8'), (178, 60, '#C9D3E6')):
        y0 = 1300 + (x0 - 40) * 0.02
        piece(g2, wob(g2, [(x0, y0), (x0 + w_, y0 + 1), (x0 + w_ - 2, y0 + 64), (x0 + 3, y0 + 70)], 1.0), c,
              [mix(c, p['ink'], .15)], rim=2.0, rimcol=p['ink'], gap=3.0, op=.4, angle=-85, seg=(6, 20), wash=0.1)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 70, '#93B171', '#6C9056', '#C1CF8E', rows=170)
    flowers(g3, 10, 700, 84, 150, 40, ['#FBF8F1', '#F4DE78'], '#5F8752')
    # a watering can
    can = [(560, 130), (612, 130), (608, 92), (566, 92)]
    piece(g3, can, '#7E9C8A', ['#5E7C6A'], rim=2.4, gap=2.0, op=.55, seg=(3, 8), wash=0.2)
    strokes(g3, [[(610, 112), (646, 86)]], '#7E9C8A', width=5, op=1, tooth_lo=.7)
    strokes(g3, [[(570, 92), (588, 72), (604, 92)]], '#5E7C6A', width=3, op=.9)
    return sky, [s1, s2, s3], 2


def bookshop_window(seed=101):
    """Winter evening street: a small bookshop front with a warm window, an awning, snow."""
    p = pal(sky=[(0.0, '#A9B4CE'), (0.7, '#C4C6DA'), (1.0, '#E2D2CE')], skypaper=(0.5, 0.3))
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1100)
    night_sky_extras(g0, 860, 980, 120, 920, 16, n=40)
    # the shop front fills the wall: dark green boards
    piece(g0, rect(-10, 990, PW + 10, PH), '#4E6E5E', ['#3E5A4C', '#6A8A78'], rim=0, gap=2.6, op=.55, angle=-85,
          seg=(10, 40), wash=0.15)
    strokes(g0, [[(x, 990), (x, PH)] for x in range(0, PW, 24)], '#36503F', width=1.2, op=.5)
    X0, Y0, X1, Y1 = 150, 1130, 570, 1390
    view = Layer(PW, PH)
    gv = G(view, Xf(), p, seed + 5)
    sky_field(gv, [(0.0, '#F4DDB0'), (1.0, '#EEC890')], paper_top=0.3, paper_low=0.3, strokes_on=False)
    glow(gv, 360, 1220, 240, 160, 0.4)
    for row, y in enumerate((1200, 1290, 1380)):
        strokes(gv, [[(X0, y), (X1, y)]], '#8A6440', width=5, op=.95)
        x = X0 + 6
        while x < X1 - 12:
            bw = gv.r.uniform(9, 18)
            bh = gv.r.uniform(48, 72)
            c = gv.r.choice(['#B8473A', '#3E6B8A', '#D9A441', '#7E9C8A', '#8C88B5', '#E3B7A8'])
            piece(gv, rect(x, y - bh, x + bw, y - 2), c, [mix(c, p['ink'], .25)], rim=0, gap=2.0, op=.5, angle=-85,
                  seg=(3, 10), wash=0.15)
            x += bw + 1.5
    S = pl.SS
    sky.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S] = view.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S]
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    F = 16
    piece(g1, [(rect(X0 - F, Y0 - F, X1 + F, Y1 + F), 'add'), (rect(X0, Y0, X1, Y1), 'sub')], '#F4F0E6',
          ['#D9D0BC'], rim=2.6, rimcol=p['ink'], gap=2.4, op=.45, angle=-80, seg=(6, 20), wash=0.05)
    # striped awning and a blank sign board
    aw = [(X0 - 40, 1070), (X1 + 40, 1070), (X1 + 60, 1110), (X0 - 60, 1110)]
    piece(g1, aw, '#F4F0E6', ['#D9D0BC'], rim=2.6, rimcol=p['ink'], gap=3.0, op=.4, seg=(6, 20), wash=0.05)
    for i, x in enumerate(range(X0 - 40, X1 + 40, 36)):
        if i % 2 == 0:
            piece(g1, [(x, 1070), (x + 36, 1070), (x + 38, 1110), (x - 2, 1110)], '#B8473A', ['#8E3226'], rim=0, gap=2.2,
                  op=.6, angle=-85, seg=(4, 10), wash=0.2)
    piece(g1, rect(250, 1010, 470, 1054), '#E8DFC9', ['#B9AE96'], rim=2.4, rimcol=p['ink'], gap=2.4, op=.45, seg=(6, 20))
    piece(g1, blob(g1, 360, 1032, 14, 10), '#3E6B8A', ['#2C4E66'], rim=0, gap=1.8, op=.55, seg=(2, 6))
    # snow on the awning edge and the sill
    piece(g1, wob(g1, [(X0 - 62, 1106), (X1 + 62, 1106), (X1 + 58, 1116), (X0 - 58, 1118)], 1.5), '#FFFFFF', ['#C9CCDF'],
          rim=2.0, rimcol=p['ink'], gap=2.0, op=.35, seg=(4, 12), wash=0.0)
    # a wall lamp on the right
    lantern(g1, 640, 1170, 26)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    for x, n_ in ((190, 5), (470, 4)):
        for k in range(n_):
            c = g2.r.choice(['#B8473A', '#3E6B8A', '#D9A441', '#7E9C8A'])
            piece(g2, rect(x - 3 * k, 1380 - 12 * (k + 1), x + 70 - 3 * k, 1380 - 12 * k), c, [mix(c, p['ink'], .25)],
                  rim=1.8, gap=2.0, op=.55, seg=(5, 14), wash=0.2)
    plain_mug(g2, 330, 1384, 26, '#D9A441')
    piece(g2, rect(X0 - 30, 1394, X1 + 30, 1410), '#F4F0E6', ['#D9D0BC'], rim=2.4, rimcol=p['ink'], gap=2.2, op=.45,
          seg=(8, 24))
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 72, '#F6F4F0', '#BFC2D6', '#FFFFFF', rows=170)
    fp = [(x + (8 if i % 2 else 0), 150 - i * 7) for i, x in enumerate(range(80, 300, 16))]
    dashes(g3, [(x, y, 5, '#A9ADC6', 0.8) for x, y in fp], width=3.2)
    snowflakes(g3, 30, 0, 60)
    return sky, [s1, s2, s3], 2


def foggy_skerries(seed=111):
    """Autumn dawn in fog: grey islands fading into mist, a small boat, a bell buoy."""
    p = pal(sky=[(0.0, '#D6D8DC'), (0.7, '#E2E0DC'), (1.0, '#ECE4D8')], skypaper=(0.6, 0.45), sunhalo='#F1E6D2',
            sun='#F2DDB4', water_top='#E0DED8', water='#C2C8CC', water_deep='#AEB6BC', waterdark='#98A2AA',
            cloud='#EEECEA', cloudhatch='#D2D2D4', far='#C6C8CA', far2='#B4B8BC', farhatch='#A2A8AE', farlit='#DADCDC',
            horizon_shore='#C2C4C6', boat='#E3CFC2', boatband='#B8473A')
    sky = Layer(PW, PH)
    pl.sky_water(G(sky, Xf(), p, seed), PW, PH, 1080, 470, 20, clouds=[(200, 960, 220), (560, 1010, 180)],
                 moon=moon(470, 950, 16), stars=stars(30))
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 1110), p, seed + 1)
    pl.islands(g1, [(-14, 260, 40, '#C9CBCD', 0.8, None), (380, 734, 30, '#BFC2C6', 0.6, None)])
    pl.islands(G(s1, Xf(1, 0, 1150), p, seed + 4), [(150, 480, 52, '#A9AEB4', 1.0, (300, 11))])
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    # granite skerry on the right with a little cairn
    rock(g2, 600, 1420, 260, 90, col='#9C9690')
    rock(g2, 470, 1426, 120, 40, col='#AAA49C')
    for k, (w_, h_) in enumerate(((26, 12), (20, 10), (14, 8))):
        piece(g2, blob(g2, 610, 1340 - k * 10, w_ / 2, h_ / 2, n=10, jit=.1), '#B8B0A6', ['#8F877E'], rim=1.6, gap=1.6,
              op=.55, seg=(2, 6))
    # the boat with one rower-less pair of oars, and a bell buoy
    boat = [(120, 1400), (140, 1394), (250, 1392), (270, 1388), (252, 1416), (146, 1418)]
    piece(g2, boat, p['boat'], [mix(p['boat'], p['ink'], .2)], rim=2.6, gap=2.2, op=.55, seg=(5, 16), wash=0.2)
    strokes(g2, [[(130, 1404), (262, 1401)]], p['boatband'], width=2.6, op=.9, tooth_lo=.6)
    strokes(g2, [[(170, 1396), (120, 1428)], [(220, 1395), (276, 1426)]], p['woodhatch'], width=2.2, op=.85)
    piece(g2, [(372, 1410), (392, 1410), (388, 1370), (376, 1370)], '#B8473A', ['#8E3226'], rim=2.0, gap=1.8, op=.55,
          seg=(3, 8))
    strokes(g2, [[(382, 1370), (382, 1352)]], p['ink'], width=2, op=.8)
    glow(g2, 382, 1350, 18, 14, 0.6)
    items = [(g2.r.uniform(100, 720), g2.r.uniform(1420, 1450), g2.r.uniform(6, 18), '#A9AEB4', 0.4) for _ in range(40)]
    dashes(g2, items, width=1.6)
    # a band of mist over everything low
    soft_glow(g2, 360, 1300, 420, 40, '#F2F0EC', 0.55)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 72, '#B3ADA6', '#8F877E', '#D2CCC4', rows=170)
    dashes(g3, [(g3.r.uniform(0, PW), g3.r.uniform(84, 160), g3.r.uniform(3, 7), g3.r.choice(['#C9B86A', '#9FB08A']), .8)
                for _ in range(60)], width=3.0)
    return sky, [s1, s2, s3], 2


def wood_anemones(seed=121):
    """Spring morning in a birch grove: white wood anemones and the first green."""
    p = pal(sky=[(0.0, '#CFE0E6'), (0.7, '#E3ECDF'), (1.0, '#F1F0D8')], skypaper=(0.6, 0.35),
            leaf='#B6D08A', leafhatch='#8EAE62', leaflit='#DCE8AE')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1200)
    night_sky_extras(g0, 860, 1100, 160, 930, 18)
    cloud(g0, 520, 950, 150)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    for x in range(20, 720, 60):
        birch(g1, x + g1.r.uniform(-10, 10), 1240, g1.r.uniform(150, 210), crown=0.55, trunk_w=6)
    hills(g1, 1240, 10, '#C7D9A4', '#A4BC80', '#E0EAC0', depth=160)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    for x, h, cr in ((70, 330, 0.9), (250, 280, 0.8), (520, 310, 0.85), (680, 350, 0.95)):
        birch(g2, x, 1440, h, crown=cr, trunk_w=10)
    ground = smooth([(-20, 1560), (-20, 1430), (200, 1420), (420, 1436), (740, 1424), (740, 1560)], 5)
    piece(g2, ground, '#A9C484', ['#86A86A', '#CFDDA2'], rim=3.0, gap=2.6, op=.6, angle=-12, seg=(5, 14), wash=0.28)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 170), p, seed + 3)
    band(g3, 64, '#9DBC72', '#77985A', '#C6D89A', rows=180)
    # anemones: white six-petal stars with yellow hearts
    for _ in range(46):
        x, y = g3.r.uniform(6, PW - 6), g3.r.uniform(74, 150)
        r = g3.r.uniform(4.5, 7)
        strokes(g3, [[(x, y), (x + .5, y + r * 2.6)]], '#5F8752', width=1.1, op=.85)
        petals = []
        for k in range(6):
            a = k * math.pi / 3 + g3.r.uniform(-.2, .2)
            petals.append((blob(g3, x + math.cos(a) * r * .7, y + math.sin(a) * r * .7, r * .55, r * .4, n=8, jit=.1), 'add'))
        piece(g3, petals, '#FBF8F1', ['#E6E2EE'], rim=1.2, rimcol=p['ink'], gap=1.6, op=.3, seg=(1, 4), wash=0.0)
        piece(g3, blob(g3, x, y, r * .28, r * .28, n=8), '#E8C94A', ['#C9A42A'], rim=0, gap=1.4, op=.5, seg=(1, 3))
    return sky, [s1, s2, s3], 2


def apple_harvest(seed=131):
    """Autumn noon in an old garden: an apple tree, a ladder, baskets, a wheelbarrow."""
    p = pal(sky=[(0.0, '#C6D6E2'), (0.7, '#E2E2D6'), (1.0, '#F2E2C2')], skypaper=(0.6, 0.3),
            leaf='#7FA060', leafhatch='#5A7E46', leaflit='#B8C47E')
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], hz=1200)
    night_sky_extras(g0, 860, 1100, 600, 920, 18)
    cloud(g0, 160, 940, 140)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    hills(g1, 1250, 24, '#C9B46E', '#A8924E', '#E2D296', depth=200)
    house(g1, 560, 1250, 110, 70, '#B8473A', '#8E3226', '#4A4250', windows=1)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    # trunk and a big round crown with red apples
    strokes(g2, [[(260, 1440), (250, 1330), (230, 1260)], [(250, 1330), (300, 1270)]], '#7A5236', width=16, op=1,
            tooth_lo=.6)
    crown = [(blob(g2, 250 + dx, 1170 + dy, rx, rx * .8, n=12, jit=.15), 'add') for dx, dy, rx in
             ((-90, 20, 80), (0, -20, 100), (90, 20, 80), (-40, 60, 70), (50, 60, 70))]
    piece(g2, crown, p['leaf'], [p['leafhatch'], p['leaflit']], rim=3.0, gap=2.4, op=.6, angle=-35, seg=(3, 9), wash=0.25,
          cross=(40, 3.0, 1.2, .5, mix(p['leafhatch'], p['ink'], .3)))
    for _ in range(26):
        ax, ay = 250 + g2.r.uniform(-150, 150), 1170 + g2.r.uniform(-90, 100)
        if ((ax - 250) / 170) ** 2 + ((ay - 1180) / 120) ** 2 < 1:
            piece(g2, blob(g2, ax, ay, 8, 8, n=10, jit=.06), '#C8443A', ['#9A2E26', '#E8806E'], rim=1.4, gap=1.6, op=.55,
                  seg=(2, 5), wash=0.2)
    # ladder leaning in the crown
    strokes(g2, [[(380, 1444), (330, 1160)], [(410, 1444), (360, 1160)]], p['wood'], width=4, op=1, tooth_lo=.6)
    strokes(g2, [[(380 - k * 5, 1430 - k * 28), (410 - k * 5, 1430 - k * 28)] for k in range(10)], p['woodhatch'],
            width=3, op=.95)
    # baskets with apples
    for bx in (470, 560):
        piece(g2, [(bx - 34, 1406), (bx + 34, 1406), (bx + 28, 1444), (bx - 28, 1444)], '#C99A5C', ['#9A6E3C', '#E2C08A'],
              rim=2.2, gap=2.0, op=.6, angle=-60, seg=(3, 8), wash=0.2, cross=(30, 2.6, 1.0, .5, '#7A5236'))
        for k in range(6):
            piece(g2, blob(g2, bx - 22 + k * 9, 1402 + (k % 2) * -4, 7, 7, n=10), '#C8443A', ['#9A2E26'], rim=1.2, gap=1.6,
                  op=.55, seg=(2, 5))
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 70, '#A9B97A', '#86965A', '#CFD8A0', rows=170)
    for _ in range(9):
        piece(g3, blob(g3, g3.r.uniform(20, 700), g3.r.uniform(90, 150), 7, 7, n=10), '#C8443A', ['#9A2E26'], rim=1.2,
              gap=1.6, op=.55, seg=(2, 5))
    # wheelbarrow
    piece(g3, [(560, 92), (660, 92), (650, 126), (570, 126)], '#3E6B8A', ['#2C4E66'], rim=2.4, gap=2.0, op=.55, seg=(4, 12))
    ring = [(590 + math.cos(a) * 14, 136 + math.sin(a) * 14) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
    piece(g3, ring, '#4A4250', ['#2E2A3A'], rim=1.6, gap=1.6, op=.5, seg=(2, 6))
    strokes(g3, [[(660, 100), (700, 120)]], p['woodhatch'], width=4, op=.95)
    return sky, [s1, s2, s3], 2


def blue_hour_ski(seed=141):
    """Winter blue hour: a ski track through spruces, one lit window far off, skis in the snow."""
    p = pal(sky=[(0.0, '#7E8EB8'), (0.6, '#9EA8CC'), (0.9, '#C8C0D8'), (1.0, '#E6CCC8')], skypaper=(0.3, 0.15),
            night_sky=[(0.0, '!#1A1E30'), (0.7, '!#262B46'), (1.0, '!#3A3A5E')])
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, p['sky'], paper_top=0.12, paper_low=0.05, hz=1200)
    st = [[(x - 1.2, y), (x + 1.2, y)] for x, y in ((g0.r.uniform(10, 710), g0.r.uniform(870, 1040)) for _ in range(30))]
    strokes(g0, st, '#F1EAD8', width=1.1, op=.7)
    night_sky_extras(g0, 860, 1100, 540, 930, 18, n=40)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    for x in range(0, 730, 26):
        spruce(g1, x + g1.r.uniform(-6, 6), 1230, g1.r.uniform(50, 90), 28, col='#5E6E96', hcol='#4A5A82', rim=1.4)
    hills(g1, 1230, 16, '#DCE0EE', '#A9B0CE', '#F2F2F8', depth=160)
    house(g1, 470, 1236, 60, 36, '#8E4A4A', '#6E3434', '#3A3A50', windows=1)
    glow(g1, 500, 1215, 40, 30, 0.5)
    soft_glow(g1, 500, 1215, 30, 22, '#F2C870', 0.35)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    for x, h, w in ((40, 260, 110), (150, 200, 90), (600, 230, 100), (700, 280, 120)):
        spruce(g2, x, 1440, h, w, col='#3F5F6A', hcol='#2F4A56')
        # snow caps on the tiers
        for k in range(4):
            y = 1440 - h + h * (0.2 + 0.2 * k)
            ww = w * (0.2 + 0.18 * k)
            piece(g2, wob(g2, [(x - ww / 2, y + 6), (x, y - 4), (x + ww / 2, y + 6), (x, y + 3)], .8), '#F6F6FA',
                  ['#C9CCDF'], rim=1.2, gap=2.0, op=.35, seg=(3, 8), wash=0.0)
    hills(g2, 1430, 10, '#EEF0F6', '#B9BCD3', '#FFFFFF', depth=140, x0=-20, x1=740)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 66, '#F4F4F8', '#BFC2D6', '#FFFFFF', rows=170)
    # two parallel ski tracks curving away, and a pair of skis with poles stuck in the snow
    for off in (0, 12):
        pts = [(160 + off + t * 300, 170 - t * 100 + math.sin(t * 3) * 10) for t in np.linspace(0, 1, 12)]
        strokes(g3, [pts], '#A9ADC6', width=2.2, op=.8)
    strokes(g3, [[(560, 150), (548, 50)], [(576, 150), (570, 48)]], '#B8473A', width=5, op=1, tooth_lo=.7)
    strokes(g3, [[(610, 150), (630, 62)], [(630, 150), (618, 64)]], p['ink'], width=2, op=.85)
    return sky, [s1, s2, s3], 2


def sauna_jetty(seed=151):
    """Summer evening: a little sauna with smoke, a jetty with a ladder, a towel on the rail, a calm lake."""
    p = pal(sky=[(0.0, '#B7B4D8'), (0.4, '#D6BCD6'), (0.75, '#F0C8BA'), (1.0, '#F6D6A4')], skypaper=(0.5, 0.25),
            sunhalo='#FBE1A0', sun='#F2A65A', water_top='#ECCAC0', water='#B0AED4', water_deep='#9896C6',
            waterdark='#7E7CB2', cloud='#F4D6D8', cloudhatch='#E0A7B7', far='#8A86AC', far2='#7A779C',
            farhatch='#615E86', farlit='#ABA8C8', horizon_shore='#9894BC')
    sky = Layer(PW, PH)
    pl.sky_water(G(sky, Xf(), p, seed), PW, PH, 1110, 160, 28, clouds=[(520, 960, 180), (260, 1010, 120)],
                 moon=moon(560, 940, 18), stars=stars(70))
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(1, 0, 1140), p, seed + 1)
    pl.islands(g1, [(-14, 280, 40, p['far'], 0.9, None), (330, 734, 50, p['far2'], 1.0, None)])
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    shore = smooth([(380, 1450), (420, 1360), (520, 1330), (620, 1320), (740, 1310), (740, 1450)], 5)
    piece(g2, shore, '#93B171', ['#6C9056', '#C1CF8E'], rim=3.0, gap=2.6, op=.6, angle=-72, seg=(4, 11), wash=0.28)
    spruce(g2, 700, 1330, 200, 90)
    spruce(g2, 640, 1324, 150, 70)
    house(g2, 470, 1350, 120, 74, '#7A5538', '#5A3D28', '#3A3442', windows=1)
    # chimney smoke: soft loops
    sm = [(560 + math.sin(t * 5) * 8 + t * 30, 1250 - t * 140) for t in np.linspace(0, 1, 14)]
    strokes(g2, [sm], '#E6E0EC', width=6, op=.5, tooth_lo=.3)
    strokes(g2, [[(556, 1262), (556, 1240)]], '#4A4250', width=8, op=1)
    # jetty out to the left with a ladder and a towel on a rail
    strokes(g2, [[(x, 1376), (x, 1420)] for x in range(140, 470, 46)], p['woodhatch'], width=5, op=.95, tooth_lo=.45)
    piece(g2, [(120, 1368), (470, 1360), (470, 1376), (120, 1384)], p['woodlit'], [p['woodhatch'], p['wood']], rim=2.6,
          gap=2.0, op=.6, angle=-2, seg=(8, 30), wash=0.15)
    strokes(g2, [[(150, 1370), (150, 1420)], [(166, 1370), (166, 1420)]], '#C9CCD8', width=2.4, op=.95)
    strokes(g2, [[(150, 1384 + k * 10), (166, 1384 + k * 10)] for k in range(4)], '#C9CCD8', width=2, op=.9)
    strokes(g2, [[(300, 1366), (300, 1330)], [(380, 1362), (380, 1326)], [(300, 1332), (380, 1328)]], p['woodhatch'],
            width=3, op=.95)
    piece(g2, [(316, 1331), (352, 1329), (350, 1362), (318, 1364)], '#D9707A', ['#B8505A'], rim=1.8, gap=2.2, op=.5,
          angle=-85, seg=(4, 10), wash=0.2)
    items = [(g2.r.uniform(120, 470), g2.r.uniform(1390, 1430), g2.r.uniform(6, 14), '#8E86A8', .5) for _ in range(30)]
    dashes(g2, items, width=1.6)
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    band(g3, 74, '#C9B79A', '#A08A6A', '#E3D6BC', rows=170)
    segs = []
    for x0, x1 in ((0, 140), (600, 720)):
        for _ in range(40):
            x = g3.r.uniform(x0, x1)
            hh = g3.r.uniform(30, 70)
            segs.append([(x, 110), (x + g3.r.uniform(-6, 6), 110 - hh)])
    strokes(g3, segs, '#7E8F55', width=1.9, op=.9)
    for fx, w_ in ((0.32, 60), (0.55, 40)):
        rock(g3, PW * fx, 126, w_, w_ * .46)
    return sky, [s1, s2, s3], 2


def advent_window(seed=161):
    """1 to 24 December: a window with a paper star lamp and a candle bridge, snow outside."""
    p = pal()
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_field(g0, [(0.0, '#EAD9C8'), (1.0, '#E2CDB8')], paper_top=0.45, paper_low=0.35)
    dots = [[(x, y), (x + 1.5, y + 1.5)] for y in range(30, PH, 44) for x in range(20 + (22 if (y // 44) % 2 else 0), PW, 44)]
    strokes(g0, dots, '#C98C7C', width=2.2, op=.5)
    X0, Y0, X1, Y1 = 150, 990, 570, 1330
    view = Layer(PW, PH)
    gv = G(view, Xf(), p, seed + 5)
    sky_field(gv, [(0.0, '!#3A4470'), (1.0, '!#6A6C94')] if not NIGHT else NIGHT_SKY, paper_top=0.1, paper_low=0.1)
    hills(gv, 1280, 20, '#EEF0F6', '#B9BCD3', '#FFFFFF', depth=200)
    for x in (200, 280, 470, 540):
        spruce(gv, x, 1284, 90, 40, col='#4A5A7A', hcol='#3A4866', rim=1.4)
    house(gv, 340, 1290, 70, 44, '#8E4A4A', '#6E3434', '#3A3A50', windows=1)
    snowflakes(gv, 80, 1000, 1320, col='!#F4F4FA')
    S = pl.SS
    sky.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S] = view.rgb[Y0 * S:Y1 * S, X0 * S:X1 * S]
    glow(g0, 360, 1300, 300, 200, 0.25)
    s1 = Layer(PW, PH)
    g1 = G(s1, Xf(), p, seed + 1)
    F = 18
    piece(g1, [(rect(X0 - F, Y0 - F, X1 + F, Y1 + F), 'add'), (rect(X0, Y0, X1, Y1), 'sub')], '#F4F0E6', ['#D9D0BC'],
          rim=2.6, rimcol=p['ink'], gap=2.4, op=.45, angle=-80, seg=(6, 20), wash=0.05)
    mx = (X0 + X1) / 2
    piece(g1, rect(mx - 6, Y0, mx + 6, Y1), '#F4F0E6', ['#D9D0BC'], rim=1.8, rimcol=p['ink'], gap=2.2, op=.45, seg=(5, 14))
    # paper star lamp hanging in the window, lit day and night
    strokes(g1, [[(mx - 120, Y0), (mx - 120, Y0 + 70)]], p['ink'], width=1.2, op=.7)
    cx, cy, R = mx - 120, Y0 + 120, 46
    pts = []
    for k in range(16):
        a = -math.pi / 2 + k * math.pi / 8
        r = R if k % 2 == 0 else R * .45
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    soft_glow(g1, cx, cy, 90, 90, '#F5CD72', 0.4)
    piece(g1, pts, '#F5CD72', ['#E3A94E', '#FBE3A6'], rim=2.2, rimcol=p['ink'], gap=2.2, op=.45, angle=-30, seg=(3, 9),
          wash=0.2)
    s2 = Layer(PW, PH)
    g2 = G(s2, Xf(), p, seed + 2)
    piece(g2, rect(X0 - 50, Y1 + 18, X1 + 50, Y1 + 44), '#F4F0E6', ['#D9D0BC'], rim=2.6, rimcol=p['ink'], gap=2.4, op=.45,
          seg=(8, 30))
    # candle bridge: an arc with seven candles
    bx, by = 420, Y1 + 18
    arc = [(bx + math.cos(a) * 90, by - 10 + math.sin(a) * 70) for a in np.linspace(math.pi, 2 * math.pi, 30)]
    piece(g2, arc + [(bx + 70, by), (bx - 70, by)], '#B8473A', ['#8E3226'], rim=2.4, gap=2.2, op=.55, seg=(4, 12), wash=0.2)
    for k in range(7):
        a = math.pi + (k + .5) * math.pi / 7
        x, y = bx + math.cos(a) * 82, by - 10 + math.sin(a) * 62
        strokes(g2, [[(x, y), (x, y - 26)]], '#FBF8F1', width=5, op=1, tooth_lo=.8)
        soft_glow(g2, x, y - 32, 12, 14, '#F5CD72', 0.6)
        piece(g2, blob(g2, x, y - 32, 3, 5, n=8), '#F6C453', ['#EE8A3C'], rim=0, gap=1.4, op=.6, seg=(1, 3))
    # pine sprigs and a plain mug
    strokes(g2, [[(200 + k * 8, Y1 + 18), (190 + k * 10, Y1 - 10)] for k in range(8)], '#3E6B4F', width=2, op=.9)
    plain_mug(g2, 250, Y1 + 18, 26, '#B8473A')
    s3 = Layer(PW, PH)
    g3 = G(s3, Xf(1, 0, PH - 160), p, seed + 3)
    piece(g3, rect(-12, 80, PW + 12, 170), '#B48A5E', ['#8A6440', '#D2AE84'], rim=3.0, gap=2.6, op=.55, angle=-3,
          seg=(10, 40), wash=0.2)
    for mx_, c in ((520, '#B8473A'), (590, '#FBF8F1')):
        mit = smooth([(mx_, 84), (mx_ - 4, 50), (mx_ + 6, 30), (mx_ + 30, 30), (mx_ + 38, 50), (mx_ + 34, 84)], 4)
        piece(g3, mit, c, [mix(c, p['ink'], .2)], rim=2.2, rimcol=p['ink'], gap=2.6, op=.5, angle=60, seg=(3, 8),
              wash=0.2, cross=(-60, 2.6, 1.0, .45, mix(c, p['ink'], .3)))
    return sky, [s1, s2, s3], 2


SCENES = {
    'pencil-harbour-morning': ('Harbour Morning', harbour_morning),
    'pencil-autumn-lake': ('Autumn Lake', autumn_lake),
    'pencil-snowy-yard': ('Snowy Yard', snowy_yard),
    'pencil-blueberry-forest': ('Blueberry Forest', blueberry_forest),
    'pencil-rainy-window': ('Rainy Window', rainy_window),
    'pencil-kitchen-table': ('Kitchen Table', kitchen_table),
    'pencil-summer-verandah': ('Summer Verandah', summer_verandah),
    'pencil-bookshop-window': ('Bookshop Window', bookshop_window),
    'pencil-foggy-skerries': ('Foggy Skerries', foggy_skerries),
    'pencil-wood-anemones': ('Wood Anemones', wood_anemones),
    'pencil-apple-harvest': ('Apple Harvest', apple_harvest),
    'pencil-blue-hour-ski': ('Blue Hour Ski Track', blue_hour_ski),
    'pencil-sauna-jetty': ('Sauna Jetty', sauna_jetty),
    'pencil-advent-window': ('Advent Window', advent_window),
}


def render(d, sid, fn, suffix, boxes=None):
    """Draw one mode. boxes: the day strips' crop boxes, so the night strips share size and place."""
    sky, strips, front = fn()
    sky_im = sky.image().convert('RGB')
    pl.save_webp(sky_im, f'{d}/sky-tall{suffix}.webp', 140 * 1024)
    blk = {'sky': f'{sid}/sky-tall{suffix}.webp', 'strips': [], 'front': front}
    comp = sky_im.convert('RGBA')
    for i, s in enumerate(strips, 1):
        im = s.image()
        if boxes:
            x0, y0, x1, y1 = boxes[i - 1]
            c = im.crop(boxes[i - 1])
        else:
            c, (x0, y0, x1, y1) = pl.crop_strip(im)
        blk.setdefault('_boxes', []).append((x0, y0, x1, y1))
        pl.save_webp(c, f'{d}/strip-{i}{suffix}.webp', 60 * 1024)
        blk['strips'].append({'file': f'{sid}/strip-{i}{suffix}.webp', 'anchor': 'bottom', 'y': round((PH - y1) / PH, 5),
                              'x': round(x0 / PW, 5), 'w': round((x1 - x0) / PW, 5)})
        comp.alpha_composite(c, (x0, y0))
    return blk, comp


def build(out, sid):
    global NIGHT
    title, fn = SCENES[sid]
    d = os.path.join(out, sid)
    os.makedirs(d, exist_ok=True)
    NIGHT = False
    day, cday = render(d, sid, fn, '')
    NIGHT = True
    dark, cdark = render(d, sid, fn, '-dark', day['_boxes'])
    day.pop('_boxes')
    dark.pop('_boxes')
    NIGHT = False
    # Day and night must share sizes and positions, so a mode switch changes colour only.
    for a, b in zip(day['strips'], dark['strips']):
        if (a['x'], a['y'], a['w']) != (b['x'], b['y'], b['w']):
            print('warning: day and night boxes differ', sid, a['file'])
    prev = cday.crop((0, 880, PW, PH)).convert('RGB')
    both = prev.resize((360, 340))
    sheet = pl.Image.new('RGB', (730, 340))
    sheet.paste(both, (0, 0))
    sheet.paste(cdark.crop((0, 880, PW, PH)).convert('RGB').resize((360, 340)), (370, 0))
    sheet.save(f'{d}/preview.png')
    entry = {'id': sid, 'title': title, 'style': 'pencil', 'diorama': day, 'diorama_dark': dark}
    json.dump(entry, open(f'{d}/entry.json', 'w'), indent=2)
    print(sid, 'done')


if __name__ == '__main__':
    out = sys.argv[1]
    ids = sys.argv[2:] or list(SCENES)
    for sid in ids:
        build(out, sid)
