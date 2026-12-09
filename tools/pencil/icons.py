#!/usr/bin/env python3
"""Pencil icon set for Mukihylly (style guide sections 3, 4 and 7).

Plain Python 3, standard library only. Each icon is a few geometric primitives on a
24x24 grid; render() turns them into hand-drawn looking strokes (wobble, two passes,
corner overshoot, varying width, hatched fill for the coloured icons).

    python3 tools/pencil/icons.py            # writes assets/ui/icons/*.svg and index.html
    python3 tools/pencil/icons.py heart star # only these icons (index.html is still rebuilt)

Output is deterministic: every icon name has its own fixed seed.
"""
import math
import os
import random
import sys
import zlib

INK = "#2E2A3A"
CREAM = "#F1EAD8"
HEART = "#D9707A"
LAMP = "#E8B04A"
LO, HI = 1.0, 23.0  # keep strokes inside the viewBox

OUT_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "icons"))


# ---------------------------------------------------------------- primitives

class Shape:
    def __init__(self, pts, closed=False, ov=0):
        self.pts = densify(pts)
        self.closed = closed  # a loop: the stroke runs past its start and overlaps itself
        self.ov = ov          # overshoot bits for open shapes: 1 = start, 2 = end


def densify(pts, step=0.5):
    out = [pts[0]]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step + 0.5))
        for k in range(1, n + 1):
            out.append((x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n))
    return out


def line(x1, y1, x2, y2, ov=0):
    return Shape([(x1, y1), (x2, y2)], ov=ov)


def poly(pts, closed=False, ov=0):
    return Shape(list(pts) + ([pts[0]] if closed else []), closed=closed, ov=ov)


def arc(cx, cy, r, a0, a1, ov=0):
    """Degrees, 0 = right, 90 = down (screen), so a1 > a0 runs clockwise on screen."""
    n = max(4, int(abs(a1 - a0) * math.pi / 180 * r / 0.4))
    pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)),
            cy + r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
    return Shape(pts, ov=ov)


def ellipse(cx, cy, rx, ry, start=-90, loop=True):
    n = 64
    pts = [(cx + rx * math.cos(math.radians(start + 360 * k / n)),
            cy + ry * math.sin(math.radians(start + 360 * k / n))) for k in range(n + 1)]
    return Shape(pts, closed=loop)


def circle(cx, cy, r, start=-100):
    return ellipse(cx, cy, r, r, start)


def curve(*pts, ov=0):
    """Chain of cubic Beziers: p0, c1, c2, p1, c1, c2, p2, ..."""
    out = [pts[0]]
    for i in range(0, len(pts) - 1, 3):
        p0, c1, c2, p1 = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
        for k in range(1, 25):
            t = k / 24
            u = 1 - t
            out.append((u ** 3 * p0[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t ** 3 * p1[0],
                        u ** 3 * p0[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t ** 3 * p1[1]))
    return Shape(out, ov=ov)


def wave(x0, x1, y, amp, periods, phase=0.0):
    n = 48
    return Shape([(x0 + (x1 - x0) * k / n,
                   y + amp * math.sin(phase + 2 * math.pi * periods * k / n)) for k in range(n + 1)])


def rrect(x, y, w, h, r):
    """Rounded rectangle as one loop, starting on the top edge."""
    pts = [(x + w / 2, y), (x + w - r, y)]
    for cx, cy, a in ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)):
        for k in range(1, 7):
            pts.append((cx + r * math.cos(math.radians(a + 15 * k)), cy + r * math.sin(math.radians(a + 15 * k))))
    pts.append((x + w / 2, y))
    return Shape(_dedupe(pts), closed=True)


def _dedupe(pts):
    out = [pts[0]]
    for p in pts[1:]:
        if math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 1e-6:
            out.append(p)
    return out


def dot(x, y):
    return line(x, y, x + 0.3, y + 0.1)


# --------------------------------------------------------------------- icons
# Each icon: shapes, plus optional fill = (shape index, colour or None, hatch region override).

STAR_PTS = [(12 + (9.6 if k % 2 == 0 else 4.1) * math.sin(math.pi * k / 5),
             12.9 - (9.6 if k % 2 == 0 else 4.1) * math.cos(math.pi * k / 5)) for k in range(10)]


def heart_shape():
    return curve((12, 7.2), (11, 5.2), (9.4, 4.2), (7.5, 4.2), (5, 4.2), (3, 6), (3, 8.8),
                 (3, 12.5), (6, 15.5), (12, 20), (18, 15.5), (21, 12.5), (21, 8.8),
                 (21, 6), (19, 4.2), (16.5, 4.2), (14.6, 4.2), (13, 5.2), (12, 7.2), ov=2)


def star_shape():
    return poly(STAR_PTS + [STAR_PTS[0]], ov=3)


ICONS = {
    "shelf": dict(shapes=[line(2.8, 19.5, 21.2, 19.5, 3), rrect(4.8, 4.8, 9.6, 12.7, 2.4),
                          arc(14.4, 10.8, 3.4, -80, 85, 0)]),
    "overview": dict(shapes=[line(6, 19, 6, 12, 2), line(12, 19, 12, 5), line(18, 19, 18, 9.5), line(3.2, 20, 21, 20, 3)]),
    "settings": dict(shapes=[line(3.5, 8, 9.8, 8), line(14.6, 8, 20.5, 8), circle(12.2, 8, 2.4),
                             line(3.5, 16, 14.4, 16), line(19.2, 16, 20.5, 16), circle(16.8, 16, 2.4)]),
    "search": dict(shapes=[circle(10.3, 10.3, 6.6), line(14.6, 14.8, 20.6, 20.8, 1)]),
    "heart": dict(shapes=[heart_shape()]),
    "heart-filled": dict(shapes=[heart_shape()], seed="heart", fill=(0, HEART)),
    "star": dict(shapes=[star_shape()]),
    "star-filled": dict(shapes=[star_shape()], seed="star", fill=(0, LAMP)),
    "back": dict(shapes=[line(20.5, 12, 4.5, 12, 1), poly([(11, 5), (4.2, 12), (11, 19)])]),
    "close": dict(shapes=[line(5.5, 5.5, 18.5, 18.5), line(18.5, 5.5, 5.5, 18.5)]),
    "plus": dict(shapes=[line(12, 4.5, 12, 19.5), line(4.5, 12, 19.5, 12)]),
    "minus": dict(shapes=[line(4.5, 12, 19.5, 12)]),
    "check": dict(shapes=[poly([(4, 12.5), (9.5, 18), (20, 6.5)], ov=2)]),
    "camera": dict(shapes=[rrect(2.8, 7.2, 18.4, 12.6, 2.6), circle(12, 13.5, 3.6),
                           poly([(7.2, 7.4), (9.2, 4.2), (14.8, 4.2), (16.8, 7.4)])]),
    "scenery": dict(shapes=[poly([(3, 19.5), (9, 9.5), (13, 15.5), (15.5, 12), (21, 19.5)], closed=True),
                            circle(17.6, 5.8, 2)]),
    "backup": dict(shapes=[curve((9, 16.5), (5.5, 16.5), (3.2, 14.6), (3.2, 12), (3.2, 9.8), (5, 8.2), (7.2, 8.2),
                                 (7.8, 5.4), (9.8, 3.8), (12.2, 3.8), (15, 3.8), (16.8, 5.8), (17.3, 8.3),
                                 (19.6, 8.4), (21, 10), (21, 12), (21, 14.8), (19, 16.5), (15.5, 16.5)),
                           line(12, 21, 12, 11.5, 2), poly([(8.4, 14.8), (12, 11), (15.6, 14.8)])]),
    "export": dict(shapes=[poly([(5, 12.5), (5, 20), (19, 20), (19, 12.5)]), line(12, 15.5, 12, 3.8, 2),
                           poly([(7.5, 8.2), (12, 3.8), (16.5, 8.2)])]),
    "import": dict(shapes=[poly([(5, 12.5), (5, 20), (19, 20), (19, 12.5)]), line(12, 3.8, 12, 15, 1),
                           poly([(7.5, 10.6), (12, 15.2), (16.5, 10.6)])]),
    "picture": dict(shapes=[rrect(3.4, 4.8, 17.2, 14.4, 2.2), circle(8.6, 9.8, 1.5),
                            poly([(4.6, 17.2), (9.6, 12.8), (13, 15.8), (15.4, 13.6), (19.6, 17.2)])]),
    "thanks": dict(shapes=[rrect(4.2, 10, 15.6, 10.2, 2.2), line(12, 10.2, 12, 20),
                           curve((12, 9.8), (9.4, 9), (6.2, 7.6), (7.4, 5.2), (8.6, 3.4), (11.4, 5), (12, 9.8)),
                           curve((12, 9.8), (14.6, 9), (17.8, 7.6), (16.6, 5.2), (15.4, 3.4), (12.6, 5), (12, 9.8))]),
    "about": dict(shapes=[circle(12, 12, 9), dot(12, 7.4), line(12, 11, 12, 16.6)]),
    "catalog": dict(shapes=[curve((12, 6.8), (9.6, 4.6), (6.4, 4.4), (3.4, 5.4)), line(3.4, 5.4, 3.4, 18.2),
                            curve((3.4, 18.2), (6.4, 17.2), (9.6, 17.4), (12, 19.4), (14.4, 17.4), (17.6, 17.2), (20.6, 18.2)),
                            line(20.6, 18.2, 20.6, 5.4),
                            curve((20.6, 5.4), (17.6, 4.4), (14.4, 4.6), (12, 6.8)), line(12, 6.6, 12, 19.4)]),
    "theme": dict(shapes=[circle(12, 12, 8.6), line(12, 3.4, 12, 20.6, 3)], fill=(None, INK, "half")),
    "motion": dict(shapes=[wave(3, 21, 8.8, 2.4, 1.5, 0), wave(3, 21, 15.6, 2.4, 1.5, 0.9)]),
    "sort": dict(shapes=[line(4, 6, 20, 6), line(4, 12, 15, 12), line(4, 18, 10, 18)]),
    "currency": dict(shapes=[arc(13.2, 12, 6.6, 45, 315, 0),
                             line(3.8, 9.6, 12.6, 9.6, 3), line(3.8, 14.4, 12.6, 14.4, 3)]),
    "language": dict(shapes=[circle(12, 12, 9), ellipse(12, 12, 4, 9, -90), line(3, 12, 21, 12, 3)]),
    "chevron": dict(shapes=[poly([(8.6, 4.6), (16, 12), (8.6, 19.4)])]),
    "shuffle": dict(shapes=[curve((3, 7), (10, 7), (14, 17), (20, 17)), poly([(16.8, 13.6), (20.6, 17), (16.8, 20.4)]),
                            curve((3, 17), (10, 17), (14, 7), (20, 7)), poly([(16.8, 3.6), (20.6, 7), (16.8, 10.4)])]),
    "filter": dict(shapes=[poly([(3.5, 5), (20.5, 5), (14, 12.2), (14, 19.5), (10, 17.2), (10, 12.2)], closed=True)]),
    "trash": dict(shapes=[line(3.6, 6.4, 20.4, 6.4, 3), poly([(9.4, 6), (9.4, 3.6), (14.6, 3.6), (14.6, 6)]),
                          poly([(5.8, 9), (6.8, 20.2), (17.2, 20.2), (18.2, 9)]),
                          line(10.2, 11.2, 10.4, 17), line(13.8, 11.2, 13.6, 17)]),
}


# ----------------------------------------------------------------- rendering

def seed_for(name):
    return zlib.crc32(("mukihylly-icon:" + name).encode())


def knots_fn(rng, length, lo, hi, gen):
    ks = [0.0]
    while ks[-1] < length:
        ks.append(ks[-1] + rng.uniform(lo, hi))
    vs = [gen() for _ in ks]

    def f(s):
        i = 0
        while i + 2 < len(ks) and s > ks[i + 1]:
            i += 1
        t = min(1.0, max(0.0, (s - ks[i]) / (ks[i + 1] - ks[i])))
        t = t * t * (3 - 2 * t)
        return vs[i] + (vs[i + 1] - vs[i]) * t
    return f


def arclen(pts):
    s = [0.0]
    for a, b in zip(pts, pts[1:]):
        s.append(s[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    return s


def extend(pts, at_end, amount):
    if len(pts) < 2 or amount <= 0:
        return pts
    if at_end:
        (x0, y0), (x1, y1) = pts[-min(4, len(pts))], pts[-1]
    else:
        (x0, y0), (x1, y1) = pts[min(3, len(pts) - 1)], pts[0]
    d = math.hypot(x1 - x0, y1 - y0) or 1
    ux, uy = (x1 - x0) / d, (y1 - y0) / d
    add = [(x1 + ux * k * 0.5, y1 + uy * k * 0.5) for k in range(1, int(amount / 0.5) + 1)]
    return pts + add if at_end else add[::-1] + pts


def stroke_points(shape, rng, amp, offset, spacing=(4.0, 6.0)):
    """One pass: overshoot, wobble, offset. Returns (points, base_len) where points[:base_len] is the outline."""
    pts = list(shape.pts)
    lead = 0
    if shape.closed:
        o = rng.uniform(1.2, 2.4)
        n = len(pts)
        extra, acc, i = [], 0.0, 1
        while acc < o and i < n:
            extra.append(pts[i])
            acc += math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])
            i += 1
        pts = pts + extra
        base = n
    else:
        if shape.ov & 1:
            new = extend(pts, False, rng.uniform(1.0, 2.6))
            lead = len(new) - len(pts)
            pts = new
        if shape.ov & 2:
            pts = extend(pts, True, rng.uniform(1.0, 2.6))
        base = len(pts)
    s = arclen(pts)
    L = s[-1]
    sign = lambda: rng.choice((-1, 1))
    na = knots_fn(rng, L, spacing[0], spacing[1], lambda: sign() * amp * rng.uniform(0.35, 1.0))
    nb = knots_fn(rng, L, spacing[0], spacing[1], lambda: rng.uniform(-0.25, 0.25))
    out = []
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(i - 3, 0)], pts[min(i + 3, n - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
        tx, ty = (b[0] - a[0]) / d, (b[1] - a[1]) / d
        va, vb = na(s[i]), nb(s[i])
        px = x + (-ty) * va + tx * vb + offset[0]
        py = y + tx * va + ty * vb + offset[1]
        out.append((min(HI, max(LO, px)), min(HI, max(LO, py))))
    return out, base


def rdp(pts, eps):
    if len(pts) < 3:
        return pts
    (x0, y0), (x1, y1) = pts[0], pts[-1]
    dx, dy = x1 - x0, y1 - y0
    d = math.hypot(dx, dy)
    best, idx = 0.0, 0
    for i in range(1, len(pts) - 1):
        px, py = pts[i]
        dist = abs(dy * (px - x0) - dx * (py - y0)) / d if d else math.hypot(px - x0, py - y0)
        if dist > best:
            best, idx = dist, i
    if best <= eps:
        return [pts[0], pts[-1]]
    return rdp(pts[:idx + 1], eps)[:-1] + rdp(pts[idx:], eps)


def num(v):
    t = ("%.2f" % v).rstrip("0").rstrip(".")
    if t.startswith("0."):
        t = t[1:]
    elif t.startswith("-0."):
        t = "-" + t[2:]
    return t or "0"


def taper(t):
    """Pen lifted off: width factor along the stroke, t = 0..1 (thin over the last 18 percent, a little at the start)."""
    if t > 0.82:
        return 1 - 0.5 * min(1.0, (t - 0.82) / 0.18)
    if t < 0.07:
        return 0.8 + 0.2 * t / 0.07
    return 1.0


def stroke_paths(pts, rng, wlo, whi, chunk=2.2):
    """Cut the stroke into pieces of changing width; neighbours with the same width are merged."""
    s = arclen(pts)
    wf = knots_fn(rng, s[-1], 5.0, 8.0, lambda: rng.uniform(wlo, whi))
    runs = []  # [width, [points]]
    start = 0
    while start < len(pts) - 1:
        end = start + 1
        while end < len(pts) - 1 and s[end] - s[start] < chunk:
            end += 1
        mid = (s[start] + s[end]) / 2
        w = round(wf(mid) * taper(mid / s[-1]) * 20) / 20
        piece = rdp(pts[start:end + 1], 0.05)
        if runs and runs[-1][0] == w:
            runs[-1][1].extend(piece[1:])
        else:
            runs.append([w, piece])
        start = end
    out = []
    for w, ps in runs:
        d = "M" + " ".join("%s %s" % (num(x), num(y)) for x, y in ps[:1]) + "".join("L%s %s" % (num(x), num(y)) for x, y in ps[1:])
        out.append('<path stroke-width="%s" d="%s"/>' % (num(w), d))
    return out


def shrink(poly, k):
    cx = sum(p[0] for p in poly) / len(poly)
    cy = sum(p[1] for p in poly) / len(poly)
    return [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in poly]


def hatch(poly, rng, spacing=(2.5, 3.5), pieces=(1, 3), deg=-20, half=None):
    """Parallel hatch lines at `deg` inside poly, each broken into pieces. half=(a, b, c) keeps a*x+b*y >= c only."""
    ang = math.radians(deg)
    dx, dy = math.cos(ang), math.sin(ang)
    nx, ny = -dy, dx
    pr = [(x * dx + y * dy, x * nx + y * ny) for x, y in poly]
    lo = min(p[1] for p in pr)
    hi = max(p[1] for p in pr)
    d = []
    c = lo + rng.uniform(0.6, 1.6)
    while c < hi:
        xs = []
        for (a0, b0), (a1, b1) in zip(pr, pr[1:] + pr[:1]):
            if (b0 - c) * (b1 - c) < 0:
                xs.append(a0 + (a1 - a0) * (c - b0) / (b1 - b0))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            a, b = xs[i], xs[i + 1]
            if half:  # f(u) = f0 + f1 * u, linear along the line
                ha, hb, hc = half
                f0 = ha * c * nx + hb * c * ny - hc
                f1 = ha * dx + hb * dy
                if abs(f1) < 1e-9:
                    if f0 < 0:
                        continue
                else:
                    u = -f0 / f1
                    if f1 > 0:
                        a = max(a, u)
                    else:
                        b = min(b, u)
            if b - a < 1.2:
                continue
            k = min(rng.randint(*pieces), max(1, int((b - a) / 3)))
            cuts = sorted(rng.uniform(a, b) for _ in range(k - 1))
            edges = [a] + cuts + [b]
            for j in range(k):
                u0 = edges[j] + (rng.uniform(0.2, 0.8) if j else 0)
                u1 = edges[j + 1] - (rng.uniform(0.2, 0.8) if j < k - 1 else 0)
                if u1 - u0 < 0.8:
                    continue
                p0 = (u0 * dx + c * nx, u0 * dy + c * ny)
                p1 = (u1 * dx + c * nx, u1 * dy + c * ny)
                d.append("M%s %sL%s %s" % (num(p0[0]), num(p0[1]), num(p1[0]), num(p1[1])))
        c += rng.uniform(*spacing)
    return "".join(d)


def wash_outline(outline, rng):
    """The wash is laid down a little off the line: smooth drift of up to ~1.4 units, in places."""
    pts = outline[::2] if len(outline) > 40 else outline
    s = arclen(pts)
    fx = knots_fn(rng, s[-1], 4.0, 7.0, lambda: rng.uniform(-1.4, 1.4))
    fy = knots_fn(rng, s[-1], 4.0, 7.0, lambda: rng.uniform(-1.4, 1.4))
    return [(x + fx(si), y + fy(si)) for (x, y), si in zip(pts, s)]


def render(name):
    spec = ICONS[name]
    rng = random.Random(seed_for(spec.get("seed", name)))
    fill = spec.get("fill")
    p1, p2 = [], []
    outline = None
    for idx, shape in enumerate(spec["shapes"]):
        pts, base = stroke_points(shape, rng, 0.65, (0, 0))
        if fill and fill[0] == idx:
            outline = pts[:base]
        p1.extend(stroke_paths(pts, rng, 1.15, 1.75))
        ang = rng.uniform(0, 2 * math.pi)
        mag = rng.uniform(0.4, 0.8)
        pts2, _ = stroke_points(shape, rng, 0.55, (mag * math.cos(ang), mag * math.sin(ang)))
        p2.extend(stroke_paths(pts2, rng, 0.9, 1.3, chunk=3))
    body = []
    defs = ""
    if fill:
        _, color, region = (fill + (None,))[:3]
        shade = None
        if region == "half":
            poly = [(12 + 8.6 * math.cos(math.radians(a)), 12 + 8.6 * math.sin(math.radians(a))) for a in range(-90, 91, 10)]
            poly = [(max(x, 13.0), y) for x, y in shrink(poly, 0.9)]
            wash = None
            hatch_op, hw, spacing = 0.8, 1.2, (2.0, 2.4)
        else:
            poly = shrink(outline, 0.9)
            wash = wash_outline(outline, rng)
            hatch_op, hw, spacing = 0.6, 1.0, (2.5, 3.5)
            cx = sum(x for x, _ in poly) / len(poly)
            cy = sum(y for _, y in poly) / len(poly)
            shade = (1, 1, cx + cy - 0.5)  # bottom-right side only
        if wash:
            body.append('<path fill="%s" fill-opacity=".25" stroke="none" d="%s"/>' % (
                color, "M" + "L".join("%s %s" % (num(x), num(y)) for x, y in wash) + "Z"))
        cid = "in-" + name
        defs = '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs>' % (
            cid, "M" + "L".join("%s %s" % (num(x), num(y)) for x, y in poly) + "Z")
        hd = hatch(poly, rng, spacing, (1, 1) if region == "half" else (1, 3))
        body.append('<g clip-path="url(#%s)" stroke="%s" stroke-width="%s" opacity="%s"><path d="%s"/>' % (
            cid, color, num(hw), num(hatch_op), hd))
        if shade:
            body.append('<path opacity=".6" stroke-width=".8" d="%s"/>' % hatch(poly, rng, (3.0, 4.0), (1, 2), 40, shade))
        body.append("</g>")
    body.append('<g stroke="%s" opacity=".4">%s</g>' % (INK, "".join(p2)))
    body.append('<g stroke="%s" opacity=".85">%s</g>' % (INK, "".join(p1)))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke-linecap="round" '
            'stroke-linejoin="round">%s%s</svg>\n') % (defs, "".join(body))


# ------------------------------------------------------------- contact sheet

def index_html(svgs):
    syms = []
    for name, svg in svgs.items():
        inner = svg.split(">", 1)[1].rsplit("</svg>", 1)[0].replace(INK, "currentColor")
        syms.append('<symbol id="i-%s" viewBox="0 0 24 24">%s</symbol>' % (name, inner))
    cells = {"paper": [], "night": []}
    for name in svgs:
        for theme in cells:
            if theme == "paper":
                row = "".join('<img src="%s.svg" width="%d" height="%d" alt="">' % (name, s, s) for s in (24, 48, 96))
            else:
                row = "".join('<svg width="%d" height="%d" fill="none" stroke-linecap="round" stroke-linejoin="round">'
                              '<use href="#i-%s"/></svg>' % (s, s, name) for s in (24, 48, 96))
                row = row.replace('<svg width', '<svg viewBox="0 0 24 24" width')
            cells[theme].append('<div class="c"><div class="r">%s</div><span>%s</span></div>' % (row, name))
    return """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Mukihylly pencil icons</title>
<style>
body{margin:0;font:13px/1.3 system-ui,sans-serif}
.p{padding:16px;display:flex;flex-wrap:wrap;gap:10px}
.paper{background:#F6F1E7;color:#2E2A3A}
.night{background:#232838;color:#F1EAD8}
.c{width:210px;padding:6px 8px;display:flex;flex-direction:column;gap:4px}
.r{display:flex;align-items:flex-end;gap:12px}
h2{margin:0;padding:12px 16px 0;font-size:14px}
</style></head><body>
<svg width="0" height="0" style="position:absolute">%s</svg>
<div class="paper"><h2>Paper #F6F1E7</h2><div class="p">%s</div></div>
<div class="night"><h2>Night paper #232838</h2><div class="p">%s</div></div>
</body></html>
""" % ("".join(syms), "".join(cells["paper"]), "".join(cells["night"]))


def main(argv):
    names = list(ICONS)
    if any(a not in ICONS for a in argv):
        sys.exit("unknown icon(s): " + ", ".join(a for a in argv if a not in ICONS))
    only = argv or names
    os.makedirs(OUT_DIR, exist_ok=True)
    svgs = {}
    for name in names:
        svg = render(name)
        svgs[name] = svg
        if name in only:
            with open(os.path.join(OUT_DIR, name + ".svg"), "w") as f:
                f.write(svg)
    with open(os.path.join(OUT_DIR, "index.html"), "w") as f:
        f.write(index_html(svgs))
    print("wrote %d icons to %s (largest %d bytes)" % (len(only), OUT_DIR, max(len(svgs[n]) for n in only)))


if __name__ == "__main__":
    main(sys.argv[1:])
