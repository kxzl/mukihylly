"""Kitchen Table: morning light through the window onto bread and flowers. In the evening the lamp over the table is the
one light. Somebody small has found the bread."""
import math

import engine as H
from engine import (R, aside, crescent, d, f, fill, hatch, lamp, line, mix, piece, poly, rect, ring, soft, strokes, tooth)

ID = 'pencil-kitchen-table'
SKY_WIDTH = 540
QUALITY = dict(sky=40, window=68, lamp=70, table=72, near=66, front=55)
SHADOW = dict(window=.45, lamp=.5, table=.6)
RIM = ('#FDFBF5', None)
TALL = ('lamp',)
RIMMED = ('near', 'front')

DAY = dict(sky=[(-560, '#EBDDC0'), (60, '#EFE2C6'), (200, '#F0E0BE'), (240, '#E9D5AE'), (345, '#E2CBA2')],
           panel='#9DB0A2', panelsh='#7C9488', rail='#F3EAD7', ink='#2E2A33', frame='#F6F0E2', framesh='#C9BC9F',
           air=['#A9C6D0', '#D5E0D6'], hill='#93AE8E', hill2='#7A9A76', field='#B9C483', curtain='#F4E9D8', check='#B4574A',
           wood='#B98658', woodsh='#7F5536', woodlit='#D9AE7C', edge='#946440', plate='#F6F0E2', blue='#5F83A0',
           bluesh='#3D5C78', red='#B0473A', redsh='#7C2F2C', redlit='#CF7060', cream='#F3E8D0', creamsh='#C9B48C',
           bread='#C98A48', breadsh='#8D5527', breadlit='#EBC587', stem='#5F7D50', leaf='#7E9A62', bloom='#FBF6EA',
           bell='#6E7FB4', gold='#E2B056', mouse='#8C7F7C', mousesh='#5C5254', ear='#D9A79A', shade='#4F6B5A',
           shadesh='#33493F', bulb='#F6E8C6', steam='#A79F9A', light='#FBEFCF', cloth='#EFE4CF', rug=['#B9685A', '#EFE4CF', '#8DA3B0'])
NIGHT = dict(sky=[(-560, '#2A2638'), (40, '#3A3244'), (130, '#5A4648'), (240, '#6B5047'), (345, '#4E3D42')],
             panel='#4B5560', panelsh='#38424F', rail='#7A6C66', ink='#1D1A28', frame='#8F8480', framesh='#5F5660',
             air=['#26345A', '#4C5684'], hill='#2F3D5A', hill2='#27334F', field='#3A4A66', curtain='#96847A', check='#6E3B40',
             wood='#8F6242', woodsh='#573A30', woodlit='#C48B52', edge='#5E4034', plate='#B7A795', blue='#4B627E',
             bluesh='#2F4059', red='#93403A', redsh='#582A30', redlit='#C46A50', cream='#CDB693', creamsh='#8C755E',
             bread='#AE7440', breadsh='#6B4029', breadlit='#E0AE68', stem='#48603F', leaf='#5F7650', bloom='#E3D0AC',
             bell='#5A6494', gold='#C8924A', mouse='#74666A', mousesh='#453C48', ear='#B98474', shade='#3C5650',
             shadesh='#263A3C', bulb='#FFE2A0', steam='#8E8290', light='#FFD27A', cloth='#A08C78',
             rug=['#6B4048', '#857A78', '#4A5A74'])


def sky(c, night):
    s = H.sweep(c['sky'])
    if not night:
        # the sun through the window, on the wall beside it
        s += tooth(''.join(hatch([(x, 128 + i * 4), (x + 44, 118 + i * 4), (x + 60, 176 + i * 4), (x + 16, 188 + i * 4)],
                                 '#FDF4DA', -12, 2.6, 2, .75, (10, 40), .9, 2) for i, x in enumerate((210, 262))))
    # a boarded lower wall and its rail
    q = [(26, 236), (120, 234), (250, 237), (396, 234), (398, 345), (24, 345)]
    s += fill(d(q), c['panel']) + tooth(hatch(q, c['panelsh'], 88, 3.2, 1.5, .5, (10, 50), .7))
    s += strokes([f'M{x} 238L{f(x+R.uniform(-1,1))} 345' for x in range(38, 396, 17)], c['panelsh'], 1.3, .8)
    s += line([(22, 236), (130, 234), (260, 237), (400, 234)], c['rail'], 5, 1, .8)
    s += line([(24, 239.5), (130, 237.5), (260, 240.5), (398, 237.5)], c['panelsh'], 1.4, .8, .6)
    if night:
        s += lamp(None, [(ring(318, 150, 104, 84), '#8A6048', .35), (ring(318, 146, 72, 58), '#B07A4E', .45),
                         (ring(318, 142, 44, 34), '#DDA25C', .5)], -8, 3, 2, (12, 44), .85)
    return s


def flower(x, y, r, col, eye):
    """a daisy from a few strokes"""
    p = [f'M{f(x)} {f(y)}L{f(x+r*math.cos(a))} {f(y+r*.85*math.sin(a))}' for a in [i * .785 + R.uniform(-.2, .2) for i in range(8)]]
    return strokes(p, col, r * .55, 1) + fill(d(ring(x, y, r * .34, n=8)), eye)


def window(c, night):
    x0, y0, x1, y1 = 52, 100, 176, 226
    s = fill(poly(rect(x0, y0, x1, y1)), c['air'][1])
    s += tooth(hatch(rect(x0, y0, x1, y0 + 62), c['air'][0], -4, 2.6, 2, .8, (14, 50), .9))
    with aside(3):
        if night:
            s += crescent(125, 131, k=.55) + H.stars([(104, 128), (96, 140), (106, 160), (92, 172)])
        else:
            s += tooth(''.join(hatch(p, '#F7F3E8', -3, 2.2, 2, .85, (8, 26), .9) for p in (
                ring(140, 128, 20, 6), ring(84, 142, 16, 5))))
    s += fill(d([(x0, 196), (80, 180), (112, 186), (150, 174), (x1, 180), (x1, y1), (x0, y1)]), c['hill'])
    p = [(x0, 206), (90, 196), (130, 202), (x1, 194), (x1, y1), (x0, y1)]
    s += fill(d(p), c['field']) + tooth(hatch(p, c['hill2'], -8, 3.4, 1.4, .6, (8, 30), .7))
    s += H.ridge(x0 + 4, 104, 190, 8, 17, c['hill2'], c['hill2'], 5)
    s += H.birch(136, 206, 62, 5, dict(bark=c['frame'], barksh=c['framesh'], mark=c['ink'], leaf=(c['hill2'], c['hill'], c['field'])),
                 5, [(140, 152, 17, 16), (130, 164, 12, 10)], 170, (2, 5))
    # frame, mullions, sill
    for a, b, w in (((x0, y0), (x0, y1), 7), ((x1, y0), (x1, y1), 7), ((x0 - 3, y0), (x1 + 3, y0), 7),
                    ((114, y0), (114, y1), 5), ((x0, 146), (x1, 146), 4)):
        s += line([a, b], c['frame'], w * 1.12, 1, .3, taper=False)
        s += line([(a[0] + w * .5, a[1] + w * .5), (b[0] + w * .5, b[1] + w * .5)], c['ink'], .9, .5, .4)
    s += piece([(40, 224), (188, 223), (190, 231), (38, 232)], c['frame'], c['framesh'], None, -2, 1, 3, 1.2, .7, sm=False)
    s += line([(38, 232.5), (190, 231.5)], c['ink'], 1.5, .8)
    # curtains tied back, a small check
    for m in (1, -1):
        def q(u, v, m=m):
            return (114 + m * (u - 114), v)
        p = [q(38, 94), q(112, 95), q(104, 116), q(82, 140), q(62, 160), q(58, 172), q(66, 214), q(36, 216), q(40, 170)]
        s += fill(d(p), c['curtain'])
        s += tooth(hatch(p, c['check'], 84, 7.5, 1.7, .5, (20, 60), .95, 0) + hatch(p, c['check'], -4 * m, 7.5, 1.5, .42, (10, 30), .95, 0))
        s += line([q(112, 95), q(104, 116), q(82, 140), q(62, 160), q(58, 172), q(66, 214)], c['ink'], 1.2, .6)
        s += line([q(40, 168), q(50, 172), q(60, 166)], c['red'], 4, 1, .4)
        s += strokes([f'M{f(q(a,100)[0])} 100Q{f(q(a-6,140)[0])} 140 {f(q(48+(a-60)*.2,168)[0])} 166' for a in (60, 76, 92)], c['ink'], .8, .35)
    s += line([(30, 95), (114, 93), (198, 95)], c['woodsh'], 3.4, 1, .5) + fill(d(ring(30, 95, 3.4)), c['woodsh']) + fill(d(ring(198, 95, 3.4)), c['woodsh'])
    # a shelf with plates, under the lamp's side of the wall
    sx = 0
    for x, col in ((236, 'blue'), (262, 'gold'), (369, 'red')):
        r = 15 if x < 300 else 14
        s += piece(ring(x + sx, 205 - r + 6, r * .94, r), c['plate'], c['creamsh'], None, 40, 1, 5, 1.1, .5, step=4)
        s += line(ring(x + sx, 205 - r + 6, r * .62, r * .66), c[col], 2, .9, .3, True)
        s += line(ring(x + sx, 205 - r + 6, r * .94, r), c['ink'], 1.1, .7, .2, True)
    s += piece([(214, 209), (394, 207), (395, 214), (214, 216)], c['wood'], c['woodsh'], c['ink'], -2, 1, 2.4, 1.2, .7, sm=False, lw=1.2)
    for x in (232, 376):
        s += line([(x, 216), (x + 1, 228)], c['woodsh'], 3, .95, .3)
    # cups on hooks
    for x, col in ((258, 'red'), (288, 'cream')):
        s += line([(x, 215), (x + 2, 219), (x - 1, 221)], c['ink'], 1.1, .8, .2)
        s += piece([(x - 7, 222), (x + 8, 221), (x + 6, 234), (x - 5, 235)], c[col], c['ink'], c['ink'], 70, 1, 3, 1, .3, lw=1, step=4, amp=.2)
        s += line([(x - 6, 224), (x - 11, 226), (x - 10, 231), (x - 5, 232)], c['ink'], 1.5, .85, .2)
    return s


def pendant(c, night):
    x, y = 318, 132
    s = line([(x, -240), (x + 1, -60), (x, y - 34)], c['ink'], 1.8, .85, .5, taper=False)
    s += fill(d(ring(x, y + 1, 11, 7)), c['bulb'])
    p = [(x - 6, y - 36), (x + 6, y - 36), (x + 9, y - 27), (x + 24, y - 19), (x + 37, y - 1), (x + 38, y + 3), (x, y + 6), (x - 38, y + 3),
         (x - 37, y - 1), (x - 24, y - 19), (x - 9, y - 27)]
    s += piece(p, c['shade'], c['shadesh'], c['ink'], 60, 1, 2.4, 1.3, .7, lw=1.4, step=5, amp=.2)
    rimc = c['light'] if night else c['frame']
    s += piece(ring(x, y + 2, 37, 4.6), rimc, c['gold'], None, 2, 1, 2.4, 1, .5, amp=.1)
    s += line(ring(x, y + 2, 37, 4.6), c['ink'], 1.1, .75, .1, True)
    s += line([(x - 25, y - 14), (x - 13, y - 23)], c['frame'], 2.2, .6, .2)
    if night:
        s += fill(d(ring(x, y + 3, 13, 3)), '#FFF3D0')
    return s


def mug(x, y, k, col, sh, c):
    P = lambda *l: [(x + a * k, y + b * k) for a, b in l]
    s = line(P((9, -17), (17, -17), (18, -8), (9, -4)), c[col], 3.4 * k, 1, .2) + line(P((9, -18.6), (18.4, -18.6), (19.6, -7), (9, -2.6)), c['ink'], 1, .7, .2)
    s += piece(P((-11, -22), (11, -22), (10, -1), (0, 1), (-10, -1)), c[col], c[sh], c['ink'], 80, 1, 2.4, 1.1, .6, lw=1.2, step=4, amp=.2)
    s += piece([(x + a * k, y - 22 * k + b * k) for a, b in ring(0, 0, 11, 3)], c['redsh'] if col == 'cream' else c['cream'], c[sh], c['ink'], 0, 1, 3, 1, .3, lw=1, amp=.1)
    return s


def steam(x, y, h, c):
    p = [(x + 4 * math.sin(i / 3.2), y - h * i / 16) for i in range(17)]
    return line(p, c['steam'], 3, .6, .5) + line([(a + 7, b + 5) for a, b in p[2:13]], c['steam'], 2.2, .5, .5)


def mouse(x, y, c):
    """half behind the bread, nose out"""
    def m(p):
        return [(2 * x - a, b) for a, b in p]
    s = piece(m([(x - 8, y), (x - 7, y - 9), (x - 1, y - 14), (x + 8, y - 13), (x + 15, y - 6), (x + 15, y)]), c['mouse'], c['mousesh'], c['ink'], 50, 1, 2, 1, .6, lw=1.1, step=3, amp=.2)
    s += piece(m([(x - 9, y - 9), (x - 15, y - 13), (x - 11, y - 18), (x - 3, y - 19), (x + 2, y - 13), (x - 2, y - 8)]), c['mouse'], c['mousesh'], c['ink'], 40, 1, 2, 1, .4, lw=1.1, step=3, amp=.1)
    for a, b in ((-4, -20), (2, -18)):
        s += piece(ring(x - a, y + b, 3.8, 4.2), c['ear'], c['mouse'], c['ink'], 40, 1, 3, 1, .3, lw=1, step=3, amp=.1)
    return s + fill(d(ring(x + 9, y - 14, 1.2, n=8)), c['ink']) + fill(d(ring(x + 15, y - 13.4, 1.3, n=8)), c['ink'])


def table(c, night):
    top = [(-20, 264), (100, 262), (300, 263), (440, 261), (440, 345), (-20, 345)]
    s = fill(poly(top), c['wood']) + tooth(hatch(top, c['woodlit'], -2, 3.4, 1.7, .55, (20, 80), .75) + hatch(top, c['woodsh'], -1, 7, 1.3, .55, (20, 90), .7))
    s += line([(-20, 283), (200, 282), (440, 280)], c['woodsh'], 1.5, .8, .5) + line([(-20, 308), (200, 307), (440, 304)], c['woodsh'], 1.6, .8, .5)
    s += line([(-20, 264), (100, 262), (300, 263), (440, 261)], c['ink'], 1.3, .6, .5)
    if night:
        with aside(9):
            s += lamp(None, [(ring(300, 298, 150, 34), '#C98C4E', .6), (ring(308, 294, 106, 24), '#E8B064', .75), (ring(312, 291, 68, 15), '#FFD896', .85)], -3, 2.8, 1.9, (12, 40), .85)
    else:
        s += lamp(None, [([(120, 276), (232, 272), (290, 306), (150, 314)], '#F6DDAE', .7)], -3, 3, 2, (12, 40), .85)
    edge = [(-20, 322), (120, 321), (300, 322), (440, 320), (440, 345), (-20, 345)]
    s += fill(poly(edge), c['edge']) + tooth(hatch(edge, c['woodsh'], -1, 3, 1.5, .7, (20, 80), .8))
    s += line([(-20, 322), (120, 321), (300, 322), (440, 320)], c['woodlit'], 2.6, .95, .4)
    # cast shadows first, away from the light
    dk = c['woodsh']
    for q in ([(162, 300), (244, 298), (262, 304), (180, 308)], [(322, 295), (384, 292), (402, 298), (336, 302)], [(268, 317), (292, 316), (304, 319), (276, 321)],
              [(50, 319), (96, 311), (116, 315), (80, 321)]):
        s += tooth(hatch(q, dk, -4, 2, 1.5, .8))
    # bread on a board, a knife
    s += piece([(140, 292), (150, 284), (248, 283), (258, 291), (252, 299), (146, 300)], c['woodlit'], c['woodsh'], c['ink'], -3, 1, 3, 1.2, .5, lw=1.3)
    s += mouse(234, 289, c)
    lo = soft([(153, 291), (147, 277), (156, 262), (180, 254), (206, 254), (224, 262), (231, 277), (226, 291), (190, 294)])
    s += piece(lo, c['bread'], c['breadsh'], c['ink'], 30, 1, 2.5, 1.4, .7, lw=1.4)
    for x in (168, 186, 204):
        q = [(x - 7, 274), (x - 2, 262), (x + 4, 258), (x + 5, 262), (x - 1, 275)]
        s += fill(d(q), c['breadlit']) + tooth(hatch(q, c['cream'], 60, 2.2, 1.2, .8, (3, 9)))
    s += strokes([f'M{f(R.uniform(236,266))} {f(R.uniform(294,303))}l1.6 .4' for _ in range(7)], c['breadlit'], 1.6, 1)
    # the red enamel kettle
    k = lambda *l: [(352 + a, 293 + b) for a, b in l]
    s += line(soft(k((-24, -38), (-26, -56), (-10, -69), (10, -69), (25, -55), (22, -38)), False), c['ink'], 3, .9, .3)
    s += piece(soft(k((-30, -20), (-43, -32), (-51, -46), (-44, -48), (-34, -38), (-22, -33))), c['red'], c['redsh'], c['ink'], 40, 1, 2.2, 1.2, .7, lw=1.3, step=5, amp=.2)
    s += piece(soft(k((-25, -1), (-34, -15), (-31, -32), (-18, -43), (17, -43), (30, -31), (33, -15), (25, -1), (0, 2))), c['red'], c['redsh'], c['ink'], 70, 1, 2.3, 1.4, .8, -20, lw=1.5, amp=.3,
               light=lambda x, y: max(0, min(1, (x - 330) / 36)) if not night else max(0, min(1, (y - 262) / 30)))
    s += piece(k((-17, -43), (-12, -49), (11, -49), (16, -43), (0, -41)), c['red'], c['redsh'], c['ink'], 5, 1, 2, 1.2, .6, lw=1.2, step=4, amp=.2)
    s += fill(d(ring(352, 241, 4, 3.6)), c['ink']) + line(k((-24, -28), (-26, -16), (-22, -8)), c['redlit'], 4, .85, .4)
    s += steam(300, 236, 44, c)
    return s + mug(276, 318, 1.05, 'blue', 'bluesh', c) + steam(273, 290, 40, c)


def near(c, night):
    """the jug of wild flowers, cut by the page edge, at the front of the table"""
    s = ''
    stems, heads = [], []
    for i in range(15):
        a = -1.05 + i * .15 + R.uniform(-.05, .05)
        l = R.uniform(78, 132) * (1 - .22 * abs(a + .1))
        x, y = 44 + l * math.sin(a) * .9, 236 - l * math.cos(a)
        stems.append(f'M{f(44+a*9)} 246Q{f(44+l*.35*math.sin(a))} {f(236-l*.6)} {f(x)} {f(y)}')
        heads.append((x, y, i))
    s += strokes(stems, c['stem'], 2, 1)
    for _ in range(46):
        a, l = R.uniform(-1.1, 1.1), R.uniform(18, 84)
        x, y = 44 + l * math.sin(a) * .8, 240 - l * math.cos(a)
        t = a + R.uniform(-.7, .7)
        s += line([(x, y), (x + 8 * math.sin(t), y - 8 * math.cos(t)), (x + 17 * math.sin(t), y - 13 * math.cos(t))], R.choice((c['stem'], c['leaf'], c['leaf'])), 4.2, .95, .3)
    for x, y, i in heads:
        if i % 3 == 0:                       # cow parsley
            for _ in range(20):
                a, r = R.uniform(0, 6.283), R.uniform(0, 1)
                s += fill(d(ring(x + 13 * r * math.cos(a), y + 6 * r * math.sin(a), 1.7, n=7)), c['bloom'])
        elif i % 3 == 1:
            s += flower(x, y, 8, c['bloom'], c['gold'])
        else:                                # bluebells
            for j in range(5):
                s += piece([(x - 2 + j * 1.5 * (-1) ** j, y + j * 6), (x - 5 + j * 1.5 * (-1) ** j, y + 6 + j * 6), (x + 3 + j * 1.5 * (-1) ** j, y + 6 + j * 6)],
                           c['bell'], c['bluesh'], None, 80, 1, 2.2, 1, .6, step=3, amp=.2)
    j = [(23, 245), (66, 245), *soft([(64, 254), (77, 272), (81, 296), (67, 318)], False), *soft([(67, 318), (44, 321), (20, 318)], False),
         *soft([(20, 318), (7, 296), (11, 272), (25, 254)], False)]
    s += line(soft([(66, 255), (84, 253), (94, 268), (90, 287), (77, 297)], False), c['ink'], 9, .85, .2, taper=False) + line(soft([(64, 255), (84, 253), (94, 268), (90, 287), (75, 298)], False), c['cream'], 6.4, 1, .2, taper=False)
    s += piece(j, c['cream'], c['creamsh'], c['ink'], 78, 1, 2.8, 1.4, .7, -24, lw=1.6, light=lambda x, y: max(.05, min(1, (x - 34) / 34)))
    s += piece([(18, 246), (24, 241), (64, 241), (70, 246), (62, 250), (26, 250)], c['cream'], c['creamsh'], c['ink'], 0, 1, 3, 1.1, .6, lw=1.2, step=5, amp=.2)
    s += tooth(line([(11, 282), (30, 286), (60, 286), (79, 281)], c['blue'], 3.6, .9, .4) + line([(11, 290), (30, 294), (60, 294), (79, 289)], c['blue'], 1.7, .9, .4))
    return s


def front(c):
    """a rag rug at the foot of the page"""
    s = ''
    y = 313
    for h, k in ((5, 0), (3, 1), (6, 2), (2, 1), (5, 0), (4, 1), (4, 2)):
        q = [(-10, y), (140, y + 1), (280, y - .5), (421, y), (421, y + h + 1), (-10, y + h + 1)]
        s += fill(poly(q), c['rug'][k]) + tooth(hatch(q, mix(c['rug'][k], c['ink'], .4), -78, 3.4, 1.1, .5, (3, 6), .8))
        y += h
    return s


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), window=lambda: window(c, night), lamp=lambda: pendant(c, night),
                                          table=lambda: table(c, night), near=lambda: near(c, night), front=lambda: front(c)).items()):
        H.seed(21 + i)
        out[name] = make()
    return out
