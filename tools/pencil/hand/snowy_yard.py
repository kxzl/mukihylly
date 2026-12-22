"""Snowy Yard: a path home in low winter light. In the evening the windows are the one lamp, and a fox looks at them."""
import math

import engine as H
from engine import R, aside, crescent, d, f, fill, hatch, lamp, line, piece, poly, ridge, ring, spruce, strokes, tooth

ID = 'pencil-snowy-yard'
SKY_WIDTH = 540
QUALITY = dict(sky=36, far=52, mid=68, near=62, front=55)
SHADOW = dict(far=.3, mid=.5)
RIM = ('#FDFBF5', None)
RIMMED = ('near', 'front')

DAY = dict(sky=[(-560, '#8FB0C0'), (30, '#98B7C5'), (90, '#B4C9CF'), (140, '#E9D3B8'), (190, '#EDBE93'), (260, '#EDBE93')],
           far='#A3B4BE', far2='#7F96A3', fard='#6C8290', snow='#FBF7EE', snowsh='#A9BBCF', snowdeep='#8298B6',
           ink='#2E2A33', wall='#A8443A', wallsh='#75302F', wall2='#94392F', trim='#F6F0E2', roofsh='#A7B7CC',
           win='#F0C063', winsh='#D08B3A', door='#4F6B5A', smoke='#8E97A3', wood='#7B5A42', fox='#C4703A',
           foxsh='#8E4526', foxw='#F6EEDD', berry='#B4483C',
           spr=dict(deep='#2F4A44', mid='#3F6353', light='#7C9A6E', ink='#1E2F33', bark='#5B4538', snow='#FBF7EE'))
NIGHT = dict(sky=[(-560, '#232E4F'), (30, '#2C3A5E'), (100, '#3F4F78'), (150, '#6A6589'), (195, '#A8767C'), (260, '#A8767C')],
             far='#46557A', far2='#38466A', fard='#2F3B5C', snow='#8794B8', snowsh='#5C6B96', snowdeep='#45537D',
             ink='#1B1D2E', wall='#8A3A3A', wallsh='#4F2735', wall2='#6B2F38', trim='#B9B9CC', roofsh='#6675A0',
             win='#FFD27A', winsh='#F0A04A', door='#3A4A56', smoke='#7C86AA', wood='#4B3D4C', fox='#B8683C',
             foxsh='#6B3632', foxw='#E3D3C0', berry='#8E3D43',
             spr=dict(deep='#1D2C40', mid='#2B4354', light='#4C6A78', ink='#141C2E', bark='#30293A', snow='#8F9CC0'))


def cabin(c):
    F, GL, SR = (252, 252), (204, 244), (334, 241)
    s = ''
    # gable wall, side wall
    gable = [GL, (204, 203), (229, 166), (252, 207), F]
    side = [F, (252, 207), (334, 199), SR]
    s += piece(gable, c['wall'], c['wallsh'], None, 88, .92, 2.5, 1.5, .8, None, sm=False, amp=.4)
    s += piece(side, c['wall2'], c['wallsh'], None, 88, .95, 2.4, 1.5, .8, -16, sm=False, amp=.4)
    # boards, uneven
    b = [f'M{f(x)} {f(245+(x-204)*8/48)}L{f(x+R.uniform(-.5,.5))} {f(200 - 34*(1-abs(x-229)/25) + 4)}' for x in range(209, 251, 6)]
    b += [f'M{f(x)} {f(252-(x-252)*.134)}L{f(x+R.uniform(-.4,.4))} {f(209-(x-252)*.098)}' for x in range(258, 333, 7)]
    s += strokes(b, c['ink'], .9, .45)

    def win(x, y, w, h, k):
        q = [(x, y), (x + w, y - k * w), (x + w, y + h - k * w), (x, y + h)]
        g = fill(poly(q), c['win']) + hatch(q, c['winsh'], -30, 4, 1.1, .45, (3, 9), .5, 0)
        g += line([q[0], q[1], q[2], q[3], q[0]], c['trim'], 2.6, 1, .2, False, False)
        g += line([((q[0][0] + q[1][0]) / 2, (q[0][1] + q[1][1]) / 2), ((q[3][0] + q[2][0]) / 2, (q[3][1] + q[2][1]) / 2)], c['trim'], 1.4, 1, .1, False, False)
        g += line([(x, y + h * .45), (x + w, y + h * .45 - k * w)], c['trim'], 1.3, 1, .1, False, False)
        return g
    s += win(222, 188, 12, 13, -.12)
    s += win(265, 220, 15, 15, .1) + win(311, 215, 14, 15, .1)
    # door
    q = [(287, 249), (287, 217), (301, 215.6), (301, 247)]
    s += piece(q, c['door'], c['ink'], c['ink'], 88, .95, 2.4, 1.2, .6, sm=False, amp=.2, lw=1.1)
    s += fill('M297 232a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0Z', c['win'])
    # chimney behind the snow roof
    ch = [(286, 170), (286, 146), (299, 145), (299, 170)]
    s += piece(ch, c['wall2'], c['wallsh'], c['ink'], 4, .95, 2.8, 1.2, .7, sm=False, amp=.3, lw=1.2)
    s += piece([(284, 147), (285, 142), (292, 140), (300, 141), (301, 146), (292, 148)], c['snow'], c['snowsh'], None, 0, 1)
    # roof: a heavy quilt of snow, sagging lip
    roof = [(228, 158), (262, 153), (311, 153), (320, 164), (333, 183), (344, 197), (343, 205), (330, 205), (312, 209), (296, 206), (276, 212),
            (262, 210), (253, 213), (247, 206), (240, 188)]
    s += piece(roof, c['snow'], c['roofsh'], None, 62, 1, 9, 1, .0)
    s += tooth(hatch(roof, c['roofsh'], 58, 3.6, 1.3, .7, (6, 26), .55, 0, 1,
                                              lambda x, y: .25 + .75 * max(0, min(1, (y - 160) / 40))))
    lip = [(247, 206), (253, 213), (262, 210), (276, 212), (296, 206), (312, 209), (330, 205), (343, 205), (344, 200), (300, 202), (258, 205)]
    s += tooth(hatch(lip, c['snowdeep'], -4, 2, 1.3, .8))
    left = [(229, 156), (233, 162), (207, 203), (199, 209), (198, 203), (214, 180)]
    s += piece(left, c['snow'], c['roofsh'], None, -58, 1, 5, 1.1, .6)
    # contour only where it turns away from the light, lifted elsewhere
    s += line([(229, 157), (262, 153), (311, 153)], c['ink'], 1.1, .55) + line([(311, 153), (320, 164), (333, 183), (344, 198), (343, 205)], c['ink'], 1.6, .85)
    s += line([(343, 206), (330, 206), (312, 210), (296, 207), (276, 213), (262, 211), (253, 214), (247, 207), (238, 184), (229, 157), (214, 180), (198, 204), (199, 210), (206, 204)], c['ink'], 1.4, .8)
    s += line([GL, (204, 204)], c['ink'], 1.1, .7) + line([(334, 206), SR], c['ink'], 1.5, .85) + line([F, (252, 213)], c['ink'], 1.2, .7)
    # smoke: one loose pencil thought
    sm = [(293, 138)]
    for i in range(46):
        t = i / 45
        sm.append((293 + 34 * t + 9 * math.sin(t * 7), 138 - 64 * t ** 1.05 + 2.5 * math.cos(t * 26)))
    s += line(sm, c['smoke'], 3.4, .6, .8) + line([(x + 3, y + 3) for x, y in sm[4:34]], c['smoke'], 1.8, .5, .8)
    # snow drift against the wall
    dr = [(194, 250), (206, 243), (226, 248), (252, 251), (276, 249), (286, 251), (303, 248), (320, 241), (340, 240), (350, 247), (300, 262), (240, 264)]
    s += piece(dr, c['snow'], c['snowsh'], None, -5, 1, 4.5, 1.3, .5)
    return s


def fox(x, y, c, k=1.0):
    """seen from behind, sitting, looking at the window"""
    P = lambda l: [(x + a * k, y + b * k) for a, b in l]
    s = piece(P([(-10, 0), (-12, -8), (-9, -18), (-6, -27), (7, -27), (10, -16), (11, -7), (10, 0)]), c['fox'], c['foxsh'], c['ink'], 70, .95, 2, 1.1, .7, lw=1.2, step=4, amp=.3)
    s += piece(P([(8, 1), (17, 2), (26, -3), (29, -11), (24, -8), (17, -8), (9, -7)]), c['fox'], c['foxsh'], c['ink'], 10, .95, 2, 1.1, .7, lw=1.2, step=4, amp=.3)
    s += piece(P([(29, -12), (29, -5), (24, -2), (24, -8)]), c['foxw'], c['foxw'], None, 10, 1, step=3, amp=.1)
    s += piece(P([(-8, -24), (-10, -32), (-9.5, -43), (-3, -36.5), (4, -36.5), (9.5, -43), (11, -33), (16, -27), (10, -22), (0, -20)]), c['fox'], c['foxsh'], c['ink'], 60, .95, 2, 1.1, .6, lw=1.2, step=4, amp=.2)
    s += fill(poly(P([(-8, -39), (-8, -34.5), (-4.6, -35.4)])), c['ink'], .8) + fill(poly(P([(8, -39), (5.2, -35.4), (8.6, -33.8)])), c['ink'], .8)
    s += fill(d(P([(14, -28.4), (17, -27), (14.4, -25.4)])), c['ink'])
    return s


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        s += crescent(92, 62)
        s += H.stars([(48, 30), (128, 126), (212, 128), (300, 128), (344, 112), (62, 112), (330, 30), (30, 78), (150, 20),
                      (250, -20), (60, -40), (320, -60), (190, -80), (100, -100)])
    else:
        sun = ring(98, 168, 14)
        s += tooth(fill(d(sun), '#F7E2B0', .95) + hatch(sun, '#F0C063', -12, 2.2, 1.4, .8))
    return s


def far(c):
    return (ridge(-6, 417, 208, 22, 38, c['far'], c['far2'], 7) + ridge(-4, 200, 216, 26, 44, c['far2'], c['fard'], 9)
            + ridge(300, 416, 214, 30, 52, c['far2'], c['fard'], 9) + fill(poly(H.rect(-6, 206, 417, 340)), c['far2']))


def lamplight():
    """two windows fall on the snow in three flat steps, and warm the wall round each pane"""
    s = ''
    for g, col, op in ((0, '#C9925E', .55), (1, '#E9B36A', .75), (2, '#FFD896', .8)):
        for x0, x1, y0, sl in ((263, 283, 254, -58), (309, 328, 248, 10)):
            q = [(x0 - 6 + 4 * g, y0), (x1 + 6 - 4 * g, y0), (x1 + sl + 26 - 11 * g, y0 + 62 - 18 * g),
                 (x0 + sl - 14 + 8 * g, y0 + 62 - 18 * g)]
            s += lamp(q, [(col, op)])
    for x, y in ((228, 194), (272, 226), (318, 221)):
        for r, op in ((21, .32), (15, .4)):
            s += lamp(ring(x, y, r), [('#FFB95E', op)], -24, 2.6, 1.4, (5, 16), .8, 1)
    return s


def mid(c, night):
    s = H.ground([(-30, 380), (-30, 214), (60, 208), (150, 214), (240, 210), (330, 214), (440, 206), (440, 380)],
                 c['snow'], c['snowsh'])
    for x, b, h, w in ((172, 226, 66, 34), (152, 232, 84, 42), (360, 236, 104, 52), (394, 244, 130, 66)):
        s += spruce(x, b, h, w, c['spr'], '#B98A5A' if night and x == 360 else None, -1)
    s += cabin(c)
    if night:
        with aside(5):
            s += lamplight()
    # footprints: someone came home
    for i in range(17):
        t = i / 16
        x, y, k = 226 + 62 * t ** .8 + 20 * math.sin(t * 3), 330 - 74 * t, 1.5 - .95 * t
        x += 4.2 * k * (1 if i % 2 else -1)
        s += fill(d([(x - 2.4 * k, y), (x, y - 1.6 * k), (x + 2.4 * k, y), (x, y + 1.6 * k)]), c['snowdeep'], .85)
    # a fence with snow caps
    s += line([(8, 250), (52, 246), (100, 249), (158, 246)], c['wood'], 3.2, .95, .8)
    s += line([(8, 260), (60, 256), (158, 256)], c['wood'], 2.8, .95, .8)
    for x, y in ((20, 262), (52, 260), (84, 262), (116, 258), (146, 260)):
        s += piece([(x - 3, y + 6), (x - 2.6, y - 23), (x + 2.6, y - 24), (x + 3, y + 6)], c['wood'], c['ink'], c['ink'],
                   88, .95, 2, 1, .5, lw=1.1, amp=.4)
        s += fill(d([(x - 5, y - 22), (x - 3, y - 27), (x + 1, y - 29), (x + 5, y - 25), (x + 5, y - 22)]), c['snow'])
    return s + line([(10, 247.6), (52, 243.6), (100, 246.6), (156, 243.6)], c['snow'], 2.6, 1, .8)


def twigs(tw, c, berries):
    """dry stalks in the snow, some with berries"""
    s = strokes([f'M{x} {y}Q{f(x+R.uniform(-3,3))} {f(y-h*.6)} {f(x+R.uniform(-7,7))} {f(y-h)}' for x, y, h in tw],
                c['wood'], 1.4, .9)
    for x, y, h in tw[:berries]:
        for _ in range(4):
            s += fill(d(ring(x + R.uniform(-7, 7), y - h + R.uniform(-3, 8), 1.9, n=8)), c['berry'])
    return s


def near(c):
    s = H.ground([(-30, 380), (-30, 272), (40, 268), (96, 284), (170, 302), (250, 322), (330, 326), (380, 314), (440, 296),
                  (440, 380)], c['snow'], c['snowsh'], .9)
    s += line([(60, 273), (96, 284.5), (170, 302.5), (250, 322), (320, 326)], c['snowdeep'], 1.6, .6, .8)
    s += spruce(20, 322, 262, 128, c['spr'], None, 1, True, 1.5)
    s += H.ground([(-20, 330), (-20, 318), (4, 314), (30, 317), (62, 315), (92, 322), (104, 330)], c['snow'], c['snowsh'], 1.2)
    s += twigs([(334, 330, 26), (342, 331, 34), (349, 329, 22), (384, 320, 26), (391, 321, 18)], c, 3)
    s += tooth(hatch([(136, 303), (182, 303), (196, 309), (146, 309)], c['snowdeep'], -4, 2, 1.4, .8))
    return s + fox(152, 304, c, .95)


def front(c):
    s = H.ground([(-30, 380), (-30, 318), (60, 316), (150, 324), (260, 326), (350, 318), (440, 314), (440, 380)],
                 c['snow'], c['snowsh'], 1.1)
    return s + twigs([(16, 334, 20), (24, 336, 15), (394, 335, 20), (388, 336, 14)], c, 1)


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c), mid=lambda: mid(c, night),
                                          near=lambda: near(c), front=lambda: front(c)).items()):
        H.seed(11 + i)
        out[name] = make()
    return out
