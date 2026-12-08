"""Drawing helpers for the scene and doodle prototypes.

Same method as tools/icons/gen_icons.py (a seeded smooth tremor plus a little jitter, baked into the path data, no SVG
filters), scaled up for pictures that are 360 px wide instead of 24 px. Everything is deterministic.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'icons'))
import gen_icons as gi  # noqa: E402

n = gi.n
S = gi.S


class SceneHand(gi.Hand):
    """The icon hand with a slower tremor: wavelength 40 to 80 px instead of 8 to 14."""

    def __init__(self, seed, amp=0.9, rj=0.15, slow=0.18):
        super().__init__(seed, amp, rj)
        self.k = [k * slow for k in self.k]


def bez(p1, c1, c2, p2, t):
    u = 1 - t
    return (u ** 3 * p1[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t ** 3 * p2[0],
            u ** 3 * p1[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t ** 3 * p2[1])


def catmull(pts, sub=8):
    """Dense points on the same Catmull-Rom curve that Hand.smooth draws."""
    out = []
    L = len(pts)
    for i in range(L - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, L - 1)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        for s in range(sub):
            out.append(bez(p1, c1, c2, p2, s / sub))
    out.append(pts[-1])
    return out


def ellipse(cx, cy, rx, ry, k=28, rot=0.0):
    c, s = math.cos(rot), math.sin(rot)
    pts = []
    for i in range(k):
        a = 2 * math.pi * i / k
        x, y = rx * math.cos(a), ry * math.sin(a)
        pts.append((cx + x * c - y * s, cy + x * s + y * c))
    return pts


def T(pts, s=1.0, ox=0.0, oy=0.0):
    return [(ox + x * s, oy + y * s) for x, y in pts]


def hatch_lines(rings, sp, h, angle=45, inset=(1.0, 2.2), minlen=3.0, phase=0.0, keep=None, cmin=None, cmax=None):
    """Hatch segments inside the rings (even-odd). angle 45 = down-left to up-right, like the icons."""
    th = math.radians(angle)
    ux, uy = math.cos(th), -math.sin(th)
    nx, ny = -uy, ux
    pts = [p for r in rings for p in r]
    cs = [x * nx + y * ny for x, y in pts]
    lo, hi = min(cs), max(cs)
    out = []
    c = lo + sp * (0.55 + phase)
    while c < hi:
        if (cmin is None or c >= cmin) and (cmax is None or c <= cmax):
            xs = []
            for ring in rings:
                for i in range(len(ring)):
                    a, b = ring[i], ring[(i + 1) % len(ring)]
                    fa = a[0] * nx + a[1] * ny - c
                    fb = b[0] * nx + b[1] * ny - c
                    if (fa < 0) != (fb < 0) and fa != fb:
                        t = fa / (fa - fb)
                        x, y = a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])
                        xs.append((x * ux + y * uy, x, y))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                (_, x0, y0), (_, x1, y1) = xs[i], xs[i + 1]
                L = math.hypot(x1 - x0, y1 - y0)
                i0, i1 = h.r.uniform(*inset), h.r.uniform(*inset)
                if L - i0 - i1 < minlen:
                    continue
                dx, dy = (x1 - x0) / L, (y1 - y0) / L
                a = (x0 + dx * i0, y0 + dy * i0)
                b = (x1 - dx * i1, y1 - dy * i1)
                if keep is None or keep((a[0] + b[0]) / 2, (a[1] + b[1]) / 2):
                    out.append((a, b))
        c += sp
    return out


class Art:
    """One picture: layers (back to front) of path strokes."""

    def __init__(self, seed, amp=0.9, rj=0.15, layers=('back', 'mid', 'front'), slow=0.18):
        self.h = SceneHand(seed, amp, rj, slow)
        self.layers = {k: [] for k in layers}

    def add(self, layer, st):
        if st is not None:
            self.layers[layer].append(st)

    def line(self, layer, pts, cls, w=1.4, op=None, smooth=True, bow=0.6):
        d = self.h.smooth(pts) if smooth else self.h.bowed(pts, bow)
        self.add(layer, S(d, cls, w, op))

    def ring_line(self, layer, ring_pts, cls, w=1.4, op=None):
        """A closed outline through ideal ring points; the end overshoots a little like a lifted pencil."""
        pts = list(ring_pts) + [ring_pts[0], ring_pts[1]]
        self.add(layer, S(self.h.smooth(pts), cls, w, op))

    def multi_lines(self, layer, runs, cls, w=1.4, op=None):
        """Several open smooth strokes in one path (one draw call)."""
        self.add(layer, S(''.join(self.h.smooth(list(r)) for r in runs), cls, w, op))

    def ring_lines(self, layer, rings, cls, w=1.4, op=None):
        """Several closed outlines in one path (one draw call)."""
        d = ''
        for ring in rings:
            d += self.h.smooth(list(ring) + [ring[0], ring[1]])
        self.add(layer, S(d, cls, w, op))

    def hatch(self, layer, rings, cls, sp=3.4, w=1.15, op=0.85, angle=45, inset=(1.0, 2.2), off=(0.7, 0.5),
              bow=0.4, minlen=3.0, **kw):
        if rings and isinstance(rings[0], tuple):
            rings = [rings]
        rings = [[(x + off[0], y + off[1]) for x, y in r] for r in rings]
        segs = hatch_lines(rings, sp, self.h, angle, inset, minlen, **kw)
        if segs:
            self.add(layer, S(self.h.hd(segs, bow), cls, w, op))

    def dots(self, layer, pts, cls, w=2.2, op=None):
        d = ''
        for x, y in pts:
            a = self.h.pt(x, y)
            d += 'M%s %sl0.1 0.1' % (n(a[0]), n(a[1]))
        self.add(layer, S(d, cls, w, op))

    def strokes(self, layer, segs, cls, w=1.2, op=None, bow=0.4):
        self.add(layer, S(self.h.hd(segs, bow), cls, w, op))

    def svg(self, layer=None):
        keys = [layer] if layer else list(self.layers)
        return ''.join('<g class="L-%s" fill="none" stroke-linecap="round" stroke-linejoin="round">%s</g>' % (k, ''.join(str(s) for s in self.layers[k])) for k in keys)

    def paths(self):
        return [s for k in self.layers for s in self.layers[k]]

    def stats(self):
        ps = self.paths()
        segs = sub = data = 0
        for s in ps:
            segs += sum(s.d.count(c) for c in 'QCL')
            sub += s.d.count('M')
            data += len(s.d)
        per = {k: len(v) for k, v in self.layers.items()}
        return {'paths': len(ps), 'segments': segs, 'subpaths': sub, 'bytes': data, 'layers': per}


# ---------- shapes ----------

def spruce(x, base, hgt, wd, tiers=4, trunk=0.12, lean=0.0):
    """Closed outline of a tiered spruce: apex, tiers down the right side, trunk, tiers up the left side."""
    top = base - hgt
    body = base - hgt * trunk
    right, left = [], []
    for i in range(tiers):
        yb = top + (body - top) * (i + 1) / tiers
        yt = top + (body - top) * i / tiers
        w = wd / 2 * (0.38 + 0.62 * (i + 1) / tiers)
        xi = x + lean * (i + 1) / tiers
        right += [(xi + w * 0.38, yt + (yb - yt) * 0.35), (xi + w, yb), (xi + w * 0.30, yb - (yb - yt) * 0.12)]
        left = [(xi - w * 0.30, yb - (yb - yt) * 0.12), (xi - w, yb), (xi - w * 0.38, yt + (yb - yt) * 0.35)] + left
    tw = max(1.5, wd * 0.06)
    return ([(x, top)] + right + [(x + lean + tw, body), (x + lean + tw, base), (x + lean - tw, base),
                                  (x + lean - tw, body)] + left)


def hill_ring(pts, bottom, x0=-4, x1=364, sub=6):
    return catmull(pts, sub) + [(x1, bottom), (x0, bottom)]


def star4(cx, cy, r, inner=0.28):
    pts = []
    for i in range(8):
        a = i * math.pi / 4 - math.pi / 2
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts
