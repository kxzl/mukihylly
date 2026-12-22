"""Northern Lights, sample A, "The bench": a cat and a dog share one blanket and watch the lights over the lake.
The one lamp is the lantern in the snow beside them; the farms over the water have theirs lit too."""
import math

import engine as H
from engine import R, aside, d, f, fill, glints, hatch, house, line, piece, poly, ridge, ring, soft, spruce, strokes, tooth
from night_kit import SNOW_DAY, SNOW_NIGHT, aurora, cat, cup, dog, glass_lantern, glow, lit, plaid, pool, steam

ID = 'pencil-northern-lights-a'
SKY_WIDTH = 540
QUALITY = dict(sky=40, far=58, trees=60, near=66, front=55)
SHADOW = dict(far=.2, trees=.4)
RIM = ('#FDFBF5', None)
TALL = ()
RIMMED = ('near', 'front')


def sky(c, night):
    s = H.sweep(c['sky'])
    if night:
        s += aurora([(24, 40), (60, 84), (112, 120), (176, 128), (232, 108), (290, 100), (336, 126), (396, 134)], lambda u: 78 + 26 * math.sin(u * 5), c['aur'], 2000)
        s += aurora([(110, 168), (180, 160), (262, 146), (330, 156), (392, 166)], 34, c['aur'][:4], 700, .16, .55, 1.6)
        s += H.stars([(40, 22), (330, 34), (346, 150), (52, 142), (96, 30), (300, -20), (200, -60), (90, -70), (330, -110), (150, -140), (250, -160)])
    else:
        s += tooth(fill(d(ring(300, 172, 13)), '#FBEBC4') + hatch(ring(300, 172, 13), '#F0C063', -10, 2.2, 1.4, .7))
        for x, y, l in ((60, 112, 90), (190, 134, 110), (300, 104, 80), (120, -40, 120), (260, -110, 100)):
            s += tooth(hatch(ring(x + l / 2, y, l / 2, 5), '#FBF0E2', -2, 2.4, 2, .8, (16, 50), .85))
    return s


def far(c, night):
    s = fill(d([(-20, 208), (-20, 178), (40, 164), (104, 172), (160, 186), (230, 182), (300, 168), (360, 158), (440, 166), (440, 208)]), c['hill'])
    s += tooth(hatch([(-10, 182), (40, 166), (104, 174), (160, 188), (230, 184), (300, 170), (360, 160), (420, 168), (420, 204), (-10, 204)], c['hill2'], -28, 4, 1.4, .5, (8, 26), .6))
    s += H.water(203, 340, c['water'], 330)
    if night:
        with aside(4):
            for x, w in ((90, 90), (190, 80), (300, 80)):
                s += glints(x, 214, 300, w * .5, w * 1.1, [c['aur'][1], c['aur'][3], c['aur'][2]], 60)
    # the shore over there, and three farms
    s += fill(d([(-20, 210), (-20, 198), (80, 200), (170, 203), (260, 200), (330, 195), (440, 197), (440, 212), (300, 210), (120, 209)]), c['snow'])
    s += ridge(-6, 96, 202, 10, 24, c['hill2'], c['hilld'], 6) + ridge(196, 250, 202, 8, 16, c['hill2'], c['hilld'], 6) + ridge(376, 417, 199, 12, 26, c['hill2'], c['hilld'], 6)
    c2 = dict(c)
    for x, y, k, w, fl in ((292, 206, .36, 'red', False), (346, 203, .3, 'ochre', False), (128, 207, .27, 'red', True)):
        s += house(x, y, k, c2, c[w], .9, fl, lambda at: ''.join(fill(poly([at('side', u, .72), at('side', u + .2, .72), at('side', u + .2, .3), at('side', u, .3)]), c['win']) for u in (.18, .6)))
        if night:
            with aside(8):
                s += glints(x + (14 if not fl else -8), y + 5, y + 40, 12, 20, ['#FFD27A', '#E5A05A'], 26)
    return s


def trees(c, night):
    s = H.ground([(268, 380), (290, 300), (318, 272), (360, 256), (440, 246), (440, 380)], c['snow'], c['snowsh'])
    for x, b, h, w in ((340, 270, 92, 44), (408, 286, 214, 100), (366, 284, 132, 62)):
        s += spruce(x, b, h, w, c['spr'], None, -1)
    return s


def near(c, night):
    top = [(-30, 380), (-30, 280), (30, 276), (110, 285), (210, 291), (300, 296), (380, 302), (440, 300), (440, 380)]
    s = H.ground(top, c['snow'], c['snowsh'], .9)
    s += line(top[1:-1], c['snowdeep'], 1.4, .5, .6)
    if night:
        with aside(5):
            s += pool(214, 310, 96, 20)
    # someone walked here: two rows of paws from the right
    for i in range(13):
        t = i / 12
        x, y = 392 - 178 * t, 330 - 17 * math.sin(t * 2.6)
        s += fill(d(ring(x, y + (2.4 if i % 2 else -2.4), 3.2, 1.7, 8)), c['snowdeep'], .8)
    # the bench: a plank on two stumps
    s += tooth(hatch([(44, 308), (190, 308), (178, 317), (28, 317)], c['snowdeep'], -3, 2.2, 1.5, .8))
    for x in (66, 164):
        s += piece([(x - 11, 278), (x + 11, 278), (x + 12, 309), (x, 312), (x - 12, 309)], c['wood'], c['woodsh'], c['ink'], 86, 1, 2.4, 1.3, .8, amp=.5, lw=1.4, step=5)
    s += piece([(38, 271), (196, 270), (198, 280), (37, 282)], c['wood'], c['woodsh'], c['ink'], -1, 1, 2.4, 1.3, .8, sm=False, amp=.6, lw=1.5)
    s += line([(40, 271), (120, 270), (195, 270)], c['woodlit'], 2.6, .9, .3)
    s += dog(92, 272, c, 1.02) + cat(139, 262, c, 1.12)
    s += plaid(soft([(78, 234), (92, 229), (106, 234), (121, 246), (138, 241), (151, 249), (153, 266), (152, 284), (140, 288), (122, 284), (104, 290), (82, 287), (69, 288), (68, 266), (71, 246)]), c)
    if night:                               # the side that looks at the lamp is warm
        with aside(9):
            s += H.lamp([(134, 252), (148, 250), (153, 266), (151, 284), (139, 287)], [('#F0A85E', .55)], 84, 2.5, 1.5, (6, 18), .85, 0)
            s += H.lamp([(166, 281), (174, 281), (175, 308), (167, 310)], [('#F2B26A', .75)], 86, 2, 1.5, (6, 18), .85, 0)
            s += H.lamp([(156, 274), (196, 273), (197, 279), (156, 280)], [('#F2B26A', .7)], -1, 1.8, 1.5, (6, 18), .85, 0)
            s += H.line([(147.5, 224), (148.5, 232), (150, 245)], '#D9A070', 1.8, .8, .1)
    s += cup(176, 270, 1.05, c) + steam(174, 250, 34, c)
    if night:
        with aside(6):
            s += glow(226, 290, 30)
    s += glass_lantern(226, 306, 1.25, c, night)
    return s


def front(c):
    s = H.ground([(-30, 380), (-30, 320), (80, 324), (190, 328), (300, 324), (440, 319), (440, 380)], c['snow'], c['snowsh'], 1.1)
    s += strokes([f'M{x} {y}Q{f(x+R.uniform(-2,2))} {f(y-h*.6)} {f(x+R.uniform(-6,6))} {f(y-h)}' for x, y, h in ((14, 336, 21), (21, 337, 15), (392, 335, 20), (398, 336, 14), (385, 337, 12))], c['wood'], 1.4, .9)
    return s


def draw(night):
    c = SNOW_NIGHT if night else SNOW_DAY
    out = {}
    for i, (name, make) in enumerate(dict(sky=lambda: sky(c, night), far=lambda: far(c, night), trees=lambda: trees(c, night), near=lambda: near(c, night), front=lambda: front(c)).items()):
        H.seed(61 + i)
        out[name] = make()
    return out
