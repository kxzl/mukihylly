"""Northern Lights, sample B, "Home to the village": a kick sled with a lantern stands above a small village where every
window is lit. The lights make one wide arch over the valley."""
import math

import engine as H
from engine import R, aside, d, f, fill, hatch, house, line, piece, poly, ridge, ring, soft, spruce, strokes, tooth
from night_kit import SNOW_DAY, SNOW_NIGHT, aurora, dog, glass_lantern, glow, lit, plaid, pool

ID = 'pencil-northern-lights-b'
SKY_WIDTH = 540
QUALITY = dict(sky=40, far=58, village=66, near=64, front=55)
SHADOW = dict(far=.2, village=.4)
RIM = ('#FDFBF5', None)
TALL = ()
RIMMED = ('near', 'front')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        s += aurora([(18, 178), (36, 150), (76, 126), (136, 124), (196, 138), (252, 138), (312, 124), (370, 134), (402, 174)], lambda u: 58 + 30 * math.sin(u * 3.14), c['aur'], 2300, 0)
        s += H.stars([(34, 60), (344, 52), (56, 116), (300, 152), (60, 20), (330, -10), (200, -60), (90, -70), (330, -110), (150, -140), (250, -160)])
    else:
        s += tooth(fill(d(ring(110, 158, 13)), '#FBEBC4') + hatch(ring(110, 158, 13), '#F0C063', -10, 2.2, 1.4, .7))
        for x, y, l in ((40, 104, 90), (210, 120, 110), (300, 98, 80), (120, -40, 120)):
            s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FBF0E2', -2, 2.4, 2, .8, (16, 50), .85))
    return s


def far(c):
    a = [(-20, 260), (-20, 170), (40, 158), (96, 150), (150, 166), (204, 178), (262, 166), (322, 146), (372, 152), (440, 170), (440, 260)]
    s = fill(d(a), c['hill']) + tooth(hatch(a, c['hill2'], -32, 4, 1.4, .5, (8, 26), .6))
    s += ridge(-6, 170, 196, 12, 26, c['hill2'], c['hilld'], 6) + ridge(230, 417, 194, 12, 28, c['hill2'], c['hilld'], 6)
    return s + fill(poly(H.rect(-6, 194, 417, 340)), c['snow'])


def windows(*us):
    def make(c):
        return lambda at: ''.join(fill(poly([at(sd, u, v + .32), at(sd, u + w, v + .32), at(sd, u + w, v), at(sd, u, v)]), c['win'])
                                  + line([at(sd, u + w / 2, v), at(sd, u + w / 2, v + .32)], c['trim'], .9, .9, .1) for sd, u, v, w in us)
    return make


def smoke(x, y, c, h=36, side=1):
    p = [(x + side * (18 * i / 24 + 4 * math.sin(i / 4)), y - h * i / 24) for i in range(25)]
    return line(p, c['smoke'], 2.8, .55, .7)


def village(c, night):
    top = [(-30, 380), (-30, 204), (50, 198), (130, 204), (220, 202), (320, 200), (440, 196), (440, 380)]
    s = H.ground(top, c['snow'], c['snowsh'], .9)
    # the road down to the houses, two sled tracks
    mid = soft([(196, 350), (222, 318), (238, 290), (222, 256), (188, 240), (176, 226), (200, 212)], False, 10)
    n = len(mid)
    w = [19 * (1 - i / n) ** 1.2 + 2 for i in range(n)]
    road = [(x - a, y - a * .25) for (x, y), a in zip(mid, w)] + [(x + a, y + a * .25) for (x, y), a in zip(mid, w)][::-1]
    s += tooth(hatch(road, c['snowsh'], 12, 2.8, 1.6, .7, (6, 22), .85))
    for m in (-.45, .45):
        s += line([(x + a * m, y + a * m * .25) for (x, y), a in zip(mid, w)], c['snowdeep'], 1.7, .8, .4)
    one = windows(('side', .16, .36, .2), ('side', .6, .36, .2))
    for x, b, h, ww in ((26, 222, 66, 32), (66, 216, 46, 24), (158, 212, 40, 20), (240, 210, 44, 22), (386, 226, 90, 44)):
        s += spruce(x, b, h, ww, c['spr'], None, -1)
    for x, y, k, wall, fl, lo in ((108, 220, .42, 'ochre', True, .9), (190, 214, .34, 'red', False, .9), (346, 216, .42, 'white', False, .9), (132, 242, .5, 'red', True, 1.0)):
        s += smoke(x + (20 if not fl else -20) * k * 2, y - 96 * k, c, 26, 1)
        s += house(x, y, k, c, c[wall], lo, fl, one(c))
        if night:
            with aside(8 + int(x)):
                m = -1 if fl else 1
                s += pool(x + m * 34 * k, y + 8 * k, 44 * k, 7 * k, .9)
    # the farm: the biggest house, where the road goes
    s += smoke(306, 160, c, 46)

    def farm(at):
        door = [at('side', .42, .7), at('side', .56, .7), at('side', .56, .02), at('side', .42, .02)]
        e = piece(door, c['door'], c['ink'], c['ink'], 88, 1, 2.4, 1.1, .6, sm=False, amp=.2, lw=1.1)
        return e + lit(at, c, .12, .34, .32, .74) + lit(at, c, .68, .34, .88, .74) + lit(at, c, .34, .5, .66, .84, 'gable')
    s += piece([(302, 184), (302, 162), (312, 161), (312, 184)], c['red'][2], c['ink'], c['ink'], 4, 1, 2.8, 1.2, .5, sm=False, amp=.3, lw=1.1)
    s += house(276, 262, .92, c, c['red'], 1.05, False, farm)
    if night:
        with aside(5):
            s += H.lamp(None, [([(280, 266), (346, 257), (330, 296), (236, 300)], '#C08058', .5), ([(288, 266), (340, 259), (316, 286), (256, 290)], '#E5AC66', .68),
                               ([(294, 266), (334, 260), (310, 277), (276, 280)], '#FFD896', .75)], -8, 2.6, 1.8, (10, 30), .86)
            s += glow(292, 236, 15) + glow(337, 229, 15)
    s += piece(soft([(222, 262), (244, 256), (276, 264), (320, 259), (366, 250), (372, 256), (320, 267), (276, 271), (236, 268)]), c['snow'], c['snowsh'], None, -5, 1, 4.5, 1.3, .5)
    return s


def kicksled(x, y, c, night):
    """a kick sled seen from the side: long runners, a seat, a handle to push. (x, y) is the heel on the snow"""
    P = lambda *l: [(x + a, y + b) for a, b in l]
    s = ''
    for a, b, t in ((7, -5, 2.4), (0, 0, 3)):
        s += line(soft(P((-26 + a, 1 + b), (10 + a, 0 + b), (52 + a, 0 + b), (68 + a, -4 + b), (74 + a, -13 + b), (68 + a, -19 + b)), False), c['iron'], t, .95, .2)
        s += line(P((8 + a, b), (3 + a, -32 + b), (0 + a, -60 + b)), c['ink'], t + 2, .8, .3) + line(P((8 + a, b), (3 + a, -32 + b), (0 + a, -60 + b)), c['woodlit'], t + .6, 1, .3)
        s += line(P((42 + a, b), (38 + a, -26 + b)), c['ink'], t + 1.8, .8, .3) + line(P((42 + a, b), (38 + a, -26 + b)), c['woodlit'], t + .4, 1, .3)
    s += line(P((-9, -62), (12, -62)), c['ink'], 5, .85, .2) + line(P((-9, -62), (12, -62)), c['wood'], 3.4, 1, .2)
    s += piece(P((2, -26), (10, -32), (52, -31), (45, -25)), c['woodlit'], c['woodsh'], c['ink'], -2, 1, 2.4, 1.2, .7, sm=False, amp=.3, lw=1.3)
    # a basket under a cloth, on the seat
    s += piece(soft(P((14, -29), (11, -45), (42, -46), (40, -29))), c['ochre'][0], c['ochre'][1], c['ink'], 6, 1, 2.6, 1.3, .8, lw=1.3, step=5, amp=.3)
    s += plaid(soft(P((9, -43), (12, -52), (26, -56), (41, -52), (45, -43), (38, -39), (29, -42), (18, -38))), c, 5)
    return s


def near(c, night):
    top = [(-30, 380), (-30, 296), (30, 294), (90, 304), (160, 315), (250, 322), (340, 318), (440, 306), (440, 380)]
    s = H.ground(top, c['snow'], c['snowsh'], .9) + line(top[1:-1], c['snowdeep'], 1.4, .55, .6)
    if night:
        with aside(5):
            s += pool(66, 312, 82, 17)
    s += tooth(hatch([(26, 311), (100, 310), (112, 316), (34, 318)], c['snowdeep'], -2, 2.2, 1.4, .8))
    s += kicksled(48, 310, c, night)
    if night:
        with aside(6):
            s += glow(30, 270, 24)
    s += line([(48, 249), (31, 252), (30, 256)], c['iron'], 1.6, .9, .1) + glass_lantern(30, 288, 1.0, c, night)
    s += dog(158, 317, c, .8)
    s += piece(soft([(147, 287), (158, 290), (169, 287), (170, 281), (158, 283), (146, 281)]), c['plaid'], c['plaidsh'], c['ink'], 10, 1, 2.2, 1.1, .6, lw=1.1, step=3, amp=.1)
    s += piece([(163, 287), (169, 287), (172, 301), (165, 302)], c['plaid'], c['plaidsh'], c['ink'], 80, 1, 2.2, 1.1, .6, lw=1.1, step=3, amp=.1)
    s += spruce(402, 330, 150, 76, c['spr'], None, -1, True, 1.4)
    return s


def front(c):
    s = H.ground([(-30, 380), (-30, 324), (80, 326), (190, 329), (300, 326), (440, 320), (440, 380)], c['snow'], c['snowsh'], 1.1)
    s += strokes([f'M{x} {y}Q{f(x+R.uniform(-2,2))} {f(y-h*.6)} {f(x+R.uniform(-6,6))} {f(y-h)}' for x, y, h in ((330, 336, 22), (338, 337, 16), (12, 336, 18), (345, 337, 12))], c['wood'], 1.4, .9)
    return s


def draw(night):
    c = SNOW_NIGHT if night else SNOW_DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c), village=lambda: village(c, night), near=lambda: near(c, night), front=lambda: front(c)).items()):
        H.seed(71 + i)
        out[name] = make()
    return out
