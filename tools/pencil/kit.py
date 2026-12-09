#!/usr/bin/env python3
"""Pencil UI kit and doodles for Mukihylly (style guide section 3, 5, 8, 9).

Plain Python 3 standard library. Every shape is a function that takes width, height and a
seed and returns a self-contained SVG string (no fonts, no filters, no gradients, no
shadows, no external refs). The Flutter PencilPainter regenerates the same paths at the
size it needs; the files in assets/ui/kit and assets/ui/doodles are reference renders.

The recipe lives in the Pencil class:
  line     graphite, two passes, wobble every 12 to 20 dp, corner overshoot, small gaps
  cut      scissor-cut rounded rectangle: short straight facets, up to 1 dp off the ideal
  fill     paper, flat base tint at 25 percent, hatching at -20 degrees clipped by an SVG
           clipPath, strokes broken into 1 to 3 pieces

Run:  python3 tools/pencil/kit.py        (writes kit, the -dark kit set, doodles and index.html)
"""
import math
import os
import random
from bisect import bisect_left

INK = '#2E2A3A'
PAPER = '#F6F1E7'
CUT = '#FBF8F1'
EDGE = '#E2D8C3'
COTTAGE = '#B8473A'
SPRUCE = '#3E6B4F'
LAVENDER = '#8C88B5'
LAMP = '#E8B04A'
HEART = '#D9707A'
PLANK = '#A9774E'
PLANK_DARK = '#6E4A2C'
CUT_N = '#2E3448'      # night cut-out paper
EDGE_N = '#1B1F2B'     # night paper edge
PAPER_N = '#232838'
CREAM_T = '#F1EAD8'    # cream text and night pencil line
TINT = {'lamp': '#F7E3A8', 'lavender': '#DEDCEE', 'spruce': '#D5E4D6', 'heart': '#F5D4D6'}
ACCENT = {'lamp': LAMP, 'lavender': LAVENDER, 'spruce': SPRUCE, 'heart': HEART}


# ---------------------------------------------------------------- geometry

def f(v):
    s = '%.1f' % v
    if s.endswith('.0'):
        s = s[:-2]
    return '0' if s == '-0' else s


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def resample(pts, step=1.0, closed=False):
    """Points spaced `step` apart along a polyline."""
    P = list(pts) + ([pts[0]] if closed else [])
    out = [P[0]]
    acc = 0.0
    for a, b in zip(P, P[1:]):
        d = dist(a, b)
        if d == 0:
            continue
        t = step - acc
        while t <= d:
            out.append((a[0] + (b[0] - a[0]) * t / d, a[1] + (b[1] - a[1]) * t / d))
            t += step
        acc = d - (t - step)
    if dist(out[-1], P[-1]) > 0.3 * step:
        out.append(P[-1])
    return out


def catmull(ctrl, step=3.0):
    """Smooth dense points through control points (uniform Catmull-Rom)."""
    n = len(ctrl)
    if n < 3:
        return list(ctrl)
    out = [ctrl[0]]
    for i in range(n - 1):
        p0 = ctrl[max(i - 1, 0)]
        p1, p2 = ctrl[i], ctrl[i + 1]
        p3 = ctrl[min(i + 2, n - 1)]
        k = max(1, int(dist(p1, p2) / step))
        for j in range(1, k + 1):
            t = j / k
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[c]) + (-p0[c] + p2[c]) * t
                                    + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2
                                    + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3)
                             for c in (0, 1)))
    return out


def wobble(rng, pts, amp, spacing=(12, 20)):
    """Push a point every `spacing` dp sideways by up to `amp`, smooth through them."""
    dense = resample(pts, 1.0)
    n = len(dense)
    if n < 4:
        return dense
    spacing = (max(2.0, min(spacing[0], n / 14)), max(3.0, min(spacing[1], n / 9)))
    idx = [0]
    i = 0
    while True:
        i += max(2, int(rng.uniform(*spacing)))
        if i >= n - 2:
            break
        idx.append(i)
    idx.append(n - 1)
    ctrl, o = [], 0.0
    for i in idx:
        a, b = dense[max(i - 2, 0)], dense[min(i + 2, n - 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1.0
        o = max(-amp, min(amp, o * 0.45 + rng.uniform(-amp, amp) * 0.95))
        ctrl.append((dense[i][0] - ty / ln * o, dense[i][1] + tx / ln * o))
    return catmull(ctrl, max(0.8, min(3.0, n / 30)))


def rrect_pts(x, y, w, h, r, step=1.0):
    """Closed rounded rectangle; r is a number or (tl, tr, br, bl)."""
    tl, tr, br, bl = r if isinstance(r, (tuple, list)) else (r, r, r, r)
    pts = []

    def arc(cx, cy, rad, a0):
        if rad <= 0:
            pts.append((cx, cy))
            return
        k = max(3, int(rad * math.pi / 2 / step))
        for i in range(k + 1):
            a = math.radians(a0 + 90 * i / k)
            pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))

    arc(x + tl, y + tl, tl, 180)
    arc(x + w - tr, y + tr, tr, 270)
    arc(x + w - br, y + h - br, br, 0)
    arc(x + bl, y + h - bl, bl, 90)
    return resample(pts, step, closed=True)


def jitter_poly(rng, pts, amp=0.9, spacing=(6, 11)):
    """Scissor cut: keep a point every few dp, push it along the normal. Straight facets."""
    n = len(pts)
    out, i, o = [], 0, 0.0
    while i < n:
        a, b = pts[(i - 2) % n], pts[(i + 2) % n]
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1.0
        o = max(-amp, min(amp, o * 0.5 + rng.uniform(-amp, amp)))
        out.append((pts[i][0] + ty / ln * o, pts[i][1] - tx / ln * o))
        i += max(2, int(rng.uniform(*spacing)))
    return out


def ellipse_pts(cx, cy, rx, ry, a0=0.0, a1=360.0, step=1.0):
    k = max(8, int(math.pi * (rx + ry) * abs(a1 - a0) / 360 / step))
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / k)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / k))) for i in range(k + 1)]


def bez(p0, p1, p2, p3, k=24):
    out = []
    for i in range(k + 1):
        t = i / k
        u = 1 - t
        out.append(tuple(u ** 3 * p0[c] + 3 * u * u * t * p1[c] + 3 * u * t * t * p2[c] + t ** 3 * p3[c]
                         for c in (0, 1)))
    return out


def rot(pts, cx, cy, deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]


def shift(pts, dx, dy):
    return [(x + dx, y + dy) for x, y in pts]


def poly_d(pts, close=True):
    d = 'M' + ' '.join('%s %s' % (f(x), f(y)) for x, y in pts[:1])
    d += 'L' + ' '.join('%s %s' % (f(x), f(y)) for x, y in pts[1:])
    return d + ('Z' if close else '')


def star_pts(cx, cy, ro, ri, n=5, a0=-90):
    return [(cx + (ro if i % 2 == 0 else ri) * math.cos(math.radians(a0 + 180 * i / n)),
             cy + (ro if i % 2 == 0 else ri) * math.sin(math.radians(a0 + 180 * i / n)))
            for i in range(2 * n)]


def soften(pts, rounds=1, k=0.25, closed=True):
    """Chaikin corner cutting: round, friendly shapes."""
    for _ in range(rounds):
        out = []
        n = len(pts)
        for i in range(n if closed else n - 1):
            a, b = pts[i], pts[(i + 1) % n]
            out.append((a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k))
            out.append((a[0] + (b[0] - a[0]) * (1 - k), a[1] + (b[1] - a[1]) * (1 - k)))
        pts = out
    return pts


def lift(c, k=0.10):
    """Colour lifted toward white by k (dark mode accents, style guide section 4)."""
    v = [int(c[i:i + 2], 16) for i in (1, 3, 5)]
    return '#%02X%02X%02X' % tuple(round(x + (255 - x) * k) for x in v)


def pill_inside(bx, by, bw, bh):
    """Distance from a point inside a pill to its outline (for edge-only hatching)."""
    r = bh / 2
    cy = by + r

    def d(x, y):
        cx = min(max(x, bx + r), bx + bw - r)
        return r - math.hypot(x - cx, y - cy)
    return d


def in_poly(x, y, pts):
    c = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            c = not c
        j = i
    return c


# ---------------------------------------------------------------- the pencil

class Pencil:
    """Collects SVG elements. All randomness comes from one seeded generator."""

    def __init__(self, seed=1, uid=None, scale=1.0, dark=False):
        self.rng = random.Random(seed)
        self.dark = dark  # night set: cream line at 70 percent, night paper, second pass at 30 percent
        self.uid = (uid or 'p%d' % seed) + ('n' if dark else '')
        self.s = scale  # < 1 for small doodles: finer wobble and spacing
        self.ink = CREAM_T if dark else INK
        self.cut = CUT_N if dark else CUT
        self.edge = EDGE_N if dark else EDGE
        self.op1 = 0.70 if dark else 0.85
        self.defs, self.out, self.n = [], [], 0

    def r(self, a, b):
        return self.rng.uniform(a, b)

    # --- graphite line

    def _emit(self, dense, w, op, color, gaps):
        """Dense polyline to paths: chunks with their own pressure (width, opacity), thinner at
        both ends like a pen lifted off, a rare 1 to 2 dp gap on long lines."""
        L = [0.0]
        for a, b in zip(dense, dense[1:]):
            L.append(L[-1] + dist(a, b))
        total = L[-1]
        tp = min(7.0 * max(self.s, 0.7), total / 3)
        spans, pos = [(0.0, tp, 0.55)], tp
        while pos < total - tp - 0.5:
            end = min(total - tp, pos + self.r(30, 70))
            spans.append((pos, end, 1.0))
            pos = end
            if gaps and total > 110 * self.s and pos < total - tp - 10 and self.rng.random() < 0.22:
                pos += self.r(1, 1.8)
        spans.append((total - tp, total, 0.55))
        buckets = {}
        for p0, p1, tf in spans:
            i0, i1 = bisect_left(L, p0), bisect_left(L, p1)
            seg = dense[i0:i1 + 1]
            if len(seg) < 2:
                continue
            wd = round(max(0.8, w * tf * self.r(0.8, 1.2)) * 10) / 10
            po = round(min(0.95, op * self.r(0.85, 1.05) * (0.85 if tf < 1 else 1.0)) * 20) / 20
            buckets.setdefault((wd, po), []).append(poly_d(seg, False))
        for (wd, po), ds in sorted(buckets.items()):
            self.out.append('<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-opacity="%s"/>'
                            % (''.join(ds), color, f(wd), ('%.2f' % po).rstrip('0').rstrip('.')))

    def acc(self, c):
        """An accent colour for this set: lifted 10 percent at night."""
        return lift(c) if self.dark else c

    def stroke(self, pts, w=2.0, amp=0.8, color=None, op=None, ext=(0, 0), gaps=True, pass2=True, op2=None):
        """Graphite stroke through pts: pass 1 at `op`, pass 2 offset and fainter (`op2` sets its
        opacity). `ext` is the corner overshoot range in dp applied to both ends of an open line."""
        s = self.s
        color = color or self.ink
        op = self.op1 if op is None else op
        w = max(1.0, w * 0.72)  # soft pencil / dip pen, not a marker
        for k in range(2 if pass2 else 1):
            P = list(pts)
            if ext[1] > 0 and len(P) >= 2:
                for end in (0, 1):
                    a, b = (P[0], P[1]) if end == 0 else (P[-1], P[-2])
                    d = dist(a, b) or 1.0
                    e = self.r(*ext) * (0.7 if k else 1.0) * (self.s if self.s < 1 else 1.0)
                    na = (a[0] + (a[0] - b[0]) / d * e, a[1] + (a[1] - b[1]) / d * e)
                    if end == 0:
                        P[0] = na
                    else:
                        P[-1] = na
            if k:
                ang = self.r(0, math.tau)
                off = self.r(0.4, 0.8) * s
                P = shift(P, math.cos(ang) * off, math.sin(ang) * off)
            dense = wobble(self.rng, P, amp * s * (1.2 if k else 1.0), (12 * s, 20 * s))
            if k:
                t = int(self.r(0, 3 * s))
                dense = dense[t:len(dense) - int(self.r(0, 3 * s))] or dense
            o2 = 0.0
            if k:
                o2 = self.r(0.35, 0.45)
                if op2 is not None:
                    o2 = op2 + self.r(-0.03, 0.03)
                elif self.dark:
                    o2 *= 0.7
            self._emit(dense, w * (0.8 if k else 1.0), op if k == 0 else o2, color,
                       gaps and k == 0)

    def side(self, a, b, **kw):
        kw.setdefault('ext', (1, 3))
        self.stroke([a, b], **kw)

    def sides(self, corners, **kw):
        for i in range(len(corners)):
            self.side(corners[i], corners[(i + 1) % len(corners)], **kw)

    def loop(self, pts, overlap=(3, 7), **kw):
        """Closed outline drawn as a pencil loop: starts at a random point, overshoots past it."""
        P = resample(pts, 1.5, closed=True)
        i = int(self.r(0, len(P)))
        P = P[i:] + P[:i]
        extra = int(self.r(*overlap) / 1.5) + 1
        self.stroke(P + P[1:1 + extra], ext=(0, 0), **kw)

    def ring(self, cx, cy, rx, ry, turns=1.08, drift=0.06, **kw):
        """Hand-drawn circle: does not close exactly, overshoots."""
        a0 = self.r(0, 360)
        pts = []
        k = int(math.pi * (rx + ry) * turns)
        for i in range(k + 1):
            t = i / k * turns
            sc = 1 + drift * t
            a = math.radians(a0 + 360 * t)
            pts.append((cx + rx * sc * math.cos(a), cy + ry * sc * math.sin(a)))
        self.stroke(pts, **kw)

    # --- paper

    def hatch(self, clip, bbox, color, angle=-20, gap=3.0, w=1.4, op=(0.55, 0.75),
              dist_fn=None, depth=(0, 1e9), keep=None):
        """Parallel strokes at `angle`, clipped by an SVG clipPath (clip = list of points).
        Each stroke is broken into 1 to 3 pieces. dist_fn(x, y) limits hatching to a band
        of random depth along an edge; keep(x, y) is an extra test."""
        self.n += 1
        cid = '%sk%d' % (self.uid, self.n)
        self.defs.append('<clipPath id="%s"><path d="%s"/></clipPath>' % (cid, poly_d(clip)))
        x0, y0, x1, y1 = bbox
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        H = math.hypot(x1 - x0, y1 - y0) / 2 + 2
        a = math.radians(angle)
        dx, dy = math.cos(a), math.sin(a)
        nx, ny = -dy, dx
        buckets = {}
        t = -H
        while t < H:
            t += gap * self.r(0.85, 1.15)
            lim = self.r(*depth)
            run, runs = [], []
            for i in range(int(2 * H)):
                s = -H + i
                x, y = cx + nx * t + dx * s, cy + ny * t + dy * s
                ok = x0 - 1 <= x <= x1 + 1 and y0 - 1 <= y <= y1 + 1
                if ok and dist_fn is not None and dist_fn(x, y) > lim:
                    ok = False
                if ok and keep is not None and not keep(x, y):
                    ok = False
                if ok:
                    run.append((x, y))
                elif run:
                    runs.append(run)
                    run = []
            if run:
                runs.append(run)
            for run in runs:
                L = len(run)
                if L < 4:
                    continue
                pieces = self.rng.choice((1, 1, 2, 2, 3)) if L > 14 else 1
                cuts = sorted(self.r(0.15, 0.85) for _ in range(pieces - 1))
                bounds = [0.0] + cuts + [1.0]
                for k in range(pieces):
                    i0 = int(bounds[k] * L) + (int(self.r(0, 2.5)) if k else 0)
                    i1 = int(bounds[k + 1] * L) - (int(self.r(1, 3)) if k < pieces - 1 else int(self.r(0, 2)))
                    if i1 - i0 < 3:
                        continue
                    p0, p1 = run[i0], run[min(i1, L - 1)]
                    m = ((p0[0] + p1[0]) / 2 + nx * self.r(-0.45, 0.45), (p0[1] + p1[1]) / 2 + ny * self.r(-0.45, 0.45))
                    key = (round(self.r(*op) * 20) / 20, round(w * self.r(0.85, 1.15) * 5) / 5)
                    buckets.setdefault(key, []).append('M%s %sQ%s %s %s %s' % (f(p0[0]), f(p0[1]), f(m[0]), f(m[1]), f(p1[0]), f(p1[1])))
        paths = ['<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-opacity="%s"/>'
                 % (''.join(ds), color, f(wd), ('%.2f' % o).rstrip('0').rstrip('.'))
                 for (o, wd), ds in sorted(buckets.items())]
        self.out.append('<g clip-path="url(#%s)">%s</g>' % (cid, ''.join(paths)))

    def tint(self, pts, color, op=0.25):
        """Flat see-through wash. It is nudged 0.8 to 1.6 dp off the shape and clipped by it, so
        it misses the outline in places and never spills over."""
        self.n += 1
        cid = '%sw%d' % (self.uid, self.n)
        self.defs.append('<clipPath id="%s"><path d="%s"/></clipPath>' % (cid, poly_d(pts)))
        a, m = self.r(0, math.tau), self.r(0.8, 1.6)
        self.out.append('<g clip-path="url(#%s)"><path d="%s" fill="%s" fill-opacity="%s"/></g>'
                        % (cid, poly_d(shift(pts, math.cos(a) * m, math.sin(a) * m)), color,
                           ('%.2f' % op).rstrip('0').rstrip('.')))

    def shade(self, clip, bbox, color, gap=3.6, w=1.0, op=(0.28, 0.42), **hk):
        """Second, lighter hatch crossing the first at about 60 degrees, only on the side away
        from the light (light from the top left, so bottom right)."""
        x0, y0, x1, y1 = bbox
        cx, cy, W, H = (x0 + x1) / 2, (y0 + y1) / 2, max(1.0, x1 - x0), max(1.0, y1 - y0)
        th = self.r(0.0, 0.12)
        self.hatch(clip, bbox, color, angle=40, gap=gap, w=w, op=op,
                   keep=lambda x, y: (x - cx) / W + (y - cy) / H > th, **hk)

    def paper(self, pts, fill=None, sliver=(1, 2)):
        if sliver:
            self.out.append('<path d="%s" fill="%s"/>' % (poly_d(shift(pts, *sliver)), self.edge))
        self.out.append('<path d="%s" fill="%s"/>' % (poly_d(pts), fill or self.cut))

    def calm_loop(self, pts, start=None, over=(1.5, 2.5), w=1.8, amp=0.5, op2=0.3):
        """One calm closed outline: pass 1, a light pass 2, and a small overshoot at one corner only.
        `start` (x, y) picks the point nearest to it as the pen's start and stop."""
        P = resample(pts, 1.0, closed=True)[:-1]
        if start is not None:
            i = min(range(len(P)), key=lambda j: dist(P[j], start))
            P = P[i:] + P[:i]
        extra = P[1:1 + int(self.r(*over))]
        self.stroke(P + [P[0]] + extra, w=w, amp=amp, ext=(0, 0), op2=op2, gaps=False)

    def hole(self, hx, hy, r=2.6):
        """A clean punched hole: edge-colour disc and one ring. Draw strings before the ring."""
        self.out.append('<path d="%s" fill="%s"/>' % (poly_d(ellipse_pts(hx, hy, r, r)), self.edge))

    def hole_ring(self, hx, hy, r=2.6):
        self.stroke(ellipse_pts(hx, hy, r, r), w=1.5, amp=0.1, ext=(0, 0), pass2=False, gaps=False, op=self.op1)

    def string(self, p0, p3, bow=0.8):
        """A pencil string from p0 to p3, ending exactly on both points."""
        k = 1 if self.rng.random() < 0.5 else -1
        dx, dy = p3[0] - p0[0], p3[1] - p0[1]
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln, dx / ln
        b = k * bow
        c1 = (p0[0] + dx / 3 + nx * b, p0[1] + dy / 3 + ny * b)
        c2 = (p0[0] + dx * 2 / 3 - nx * b * 0.6, p0[1] + dy * 2 / 3 - ny * b * 0.6)
        self._emit(bez(p0, c1, c2, p3, 14), 1.3, self.op1 * 0.9, self.ink, False)

    def fill_shape(self, pts, color, smooth=True, paper=CUT, base=0.25, gap=3.0, w=1.4, op=(0.55, 0.75),
                   angle=-20, outline=True, ow=2.0, amp=0.8, inset_pts=None, shading=True, **hk):
        """Coloured shape: paper, base tint, hatching, then the graphite outline."""
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        if paper:
            self.out.append('<path d="%s" fill="%s"/>' % (poly_d(pts), paper))
        self.tint(pts, color, base)
        box = (min(xs), min(ys), max(xs), max(ys))
        self.hatch(inset_pts or pts, box, color, angle=angle, gap=gap, w=w, op=op, **hk)
        if shading:
            self.shade(inset_pts or pts, box, color, gap=gap * 1.2, w=w * 0.8)
        if outline:
            if smooth:
                self.loop(pts, w=ow, amp=amp)
            else:
                self.sides(pts, w=ow, amp=amp)

    def svg(self, w, h):
        return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'
                '<defs>%s</defs><g stroke-linecap="round" stroke-linejoin="round">%s</g></svg>\n'
                % (w, h, w, h, ''.join(self.defs), ''.join(self.out)))


# ---------------------------------------------------------------- cut-outs

def cut_rrect(p, x, y, w, h, r, amp=0.9):
    return jitter_poly(p.rng, rrect_pts(x, y, w, h, r), amp)


def inset(x, y, w, h, r, d=1.5):
    rr = tuple(max(0, v - d) for v in r) if isinstance(r, (tuple, list)) else max(0, r - d)
    return rrect_pts(x + d, y + d, w - 2 * d, h - 2 * d, rr, 2.0)


def _cutout(p, x, y, w, h, r, fill=None, amp=0.9, sliver=(1, 2)):
    poly = cut_rrect(p, x, y, w, h, r, amp)
    p.paper(poly, fill, sliver)
    return poly


def card(w=320, h=120, seed=1, dark=False):
    p = Pencil(seed, 'card%d' % seed, dark=dark)
    x, y, bw, bh = 2, 2, w - 5, h - 6
    poly = _cutout(p, x, y, bw, bh, 18)
    p.loop(poly, w=2.0, amp=1.1)
    return p.svg(w, h)


def card_small(w=110, h=140, seed=2, dark=False):
    p = Pencil(seed, 'cs%d' % seed, dark=dark)
    poly = _cutout(p, 2, 2, w - 5, h - 6, 14)
    p.loop(poly, w=2.0, amp=1.0)
    return p.svg(w, h)





def button_primary(w=232, h=52, seed=3, dark=False):
    """ONE pill: a soft cottage wash, light hatching only in a band of 6 to 10 dp inside the outline
    (and a lighter cross layer at the lower right), and the label straight on the calm middle."""
    p = Pencil(seed, 'bp%d' % seed, dark=dark)
    bx, by, bw, bh = 2, 2, w - 5, h - 6
    poly = _cutout(p, bx, by, bw, bh, bh / 2, sliver=None if dark else (1, 2))
    p.tint(poly, COTTAGE, 0.50 if dark else 0.32)
    band = dict(dist_fn=pill_inside(bx, by, bw, bh), depth=(6, 10))
    box = (bx, by, bx + bw, by + bh)
    clip = inset(bx, by, bw, bh, bh / 2)
    p.hatch(clip, box, p.acc(COTTAGE), gap=3.2, w=1.3, op=(0.45, 0.65), **band)
    p.shade(clip, box, p.acc(COTTAGE), gap=3.8, w=1.0, op=(0.25, 0.4), **band)
    p.calm_loop(poly, start=(bx + bw * 0.9, by + bh), w=2.0, amp=0.8, op2=0.3)
    return p.svg(w, h)


def button_secondary(w=200, h=52, seed=4, dark=False):
    p = Pencil(seed, 'bs%d' % seed, dark=dark)
    poly = _cutout(p, 2, 2, w - 5, h - 6, (h - 6) / 2, sliver=None if dark else (1, 2))
    p.calm_loop(poly, start=(w * 0.9, h - 4), w=2.0, amp=0.8, op2=0.3)
    return p.svg(w, h)


def chip(w=96, h=32, seed=5, dark=False):
    p = Pencil(seed, 'ch%d' % seed, dark=dark)
    poly = _cutout(p, 2, 2, w - 5, h - 6, (h - 6) / 2, amp=0.7, sliver=None if dark else (1, 2))
    p.calm_loop(poly, start=(w * 0.9, h - 4), w=1.8, amp=0.6, op2=0.3)
    return p.svg(w, h)


def chip_selected(w=104, h=32, seed=6, dark=False):
    """One pill: a soft lavender wash with hatching at the edge only; the tick and label sit on the wash."""
    p = Pencil(seed, 'cx%d' % seed, dark=dark)
    bx, by, bw, bh = 2, 2, w - 5, h - 6
    poly = _cutout(p, bx, by, bw, bh, bh / 2, amp=0.7, sliver=None if dark else (1, 2))
    p.tint(poly, LAVENDER, 0.38 if dark else 0.30)
    band = dict(dist_fn=pill_inside(bx, by, bw, bh), depth=(2.5, 4.5))
    box = (bx, by, bx + bw, by + bh)
    clip = inset(bx, by, bw, bh, bh / 2)
    p.hatch(clip, box, p.acc(LAVENDER), gap=3.0, w=1.2, op=(0.4, 0.6), **band)
    p.calm_loop(poly, start=(w * 0.9, h - 4), w=1.8, amp=0.6, op2=0.3)
    return p.svg(w, h)


def text_field(w=280, h=44, seed=7, dark=False):
    p = Pencil(seed, 'tf%d' % seed, dark=dark)
    poly = _cutout(p, 2, 2, w - 5, h - 8, 6, amp=0.7, sliver=None if dark else (1, 2))
    y = h - 8
    p.stroke([(6, y), (w - 8, y + p.r(-0.6, 0.6))], w=2.0, amp=0.9, ext=(1, 3))
    return p.svg(w, h)


def tab(w=84, h=36, seed=8, active=False, dark=False):
    p = Pencil(seed, ('ta' if active else 'tb') + str(seed), dark=dark)
    x, y, bw, bh = 2, 2, w - 4, h - 2
    r = (10, 10, 0, 0)
    poly = cut_rrect(p, x, y, bw, bh, r, 0.7)
    p.paper(poly, None, (1, 0) if not dark else None)
    if active:
        band = lambda px, py: py - y
        p.hatch(inset(x, y, bw, bh, r), (x, y, x + bw, y + bh), p.acc(LAVENDER), gap=2.8, w=1.4,
                op=(0.6, 0.8), dist_fn=band, depth=(8, 15))
    pts = [(x, y + bh), (x, y + 10)] + ellipse_pts(x + 10, y + 10, 10, 10, 180, 270)[1:] + \
          [(x + bw - 10, y)] + ellipse_pts(x + bw - 10, y + 10, 10, 10, 270, 360)[1:] + [(x + bw, y + bh)]
    p.stroke(pts, w=2.0, amp=0.8, ext=(0, 0), op2=0.3)
    return p.svg(w, h)


def tab_active(w=84, h=44, seed=9, dark=False):
    return tab(w, h, seed, True, dark)


def tape_body(p, cx, cy, w=64, h=22, deg=-3):
    """A strip of tape: zigzag ends, see-through tint, pencil on the long edges only."""
    x0, y0 = cx - w / 2, cy - h / 2
    zig = 2.0
    left = [(x0 + (zig if i % 2 else 0), y0 + h * i / 5) for i in range(6)]
    right = [(x0 + w - (zig if i % 2 else 0), y0 + h * i / 5) for i in range(6)][::-1]
    poly = rot(left + right, cx, cy, deg)
    p.out.append('<path d="%s" fill="%s" fill-opacity="0.85"/>' % (poly_d(poly), '#F2DE9E'))
    p.hatch(poly, (cx - w, cy - w, cx + w, cy + w), LAMP, angle=-20 + deg, gap=3.4, w=1.2, op=(0.3, 0.5))
    top = rot([(x0 + 1, y0), (x0 + w - 1, y0)], cx, cy, deg)
    bot = rot([(x0 + 1, y0 + h), (x0 + w - 1, y0 + h)], cx, cy, deg)
    p.stroke(top, w=1.3, amp=0.5, op=0.6, ext=(0, 0), pass2=False)
    p.stroke(bot, w=1.3, amp=0.5, op=0.6, ext=(0, 0), pass2=False)


def tape(w=72, h=28, seed=10):
    p = Pencil(seed, 'tp%d' % seed)
    tape_body(p, w / 2, h / 2, w - 10, h - 6, -4)
    return p.svg(w, h)


def pin(w=24, h=32, seed=11):
    p = Pencil(seed, 'pn%d' % seed)
    p.stroke([(12, 16), (12.8, h - 2)], w=1.6, amp=0.3, ext=(0, 0), pass2=False)
    head = ellipse_pts(12, 10, 8, 8)
    p.fill_shape(head, COTTAGE, gap=2.4, w=1.3, op=(0.6, 0.85), base=0.3, ow=1.8, amp=0.4)
    p.stroke(ellipse_pts(12, 10, 4.6, 4.6, 200, 280), w=1.3, amp=0.2, color=CUT, op=0.8, ext=(0, 0), pass2=False)
    return p.svg(w, h)


def _note(color_key, w, h, seed):
    p = Pencil(seed, 'n%s%d' % (color_key[:2], seed))
    x, y, bw, bh = 6, 14, w - 13, h - 22
    poly = cut_rrect(p, x, y, bw, bh, 2, 0.6)
    p.paper(poly, TINT[color_key], (1, 2))
    edge = lambda px, py: min(px - x, x + bw - px, py - y, y + bh - py)
    p.hatch(inset(x, y, bw, bh, 2), (x, y, x + bw, y + bh), ACCENT[color_key], gap=3.0, w=1.4,
            op=(0.45, 0.65), dist_fn=edge, depth=(6, 16))
    p.sides([(x, y), (x + bw, y), (x + bw, y + bh), (x, y + bh)], w=1.8, amp=0.7)
    tape_body(p, w / 2 + p.r(-4, 4), y + 1, 64, 22, 0)
    return p.svg(w, h)


def note_lamp(w=240, h=220, seed=12):
    return _note('lamp', w, h, seed)


def note_lavender(w=240, h=220, seed=13):
    return _note('lavender', w, h, seed)


def note_spruce(w=240, h=220, seed=14):
    return _note('spruce', w, h, seed)


def note_heart(w=240, h=220, seed=15):
    return _note('heart', w, h, seed)


def plank(w=360, h=28, seed=16):
    p = Pencil(seed, 'pl%d' % seed)
    x, y, bw, bh = 2, 2, w - 4, h - 4
    poly = cut_rrect(p, x, y, bw, bh, 2, 0.6)
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(poly), CUT))
    p.tint(poly, PLANK, 0.42)
    box = (x, y, x + bw, y + bh)
    p.hatch(inset(x, y, bw, bh, 2), box, PLANK, angle=-3, gap=2.8, w=1.5, op=(0.55, 0.78))
    p.shade(inset(x, y, bw, bh, 2), box, PLANK_DARK, gap=3.4)
    p.hatch(inset(x, y, bw, bh, 2), box, PLANK_DARK, angle=-3, gap=2.4, w=1.4, op=(0.5, 0.7),
            dist_fn=lambda px, py: y + bh - py, depth=(4, 7))
    for _ in range(4):
        gx = p.r(x + 10, x + bw - 80)
        gy = p.r(y + 5, y + bh - 8)
        p.stroke([(gx, gy), (gx + p.r(40, 110), gy + p.r(-1.5, 1.5))], w=1.0, amp=0.5, color=PLANK_DARK,
                 op=0.4, ext=(0, 0), pass2=False)
    kx = p.r(120, w - 120)
    p.stroke(ellipse_pts(kx, y + bh / 2 - 1, 5, 3), w=1.0, amp=0.2, color=PLANK_DARK, op=0.5, ext=(0, 0), pass2=False)
    p.side((x, y), (x + bw, y), w=1.6, amp=0.7, op=0.8)
    p.side((x, y), (x, y + bh), w=1.6, amp=0.5)
    p.side((x + bw, y), (x + bw, y + bh), w=1.6, amp=0.5)
    p.side((x, y + bh), (x + bw, y + bh), w=2.8, amp=0.8, op=0.95)
    for nx in (16, w - 16):
        ny = y + bh / 2 - 2
        p.out.append('<circle cx="%s" cy="%s" r="2.6" fill="%s" fill-opacity="0.35"/>' % (f(nx), f(ny), INK))
        p.stroke(ellipse_pts(nx, ny, 2.6, 2.4), w=1.3, amp=0.2, ext=(0, 0), pass2=False)
        p.stroke([(nx - 1.4, ny + 1), (nx + 1.4, ny - 1)], w=1.0, amp=0.1, ext=(0, 0), pass2=False)
    return p.svg(w, h)


def _tag_body(p, x, y, bw, bh, r, holes, hole_y, strings):
    """A paper tag: rounded, one calm outline, clean holes. `strings` is a list of
    (hole x, top point) pairs; each string ends exactly on its hole centre."""
    poly = jitter_poly(p.rng, rrect_pts(x, y, bw, bh, (r, r, r * 0.6, r * 0.6)), 0.5)
    p.paper(poly, None, None)
    for hx in holes:
        p.hole(hx, hole_y)
    for hx, top in strings:
        p.string((hx, hole_y), top)
    for hx in holes:
        p.hole_ring(hx, hole_y)
    p.calm_loop(poly, start=(x + bw, y + bh), w=1.8, amp=0.5, op2=0.3)


def tag(w=104, h=54, seed=17, dark=False):
    """Name tag with one hole at the top centre and a short string that ends on the hole."""
    p = Pencil(seed, 'tg%d' % seed, dark=dark)
    cx = w / 2
    hy = 13.5
    _tag_body(p, 2, 8, w - 4, h - 10, 9, [cx], hy, [(cx, (cx + 0.3, 0))])
    return p.svg(w, h)


def title_tag(w=220, h=64, seed=18, dark=False):
    """Page title: two holes, 22 dp in from each side, a string from each hole up to the page top."""
    p = Pencil(seed, 'tt%d' % seed, dark=dark)
    x, y, bw, bh = 2, 18, w - 4, h - 20
    hx0, hx1 = x + 22, x + bw - 22
    hy = y + 10
    _tag_body(p, x, y, bw, bh, 12, [hx0, hx1], hy, [(hx0, (hx0 + 5, 0)), (hx1, (hx1 - 5, 0))])
    return p.svg(w, h)


def icon_button(w=44, h=44, seed=23, dark=False):
    """Round paper cut-out for + - heart back: 44 dp hit area, no sliver."""
    p = Pencil(seed, 'ib%d' % seed, dark=dark)
    poly = jitter_poly(p.rng, resample(ellipse_pts(w / 2, h / 2, w / 2 - 3, h / 2 - 3), 1.0, closed=True), 0.5)
    p.paper(poly, None, None)
    p.calm_loop(poly, start=(w * 0.8, h * 0.85), w=1.8, amp=0.5, op2=0.3)
    return p.svg(w, h)


def badge(w=28, h=28, seed=19):
    p = Pencil(seed, 'bd%d' % seed)
    pts = ellipse_pts(w / 2, h / 2, w / 2 - 3, h / 2 - 3)
    p.fill_shape(pts, LAMP, gap=2.8, w=1.3, op=(0.6, 0.8), base=0.35, ow=1.8, amp=0.4)
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(ellipse_pts(w / 2, h / 2, w / 2 - 7.5, h / 2 - 8.5)), CUT))
    return p.svg(w, h)


def nav_strip(w=390, h=84, seed=20, dark=False):
    p = Pencil(seed, 'nv%d' % seed, dark=dark)
    rng = p.rng
    top, xs, y, pts = 8, 0, 8.0, []
    while xs < w:
        y = max(top - 3, min(top + 3, y + rng.uniform(-1.6, 1.6)))
        pts.append((xs, y))
        xs += rng.uniform(2.5, 6)
    pts.append((w, y))
    rim = [(x_, yy - rng.uniform(1.0, 2.8)) for x_, yy in pts]
    if not dark:
        p.out.append('<path d="%s" fill="%s"/>' % (poly_d(rim + [(w, h), (0, h)]), p.edge))
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(pts + [(w, h), (0, h)]), p.cut))
    p.stroke([(px, py + 0.6) for px, py in pts[::2]], w=1.0, amp=0.2, op=0.55 if dark else 0.4, ext=(0, 0), pass2=False)
    for _ in range(26):
        i = rng.randrange(len(pts))
        fx, fy = pts[i]
        p.out.append('<path d="M%s %sl%s %s" stroke="%s" stroke-width="0.8" stroke-opacity="0.35" fill="none"/>'
                     % (f(fx), f(fy - 0.5), f(rng.uniform(1, 3)), f(rng.uniform(-1.5, 0.5)), p.ink))
    return p.svg(w, h)


def divider(w=300, h=6, seed=21, dark=False):
    p = Pencil(seed, 'dv%d' % seed, dark=dark)
    p.stroke([(8, h / 2), (w - 8, h / 2 + p.r(-0.5, 0.5))], w=1.6, amp=0.9, ext=(0, 2))
    return p.svg(w, h)


# ---------------------------------------------------------------- mug

def draw_mug(p, x, y, w, h, color, face=False):
    """Pencil mug: tapered body, ellipse rim, handle on the right, cream band."""
    bw = w * 0.86
    ins = (w - bw) / 2
    ry = h * 0.11
    r = 9 * p.s if p.s < 1 else 10
    body = [(x, y)]
    body += [(x + ins * 0.3, y + h * 0.5)]
    body += bez((x + ins, y + h - r * 1.6), (x + ins + 2, y + h - 2), (x + ins + r, y + h), (x + ins + r + 4, y + h), 8)[:]
    body += [(x + w - ins - r - 4, y + h)]
    body += bez((x + w - ins - r, y + h), (x + w - ins - 2, y + h - 2), (x + w - ins, y + h - r * 1.6), (x + w - ins * 0.3, y + h * 0.5), 8)
    body += [(x + w, y)]
    body += ellipse_pts(x + w / 2, y, w / 2, ry, 0, 180)[::-1][:0]
    # handle ring
    hw = w * 0.3
    outer = bez((x + w - 1, y + h * 0.2), (x + w + hw, y + h * 0.12), (x + w + hw, y + h * 0.78), (x + w - ins * 0.6, y + h * 0.74))
    inner = bez((x + w - ins * 0.6 - 1, y + h * 0.6), (x + w + hw * 0.35, y + h * 0.62), (x + w + hw * 0.35, y + h * 0.33), (x + w - 1.5, y + h * 0.34))
    handle = outer + inner
    p.fill_shape(handle, color, gap=2.6, w=1.3, op=(0.6, 0.8), ow=1.8, amp=0.4)
    body_poly = resample(body, 1.0, closed=True)
    xs = [q[0] for q in body_poly]
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(body_poly), CUT))
    p.tint(body_poly, color, 0.28)
    p.hatch(body_poly, (min(xs), y - 2, max(xs), y + h), color, gap=3.0, w=1.5, op=(0.58, 0.78))
    p.shade(body_poly, (min(xs), y - 2, max(xs), y + h), color)
    # cream band
    by0, by1 = y + h * 0.36, y + h * 0.56
    lx = lambda yy: x + ins * 0.3 * (yy - y) / (h * 0.5) if yy < y + h * 0.5 else x + ins * 0.3
    band = [(lx(by0) + 1, by0), (x + w - (lx(by0) - x) - 1, by0 + 0.4), (x + w - (lx(by1) - x) - 1, by1), (lx(by1) + 1, by1 + 0.3)]
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(band), CUT))
    p.side(band[0], band[1], w=1.2, amp=0.4, op=0.6, ext=(0, 1))
    p.side(band[3], band[2], w=1.2, amp=0.4, op=0.6, ext=(0, 1))
    p.loop(body_poly, w=2.0, amp=0.8 * p.s)
    rim = ellipse_pts(x + w / 2, y, w / 2, ry)
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(rim), CUT))
    p.tint(rim, color, 0.12)
    p.ring(x + w / 2, y, w / 2, ry, w=1.8, amp=0.4, turns=1.05, drift=0.02)
    if face:
        cx, ey = x + w / 2, y + h * 0.4
        for ex in (cx - w * 0.2, cx + w * 0.2):
            p.stroke(ellipse_pts(ex, ey - 1, 3.4, 2.4, 20, 160), w=1.5, amp=0.1, ext=(0, 0), pass2=False)
        p.stroke(ellipse_pts(cx, ey + 4, 2.6, 2.0, 20, 160), w=1.4, amp=0.1, ext=(0, 0), pass2=False)


def mug_placeholder(w=96, h=92, seed=22, color=COTTAGE, name=''):
    p = Pencil(seed, 'mg%s%d' % (name[:3], seed))
    draw_mug(p, 16, 16, 56, 64, color)
    return p.svg(w, h)


def mug_placeholder_cottage(w=96, h=92, seed=22):
    return mug_placeholder(w, h, seed, COTTAGE, 'cot')


def mug_placeholder_lavender(w=96, h=92, seed=23):
    return mug_placeholder(w, h, seed, LAVENDER, 'lav')


# ---------------------------------------------------------------- doodles (48 viewBox)

def _d(seed, name):
    return Pencil(seed, 'd%s%d' % (name[:3], seed), 0.6)


def steam_curl(seed=31):
    p = _d(seed, 'steam')
    for i, (x0, col, op) in enumerate(((15, INK, 0.8), (26, LAVENDER, 0.95), (37, INK, 0.7))):
        top = 6 + i * 3
        pts = [(x0 + 4.5 * math.sin(t / 8 * math.tau * 0.9 + i), 44 - (44 - top) * t / 8) for t in range(9)]
        p.stroke(pts, w=1.8, amp=0.4, color=col, op=op, ext=(0, 0), gaps=False)
    return p.svg(48, 48)


def stars_burst(seed=32):
    p = _d(seed, 'stars')
    for (cx, cy, ro) in ((32, 12, 11), (11, 25, 8), (47, 36, 7.5), (22, 51, 6)):
        pts = soften(star_pts(cx, cy, ro, ro * 0.5, 5, -90 + p.r(-12, 12)), 2, 0.2)
        p.fill_shape(pts, LAMP, smooth=True, gap=2.0, w=1.1, op=(0.6, 0.85), base=0.35, ow=1.6, amp=0.2)
    for (x0, y0, x1, y1) in ((10, 6, 14, 10), (50, 20, 56, 20), (4, 42, 8, 38), (38, 56, 38, 61), (20, 5, 20, 1)):
        p.stroke([(x0, y0), (x1, y1)], w=1.6, amp=0.1, ext=(0, 0), pass2=False)
    return p.svg(64, 64)


def sleepy_mug(seed=33):
    p = _d(seed, 'sleepy')
    draw_mug(p, 6, 16, 38, 34, COTTAGE, face=True)
    for i, (zx, zy, zs) in enumerate(((46, 14, 5), (52, 6, 3.5))):
        p.stroke([(zx, zy), (zx + zs, zy), (zx, zy + zs), (zx + zs, zy + zs)], w=1.5, amp=0.1, ext=(0, 0), pass2=False)
    p.stroke([(6, 54), (50, 54)], w=1.6, amp=0.4, ext=(0, 2))
    return p.svg(64, 60)


def mountain(seed=34):
    """Two soft hills over a few lines of sea, a low sun."""
    p = _d(seed, 'mount')
    sun = ellipse_pts(36, 11, 5, 5)
    p.fill_shape(sun, LAMP, gap=2.0, w=1.1, ow=1.5, amp=0.2)
    back = soften([(0, 38), (12, 16), (27, 30), (36, 20), (47, 38)], 2, 0.2)
    p.fill_shape(back, LAVENDER, smooth=True, gap=2.6, w=1.2, ow=1.7, amp=0.3)
    front = soften([(6, 38), (24, 7), (42, 38)], 2, 0.2)
    p.fill_shape(front, SPRUCE, smooth=True, gap=2.6, w=1.2, ow=1.8, amp=0.3)
    for yy, x0, x1 in ((41.5, 4, 30), (45, 14, 43)):
        pts = [(x0 + (x1 - x0) * t / 8, yy + 1.1 * math.sin(t * 1.6)) for t in range(9)]
        p.stroke(pts, w=1.5, amp=0.15, color=LAVENDER, op=0.9, ext=(0, 0), pass2=False)
    return p.svg(48, 48)


def box(seed=35):
    p = _d(seed, 'box')
    front = [(6, 20), (34, 20), (34, 42), (6, 42)]
    side = [(34, 20), (43, 14), (43, 36), (34, 42)]
    top = [(6, 20), (15, 14), (43, 14), (34, 20)]
    p.fill_shape(front, PLANK, smooth=False, gap=2.4, w=1.2, ow=1.8, amp=0.3)
    p.fill_shape(side, PLANK, smooth=False, gap=2.2, w=1.2, ow=1.8, amp=0.3, base=0.4)
    p.fill_shape(top, PLANK, smooth=False, gap=3.2, w=1.0, ow=1.8, amp=0.3, base=0.12, op=(0.3, 0.45))
    p.side((20, 20), (20, 28), w=1.5, amp=0.2, ext=(0, 0))
    p.side((15, 14), (24, 20), w=1.3, amp=0.1, op=0.5, ext=(0, 0), pass2=False)
    return p.svg(48, 48)


def cup(seed=36):
    p = _d(seed, 'cup')
    handle = bez((32, 19), (44, 15), (44, 33), (31, 30))
    p.stroke(handle, w=2.4, amp=0.2, color=COTTAGE, op=0.85, ext=(0, 0), pass2=False)
    p.stroke(handle, w=1.0, amp=0.2, color=INK, op=0.7, ext=(0, 0), pass2=False)
    bowl = [(8, 16)] + bez((8, 16), (8, 33), (14, 37), (21, 37), 10)[1:] + bez((21, 37), (28, 37), (34, 33), (34, 16), 10)[1:]
    p.fill_shape(resample(bowl, 1.0, closed=True), COTTAGE, gap=2.4, w=1.2, ow=1.8, amp=0.3)
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(ellipse_pts(21, 16, 13, 3.2)), CUT))
    p.ring(21, 16, 13, 3.2, w=1.5, amp=0.2, turns=1.05, drift=0.02)
    sau = ellipse_pts(21, 40, 19, 4)
    p.fill_shape(sau, LAVENDER, gap=2.6, w=1.1, op=(0.5, 0.7), ow=1.7, amp=0.2)
    return p.svg(48, 48)


def globe(seed=37):
    p = _d(seed, 'globe')
    c = ellipse_pts(24, 22, 16, 16)
    p.fill_shape(c, LAVENDER, gap=2.4, w=1.2, ow=1.8, amp=0.3)
    land = [(14, 16), (20, 12), (25, 15), (22, 21), (17, 24), (13, 21)]
    land2 = [(28, 24), (34, 22), (36, 28), (31, 33), (27, 30)]
    for L_ in (land, land2):
        p.fill_shape(resample(L_, 1.0, closed=True), SPRUCE, smooth=True, gap=2.0, w=1.1, ow=1.4, amp=0.2)
    p.stroke(ellipse_pts(24, 22, 6.5, 16, -90, 90), w=1.3, amp=0.1, op=0.7, ext=(0, 0), pass2=False)
    p.stroke(ellipse_pts(24, 22, 6.5, 16, 90, 270), w=1.3, amp=0.1, op=0.4, ext=(0, 0), pass2=False)
    p.stroke(ellipse_pts(24, 22, 16, 16 * 0.001 + 4, 0, 180), w=1.3, amp=0.1, op=0.7, ext=(0, 0), pass2=False)
    p.stroke(ellipse_pts(24, 22, 19.5, 19.5, 40, 140), w=1.7, amp=0.2, ext=(0, 0), pass2=False)
    p.stroke([(24, 42), (24, 44)], w=1.7, amp=0.1, ext=(0, 0), pass2=False)
    p.side((15, 44.5), (33, 44.5), w=2.0, amp=0.2, ext=(0, 1))
    return p.svg(48, 48)


def book(seed=38):
    p = _d(seed, 'book')
    cover = [(3, 14), (24, 18), (45, 14), (45, 38), (24, 42), (3, 38)]
    p.fill_shape(cover, COTTAGE, smooth=False, gap=2.4, w=1.2, ow=1.8, amp=0.3)
    lp = [(6, 11), (24, 15), (24, 38), (6, 34)]
    rp = [(24, 15), (42, 11), (42, 34), (24, 38)]
    for pg in (lp, rp):
        p.out.append('<path d="%s" fill="%s"/>' % (poly_d(pg), CUT))
        p.sides(pg, w=1.5, amp=0.2)
    for i in range(3):
        yy = 18 + i * 4.5
        p.stroke([(9, yy - 1.5), (21, yy + 1.2)], w=1.0, amp=0.1, op=0.5, ext=(0, 0), pass2=False)
        p.stroke([(27, yy + 1.2), (39, yy - 1.5)], w=1.0, amp=0.1, op=0.5, ext=(0, 0), pass2=False)
    rib = [(34, 11.5), (38, 10.5), (38, 21), (36, 18.5), (34, 21)]
    p.fill_shape(rib, LAMP, smooth=False, gap=2.0, w=1.0, ow=1.3, amp=0.1)
    return p.svg(48, 48)


def frame(seed=39):
    p = _d(seed, 'frame')
    outer = [(5, 7), (43, 7), (43, 41), (5, 41)]
    inner = [(12, 14), (36, 14), (36, 34), (12, 34)]
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(outer), CUT))
    p.tint(outer, LAMP, 0.3)
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(inner), CUT))
    cid = 'fr%dk' % seed
    p.defs.append('<clipPath id="%s"><path clip-rule="evenodd" d="%s%s"/></clipPath>' % (cid, poly_d(outer), poly_d(inner)))
    p.n += 1
    p.hatch(outer, (5, 7, 43, 41), LAMP, gap=2.2, w=1.2, op=(0.6, 0.85), keep=lambda x, y: not (12.8 < x < 35.2 and 14.8 < y < 33.2))
    p.sides(outer, w=1.8, amp=0.3)
    p.sides(inner, w=1.3, amp=0.2, op=0.8)
    p.stroke([(14, 32), (21, 21), (26, 28), (29, 24), (34, 32)], w=1.4, amp=0.1, ext=(0, 0), pass2=False)
    p.stroke(ellipse_pts(30.5, 19, 2.2, 2.2), w=1.2, amp=0.1, ext=(0, 0), pass2=False)
    return p.svg(48, 48)


def flower(seed=40):
    p = _d(seed, 'flower')
    p.stroke([(24, 25), (23, 36), (25, 46)], w=1.9, amp=0.3, color=SPRUCE, op=0.9, ext=(0, 0), pass2=False)
    leaf = [(24, 40)] + bez((24, 40), (30, 40), (34, 36), (35, 32), 8)[1:] + bez((35, 32), (29, 32), (25, 35), (24, 40), 8)[1:]
    p.fill_shape(resample(leaf, 1.0, closed=True), SPRUCE, gap=2.0, w=1.1, ow=1.5, amp=0.2)
    for i in range(5):
        a = -90 + i * 72 + 8
        cx, cy = 24 + 8.5 * math.cos(math.radians(a)), 16 + 8.5 * math.sin(math.radians(a))
        pet = ellipse_pts(cx, cy, 6.2, 5.2)
        pet = rot(pet, cx, cy, a)
        p.fill_shape(pet, HEART, gap=2.2, w=1.1, ow=1.5, amp=0.2, base=0.3)
    mid = ellipse_pts(24, 16, 4.2, 4.2)
    p.fill_shape(mid, LAMP, gap=2.0, w=1.1, ow=1.6, amp=0.1)
    return p.svg(48, 48)


def letter(seed=41):
    p = _d(seed, 'letter')
    env = [(5, 12), (43, 12), (43, 38), (5, 38)]
    p.fill_shape(env, LAVENDER, smooth=False, gap=2.6, w=1.2, ow=1.8, amp=0.3, base=0.15, op=(0.3, 0.45))
    flap = [(5, 12), (24, 29), (43, 12)]
    p.out.append('<path d="%s" fill="%s"/>' % (poly_d(flap), CUT))
    p.stroke(flap, w=1.7, amp=0.2, ext=(0, 1.5))
    p.side((5, 38), (19, 25), w=1.2, amp=0.1, op=0.5, ext=(0, 0), pass2=False)
    p.side((43, 38), (29, 25), w=1.2, amp=0.1, op=0.5, ext=(0, 0), pass2=False)
    heart = []
    for i in range(24):
        t = math.tau * i / 24
        heart.append((24 + 0.34 * 16 * math.sin(t) ** 3 / 1.0,
                      26 - 0.3 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))))
    p.fill_shape(heart, HEART, gap=1.8, w=1.0, ow=1.4, amp=0.1, base=0.4)
    return p.svg(48, 48)


KIT = {
    'card': card, 'card-small': card_small, 'button-primary': button_primary,
    'button-secondary': button_secondary, 'chip': chip, 'chip-selected': chip_selected,
    'text-field': text_field, 'tab': tab, 'tab-active': tab_active,
    'note-lamp': note_lamp, 'note-lavender': note_lavender, 'note-spruce': note_spruce,
    'note-heart': note_heart, 'tape': tape, 'pin': pin, 'plank': plank, 'tag': tag,
    'title-tag': title_tag, 'icon-button': icon_button, 'badge': badge, 'nav-strip': nav_strip, 'divider': divider,
    'mug-placeholder-cottage': mug_placeholder_cottage, 'mug-placeholder-lavender': mug_placeholder_lavender,
}
# the night set: written as <name>-dark.svg (night cut-out, cream line at 70 percent, second pass at 30 percent)
DARK = ('card', 'card-small', 'button-primary', 'button-secondary', 'chip', 'chip-selected', 'text-field', 'tab',
        'tab-active', 'tag', 'title-tag', 'icon-button', 'nav-strip', 'divider')
DOODLES = {
    'steam-curl': steam_curl, 'stars-burst': stars_burst, 'sleepy-mug': sleepy_mug, 'mountain': mountain,
    'box': box, 'cup': cup, 'globe': globe, 'book': book, 'frame': frame, 'flower': flower, 'letter': letter,
}


# ---------------------------------------------------------------- output

def _x2(svg):
    import re
    return re.sub(r'(width|height)="(\d+)"', lambda m: '%s="%d"' % (m.group(1), int(m.group(2)) * 2), svg, count=2)


def build_index(root):
    def tile(name, svg, bg=''):
        return '<figure><div class="s"%s>%s</div><figcaption>%s</figcaption></figure>' % (bg, svg, name)

    kit_tiles = ''.join(tile(n, fn()) for n, fn in KIT.items())
    doodle_tiles = ''.join(tile(n, _x2(fn())) for n, fn in DOODLES.items())
    mock_card = card(320, 120, 51)
    mock_btn = button_primary(232, 52, 52)
    chips = [chip(92, 32, 53), chip_selected(104, 32, 54), chip(80, 32, 55)]
    mock_note = note_lamp(240, 220, 56)
    html = '''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Mukihylly pencil kit</title>
<style>
html{background:#F6F1E7}
body{margin:0;padding:28px 32px 48px;position:relative;background:#F6F1E7;color:#2E2A3A;
 font:600 15px/1.35 ui-rounded,"SF Pro Rounded","Nunito",system-ui,sans-serif}
body::after{content:"";position:absolute;inset:0;background:url(../grain.png);background-size:256px 256px;
 opacity:.08;pointer-events:none}
h1{font-size:22px;margin:0 0 4px}h2{font-size:17px;margin:30px 0 10px}
p.n{margin:0 0 6px;font-weight:600}
.grid{display:flex;flex-wrap:wrap;gap:22px 26px;align-items:flex-end}
figure{margin:0}figcaption{font-size:12px;font-weight:700;margin-top:4px}
.s{display:block;line-height:0}.s svg{display:block}
.dark{background:#232838;padding:14px;border-radius:6px;color:#F1EAD8}
.mock{display:flex;gap:40px;align-items:flex-start;flex-wrap:wrap}
.card{position:relative;width:320px;height:120px}.card svg{position:absolute;left:0;top:0}
.card .t{position:absolute;left:24px;top:20px;right:24px;font-size:17px}
.card .t b{display:block;font-size:19px;font-weight:800;margin-bottom:4px}
.btn{position:relative;width:232px;height:52px}.btn svg{position:absolute;left:0;top:0}
.btn span{position:absolute;left:0;right:0;top:0;height:46px;line-height:46px;text-align:center;font-weight:800;font-size:16px;color:#2E2A3A}
.chips{display:flex;gap:8px;margin-top:18px}
.chip{position:relative;height:32px}.chip svg{position:absolute;left:0;top:0}
.chip span{position:relative;display:block;line-height:29px;text-align:center;font-weight:700;font-size:14px}
.note{position:relative;width:240px;height:220px;transform:rotate(-1.5deg);margin-top:6px}
.note svg{position:absolute;left:0;top:0}
.note .t{position:absolute;left:26px;right:24px;top:46px;font-size:16px}
.note .t b{display:block;font-size:19px;font-weight:800;margin-bottom:6px}
</style></head><body>
<h1>Mukihylly pencil kit</h1>
<p class="n">Paper #F6F1E7 with the grain tile at 8 percent. Generated by tools/pencil/kit.py.</p>
<h2>Mock row</h2>
<div class="mock">
 <div><div class="card">%(card)s<div class="t"><b>Blue Rose Mug</b>Owned, 2 copies. On the shelf since spring.</div></div>
  <div class="chips">
   <div class="chip" style="width:92px">%(c0)s<span>Winter</span></div>
   <div class="chip" style="width:104px">%(c1)s<span>Spring</span></div>
   <div class="chip" style="width:80px">%(c2)s<span>Wish</span></div>
  </div></div>
 <div><div class="btn">%(btn)s<span>Add mug</span></div></div>
 <div class="note">%(note)s<div class="t"><b>Tucked away</b>Your backup is saved safely on this phone.</div></div>
</div>
<h2>Kit</h2><div class="grid">%(kit)s</div>
<h2>Doodles (shown at 2x)</h2><div class="grid">%(doodles)s</div>
<h2>Kit on night paper</h2><div class="dark grid">%(night)s</div>
</body></html>
''' % {'card': mock_card, 'c0': chips[0], 'c1': chips[1], 'c2': chips[2], 'btn': mock_btn, 'note': mock_note,
       'kit': kit_tiles, 'doodles': doodle_tiles,
       'night': ''.join(tile(n + '-dark', KIT[n](dark=True)) for n in DARK) +
                ''.join(tile(n, KIT[n]()) for n in ('badge', 'mug-placeholder-cottage'))}
    with open(os.path.join(root, 'assets', 'ui', 'kit', 'index.html'), 'w') as fh:
        fh.write(html)


def main():
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    for sub, table in (('kit', KIT), ('doodles', DOODLES)):
        d = os.path.join(root, 'assets', 'ui', sub)
        os.makedirs(d, exist_ok=True)
        for name, fn in table.items():
            with open(os.path.join(d, name + '.svg'), 'w') as fh:
                fh.write(fn())
    d = os.path.join(root, 'assets', 'ui', 'kit')
    for name in DARK:
        with open(os.path.join(d, name + '-dark.svg'), 'w') as fh:
            fh.write(KIT[name](dark=True))
    build_index(root)
    print('wrote %d kit, %d dark, %d doodles, index.html' % (len(KIT), len(DARK), len(DOODLES)))


if __name__ == '__main__':
    main()
