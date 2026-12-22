"""Midsummer Night: the sun rests on the lake, and later only its afterglow. The one lamp is the lantern on the jetty.
Boots and a flower wreath wait there: somebody is out swimming."""
import math

import engine as H
from engine import (R, aside, d, f, fill, glints, grass, hatch, house, lamp, line, mix, pane, piece, poly, ring, soft,
                    strokes, tooth)
from harbour_morning import lantern
from kitchen_table import flower

ID = 'pencil-midsummer-night'
SKY_WIDTH = 540
QUALITY = dict(sky=42, far=62, mid=66, birch=58, near=58, front=52)
SHADOW = dict(far=.2, mid=.4, birch=.4, near=.4)
RIM = ('#FDFBF5', None)
TALL = ('birch',)
RIMMED = ()                             # grass and leaves: a paper rim round every blade looks like frost

DAY = dict(sky=[(-560, '#9FADD0'), (20, '#AEB6D6'), (80, '#CDBFD9'), (130, '#EFC9C2'), (178, '#F8D49C'), (260, '#F8D49C')],
           water=['#C3B9D2', '#DECADA', '#9E9BC0', '#B0A8CC'], glint=['#FFF3D2', '#FBDDA2', '#F3BE8E'], far='#9A9ABB', far2='#7F83A8',
           ink='#2E2A33', trim='#F3EAD7', win='#E3DCC8', winsh='#A9A3B8', roof='#8FA05E', roofsh='#5F7443', turf=['#5F7443', '#A9B56C', '#7E9252'],
           log=('#A3714C', '#694531', '#8E603F'), bank='#9BAA66', banksh='#6B8050', bankcol=['#5F7A4A', '#88A05A', '#B7BF74'],
           wood='#B08B69', woodsh='#6F5442', woodlit='#D9BE97', wet='#5A4C50', refl='#8883AC', smoke='#A79FB4',
           birch=dict(bark='#F6F0E4', barksh='#B9B2BC', mark='#3A343C', leaf=('#5E7F48', '#86A552', '#B9C76C')),
           boot='#B0473A', bootsh='#74302F', bloom='#FBF6EA', gold='#E8B04A', pink='#D98C9A', bell='#6F7FB8', skin='#E3B08E', hair='#8A5A38',
           lampg='#E8E6D6', field=['#5F7A4A', '#7F9852', '#A9B868', '#C9CC84'], fieldb='#8FA35C')
NIGHT = dict(sky=[(-560, '#222B55'), (20, '#303969'), (80, '#51518A'), (130, '#8C6B96'), (178, '#E39C80'), (260, '#E39C80')],
             water=['#5E5C8E', '#8A749C', '#3F447A', '#4E5086'], glint=['#FFE2A0', '#F2B565', '#C98A6A'], far='#444876', far2='#343A64',
             ink='#1A1B2D', trim='#8E8AA6', win='#50507E', winsh='#363A64', roof='#3F5353', roofsh='#263A42', turf=['#263A42', '#56696A', '#364C4E'],
             log=('#5D4550', '#362B40', '#4C3946'), bank='#3E5456', banksh='#273C46', bankcol=['#24383F', '#3F5A58', '#587068'],
             wood='#6B5A6C', woodsh='#3C3249', woodlit='#8D788A', wet='#2A273F', refl='#383C70', smoke='#7C78A0',
             birch=dict(bark='#A9A6C4', barksh='#66668E', mark='#20203A', leaf=('#22393F', '#37544F', '#557266')),
             boot='#8A3B3E', bootsh='#4F2736', bloom='#C6C2D6', gold='#C29254', pink='#946682', bell='#565E9A', skin='#A67F86', hair='#4C3546',
             lampg='#FFD98A', field=['#1F323A', '#2E464A', '#42605A', '#587468'], fieldb='#2D444A')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        return s + H.stars([(150, 124), (300, 112), (340, 30), (330, 122), (100, 130), (210, -20), (330, -70), (170, -90), (260, -130)])
    s += tooth(hatch(ring(214, 178, 46, 26), '#FDEBC0', -3, 3, 2.1, .7, (14, 44), .85))
    sun = ring(214, 176, 19)
    s += tooth(fill(d(sun), '#FDEFC6') + hatch(sun, '#F6C267', -6, 2.2, 1.6, .8))
    for x, y, l in ((130, 128, 100), (268, 120, 90), (250, -30, 100), (140, -80, 110)):
        s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FBE6DA', -2, 2.4, 2, .8, (16, 50), .85))
    return s


def far(c, night):
    s = H.water(188, 340, c['water'], 300)
    with aside(3):
        s += glints(214, 191, 332, 40, 92, ['#F6D3BE', '#E3A99A', '#A985A4'] if night else c['glint'], 130)
    s += fill(d([(-10, 190), (-10, 168), (60, 160), (120, 170), (170, 184), (186, 190)]), c['far']) + H.ridge(-6, 150, 176, 7, 17, c['far'], c['far2'], 6)
    s += fill(d([(262, 190), (290, 180), (340, 168), (421, 160), (421, 190)]), c['far2']) + H.ridge(300, 417, 178, 9, 22, c['far2'], c['far'], 6)
    return s + line([(-6, 190), (120, 190.4), (260, 190), (417, 189.6)], c['far2'], 1.3, .6, .4)


def swimmer(x, y, c):
    s = strokes([f'M{x-16} {y+1}Q{x} {y+5} {x+17} {y+1}', f'M{x-26} {y+4}Q{x} {y+11} {x+28} {y+4}', f'M{x-38} {y+8}Q{x} {y+18} {x+40} {y+8}'], c['water'][1], 1.6, .95)
    s += strokes([f'M{x-20} {y+3}Q{x} {y+8} {x+22} {y+3}'], c['water'][2], 1.3, .8)
    s += piece(soft([(x - 6, y + 2), (x - 6.4, y - 6), (x, y - 11), (x + 6.4, y - 6), (x + 6, y + 2)]), c['skin'], c['hair'], c['ink'], 60, 1, 4, 1, .3, lw=1, step=3, amp=.1)
    s += piece(soft([(x - 7, y - 3), (x - 6, y - 10), (x, y - 13), (x + 7, y - 9), (x + 6.6, y - 3), (x, y - 5)]), c['hair'], c['ink'], c['ink'], 70, 1, 2.4, 1, .5, lw=1, step=3, amp=.1)
    return s + piece(ring(x + 1, y - 14, 3.4), c['hair'], c['ink'], c['ink'], 40, 1, 2.4, 1, .5, lw=1, step=3, amp=.1)


def boots(x, y, c):
    s = ''
    for a in (9, 0):
        P = [(x + a - 3.6, y - 17), (x + a + 3.4, y - 17), (x + a + 3.4, y - 6), (x + a + 9, y - 3), (x + a + 9.4, y + 1), (x + a - 3.8, y + 1)]
        s += piece(P, c['boot'], c['bootsh'], c['ink'], 84, 1, 2, 1.1, .6, lw=1.2, step=3, amp=.1) + line([(x + a - 3.8, y - 15.4), (x + a + 3.4, y - 15.4)], c['trim'], 1.8, .95, .1)
    return s


def wreath(x, y, c):
    s = line(ring(x, y, 11, 4.6), c['birch']['leaf'][0], 5, 1, .5, True)
    for i in range(16):
        a = i * .393 + R.uniform(-.1, .1)
        s += fill(d(ring(x + 11 * math.cos(a), y - 1 + 4.8 * math.sin(a), 2.3, n=8)), c[('bloom', 'pink', 'gold', 'bell')[i % 4]])
    return s


def mid(c, night):
    s = H.birch(384, 250, 190, 11, c['birch'], -8, [(372, 98, 40, 24), (352, 128, 30, 18), (398, 132, 32, 24), (376, 74, 28, 20), (410, 100, 26, 24)], 900)
    s += H.spruce(424, 256, 150, 70, dict(deep=c['roofsh'], mid=c['banksh'], light=c['bank'], ink=c['ink'], bark=c['woodsh'], snow=c['bank']), None, -1, False)
    bank = [(236, 300), (250, 281), (272, 266), (310, 254), (360, 246), (440, 240), (440, 380), (236, 380)]
    s += fill(d(bank), c['bank']) + tooth(hatch(bank, c['banksh'], -14, 4, 1.5, .6, (8, 30), .7))
    # the sauna, turf on its roof

    def extra(at):
        p = [at('gable', .3, .02), at('gable', .3, .72), at('gable', .72, .72), at('gable', .72, .02)]
        e = piece(p, c['woodlit'], c['woodsh'], c['ink'], 88, 1, 3, 1.1, .7, sm=False, amp=.2, lw=1.1)
        e += fill(d(ring(*at('gable', .65, .36), 1.2)), c['ink'])
        return e + pane([at('side', .34, .74), at('side', .6, .74), at('side', .6, .36), at('side', .34, .36)], c)
    s += house(316, 262, .9, c, c['log'], .95, extra=extra)
    s += grass(296, 368, lambda x: 262 - 88 - (x - 293) * .1 + max(0, x - 350) * 1.2, 8, c['turf'], 90, 2)
    s += grass(312, 392, lambda x: 262 - 37 - (x - 312) * .05 - max(0, x - 380), 5, c['turf'], 70, 2)
    ch = [(352, 178), (352, 160), (362, 159), (362, 178)]
    s += piece(ch, c['log'][2], c['ink'], c['ink'], 4, 1, 2.8, 1.2, .5, sm=False, amp=.3, lw=1.1)
    sm = [(357 - 30 * (i / 40) - 7 * math.sin(i / 6), 156 - 52 * i / 40) for i in range(41)]
    s += line(sm, c['smoke'], 3.4, .6, .8) + line([(x + 4, y + 3) for x, y in sm[4:30]], c['smoke'], 2, .5, .8)
    s += grass(262, 420, lambda x: 276 - (x - 262) * .13, 12, c['bankcol'], 260)
    # the jetty
    for x, y in ((122, 300), (164, 294), (206, 289), (246, 284)):
        s += tooth(hatch([(x - 3, y + 22), (x + 5, y + 22), (x + 6, y + 34), (x - 3, y + 34)], c['refl'], 0, 3, 2, .8))
        s += piece([(x - 3, y), (x + 3, y), (x + 3, y + 25), (x - 3, y + 25)], c['wood'], c['wet'], c['ink'], 86, 1, 2.4, 1.2, .8, sm=False, amp=.4, lw=1.1)
    deck = [(108, 290), (258, 270), (290, 278), (286, 288), (118, 304)]
    s += fill(poly(deck), c['woodlit']) + tooth(hatch(deck, c['wood'], -7, 3.4, 1.6, .7, (14, 50), .8))
    s += strokes([f'M{x} {f(290-(x-108)*.133)}L{f(x+9)} {f(304-(x-108)*.1)}' for x in range(120, 262, 13)], c['woodsh'], 1.1, .7)
    if night:
        with aside(5):
            s += lamp(None, [([(108, 290), (196, 278), (206, 296), (118, 304)], '#D8955A', .6), ([(110, 291), (160, 284), (166, 299), (118, 303)], '#FFD896', .75)], -7, 2.5, 1.7, (8, 26), .88, 1)
            s += glints(116, 312, 339, 22, 46, c['glint'], 46)
    s += piece([(107, 290), (118, 304), (286, 288), (286, 294), (118, 311), (106, 296)], c['wood'], c['woodsh'], c['ink'], -6, 1, 2.4, 1.3, .8, sm=False, amp=.4, lw=1.3)
    s += piece([(113, 298), (114, 250), (119.5, 250), (120, 298)], c['wood'], c['woodsh'], c['ink'], 86, 1, 2.4, 1.2, .8, sm=False, amp=.3, lw=1.2)
    s += line([(116, 254), (129, 252)], c['ink'], 1.8, .95, .2)
    if night:
        with aside(6):
            s += lamp(None, [(ring(128, 266, 25), '#C9764A', .4), (ring(128, 266, 15), '#F6BC6A', .55)], -20, 2.8, 1.5, (5, 16), .8, 1)
    s += lantern(128, 272, 1.1, c, night)
    s += boots(152, 291, c) + wreath(186, 285, c)
    return s + swimmer(196, 238, c)


def birch(c):
    """the big near one, cut by the page edge, its leaves hanging over the lake"""
    return H.birch(20, 356, 640, 34, c['birch'], 16, [(56, 40, 44, 22), (24, 84, 34, 20), (78, 74, 26, 15), (96, 14, 34, 18), (20, 8, 50, 26), (66, -40, 60, 30),
                                                      (30, -90, 60, 34), (100, -80, 44, 24), (60, -150, 70, 38)], 2300, (5, 11))


def meadow(x):
    return 306 + 16 * math.sin((x + 30) / 95) + (8 if x > 250 else x * .032)


def near(c):
    top = [(x, meadow(x)) for x in range(-20, 441, 20)]
    q = top + [(440, 380), (-20, 380)]
    s = fill(d(q), c['fieldb']) + tooth(hatch(q, c['field'][0], -72, 4, 1.6, .7, (6, 16), .8))
    s += grass(-4, 415, meadow, 17, c['field'], 620) + grass(-4, 415, lambda x: meadow(x) + 12, 16, c['field'], 420)
    for i in range(34):
        x = R.uniform(4, 407)
        y = meadow(x) + R.uniform(-13, 14)
        k = i % 5
        if k < 2:
            s += flower(x, y, R.uniform(4, 5.6), c['bloom'], c['gold'])
        elif k == 2:
            s += fill(d(ring(x, y, 2.7, n=9)), c['gold'])
        elif k == 3:
            s += flower(x, y, 3.8, c['pink'], c['bloom'])
        else:
            s += ''.join(fill(d(ring(x + R.uniform(-1.5, 1.5), y + j * 3, 2, n=7)), c['bell']) for j in range(4))
    return s


def front(c):
    q = [(-20, 326), (80, 322), (200, 327), (320, 322), (440, 325), (440, 380), (-20, 380)]
    s = fill(d(q), c['fieldb']) + tooth(hatch(q, c['field'][0], -72, 4, 1.6, .7, (6, 16), .8))
    s += grass(-4, 415, lambda x: 327 + 2 * math.sin(x / 40), 13, c['field'], 460)
    for x in (18, 40, 372, 392, 402):
        s += flower(x, 322 + R.uniform(-3, 5), 4.4, c['bloom'], c['gold'])
    return s


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c, night), mid=lambda: mid(c, night), birch=lambda: birch(c),
                                          near=lambda: near(c), front=lambda: front(c)).items()):
        H.seed(41 + i)
        out[name] = make()
    return out
