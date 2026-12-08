"""The six app-bar scene strips (360 by 112 px: 24 px status bar, 56 px app bar, 32 px below).

Three pencil scenes and three ink scenes, named like the ids in lib/ui/screens/settings/scenes.dart. Each strip is
three layers (back, mid, front), the layers of the pop-up motion in issue 12. Keep the title zone (x 14 to 150,
y 36 to 68) quiet, and put some tone behind the sticker zone (x 240 to 348, y 27 to 77) so the white sticker ring
reads. Colour classes: s-g graphite, s-sk dusty blue, s-sg sage, s-mu mustard, s-ro rose, s-pm plum, s-co cocoa,
s-lv lavender, s-sp spruce, s-ct cottage red, s-ik ink.
"""
import math
import random

from draw import Art, catmull, ellipse, hill_ring, spruce, star4, T

W, H = 360, 112
PAPER = '#F6F1E7'


def in_title(x, y):
    return 14 <= x <= 150 and 36 <= y <= 68


def _sky_wash(a, y0, y1, cls, sp, op, w=1.0, angle=45, keep=None):
    a.hatch('back', [(-4, y0), (364, y0), (364, y1), (-4, y1)], cls, sp, w, op, angle=angle, inset=(0.5, 1.5), keep=keep,
            minlen=4)


# ======================================================================== PENCIL
def pencil_snowy_pond():
    a = Art(101)
    r = random.Random(11)
    # back: lavender sky, heavier toward the right, a low pale sun, far spruces
    _sky_wash(a, 0, 66, 's-lv', 5.2, 0.42, 1.0, keep=lambda x, y: not (in_title(x, y) and r.random() < 0.55))
    _sky_wash(a, 26, 66, 's-sk', 4.4, 0.62, 1.1, keep=lambda x, y: x > 196 or y > 52)
    sun = ellipse(204, 34, 11, 11, 18)
    a.ring_line('back', sun, 's-mu', 1.3)
    a.hatch('back', sun, 's-mu', 2.6, 1.3, 0.9, inset=(0.8, 1.4))
    far = [spruce(x, 68, hh, hh * 0.62, 3) for x, hh in
           [(196, 16), (214, 20), (238, 15), (262, 21), (286, 17), (306, 23), (330, 17), (350, 20)]]
    a.hatch('back', far, 's-sk', 2.4, 1.1, 0.8, inset=(0.4, 0.9), minlen=1.5)
    a.ring_lines('back', far, 's-g', 1.0, 0.7)
    a.line('back', [(-4, 70), (60, 66), (130, 69), (200, 67), (280, 70), (364, 66)], 's-g', 1.2, 0.75)
    # mid: snow banks, the pond, reeds
    left = [(-4, 76), (40, 74), (90, 79), (122, 88), (126, 100), (96, 112), (-4, 112)]
    a.line('mid', [(-4, 76), (40, 73), (90, 78), (124, 88), (130, 100)], 's-g', 1.4)
    a.hatch('mid', left, 's-lv', 3.8, 1.0, 0.45, inset=(1.5, 3), minlen=4, cmin=240)
    right = [(364, 74), (330, 72), (296, 77), (270, 88), (266, 100), (292, 112), (364, 112)]
    a.line('mid', [(364, 73), (328, 71), (296, 76), (272, 87), (268, 100)], 's-g', 1.4)
    a.hatch('mid', right, 's-lv', 3.8, 1.0, 0.45, inset=(1.5, 3), minlen=4, cmin=300)
    pond = ellipse(198, 98, 74, 11, 30)
    a.hatch('mid', pond, 's-sk', 3.0, 1.2, 0.85, inset=(1.2, 2.4), minlen=4)
    a.ring_line('mid', pond, 's-g', 1.3)
    for x, y in [(130, 91), (140, 94), (254, 90), (262, 94)]:
        a.line('mid', [(x, y), (x - 1.5, y - 10)], 's-sp', 1.2, smooth=False, bow=0.3)
        a.line('mid', [(x - 1.5, y - 10), (x - 1.8, y - 14)], 's-mu', 2.6, smooth=False, bow=0.1)
    # front: foreground spruces and snow
    for x, hh, ww in [(26, 38, 24), (52, 30, 20), (340, 30, 20)]:
        t = spruce(x, 111, hh, ww, 3)
        a.hatch('front', t, 's-sp', 2.6, 1.3, 0.9, inset=(0.5, 1.0), minlen=1.5)
        a.hatch('front', t, 's-sg', 2.6, 1.0, 0.6, inset=(0.8, 1.4), phase=0.5, minlen=1.5, cmin=x * 0.707 + 70)
        a.ring_line('front', t, 's-g', 1.5)
    flakes = [(r.uniform(160, 356), r.uniform(4, 70)) for _ in range(14)] + \
             [(r.uniform(4, 150), r.uniform(4, 30)) for _ in range(4)]
    a.dots('front', flakes, 's-lv', 2.2, 0.75)
    return a


def pencil_meadow_day():
    a = Art(202)
    r = random.Random(22)
    _sky_wash(a, 0, 60, 's-sk', 5.6, 0.34, 1.0, keep=lambda x, y: not in_title(x, y) or r.random() < 0.35)
    _sky_wash(a, 14, 60, 's-sk', 4.6, 0.55, 1.1, keep=lambda x, y: x > 230)
    cloud = [(190, 34), (187, 28), (194, 23), (201, 24), (205, 17), (214, 16), (220, 22), (228, 22), (233, 28),
             (230, 34)]
    a.line('back', cloud + [(190, 34)], 's-g', 1.3)
    a.hatch('back', cloud, 's-sk', 3.0, 1.0, 0.6, inset=(1, 2), cmin=280)
    far = [(-4, 68), (50, 61), (120, 67), (196, 59), (280, 65), (364, 57)]
    a.hatch('back', hill_ring(far, H + 4), 's-sg', 3.6, 1.1, 0.5, inset=(1.2, 2.5), minlen=4)
    a.line('back', far, 's-g', 1.1, 0.7)
    # mid: nearer hill, a hay field, a round tree
    mid = [(-4, 88), (60, 79), (140, 85), (236, 77), (320, 83), (364, 79)]
    a.hatch('mid', hill_ring(mid, H + 4), 's-sg', 3.2, 1.2, 0.8, inset=(1.2, 2.5), minlen=4)
    a.hatch('mid', hill_ring(mid, H + 4), 's-mu', 3.2, 1.1, 0.55, inset=(1.5, 3), minlen=4, phase=0.5,
            keep=lambda x, y: x > 90 and y > 88)
    a.line('mid', mid, 's-g', 1.4)
    crown = ellipse(206, 62, 14, 13, 18)
    a.line('mid', [(206, 76), (206.5, 68), (207, 62)], 's-co', 2.6, smooth=False, bow=0.2)
    a.hatch('mid', crown, 's-sp', 2.6, 1.2, 0.85, inset=(0.8, 1.6))
    a.hatch('mid', crown, 's-sg', 2.6, 1.1, 0.7, inset=(1.0, 2.0), phase=0.5, cmin=206 * 0.707 + 70)
    a.ring_line('mid', crown, 's-g', 1.4)
    # front: grass, flowers
    stems, bloom_r, bloom_m, bloom_l = [], [], [], []
    for i in range(11):
        x = 14 + i * 33 + r.uniform(-7, 7)
        y = r.uniform(88, 100)
        stems.append(((x, 112), (x + r.uniform(-3, 3), y)))
        [bloom_r, bloom_m, bloom_l][i % 3].append((stems[-1][1][0], y))
    a.strokes('front', stems, 's-sp', 1.2, 0.95, bow=0.9)
    a.dots('front', bloom_r, 's-ro', 6.2)
    a.dots('front', bloom_m, 's-mu', 6.2)
    a.dots('front', bloom_l, 's-lv', 6.2)
    a.dots('front', bloom_r + bloom_m + bloom_l, 's-g', 1.5)
    tufts = []
    for i in range(34):
        x = r.uniform(0, 360)
        tufts.append(((x, 112), (x + r.uniform(-4, 4), 112 - r.uniform(5, 11))))
    a.strokes('front', tufts, 's-sp', 1.1, 0.85, bow=0.5)
    return a


def pencil_sea_rocks():
    a = Art(303)
    r = random.Random(33)
    _sky_wash(a, 34, 66, 's-ro', 5.0, 0.5, 1.0, keep=lambda x, y: x > 170 or y > 54)
    _sky_wash(a, 0, 40, 's-lv', 6.0, 0.35, 1.0, keep=lambda x, y: x > 170)
    a.line('back', [(-4, 66), (120, 65), (240, 66.5), (364, 65)], 's-g', 1.2, 0.8)
    sea = [(-4, 66), (364, 66), (364, 114), (-4, 114)]
    a.hatch('back', sea, 's-sk', 3.4, 1.2, 0.72, inset=(1, 2.4), minlen=4)
    sun = [(x, y) for x, y in ellipse(204, 66, 12, 12, 24) if y <= 66]
    a.line('back', sun, 's-mu', 1.3, smooth=True)
    a.hatch('back', sun, 's-mu', 2.4, 1.2, 0.9, inset=(0.8, 1.4))
    for gx, gy, s in [(222, 22, 1.0), (240, 30, 0.8), (210, 33, 0.7)]:
        a.line('back', [(gx - 6 * s, gy - 2 * s), (gx - 2 * s, gy + 1.5 * s), (gx, gy), (gx + 2 * s, gy + 1.5 * s),
                        (gx + 6 * s, gy - 2 * s)], 's-g', 1.3)
    # the boat
    sail = [(228, 52), (228, 64), (238, 64)]
    a.hatch('mid', sail, 's-ro', 2.2, 1.1, 0.9, inset=(0.5, 1), minlen=1.5)
    a.line('mid', sail + [(228, 52)], 's-g', 1.2, smooth=False, bow=0.2)
    a.line('mid', [(224, 66), (226, 69), (238, 69), (241, 66), (224, 66)], 's-co', 1.6, smooth=False, bow=0.2)
    # waves: short horizontal dashes in rows
    dashes = []
    for row, y in enumerate([74, 80, 86, 92, 98, 104]):
        x = r.uniform(0, 16)
        while x < 360:
            ln = r.uniform(7, 18)
            dashes.append(((x, y + r.uniform(-1, 1)), (x + ln, y + r.uniform(-1, 1))))
            x += ln + r.uniform(14, 40)
    a.strokes('mid', dashes, 's-g', 1.0, 0.55, bow=0.7)
    # front: rocks
    def rock(cx, cy, rx, ry, rot=0.0, hue='s-pm'):
        ring = ellipse(cx, cy, rx, ry, 22, rot)
        a.hatch('front', ring, hue, 2.8, 1.3, 0.9, inset=(0.8, 1.6))
        a.hatch('front', ring, 's-co', 2.8, 1.1, 0.7, inset=(1.0, 2.0), phase=0.5, cmin=(cx + cy) * 0.707 + 2)
        a.ring_line('front', ring, 's-g', 1.6)
        a.line('front', [(cx - rx * 0.3, cy - ry * 0.3), (cx, cy), (cx + rx * 0.15, cy + ry * 0.45)], 's-g', 1.0, 0.6)
    for args in [(38, 100, 30, 15, -0.1), (84, 106, 20, 9, 0.1), (14, 108, 15, 11, 0.2),
                 (302, 97, 34, 17, 0.05), (342, 105, 22, 13, 0.2), (262, 107, 18, 8, 0)]:
        rock(*args)
    return a


# ======================================================================== INK
INK_ANGLE = 78


def ink_spruce_wood():
    a = Art(404, 0.8, 0.14)
    r = random.Random(44)
    # back: far trees, thin
    far = [spruce(x, 84, hh, hh * 0.6, 3) for x, hh in
           [(196, 26), (214, 34), (236, 24), (252, 36), (276, 28), (296, 38), (318, 28), (344, 36)]]
    a.hatch('back', far, 's-ik', 3.2, 0.8, 0.45, angle=INK_ANGLE, inset=(0.4, 0.9), minlen=1.5)
    a.ring_lines('back', far, 's-ik', 0.9, 0.6)
    a.line('back', [(150, 85), (220, 84), (300, 85), (364, 84)], 's-ik', 1.0, 0.6)
    # mid: spruces, dense ink on the shaded right side
    def tree(layer, x, base, hh, ww, tiers=4, dens=2.2, w=1.4):
        t = spruce(x, base, hh, ww, tiers)
        a.hatch(layer, t, 's-ik', dens, 0.95, 0.88, angle=INK_ANGLE, inset=(0.5, 1.2), minlen=1.8,
                keep=lambda px, py: px > x - 1)
        a.ring_line(layer, t, 's-ik', w)
    tree('mid', 232, 100, 52, 34, 4)
    tree('mid', 262, 104, 62, 38, 4)
    tree('mid', 20, 112, 34, 24, 3)
    tree('mid', 52, 112, 26, 20, 3)
    # front: two big trees behind the stickers
    tree('front', 304, 114, 84, 54, 5, 2.0, 1.6)
    tree('front', 340, 114, 70, 46, 5, 2.0, 1.6)
    # ground
    ticks = []
    for i in range(30):
        x = r.uniform(0, 360)
        y = 106 + r.uniform(0, 5)
        ticks.append(((x, y), (x + r.uniform(5, 12), y + r.uniform(-0.6, 0.6))))
    a.strokes('front', ticks, 's-ik', 1.0, 0.75, bow=0.3)
    # accent: red toadstools and a lit lantern
    for cx, cy, rr in [(118, 104, 7), (132, 108, 5), (106, 109, 4)]:
        cap = [(cx - rr, cy), (cx - rr * 0.8, cy - rr * 0.7), (cx, cy - rr), (cx + rr * 0.8, cy - rr * 0.7), (cx + rr, cy)]
        a.hatch('front', cap, 's-ct', 1.9, 1.2, 0.95, inset=(0.4, 0.8), minlen=1.2)
        a.line('front', cap + [(cx - rr, cy)], 's-ik', 1.2, smooth=False, bow=0.2)
        a.line('front', [(cx - rr * 0.25, cy), (cx - rr * 0.25, cy + rr * 0.9), (cx + rr * 0.25, cy + rr * 0.9),
                         (cx + rr * 0.25, cy)], 's-ik', 1.0, smooth=False, bow=0.1)
    lan = ellipse(246, 78, 4, 5, 12)
    a.hatch('front', lan, 's-mu', 1.6, 1.3, 1.0, inset=(0.3, 0.6), minlen=1)
    a.ring_line('front', lan, 's-ik', 1.1)
    a.line('front', [(246, 73), (246, 66)], 's-ik', 0.9, smooth=False, bow=0.1)
    return a


def ink_sea_rocks():
    a = Art(505, 0.8, 0.14)
    r = random.Random(55)
    sun = ellipse(205, 30, 10, 10, 20)
    a.hatch('back', sun, 's-mu', 2.4, 1.4, 1.0, inset=(0.6, 1.2), angle=INK_ANGLE)
    a.ring_line('back', sun, 's-ik', 1.2)
    a.line('back', [(-4, 70), (120, 69), (240, 70.5), (364, 69)], 's-ik', 1.2, 0.85)
    for gx, gy, s in [(238, 20, 1.0), (254, 30, 0.8), (226, 40, 0.7)]:
        a.line('back', [(gx - 6 * s, gy - 2 * s), (gx - 2 * s, gy + 1.5 * s), (gx, gy), (gx + 2 * s, gy + 1.5 * s),
                        (gx + 6 * s, gy - 2 * s)], 's-ik', 1.2)
    # the sea: rows of short vertical-ish ticks like the flood drawing, plus small wave arcs
    ticks = []
    for row in range(9):
        y = 74 + row * 4.2
        x = r.uniform(0, 5)
        while x < 360:
            ln = r.uniform(3, 5)
            ticks.append(((x, y), (x + 0.6, y + ln)))
            x += r.uniform(5.0, 8.5)
    a.strokes('mid', ticks, 's-ik', 0.8, 0.55, bow=0.2)
    arcs = []
    for y in (76, 84, 92, 100):
        x = r.uniform(0, 30)
        while x < 350:
            arcs.append((x, y + r.uniform(-1, 1)))
            x += r.uniform(46, 70)
    a.multi_lines('mid', [[(x, y), (x + 5, y - 3), (x + 10, y), (x + 15, y - 3), (x + 20, y)] for x, y in arcs],
                  's-ik', 1.1, 0.9)
    # rocks: dark on the right side
    def rock(cx, cy, rx, ry, rot=0.0, dens=2.0):
        ring = ellipse(cx, cy, rx, ry, 22, rot)
        a.hatch('front', ring, 's-ik', dens, 1.0, 0.92, angle=INK_ANGLE, inset=(0.6, 1.2), minlen=1.5,
                keep=lambda px, py: px > cx - rx * 0.35)
        a.ring_line('front', ring, 's-ik', 1.5)
    rock(300, 86, 44, 26, 0.05)
    rock(344, 100, 24, 14, 0.2)
    rock(250, 104, 22, 10, 0)
    rock(40, 104, 30, 13, -0.1)
    rock(84, 108, 20, 8, 0.1)
    # the one red accent: a buoy
    buoy = ellipse(150, 84, 5, 6, 12)
    a.hatch('front', buoy, 's-ct', 1.8, 1.5, 1.0, inset=(0.3, 0.6), minlen=1)
    a.ring_line('front', buoy, 's-ik', 1.2)
    a.line('front', [(150, 78), (150, 72)], 's-ik', 1.0, smooth=False, bow=0.1)
    return a


def ink_starry_verandah():
    a = Art(606, 0.4, 0.1)
    r = random.Random(66)
    _sky_wash(a, 0, 62, 's-lv', 4.2, 0.5, 0.9, angle=INK_ANGLE,
              keep=lambda x, y: not in_title(x, y) or r.random() < 0.4)
    # moon: crescent
    moon = ellipse(216, 26, 10, 10, 22)
    a.hatch('back', moon, 's-mu', 2.2, 1.3, 1.0, inset=(0.6, 1.2), angle=INK_ANGLE)
    a.ring_line('back', moon, 's-ik', 1.2)
    # stars: crossing strokes in yellow with an ink dot
    stars = [(180, 20, 4), (254, 16, 3.5), (292, 40, 4), (330, 22, 3.5), (196, 52, 3), (162, 36, 3), (350, 52, 3),
             (276, 22, 3)]
    a.strokes('back', [seg for x, y, s in stars for seg in (((x - s, y), (x + s, y)), ((x, y - s), (x, y + s)))],
              's-mu', 1.7, 1.0, bow=0.1)
    a.dots('back', [(x, y) for x, y, s in stars], 's-ik', 1.2)
    # far hills in dense ink
    hills = [(-4, 74), (50, 66), (110, 72), (180, 64), (250, 71), (320, 65), (364, 69)]
    a.hatch('back', hill_ring(hills, 86), 's-ik', 2.4, 0.9, 0.8, angle=INK_ANGLE, inset=(0.6, 1.4), minlen=2)
    a.line('back', hills, 's-ik', 1.3)
    # mid: a lantern on a cord and a mug on the rail
    a.line('mid', [(190, -4), (190, 44)], 's-ik', 0.9, 0.8, smooth=False, bow=0.2)
    lan = [(184, 52), (185, 46), (195, 46), (196, 52), (194, 62), (186, 62)]
    a.hatch('mid', lan, 's-mu', 1.8, 1.4, 1.0, inset=(0.4, 0.8), minlen=1.2)
    a.line('mid', lan + [(184, 52)], 's-ik', 1.3, smooth=False, bow=0.2)
    a.line('mid', [(186, 62), (185, 64), (195, 64), (194, 62)], 's-ik', 1.3, smooth=False, bow=0.1)
    glow = []
    for ang in range(0, 360, 45):
        t = math.radians(ang + 20)
        glow.append(((190 + 9 * math.cos(t), 54 + 11 * math.sin(t)), (190 + 13 * math.cos(t), 54 + 15 * math.sin(t))))
    a.strokes('mid', glow, 's-mu', 1.3, 0.9, bow=0.1)
    # front: the verandah rail
    a.line('front', [(-4, 82), (180, 81), (364, 82.5)], 's-ik', 2.0)
    a.line('front', [(-4, 85), (180, 84.4), (364, 85.5)], 's-ik', 1.0, 0.8)
    bals = []
    for i in range(27):
        x = 8 + i * 13.5
        bals.append([(x - 2, 86), (x - 3.6, 94), (x - 2.2, 104), (x - 2.6, 111), (x + 2.6, 111), (x + 2.2, 104),
                     (x + 3.6, 94), (x + 2, 86)])
    a.ring_lines('front', bals, 's-ik', 1.3)
    a.strokes('front', [((8 + i * 13.5 + 1.1, 89), (8 + i * 13.5 + 1.3, 108)) for i in range(27)], 's-ik', 1.1, 0.85,
              bow=0.2)
    # the mug on the rail
    mug = [(92, 78), (92.5, 70), (104, 70), (104.5, 78)]
    a.hatch('front', mug, 's-ct', 2.0, 1.2, 0.95, inset=(0.4, 0.8), minlen=1.2)
    a.line('front', mug + [(92, 78)], 's-ik', 1.3, smooth=False, bow=0.2)
    a.line('front', [(104.4, 72), (108.5, 73), (108.5, 76.5), (104.2, 77)], 's-ik', 1.2)
    a.strokes('front', [((95, 66), (96, 62)), ((99, 67), (100, 62)), ((102, 66), (103, 63))], 's-ik', 1.0, 0.8)
    return a


SCENES = [
    # id, title, style, factory, mood note
    ('pencil-snowy-pond', 'Snowy Pond', 'pencil', pencil_snowy_pond),
    ('pencil-meadow-day', 'Meadow Day', 'pencil', pencil_meadow_day),
    ('pencil-sea-rocks', 'Sea Rocks', 'pencil', pencil_sea_rocks),
    ('ink-spruce-wood', 'Spruce Wood', 'ink', ink_spruce_wood),
    ('ink-sea-rocks', 'Sea Rocks', 'ink', ink_sea_rocks),
    ('ink-starry-verandah', 'Starry Verandah', 'ink', ink_starry_verandah),
]
