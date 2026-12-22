"""Harbour Morning: low sun over still water, boathouses on a pier, a small boat. In the evening one lantern burns by the
red door. Somebody round looks at the boat from the water."""
import math

import engine as H
from engine import (R, aside, d, f, fill, glints, hatch, house, lamp, line, mix, pane, piece, poly, rect, ring, soft,
                    strokes, tooth)

ID = 'pencil-harbour-morning'
SKY_WIDTH = 540
QUALITY = dict(sky=42, far=62, mid=70, near=66, front=55)
SHADOW = dict(far=.2, mid=.2)
RIM = ('#FDFBF5', None)
RIMMED = ('near', 'front')

DAY = dict(sky=[(-560, '#9FBFCB'), (30, '#ABC7CF'), (90, '#CBDAD4'), (140, '#F0E1C2'), (185, '#F4CB97'), (260, '#F4CB97')],
           water=['#A9C3CB', '#C9D8D4', '#7FA2B2', '#92B2BE'], glint=['#FDF3D8', '#F8E1AE', '#F0C98E'], far='#8FA6AF', far2='#748F9B',
           ink='#2E2A33', trim='#F6F0E2', win='#D9E2DC', winsh='#8FA9B2', roof='#6B6470', roofsh='#47424F',
           red=('#A8443A', '#75302F', '#94392F'), ochre=('#D6A04A', '#9C6E2C', '#C48F3E'), blue=('#6F8FA3', '#46647A', '#5F7F94'),
           wood='#A98767', woodsh='#6E5341', woodlit='#CDB08C', wet='#4E4644', hull='#F6F0E2', hullsh='#A9B3B8', band='#3F6B84',
           cabin='#C9954F', cabinsh='#8A6030', rope='#D8BE8E', ropesh='#94754A', gull='#FBF8F1', gullsh='#A5AEB6', wing='#8B98A4',
           bill='#E0A33E', seal='#6D6A72', sealsh='#45434D', lampg='#D9E2DC', quay='#B79A7B', refl='#5E8294')
NIGHT = dict(sky=[(-560, '#1F2A4C'), (30, '#293659'), (100, '#414F77'), (150, '#6F6A88'), (190, '#B98479'), (260, '#B98479')],
             water=['#3F5078', '#5A6A90', '#2D3B60', '#4C5C84'], glint=['#FFE2A0', '#F2B565', '#B9835E'], far='#38466A', far2='#2B3858',
             ink='#191B2B', trim='#A9A9BE', win='#46557A', winsh='#2F3B5C', roof='#3A3C56', roofsh='#25273D',
             red=('#86393A', '#4A2534', '#5F2D38'), ochre=('#8C6F52', '#574446', '#6E5848'), blue=('#4A5F80', '#2D3B5A', '#3C4E6E'),
             wood='#66596A', woodsh='#3A3349', woodlit='#85778A', wet='#262539', hull='#A3AAC2', hullsh='#5F6B8E', band='#2F4668',
             cabin='#7E6050', cabinsh='#4C3A42', rope='#8E7F78', ropesh='#544A56', gull='#B4BACF', gullsh='#6D779A', wing='#5A6488',
             bill='#B98A4C', seal='#3C4058', sealsh='#23263A', lampg='#FFD98A', quay='#5E5468', refl='#2A3659')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        return s + H.stars([(60, 40), (100, 82), (46, 104), (300, 118), (340, 128), (210, 126), (330, 20), (140, 128), (90, -30),
                            (240, -60), (340, -90), (150, -110)])
    sun = ring(92, 150, 15)
    s += tooth(hatch(ring(92, 150, 34, 24), '#FBE3B0', -4, 3, 2, .8, (12, 40), .85))
    s += tooth(fill(d(sun), '#FBE2A4') + hatch(sun, '#F0AE4C', -8, 2.2, 1.6, .85))
    # long thin morning clouds
    for x, y, l in ((210, 118, 90), (300, 138, 70), (40, 104, 66), (150, -20, 100), (280, -70, 80)):
        s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FBF3E2', -2, 2.4, 2, .8, (16, 50), .85))
    return s


def far(c, night):
    s = H.water(186, 340, c['water'], 300)
    s += fill(d([(-10, 188), (-10, 176), (40, 173), (70, 180), (84, 188)]), c['far']) + H.ridge(-6, 52, 178, 5, 11, c['far'], c['far2'], 5)
    s += fill(d([(226, 188), (250, 176), (300, 170), (420, 166), (420, 188)]), c['far']) + H.ridge(262, 417, 176, 8, 18, c['far'], c['far2'], 6)
    # the lighthouse on its rock
    s += piece([(128, 188), (138, 181), (156, 178), (172, 182), (184, 188)], c['far2'], c['ink'], None, -10, 1, 3, 1.2, .4)
    s += piece([(149, 180), (151, 146), (161, 146), (163, 180)], c['trim'], c['gullsh'], c['ink'], 86, 1, 2.6, 1.1, .6, sm=False, amp=.2, lw=1)
    s += fill(poly([(149.8, 168), (150.4, 158), (161.6, 158), (162.2, 168)]), c['red'][0])
    s += piece([(151, 146), (151.6, 138), (160.4, 138), (161, 146)], c['lampg'] if not night else c['win'], c['ink'], c['ink'], 0, 1, 4, 1, .3, sm=False, amp=.1, lw=.9)
    s += piece([(149.6, 138), (156, 131), (162.4, 138)], c['red'][0], c['red'][1], c['ink'], 40, 1, 2.4, 1, .6, sm=False, amp=.1, lw=.9)
    s += line([(-6, 187.6), (120, 188), (260, 188), (417, 187.6)], c['far2'], 1.3, .6, .4)
    if not night:
        with aside(3):
            s += glints(92, 190, 334, 24, 74, c['glint'], 120)
    return s


def doors(c, col, side_windows=2, lit=False):
    def extra(at):
        p = [at('gable', .22, .02), at('gable', .22, .74), at('gable', .8, .74), at('gable', .8, .02)]
        s = piece(p, col, c['ink'], c['ink'], 88, 1, 3, 1.1, .5, sm=False, amp=.2, lw=1.2)
        s += line([at('gable', .51, .02), at('gable', .51, .74)], c['ink'], 1.1, .7, .2)
        s += line([p[1], p[2]], c['trim'], 2, 1, .2) + line([p[0], p[1]], c['trim'], 1.6, 1, .2) + line([p[2], p[3]], c['trim'], 1.6, 1, .2)
        w = [at('gable', .41, 1.42), at('gable', .63, 1.42), at('gable', .63, 1.1), at('gable', .41, 1.1)]
        s += pane(w, c, 0)
        for i in range(side_windows):
            u = .2 + i * .42
            s += pane([at('side', u, .76), at('side', u + .19, .76), at('side', u + .19, .34), at('side', u, .34)], c)
        return s
    return extra


def lantern(x, y, k, c, night):
    s = line([(x, y - 15 * k), (x, y - 11 * k)], c['ink'], 1.3, .9, .1)
    s += piece([(x - 4 * k, y - 10 * k), (x + 4 * k, y - 10 * k), (x + 4.6 * k, y), (x - 4.6 * k, y)], c['lampg'], c['ink'], c['ink'], 88, 1, 3, .8, .2, sm=False, amp=.1, lw=1.2)
    s += line([(x - 5.4 * k, y - 10.4 * k), (x, y - 13.4 * k), (x + 5.4 * k, y - 10.4 * k)], c['ink'], 1.8, .95, .1) + line([(x - 5.6 * k, y), (x + 5.6 * k, y)], c['ink'], 2, .95, .1)
    return s + (fill(d(ring(x, y - 5 * k, 2 * k, 3.4 * k)), '#FFF6DC') if night else '')


def boat(c):
    """a double-ended wooden boat with a small wheelhouse"""
    s = tooth(hatch([(62, 290), (182, 288), (170, 306), (80, 308)], c['refl'], -2, 2.4, 1.8, .75))
    s += line([(126, 270), (127, 214)], c['ink'], 2, .9, .4) + line([(127, 218), (72, 268)], c['ink'], .9, .6, .3) + line([(127, 218), (176, 266)], c['ink'], .9, .6, .3)
    s += piece([(94, 272), (95, 250), (121, 248), (122, 272)], c['cabin'], c['cabinsh'], c['ink'], 86, 1, 2.4, 1.2, .7, sm=False, amp=.3, lw=1.3)
    s += piece([(90, 251), (92, 245), (124, 243), (127, 249)], c['trim'], c['hullsh'], c['ink'], 0, 1, 3, 1, .5, sm=False, amp=.2, lw=1.2)
    s += pane([(99, 254), (107, 253.6), (107, 263), (99, 263)], c, 0) + pane([(110, 253.4), (118, 253), (118, 262.6), (110, 263)], c, 0)
    hull = soft([(58, 262), (74, 268), (120, 272), (164, 268), (186, 256), (180, 276), (164, 293), (120, 298), (80, 295), (64, 280)])
    s += piece(hull, c['hull'], c['hullsh'], c['ink'], 4, 1, 3, 1.3, .6, lw=1.6, light=lambda x, y: max(.1, min(1, (y - 264) / 22)))
    s += line(soft([(60, 268), (76, 274), (120, 278), (164, 274), (184, 263)], False), c['band'], 3.6, .95, .2)
    return s + line(soft([(58, 262), (74, 268), (120, 272), (164, 268), (186, 256)], False), c['woodsh'], 2.4, .95, .2)


def seal(x, y, c):
    s = strokes([f'M{x-19} {y+2}Q{x} {y+7} {x+20} {y+1}', f'M{x-28} {y+7}Q{x} {y+13} {x+30} {y+6}'], c['water'][1], 1.7, .95)
    s += piece(soft([(x - 11, y + 2), (x - 12, y - 8), (x - 6, y - 16), (x + 4, y - 16), (x + 11, y - 8), (x + 11, y + 2)]), c['seal'], c['sealsh'], c['ink'], 60, 1, 2.2, 1.2, .6, lw=1.2, step=4, amp=.2)
    s += fill(d(ring(x - 7, y - 8, 4.6, 3.6)), mix(c['seal'], '#FFFFFF', .22)) + fill(d(ring(x - 9.4, y - 9.6, 1.7, 1.3)), c['ink'])
    s += fill(d(ring(x - 4.6, y - 12.4, 1.4)), c['ink']) + fill(d(ring(x + 1.6, y - 12, 1.3)), c['ink'])
    return s + strokes([f'M{x-11} {y-7}l-6 -1.4', f'M{x-11} {y-6}l-6 1'], c['ink'], .8, .7)


def mid(c, night):
    s = ''
    # posts and their reflections, then the deck
    for i, x in enumerate(range(176, 420, 27)):
        y = 262 + (x - 168) * .11
        s += tooth(hatch(rect(x - 3, y + 36, x + 5, y + 56), c['refl'], 0, 3, 2, .8))
        s += piece([(x - 3, y), (x + 3.4, y), (x + 3 + R.uniform(-1, 1), y + 40), (x - 3, y + 40)], c['wood'], c['wet'], c['ink'], 86, 1, 2.4, 1.2, .8, sm=False, amp=.4, lw=1.1)
    deck = [(166, 262), (200, 238), (440, 236), (440, 292)]
    s += fill(poly(deck), c['woodlit']) + tooth(hatch(deck, c['wood'], 6, 3.4, 1.6, .7, (14, 50), .8) + hatch(deck, c['woodsh'], 6, 9, 1.2, .6, (20, 60), .8))
    s += house(218, 247, .66, c, c['ochre'], .8, extra=doors(c, c['trim'], 1))
    s += house(404, 262, 1.16, c, c['blue'], 1, extra=doors(c, c['trim'], 1))
    s += house(292, 268, 1.2, c, c['red'], .95, extra=doors(c, c['roof'], 2))
    s += lantern(238, 233, 1.05, c, night)
    if night:
        with aside(5):
            s += lamp(None, [(ring(248, 228, 27, 28), '#C9764A', .4), (ring(244, 228, 17, 19), '#F0AE5C', .5)], -24, 2.8, 1.5, (5, 16), .8, 1)
            s += lamp(None, [([(196, 258), (250, 262), (292, 272), (270, 278), (204, 268)], '#D8955A', .6), ([(214, 260), (252, 264), (270, 270), (250, 274), (216, 268)], '#FFD896', .75)], 6, 2.5, 1.7, (8, 26), .88, 2)
            s += glints(236, 288, 338, 26, 54, c['glint'], 70)
        s += lantern(238, 233, 1.05, c, night)
    s += piece([(165, 262), (300, 276.5), (440, 292), (440, 300), (300, 284), (165, 269)], c['wood'], c['woodsh'], c['ink'], 6, 1, 2.4, 1.3, .8, sm=False, amp=.4, lw=1.3)
    # a crate and a coil by the red door
    s += piece([(322, 259), (345, 261), (345, 276), (322, 273.6)], c['wood'], c['woodsh'], c['ink'], 7, 1, 3.4, 1.2, .8, sm=False, amp=.3, lw=1.1)
    for r in (9, 6, 3):
        s += line(ring(262, 269, r, r * .42), c['rope'], 2.4, 1, .2, True)
    s += line(ring(262, 269, 10.6, 4.8), c['ink'], .9, .6, .2, True)
    s += boat(c)
    return s + seal(206, 317, c)


def gull(x, y, c):
    def m(p):
        return [(x - u, v) for u, v in p]
    s = strokes([f'M{x+2} {y}l0 -8', f'M{x-4} {y}l0 -8'], c['bill'], 1.7, 1)
    s += piece(m([(14, y - 14), (30, y - 12), (27, y - 7), (12, y - 8)]), c['ink'], c['ink'], None, 0, 1, amp=.1)
    s += piece(m(soft([(-15, y - 20), (-12, y - 10), (0, y - 5), (14, y - 8), (22, y - 13), (10, y - 20), (-4, y - 25)])), c['gull'], c['gullsh'], c['ink'], 20, 1, 3.4, 1.1, .5, lw=1.3, step=4, amp=.2)
    s += piece(m(soft([(-6, y - 20), (6, y - 21), (24, y - 12), (10, y - 10), (-2, y - 12)])), c['wing'], c['ink'], None, 14, 1, 3, 1, .35, step=4, amp=.2)
    s += piece(m(soft([(-16, y - 18), (-17, y - 28), (-12, y - 34), (-4, y - 32), (-1, y - 24), (-5, y - 17)])), c['gull'], c['gullsh'], c['ink'], 60, 1, 4, 1, .4, lw=1.3, step=4, amp=.2)
    s += fill(poly(m([(-5, y - 23), (-1, y - 17), (-14, y - 15), (-14, y - 20)])), c['gull'])
    s += piece(m([(-15, y - 30.6), (-26, y - 27), (-25.6, y - 25), (-15.6, y - 26)]), c['bill'], c['ink'], c['ink'], 0, 1, 5, .8, .2, sm=False, amp=.1, lw=1)
    return s + fill(d(ring(x + 11, y - 29, 1.4)), c['ink'])


def near(c):
    """two mooring posts, cut by the page edge, and the gull that owns them"""
    s = line(soft([(38, 236), (54, 268), (64, 270), (72, 266)], False), c['ropesh'], 3.4, 1, .3, taper=False) + line(soft([(38, 235), (54, 266.4), (64, 268.6), (72, 264.6)], False), c['rope'], 2, 1, .2, taper=False)
    for x, w, y in ((57, 19, 246), (17, 34, 178)):
        p = [(x - w / 2, y), (x + w / 2, y - 1), (x + w * .54, 300), (x + w * .5, 352), (x - w * .56, 352), (x - w * .5, 290)]
        s += piece(p, c['wood'], c['woodsh'], c['ink'], 87, 1, 2.6, 1.5, .85, None, lw=1.7, sm=False, amp=.8, light=lambda u, v, x=x, w=w: max(.12, min(1, (u - x + w * .3) / w)))
        s += piece(ring(x, y, w * .5, w * .16), c['woodlit'], c['wood'], c['ink'], 10, 1, 3, 1.1, .7, lw=1.3, amp=.2)
        q = [(x - w / 2 - 1, 312), (x + w * .53, 308), (x + w * .5, 352), (x - w * .56, 352)]
        s += tooth(hatch(q, c['wet'], 84, 2.2, 1.7, .8))
    for i in range(4):
        y = 226 + i * 6
        s += line(soft([(-4, y - 2), (10, y + 3), (26, y + 2.4), (36, y - 2)], False), c['ink'], 6.6, .75, .2, taper=False)
        s += line(soft([(-4, y - 2), (10, y + 3), (26, y + 2.4), (36, y - 2)], False), c['rope'], 4.8, 1, .2, taper=False)
        s += strokes([f'M{a} {y+3.6}l3 -4' for a in range(0, 34, 5)], c['ropesh'], 1, .8)
    return s + gull(18, 178, c)


def front(c):
    """the edge of the quay"""
    q = [(-10, 314), (140, 312.5), (300, 314), (421, 312.5), (421, 345), (-10, 345)]
    s = fill(poly(q), c['quay']) + tooth(hatch(q, c['woodsh'], -1, 3.6, 1.5, .5, (16, 60), .7))
    s += line([(-10, 314), (140, 312.5), (300, 314), (421, 312.5)], c['ink'], 1.3, .6, .4)
    s += strokes([f'M{x} 312L{x+R.uniform(-3,3):.1f} 342' for x in range(26, 411, 46)], c['woodsh'], 2, .9)
    return s + ''.join(fill(d(ring(x + 5, 318, 1.2)), c['ink'], .7) + fill(d(ring(x + 39, 318, 1.2)), c['ink'], .7) for x in range(26, 411, 46))


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c, night), mid=lambda: mid(c, night),
                                          near=lambda: near(c), front=lambda: front(c)).items()):
        H.seed(31 + i)
        out[name] = make()
    return out
