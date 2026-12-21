#!/usr/bin/env python3
"""Midsummer Night (variant B, cottage jetty): pencil scene assets.

Raster coloured-pencil renderer (Pillow + numpy) built on the layout of
mockups/scenes/midsummer-night-gen.py variant_b. Every piece is cut paper:
paper rim, light wash, grainy hatching (stroke alpha times a paper tooth).
Renders at 2x and downsamples.

usage: build.py OUTDIR PREVIEWDIR
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SS = 2
RIM_K, OP_K, WIDTH_K, WASH_ADD = 0.72, 1.3, 1.25, 0.16
PW, PH = 720, 1560
SID = 'pencil-midsummer-night'
PAPER = '#F6F1E7'


def rgb(h):
    if not isinstance(h, str):
        return np.asarray(h, dtype=np.float32)
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def mix(a, b, t):
    a = rgb(a) if isinstance(a, str) else a
    b = rgb(b) if isinstance(b, str) else b
    return a + (b - a) * t


def hexc(c):
    return '#%02x%02x%02x' % tuple(int(round(min(255, max(0, v)))) for v in c)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ palettes

PAL = {
    'light': dict(
        dark=False, rim='#FBF8F1', ink='#2E2A3A',
        sky=[(0.00, '#B3AED6'), (0.30, '#C2B6DC'), (0.55, '#DABFD8'), (0.75, '#EEC5C2'),
             (0.90, '#F4D3AA'), (1.00, '#F7E0A6')],
        skypaper=(0.56, 0.30),            # paper mix at top, at horizon
        sun='#F3B457', sunhalo='#FBE1A0',
        cloud='#F4D6D8', cloudhatch='#E0A7B7',
        water_top='#E9C8C4', water='#B4B2D8', water_deep='#9D9ACB', waterdark='#7F7DB4',
        glitter='#FBE09A', glitter2='#F2B573',
        horizon_shore='#9A98BE',
        far='#8088AC', far2='#717A9E', farhatch='#5E668A', farlit='#A9AACB',
        spruce='#43645A', sprucehatch='#2F4A45',
        leaf='#86A86E', leafhatch='#5F8752', leaflit='#C7CB8C',
        birch='#F4EFE6', birchmark='#3A3442',
        grass='#93B171', grasshatch='#6C9056', grasslit='#C1CF8E',
        rock='#C4ADA4', rockhatch='#957F82',
        sand='#DCC6A8', sandhatch='#B99B82',
        cottage='#B8473A', cottagehatch='#8E3226', roof='#4A4250', trim='#FBF8F1',
        window='#F5CD72', windowdark='#E3A94E', door='#5A3A3A',
        wood='#A9774E', woodhatch='#7A5236', woodlit='#CFA275',
        boat='#E3CFC2', boatband='#B8473A',
        reed='#7E8F55', reedhead='#7A5236',
        flower=['#FBF8F1', '#F4DE78', '#B9A3D9'],
        mug='#B8473A', mugin='#F1EAD8', steam='#FBF8F1',
        night=False,
    ),
    'dark': dict(
        dark=True, rim='#62668A', ink='#1B1F2B',
        sky=[(0.00, '#232838'), (0.32, '#2B3047'), (0.55, '#363A56'), (0.74, '#4A4566'),
             (0.90, '#6A526E'), (1.00, '#8E6269')],
        skypaper=(0.0, 0.0),
        sun='#C9846A', sunhalo='#A86A6C',
        cloud='#565172', cloudhatch='#6E5E82',
        water_top='#5E4C66', water='#3E4566', water_deep='#343A58', waterdark='#272D46',
        glitter='#E8B04A', glitter2='#B8705A',
        horizon_shore='#2A2F46',
        far='#343A56', far2='#2D3249', farhatch='#252A40', farlit='#454A68',
        spruce='#25343F', sprucehatch='#1B2630',
        leaf='#3D5460', leafhatch='#2E424D', leaflit='#5A6C78',
        birch='#B3B4C8', birchmark='#1E2230',
        grass='#38505A', grasshatch='#2B3F49', grasslit='#4E6670',
        rock='#6A6684', rockhatch='#4E4A6A',
        sand='#6A6680', sandhatch='#524E6C',
        cottage='#7E3A40', cottagehatch='#5C2A31', roof='#1F2232', trim='#AEB0C6',
        window='#E8B04A', windowdark='#C98E3A', door='#2A2030',
        wood='#5C4A4E', woodhatch='#44363B', woodlit='#76626A',
        boat='#6E6680', boatband='#7E3A40',
        reed='#4E6062', reedhead='#5C474A',
        flower=['#A9AAC2', '#C9B26A', '#8E80B4'],
        mug='#A84A40', mugin='#D9D0C0', steam='#B3B4C8',
        night=True,
    ),
}


# ------------------------------------------------------------------ canvas and groups

class Xf:
    def __init__(self, s=1.0, dx=0.0, dy=0.0):
        self.s, self.dx, self.dy = s, dx, dy

    def __call__(self, x, y):
        return ((x * self.s + self.dx) * SS, (y * self.s + self.dy) * SS)


class Layer:
    """Premultiplied-free float RGBA canvas at SS scale."""

    def __init__(self, w, h, opaque=None):
        self.w, self.h = w * SS, h * SS
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.a = np.zeros((self.h, self.w), np.float32)
        if opaque is not None:
            self.rgb[:] = opaque
            self.a[:] = 1

    def over(self, x0, y0, rgb, a):
        """Composite a crop (rgb HxWx3, a HxW) at x0,y0 (clipped)."""
        h, w = a.shape
        X0, Y0 = max(0, x0), max(0, y0)
        X1, Y1 = min(self.w, x0 + w), min(self.h, y0 + h)
        if X1 <= X0 or Y1 <= Y0:
            return
        sa = a[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
        sc = rgb[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
        da = self.a[Y0:Y1, X0:X1]
        dc = self.rgb[Y0:Y1, X0:X1]
        oa = sa + da * (1 - sa)
        with np.errstate(invalid='ignore', divide='ignore'):
            oc = (sc * sa[..., None] + dc * (da * (1 - sa))[..., None]) / np.maximum(oa, 1e-6)[..., None]
        self.rgb[Y0:Y1, X0:X1] = oc
        self.a[Y0:Y1, X0:X1] = oa

    def image(self):
        """Downsampled RGBA PIL image."""
        a = np.clip(self.a, 0, 1)
        pm = np.dstack([self.rgb * a[..., None], a[..., None] * 255])
        im = Image.fromarray(np.clip(pm, 0, 255).astype(np.uint8), 'RGBa')
        im = im.resize((self.w // SS, self.h // SS), Image.LANCZOS)
        return im.convert('RGBA')


class G:
    """Drawing context: target layer, transform, palette, rng."""

    def __init__(self, layer, xf, pal, seed):
        self.L, self.xf, self.p, self.r = layer, xf, pal, random.Random(seed)
        self.np = np.random.default_rng(seed)

    def P(self, x, y):
        return self.xf(x, y)

    def k(self):
        return self.xf.s


# ------------------------------------------------------------------ geometry helpers

def smooth(pts, n_per=6):
    """Closed quadratic smoothing through midpoints, sampled to a polygon."""
    n = len(pts)
    mids = [((pts[i][0] + pts[(i + 1) % n][0]) / 2, (pts[i][1] + pts[(i + 1) % n][1]) / 2) for i in range(n)]
    out = []
    prev = mids[-1]
    for i in range(n):
        c, e = pts[i], mids[i]
        for j in range(n_per):
            t = j / n_per
            out.append(((1 - t) ** 2 * prev[0] + 2 * (1 - t) * t * c[0] + t * t * e[0],
                        (1 - t) ** 2 * prev[1] + 2 * (1 - t) * t * c[1] + t * t * e[1]))
        prev = e
    return out


def blob(g, cx, cy, rx, ry, n=14, jit=0.16, flat_bottom=None):
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n + g.r.uniform(-0.12, 0.12)
        k = 1 + g.r.uniform(-jit, jit)
        x, y = cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k
        if flat_bottom is not None:
            y = min(y, flat_bottom)
        pts.append((x, y))
    return smooth(pts)


def wob(g, pts, amp=0.7):
    """Push polygon points sideways a little (scissor wobble)."""
    return [(x + g.r.uniform(-amp, amp), y + g.r.uniform(-amp, amp)) for x, y in pts]


def tooth(g, h, w, lo=0.0):
    n = g.np.random((h, w)).astype(np.float32)
    im = Image.fromarray((n * 255).astype(np.uint8), 'L').filter(ImageFilter.GaussianBlur(0.75))
    t = np.asarray(im, np.float32) / 255.0
    t = (t - t.mean()) / (t.std() + 1e-6)
    return np.clip(0.58 + 0.55 * t, lo, 1.0)


def blur_mask(m, r):
    im = Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8), 'L').filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, np.float32) / 255.0


def dilate(m, r):
    if r <= 0:
        return m
    b = blur_mask(m, r / 2.0)
    return np.clip((b - 0.03) / 0.05, 0, 1)


# ------------------------------------------------------------------ hatching

def hatch_cov(g, w, h, nvar, gap, width, seg, angle, density=0.84, weights=None, inside=None,
              row_density=None, bbox=None, wscale=1.0):
    """Coverage maps (one per variant) of broken pencil strokes over a w x h crop.

    gap, width, seg in 1x px. angle in degrees (negative rises to the right).
    inside(x, y) -> bool skips strokes outside the shape. row_density(y) -> 0..1
    thins strokes by crop row. Returns list of float arrays."""
    covs = [Image.new('L', (w, h), 0) for _ in range(nvar)]
    draws = [ImageDraw.Draw(c) for c in covs]
    gap, seg0, seg1 = gap * SS, seg[0] * SS, seg[1] * SS
    x0, y0, x1, y1 = bbox or (0, 0, w, h)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    R = math.hypot(x1 - x0, y1 - y0) / 2 + 4
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    weights = weights or [1] * nvar
    tot = float(sum(weights))
    cum = np.cumsum(weights) / tot
    v = -R
    while v < R:
        half = math.sqrt(max(0.0, R * R - v * v))
        u = -half - g.r.uniform(0, 10 * SS)
        while u < half:
            L = g.r.uniform(seg0, seg1)
            vv = v + g.r.uniform(-0.8, 0.8) * SS
            ua, ub = u, u + L
            mx_, my_ = cx + (ua + ub) / 2 * ca - vv * sa, cy + (ua + ub) / 2 * sa + vv * ca
            d = density
            if row_density is not None:
                d *= row_density(my_)
            ok = g.r.random() < d
            if ok and inside is not None:
                ok = inside(mx_, my_) or inside(cx + ua * ca - vv * sa, cy + ua * sa + vv * ca) or \
                    inside(cx + ub * ca - vv * sa, cy + ub * sa + vv * ca)
            if ok:
                k = int(np.searchsorted(cum, g.r.random()))
                k = min(k, nvar - 1)
                tilt = g.r.uniform(-0.7, 0.7) * SS
                pieces = g.r.choice((1, 1, 2, 2, 3))
                cuts = sorted(g.r.uniform(0.15, 0.85) for _ in range(pieces - 1))
                edges = [0.0] + cuts + [1.0]
                for a_, b_ in zip(edges, edges[1:]):
                    gap_px = g.r.uniform(1, 2.2) * SS if b_ < 1 else 0
                    pa = ua + L * a_
                    pb = ua + L * b_ - gap_px
                    if pb <= pa:
                        continue
                    pres = g.r.uniform(0.55, 1.0)
                    bow = g.r.uniform(-0.5, 0.5) * SS
                    pts = []
                    for t in (0.0, 0.5, 1.0):
                        uu = pa + (pb - pa) * t
                        off = vv + tilt * (uu - ua) / L + (bow if t == 0.5 else 0)
                        pts.append((cx + uu * ca - off * sa, cy + uu * sa + off * ca))
                    wd = max(1, int(round(width * wscale * SS * g.r.uniform(0.8, 1.2))))
                    draws[k].line(pts, fill=int(255 * pres), width=wd)
            u += L + g.r.uniform(2, 9) * SS
        v += gap * g.r.uniform(0.75, 1.25)
    return [np.asarray(c, np.float32) / 255.0 for c in covs]


# ------------------------------------------------------------------ pieces

def piece(g, polys, base, hcols, rim=3.0, gap=3.0, op=0.62, angle=-4, seg=(10, 40), width=1.4,
          wash=0.3, cross=None, density=0.86, rimcol=None, extra=None, alpha=1.0, glow=None):
    """A cut-paper piece. polys: list of (pts, 'add'|'sub') in group coords."""
    rim = rim * RIM_K
    op = min(0.95, op * OP_K)
    width = width * WIDTH_K
    wash = min(0.8, wash + WASH_ADD) if not g.p['dark'] else wash
    hcols = list(hcols) + [base]
    if isinstance(polys[0], tuple) and isinstance(polys[0][1], str):
        shapes = polys
    else:
        shapes = [(polys, 'add')]
    P = [([g.P(x, y) for x, y in pts], op_) for pts, op_ in shapes]
    xs = [x for pts, _ in P for x, _ in pts]
    ys = [y for pts, _ in P for _, y in pts]
    pad = int(rim * SS * 2.5 + 8)
    bx0, by0 = int(math.floor(min(xs))) - pad, int(math.floor(min(ys))) - pad
    bx1, by1 = int(math.ceil(max(xs))) + pad, int(math.ceil(max(ys))) + pad
    w, h = bx1 - bx0, by1 - by0
    if w <= 0 or h <= 0:
        return
    m = Image.new('L', (w, h), 0)
    dr = ImageDraw.Draw(m)
    for pts, op_ in P:
        dr.polygon([(x - bx0, y - by0) for x, y in pts], fill=255 if op_ == 'add' else 0)
    M = np.asarray(m, np.float32) / 255.0
    rgbc = np.zeros((h, w, 3), np.float32)
    A = np.zeros((h, w), np.float32)
    if rim:
        Rm = dilate(M, rim * SS)
        rc = rgb(rimcol or g.p['rim'])
        rgbc[:] = rc
        A = Rm * 0.96
    bc = mix(base, PAPER, wash) if not g.p['dark'] else mix(base, '#2E3448', wash * 0.4)
    rgbc = rgbc * (1 - M[..., None]) + bc * M[..., None]
    A = np.maximum(A, M)
    T = tooth(g, h, w)

    def inside(x, y):
        xi, yi = int(x), int(y)
        return 0 <= xi < w and 0 <= yi < h and M[yi, xi] > 0.5

    cols = [rgb(c) if isinstance(c, str) else c for c in hcols]
    covs = hatch_cov(g, w, h, len(cols), gap, width, seg, angle, density=density, inside=inside,
                     bbox=(pad, pad, w - pad, h - pad))
    for cov, col in zip(covs, cols):
        a = cov * op * T * M
        rgbc = rgbc * (1 - a[..., None]) + col * a[..., None]
    if cross:
        ang2, gap2, w2, op2, col2 = cross
        # shade: bottom right of the piece
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        sh = smoothstep(0.45, 0.95, (xx / w * 0.6 + yy / h * 0.8))
        cv = hatch_cov(g, w, h, 1, gap2, w2, (4, 14), ang2, density=0.8, inside=inside,
                       bbox=(pad, pad, w - pad, h - pad))[0]
        a = cv * op2 * T * M * sh
        rgbc = rgbc * (1 - a[..., None]) + rgb(col2) * a[..., None]
    if extra:
        rgbc, A = extra(rgbc, A, M, bx0, by0)
    if glow is not None:
        pass
    g.L.over(bx0, by0, rgbc, A * alpha)


def strokes(g, segs, col, width=1.4, op=0.85, tooth_lo=0.2):
    """Free pencil lines (stems, posts, marks). segs: list of point lists (group coords)."""
    if not segs:
        return
    P = [[g.P(x, y) for x, y in s] for s in segs]
    xs = [x for s in P for x, _ in s]
    ys = [y for s in P for _, y in s]
    pad = int(width * SS * 2 + 6)
    bx0, by0 = int(min(xs)) - pad, int(min(ys)) - pad
    w, h = int(max(xs)) + pad - bx0, int(max(ys)) + pad - by0
    cov = Image.new('L', (w, h), 0)
    dr = ImageDraw.Draw(cov)
    for s in P:
        wd = max(1, int(round(width * SS * g.k() ** 0.3)))
        dr.line([(x - bx0, y - by0) for x, y in s], fill=int(255 * g.r.uniform(0.75, 1)), width=wd, joint='curve')
    C = np.asarray(cov, np.float32) / 255.0
    T = tooth(g, h, w, lo=tooth_lo)
    a = C * op * T
    rgbc = np.zeros((h, w, 3), np.float32) + rgb(col)
    g.L.over(bx0, by0, rgbc, a)


def dashes(g, items, width=1.6, tooth_lo=0.25):
    """Short horizontal dashes in several colours: [(x, y, L, col, op), ...] in group coords."""
    if not items:
        return
    xs = [g.P(x, y)[0] for x, y, L, c, o in items] + [g.P(x + L, y)[0] for x, y, L, c, o in items]
    ys = [g.P(x, y)[1] for x, y, L, c, o in items]
    pad = 8
    bx0, by0 = int(min(xs)) - pad, int(min(ys)) - pad
    w, h = int(max(xs)) + pad - bx0, int(max(ys)) + pad - by0
    bycol = {}
    for x, y, L, c, o in items:
        c = c if isinstance(c, str) else hexc(c)
        bycol.setdefault((c, round(o, 2)), []).append((x, y, L))
    rgbc = np.zeros((h, w, 3), np.float32)
    A = np.zeros((h, w), np.float32)
    T = tooth(g, h, w, lo=tooth_lo)
    for (c, o), lst in bycol.items():
        cov = Image.new('L', (w, h), 0)
        dr = ImageDraw.Draw(cov)
        for x, y, L in lst:
            ax, ay = g.P(x, y)
            bx, by = g.P(x + L, y + g.r.uniform(-0.4, 0.4))
            dr.line([(ax - bx0, ay - by0), (bx - bx0, by - by0)], fill=int(255 * g.r.uniform(0.6, 1)),
                    width=max(1, int(round(width * SS))))
        a = np.asarray(cov, np.float32) / 255.0 * o * T
        rgbc = rgbc * (1 - a[..., None]) + rgb(c) * a[..., None]
        A = A + a * (1 - A)
    with np.errstate(invalid='ignore', divide='ignore'):
        pass
    # rgbc is premultiplied-ish by construction over black; un-premultiply
    with np.errstate(invalid='ignore', divide='ignore'):
        rgbc = np.where(A[..., None] > 1e-4, rgbc / np.maximum(A, 1e-4)[..., None], 0)
    g.L.over(bx0, by0, np.clip(rgbc, 0, 255), A)


def soft_glow(g, cx, cy, rx, ry, col, op):
    X, Y = g.P(cx, cy)
    RX, RY = rx * g.k() * SS, ry * g.k() * SS
    bx0, by0 = int(X - RX * 1.6), int(Y - RY * 1.6)
    w, h = int(RX * 3.2) + 2, int(RY * 3.2) + 2
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx + bx0 - X) / RX) ** 2 + ((yy + by0 - Y) / RY) ** 2)
    a = np.clip(1 - d, 0, 1) ** 1.6 * op
    T = tooth(g, h, w, lo=0.5)
    g.L.over(bx0, by0, np.zeros((h, w, 3), np.float32) + rgb(col), a * T)


# ------------------------------------------------------------------ sky and water (opaque layer 0)

def sky_water(g, W, H, horizon, sun_x, sun_r, clouds, moon=None, stars=0, paper_top=None):
    """Fill the whole (opaque) layer: sky down to the horizon, lake below."""
    p = g.p
    L = g.L
    w, h = L.w, L.h
    hz = horizon * SS
    ys = (np.arange(h, dtype=np.float32) + 0.5)
    # sky field
    stops = p['sky']
    t = np.clip(ys / hz, 0, 1)
    F = np.zeros((h, 3), np.float32)
    for (o0, c0), (o1, c1) in zip(stops, stops[1:]):
        sel = (t >= o0) & (t <= o1)
        k = ((t[sel] - o0) / (o1 - o0))[:, None]
        F[sel] = rgb(c0) * (1 - k) + rgb(c1) * k
    F = np.repeat(F[:, None, :], w, axis=1)
    xs = (np.arange(w, dtype=np.float32) + 0.5)
    XX, YY = np.meshgrid(xs, ys)
    sx, sr = sun_x * SS, sun_r * SS
    dsun = np.sqrt(((XX - sx) / 1.0) ** 2 + ((YY - hz) * 1.7) ** 2) / sr
    halo = np.clip(1 - dsun / 9.0, 0, 1) ** 1.8
    halo *= (YY <= hz)
    F = F * (1 - halo[..., None] * 0.75) + rgb(p['sunhalo']) * halo[..., None] * 0.75
    # water field
    wt = np.clip((YY - hz) / (h - hz), 0, 1)
    Wf = np.where((wt < 0.12)[..., None],
                  mix(p['water_top'], p['water'], 0)[None, None, :] * (1 - (wt / 0.12)[..., None]) +
                  rgb(p['water']) * (wt / 0.12)[..., None],
                  rgb(p['water']) * (1 - ((wt - 0.12) / 0.88)[..., None]) + rgb(p['water_deep']) * ((wt - 0.12) / 0.88)[..., None])
    wh = np.clip(1 - np.abs(XX - sx) / (sr * (2.5 + 9 * wt)), 0, 1) ** 1.5 * (1 - wt) ** 0.7
    wh *= (YY > hz)
    Wf = Wf * (1 - wh[..., None] * 0.55) + rgb(p['sunhalo']) * wh[..., None] * 0.55
    sky_mask = (YY <= hz)
    F = np.where(sky_mask[..., None], F, Wf)
    # paper toward the top (storybook)
    pt, ph = p['skypaper']
    pm = np.where(sky_mask, ph + (pt - ph) * (1 - t[:, None]) ** 1.4, 0.26)
    base = F * (1 - pm[..., None]) + rgb(PAPER) * pm[..., None]
    if p['dark']:
        base = F * 0.92
    L.rgb[:] = base
    L.a[:] = 1
    T = tooth(g, h, w)
    # sky strokes: field coloured, variants dark / mid / light / white
    def sky_rows(y):
        tt = min(1.0, max(0.0, y / hz))
        return 0.55 + 0.4 * tt ** 1.2
    covs = hatch_cov(g, w, int(hz) + 8, 5, 2.9, 1.8, (22, 100), -1.5, density=0.97,
                     weights=[3, 4, 3, 1.2, 2], row_density=sky_rows)
    hh = int(hz) + 8
    Fs = F[:hh]
    if p['dark']:
        variants = [Fs * 0.74, Fs * 1.1 + 8, mix(Fs, '#5A6088', 0.42), mix(Fs, '#9AA0C0', 0.32), np.roll(Fs, 150, axis=0)]
        ops = [0.85, 0.75, 0.6, 0.4, 0.6]
    else:
        variants = [Fs * 0.8 + rgb('#6E68A8') * 0.1, Fs * 0.97, mix(Fs, '#FFFFFF', 0.5), np.zeros_like(Fs) + rgb('#FFFFFF'),
                    np.roll(Fs, 180, axis=0) * 0.95]
        ops = [0.85, 0.9, 0.75, 0.6, 0.7]
    for cov, col, o in zip(covs, variants, ops):
        a = cov * o * T[:hh]
        a *= (YY[:hh] <= hz + 1)
        L.rgb[:hh] = L.rgb[:hh] * (1 - a[..., None]) + col * a[..., None]
    # water strokes
    wy0 = int(hz) - 2
    wh_ = h - wy0
    def water_rows(y):
        return 0.8 + 0.2 * min(1, y / (wh_ * 0.4))
    covs = hatch_cov(g, w, wh_, 5, 2.7, 1.8, (12, 64), 0, density=0.97, weights=[3, 4, 2.5, 1.5, 1.5],
                     row_density=water_rows)
    Fw = F[wy0:]
    if p['dark']:
        variants = [np.zeros_like(Fw) + rgb(p['waterdark']), Fw * 1.12 + 6, mix(Fw, '#6A70A0', 0.45), mix(Fw, p['sky'][4][1], 0.5),
                    np.roll(Fw, 200, axis=0)]
        ops = [0.8, 0.7, 0.6, 0.45, 0.5]
    else:
        variants = [mix(Fw, p['waterdark'], 0.8), Fw * 0.95, mix(Fw, '#FFFFFF', 0.55), mix(Fw, p['water_top'], 0.6),
                    np.roll(Fw, 200, axis=0)]
        ops = [0.8, 0.85, 0.7, 0.55, 0.5]
    for cov, col, o in zip(covs, variants, ops):
        a = cov * o * T[wy0:]
        a *= (YY[wy0:] > hz - 1)
        L.rgb[wy0:] = L.rgb[wy0:] * (1 - a[..., None]) + col * a[..., None]
    # distant shore line at the horizon (gap around the sun)
    pts_l, pts_r = [], []
    for side, (xa, xb) in (('l', (-10, sun_x - sun_r * 2.6)), ('r', (sun_x + sun_r * 2.8, W + 10))):
        if xb - xa < 20:
            continue
        pts = [(xa, horizon + 1)]
        n = int((xb - xa) / 9) + 2
        for i in range(n + 1):
            x = xa + (xb - xa) * i / n
            edge = min(1, (x - xa) / 30, (xb - x) / 30)
            hgt = (2.0 + 2.4 * g.r.random() + (3.5 if g.r.random() < 0.25 else 0)) * max(0.2, edge)
            pts.append((x, horizon - hgt))
        pts.append((xb, horizon + 1))
        piece(g, pts, p['horizon_shore'], [mix(p['horizon_shore'], p['ink'], 0.15)], rim=0, gap=2.4, op=0.45,
              seg=(6, 20), wash=0.15 if not p['dark'] else 0.0)
    # sun (half disc on the water) or afterglow
    if not p['night']:
        d = []
        for i in range(25):
            a = math.pi + math.pi * i / 24
            d.append((sun_x + math.cos(a) * sun_r, horizon + math.sin(a) * sun_r))
        piece(g, d, p['sun'], [mix(p['sun'], '#FFFFFF', 0.4), mix(p['sun'], '#E98A3C', 0.35)], rim=2.2,
              rimcol='#FCEBC0', gap=2.4, op=0.55, angle=-3, seg=(6, 26), wash=0.15)
    # gold path on the water
    items = []
    y = horizon + 3
    while y < H:
        tt = (y - horizon) / (H - horizon)
        half = sun_r * (0.7 + 4.2 * tt)
        n = 3 if not p['night'] else 1
        for _ in range(n):
            Ld = g.r.uniform(7, 26) * (0.6 + tt)
            x = sun_x + g.r.gauss(0, half * 0.5) - Ld / 2
            fade = 1.0 if not p['night'] else max(0.15, 0.8 - tt * 1.3)
            if g.r.random() < 0.62:
                items.append((x, y, Ld, p['glitter'], 0.9 * fade))
            else:
                items.append((x, y, Ld, p['glitter2'], 0.8 * fade))
        y += 3.2 + 5.5 * tt * g.r.uniform(0.6, 1.4)
    dashes(g, items, width=2.0)
    if moon is not None:
        mx, my, mr = moon
        soft_glow(g, mx, my, mr * 3.2, mr * 3.2, '#5A5F86', 0.45)
        c1 = [(mx + math.cos(a) * mr, my + math.sin(a) * mr) for a in np.linspace(0, 2 * math.pi, 48, endpoint=False)]
        c2 = [(mx + mr * 0.55 + math.cos(a) * mr * 0.92, my - mr * 0.3 + math.sin(a) * mr * 0.92)
              for a in np.linspace(0, 2 * math.pi, 48, endpoint=False)]
        piece(g, [(c1, 'add'), (c2, 'sub')], '#F1EAD8', ['#FBF6E8', '#D9D0BC'], rim=0, gap=2.2, op=0.55,
              seg=(5, 16), wash=0.0)
        # moon glint on the water, short pale dashes
        items = []
        y = horizon + 10
        while y < horizon + 240:
            tt = (y - horizon) / 240
            items.append((mx + g.r.gauss(0, 10 + 30 * tt) - 6, y, g.r.uniform(5, 14), '#C9C8DE', 0.55 * (1 - tt)))
            y += g.r.uniform(5, 11)
        dashes(g, items, width=1.4)
    if stars:
        st = []
        for _ in range(stars):
            x, y = g.r.uniform(12, W - 12), g.r.uniform(30, horizon * 0.72) ** 1.0
            if moon and math.hypot(x - moon[0], y - moon[1]) < moon[2] * 3:
                continue
            r = g.r.choice((0.9, 1.1, 1.3, 1.8, 2.6))
            if r > 2:
                st.append([(x - r * 2, y), (x + r * 2, y)])
                st.append([(x, y - r * 2), (x, y + r * 2)])
            else:
                st.append([(x - r, y - 0.3), (x + r, y + 0.3)])
                st.append([(x, y - r * 0.8), (x + 0.2, y + r * 0.8)])
        strokes(g, st, '#F1EAD8', width=1.0, op=0.8, tooth_lo=0.5)
    for cx, cy, cw in clouds:
        cloud(g, cx, cy, cw)


def cloud(g, cx, cy, w):
    p = g.p
    shapes = []
    for dx, rr, dy in ((-w * .24, .26, 0), (w * .04, .36, -w * .05), (w * .28, .24, 0)):
        shapes.append((blob(g, cx + dx, cy + dy, w * rr, w * rr * .62, n=14, jit=.08, flat_bottom=cy + 3), 'add'))
    piece(g, shapes, p['cloud'], [p['cloudhatch'], mix(p['cloud'], '#FFFFFF', .55), mix(p['cloud'], '#FFFFFF', .2)],
          rim=3.0 if not p['dark'] else 1.6, gap=2.6, op=.55, angle=-2, seg=(8, 30), wash=0.35,
          rimcol=None if not p['dark'] else '#6E6E94')


# ------------------------------------------------------------------ objects

def spruce(g, x, base, h, w, col=None, hcol=None, rim=2.0, lit=None):
    p = g.p
    col = p['spruce'] if col is None else col
    hcol = p['sprucehatch'] if hcol is None else hcol
    tiers = max(3, int(h / 26))
    pts = [(x + g.r.uniform(-1, 1), base - h)]
    for i in range(1, tiers + 1):
        y = base - h + h * 0.9 * i / tiers
        ww = w / 2 * (0.3 + 0.7 * i / tiers) * g.r.uniform(0.92, 1.08)
        pts.append((x + ww, y))
        if i < tiers:
            pts.append((x + ww * 0.42, y - h * 0.03))
    right = pts[1:]
    left = [(2 * x - px + g.r.uniform(-1, 1), py) for px, py in reversed(right)]
    poly = pts + left
    strokes(g, [[(x, base - h * 0.12), (x, base + 1)]], mix(p['wood'], p['ink'], .35), width=max(1.5, w * 0.07), op=0.9)
    piece(g, poly, col, [hcol, lit if lit is not None else mix(col, '#FFFFFF', .14), mix(hcol, p['ink'], .2)], rim=rim, gap=2.4, op=0.7,
          angle=-28, seg=(4, 11), wash=0.25)


def birch(g, x, base, h, lean=0.0, crown=1.0, trunk_w=9):
    p = g.p
    top = base - h
    # crown: one cut-out silhouette (union of clumps), then darker and lighter clumps hatched inside it
    rnd = g.r
    ccx = x + lean * h * 0.8
    cl = []
    for i in range(9):
        cx = ccx + rnd.uniform(-34, 34) * crown
        cy = top + h * 0.22 + rnd.uniform(-h * 0.15, h * 0.13)
        rx = rnd.uniform(18, 28) * crown
        cl.append((cx, cy, rx, rx * rnd.uniform(0.7, 0.9)))
    piece(g, [(blob(g, *c, n=12, jit=.18), 'add') for c in cl], p['leaf'],
          [p['leafhatch'], p['leaflit'], mix(p['leafhatch'], p['ink'], .2)], rim=3.0, gap=2.3, op=0.6, angle=-35,
          seg=(3, 9), wash=0.25, cross=(40, 3.0, 1.2, 0.5, mix(p['leafhatch'], p['ink'], .3)))
    for (cx, cy, rx, ry) in cl[:5]:
        piece(g, blob(g, cx + rx * 0.25, cy + ry * 0.3, rx * 0.7, ry * 0.6, n=11, jit=.2), mix(p['leafhatch'], p['leaf'], 0.4),
              [mix(p['leafhatch'], p['ink'], .25)], rim=0, gap=2.4, op=0.55, angle=40, seg=(3, 8), wash=0.0, alpha=0.55)
    for (cx, cy, rx, ry) in cl[5:8]:
        piece(g, blob(g, cx - rx * 0.25, cy - ry * 0.3, rx * 0.55, ry * 0.45, n=11, jit=.2), p['leaflit'],
              [mix(p['leaflit'], '#FFFFFF', .3)], rim=0, gap=2.2, op=0.6, angle=-35, seg=(3, 8), wash=0.0, alpha=0.6)
    # trunk
    tx0, tx1 = x, x + lean * h
    tw0, tw1 = trunk_w, trunk_w * 0.45
    yt = top + h * 0.3
    trunk = [(tx0 - tw0 / 2, base), (tx1 - tw1 / 2, yt), (tx1 + tw1 / 2, yt), (tx0 + tw0 / 2, base)]
    def marks(rgbc, A, M, bx0, by0):
        return rgbc, A
    piece(g, trunk, p['birch'], ['#FFFFFF', mix(p['birch'], p['ink'], .12)], rim=1.6, gap=2.6, op=0.45, angle=-80,
          seg=(4, 10), wash=0.05)
    # birch marks: short dark horizontal dashes on the trunk
    segs = []
    for i in range(int(h * 0.7 / 9)):
        tt = rnd.uniform(0.0, 1.0)
        yy = base - (base - yt) * tt
        cx = tx0 + (tx1 - tx0) * tt
        ww = (tw0 + (tw1 - tw0) * tt)
        side = rnd.choice((-1, 1))
        L = ww * rnd.uniform(0.3, 0.6)
        x0 = cx + side * ww / 2 - (L if side > 0 else 0)
        segs.append([(x0, yy), (x0 + L, yy + rnd.uniform(-0.6, 0.6))])
    strokes(g, segs, p['birchmark'], width=1.4, op=0.75)
    # a couple of branches into the crown
    br = []
    for k in range(3):
        tt = rnd.uniform(0.7, 0.95)
        yy = base - (base - yt) * tt
        cx = tx0 + (tx1 - tx0) * tt
        sgn = rnd.choice((-1, 1))
        br.append([(cx, yy), (cx + sgn * rnd.uniform(10, 18) * crown, yy - rnd.uniform(10, 18))])
    strokes(g, br, mix(p['birch'], p['ink'], .5), width=1.5, op=0.6)
    piece(g, blob(g, tx1 + rnd.uniform(-6, 6), yt - 6, 17 * crown, 12 * crown, n=12, jit=.2), mix(p['leaf'], p['leaflit'], 0.2),
          [p['leafhatch'], p['leaflit']], rim=2.4, gap=2.3, op=0.6, angle=-35, seg=(3, 9), wash=0.22)


def bush(g, cx, base, w, h):
    p = g.p
    bl = []
    for i in range(3):
        bl.append((blob(g, cx + (i - 1) * w * 0.3, base - h * 0.45, w * 0.32, h * 0.5, n=11, jit=.15, flat_bottom=base), 'add'))
    piece(g, bl, mix(p['leaf'], p['spruce'], .35), [p['leafhatch'], p['leaflit'], mix(p['leafhatch'], p['ink'], .2)],
          rim=2.5, gap=2.4, op=0.66, angle=-35, seg=(4, 10), wash=0.25)


def cottage(g, x, base, w, h):
    p = g.p
    wall = wob(g, [(x, base), (x, base - h), (x + w, base - h), (x + w, base)], 0.5)
    rh = h * 0.6
    roof = wob(g, [(x - w * 0.08, base - h + 3), (x + w * 0.5, base - h - rh), (x + w * 1.08, base - h + 3)], 0.5)
    # chimney behind roof
    ch = [(x + w * 0.70, base - h - rh * 0.42), (x + w * 0.70, base - h - rh * 0.9), (x + w * 0.81, base - h - rh * 0.9),
          (x + w * 0.81, base - h - rh * 0.22)]
    piece(g, ch, mix(p['cottage'], p['ink'], .25), [p['cottagehatch']], rim=2.0, gap=2.2, op=.6, angle=-10, seg=(3, 8))
    def boards(rgbc, A, M, bx0, by0):
        return rgbc, A
    piece(g, wall, p['cottage'], [p['cottagehatch'], mix(p['cottage'], '#FFFFFF', .18), mix(p['cottagehatch'], p['ink'], .2)],
          rim=3.0, gap=2.4, op=.62, angle=-82, seg=(6, 16), wash=0.18,
          cross=(-20, 3.0, 1.1, 0.4, mix(p['cottagehatch'], p['ink'], .3)))
    # board lines
    bl = [[(x + i, base - h + 3), (x + i + g.r.uniform(-.4, .4), base - 2)] for i in np.arange(7, w - 3, 6.5)]
    strokes(g, bl, p['cottagehatch'], width=0.9, op=0.45)
    piece(g, roof, p['roof'], [mix(p['roof'], '#FFFFFF', .22), mix(p['roof'], p['ink'], .3)], rim=3.0, gap=2.4, op=.6,
          angle=-30, seg=(5, 18), wash=0.2)
    # white corner trims and gable trim
    strokes(g, [[(x + 1.6, base), (x + 1.6, base - h + 1)], [(x + w - 1.6, base), (x + w - 1.6, base - h + 1)]],
            p['trim'], width=2.4, op=0.95, tooth_lo=0.6)
    ww = w * 0.19
    for wx in (x + w * 0.13, x + w * 0.66):
        wy = base - h * 0.74
        rect = [(wx, wy), (wx + ww, wy), (wx + ww, wy + ww * 0.95), (wx, wy + ww * 0.95)]
        piece(g, rect, p['window'], [p['windowdark'], mix(p['window'], '#FFFFFF', .4)], rim=2.2, rimcol=p['trim'],
              gap=2.0, op=0.5, angle=-10, seg=(3, 7), wash=0.05 if p['night'] else 0.25)
        strokes(g, [[(wx + ww / 2, wy), (wx + ww / 2, wy + ww * .95)], [(wx, wy + ww * .47), (wx + ww, wy + ww * .47)]],
                p['trim'], width=1.2, op=0.9, tooth_lo=0.6)
    dx = x + w * 0.42
    door = [(dx, base), (dx, base - h * 0.64), (dx + w * 0.15, base - h * 0.64), (dx + w * 0.15, base)]
    piece(g, door, p['door'], [mix(p['door'], '#FFFFFF', .15)], rim=2.2, rimcol=p['trim'], gap=2.2, op=.5, angle=-80,
          seg=(3, 8), wash=0.1)
    # step
    strokes(g, [[(dx - 3, base + 1), (dx + w * 0.15 + 3, base + 1)]], p['rock'], width=2.4, op=0.9)


def rock(g, cx, base, w, h, col=None):
    p = g.p
    col = p['rock'] if col is None else col
    d = blob(g, cx, base - h * 0.45, w / 2, h * 0.6, n=12, jit=0.1, flat_bottom=base)
    piece(g, d, col, [p['rockhatch'], mix(col, '#FFFFFF', .3), mix(p['rockhatch'], p['ink'], .15)], rim=2.6, gap=2.4,
          op=.58, angle=-15, seg=(5, 16), wash=0.3, cross=(35, 3.4, 1.1, .4, mix(p['rockhatch'], p['ink'], .25)))


def mug(g, x, base, size):
    """The small red enamel mug, the hidden detail."""
    p = g.p
    col = p['mug']
    w, h = size, size * 1.05
    body = [(x, base - h), (x + w, base - h), (x + w * 0.97, base - 2), (x + w * 0.86, base), (x + w * 0.14, base),
            (x + w * 0.03, base - 2)]
    # handle as a thick line with a rim line under it
    hp = [(x + w * 0.95, base - h * 0.82), (x + w * 1.33, base - h * 0.74), (x + w * 1.36, base - h * 0.42),
          (x + w * 0.95, base - h * 0.3)]
    strokes(g, [hp], p['rim'], width=size * 0.36, op=1, tooth_lo=1)
    strokes(g, [hp], col, width=size * 0.15, op=1, tooth_lo=0.7)
    piece(g, body, col, [mix(col, p['ink'], .3), mix(col, '#FFFFFF', .3)], rim=2.4, gap=1.8, op=.55, angle=-12,
          seg=(3, 8), wash=0.12)
    top = [(x + w / 2 + math.cos(a) * w / 2, base - h + math.sin(a) * size * 0.13) for a in np.linspace(0, 2 * math.pi, 20, endpoint=False)]
    piece(g, top, mix(col, p['ink'], .4), [mix(col, p['ink'], .55)], rim=0, gap=1.6, op=.5, seg=(2, 6), wash=0)
    strokes(g, [[(x + w * 0.05, base - h * 0.44), (x + w * 0.95, base - h * 0.44)]], p['mugin'], width=size * 0.09, op=0.95,
            tooth_lo=0.7)
    sx = x + w * 0.5
    st = []
    for k in (-1, 1):
        y0 = base - h - 4
        pts = [(sx + k * 2, y0)]
        for i in range(1, 6):
            pts.append((sx + k * 2 + math.sin(i * 1.3 + k) * 3, y0 - i * 4.2))
        st.append(pts)
    strokes(g, st, p['steam'], width=1.3, op=0.75, tooth_lo=0.4)


# ------------------------------------------------------------------ groups (strips)

def islands(g, spans):
    """Far islands with spruce silhouettes; base at y=0 in local coords, reflection dashes below."""
    p = g.p
    for (x0, x1, hgt, col, ntrees, house) in spans:
        pts = [(x0, 2)]
        n = 12
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            tt = i / n
            prof = math.sin(tt * math.pi) ** 0.7
            y = -hgt * (0.25 + 0.75 * prof) * (0.9 + 0.1 * math.sin(tt * 9)) + g.r.uniform(-hgt * .06, hgt * .06)
            if i == 0 or i == n:
                y = 0
            pts.append((x, y))
        pts.append((x1, 2))
        poly = smooth(pts)
        # trees first, behind the hill top line
        for _ in range(int(ntrees * (x1 - x0) / 15)):
            tx = g.r.uniform(x0 + (x1 - x0) * .1, x1 - (x1 - x0) * .1)
            tt = (tx - x0) / (x1 - x0)
            ty = -hgt * (0.25 + 0.75 * math.sin(tt * math.pi) ** 0.7) * (0.9 + 0.1 * math.sin(tt * 9)) + 2
            th = g.r.uniform(20, 40) * (0.45 + 0.55 * math.sin(tt * math.pi) ** 0.6)
            spruce(g, tx, ty, th, th * .42, col=mix(col, p['ink'], .3), hcol=p['farhatch'], rim=1.6,
                   lit=mix(col, '#FFFFFF', .08))
        piece(g, poly, col, [p['farhatch'], p['farlit'], mix(col, '#FFFFFF', .12)], rim=2.2, gap=2.4, op=.55, angle=-4,
              seg=(8, 28), wash=0.2)
        if house:
            hx, hw = house
            tt = (hx - x0) / (x1 - x0)
            hy = -hgt * (0.25 + 0.75 * math.sin(tt * math.pi) ** 0.7) + 3
            wall = [(hx, hy), (hx, hy - 6), (hx + hw, hy - 6), (hx + hw, hy)]
            piece(g, wall, p['cottage'], [p['cottagehatch']], rim=1.2, gap=1.6, op=.5, seg=(2, 5), wash=0.15)
            roof = [(hx - 1.5, hy - 5.5), (hx + hw / 2, hy - 11), (hx + hw + 1.5, hy - 5.5)]
            piece(g, roof, p['roof'], [mix(p['roof'], '#FFFFFF', .2)], rim=1.0, gap=1.6, op=.5, seg=(2, 5), wash=0.2)
            if p['night']:
                soft_glow(g, hx + hw / 2, hy - 3, 6, 5, p['window'], 0.5)
                strokes(g, [[(hx + hw * .35, hy - 3), (hx + hw * .55, hy - 3)]], p['window'], width=1.6, op=1)
        # reflection dashes (transparent strip below the waterline)
        items = []
        for _ in range(int((x1 - x0) / 6)):
            xx = g.r.uniform(x0 + 6, x1 - 16)
            yy = g.r.uniform(3, 16)
            items.append((xx, yy, g.r.uniform(6, 22) * (1 - yy / 20), mix(col, p['water'], .25), 0.55 * (1 - yy / 18)))
        dashes(g, items, width=1.5)


def shore(g, night):
    """Right shore: cottage, birches, spruce, jetty, rowboat, mug. Local 0..440, waterline about 405."""
    p = g.p
    # back trees first
    spruce(g, 712, 300, 178, 82)
    spruce(g, 610, 300, 120, 54)
    birch(g, 655, 300, 262, lean=-0.03, crown=1.12, trunk_w=11)
    bush(g, 560, 304, 60, 26)
    # grass shore with rocky waterline
    top = [(292, 404), (318, 352), (360, 330), (430, 316), (520, 305), (610, 296), (680, 290), (735, 286)]
    bottom = [(735, 410), (650, 412), (560, 409), (470, 411), (380, 407), (320, 406)]
    land = smooth(top + bottom, 5)
    piece(g, land, p['grass'], [p['grasshatch'], p['grasslit'], mix(p['grasshatch'], p['ink'], .15)], rim=3.0, gap=2.6,
          op=.6, angle=-72, seg=(4, 11), wash=0.28, cross=(-15, 3.2, 1.1, .35, mix(p['grasshatch'], p['ink'], .2)))
    # granite along the waterline
    band = [(300, 404)]
    for i in range(16):
        x = 300 + 440 * i / 15
        band.append((x, 398 - 6 * math.sin(i * 1.7) - g.r.uniform(0, 5)))
    band += [(740, 414), (650, 416), (520, 413), (400, 415), (306, 410)]
    piece(g, smooth(band, 4), p['rock'], [p['rockhatch'], mix(p['rock'], '#FFFFFF', .3), mix(p['rockhatch'], p['ink'], .15)],
          rim=2.6, gap=2.2, op=.6, angle=-12, seg=(4, 14), wash=0.3)
    for (cx, w_, h_) in ((338, 46, 15), (476, 60, 14), (652, 66, 17)):
        rock(g, cx, 413 + g.r.uniform(-1.5, 1.5), w_, h_)
    cottage(g, 462, 318, 122, 72)
    if night:
        # window glow, and its reflection on the water
        soft_glow(g, 462 + 122 * .42, 318 - 50, 120, 70, p['window'], 0.26)
        for wx in (462 + 122 * .13, 462 + 122 * .66):
            soft_glow(g, wx + 11, 318 - 46, 24, 20, p['window'], 0.6)
    birch(g, 418, 324, 192, lean=0.05, crown=0.86, trunk_w=8)
    bush(g, 600, 318, 48, 20)
    # jetty: posts, side face, deck, plank joints
    posts = []
    for x in (124, 186, 248, 310, 372, 430):
        yt = 362 - (x - 116) * 0.05
        posts.append([(x, yt + 8), (x + g.r.uniform(-.6, .6), yt + 34)])
    strokes(g, posts, p['woodhatch'], width=5.2, op=0.95, tooth_lo=0.45)
    side = [(116, 380), (452, 357), (452, 362), (116, 386)]
    piece(g, side, mix(p['wood'], p['ink'], .2), [p['woodhatch']], rim=1.6, gap=1.8, op=.6, angle=-3, seg=(6, 20), wash=0.05)
    deck = [(110, 360), (446, 341), (452, 357), (116, 381)]
    piece(g, deck, p['woodlit'], [p['woodhatch'], p['wood'], mix(p['woodlit'], '#FFFFFF', .2)], rim=2.6, gap=2.0,
          op=.6, angle=-3, seg=(8, 30), wash=0.15)
    joints = []
    for i in range(1, 26):
        t = i / 26
        xa, ya = 110 + (446 - 110) * t, 360 + (341 - 360) * t
        xb, yb = 116 + (452 - 116) * t, 381 + (357 - 381) * t
        joints.append([(xa + 0.5, ya + 1), (xb - 0.5, yb - 1)])
    strokes(g, joints, mix(p['woodhatch'], p['ink'], .2), width=0.9, op=0.5)
    mug(g, 138, 365, 18)
    # rowboat tied to the jetty
    boat = [(178, 396), (196, 394), (300, 393), (318, 391), (300, 412), (204, 415)]
    piece(g, boat, p['boat'], [mix(p['boat'], p['ink'], .2), mix(p['boat'], '#FFFFFF', .4)], rim=2.6, gap=2.2, op=.55,
          angle=-4, seg=(5, 16), wash=0.2)
    strokes(g, [[(190, 403), (307, 400)]], p['boatband'], width=2.6, op=0.9, tooth_lo=0.6)
    strokes(g, [[(186, 396), (176, 386), (186, 372)]], p['ink'], width=0.9, op=0.55)
    inner = [(196, 395.5), (300, 394.5), (296, 399), (200, 400)]
    piece(g, inner, mix(p['wood'], p['ink'], .15), [p['woodhatch']], rim=0, gap=1.6, op=.6, seg=(4, 12), wash=0.1)
    strokes(g, [[(232, 396), (234, 400)], [(266, 395), (268, 399)]], p['woodlit'], width=2.2, op=0.9)
    # reflections below the waterline (transparent dashes)
    items = []
    for (xa, xb, col, n) in ((462, 584, p['cottage'], 26), (640, 670, p['birch'], 10), (414, 424, p['birch'], 6),
                             (690, 730, p['spruce'], 14), (300, 450, p['grasshatch'], 14), (190, 300, p['boat'], 10)):
        for _ in range(n):
            yy = g.r.uniform(415, 438)
            items.append((g.r.uniform(xa, xb - 6), yy, g.r.uniform(4, 14), mix(col, p['water'], .3), 0.6 * (1 - (yy - 413) / 30)))
    if night:
        for _ in range(26):
            yy = g.r.uniform(416, 440)
            items.append((g.r.uniform(470, 580), yy, g.r.uniform(4, 12), p['window'], 0.7 * (1 - (yy - 413) / 30)))
    dashes(g, items, width=1.6)


def front(g, x0, x1):
    """Front band: sand, stones, reeds at the sides, a few low flowers. Local rows 0..150."""
    p = g.p
    pts = [(x0 - 12, 160)]
    n = 24
    for i in range(n + 1):
        x = x0 - 12 + (x1 - x0 + 24) * i / n
        y = 66 + math.sin(i / n * math.pi * 2.2 + 0.6) * 6 + g.r.uniform(-2, 2)
        pts.append((x, y))
    pts.append((x1 + 12, 160))
    # rounded top via smoothing of the open edge
    band = smooth(pts, 4)
    piece(g, band, p['sand'], [p['sandhatch'], mix(p['sand'], '#FFFFFF', .35), mix(p['sandhatch'], p['ink'], .15)],
          rim=3.0, gap=2.6, op=.55, angle=-12, seg=(5, 16), wash=0.3,
          cross=(35, 3.6, 1.1, .35, mix(p['sandhatch'], p['ink'], .2)))
    span = x1 - x0
    # reeds behind stones at both sides
    def reeds(xa, xb, n_, hmin, hmax, heads):
        segs, hd = [], []
        for _ in range(n_):
            x = g.r.uniform(xa, xb)
            hh = g.r.uniform(hmin, hmax)
            lean = g.r.uniform(-7, 7)
            segs.append([(x, 98), (x + lean * 0.4, 98 - hh * 0.55), (x + lean, 98 - hh)])
        for _ in range(heads):
            x = g.r.uniform(xa + 6, xb - 6)
            hh = g.r.uniform(hmax * 0.8, hmax * 1.05)
            segs.append([(x, 98), (x + 1, 98 - hh)])
            hd.append((x + 1, 98 - hh * 0.86, hh))
        strokes(g, segs, p['reed'], width=1.9, op=0.92, tooth_lo=0.3)
        for (x, y, hh) in hd:
            pod = [(x - 2.3, y - 6), (x + 2.3, y - 6), (x + 2.6, y + 6), (x - 2.0, y + 6)]
            piece(g, pod, p['reedhead'], [mix(p['reedhead'], p['ink'], .3)], rim=1.2, gap=1.6, op=.55, angle=-80,
                  seg=(2, 5), wash=0.1)
    reeds(x0 - 6, x0 + span * 0.22, 52, 24, 80, 4)
    reeds(x1 - span * 0.24, x1 + 6, 52, 24, 86, 4)
    for (fx, w_) in ((0.09, 74), (0.255, 44), (0.77, 88), (0.9, 54)):
        rock(g, x0 + span * fx, 128, w_, w_ * .46)
    # low grass tufts along the band
    segs = []
    for _ in range(int(span / 9)):
        x = g.r.uniform(x0, x1)
        base = g.r.uniform(80, 138)
        for k in range(g.r.randint(2, 4)):
            hh = g.r.uniform(5, 12)
            segs.append([(x + k * 1.5, base), (x + k * 1.5 + g.r.uniform(-3, 3), base - hh)])
    strokes(g, segs, mix(p['grasshatch'], p['sandhatch'], .4), width=1.2, op=0.75)
    # small flowers, low
    for _ in range(int(span / 34)):
        x = g.r.uniform(x0 + 10, x1 - 10)
        y = g.r.uniform(84, 132)
        col = g.r.choice(p['flower'])
        rr = g.r.uniform(2.0, 3.0)
        strokes(g, [[(x, y), (x + .3, y + rr * 3.2)]], p['grasshatch'], width=1.0, op=0.8)
        c = [(x + math.cos(a) * rr, y + math.sin(a) * rr) for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
        piece(g, c, col, [mix(col, p['ink'], .2)], rim=1.0, gap=1.4, op=.3, seg=(1, 3), wash=0.0)


# ------------------------------------------------------------------ page and header builds

HORIZON = 920
SUN_X, SUN_R = 432, 34
ISL_BASE = 960          # far islands waterline (world row); below the sky horizon so the slide never lifts them over it
SHORE_Y0 = 1011         # strip 2 local row 0 in world rows (bottom at 1451, y = 0.07)
FRONT_Y0 = 1410         # strip 3 local row 0 (150 rows to the page bottom)
MOON = (566, 448, 24)


def page(mode, seed=7):
    p = PAL[mode]
    night = p['night']
    sky = Layer(PW, PH)
    g0 = G(sky, Xf(), p, seed)
    sky_water(g0, PW, PH, HORIZON, SUN_X, SUN_R, clouds=[(196, 452, 200), (560, 676, 140), (110, 760, 90)],
              moon=MOON if night else None, stars=95 if night else 0)
    s1 = Layer(PW, PH)
    islands(G(s1, Xf(1, 0, ISL_BASE), p, seed + 1),
            [(-14, 384, 58, p['far'], 1.0, None), (476, 734, 44, p['far2'], 0.8, (604, 11))])
    s2 = Layer(PW, PH)
    shore(G(s2, Xf(1, 0, SHORE_Y0), p, seed + 2), night)
    s3 = Layer(PW, PH)
    front(G(s3, Xf(1, 0, FRONT_Y0), p, seed + 3), 0, PW)
    return sky, [s1, s2, s3]


def header(seed=11):
    p = PAL['light']
    W, H = 720, 440
    hz = 150
    l0 = Layer(W, H)
    sky_water(G(l0, Xf(), p, seed), W, H, hz, 300, 24, clouds=[(120, 52, 120), (560, 88, 84)])
    l1 = Layer(W, H)
    islands(G(l1, Xf(0.72, 0, hz + 12), p, seed + 1),
            [(-14, 360, 52, p['far'], 1.0, None), (476, 860, 42, p['far2'], 0.8, (610, 11))])
    l2 = Layer(W, H)
    # shore at 0.66 scale, bottom right
    s = 0.66
    shore(G(l2, Xf(s, 742 - s * 730, 392 - s * 412), p, seed + 2), False)
    l3 = Layer(W, H)
    s3 = 0.62
    front(G(l3, Xf(s3, 0, H - s3 * 150), p, seed + 3), 0, W / s3)
    return [l0, l1, l2, l3]


# ------------------------------------------------------------------ output

def save_webp(img, path, budget, q=82, lossless_alpha=False):
    while True:
        img.save(path, 'WEBP', quality=q, method=6)
        n = os.path.getsize(path)
        if n <= budget or q <= 40:
            return n, q
        q -= 4


def crop_strip(img):
    a = img.getchannel('A')
    # treat near-zero alpha as empty
    a = a.point(lambda v: 255 if v > 3 else 0)
    bb = a.getbbox()
    return img.crop(bb), bb


def main():
    out, prev = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    os.makedirs(prev, exist_ok=True)
    sizes = {}
    budgets = json.load(open(os.path.join(prev, 'budgets.json'))) if os.path.exists(os.path.join(prev, 'budgets.json')) else {}
    entry = {'id': SID, 'title': 'Midsummer Night', 'style': 'pencil',
             'header': f'{SID}/header.webp', 'splash': f'{SID}/splash.webp',
             'layers': [f'{SID}/layer-{i}.webp' for i in range(4)]}
    pages = {}
    modes = (('light', '', 'diorama'), ('dark', '-dark', 'diorama_dark'))
    if os.environ.get('ONLY'):
        modes = [m for m in modes if m[0] == os.environ['ONLY']]
    for mode, suf, key in modes:
        sky, strips = page(mode)
        sky_im = sky.image().convert('RGB')
        n, q = save_webp(sky_im, f'{out}/sky-tall{suf}.webp', budgets.get(f'sky-tall{suf}', 136 * 1024))
        sizes[f'sky-tall{suf}.webp'] = (n, q)
        blk = {'sky': f'{SID}/sky-tall{suf}.webp', 'strips': [], 'front': 2}
        ims = []
        for i, s in enumerate(strips, 1):
            im = s.image()
            c, (x0, y0, x1, y1) = crop_strip(im)
            n, q = save_webp(c, f'{out}/strip-{i}{suf}.webp', budgets.get(f'strip-{i}{suf}', 200 * 1024))
            sizes[f'strip-{i}{suf}.webp'] = (n, q)
            blk['strips'].append({'file': f'{SID}/strip-{i}{suf}.webp', 'anchor': 'bottom',
                                  'y': round((PH - y1) / PH, 5), 'x': round(x0 / PW, 5), 'w': round((x1 - x0) / PW, 5)})
            ims.append((c, (x0, y0)))
        entry[key] = blk
        pages[mode] = (sky_im, ims)
        if mode == 'light':
            comp = sky_im.convert('RGBA')
            for c, pos in ims:
                comp.alpha_composite(c, pos)
            sp = comp.crop((0, PH - 1480, PW, PH)).convert('RGB')
            n, q = save_webp(sp, f'{out}/splash.webp', budgets.get('splash', 287 * 1024))
            sizes['splash.webp'] = (n, q)
    if os.environ.get('ONLY'):
        json.dump(entry, open(f'{out}/entry.json', 'w'), indent=2)
        return
    ls = header()
    comp = None
    for i, l in enumerate(ls):
        im = l.image()
        if i == 0:
            im = im.convert('RGB')
            comp = im.convert('RGBA')
        else:
            comp.alpha_composite(im)
        n, q = save_webp(im, f'{out}/layer-{i}.webp', budgets.get(f'layer-{i}', 65 * 1024))
        sizes[f'layer-{i}.webp'] = (n, q)
    n, q = save_webp(comp.convert('RGB'), f'{out}/header.webp', budgets.get('header', 90 * 1024))
    sizes['header.webp'] = (n, q)
    json.dump(entry, open(f'{out}/entry.json', 'w'), indent=2)
    for k in sorted(sizes):
        print('%-22s %7.1f KB  q%d' % (k, sizes[k][0] / 1024, sizes[k][1]))


if __name__ == '__main__':
    main()
