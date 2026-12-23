#!/usr/bin/env python3
"""Generator for the Mukihylly pencil icons.

Run from the repo root: `python3 tools/icons/gen_icons.py`, then `dart format lib/ui/icons`. It writes
lib/ui/icons/pencil_icon_data.dart: the path data of set B3, the shipped set, as const lists. The other sets the
owner chose from are in docs/design/icon-prototypes (frozen; git history has their drawing code).

Output is deterministic: every hand is seeded. Edit the shapes here, never the generated Dart.
"""
import math
import random
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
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


class Stroke:
    """One stroked path layer: a colour class, a width, an opacity and SVG path data."""

    def __init__(self, d, cls, w, op=None):
        self.d, self.cls, self.w, self.op = d, cls, w, op

    def __str__(self):
        return '<path class="%s" d="%s" stroke-width="%s"%s/>' % (
            self.cls, self.d, n(self.w), (' opacity="%s"' % self.op) if self.op else '')


def S(d, cls, w, op=None):
    return Stroke(d, cls, w, op)


class Fill(Stroke):
    def __init__(self, d, cls):
        super().__init__(d, cls, 0)

    def __str__(self):
        return '<path class="%s" d="%s"/>' % (self.cls, self.d)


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


if __name__ == '__main__':
    build_dart()
    print('written', DART_OUT, DART_OUT.stat().st_size)
