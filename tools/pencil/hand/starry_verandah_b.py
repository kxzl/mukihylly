"""Starry Verandah, sample B, "Lights on": the same evening from the garden. The door is open, two cups wait in front of
the window, and the dog keeps the step warm."""
import math

import engine as H
from engine import R, aside, d, f, fill, glints, grass, hatch, lamp, line, mix, pane, piece, poly, ridge, ring, soft, strokes, tooth
from kitchen_table import flower
from night_kit import cup, glass_lantern, glow
from starry_verandah_a import DAY as DAY_A, NIGHT as NIGHT_A, baluster

ID = 'pencil-starry-verandah-b'
SKY_WIDTH = 540
QUALITY = dict(sky=40, far=58, house=66, near=60, front=55)
SHADOW = dict(far=.2, house=.5)
RIM = ('#FDFBF5', None)
TALL = ('house',)
RIMMED = ()

NIGHT = dict(NIGHT_A, wall='#A9774A', wallsh='#5F3F40', roof='#5A3B48', roofsh='#33243A', room='#FFCF7C', roomsh='#EDA24E', lawn='#565046', lawnsh='#35303F', stone='#A08A8C', stonesh='#5E4C62',
             grass=['#37323F', '#5C5848', '#8A7A52'], dog='#A8744A', dogsh='#5E3B38', apple='#B0503C')
DAY = dict(DAY_A, wall='#DDB262', wallsh='#A67838', roof='#8C5348', roofsh='#5E3836', room='#8F8A7C', roomsh='#6A665E', lawn='#9BAA66', lawnsh='#6B8050', stone='#CFC6B6', stonesh='#968C82',
           grass=['#5F7A4A', '#88A05A', '#B7BF74'], dog='#C48A50', dogsh='#8A5732', apple='#B4483C')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        pts = [(R.uniform(26, 390), -170 + 330 * (i + R.random()) / 62) for i in range(62)]
        s += H.stars(pts[::3]) + tooth(''.join(fill(d(ring(x, y, .9, n=6)), '#F3E6C8', .9) for i, (x, y) in enumerate(pts) if i % 3))
        s += H.crescent(92, 84, halo='#7A5A72')
    else:
        s += tooth(fill(d(ring(92, 132, 15)), '#FBEBC4') + hatch(ring(92, 132, 15), '#F0C063', -10, 2.2, 1.4, .7))
        for x, y, l in ((40, 92, 90), (110, 60, 60), (240, -50, 120)):
            s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FCF6E8', -2, 2.4, 2, .85, (16, 50), .85))
    return s


def far(c, night):
    s = fill(d([(-20, 200), (-20, 166), (50, 158), (120, 170), (180, 182), (260, 180), (440, 170), (440, 200)]), c['hill'])
    s += ridge(-6, 130, 186, 10, 20, c['hill2'], c['hilld'], 6) + H.water(188, 340, c['water'], 260)
    q = [(-20, 380), (-20, 234), (60, 228), (140, 232), (240, 246), (440, 250), (440, 380)]
    s += fill(d(q), c['lawn']) + tooth(hatch(q, c['lawnsh'], -10, 4, 1.5, .6, (8, 30), .7))
    return s + grass(-4, 200, lambda x: 234 - 4 * math.sin(x / 40), 9, c['grass'], 240)


def table(x, y, c):
    s = ''
    for a in (-22, 22):
        s += line([(x + a, y), (x + a * 1.15, y + 27)], c['ink'], 3, .95, .2)
    s += piece([(x - 30, y - 3), (x + 30, y - 5), (x + 31, y), (x - 30, y + 2)], c['woodlit'], c['woodsh'], c['ink'], -2, 1, 2.2, 1.1, .7, sm=False, amp=.2, lw=1.2)
    P = lambda *l: [(x - 12 + a * .6, y - 3 + b * .6) for a, b in l]
    s += line(soft(P((-12, -34), (-24, -34), (-24, -14), (-14, -8)), False), c['ink'], 2.4, .95, .1, taper=False)
    s += piece(P((10, -14), (22, -26), (25, -38), (30, -38), (27, -22), (13, -4)), c['pot'], c['potsh'], c['ink'], 60, 1, 2.2, 1.1, .7, lw=1.1, step=4, amp=.1)
    s += piece(P((-11, -40), (-6, -47), (6, -47), (10, -40), (16, -3), (10, 1), (-12, 1), (-17, -3)), c['pot'], c['potsh'], c['ink'], 80, 1, 2.2, 1.2, .8, lw=1.2, step=5, amp=.1)
    return s + cup(x + 8, y - 4, .72, c) + cup(x + 23, y - 5, .72, dict(c, mug=c['blue'], mugsh=c['bluesh'], band=c['mug']))


def house(c, night):
    """a yellow house from the garden, its verandah along the front. Everything runs a little down to the right"""
    def k(x):
        return (x - 190) * .035
    s = ''
    # wall of the house and its roof, which goes out of the picture
    w = [(196, 128), (421, 120), (421, 276), (196, 270)]
    s += piece(w, c['wall'], c['wallsh'], None, 88, 1, 2.6, 1.5, .8, sm=False, amp=.4)
    s += strokes([f'M{x} 128L{f(x+R.uniform(-.4,.4))} 270' for x in range(204, 420, 8)], c['wallsh'], 1, .6)
    s += piece([(196, 270), (196, 126), (190, 130), (190, 266)], c['trim'], c['trimsh'], c['ink'], 88, 1, 3, 1.1, .6, sm=False, amp=.3, lw=1.1)
    ch = [(300, 24), (300, -10), (324, -12), (324, 24)]
    s += piece(ch, c['plaid'], c['plaidsh'], c['ink'], 3, 1, 2.8, 1.3, .8, sm=False, amp=.4, lw=1.3) + piece([(296, -8), (296, -15), (328, -17), (328, -10)], c['plaid'], c['plaidsh'], c['ink'], 3, 1, 2.8, 1.3, .8, sm=False, amp=.3, lw=1.3)
    roof = [(168, 122), (232, 20), (430, 8), (430, 110), (300, 118)]
    s += piece(roof, c['roof'], c['roofsh'], None, 64, 1, 3, 1.5, .75, sm=False, amp=.8)
    for i in range(1, 8):
        y = 20 + i * 13
        x = 232 - (y - 20) * .63
        s += strokes([f'M{f(u)} {f(y-(u-x)*.055+R.uniform(-.8,.8))}q5 3 10 0' for u in range(int(x) + 2, 420, 11)], c['roofsh'], 1.2, .6)
    s += line([(168, 122), (232, 20), (430, 8)], c['ink'], 1.5, .7) + line([(168, 122), (300, 117), (430, 109)], c['trim'], 5, 1, .3, taper=False) + line([(168, 125), (300, 120), (430, 112)], c['ink'], 1.3, .8, .3)
    # the open door and the room behind it
    dq = [(232, 268), (232, 172), (270, 171), (270, 269)]
    s += fill(poly(dq), c['room']) + tooth(hatch(dq, c['roomsh'], 80, 4, 1.4, .5))
    dk = mix(c['room'], c['woodsh'], .55)
    s += line([(238, 231), (264, 230)], dk, 3, 1, .2) + line([(242, 231), (241, 262)], dk, 2.2, 1, .2) + line([(260, 231), (261, 261)], dk, 2.2, 1, .2)
    s += piece([(247, 229), (246, 220), (255, 220), (254, 229)], c['blue'], c['bluesh'], None, 80, 1, 2, 1, .5, amp=.1)
    s += strokes(['M250 220q-2 -8 -6 -11', 'M251 220q0 -8 1 -14', 'M252 220q2 -6 6 -9'], c['leaf'][1], 1.6, 1) + ''.join(fill(d(ring(x, y, 2.6, n=8)), c['plaid']) for x, y in ((244, 208), (252, 205), (258, 210)))
    s += piece([(234, 262), (268, 262), (270, 268), (232, 268)], c['plaid'], c['plaidsh'], None, 0, 1, 2.4, 1.2, .6, sm=False, amp=.1)
    s += line([(251, 188), (251, 171)], c['ink'], 1, .7, .1) + piece([(242, 194), (247, 187), (255, 187), (260, 194)], c['plaid'], c['plaidsh'], c['ink'], 0, 1, 2, 1, .5, sm=False, amp=.1, lw=1)
    s += line([(230, 269), (230, 170), (272, 169), (272, 270)], c['trim'], 4.6, 1, .2, False, False) + line([(227, 269), (227, 167), (275, 166), (275, 270)], c['ink'], 1, .7, .2, False, False)
    leaf = [(272, 270), (272, 172), (288, 178), (288, 276)]
    s += piece(leaf, c['pot'], c['potsh'], c['ink'], 88, 1, 2.4, 1.2, .7, sm=False, amp=.2, lw=1.2) + fill(poly([(275, 180), (285, 184), (285, 214), (275, 212)]), mix(c['room'], c['pot'], .35))
    # the window
    wq = [(312, 172), (386, 169), (386, 226), (312, 227)]
    s += pane(wq, dict(c, win=c['room'], winsh=c['roomsh']), 1)
    for x in (330.500, 367.500):
        s += line([(x, 171), (x, 227)], c['trim'], 1.6, 1, .1, False, False)
    for m, x0 in ((1, 314), (-1, 384)):
        q = [(x0, 173), (x0 + m * 17, 173), (x0 + m * 13, 196), (x0 + m * 4, 212), (x0, 214)]
        s += piece(q, c['cloth'], c['clothsh'], None, 84, .9, 3, 1.2, .6, amp=.3)
    s += line([(310, 170), (388, 167), (388, 228), (310, 229), (310, 170)], c['trim'], 4, 1, .2, False, False) + line([(307, 231), (391, 230)], c['ink'], 1.4, .8, .2)
    if night:
        with aside(7):
            for q in (ring(251, 218, 34, 56), ring(349, 198, 54, 42)):
                s += lamp(None, [(q, '#EFA65A', .38)], -24, 3, 1.5, (6, 18), .75, 1)
    # the deck
    s += piece([(176, 266), (421, 270), (421, 282), (170, 277)], c['floor'], c['floorsh'], None, 1, 1, 2.6, 1.3, .7, sm=False, amp=.3)
    if night:
        with aside(8):
            s += lamp(None, [([(206, 267), (421, 270), (421, 280), (200, 276)], '#D8955A', .6), ([(226, 267), (280, 268), (284, 278), (216, 277)], '#FFD896', .85), ([(316, 269), (390, 270), (392, 279), (314, 278)], '#F2BE78', .7)], 1, 2.3, 1.7, (8, 24), .88, 1)
    s += table(350, 243, c)
    q = [(170, 277), (421, 282), (421, 312), (172, 306)]
    s += fill(poly(q), mix(c['floorsh'], c['ink'], .5))
    s += strokes([f'M{x} {f(278+(x-170)*.02)}l26 28' for x in range(172, 396, 9)] + [f'M{x} {f(278+(x-170)*.02)}l-26 28' for x in range(198, 446, 9)], c['trimsh'], 2, .8)
    s += line([(170, 277), (300, 279), (421, 282)], c['trim'], 4.4, 1, .3, taper=False) + line([(170, 280), (300, 282), (421, 285)], c['ink'], 1.2, .8, .3)
    # railing right of the steps, posts, and the edge of the verandah roof
    for i in range(9):
        x = 304 + i * 14
        s += baluster(x, 246 + k(x) * .3, 279 + k(x) * .4, c)
    s += line([(296, 246), (421, 248)], c['ink'], 6.6, .8, .2, taper=False) + line([(296, 246), (421, 248)], c['trim'], 5, 1, .2, taper=False)
    for x in (182, 294, 408):
        b = 278 + (x - 170) * .02
        s += piece([(x - 4.500, 140), (x + 4.500, 140), (x + 4.500, b), (x - 4.500, b)], c['trim'], c['trimsh'], c['ink'], 88, 1, 2.6, 1.2, .8, sm=False, amp=.3, lw=1.3)
        for m in (-1, 1):
            s += line(soft([(x + m * 5, 164), (x + m * 8, 152), (x + m * 20, 145)], False), c['ink'], 4.6, .8, .2) + line(soft([(x + m * 5, 164), (x + m * 8, 152), (x + m * 20, 145)], False), c['trim'], 3.2, 1, .2)
    vr = [(162, 145), (190, 122), (421, 113), (421, 138), (300, 142)]
    s += piece(vr, c['roof'], c['roofsh'], None, 70, 1, 2.6, 1.5, .8, sm=False, amp=.5) + line([(162, 146), (300, 143), (421, 139)], c['trim'], 5.4, 1, .3, taper=False) + line([(162, 149), (300, 146), (421, 142)], c['ink'], 1.4, .85, .3)
    s += line([(190, 122), (421, 113)], c['ink'], 1.1, .6)
    # the lantern under the roof, over the steps
    if night:
        with aside(6):
            s += glow(207, 178, 26)
    s += line([(207, 148), (207, 162)], c['iron'], 1.4, .95, .1) + glass_lantern(207, 194, .95, c, night)
    # the steps
    for i in range(3):
        y, a = 277 + i * 11, i * 9
        s += piece([(200 - a, y + 3), (290 - a * .6, y + 3), (290 - a * .6, y + 12), (200 - a, y + 12)], c['floorsh'], c['ink'], None, 0, 1, 2.6, 1.2, .5, sm=False, amp=.3)
        s += piece([(196 - a, y), (290 - a * .6, y), (292 - a * .6, y + 5), (192 - a, y + 5)], c['floor'], c['floorsh'], c['ink'], 0, 1, 2.6, 1.2, .5, sm=False, amp=.3, lw=1.2)
        if night:
            with aside(20 + i):
                s += lamp([(204 - a, y), (282 - a * .6, y), (284 - a * .6, y + 5), (200 - a, y + 5)], [('#FFD08A', .85 - .12 * i)], 0, 1.8, 1.6, (8, 24), .85, 1)
    return s


def sleeping_dog(x, y, c):
    P = lambda *l: [(x + a, y + b) for a, b in l]
    s = piece(soft(P((-26, 0), (-28, -10), (-18, -19), (2, -21), (20, -17), (28, -8), (26, 0), (0, 2))), c['dog'], c['dogsh'], c['ink'], 22, 1, 2.2, 1.3, .7, lw=1.4, step=5, amp=.3)
    s += line(soft(P((26, -4), (38, -3), (42, -9)), False), c['ink'], 6, .85, .2) + line(soft(P((26, -4), (38, -3), (42, -9)), False), c['dog'], 4.4, 1, .2)
    s += piece(soft(P((-44, 1), (-46, -5), (-38, -9), (-34, -17), (-24, -19), (-16, -12), (-17, -2), (-28, 2))), c['dog'], c['dogsh'], c['ink'], 40, 1, 2.2, 1.2, .5, lw=1.3, step=4, amp=.2)
    s += piece(soft(P((-24, -18), (-17, -17), (-13, -8), (-16, 0), (-22, -3), (-25, -10))), c['dogsh'], c['ink'], c['ink'], 80, 1, 2.2, 1.1, .5, lw=1.2, step=4, amp=.1)
    return s + fill(d(ring(x - 44.6, y - 4.4, 2.2, 1.8)), c['ink']) + strokes([f'M{f(x-35)} {f(y-9)}q2.400 2 4.800 0'], c['ink'], 1.2, .95)


def near(c, night):
    """the lawn, the path of stones, an old apple tree"""
    top = [(-20, 292), (60, 284), (130, 294), (180, 304), (260, 312), (340, 310), (440, 304)]
    q = [*top, (440, 380), (-20, 380)]
    s = fill(d(q), c['lawn']) + tooth(hatch(q, c['lawnsh'], -10, 4, 1.5, .6, (8, 30), .7))
    if night:
        with aside(5):
            s += lamp(None, [([(150, 306), (300, 312), (270, 336), (70, 338)], '#A87452', .65), ([(160, 309), (280, 313), (240, 332), (112, 332)], '#DDA662', .75)], -4, 3, 1.8, (10, 30), .8)
    for x, y, r in ((226, 316, 19), (190, 321, 21), (146, 327, 24), (96, 333, 27)):
        s += piece(soft(ring(x, y, r, r * .24, 9), n=3), c['stone'], c['stonesh'], None, -3, 1, 2.8, 1.2, .5, amp=.5)
        s += line(ring(x, y + 1, r, r * .24)[0:13], c['ink'], 1.1, .6, .3)
    s += grass(-4, 172, lambda x: 296 - 8 * math.sin((x + 10) / 52) + (x / 26), 11, c['grass'], 260) + grass(300, 415, lambda x: 311 - (x - 300) * .04, 14, c['grass'], 220)
    s += sleeping_dog(232, 309, c)
    # the apple tree: trunk, crown of short strokes, some apples
    tr = [(26, 332), (38, 312), (41, 284), (36, 252), (22, 226), (2, 200), (8, 194), (30, 214), (41, 226), (43, 196), (40, 168), (47, 168), (53, 200), (55, 222), (74, 200), (96, 182), (100, 188), (80, 210), (62, 240), (58, 268), (61, 300), (70, 318), (84, 330)]
    s += piece(tr, c['wood'], c['woodsh'], c['ink'], 84, 1, 2.4, 1.4, .8, amp=.8, lw=1.4)
    bl = [[], [], []]
    for cx, cy, rx, ry in ((14, 176, 34, 24), (62, 158, 36, 22), (98, 180, 26, 17), (34, 134, 30, 20), (-6, 206, 26, 17), (76, 198, 20, 12), (74, 136, 22, 14)):
        s += tooth(fill(d(H.wob(ring(cx, cy, rx * .9, ry * .86), 4)), c['leaf'][0], .6))
        for _ in range(int(rx * ry * .36)):
            a, r = R.uniform(0, 6.283), math.sqrt(R.random()) * R.uniform(.8, 1.12)
            u, v, t = cx + rx * r * math.cos(a), cy + ry * r * math.sin(a), R.uniform(.2, 1.4)
            z = R.random() + ((u - cx) / rx * .3 if night else (cy - v) / ry * .3)
            bl[0 if z < .35 else 1 if z < .85 else 2].append(f'M{f(u)} {f(v)}l{f(5*math.cos(t))} {f(5*math.sin(t))}')
    s += tooth(''.join(strokes(b, k, 2.6, .9) for b, k in zip(bl, c['leaf'])))
    for x, y in ((12, 193), (19, 197), (66, 175), (101, 194), (108, 190), (46, 150), (82, 206), (-1, 216), (88, 160), (28, 144)):
        s += piece(ring(x, y, R.uniform(3.4, 5)), c['apple'], c['plaidsh'], c['ink'], 40, 1, 2.2, 1, .5, lw=.9, step=3, amp=.1)
    for x, y in ((92, 312), (24, 318), (112, 306)):
        s += piece(ring(x, y, 4), c['apple'], c['plaidsh'], c['ink'], 40, 1, 2.2, 1, .5, lw=.9, step=3, amp=.1)
    for i in range(16):
        x = R.uniform(306, 410)
        s += flower(x, 303 + R.uniform(-9, 14), R.uniform(3.6, 5), c['bloom'] if i % 3 else c['band'], c['gold'])
    return s


def front(c):
    q = [(-20, 328), (80, 325), (200, 330), (320, 326), (440, 328), (440, 380), (-20, 380)]
    return fill(d(q), c['lawn']) + tooth(hatch(q, c['lawnsh'], -10, 4, 1.5, .6, (8, 30), .7)) + grass(-4, 415, lambda x: 331 + 2 * math.sin(x / 40), 12, c['grass'], 420)


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c, night), house=lambda: house(c, night), near=lambda: near(c, night), front=lambda: front(c)).items()):
        H.seed(91 + i)
        out[name] = make()
    return out
