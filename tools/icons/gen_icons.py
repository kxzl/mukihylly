#!/usr/bin/env python3
"""Generator for the Mukihylly pencil icons.

Run from the repo root: `python3 tools/icons/gen_icons.py`. It writes two files:

* docs/design/icon-prototypes/2026-12-08-icon-sets.html, the prototype page (sets A to D, plus B2, history).
* lib/ui/icons/pencil_icon_data.dart, the path data of set B3 (the shipped set) as const lists. Run
  `dart format lib/ui/icons` after it.

Output is deterministic: every hand is seeded. Edit the shapes here, never the generated Dart.
"""
import math
import random
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'docs/design/icon-prototypes/2026-12-08-icon-sets.html'
DART_OUT = ROOT / 'lib/ui/icons/pencil_icon_data.dart'


def n(v):
    s = '%.2f' % v
    if '.' in s:
        s = s.rstrip('0').rstrip('.')
    return '0' if s in ('-0', '') else s


def cr_segs(P):
    s = ''
    L = len(P)
    for i in range(L - 1):
        p0 = P[max(i - 1, 0)]
        p1 = P[i]
        p2 = P[i + 1]
        p3 = P[min(i + 2, L - 1)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        s += 'C%s %s %s %s %s %s' % (n(c1[0]), n(c1[1]), n(c2[0]), n(c2[1]), n(p2[0]), n(p2[1]))
    return s


class Hand:
    """A hand: a smooth tremor field plus a little random jitter."""

    def __init__(self, seed, amp=0.3, rj=0.07):
        self.r = random.Random(seed)
        self.a = amp
        self.rj = rj
        self.ph = [self.r.uniform(0, 6.28) for _ in range(2)]
        self.k = [self.r.uniform(0.45, 0.9) for _ in range(4)]

    def pt(self, x, y, d=(0, 0)):
        dx = self.a * math.sin(self.k[0] * x + self.k[1] * y + self.ph[0]) + self.r.uniform(-self.rj, self.rj)
        dy = self.a * math.sin(self.k[2] * x - self.k[3] * y + self.ph[1]) + self.r.uniform(-self.rj, self.rj)
        return (x + dx + d[0], y + dy + d[1])

    def bowed(self, pts, bow=0.3, d=(0, 0), end=None, ge=0.7):
        P = [self.pt(x, y, d) for x, y in pts]
        if end == 'z':
            P.append(P[0])
        elif end == 'gap':
            a, b = P[-1], P[0]
            L = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
            t = max(0, (L - ge) / L)
            P.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        out = 'M%s %s' % (n(P[0][0]), n(P[0][1]))
        for a, b in zip(P, P[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            L = math.hypot(dx, dy) or 1
            k = bow * self.r.choice([-1, 1]) * (0.5 + 0.5 * self.r.random()) * min(1, L / 8) * 2
            cx = (a[0] + b[0]) / 2 - dy / L * k
            cy = (a[1] + b[1]) / 2 + dx / L * k
            out += 'Q%s %s %s %s' % (n(cx), n(cy), n(b[0]), n(b[1]))
        if end == 'z':
            out += 'Z'
        return out

    def smooth(self, runs, d=(0, 0)):
        if runs and isinstance(runs[0], tuple):
            runs = [runs]
        cache = {}

        def w(p):
            if p not in cache:
                cache[p] = self.pt(p[0], p[1], d)
            return cache[p]

        out = ''
        for i, run in enumerate(runs):
            P = [w(p) for p in run]
            if i == 0:
                out += 'M%s %s' % (n(P[0][0]), n(P[0][1]))
            out += cr_segs(P)
        return out

    def hd(self, segs, bow=0.12):
        out = ''
        for a, b in segs:
            a = self.pt(a[0], a[1])
            b = self.pt(b[0], b[1])
            dx, dy = b[0] - a[0], b[1] - a[1]
            L = math.hypot(dx, dy) or 1
            k = bow * self.r.choice([-1, 1]) * 2
            cx = (a[0] + b[0]) / 2 - dy / L * k
            cy = (a[1] + b[1]) / 2 + dx / L * k
            out += 'M%s %sQ%s %s %s %s' % (n(a[0]), n(a[1]), n(cx), n(cy), n(b[0]), n(b[1]))
        return out

    def scribble(self, segs):
        """One continuous zigzag through hatch segments."""
        out = ''
        for i, (a, b) in enumerate(segs):
            if i % 2:
                a, b = b, a
            a = self.pt(a[0], a[1])
            b = self.pt(b[0], b[1])
            if i == 0:
                out += 'M%s %s' % (n(a[0]), n(a[1]))
            else:
                out += 'L%s %s' % (n(a[0]), n(a[1]))
            out += 'L%s %s' % (n(b[0]), n(b[1]))
        return out


def hatch(rings, sp, h, inset=(0.6, 1.1), minlen=1.2, cmin=None, cmax=None, phase=0.0):
    """Hatch lines at 45 degrees (down-left to up-right) inside the rings (even-odd)."""
    pts = [p for r in rings for p in r]
    cs = [x + y for x, y in pts]
    lo, hi = min(cs), max(cs)
    out = []
    step = sp * 1.4142
    c = lo + step * (0.55 + phase)
    while c < hi:
        if (cmin is None or c >= cmin) and (cmax is None or c <= cmax):
            xs = []
            for ring in rings:
                for i in range(len(ring)):
                    a = ring[i]
                    b = ring[(i + 1) % len(ring)]
                    fa = a[0] + a[1] - c
                    fb = b[0] + b[1] - c
                    if (fa < 0) != (fb < 0) and fa != fb:
                        t = fa / (fa - fb)
                        xs.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                (x0, y0), (x1, y1) = xs[i], xs[i + 1]
                L = math.hypot(x1 - x0, y1 - y0)
                i0 = h.r.uniform(*inset)
                i1 = h.r.uniform(*inset)
                if L - i0 - i1 < minlen:
                    continue
                ux, uy = (x1 - x0) / L, (y1 - y0) / L
                out.append(((x0 + ux * i0, y0 + uy * i0), (x1 - ux * i1, y1 - uy * i1)))
        c += step
    return out


# ---------- ideal shapes ----------

def rect_ring(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def circ_ring(cx, cy, r, k=36):
    return [(cx + r * math.cos(2 * math.pi * i / k), cy + r * math.sin(2 * math.pi * i / k)) for i in range(k)]


def circ(cx, cy, r, a0=-100, sweep=372, k=13, drift=0.35):
    pts = []
    for i in range(k + 1):
        t = i / k
        a = math.radians(a0 + sweep * t)
        rr = r - drift * max(0, (t - 0.8) / 0.2)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def heart_pt(t):
    x = 16 * math.sin(t) ** 3
    y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
    return (12 + 0.55 * x, 12.1 - (y + 2.55) * 0.55)


def heart_runs(gap_t=0.0, k=16):
    r1 = [heart_pt(math.pi * i / k) for i in range(k + 1)]
    r2 = [heart_pt(math.pi + math.pi * i / k) for i in range(k + 1)]
    if gap_t:
        r2 = r2[:-1] + [heart_pt(2 * math.pi - gap_t)]
    return [r1, r2]


def heart_ring(k=60):
    return [heart_pt(2 * math.pi * i / k) for i in range(k)]


def gear_ring(cx=12, cy=12, ri=6.6, ro=8.9, nt=8):
    pts = []
    for q in range(nt):
        a = q * 360 / nt
        for da, r in ((-15, ri), (-9, ro), (9, ro), (15, ri)):
            ang = math.radians(a + da)
            pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    return pts


FUNNEL = [(3.9, 5.6), (20.1, 5.4), (13.7, 12.8), (13.8, 19.2), (10.3, 17.3), (10.2, 12.9)]
MUG_BODY = [(5.2, 8.6), (5.5, 14.6), (6.6, 18), (9.4, 19.3), (12.6, 19.2), (14.9, 17.6), (15.6, 13.5), (15.8, 8.7)]
MUG_HANDLE = [(15.7, 10.3), (18.7, 9.9), (20.4, 11.9), (19.7, 14.5), (16.6, 15.3), (15.1, 15.0)]
BARS = [(5, 8.8, 13.5), (10.1, 13.9, 7.7), (15.2, 19.1, 10.8)]
CHECK = [(7.8, 12.4), (10.8, 15.7), (16.5, 8.6)]
NAMES = [('overview', 'Overview'), ('settings', 'Settings'), ('heart', 'Wishlist'), ('heartf', 'Wishlist on'),
         ('owned', 'Owned'), ('back', 'Back'), ('forward', 'Forward'), ('search', 'Search'),
         ('sort', 'Sort'), ('filter', 'Filter'), ('mug', 'Mug')]


def transform_path(d, scale, dx, dy):
    """Scale path data (M, L, Q, C, Z) around the middle of the 24 grid, then move it by dx and dy."""
    out = ''
    k = 0
    for t in re.findall(r'[MLQCZ]|-?\d*\.?\d+', d):
        if t in 'MLQCZ':
            out += t
            k = 0
        else:
            c = (float(t) - 12) * scale + 12 + (dx if k % 2 == 0 else dy)
            out += (' ' if k else '') + n(c)
            k += 1
    return out


class Stroke:
    """One stroked path layer: a colour class, a width, an opacity and SVG path data."""

    def __init__(self, d, cls, w, op=None):
        self.d, self.cls, self.w, self.op = d, cls, w, op

    def __str__(self):
        return '<path class="%s" d="%s" stroke-width="%s"%s/>' % (
            self.cls, self.d, n(self.w), (' opacity="%s"' % self.op) if self.op else '')


def S(d, cls, w, op=None):
    return Stroke(d, cls, w, op)


def transform_stroke(st, scale, dx, dy):
    """The same stroke with its path scaled and moved; the line width stays."""
    return Stroke(transform_path(st.d, scale, dx, dy), st.cls, st.w, st.op)


class Fill(Stroke):
    def __init__(self, d, cls):
        super().__init__(d, cls, 0)

    def __str__(self):
        return '<path class="%s" d="%s"/>' % (self.cls, self.d)


def F(d, cls):
    return Fill(d, cls)


def HT(h, rings, cls, sp=1.9, w=0.9, op=0.85, **kw):
    segs = hatch(rings, sp, h, **{k: v for k, v in kw.items() if k in ('inset', 'minlen', 'cmin', 'cmax', 'phase')})
    return S(h.hd(segs), cls, w, op)


def steam(h, xs=(8.0, 11.2, 14.0), cls='k', w=1.1, y=5.9, op=None):
    out = []
    for i, x in enumerate(xs):
        yy = y - (0.8 if i == 1 else 0)
        out.append(S(h.bowed([(x, yy), (x + 0.5, yy - 2.4)], 0.2), cls, w, op))
    return out


# ============================================================ SET A
def set_a(big):
    h = Hand(11, 0.28, 0.06)
    W = 1.5
    I = {}

    def L(d, w=W, op=None):
        return S(d, 'k', w, op)

    e = [L(h.bowed([(3.3, 19.9), (20.7, 19.7)], 0.2))]
    for x0, x1, top in BARS:
        e.append(L(h.bowed([(x0, 19.6), (x0 - 0.1, top), (x1, top - 0.2), (x1 + 0.1, 19.5)], 0.25)))
    e.append(L(h.bowed([(10.3, 8.5), (13.7, 8.3)], 0.2, d=(0.3, 0.3)), 1.1, 0.8))
    e.append(L(h.hd(hatch([rect_ring(5, 13.5, 8.8, 19.6)], 2.2, h)), 1.0, 0.8))
    I['overview'] = e

    ring = [gear_ring(), circ_ring(12, 12, 2.6, 16)]
    I['settings'] = [L(h.bowed(gear_ring(), 0.12, end='gap', ge=0.9)),
                     L(h.smooth(circ(12, 12, 2.6, 20, 370, 9, 0.3)))]

    I['heart'] = [L(h.smooth(heart_runs(0.45)))]
    segs = hatch([heart_ring()], 1.6, h, inset=(0.9, 1.5))
    I['heartf'] = [L(h.smooth(heart_runs(0.45))), L(h.scribble(segs), 1.0, 0.85)]

    I['owned'] = [L(h.smooth(circ(12, 12, 8.7, -120, 372, 13, 0.4))),
                  L(h.bowed(CHECK, 0.2), 1.8)]

    I['back'] = [L(h.bowed([(5, 12.1), (19.2, 11.8)], 0.25)),
                 L(h.bowed([(11.3, 5.6), (4.9, 12), (11.2, 18.5)], 0.2)),
                 L(h.bowed([(5.2, 12.5), (8.2, 12.3)], 0.1, d=(0, 0.35)), 1.0, 0.7)]
    I['forward'] = [L(h.bowed([(9, 4.8), (16.3, 12), (9.2, 19.3)], 0.25)),
                    L(h.bowed([(9.4, 5.2), (13, 8.6)], 0.1, d=(0.3, 0.1)), 1.0, 0.7)]

    I['search'] = [L(h.smooth(circ(10.4, 10.4, 6.2, -150, 372, 12, 0.35))),
                   L(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15), 1.8),
                   L(h.bowed([(7.2, 8.2), (8.5, 6.8)], 0.1), 1.0, 0.7)]

    I['sort'] = [L(h.bowed([(4, 6.5), (20, 6.3)], 0.25)),
                 L(h.bowed([(4, 12), (15, 11.9)], 0.25)),
                 L(h.bowed([(4, 17.5), (10, 17.4)], 0.2)),
                 L(h.bowed([(4.2, 6.9), (9, 6.8)], 0.1, d=(0, 0.4)), 1.0, 0.6)]

    I['filter'] = [L(h.bowed(FUNNEL, 0.25, end='gap', ge=0.8)),
                   L(h.hd(hatch([FUNNEL], 2.2, h, inset=(0.9, 1.4))), 1.0, 0.8)]

    I['mug'] = ([L(h.smooth(MUG_BODY)), L(h.bowed([(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)], 0.15)),
                 L(h.smooth(MUG_HANDLE))]
                + steam(h, w=1.1))
    return I


# ============================================================ SET B
def set_b(big):
    h = Hand(23, 0.26, 0.06)
    O = 1.25
    I = {}

    def L(d, w=O, op=0.92):
        return S(d, 'k', w, op)

    e = [L(h.bowed([(3.3, 19.9), (20.7, 19.7)], 0.2))]
    cols = ['lav', 'cot', 'lav']
    for (x0, x1, top), c in zip(BARS, cols):
        e.append(HT(h, [rect_ring(x0 + 0.2, top, x1 - 0.2, 19.6)], c, 1.9, 1.0, 0.9, inset=(0.6, 1.0)))
        if big:
            e.append(HT(h, [rect_ring(x0 + 0.2, top, x1 - 0.2, 19.6)], 'lmp', 1.9, 0.8, 0.6, phase=0.5, cmin=x0 + 19))
        e.append(L(h.bowed([(x0, 19.6), (x0 - 0.1, top), (x1, top - 0.2), (x1 + 0.1, 19.5)], 0.25)))
    I['overview'] = e

    g = [gear_ring(), circ_ring(12, 12, 2.6, 16)]
    e = [HT(h, g, 'lav', 1.8, 0.95, 0.9, inset=(0.8, 1.2))]
    if big:
        e.append(HT(h, g, 'lmp', 1.8, 0.8, 0.6, phase=0.5, cmin=22, inset=(0.8, 1.2)))
    e += [L(h.bowed(gear_ring(), 0.12, end='gap', ge=0.9)), L(h.smooth(circ(12, 12, 2.6, 20, 370, 9, 0.3)), 1.1)]
    I['settings'] = e

    I['heart'] = [L(h.smooth(heart_runs(0.45)))]
    e = [HT(h, [heart_ring()], 'hrt', 1.7, 1.0, 0.9, inset=(0.9, 1.5))]
    if big:
        e.append(HT(h, [heart_ring()], 'cot', 1.7, 0.9, 0.7, phase=0.5, cmin=24.5, inset=(0.9, 1.6)))
    e.append(L(h.smooth(heart_runs(0.45))))
    I['heartf'] = e

    c = [HT(h, [circ_ring(12, 12, 8.7)], 'cot', 2.0, 1.0, 0.85, inset=(1.0, 1.6))]
    if big:
        c.append(HT(h, [circ_ring(12, 12, 8.7)], 'lmp', 2.0, 0.8, 0.6, phase=0.5, cmin=24, inset=(1.0, 1.6)))
    I['owned'] = c + [L(h.smooth(circ(12, 12, 8.7, -120, 372, 13, 0.4))), L(h.bowed(CHECK, 0.2), 1.8, 1)]

    def under(pts, bow=0.2, cls='lav', w=3.0, op=0.55, d=(0.5, 0.7)):
        return S(h.bowed(pts, bow, d=d), cls, w, op)

    a1 = [(5, 12.1), (19.2, 11.8)]
    a2 = [(11.3, 5.6), (4.9, 12), (11.2, 18.5)]
    I['back'] = [under(a1), under(a2), L(h.bowed(a1, 0.25)), L(h.bowed(a2, 0.2))]
    f = [(9, 4.8), (16.3, 12), (9.2, 19.3)]
    I['forward'] = [under(f), L(h.bowed(f, 0.25))]

    lens = circ_ring(10.4, 10.4, 5.6)
    e = [HT(h, [lens], 'lav', 1.8, 0.9, 0.85, inset=(0.6, 1.0))]
    e += [L(h.smooth(circ(10.4, 10.4, 6.2, -150, 372, 12, 0.35))),
          under([(15.1, 15.1), (20, 20.2)], 0.15, 'lmp', 3.0, 0.8, (0.6, 0.6)),
          L(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15), 1.7, 1)]
    I['search'] = e

    ls = [[(4, 6.5), (20, 6.3)], [(4, 12), (15, 11.9)], [(4, 17.5), (10, 17.4)]]
    I['sort'] = ([under(p, 0.2, 'lav', 3.0, 0.55, (0.4, 0.8)) for p in ls] + [L(h.bowed(p, 0.25)) for p in ls])

    I['filter'] = [HT(h, [FUNNEL], 'lav', 1.9, 0.95, 0.85, inset=(0.9, 1.4)),
                   L(h.bowed(FUNNEL, 0.25, end='gap', ge=0.8))]

    e = [HT(h, [MUG_BODY], 'cot', 1.9, 1.0, 0.85, inset=(0.9, 1.3))]
    if big:
        e.append(HT(h, [MUG_BODY], 'lmp', 1.9, 0.8, 0.6, phase=0.5, cmin=26, inset=(0.9, 1.3)))
    e += [L(h.smooth(MUG_BODY)), L(h.bowed([(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)], 0.15)),
          L(h.smooth(MUG_HANDLE))] + steam(h, w=1.0, cls='lmp', op=1)
    I['mug'] = e
    return I


# ============================================================ SET B2 (Set B tuned for 24 px, the shipped set)
def set_b2(big):
    """Set B for small screens: a thicker dark outline, fewer and bolder hatch strokes, two hues where it helps.

    big=False is the 24 px drawing (up to about 40 px). big=True is the rich drawing for 40 px and up: a finer
    hatch, a thinner outline and a second hue layered on top, as in Set B.
    """
    h = Hand(23, 0.24, 0.05)
    O = 1.3 if big else 1.55            # outline weight
    HW = 0.95 if big else 1.7           # hatch weight
    HS = 1.8 if big else 3.0            # hatch spacing
    HO = 0.88 if big else 1.0           # hatch opacity
    I = {}

    def L(d, w=None, cls='k', op=1):
        return S(d, cls, w or O, op)

    def H(rings, cls, ins=(0.7, 1.2), sp=None, **kw):
        return HT(h, rings, cls, sp or HS, HW, HO, inset=ins, **kw)

    def H2(rings, cls, cmin, ins=(0.8, 1.4), **kw):
        """The second hue: only in the rich drawing, on the lower-right half, between the first hue's strokes."""
        return [HT(h, rings, cls, HS, 0.85, 0.65, inset=ins, phase=0.5, cmin=cmin, **kw)] if big else []

    def under(pts, cls='lav', bow=0.2, d=(0.3, 0.45)):
        return S(h.bowed(pts, bow, d=d), cls, 2.2 if big else 3.0, 0.5 if big else 0.85)

    # overview: three bars on a floor line
    e = [L(h.bowed([(3.3, 19.9), (20.7, 19.7)], 0.2))]
    for (x0, x1, top), c in zip(BARS, ['lav', 'cot', 'lav']):
        r = [rect_ring(x0 + 0.2, top, x1 - 0.2, 19.6)]
        e.append(H(r, c, (0.6, 1.0), sp=1.8 if big else 2.4))
        e += H2(r, 'lmp', x0 + 19, (0.6, 1.0))
        e.append(L(h.bowed([(x0, 19.6), (x0 - 0.1, top), (x1, top - 0.2), (x1 + 0.1, 19.5)], 0.25)))
    I['overview'] = e

    # settings: a gear with a hub
    g = [gear_ring(), circ_ring(12, 12, 2.6, 16)]
    e = [H(g, 'lav', (0.8, 1.2))] + H2(g, 'cot', 22, (0.8, 1.2))
    e += [L(h.bowed(gear_ring(), 0.12, end='gap', ge=0.9)), L(h.smooth(circ(12, 12, 2.6, 20, 370, 9, 0.3)), O * 0.85)]
    I['settings'] = e

    # wishlist: the empty heart is the outline alone
    I['heart'] = [L(h.smooth(heart_runs(0.45)))]
    hr = [heart_ring()]
    e = [H(hr, 'hrt', (0.9, 1.5))]
    e += [HT(h, hr, 'cot', HS, HW if not big else 0.85, HO if not big else 0.7, inset=(0.9, 1.6), phase=0.5, cmin=24.2)]
    e.append(L(h.smooth(heart_runs(0.45))))
    I['heartf'] = e

    # owned: a disc with a check, the check in ink so it reads on the hatch
    c = [circ_ring(12, 12, 8.7)]
    e = [H(c, 'cot', (1.0, 1.6))] + H2(c, 'lmp', 24, (1.0, 1.6))
    e += [L(h.smooth(circ(12, 12, 8.7, -120, 372, 13, 0.4))), L(h.bowed(CHECK, 0.2), 2.2 if not big else 1.8)]
    I['owned'] = e

    a1 = [(5, 12.1), (19.2, 11.8)]
    a2 = [(11.3, 5.6), (4.9, 12), (11.2, 18.5)]
    I['back'] = [under(a1), under(a2), L(h.bowed(a1, 0.25), O * 1.05), L(h.bowed(a2, 0.2), O * 1.05)]
    f = [(9, 4.8), (16.3, 12), (9.2, 19.3)]
    I['forward'] = [under(f), L(h.bowed(f, 0.25), O * 1.05)]

    lens = [circ_ring(10.4, 10.4, 5.6)]
    I['search'] = [H(lens, 'lav', (0.6, 1.0)),
                   L(h.smooth(circ(10.4, 10.4, 6.2, -150, 372, 12, 0.35))),
                   under([(15.1, 15.1), (20, 20.2)], 'lmp', 0.15, (0.6, 0.6)),
                   L(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15), O * 1.2)]

    ls = [[(4, 6.5), (20, 6.3)], [(4, 12), (15, 11.9)], [(4, 17.5), (10, 17.4)]]
    I['sort'] = ([under(p, 'lav', 0.2, (0.4, 0.8)) for p in ls] + [L(h.bowed(p, 0.25), O * 1.05) for p in ls])

    I['filter'] = [H([FUNNEL], 'lav', (0.9, 1.4)), L(h.bowed(FUNNEL, 0.25, end='gap', ge=0.8))]

    # The mug is decoration, not a tap target: no cottage red (art pass, finding 7).
    e = [H([MUG_BODY], 'lmp', (0.9, 1.3))] + H2([MUG_BODY], 'lav', 26, (0.9, 1.3))
    e += [L(h.smooth(MUG_BODY)), L(h.bowed([(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)], 0.15), O * 0.9),
          L(h.smooth(MUG_HANDLE))]
    e += steam(h, w=1.3 if not big else 1.1, cls='lav', op=1)
    I['mug'] = e

    # Optical centring: the floor line pulls the overview low and small, so it
    # is moved up to the middle of the grid and scaled up a little.
    I['overview'] = [transform_stroke(st, 1.1, 0, -1.87) for st in I['overview']]
    return I


# ============================================================ SET B3 (the shipped set)
def rot(p, deg):
    a = math.radians(deg)
    x, y = p[0] - 12, p[1] - 12
    return (12 + x * math.cos(a) - y * math.sin(a), 12 + x * math.sin(a) + y * math.cos(a))


def hatch20(h, rings, sp, **kw):
    """The 45 degree hatch, turned to 20 degrees like the rest of the app (PencilTokens.hatchAngle)."""
    segs = hatch([[rot(p, -25) for p in r] for r in rings], sp, h, **kw)
    return [(rot(a, 25), rot(b, 25)) for a, b in segs]


def dashes(h, runs, gap):
    """Polylines as whole dashes: each run starts and ends on a dash. runs: (points, number of dashes)."""
    out = ''
    for pts, k in runs:
        P, D = [], [0]
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            P += [(x0 + (x1 - x0) * i / 20, y0 + (y1 - y0) * i / 20) for i in range(20)]
        P.append(pts[-1])
        for p, q in zip(P, P[1:]):
            D.append(D[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
        on = (D[-1] - gap * (k - 1)) / k
        for j in range(k):
            lo = j * (on + gap)
            idx = [i for i, d in enumerate(D) if lo - 0.05 <= d <= lo + on + 0.05]
            out += h.smooth([P[idx[0]], P[idx[len(idx) // 2]], P[idx[-1]]])
    return out


def set_b3(big):
    """Calm icons: the ink outline carries the shape, colour is a flat tint, stripes only in the mug and the full
    heart. big=False is drawn at 24 and 32 dp (line 1.6 and 2.1 dp), big=True at 48 dp (2.4 dp)."""
    h = Hand(41, 0.12, 0.03)
    O = 1.2 if big else 1.6
    HW = 0.9 if big else 1.2
    HS = 1.9 if big else 2.7
    I = {}

    def L(d, w=None, cls='k', op=1):
        return S(d, cls, w or O, op)

    def wash(rings, cls, op=0.5, w=2.2):
        """A flat tint: strokes in one path, wider than their spacing, so they melt together and never double up."""
        segs = hatch20(h, rings, w * 0.62, inset=(w * 0.55, w * 0.55), minlen=0.1)
        return S(h.hd(segs, 0), cls, w, op)

    def fill(rings, cls):
        return [wash(rings, cls), S(h.hd(hatch20(h, rings, HS, inset=(1.0, 1.5)), 0.08), cls, HW, 1)]

    # mug: the cup fills the grid, two curls of steam
    body = [(3.2, 8.2), (3.5, 14.6), (4.6, 18.6), (7.4, 20.6), (11.8, 20.6), (14.6, 18.6), (15.7, 14.6), (16.0, 8.2)]
    handle = [(15.9, 10.0), (18.9, 9.6), (21.0, 11.6), (20.6, 14.8), (18.2, 16.6), (15.3, 16.5)]
    I['mug'] = fill([body], 'lmp') + [
        L(h.smooth(body)), L(h.bowed([(2.9, 8.2), (16.3, 8.1)], 0.08)), L(h.smooth(handle)),
        L(h.smooth([(7.0, 5.9), (6.3, 4.6), (7.7, 2.9), (7.0, 1.5)]), O * 0.85),
        L(h.smooth([(11.9, 5.9), (11.2, 4.6), (12.6, 2.9), (11.9, 1.5)]), O * 0.85)]

    # missing: the same cup as an empty place, dashed like the ghost mug on the shelf. No steam: nobody home.
    cup = [(3.0, 8.4), (3.3, 13.4), (3.8, 16.4), (5.2, 18.9), (7.6, 20.0), (11.6, 20.0), (14.0, 18.9),
           (15.4, 16.4), (15.9, 13.4), (16.2, 8.4)]
    ear = [(18.9, 7.4), (20.7, 8.2), (21.4, 10.2), (20.9, 12.8), (18.9, 14.4)]
    I['missing'] = [L(dashes(h, [([(3.0, 4.6), (16.2, 4.6)], 3), (cup, 5), (ear, 2)], O + 1.3))]

    # overview: three bars with air between them, on one line
    e = []
    for (x0, x1, top), c in zip([(3.4, 7.8, 13.0), (9.8, 14.2, 8.6), (16.2, 20.6, 3.6)], ['lav', 'lmp', 'cot']):
        e += [wash([rect_ring(x0, top, x1, 20.2)], c, 0.7, 2.0),
              L(h.bowed([(x0, 20.2), (x0, top), (x1, top - 0.1), (x1, 20.2)], 0.06))]
    I['overview'] = e + [L(h.bowed([(2.0, 20.4), (22.0, 20.3)], 0.06))]

    # settings: six broad teeth, a big hub
    ring = []
    for q in range(6):
        for da, r in ((-20, 7.0), (-13, 10.2), (13, 10.2), (20, 7.0)):
            a = math.radians(q * 60 + 30 + da)
            ring.append((12 + r * math.cos(a), 12 + r * math.sin(a)))
    I['settings'] = [wash([ring, circ_ring(12, 12, 3.2, 20)], 'lav', 0.7, 1.8), L(h.bowed(ring, 0.04, end='z')),
                     L(h.smooth(circ(12, 12, 3.3, 20, 368, 10, 0.1)))]

    # heart: round, a shallow notch, a soft tip
    half = [(12, 7.4), (13.6, 4.9), (16.4, 3.9), (19.4, 5.0), (21.0, 7.9), (20.4, 11.4), (17.6, 15.2),
            (14.4, 18.3), (12, 20.3)]
    left = [(24 - x, y) for x, y in reversed(half)]
    heart = h.smooth([half, left])
    I['heart'] = [L(heart)]
    hr = [half + left[1:-1]]
    I['heartf'] = [wash(hr, 'cot', 0.85, 2.4), S(h.hd(hatch20(h, hr, HS, inset=(1.0, 1.5)), 0.08), 'cot', HW, 1),
                   L(heart)]

    # back and forward: ink only, a big head
    I['back'] = [L(h.bowed([(3.6, 12), (20.6, 12)], 0.06), O * 1.3),
                 L(h.bowed([(10.8, 4.8), (3.4, 12), (10.8, 19.2)], 0.06), O * 1.3)]
    I['forward'] = [L(h.bowed([(8.2, 4.6), (16.2, 12), (8.2, 19.4)], 0.06), O * 1.3)]

    # plus, minus: ink only
    a, b = [(4.2, 12), (19.8, 12)], [(12, 4.2), (12, 19.8)]
    I['plus'] = [L(h.bowed(a, 0.05), O * 1.35), L(h.bowed(b, 0.05), O * 1.35)]
    I['minus'] = [L(h.bowed(a, 0.05), O * 1.35)]

    # search: a big clear lens with one glint, a stout handle
    I['search'] = [wash([circ_ring(10.0, 10.0, 6.8)], 'lav', 0.35),
                   L(h.smooth(circ(10.0, 10.0, 7.2, -150, 368, 12, 0.15))),
                   L(h.bowed([(15.4, 15.4), (21.0, 21.0)], 0.04), O * 1.8),
                   L(h.smooth([(6.6, 9.4), (7.4, 7.4), (9.2, 6.5)]), O * 0.75)]

    # camera: a low body, a big lens, a small lamp
    cam = [(2.4, 7.6), (7.4, 7.6), (9.0, 4.6), (15.0, 4.6), (16.6, 7.6), (21.6, 7.6), (21.6, 19.8), (2.4, 19.8)]
    I['camera'] = [wash([cam, circ_ring(12, 13.4, 4.2, 24)], 'lav', 0.6, 2.0), L(h.bowed(cam, 0.05, end='z')),
                   L(h.smooth(circ(12, 13.4, 4.2, 20, 368, 11, 0.1))),
                   L(h.bowed([(18.2, 10.6), (18.7, 10.6)], 0), O * 1.1)]

    # owned: a green stamp with a big tick (green = "on the shelf"; red stays for buttons)
    I['owned'] = [wash([circ_ring(12, 12, 9.2)], 'spr', 0.45, 2.4),
                  L(h.smooth(circ(12, 12, 9.4, -120, 368, 13, 0.15))),
                  L(h.smooth([(7.2, 12.4), (10.6, 16.0), (17.0, 8.2)]), O * 1.5)]

    # lock: a padlock with a broad shackle and a keyhole
    body = [(5.0, 10.6), (19.0, 10.6), (19.0, 20.6), (5.0, 20.6)]
    I['lock'] = [wash([body], 'lmp', 0.7, 2.0), L(h.bowed(body, 0.05, end='z')),
                 L(h.smooth([(8.0, 10.4), (8.0, 7.2), (9.4, 4.4), (12, 3.4), (14.6, 4.4), (16.0, 7.2), (16.0, 10.4)])),
                 L(h.bowed([(12, 14.4), (12, 17.0)], 0), O * 1.5)]

    # shuffle: two ink arrows that cross
    s1 = [(3.4, 7.2), (7.6, 7.4), (12, 12), (16.4, 16.6), (20.0, 16.8)]
    s2 = [(3.4, 16.8), (7.6, 16.6), (12, 12), (16.4, 7.4), (20.0, 7.2)]
    I['shuffle'] = [L(h.smooth(s1), O * 1.15), L(h.smooth(s2), O * 1.15),
                    L(h.bowed([(17.4, 13.8), (20.6, 16.8), (17.4, 20.0)], 0.05), O * 1.15),
                    L(h.bowed([(17.4, 4.0), (20.6, 7.2), (17.4, 10.2)], 0.05), O * 1.15)]

    # close: a cross, for the camera screens
    I['close'] = [L(h.bowed([(5.6, 5.6), (18.4, 18.4)], 0.05), O * 1.35),
                  L(h.bowed([(18.4, 5.6), (5.6, 18.4)], 0.05), O * 1.35)]

    # touch: a fingertip leaning in from the top and two ripple arcs under the tip: press and hold.
    fr, fd = 3.9, math.radians(103)           # finger radius, direction of the finger (towards the tip)
    ft = (12.2, 10.7)                         # centre of the tip circle
    fn = fd - math.pi / 2                     # the normal, towards the right side

    def at(along, across):
        """A point on the finger: `along` the axis from the tip centre (negative is back up the finger)."""
        return (ft[0] + math.cos(fd) * along + math.cos(fn) * across,
                ft[1] + math.sin(fd) * along + math.sin(fn) * across)

    tip = [(ft[0] + fr * math.cos(fn + math.radians(k)), ft[1] + fr * math.sin(fn + math.radians(k)))
           for k in (0, 45, 90, 135, 180)]
    finger = [at(-7.6, fr), at(-3.0, fr)] + tip + [at(-3.0, -fr), at(-7.6, -fr)]
    tp = at(fr, 0)
    tint = [at(-6.4, fr), at(-3.0, fr)] + tip + [at(-3.0, -fr), at(-6.4, -fr)]   # ends below the open top
    I['touch'] = [wash([tint], 'lmp', 0.6, 2.0), L(h.smooth(finger)),
                  L(h.smooth(circ(tp[0], tp[1] - 0.2, 3.9, 38, 104, 5, 0))),
                  L(h.smooth(circ(tp[0], tp[1] - 0.2, 6.7, 40, 100, 7, 0)))]
    return I


# ============================================================ SET C
def set_c(big):
    h = Hand(37, 0.22, 0.05)
    O = 1.3
    OFF = (0.9, 0.8)
    I = {}

    def L(d, w=O, op=None):
        return S(d, 'k', w, op)

    e = []
    for (x0, x1, top), c in zip(BARS, ['lavf', 'cotf', 'lavf']):
        e.append(F(h.bowed(rect_ring(x0 + 0.4, top + 0.5, x1, 19.7), 0.15, d=OFF, end='z'), c))
    e.append(L(h.bowed([(3.3, 19.9), (20.7, 19.7)], 0.2)))
    for x0, x1, top in BARS:
        e.append(L(h.bowed([(x0, 19.6), (x0 - 0.1, top), (x1, top - 0.2), (x1 + 0.1, 19.5)], 0.25)))
    I['overview'] = e

    I['settings'] = [F(h.bowed(gear_ring(ro=8.6), 0.1, d=OFF, end='z'), 'lavf'),
                     F(h.smooth(circ(12, 12, 2.4, 0, 360, 9, 0), d=(0.4, 0.4)), 'lmpf'),
                     L(h.bowed(gear_ring(), 0.12, end='gap', ge=0.9)),
                     L(h.smooth(circ(12, 12, 2.6, 20, 370, 9, 0.3)), 1.1)]

    I['heart'] = [L(h.smooth(heart_runs(0.45)))]
    I['heartf'] = [F(h.smooth(heart_runs(), d=(0.8, 0.7)), 'hrtf'), L(h.smooth(heart_runs(0.45)))]

    I['owned'] = [F(h.smooth(circ(12, 12, 8.4, 0, 360, 12, 0), d=OFF), 'cotf'),
                  L(h.smooth(circ(12, 12, 8.7, -120, 372, 13, 0.4))),
                  S(h.bowed(CHECK, 0.2, d=(0.5, 0.5)), 'cr', 2.0)]

    def under(pts, bow=0.2, cls='lav', w=3.4):
        return S(h.bowed(pts, bow, d=(0.8, 0.9)), cls, w, 0.9)

    a1 = [(5, 12.1), (19.2, 11.8)]
    a2 = [(11.3, 5.6), (4.9, 12), (11.2, 18.5)]
    I['back'] = [under(a2), under([(5.5, 12.1), (18.5, 11.9)]), L(h.bowed(a1, 0.25), 1.5), L(h.bowed(a2, 0.2), 1.5)]
    f = [(9, 4.8), (16.3, 12), (9.2, 19.3)]
    I['forward'] = [under(f), L(h.bowed(f, 0.25), 1.5)]

    I['search'] = [F(h.smooth(circ(10.4, 10.4, 5.8, 0, 360, 12, 0), d=(0.8, 0.7)), 'lmpf'),
                   S(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15, d=(0.7, 0.7)), 'lav', 3.4, 0.9),
                   L(h.smooth(circ(10.4, 10.4, 6.2, -150, 372, 12, 0.35))),
                   L(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15), 1.7)]

    ls = [[(4, 6.5), (20, 6.3)], [(4, 12), (15, 11.9)], [(4, 17.5), (10, 17.4)]]
    I['sort'] = [under(ls[0], 0.2, 'lav', 3.2), under(ls[1], 0.2, 'lav', 3.2), under(ls[2], 0.2, 'cot', 3.2)] + \
                [L(h.bowed(p, 0.25), 1.5) for p in ls]

    I['filter'] = [F(h.bowed(FUNNEL, 0.2, d=OFF, end='z'), 'lavf'), L(h.bowed(FUNNEL, 0.25, end='gap', ge=0.8))]

    e = [F(h.smooth(MUG_BODY, d=OFF), 'lmpf')]
    dots = [(8.0, 12.4), (11.2, 14.4), (8.9, 16.4), (12.4, 11.4)]
    for x, y in dots:
        e.append(S(h.bowed([(x, y), (x + 0.15, y + 0.1)], 0), 'cot', 1.7))
    e += [L(h.smooth(MUG_BODY)), L(h.bowed([(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)], 0.15)),
          L(h.smooth(MUG_HANDLE))] + steam(h, w=1.1)
    I['mug'] = e
    return I


# ============================================================ SET D
def set_d(big):
    h = Hand(53, 0.34, 0.1)
    I = {}

    def L(d, w=1.25, op=None):
        return S(d, 'k', w, op)

    def dbl(pts, bow=0.25, end=None, ge=0.7, smooth=False):
        if smooth:
            return [L(h.smooth(pts)), L(h.smooth(pts, d=(0.28, 0.22)), 0.85, 0.7)]
        return [L(h.bowed(pts, bow, end=end, ge=ge)), L(h.bowed(pts, bow, d=(0.28, 0.22), end=end, ge=ge), 0.85, 0.7)]

    def ticks(rings, thr, sp=1.7, w=1.0, cls='k', op=0.85, inset=(0.8, 1.6)):
        return HT(h, rings, cls, sp, w, op, cmin=thr, inset=inset, minlen=1.0)

    def ground(xs, y=21.4):
        return [S(h.bowed([(x, y), (x + 1.3, y + 0.8)], 0), 'k', 0.9, 0.8) for x in xs]

    e = dbl([(3.3, 19.9), (20.7, 19.7)], 0.2) + ground((4.5, 8.2, 12, 16, 19))
    for (x0, x1, top), i in zip(BARS, range(3)):
        r = [rect_ring(x0, top, x1, 19.6)]
        if i == 1:
            e.append(HT(h, [rect_ring(x0 + 0.3, top + 0.3, x1 - 0.3, 19.3)], 'cot', 1.2, 1.1, 0.95, inset=(0.4, 0.8), minlen=0.8))
        else:
            e.append(ticks(r, x0 + top + 4))
        e += dbl([(x0, 19.6), (x0 - 0.1, top), (x1, top - 0.2), (x1 + 0.1, 19.5)])
    I['overview'] = e

    I['settings'] = (dbl(gear_ring(), 0.12, end='gap', ge=0.9)
                     + [L(h.smooth(circ(12, 12, 2.6, 20, 370, 9, 0.3)), 1.1),
                        F(h.smooth(circ(12, 12, 1.2, 0, 360, 8, 0)), 'cotf'),
                        ticks([gear_ring(), circ_ring(12, 12, 2.6, 16)], 26.5, 1.8)])

    I['heart'] = dbl(heart_runs(0.45), smooth=True) + [ticks([heart_ring()], 24, 1.9)]
    segs = hatch([heart_ring()], 1.5, h, inset=(0.9, 1.5))
    I['heartf'] = [S(h.scribble(segs), 'cot', 1.0, 0.9)] + dbl(heart_runs(0.45), smooth=True)

    I['owned'] = dbl(circ(12, 12, 8.7, -120, 372, 13, 0.4), smooth=True) + \
        [ticks([circ_ring(12, 12, 8.7)], 25.5, 1.8), S(h.bowed(CHECK, 0.2), 'cot', 2.1)]

    a1 = [(5, 12.1), (19.2, 11.8)]
    a2 = [(11.3, 5.6), (4.9, 12), (11.2, 18.5)]
    I['back'] = dbl(a1, 0.25) + [S(h.bowed(a2, 0.2), 'cot', 1.9), S(h.bowed(a2, 0.2, d=(0.3, 0.2)), 'cot', 1.0, 0.7)] + ground((7, 10.5, 14), 15.8)
    f = [(9, 4.8), (16.3, 12), (9.2, 19.3)]
    I['forward'] = [S(h.bowed(f, 0.25), 'cot', 1.9), S(h.bowed(f, 0.25, d=(0.3, 0.2)), 'k', 0.9, 0.8)]

    I['search'] = dbl(circ(10.4, 10.4, 6.2, -150, 372, 12, 0.35), smooth=True) + \
        [S(h.bowed([(15.1, 15.1), (20, 20.2)], 0.15), 'cot', 2.2), ticks([circ_ring(10.4, 10.4, 6.2)], 20.6, 1.7)]

    I['sort'] = [S(h.bowed([(4, 6.5), (20, 6.3)], 0.25), 'cot', 1.9),
                 S(h.bowed([(4, 6.5), (20, 6.3)], 0.25, d=(0.3, 0.3)), 'cot', 0.9, 0.7)] + \
        dbl([(4, 12), (15, 11.9)], 0.25) + dbl([(4, 17.5), (10, 17.4)], 0.2) + ground((12.5, 14.8), 17.2)

    I['filter'] = dbl(FUNNEL, 0.25, end='gap', ge=0.8) + [ticks([FUNNEL], 21.5, 1.8)] + \
        [S(h.bowed([(5.5, 7.2), (18.4, 7.1)], 0.2), 'cot', 1.2, 0.9)]

    e = dbl(MUG_BODY, smooth=True) + [L(h.bowed([(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)], 0.15))]
    e += dbl(MUG_HANDLE, smooth=True)
    e += [ticks([MUG_BODY], 25.5, 1.8)] + steam(h, w=1.3, cls='cot', op=1) + ground((6, 10, 14), 21.2)
    I['mug'] = e
    return I


SETS = [
    ('A', 'Single graphite line', 'Direction 1', set_a, False),
    ('B', 'Coloured pencil, light hatch fill (original)', 'Direction 2', set_b, True),
    ('B2', 'Coloured pencil, tuned for 24 px (ships in the app)', 'Direction 2, tuned', set_b2, True),
    ('C', 'Outline plus flat muted colour, offset', 'Direction 3', set_c, False),
    ('D', 'Ink hatching with one accent', 'Direction 4', set_d, False),
]

PROCON = {
    'A': ('Calmest and cheapest: one colour, one weight, reads at 24 px on any background and for both themes.',
          'No colour, so the active heart and the owned mark are only a scribble or a check: they look plain next to the coloured stickers.'),
    'B': ('Warmest and most handmade, and the only set that gets richer at 48 px and up (second hue layer).',
          'Hatch is faint and fussy at 24 px, and 20+ strokes per icon are the hardest set to keep consistent.'),
    'B2': ('Same pencil feel, but a clearer dark outline (1.55 px) and 1 to 4 bold hatch strokes (1.7 px) at 24 px; a second hue shows in the heart, owned mark and mug. From 40 px up it switches to the rich drawing of Set B.',
           'Bolder strokes look a little less delicate than Set B at 24 px, and the app carries two drawings per icon (small and rich).'),
    'C': ('Colour carries the shape at 24 px, it is the easiest to extend, and it sits well on flat stickers.',
          'The least pencil-like set, and a too-big colour offset can read as a misprint.'),
    'D': ('Most characterful: a personal, storybook feel, with one accent that keeps it calm.',
          'The ticks turn to noise at 24 px, and the rough line is the least tidy and the hardest to scan quickly.'),
}

REC = ('<p><b>The owner chose Set B (coloured pencil, light hatch fill).</b> At 24 px it was faint and fussy, so '
       '<b>Set B2</b> is Set B tuned for 24 px: a clearer dark outline, fewer and bolder hatch strokes, and a visible '
       'second hue in the heart, the owned mark and the mug. B2 is what ships in the app.</p>'
       '<p>Below, B and B2 sit side by side at 24 and 32 px in both themes. At 40 px and up B2 draws the richer '
       'variant (finer hatch, second hue layered on top), the same idea as B at 48 px.</p>')

CSS = """
*{box-sizing:border-box}
body{margin:0;font:15px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:#F6F1E7;color:#2E2A3A}
.lt{--ink:#2E2A3A;--paper:#F6F1E7;--card:#FBF8F1;--cottage:#B8473A;--lavender:#8C88B5;--lamp:#E8B04A;--heart:#D9707A;--cream:#FBF8F1;--sticker:#FFFFFF;--line:#CFC6B2;--soft:#5E586E}
.dk{--ink:#F1EAD8;--paper:#232838;--card:#2E3448;--cottage:#C95446;--lavender:#9C98C2;--lamp:#ECBB5F;--heart:#E2858D;--cream:#FBF8F1;--sticker:#F1EAD8;--line:#4A5170;--soft:#BDB7AA}
.k{stroke:var(--ink)}.cot{stroke:var(--cottage)}.lav{stroke:var(--lavender)}.lmp{stroke:var(--lamp)}.hrt{stroke:var(--heart)}.cr{stroke:var(--cream)}
.kf{fill:var(--ink)}.cotf{fill:var(--cottage)}.lavf{fill:var(--lavender)}.lmpf{fill:var(--lamp)}.hrtf{fill:var(--heart)}
main{max-width:1180px;margin:0 auto;padding:28px 20px 60px}
h1{font-size:26px;margin:0 0 4px;font-weight:800}
.sub{color:#5E586E;margin:0 0 18px}
.rec{background:#FBF8F1;border:3px solid #fff;border-radius:20px;padding:14px 18px;margin:0 0 28px}
.rec p{margin:0 0 6px}.rec p:last-child{margin:0}
section{margin:0 0 40px}
h2{font-size:20px;margin:0;font-weight:800}
.dir{color:#5E586E;margin:0 0 6px}
.pc{margin:0 0 12px;display:grid;gap:4px}
.pc b{display:inline-block;min-width:34px;font-size:12px;padding:1px 7px;border-radius:99px;margin-right:6px}
.pro b{background:#D5E4D6;color:#2E2A3A}.con b{background:#F5D4D6;color:#2E2A3A}
.panel{background:var(--paper);color:var(--ink);border:1px solid var(--line);border-radius:16px;padding:12px 14px;margin:0 0 12px}
.panel h3{margin:0 0 6px;font-size:12px;font-weight:700;color:var(--soft);text-transform:uppercase;letter-spacing:.05em}
.grid{display:flex;flex-wrap:wrap;gap:6px 10px}
.cell{padding:6px 8px 4px;width:196px}
.sizes{display:flex;align-items:flex-end;gap:12px;height:100px}
.nm{font-size:12px;color:var(--soft);margin-top:2px}
svg.ic{display:block;overflow:visible}
.bars{display:flex;flex-wrap:wrap;gap:14px;margin-top:6px}
.bar{display:flex;align-items:center;justify-content:space-between;width:340px;height:64px;padding:0 10px;border-radius:14px;background:var(--paper);color:var(--ink);border:1px solid var(--line)}
.bar .t{font-weight:800;font-size:18px}
.stk{width:44px;height:44px;border-radius:50%;background:#FBF8F1;border:3px solid var(--sticker);display:flex;align-items:center;justify-content:center;--ink:#2E2A3A}
.dk .stk{border-width:2px}
.cmp{display:grid;grid-template-columns:auto repeat(11,1fr);align-items:center;gap:8px 6px}
.cmp .rl{font-size:12px;font-weight:700;color:var(--soft);padding-right:8px;white-space:nowrap}
.cmp .c{display:flex;justify-content:center;align-items:center;min-height:36px}
.cmp .hd{font-size:11px;color:var(--soft);text-align:center}
.note{font-size:13px;color:#5E586E}
"""


def dart_ops(d):
    """Turn path data made by this generator (M, L, Q, C, Z) into a flat list: opcode then coordinates."""
    code = {'M': 0, 'L': 1, 'Q': 2, 'C': 3, 'Z': 4}
    argc = {'M': 2, 'L': 2, 'Q': 4, 'C': 6, 'Z': 0}
    toks = re.findall(r'[MLQCZ]|-?\d*\.?\d+', d)
    ops = []
    i = 0
    cmd = None
    while i < len(toks):
        if toks[i] in code:
            cmd = toks[i]
            i += 1
            if cmd == 'Z':
                ops.append('4')
                continue
        k = argc[cmd]
        ops.append(str(code[cmd]))
        ops.extend(toks[i:i + k])
        i += k
    return ops


HUES = {'k': 'ink', 'cot': 'cottage', 'lav': 'lavender', 'lmp': 'lamp', 'hrt': 'heart', 'cr': 'cream', 'spr': 'spruce'}
GLYPHS = [('overview', 'overview'), ('settings', 'settings'), ('heart', 'wishlistOutline'),
          ('heartf', 'wishlistFilled'), ('owned', 'owned'), ('back', 'back'), ('forward', 'forward'),
          ('search', 'search'), ('mug', 'mug'), ('missing', 'missing'), ('lock', 'lock'), ('shuffle', 'shuffle'),
          ('plus', 'plus'), ('minus', 'minus'), ('close', 'close'), ('touch', 'touch'), ('camera', 'camera')]


def dart_wrap(items, indent, width=78):
    lines, cur = [], ' ' * indent
    for it in items:
        add = it + ','
        if len(cur) + len(add) + 1 > width and cur.strip():
            lines.append(cur.rstrip())
            cur = ' ' * indent
        cur += add + ' '
    if cur.strip():
        lines.append(cur.rstrip())
    return '\n'.join(lines)


def build_dart():
    """Write the path data of Set B3 as const Dart lists. Parsed nowhere at run time."""
    small, rich = set_b3(False), set_b3(True)
    out = ['// GENERATED by tools/icons/gen_icons.py from Set B3. Do not edit by hand: change the generator and rerun it.',
           '//',
           '// Each icon is drawn on a 24 by 24 grid as stroked paths. Every path is a flat list of numbers: an opcode',
           '// (0 move, 1 line, 2 quadratic, 3 cubic, 4 close) followed by its coordinates.',
           '',
           "import 'pencil_types.dart';",
           '']
    for key, glyph in GLYPHS:
        for tag, icons in (('Small', small), ('Rich', rich)):
            out.append('const List<PencilStroke> _%s%s = <PencilStroke>[' % (glyph, tag))
            for st in icons[key]:
                assert not isinstance(st, Fill)
                ops = dart_ops(st.d)
                if not ops:  # a hatch that found no room
                    continue
                out.append('  PencilStroke(')
                out.append('    PencilHue.%s,' % HUES[st.cls])
                out.append('    %s,' % n(st.w))
                out.append('    %s,' % n(st.op if st.op else 1))
                out.append('    <double>[')
                out.append(dart_wrap(ops, 6))
                out.append('    ],')
                out.append('  ),')
            out.append('];')
            out.append('')
    out.append('/// Both drawings of every icon: [PencilDrawing.small] for sizes under 40 and [PencilDrawing.rich] above.')
    out.append('const Map<PencilGlyph, PencilDrawing> pencilDrawings = <PencilGlyph, PencilDrawing>{')
    for key, glyph in GLYPHS:
        out.append('  PencilGlyph.%s: PencilDrawing(small: _%sSmall, rich: _%sRich),' % (glyph, glyph, glyph))
    out.append('};')
    DART_OUT.parent.mkdir(parents=True, exist_ok=True)
    DART_OUT.write_text('\n'.join(out) + '\n', encoding='utf-8')


def build():
    defs = []
    sets_html = []
    for key, title, direction, fn, has_big in SETS:
        small = fn(False)
        large = fn(True) if has_big else small
        # same hand sequence => the large version only adds layers, but random jitter differs a little. Fine.
        for nm, _ in NAMES:
            defs.append('<g id="%s-%s-s" fill="none" stroke-linecap="round" stroke-linejoin="round">%s</g>' % (key, nm, ''.join(str(x) for x in small[nm])))
            defs.append('<g id="%s-%s-l" fill="none" stroke-linecap="round" stroke-linejoin="round">%s</g>' % (key, nm, ''.join(str(x) for x in large[nm])))

        panels = []
        for theme, label in (('lt', 'Light: cream paper'), ('dk', 'Dark: night paper')):
            cells = ''.join('<div class="cell"><div class="sizes">%s%s%s</div><div class="nm">%s</div></div>'
                            % (svg(key, nm, 24), svg(key, nm, 48), svg(key, nm, 96), lab) for nm, lab in NAMES)
            panels.append('<div class="panel %s"><h3>%s, 24 / 48 / 96 px</h3><div class="grid">%s</div></div>' % (theme, label, cells))
        bars = []
        for theme in ('lt', 'dk'):
            bars.append('<div class="bar %s"><div class="stk">%s</div><div class="t">Mukihylly</div><div class="stk">%s</div></div>'
                        % (theme, svg(key, 'overview', 24), svg(key, 'settings', 24)))
        pro, con = PROCON[key]
        sets_html.append(
            '<section><h2>Set %s: %s</h2><p class="dir">%s of the reference brief.</p>'
            '<p class="pc"><span class="pro"><b>PRO</b>%s</span><span class="con"><b>CON</b>%s</span></p>%s'
            '<div class="bars">%s</div></section>' % (key, title, direction, pro, con, ''.join(panels), ''.join(bars)))

    # B next to B2, at the sizes of a toolbar
    cmp_panels = []
    for theme, label in (('lt', 'Light: cream paper'), ('dk', 'Dark: night paper')):
        rows = ['<div></div>' + ''.join('<div class="hd">%s</div>' % lab for _, lab in NAMES)]
        for px in (24, 32):
            for key, rl in (('B', 'Set B'), ('B2', 'Set B2')):
                rows.append('<div class="rl">%s, %d px</div>' % (rl, px) +
                            ''.join('<div class="c">%s</div>' % svg(key, nm, px) for nm, _ in NAMES))
        cmp_panels.append('<div class="panel %s"><h3>%s</h3><div class="cmp">%s</div></div>' % (theme, label, ''.join(rows)))
    compare = ('<section><h2>Set B and Set B2 at toolbar size</h2>'
               '<p class="dir">Top row of each pair is the original, bottom row is the tuned version.</p>%s</section>'
               % ''.join(cmp_panels))

    html = ('<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><title>Mukihylly icon sets, 2026-12-08</title>'
            '<meta name="viewport" content="width=device-width,initial-scale=1"><style>%s</style></head><body><main>'
            '<h1>Mukihylly icon sets: pick one style</h1>'
            '<p class="sub">Four prototypes of the same 11 icons, hand-drawn look, original shapes, plus Set B2, the chosen Set B tuned for 24 px.</p>'
            '<div class="rec">%s</div>'
            '<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>%s</defs></svg>%s%s'
            '<p class="note">All icons are paths on a 24 by 24 viewBox: no raster, no filters, no blur, no shadow. Colours are the Cottage palette (light and night). The round stickers in the app bars keep the fixed dark ink in both themes, as in the app.</p>'
            '</main></body></html>\n') % (CSS, REC, '\n'.join(defs), compare, '\n'.join(sets_html))
    OUT.write_text(html, encoding='utf-8')
    return html


def svg(key, nm, px):
    suf = 's' if px < 40 else 'l'
    return '<svg class="ic" width="%d" height="%d" viewBox="0 0 24 24" aria-hidden="true"><use href="#%s-%s-%s"/></svg>' % (px, px, key, nm, suf)


if __name__ == '__main__':
    build()
    build_dart()
    print('written', OUT, OUT.stat().st_size)
    print('written', DART_OUT, DART_OUT.stat().st_size)
