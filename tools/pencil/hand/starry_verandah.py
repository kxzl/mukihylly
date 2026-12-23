"""Starry Verandah: you sit on the verandah in late August. Coffee is ready, the lantern stands
on the cloth, the cat has the good chair."""
import math

import engine as H
from engine import R, aside, d, fill, glints, hatch, lamp, line, mix, piece, poly, ridge, ring, soft, strokes, tooth
from night_kit import cup, glass_lantern, glow, plaid, pool, steam

ID = 'pencil-starry-verandah'
TITLE = 'Starry Verandah'
SKY_WIDTH = 540
QUALITY = dict(sky=40, far=58, deck=64, post=60, table=70, front=55)
SHADOW = dict(far=.2, deck=.4, post=.5)
RIM = ('#FDFBF5', None)
TALL = ('post',)
RIMMED = ('table', 'front')

NIGHT = dict(
    sky=[(-560, '#2A2342'), (10, '#332850'), (80, '#4A365C'), (130, '#7A5068'), (170, '#B8756A'), (190, '#D8966C'), (260, '#D8966C')],
    hill='#5B4562', hill2='#473754', hilld='#382B48', water=['#6B5272', '#A8746F', '#4E3E60', '#8A6276'], win='#FFD27A', winsh='#F0A04A',
    ink='#1F1A2B', trim='#A79AA8', trimsh='#6B5C74', floor='#7D5A50', floorsh='#4C3540', floorlit='#A9785A', wood='#7F5842', woodsh='#4A3238', woodlit='#C08A5A',
    cloth='#C9AE94', clothsh='#806476', clothlit='#F6D9A4', plaid='#A1443E', plaidsh='#5F2B38', plaid2='#E0B468', pot='#5F7484', potsh='#35405A', potlit='#A9A28E',
    mug='#DCC29A', mugsh='#8C6F60', band='#A1443E', blue='#5B7086', bluesh='#364059', bun='#BE8148', bunsh='#744429', bunlit='#EAB970', plate='#CDB79C', platesh='#7F6A70',
    iron='#2B2433', brass='#C8924A', lampg='#FFD98A', steam='#D8C2B4', leaf=['#2E3340', '#4A4D50', '#7A6A50'], rowan='#A8443A', bloom='#D9C4AE', gold='#C8924A',
    cat='#A8683E', catsh='#5F3630', catlit='#D99A5C', pots='#8E4A3C', potssh='#54303A', ground='#3F3A4C')
DAY = dict(
    sky=[(-560, '#A3C0C9'), (10, '#AFC9CD'), (80, '#C9D8D2'), (130, '#E8DFC6'), (170, '#F6DDB0'), (190, '#F6D6A2'), (260, '#F6D6A2')],
    hill='#9DB09A', hill2='#7E9880', hilld='#69846E', water=['#A9C6CC', '#D8E4DE', '#83A6B2', '#BED3D3'], win='#F0E3C4', winsh='#B9B09A',
    ink='#2E2A33', trim='#F6F0E2', trimsh='#C3B9A8', floor='#C09A74', floorsh='#83614A', floorlit='#DDBE96', wood='#A9784E', woodsh='#6A4632', woodlit='#D3A87A',
    cloth='#F8F1E2', clothsh='#CDBFB0', clothlit='#FFF8E6', plaid='#B4483C', plaidsh='#7C2F2C', plaid2='#F0D9A6', pot='#6F96A8', potsh='#3F5F78', potlit='#C9DCDD',
    mug='#F3E8D0', mugsh='#C9B48C', band='#B4483C', blue='#5F83A0', bluesh='#3D5C78', bun='#CE8F4C', bunsh='#8D5527', bunlit='#F0CC8E', plate='#F6F0E2', platesh='#BFB2A2',
    iron='#3A343C', brass='#C8924A', lampg='#F3E7C8', steam='#A79F9A', leaf=['#4F6B45', '#7C9550', '#B5A64E'], rowan='#B4483C', bloom='#FBF6EA', gold='#E2B056',
    cat='#C4783E', catsh='#8A4A2A', catlit='#E8B070', pots='#B4664A', potssh='#7C4030', ground='#8FA35C')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        pts = [(R.uniform(26, 390), -170 + 330 * (i + R.random()) / 62) for i in range(62)]
        s += H.stars(pts[::3]) + tooth(''.join(fill(d(ring(x, y, .9, n=6)), '#F3E6C8', .9) for i, (x, y) in enumerate(pts) if i % 3))
        s += tooth(line([(300, 60), (336, 46), (352, 40)], '#F3E6C8', 1.3, .8, .2))
        with aside(15):
            # thin evening clouds, lit from below, and a few more stars between the sign and the hills
            for x, y, l, k in ((196, 134, 120, '#C98A76'), (262, 141, 110, '#DDA07C'), (60, 118, 74, '#94607A'), (300, 126, 84, '#A76C78')):
                s += tooth(hatch(ring(x + l / 2, y, l / 2, 3.6), k, -2, 2.3, 1.8, .7, (16, 50), .85))
            s += H.stars([(150, 124), (222, 122), (292, 116), (346, 134), (70, 100), (128, 96)])
        s += H.crescent(104, 60, halo='#7A5A72')
    else:
        s += tooth(fill(d(ring(104, 128, 15)), '#FBEBC4') + hatch(ring(104, 128, 15), '#F0C063', -10, 2.2, 1.4, .7))
        for x, y, l in ((160, 112, 110), (290, 134, 90), (60, 60, 60), (240, -50, 120)):
            s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FCF6E8', -2, 2.4, 2, .85, (16, 50), .85))
    return s


def far(c, night):
    s = fill(d([(-20, 200), (-20, 166), (50, 158), (120, 168), (180, 182), (240, 178), (310, 162), (370, 156), (440, 164), (440, 200)]), c['hill'])
    s += ridge(-6, 150, 186, 10, 20, c['hill2'], c['hilld'], 6) + ridge(286, 417, 184, 10, 22, c['hill2'], c['hilld'], 6)
    s += H.water(188, 340, c['water'], 330)
    # an island with one house, its window lit
    s += fill(d([(186, 197), (200, 190), (232, 186), (262, 190), (276, 197), (232, 199)]), c['hill2'])
    for x, b, h, w in ((204, 192, 26, 13), (214, 191, 34, 16), (258, 192, 24, 13)):
        s += H.spruce(x, b, h, w, dict(deep=c['hilld'], mid=c['hill2'], light=c['hill'], ink=c['ink'], bark=c['ink'], snow=c['hill']), None, -1, False)
    s += H.house(234, 193, .24, dict(c, roof=c['hilld'], roofsh=c['ink'], trim=c['trim']), (c['plaid'], c['plaidsh'], mix(c['plaid'], c['plaidsh'], .4)), .8, False,
                 lambda at: fill(poly([at('side', .3, .75), at('side', .66, .75), at('side', .66, .3), at('side', .3, .3)]), c['win']))
    if night:
        with aside(4):
            s += glints(243, 199, 232, 8, 20, ['#FFD27A', '#E5A05A'], 26)
    return s


def baluster(x, y0, y1, c):
    """a flat sawn baluster with a waist"""
    h = y1 - y0
    p = [(x - 3.4, y0), (x + 3.4, y0), (x + 5, y0 + h * .26), (x + 2, y0 + h * .5), (x + 5, y0 + h * .74), (x + 3.4, y1), (x - 3.4, y1), (x - 5, y0 + h * .74), (x - 2, y0 + h * .5), (x - 5, y0 + h * .26)]
    return fill(d(p), c['trim']) + tooth(hatch(p, c['trimsh'], 86, 2.6, 1.1, .7)) + line(p[1:6], c['ink'], .9, .55, .1)


def deck(c, night):
    """the railing and the floor"""
    s = ''
    for i in range(24):
        s += baluster(6 + i * 17.6 + R.uniform(-.6, .6), 226, 278, c)
    s += piece([(-10, 219), (140, 217), (421, 218), (421, 227), (140, 226), (-10, 228)], c['trim'], c['trimsh'], None, -1, 1, 3, 1.2, .7, sm=False, amp=.5)
    s += line([(-10, 228), (140, 226.6), (421, 227.6)], c['ink'], 1.4, .75, .3) + line([(-10, 219), (140, 217), (421, 218)], c['ink'], 1, .4, .3)
    s += piece([(-10, 274), (421, 273), (421, 281), (-10, 282)], c['trim'], c['trimsh'], None, -1, 1, 3, 1.2, .8, sm=False, amp=.4) + line([(-10, 282), (421, 281)], c['ink'], 1.5, .8, .3)
    q = [(-10, 281), (421, 280), (421, 345), (-10, 345)]
    s += fill(poly(q), c['floor']) + tooth(hatch(q, c['floorsh'], -1, 4, 1.4, .5, (20, 80), .7) + hatch(q, c['floorlit'], -1, 6, 1.5, .5, (20, 70), .6))
    for x in range(-60, 480, 30):
        s += line([(205 + (x - 205) * .9, 282), (205 + (x - 205) * 1.35, 345)], c['floorsh'], 1.5, .8, .3)
    if night:
        with aside(5):
            s += pool(262, 316, 150, 26, .9)
    # the shadows of chair and table lie on the floor: on their own layer they would get a paper rim
    s += tooth(hatch([(74, 322), (156, 320), (150, 332), (64, 333)], c['floorsh'], -2, 2.2, 1.5, .8))
    s += tooth(hatch([(204, 326), (366, 324), (384, 334), (190, 336)], c['floorsh'], -1, 2.2, 1.6, .85))
    return s


def post(c):
    """a corner post with rowan leaves and berries in front of it"""
    s = piece([(14, -240), (32, -240), (33, 300), (13, 300)], c['trim'], c['trimsh'], None, 88, 1, 3, 1.3, .8, sm=False, amp=.5)
    s += line([(32, -240), (33, 300)], c['ink'], 1.7, .8, .4) + line([(14, -240), (13, 300)], c['ink'], 1, .5, .4)
    for y in (206, 292):
        s += piece([(8, y), (38, y - .6), (38, y + 8), (8, y + 8)], c['trim'], c['trimsh'], c['ink'], 0, 1, 3, 1.1, .7, sm=False, amp=.3, lw=1.1)
    # hops climb the post
    vine = [(24 + 13 * math.sin(i / 2.6), 300 - i * 10) for i in range(54)]
    s += line(vine, c['leaf'][0], 2.4, .9, .6)
    for i in range(270):
        x, y = vine[R.randrange(len(vine))]
        x, y, a, r = x + R.gauss(0, 8), y + R.uniform(-8, 8), R.uniform(0, 6.28), R.uniform(4, 7)
        q = [(x + r * math.cos(a) * u - r * .5 * math.sin(a) * v, y + r * math.sin(a) * u + r * .5 * math.cos(a) * v) for u, v in ((-1, 0), (-.2, 1), (1, 0), (-.2, -1))]
        s += fill(d(q), c['leaf'][min(2, int(R.random() ** 1.3 * 3))], .95)
        if i % 4 == 0:
            s += line([q[0], q[2]], c['ink'], .7, .5, .1)
    return s


def table(c, night):
    s = ''
    # the chair, turned to the table, with a blanket and a cat asleep
    for a, b in (((86, 292), (82, 330)), ((146, 292), (150, 328)), ((98, 292), (98, 320)), ((138, 290), (138, 318))):
        s += line([a, b], c['ink'], 5, .85, .3) + line([a, b], c['wood'], 3.4, 1, .3)
    s += line(soft([(86, 294), (80, 256), (78, 232), (88, 222), (104, 220)], False), c['ink'], 6, .85, .3) + line(soft([(86, 294), (80, 256), (78, 232), (88, 222), (104, 220)], False), c['wood'], 4.2, 1, .3)
    s += line(soft([(144, 290), (142, 256), (140, 232), (128, 221), (104, 220)], False), c['ink'], 6, .85, .3) + line(soft([(144, 290), (142, 256), (140, 232), (128, 221), (104, 220)], False), c['wood'], 4.2, 1, .3)
    for x in (94, 107, 120, 131):
        s += line([(x, 222), (x + 1, 286)], c['ink'], 3.6, .8, .3) + line([(x, 222), (x + 1, 286)], c['wood'], 2.3, 1, .3)
    s += piece([(80, 288), (94, 282), (142, 282), (152, 289), (150, 296), (82, 297)], c['wood'], c['woodsh'], c['ink'], -2, 1, 2.4, 1.3, .8, amp=.3, lw=1.4)
    s += plaid(soft([(80, 288), (92, 280), (140, 280), (153, 287), (151, 304), (140, 312), (124, 308), (104, 313), (88, 308), (80, 302)]), c, 7)
    k = [(88, 285), (87, 273), (98, 264), (116, 262), (134, 266), (145, 276), (144, 286), (118, 290)]
    s += piece(soft(k), c['cat'], c['catsh'], c['ink'], 24, 1, 2.1, 1.3, .7, lw=1.4, step=4, amp=.2)
    s += strokes([f'M{x} {y}q{q} 5 {q-1} 10' for x, y, q in ((108, 264, 4), (117, 263, 4), (126, 265, 4))], c['catsh'], 2, .85)
    s += line(soft([(144, 280), (138, 289), (120, 291), (106, 288)], False), c['ink'], 7, .85, .2) + line(soft([(144, 280), (138, 289), (120, 291), (106, 288)], False), c['cat'], 5.4, 1, .2)
    s += piece([(84, 284), (82, 275), (83, 265), (89, 270), (97, 270), (103, 265), (104, 276), (101, 284), (93, 287)], c['cat'], c['catsh'], c['ink'], 60, 1, 2, 1.2, .5, lw=1.3, step=4, amp=.1)
    s += strokes(['M86.500 278q2.300 2 4.600 0', 'M95.500 278q2.300 2 4.600 0'], c['ink'], 1.2, .95) + fill(d(ring(93.4, 281, 1.3, 1)), c['ink'])
    # the round table under its cloth
    hem = [(178, 264), (182, 292), (190, 309), (204, 303), (220, 312), (240, 305), (260, 314), (282, 306), (302, 314), (324, 305), (342, 311), (358, 302), (370, 308), (377, 290), (381, 264)]
    s += piece(hem, c['cloth'], c['clothsh'], c['ink'], 84, 1, 3, 1.4, .8, amp=.4, lw=1.5, light=lambda x, y: .35 + .65 * min(1, abs(x - 280) / 90) if night else max(.1, (x - 190) / 190))
    s += strokes([f'M{x} 272Q{x+R.uniform(-3,3):.1f} 290 {x+R.uniform(-5,5):.1f} {y}' for x, y in ((204, 301), (240, 303), (282, 304), (324, 303), (358, 300))], c['clothsh'], 2.2, .7)
    s += tooth(line([(p[0], p[1] - 7) for p in hem[2:-2]], c['plaid'], 2, .85, .4))
    top = ring(280, 262, 102, 13.500, 40)
    s += piece(top, c['cloth'], c['clothsh'], c['ink'], -2, 1, 4, 1.3, .35, amp=.3, lw=1.3)
    if night:
        with aside(9):
            s += lamp(None, [(ring(282, 262, 94, 11.5), '#E8B77A', .6), (ring(280, 262, 66, 9), '#F6CF8E', .75), (ring(278, 262, 40, 6), '#FFE4AE', .9)], -3, 2.2, 1.7, (8, 28), .9, 1)
            s += lamp([(228, 275), (330, 275), (318, 300), (246, 300)], [('#EBBE86', .5)], 86, 3, 1.6, (6, 18), .8)
            s += glow(276, 238, 40)
    dk = c['clothsh']
    for q in ([(196, 262), (232, 264), (226, 268), (190, 266)], [(320, 261), (366, 262), (368, 266), (326, 267)]):
        s += tooth(hatch(q, dk, -2, 1.9, 1.4, .75))
    # the coffee pot, blue enamel
    P = lambda *l: [(222 + a, 262 + b) for a, b in l]
    s += line(soft(P((-12, -34), (-26, -34), (-26, -14), (-14, -8)), False), c['ink'], 5, .85, .2, taper=False) + line(soft(P((-12, -34), (-26, -34), (-26, -14), (-14, -8)), False), c['pot'], 3.2, 1, .2, taper=False)
    s += piece(P((10, -14), (22, -26), (25, -38), (30, -38), (27, -22), (13, -4)), c['pot'], c['potsh'], c['ink'], 60, 1, 2.2, 1.2, .7, lw=1.3, step=5, amp=.2)
    s += piece(P((-11, -40), (10, -40), (16, -3), (10, 1), (-12, 1), (-17, -3)), c['pot'], c['potsh'], c['ink'], 80, 1, 2.2, 1.4, .8, lw=1.5, step=6, amp=.2, light=lambda x, y: max(.05, min(1, (238 - x) / 28 if night else (x - 206) / 28)))
    s += piece(P((-12, -40), (-8, -47), (7, -47), (11, -40)), c['pot'], c['potsh'], c['ink'], 0, 1, 2.2, 1.1, .6, lw=1.2, step=4, amp=.2) + fill(d(ring(221.5, 212, 3)), c['ink'])
    s += line(P((9, -34), (13, -8)) if night else P((-9, -34), (-13, -8)), c['potlit'], 3, .8, .2)
    if night:                               # the side that looks at the lamp is warm
        with aside(12):
            s += lamp(P((1, -38), (10, -39), (15, -4), (5, -1)), [('#C98F62', .6)], 82, 2.3, 1.6, (8, 24), .85, 0) + lamp(P((7, -37), (10, -38), (15, -5), (11, -3)), [('#FFD596', .8)], 82, 1.9, 1.5, (8, 24), .85, 0)
            s += lamp([(122, 265), (134, 267), (145, 277), (143, 285), (128, 282)], [('#F0AE66', .6)], 30, 2.3, 1.5, (5, 16), .8, 0)
            s += lamp([(136, 290), (151, 289), (150, 303), (138, 309)], [('#EE9F5C', .5)], 80, 2.6, 1.5, (5, 16), .8, 0)
            s += H.line([(141.6, 236), (143, 258), (145, 284)], '#E9A968', 1.7, .85, .2)
    s += glass_lantern(276, 264, 1.35, c, night)
    # buns on a plate, two cups
    s += piece(ring(340, 262, 27, 5), c['plate'], c['platesh'], c['ink'], 0, 1, 3, 1.1, .5, lw=1.2, amp=.1)
    for x, y in ((326, 257), (344, 256), (357, 258), (336, 248), (351, 247)):
        s += piece(soft([(x - 10, y + 3), (x - 8, y - 5), (x, y - 8), (x + 8, y - 5), (x + 10, y + 3), (x, y + 5)]), c['bun'], c['bunsh'], c['ink'], 24, 1, 2.2, 1.2, .6, lw=1.2, step=4, amp=.2)
        s += line([(x - 5, y - 2), (x, y - 5), (x + 5, y - 3)], c['bunlit'], 2, .9, .2)
    if night:
        with aside(13):
            for x, y in ((326, 257), (336, 248)):
                s += lamp([(x - 9, y + 2), (x - 8, y - 4), (x - 2, y - 7), (x - 3, y + 3)], [('#FFD596', .75)], 60, 1.9, 1.4, (4, 9), .9, 0)
    s += cup(250, 273, 1.05, c) + cup(310, 274, 1.05, dict(c, mug=c['blue'], mugsh=c['bluesh'], band=c['mug']))
    return s + steam(250, 252, 32, c) + steam(311, 252, 28, c) + steam(250, 218, 34, c, .5)


def front(c):
    """a rag rug on the boards"""
    s, y = '', 319
    for h, k in ((4, 'plaidsh'), (4, 'cloth'), (3, 'blue'), (4, 'plaid'), (3, 'cloth'), (6, 'bluesh')):
        q = [(-10, y), (140, y + 1), (280, y - .5), (421, y), (421, y + h + 1), (-10, y + h + 1)]
        col = mix(c[k], c['floorsh'], .25)
        s += fill(poly(q), col) + tooth(hatch(q, mix(col, c['ink'], .4), -78, 3.4, 1.1, .5, (3, 6), .8))
        y += h
    return s


def draw(night):
    c = NIGHT if night else DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c, night), deck=lambda: deck(c, night), post=lambda: post(c), table=lambda: table(c, night), front=lambda: front(c)).items()):
        H.seed(81 + i)
        out[name] = make()
    return out
