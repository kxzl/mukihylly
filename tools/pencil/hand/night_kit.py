"""Shared things for the warm night samples: two palettes, the aurora, a cat, a dog, a table lantern, bits of crockery."""
import math

import engine as H
from engine import R, d, f, fill, hatch, lamp, line, mix, piece, poly, ring, soft, strokes, tooth

SPR_DAY = dict(deep='#2F4A44', mid='#3F6353', light='#7C9A6E', ink='#1E2F33', bark='#5B4538', snow='#FBF7EE')
SPR_NIGHT = dict(deep='#2B2C42', mid='#3D4456', light='#6C6E7E', ink='#1E1B2E', bark='#3A2C38', snow='#A595B4')

SNOW_NIGHT = dict(
    sky=[(-560, '#2A2342'), (10, '#332850'), (70, '#463459'), (120, '#6A4763'), (160, '#9A6067'), (192, '#CC8968'), (260, '#CC8968')],
    aur=['#F3D79A', '#B9C795', '#8FA690', '#B77D8C', '#7E5C86'], hill='#5B4664', hill2='#48395A', hilld='#3A2E4C',
    snow='#A092B0', snowsh='#74648C', snowdeep='#574A72', ink='#1F1A2B', trim='#C9B9BC', roof='#A697B4', roofsh='#75658E',
    win='#FFD27A', winsh='#F0A04A', red=('#93403B', '#55293A', '#763437'), ochre=('#A97A45', '#5F4040', '#8A623F'),
    white=('#B7A6A6', '#6E5A74', '#988791'), wood='#7A5545', woodsh='#45303B', woodlit='#C08A5A', smoke='#8F7F9C',
    water=['#5B4A70', '#8A6880', '#43375C', '#6F5878'], door='#4B5A58', berry='#A6443F', brass='#C8924A', iron='#2B2433',
    lampg='#FFD98A', spr=SPR_NIGHT, cat='#6E5E66', catsh='#3D3240', catlit='#A98A78', dog='#A8744A', dogsh='#5E3B38', doglit='#D9A265',
    plaid='#A1443E', plaidsh='#5F2B38', plaid2='#E0B468', mug='#D8C09C', mugsh='#8C755E', band='#A1443E', steam='#C9B4B8')
SNOW_DAY = dict(
    sky=[(-560, '#A9B9C6'), (10, '#B3C2CB'), (70, '#CBCFCE'), (120, '#E6D3BE'), (160, '#F1C9A2'), (192, '#F3BE92'), (260, '#F3BE92')],
    aur=None, hill='#B5B2C2', hill2='#93A0AF', hilld='#7E8B9C',
    snow='#FBF7EE', snowsh='#B4BACD', snowdeep='#8E99B4', ink='#2E2A33', trim='#F6F0E2', roof='#FBF7EE', roofsh='#AEB6CA',
    win='#F0C063', winsh='#D08B3A', red=('#A8443A', '#75302F', '#94392F'), ochre=('#D9A650', '#A06F35', '#C08E42'),
    white=('#EFE5D3', '#B9AC9E', '#DDD0BC'), wood='#9A7050', woodsh='#5F4334', woodlit='#CBA37A', smoke='#9C98A4',
    water=['#B4C6CD', '#DCE3DF', '#8EA9B6', '#C6D2D3'], door='#4F6B5A', berry='#B4483C', brass='#C8924A', iron='#3A343C',
    lampg='#F3E7C8', spr=SPR_DAY, cat='#8C7F7C', catsh='#5C5254', catlit='#B5A79E', dog='#C48A50', dogsh='#8A5732', doglit='#E3B478',
    plaid='#B4483C', plaidsh='#7C2F2C', plaid2='#F0D9A6', mug='#F3E8D0', mugsh='#C9B48C', band='#B4483C', steam='#A79F9A')


def along(p, u):
    """a point u (0..1) along a line of points"""
    t = u * (len(p) - 1)
    i = min(len(p) - 2, int(t))
    k = t - i
    return p[i][0] + (p[i + 1][0] - p[i][0]) * k, p[i][1] + (p[i + 1][1] - p[i][1]) * k


def aurora(hem, height, cols, n=900, lean=.1, op=.85, w=1.9):
    """A curtain of light: strokes that rise from a hanging hem. cols run from the hem up. height: units, or a function of u.
    Folds make some places dense and tall and leave others thin, so it is cloth and not a band."""
    hem = soft(hem, False, 10)
    hem = H.resample(hem, 3)
    out = [[] for _ in cols]
    a, b, e = R.uniform(0, 6), R.uniform(0, 6), R.uniform(0, 6)
    m = len(cols)
    for _ in range(n):
        u = R.random()
        # wide and narrow folds of uneven height: even ones look like a crown
        fold = .5 + .3 * math.sin(u * 17 + a + 2.6 * math.sin(u * 6 + b)) + .2 * math.sin(u * 41 + e + 3 * math.sin(u * 9 + a))
        if R.random() > .34 + .66 * fold:
            continue
        x, y = along(hem, u)
        h = (height(u) if callable(height) else height) * (.5 + .42 * fold + .22 * math.sin(u * 8 + e)) * R.uniform(.72, 1.12)
        fade = min(1, u * 9, (1 - u) * 9)
        y += abs(R.gauss(0, 2.2)) - R.uniform(0, 5)
        h *= .3 + .7 * fade
        for k in range(m):
            t0, t1 = (k / m) ** 1.35, ((k + 1) / m) ** 1.35
            if R.random() > (.6 if k == 0 else 1.0 - .13 * k) * (.35 + .65 * fade):
                continue
            j0, j1 = max(0, t0 + R.uniform(-.16, .05)), t1 + R.uniform(-.05, .22)
            q = (x + lean * h * j0, y - h * j0), (x + lean * h * j1 + R.uniform(-1, 1), y - h * j1)
            out[k].append(f'M{f(q[0][0])} {f(q[0][1])}L{f(q[1][0])} {f(q[1][1])}')
    s = ''
    for k in range(m - 1, -1, -1):
        s += strokes(out[k][::2], cols[k], w * 1.6, op * .3) + tooth(strokes(out[k][1::2], cols[k], w * .8, op * (1 - .08 * k)))
    return s


def glass_lantern(x, y, k, c, night):
    """a storm lantern that stands: foot, glass, hat, wire handle"""
    P = lambda *l: [(x + a * k, y + b * k) for a, b in l]
    s = line(soft(P((-7, -19), (-7, -30), (0, -35), (7, -30), (7, -19)), False), c['iron'], 1.4, .9, .1)
    s += piece(P((-6, -19), (6, -19), (7, -11), (6, -4), (-6, -4), (-7, -11)), c['lampg'], c['brass'], c['iron'], 88, 1, 3, .8, .3, amp=.1, lw=1.2, step=4)
    s += piece(P((-8, -4), (8, -4), (9, 0), (-9, 0)), c['iron'], c['ink'], None, 0, 1, 3, 1, .3, sm=False, amp=.1)
    s += piece(P((-8, -18), (-3, -24), (3, -24), (8, -18)), c['iron'], c['ink'], None, 0, 1, 3, 1, .3, sm=False, amp=.1)
    s += line(P((0, -18), (0, -4)), c['iron'], .9, .6, .1)
    return s + (fill(d(P(*ring(0, -10, 2.6, 5))), '#FFF6DC') if night else '')


def cat(x, y, c, k=1.0):
    """sitting, seen from behind, the tail hangs down"""
    P = lambda *l: [(x + a * k, y + b * k) for a, b in l]
    s = line(soft(P((6, -3), (12, 4), (11, 15), (15, 22)), False), c['ink'], 5.6 * k, .8, .2) + line(soft(P((6, -3), (12, 4), (11, 15), (15, 22)), False), c['cat'], 4 * k, 1, .2)
    s += piece(soft(P((-11, 1), (-13, -9), (-8, -22), (0, -27), (8, -22), (13, -9), (11, 1))), c['cat'], c['catsh'], c['ink'], 78, 1, 2, 1.2, .7, lw=1.3, step=4, amp=.2)
    s += piece(P((-9, -27), (-10.5, -34), (-9.5, -43), (-4, -38.5), (4, -38.5), (9.5, -43), (10.5, -34), (9, -27), (0, -23.5)), c['cat'], c['catsh'], c['ink'], 66, 1, 2, 1.2, .6, lw=1.3, step=4, amp=.2)
    s += strokes([f'M{f(x+a*k)} {f(y-37*k)}l{f(a*.1)} {f(5*k)}' for a in (-3, 0, 3)], c['catsh'], 1.5, .8)
    return s


def dog(x, y, c, k=1.0):
    """bigger, sitting, seen from behind, ears that hang"""
    P = lambda *l: [(x + a * k, y + b * k) for a, b in l]
    s = line(soft(P((12, -3), (24, 0), (33, -5), (35, -13)), False), c['ink'], 7 * k, .85, .2) + line(soft(P((12, -3), (24, 0), (33, -5), (35, -13)), False), c['dog'], 5.4 * k, 1, .2)
    s += piece(soft(P((-17, 1), (-19, -12), (-13, -32), (-7, -40), (7, -40), (13, -32), (19, -12), (17, 1))), c['dog'], c['dogsh'], c['ink'], 80, 1, 2.2, 1.3, .7, lw=1.5, step=4, amp=.3)
    s += piece(soft(P((-11, -40), (-13, -51), (-7, -60), (0, -62), (7, -60), (13, -51), (11, -40), (0, -36))), c['dog'], c['dogsh'], c['ink'], 70, 1, 2.2, 1.3, .6, lw=1.4, step=4, amp=.2)
    s += strokes([f'M{f(x+m*13*k)} {f(y-2*k)}q{f(-m*1*k)} {f(-13*k)} {f(-m*8*k)} {f(-15*k)}' for m in (-1, 1)], c['dogsh'], 1.6, .8)
    for m in (-1, 1):
        s += piece(soft(P((m * 9, -58), (m * 16, -54), (m * 18, -43), (m * 14, -36), (m * 10, -42), (m * 9, -51))), c['dogsh'], c['ink'], c['ink'], 80, 1, 2.2, 1.1, .5, lw=1.2, step=4, amp=.2)
    return s


def plaid(q, c, gap=8):
    """a checked blanket over the shape q"""
    s = piece(q, c['plaid'], c['plaidsh'], c['ink'], 70, 1, 2.6, 1.3, .6, lw=1.5, step=5, amp=.4)
    return s + tooth(hatch(q, c['plaid2'], 84, gap, 1.3, .75, (30, 80), 1, -1) + hatch(q, c['plaid2'], 3, gap, 1.2, .65, (30, 90), 1, -1)
                     + hatch(q, c['plaidsh'], 84, gap, 2.6, .5, (30, 80), 1, -1) + hatch(q, c['plaidsh'], 3, gap, 2.6, .4, (30, 80), 1, -1))


def cup(x, y, k, c, col='mug', sh='mugsh', band='band'):
    P = lambda *l: [(x + a * k, y + b * k) for a, b in l]
    h = soft(P((7, -13), (13, -13), (13, -5), (7, -4)), False)
    s = line(h, c['ink'], 4 * k, .85, .1, taper=False) + line(h, c[col], 2.4 * k, 1, .1, taper=False)
    s += piece(P((-8, -16), (8, -16), (7.5, -1), (0, .6), (-7.5, -1)), c[col], c[sh], c['ink'], 80, 1, 2.4, 1.1, .5, lw=1.2, step=3, amp=.1)
    s += line(P((-7.6, -7), (0, -6), (7.6, -7)), c[band], 2.4 * k, .9, .1)
    return s + piece(ring(x, y - 16 * k, 8 * k, 2.1 * k), c[sh], c['ink'], c['ink'], 0, 1, 3, .8, .3, lw=.9, amp=.1)


def steam(x, y, h, c, op=.65):
    p = [(x + 4 * math.sin(i / 3), y - h * i / 18) for i in range(19)]
    return line(p, c['steam'], 2.6, op, .5) + line([(a + 6, b + 4) for a, b in p[2:13]], c['steam'], 1.8, op * .8, .5)


def pool(x, y, rx, ry, k=1.0):
    """lamplight on a flat thing in three steps"""
    return lamp(None, [(ring(x, y, rx, ry), '#C08058', .5 * k), (ring(x, y, rx * .68, ry * .68), '#E5AC66', .68 * k), (ring(x, y, rx * .38, ry * .4), '#FFD896', .8 * k)], -5, 2.6, 1.8, (10, 34), .86)


def glow(x, y, r, k=1.0):
    """warm air round a lamp"""
    return lamp(None, [(ring(x, y, r), '#B4685A', .3 * k), (ring(x, y, r * .62), '#E9A560', .42 * k)], -20, 2.9, 1.5, (6, 20), .8, 1)


def lit(at, c, u0, v0, u1, v1, side='side', bars=1):
    return H.pane([at(side, u0, v1), at(side, u1, v1), at(side, u1, v0), at(side, u0, v0)], c, bars)
