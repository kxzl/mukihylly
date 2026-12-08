"""Doodles: the sleepy mug for the empty shelf, pin and tape for Settings notes, the trophy mug.

Palette classes are the theme ones of the icon page (k ink, cot cottage, lav lavender, lmp lamp, hrt heart, cr cream)
plus pk and pe for the plank, tp for tape and pc for the pencil grey. They follow light and dark.
"""
import math

from draw import Art, catmull, ellipse, star4, T, gi

MUG_BODY = gi.MUG_BODY
MUG_HANDLE = gi.MUG_HANDLE
RIM = [(4.8, 8.5), (10.6, 8.0), (16.2, 8.5)]


def rot(pts, deg, cx, cy):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]


def zed(a, layer, x, y, s, cls='lav', w=2.2):
    a.line(layer, [(x, y), (x + s, y), (x, y + s), (x + s, y + s)], cls, w, smooth=False, bow=0.3)


def plank(a, layer, x0, x1, y0, y1):
    ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    a.hatch(layer, ring, 'pk', 2.6, 2.0, 0.95, inset=(0.6, 1.2), off=(0, 0), minlen=3)
    a.line(layer, [(x0, y0 + 0.5), (x0 + (x1 - x0) / 2, y0), (x1, y0 + 0.5)], 'pe', 2.0)
    a.line(layer, [(x0 + 2, y1), (x1 - 2, y1)], 'pe', 2.0, smooth=False, bow=0.3)
    a.strokes(layer, [((x0 + 18, y0 + 9), (x0 + 50, y0 + 9.6)), ((x1 - 60, y0 + 13), (x1 - 22, y0 + 12.4))], 'pe', 1.1, 0.7)


def mug_parts(a, layer, s, ox, oy, deg=0, cx=0, cy=0, hatch_w=1.35, sp=2.5):
    """The icon mug silhouette, big, with the B2 two-hue hatch. Returns the ring so the caller can add a face."""
    def P(pts):
        pts = T(pts, s, ox, oy)
        return rot(pts, deg, cx, cy) if deg else pts
    body = catmull(P(MUG_BODY), 6)
    a.hatch(layer, body, 'cot', sp, hatch_w, 0.9, inset=(0.9, 1.6), off=(0.8, 0.6), minlen=2.5)
    a.hatch(layer, body, 'lmp', sp, 1.1, 0.7, inset=(1.2, 2.2), off=(0.8, 0.6), phase=0.5, minlen=2.5,
            cmin=(body[len(body) // 2][0] + body[len(body) // 2][1]) * 0.707 - 4)
    a.line(layer, P(MUG_BODY), 'k', 1.9)
    a.line(layer, P(RIM), 'k', 1.5, smooth=False, bow=0.3)
    a.line(layer, P(MUG_HANDLE), 'k', 1.9)
    return P


def sleepy_mug_a():
    """A: the mug on its plank, eyes shut, three Z."""
    a = Art(701, 0.45, 0.08, layers=('art',), slow=0.45)
    plank(a, 'art', 8, 152, 110, 130)
    s, ox, oy = 5.4, 5.0, 5.8
    P = mug_parts(a, 'art', s, ox, oy)
    for ex in (8.0, 12.6):
        a.line('art', P([(ex - 1.2, 12.6), (ex, 13.7), (ex + 1.2, 12.6)]), 'k', 1.8)
    a.dots('art', P([(6.7, 15.2), (14.2, 15.2)]), 'hrt', 5.2, 0.9)
    a.line('art', P([(9.9, 15.7), (10.5, 16.1), (11.1, 15.7)]), 'k', 1.4)
    zed(a, 'art', 112, 52, 12, 'lav', 2.4)
    zed(a, 'art', 128, 33, 9, 'lav', 2.2)
    zed(a, 'art', 140, 19, 6.5, 'lav', 2.0)
    return a


def sleepy_mug_b():
    """B: the mug tucked in under a lavender blanket, only the shut eyes above it, Z at the handle."""
    a = Art(702, 0.45, 0.08, layers=('art',), slow=0.45)
    plank(a, 'art', 8, 152, 110, 130)
    s, ox, oy = 5.4, 5.0, 5.8
    P = mug_parts(a, 'art', s, ox, oy)
    for ex in (8.0, 12.6):
        a.line('art', P([(ex - 1.2, 11.9), (ex, 12.9), (ex + 1.2, 11.9)]), 'k', 1.8)
    # the blanket: a lumpy fold edge over the lower body, wider than the mug
    fold = [(4.0, 15.0), (6.2, 14.2), (8.8, 14.9), (11.4, 14.1), (14.0, 14.8), (16.4, 14.3)]
    blanket = fold + [(16.9, 17.2), (16.6, 19.7), (4.1, 19.8), (3.8, 17.0)]
    ring = catmull(P(fold), 6) + P([(16.9, 17.2), (16.6, 19.7), (4.1, 19.8), (3.8, 17.0)])
    a.hatch('art', ring, 'lav', 2.4, 1.6, 0.95, inset=(0.6, 1.2), off=(0.4, 0.3), minlen=2)
    a.line('art', P(fold), 'k', 1.8)
    a.line('art', P([(16.4, 14.3), (16.9, 17.2), (16.6, 19.7), (4.1, 19.8), (3.8, 17.0), (4.0, 15.0)]), 'k', 1.5)
    a.dots('art', P([(6.0, 16.6), (9.4, 17.0), (12.8, 16.5), (7.6, 18.6), (11.2, 18.8)]), 'cr', 2.4, 0.95)
    zed(a, 'art', 112, 52, 12, 'lav', 2.4)
    zed(a, 'art', 128, 33, 9, 'lav', 2.2)
    zed(a, 'art', 140, 19, 6.5, 'lav', 2.0)
    return a


def sparkle(a, layer, cx, cy, r, w=1.3):
    pts = star4(cx, cy, r)
    a.hatch(layer, pts, 'lmp', max(1.7, r * 0.22), 1.9, 1.0, inset=(0.2, 0.5), off=(0.3, 0.3), minlen=1.0)
    a.ring_line(layer, pts, 'k', w * 0.7, 0.85)


def trophy_a():
    """Trophy A: the current composition, redrawn in pencil: mug, heart, four sparkles."""
    a = Art(711, 0.45, 0.08, layers=('art',), slow=0.45)
    s, ox, oy = 6.2, -3.0, 4.3
    P = mug_parts(a, 'art', s, ox, oy, hatch_w=1.45, sp=2.7)
    heart = [gi.heart_pt(2 * math.pi * i / 40) for i in range(40)]
    hp = T(heart, 1.5, 70 - 12 * 1.5 + 0, 92 - 12 * 1.5)
    a.hatch('art', hp, 'cr', 2.0, 1.8, 0.95, inset=(0.8, 1.4), off=(0.4, 0.3), minlen=1.5)
    a.line('art', T(gi.heart_runs(0.3)[0], 1.5, 70 - 18, 92 - 18), 'k', 1.4)
    a.line('art', T(gi.heart_runs(0.3)[1], 1.5, 70 - 18, 92 - 18), 'k', 1.4)
    for cx, cy, r in [(20, 28, 11), (130, 20, 9), (148, 104, 7), (12, 100, 6)]:
        sparkle(a, 'art', cx, cy, r)
    return a


def trophy_b():
    """Trophy B: the mug on a saucer between two laurel sprigs, a rosette on the body, three sparkles."""
    a = Art(712, 0.45, 0.08, layers=('art',), slow=0.45)
    # saucer
    sau = ellipse(66, 128, 48, 7, 24)
    a.hatch('art', sau, 'lav', 2.3, 1.4, 0.9, inset=(0.8, 1.4), off=(0.6, 0.5), minlen=2)
    a.ring_line('art', sau, 'k', 1.6)
    s, ox, oy = 5.6, 8.0, 12.0
    P = mug_parts(a, 'art', s, ox, oy, hatch_w=1.4, sp=2.6)
    # rosette: a scalloped disc with two tails
    cx, cy = 50, 92
    ros = []
    for i in range(16):
        ang = 2 * math.pi * i / 16
        rr = 13 if i % 2 == 0 else 11
        ros.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    tails = [(cx - 4, cy + 8), (cx - 9, cy + 24), (cx - 4, cy + 21), (cx - 1, cy + 25), (cx + 2, cy + 9)]
    a.hatch('art', tails, 'lav', 2.0, 1.3, 0.9, inset=(0.4, 0.8), off=(0.4, 0.3), minlen=1.5)
    a.line('art', tails, 'k', 1.3, smooth=False, bow=0.2)
    a.hatch('art', ros, 'cr', 2.2, 1.7, 0.95, inset=(0.5, 1.0), off=(0.4, 0.3), minlen=1.5)
    a.ring_line('art', ros, 'k', 1.4)
    heart = T([gi.heart_pt(2 * math.pi * i / 40) for i in range(40)], 0.8, cx - 12 * 0.8, cy - 12 * 0.8 + 1)
    a.hatch('art', heart, 'hrt', 1.5, 1.3, 1.0, inset=(0.3, 0.6), off=(0.2, 0.2), minlen=1)
    # laurel sprigs: the right one mirrors the left
    left_stem = [(15, 120), (11, 100), (12, 78), (17, 58), (27, 44)]
    leaves = []
    for stem in (left_stem, [(160 - x, y) for x, y in left_stem]):
        a.line('art', stem, 'k', 1.4)
        dense = catmull(stem, 8)
        for t in (0.15, 0.32, 0.5, 0.68, 0.84):
            sx, sy = dense[int(t * 32)]
            for sgn in (-1, 1):
                leaves.append(ellipse(sx + sgn * 4.6, sy - 1.5, 5.2, 2.2, 10, rot=-0.9 * sgn - 0.3))
    a.hatch('art', leaves, 'lav', 1.6, 1.1, 0.9, inset=(0.3, 0.6), off=(0.3, 0.2), minlen=1)
    a.ring_lines('art', leaves, 'k', 1.0)
    for cx2, cy2, r in [(62, 26, 12), (100, 36, 7), (30, 44, 6)]:
        sparkle(a, 'art', cx2, cy2, r)
    return a


# ----------------------------------------------------------------- pin and tape on a note (150 wide, top edge y = 0)
def tape_strip(a, layer, cx, cy, w, h, deg):
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2
    pts = [(x0, y0), (x0 + w * 0.5, y0 - 0.4), (x1, y0)]
    nz = 4
    for i in range(1, nz + 1):
        pts += [(x1 - (2.4 if i % 2 else 0), y0 + h * i / nz)]
    pts += [(x1 - w * 0.5, y1 + 0.4), (x0, y1)]
    for i in range(nz - 1, 0, -1):
        pts += [(x0 + (2.4 if i % 2 else 0), y0 + h * i / nz)]
    pts = rot(pts, deg, cx, cy)
    a.hatch('art', pts, 'tp', 2.1, 1.7, 1.0, inset=(0.4, 0.8), off=(0, 0), minlen=2)
    a.line('art', pts + [pts[0]], 'pc', 1.1, 0.8, smooth=False, bow=0.3)
    inner = rot([(x0 + 6, cy), (x1 - 6, cy)], deg, cx, cy)
    return pts, inner


def note_tape():
    a = Art(721, 0.3, 0.06, layers=('art',), slow=0.5)
    tape_strip(a, 'art', 75, 1, 58, 17, -3)
    return a


def note_pin():
    a = Art(722, 0.25, 0.05, layers=('art',), slow=0.5)
    head = ellipse(75, 5, 10, 9.4, 18)
    # the cast shadow first, a short grey stroke
    a.strokes('art', [((81, 14), (91, 21))], 'pc', 3.0, 0.5, bow=0.2)
    a.hatch('art', head, 'cot', 2.2, 1.8, 1.0, inset=(0.4, 0.8), off=(0.3, 0.2), minlen=1.2)
    a.ring_line('art', head, 'k', 1.7)
    a.line('art', [(69.5, 1.6), (71.2, -0.4), (74, -1.2)], 'cr', 2.0)
    a.dots('art', [(75.5, 6)], 'k', 1.6)
    return a


def note_corners():
    a = Art(723, 0.3, 0.06, layers=('art',), slow=0.5)
    tape_strip(a, 'art', 10, 6, 36, 13, -42)
    tape_strip(a, 'art', 140, 6, 36, 13, 42)
    return a
