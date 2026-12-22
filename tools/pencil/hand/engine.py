"""One hand: a small coloured pencil engine that writes SVG. Pure Python, no dependencies.

    line()     a graphite line with pressure (a filled ribbon, thin at the ends)
    hatch()    coloured pencil strokes clipped to a shape, broken, a little curved
    strokes()  a bundle of loose strokes
    piece()    a coloured thing: wash, hatch, shade hatch, contour on the shadow side
    sweep()    a sky or a wall: long strokes that end where the hand lifts, no box
    lamp()     lamplight: warm strokes in flat steps over what is already drawn
    spruce(), birch(), ridge(), ground(), water(), grass(), house()  things built only from strokes

Everything is deterministic: call seed(n) at the start of each layer. Wrap strokes that only one mode has (stars,
lamplight) in `with aside(n):` so the day and the evening drawing keep the same shapes. The pencil tooth is an SVG noise
filter (DEFS), baked when build.py renders the page.
"""
import contextlib
import math
import random

R = random.Random(7)


def seed(n):
    R.seed(n)


@contextlib.contextmanager
def aside(n):
    """draw with a seed of its own, then go on as if nothing was drawn"""
    state = R.getstate()
    R.seed(n)
    yield
    R.setstate(state)


def tooth(s):
    """the pencil tooth over some strokes"""
    return f'<g filter="url(#tooth)">{s}</g>'


def ring(x, y, rx, ry=None, n=24):
    """an ellipse as points"""
    ry = rx if ry is None else ry
    return [(x + rx * math.cos(i * 2 * math.pi / n), y + ry * math.sin(i * 2 * math.pi / n)) for i in range(n)]


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def f(v):
    return f'{v:.1f}'.rstrip('0').rstrip('.')


def resample(p, step, closed=False):
    p = list(p) + ([p[0]] if closed else [])
    out = [p[0]]
    for a, b in zip(p, p[1:]):
        n = max(1, int(math.dist(a, b) / step))
        out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(1, n + 1)]
    return out[:-1] if closed else out


def soft(p, closed=True, n=6):
    """a rounded shape through the points (Catmull-Rom), for pottery, bread and boats"""
    m = len(p)
    out = []
    for i in range(m if closed else m - 1):
        a, b, c, e = (p[(i + j) % m] if closed else p[max(0, min(m - 1, i + j))] for j in (-1, 0, 1, 2))
        for k in range(n):
            t = k / n
            out.append(tuple(.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - e[j]) * t * t
                                   + (3 * b[j] - a[j] - 3 * c[j] + e[j]) * t ** 3) for j in (0, 1)))
    return out if closed else [*out, p[-1]]


def wob(p, amp=.8, closed=True, step=7):
    q = resample(p, step, closed)
    a, b, c = R.uniform(0, 6), R.uniform(0, 6), R.uniform(0, 6)
    n = len(q)
    out = []
    for i, (x, y) in enumerate(q):
        t = i * step
        out.append((x + amp * (.6 * math.sin(t / 13 + a) + .4 * math.sin(t / 5.1 + b)),
                    y + amp * (.6 * math.sin(t / 11 + c) + .4 * math.sin(t / 4.3 + a))))
    return out


def d(p, closed=True):
    """smooth path through midpoints"""
    if len(p) < 3:
        return 'M' + 'L'.join(f'{f(x)} {f(y)}' for x, y in p)
    if closed:
        m = [((p[i][0] + p[(i + 1) % len(p)][0]) / 2, (p[i][1] + p[(i + 1) % len(p)][1]) / 2) for i in range(len(p))]
        s = f'M{f(m[-1][0])} {f(m[-1][1])}'
        for q, e in zip(p, m):
            s += f'Q{f(q[0])} {f(q[1])} {f(e[0])} {f(e[1])}'
        return s + 'Z'
    s = f'M{f(p[0][0])} {f(p[0][1])}'
    for i in range(1, len(p) - 1):
        e = ((p[i][0] + p[i + 1][0]) / 2, (p[i][1] + p[i + 1][1]) / 2)
        s += f'Q{f(p[i][0])} {f(p[i][1])} {f(e[0])} {f(e[1])}'
    return s + f'L{f(p[-1][0])} {f(p[-1][1])}'


def poly(p):
    return 'M' + 'L'.join(f'{f(x)} {f(y)}' for x, y in p) + 'Z'


def fill(path, col, op=1):
    return f'<path d="{path}" fill="{col}"' + (f' opacity="{op}"' if op != 1 else '') + '/>'


def line(p, col, w=1.5, op=.9, amp=.5, closed=False, taper=True, step=4):
    """graphite ribbon with pressure"""
    q = wob(p, amp, closed, step)
    if closed:
        q += q[:3]
    n = len(q)
    if n < 2:
        return ''
    ph = R.uniform(0, 6)
    L, Rr = [], []
    for i, (x, y) in enumerate(q):
        a, b = q[max(0, i - 1)], q[min(n - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        l = math.hypot(dx, dy) or 1
        t = i / (n - 1)
        k = .78 + .28 * math.sin(i / 3.7 + ph)
        if taper:
            k *= min(1, .25 + 5 * t, .25 + 4 * (1 - t))
        h = w * k / 2
        L.append((x - dy / l * h, y + dx / l * h))
        Rr.append((x + dy / l * h, y - dx / l * h))
    return fill(d(L + Rr[::-1]), col, op)


def spans(polys, ang, gap, jit=.3):
    ca, sa = math.cos(ang), math.sin(ang)
    rot = [[(x * ca + y * sa, -x * sa + y * ca) for x, y in p] for p in polys]
    ys = [y for p in rot for _, y in p]
    y = min(ys) + R.uniform(0, gap)
    while y < max(ys):
        xs = []
        for p in rot:
            for (x0, y0), (x1, y1) in zip(p, p[1:] + p[:1]):
                if (y0 <= y < y1) or (y1 <= y < y0):
                    xs.append(x0 + (y - y0) * (x1 - x0) / (y1 - y0))
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]):
            yield a, b, y
        y += gap * R.uniform(1 - jit, 1 + jit)


def hatch(polys, col, ang=-20, gap=2.6, w=1.3, op=.7, seg=(8, 40), cover=.85, over=1.2, bend=.6, keep=None):
    """strokes clipped to the shape; keep(x, y) -> 0..1 chance, for light"""
    if polys and isinstance(polys[0][0], (int, float)):
        polys = [polys]
    r = math.radians(ang)
    ca, sa = math.cos(r), math.sin(r)
    s = ''
    for a, b, y in spans(polys, r, gap):
        a += R.uniform(-over, over)
        b += R.uniform(-over, over)
        x = a - (R.uniform(0, seg[0]) if R.random() > .6 else 0)
        x = max(a, x)
        while x < b - 1:
            e = min(b, x + R.uniform(*seg))
            mx, my = (x + e) / 2, y + R.uniform(-bend, bend)
            wx, wy = mx * ca - my * sa, mx * sa + my * ca
            if R.random() < cover * (keep(wx, wy) if keep else 1):
                y2 = y + R.uniform(-.5, .5)
                s += (f'M{f(x * ca - y * sa)} {f(x * sa + y * ca)}'
                      f'Q{f(wx)} {f(wy)} {f(e * ca - y2 * sa)} {f(e * sa + y2 * ca)}')
            x = e + R.uniform(.5, 4)
    return f'<path d="{s}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" opacity="{op}"/>' if s else ''


def strokes(paths, col, w, op=.85):
    return (f'<path d="{"".join(paths)}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" '
            f'stroke-linejoin="round" opacity="{op}"/>')


def mix(a, b, t):
    p = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    q = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return '#' + ''.join(f'{round(x + (y - x) * t):02x}' for x, y in zip(p, q))


def piece(p, col, shade, ink=None, ang=-20, wash=.55, gap=2.4, w=1.4, op=.75, cross=None, lw=1.5, lop=.85, amp=.6,
          light=None, step=7, sm=True):
    """a coloured thing: thin wash, colour hatch, cross hatch in the shade, contour"""
    q = wob(p, amp, True, step)
    path = d(q) if sm else poly(q)
    s = (fill(path, col, wash) if wash > .85 else '') + '<g filter="url(#tooth)">' + (fill(path, col, wash) if wash <= .85 else '')
    s += hatch(q, col, ang, gap, w, op)
    s += hatch(q, shade, ang + R.uniform(-5, 5), gap * 1.5, w * .85, op * .75, keep=light)
    if cross:
        s += hatch(q, shade, cross, gap * 1.4, w * .8, op * .55, keep=light)
    s += '</g>'
    if ink:
        s += line(q, ink, lw, lop, .15, True)
    return s


def spruce(x, base, h, w, c, lit=None, side=1, snow=True, dens=1.0):
    """built from drooping branch strokes, no outline. side: where light comes from"""
    s = ''
    # quiet body so the paper does not shine through
    body = []
    n = max(5, int(h / 13))
    for sd in (-1, 1):
        pts = []
        for i in range(n):
            t = (i + 1) / n
            y = base - h * .05 - h * .93 * (1 - t)
            r = w / 2 * t ** .9
            pts += [(x + sd * r * .55, y - h * .03), (x + sd * r * R.uniform(.82, .98), y + h * .02)]
        body.append(pts)
    # the skirt: the lowest branches hang unevenly, never on a ruler line
    skirt, u = [], .97
    while u > -.97:
        y = base - h * .035 + h * .03 * (1 - u * u)
        skirt += [(x + u * w * .47, y + h * R.uniform(-.002, .022)), (x + (u - R.uniform(.03, .1)) * w * .47, y - h * R.uniform(0, .02))]
        u -= R.uniform(.12, .3)
    q = [(x, base - h)] + body[1] + skirt + body[0][::-1]
    s += fill(poly(q), c['deep'], .95) + '<g filter="url(#tooth)">'
    s += strokes([f'M{f(x-1)} {f(base-h*.06)}L{f(x-1)} {f(base)}', f'M{f(x+1.2)} {f(base-h*.06)}L{f(x+1)} {f(base)}'],
                 c['bark'], max(1.6, h / 50), .9)
    A, B, C, S = [], [], [], []
    m = int(h * 2.1 * dens)
    for i in range(m):
        t = R.random() ** .8
        y = base - h * .06 - h * .92 * (1 - t)
        r = w / 2 * t ** .88
        sd = R.choice((-1, 1))
        u = R.uniform(.1, .8)
        l = r * R.uniform(.22, .5) + 2
        x0 = x + sd * r * u
        dr = l * R.uniform(.35, .6)
        x1, y1 = x0 + sd * l, y + dr
        path = f'M{f(x0)} {f(y)}Q{f(x0+sd*l*.55)} {f(y+dr*.25)} {f(x1)} {f(y1)}'
        z = R.random()
        if sd == side and z < .5:
            B.append(path)
        elif z < .75:
            A.append(path)
        else:
            C.append(path)
        if snow and R.random() < .2 and u > .2:
            S.append(f'M{f(x0+sd*l*.1)} {f(y-1)}Q{f(x0+sd*l*.6)} {f(y+dr*.2-1)} {f(x1)} {f(y1-1.2)}')
    lw = max(.9, min(1.7, h / 85))
    s += strokes(A, c['mid'], lw, .9) + strokes(C, c['ink'], lw * .8, .75) + strokes(B, lit or c['light'], lw, .9)
    if S:
        s += strokes(S, c['snow'], lw * 1.7, .95)
    return s + '</g>'


def ridge(x0, x1, base, hmin, hmax, col, dark, step=5, op=.9):
    """a far forest: one quiet tone, upright strokes"""
    A, B = [], []
    x = x0
    p = [(x0, base)]
    while x < x1:
        h = R.uniform(hmin, hmax) * (.8 + .25 * math.sin(x / 37))
        p += [(x - step * .45, base - h * .45), (x, base - h), (x + step * .45, base - h * .45)]
        for _ in range(4):
            xx = x + R.uniform(-step * .6, step * .6)
            (A if R.random() < .7 else B).append(f'M{f(xx)} {f(base-h*R.uniform(.3,.85))}L{f(xx+R.uniform(-1,1))} {f(base-R.uniform(0,3))}')
        x += step * R.uniform(.7, 1.3)
    p += [(x1, base)]
    return (fill(poly(p), col, op) + '<g filter="url(#tooth)">' + strokes(A, col, 1.4, .8) + strokes(B, dark, 1.1, .55) + '</g>')


def birch(x, base, h, w, c, lean=0, crown=(), n=900, drop=(4, 9)):
    """a white trunk with dark marks, and leaves as short hanging strokes. crown: (x, y, rx, ry) clouds of leaves.
    c: bark, barksh, mark, leaf (three tones, dark first)"""
    m = 16
    mid = [(x + lean * (i / m) ** 1.4 + 2.2 * math.sin(i / 2.7), base - h * i / m) for i in range(m + 1)]
    wid = [w * (1.25 - .75 * i / m + (.35 if i == 0 else 0)) / 2 for i in range(m + 1)]
    p = [(a - r, b) for (a, b), r in zip(mid, wid)] + [(a + r, b) for (a, b), r in zip(mid, wid)][::-1]
    s = fill(d(wob(p, .7)), c['bark'])
    shade = [(a + r * .15, b) for (a, b), r in zip(mid, wid)] + [(a + r, b) for (a, b), r in zip(mid, wid)][::-1]
    marks = []
    for _ in range(int(h / 8)):
        i = R.randrange(m)
        a, b, r = mid[i][0], mid[i][1] - R.uniform(0, h / m), wid[i]
        u = R.choice((-1, 1)) * R.uniform(.3, 1)
        marks.append(f'M{f(a+u*r)} {f(b)}L{f(a+u*r-math.copysign(r*R.uniform(.3,1),u))} {f(b+R.uniform(-1,1))}')
    s += tooth(hatch(shade, c['barksh'], 82, 2.1, 1.2, .7) + strokes(marks, c['mark'], max(1, w / 9), .85))
    A = [[], [], []]
    tot = sum(rx * ry for _, _, rx, ry in crown) or 1
    twigs = []
    for cx, cy, rx, ry in crown:
        s += tooth(fill(d(wob(ring(cx, cy, rx * .86, ry * .82), 4)), c['leaf'][0], .5))
        i = min(m, max(0, int((base - cy - ry * .3) / h * m)))
        twigs.append(f'M{f(mid[i][0])} {f(mid[i][1])}Q{f((mid[i][0]+cx)/2)} {f(cy)} {f(cx+rx*.5*(1 if cx>mid[i][0] else -1))} {f(cy+ry*.3)}')
        for _ in range(int(n * rx * ry / tot)):
            a, r = R.uniform(0, 6.283), math.sqrt(R.random()) * R.uniform(.8, 1.12)
            u, v = cx + rx * r * math.cos(a), cy + ry * r * math.sin(a)
            l = R.uniform(*drop)
            z = R.random() + (.28 if v < cy else -.2)
            A[0 if z < .3 else 1 if z < .75 else 2].append(
                f'M{f(u)} {f(v)}Q{f(u+R.uniform(-2,2))} {f(v+l*.6)} {f(u+R.uniform(-1.5,1.5))} {f(v+l)}')
    s += tooth(strokes(twigs, c['mark'], max(1, w / 8), .7) if twigs else '')
    return s + tooth(''.join(strokes(a, q, 1.9, .9) for a, q in zip(A, c['leaf']) if a))


def grass(x0, x1, y, h, cols, n, lean=3):
    """tufts of upright strokes along y(x)"""
    y = y if callable(y) else (lambda x, v=y: v)
    out = [[] for _ in cols]
    for _ in range(n):
        x = R.uniform(x0, x1)
        b, l = y(x) + R.uniform(-1, 4), h * R.uniform(.45, 1.1)
        out[R.randrange(len(cols))].append(
            f'M{f(x)} {f(b)}Q{f(x+R.uniform(-1,1))} {f(b-l*.6)} {f(x+R.uniform(-lean,lean))} {f(b-l)}')
    return tooth(''.join(strokes(o, q, 1.3, .9) for o, q in zip(out, cols) if o))


def water(y0, y1, cols, n=260, x0=-6, x1=417, near=26):
    """still water: a flat colour and level dashes that grow toward the viewer. cols: base, then the dash colours"""
    out = [[] for _ in cols[1:]]
    for _ in range(n):
        t = R.random() ** 1.3
        y = y0 + 3 + (y1 - y0 - 3) * t
        l = 5 + near * t * R.uniform(.4, 1.3)
        x = R.uniform(x0, x1)
        out[R.randrange(len(out))].append(f'M{f(x)} {f(y)}Q{f(x+l/2)} {f(y+R.uniform(-1.2,1.2))} {f(x+l)} {f(y+R.uniform(-.5,.5))}')
    return (fill(poly(rect(x0, y0, x1, y1)), cols[0])
            + tooth(''.join(strokes(o, q, 1.5, .6) for o, q in zip(out, cols[1:]) if o)))


def glints(x, y0, y1, w0, w1, cols, n=60):
    """a light on water: level dashes in a path that widens toward the viewer"""
    out = [[] for _ in cols]
    for _ in range(n):
        t = R.random()
        y, w = y0 + (y1 - y0) * t, w0 + (w1 - w0) * t
        u = R.gauss(0, .32) * w
        l = R.uniform(.12, .42) * w + 3
        k = min(len(cols) - 1, int(abs(u) / w * 4))
        out[k].append(f'M{f(x+u-l/2)} {f(y)}Q{f(x+u)} {f(y+R.uniform(-1,1))} {f(x+u+l/2)} {f(y)}')
    return tooth(''.join(strokes(o, q, 1.8, .85) for o, q in zip(out, cols) if o))


def pane(p, c, bars=1):
    """a small window in a wall that leans away: p is top left, top right, bottom right, bottom left"""
    def at(u, v):
        a = [p[0][i] + (p[1][i] - p[0][i]) * u for i in (0, 1)]
        b = [p[3][i] + (p[2][i] - p[3][i]) * u for i in (0, 1)]
        return tuple(a[i] + (b[i] - a[i]) * v for i in (0, 1))
    s = fill(poly(p), c['win']) + hatch(p, c['winsh'], -30, 4, 1.1, .45, (3, 9), .5, 0)
    s += line([*p, p[0]], c['trim'], 2.4, 1, .2, False, False)
    s += line([at(.5, 0), at(.5, 1)], c['trim'], 1.3, 1, .1, False, False)
    for i in range(bars):
        v = (i + 1) / (bars + 1)
        s += line([at(0, v), at(1, v)], c['trim'], 1.2, 1, .1, False, False)
    return s


def house(x, y, k, c, wall, long=1.0, flip=False, extra=None):
    """A wooden house seen from its corner, which stands at (x, y). wall: colour, shade, side colour. long: how far the
    side goes back. extra(at) draws doors and windows: at(side, u, v) is a point on the 'gable' or the 'side',
    u from the left end and v from the foot, both 0..1."""
    m = -1 if flip else 1
    e = 82 * long

    def P(*pts):
        return [(x + m * a * k, y + b * k) for a, b in pts]

    def side_y(a):
        return -.134 * a, -45 - .085 * a
    gable = P((0, 0), (0, -45), (-23, -86), (-48, -43), (-48, -8))
    lo, hi = side_y(e)
    side = P((0, 0), (0, -45), (e, hi), (e, lo))
    s = piece(gable, wall[0], wall[1], None, 88, .95, 2.5, 1.5, .8, sm=False, amp=.4)
    s += piece(side, wall[2], wall[1], None, 88, .95, 2.4, 1.5, .8, -16, sm=False, amp=.4)
    b = []
    for a in range(-43, 0, max(5, round(5 / k))):
        top = -86 + (abs(a + 23) / 24) * 41
        (q, r) = P((a, a * .167), (a + R.uniform(-.4, .4), top + 4))
        b.append(f'M{f(q[0])} {f(q[1])}L{f(r[0])} {f(r[1])}')
    a = 6
    while a < e - 2:
        lo2, hi2 = side_y(a)
        (q, r) = P((a, lo2), (a + R.uniform(-.4, .4), hi2))
        b.append(f'M{f(q[0])} {f(q[1])}L{f(r[0])} {f(r[1])}')
        a += max(6, 6 / k)
    s += strokes(b, c['ink'], .9, .4)
    if extra:
        def at(which, u, v):
            if which == 'gable':
                a = -48 + 48 * u
                return P((a, a * .167 - 40 * v))[0]
            a = e * u
            lo2, hi2 = side_y(a)
            return P((a, lo2 + (hi2 - lo2) * v))[0]
        s += extra(at)
    r0, r1 = (-26, -93), (e - 22, -93 - .1 * e)
    roof = P(r0, r1, (e + 9, hi + 4), (e * .5, -40 - .042 * e), (-4, -37))
    s += piece(roof, c['roof'], c['roofsh'], None, 60, 1, 2.8, 1.3, .7, sm=False, amp=.8)
    s += piece(P(r0, (-21, -88), (-52, -34), (-57, -38)), c['trim'], c['roofsh'], None, -58, 1, 5, 1.1, .6, sm=False, amp=.4)
    s += line(P(r0, r1), c['ink'], 1.1, .55) + line(P(r1, (e + 9, hi + 4)), c['ink'], 1.5, .85)
    s += line(P((e + 9, hi + 4), (e * .5, -40 - .042 * e), (-4, -37), r0, (-57, -38), (-52, -34), (-23, -84)), c['ink'], 1.3, .8)
    s += line(P((e, hi), (e, lo)), c['ink'], 1.4, .8) + line(P((0, 0), (0, -38)), c['ink'], 1.1, .6)
    return s + line(P((-48, -8), (-48, -40)), c['ink'], 1.1, .7)


def ground(p, col, shade, dens=1.0, ang=-6, op=.55, seg=(14, 60), cover=.62):
    """a quiet field (snow, floor, water): a flat colour with a few long strokes in the shade colour"""
    return fill(d(p), col) + tooth(hatch(p, shade, ang, 5.2 / dens, 1.5, op, seg, cover, 0, 1.6))


def sweep(stops, x0=17, x1=397, jag=8, gap=(1.6, 3.0), pale=.2, wave=5):
    """A sky without a box. stops: (y, colour) from top to bottom. Wide opaque strokes first, so nothing shines
    through, then two finer passes. Each row ends where the hand lifts, about x0 and x1. They stay outside the app's
    wall panel (30 to 384 units), whose frame the sky must cover."""
    def at(y):
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if y <= b:
                return mix(ca, cb, max(0, min(1, (y - a) / (b - a))))
        return stops[-1][1]
    top, low = stops[0][0], stops[-1][0]
    s, y = '', top
    while y < low:
        a, b = x0 + wave * math.sin(y / 9) + R.uniform(-jag, jag), x1 + R.uniform(-jag, jag * .6)
        s += (f'<path d="M{f(a)} {f(y)}Q{f((a+b)/2)} {f(y-3)} {f(b)} {f(y+R.uniform(-1,1))}" fill="none" '
              f'stroke="{at(y)}" stroke-width="5.4" stroke-linecap="round"/>')
        y += 3
    fine = {}
    for k in (0, 1):
        y = top
        while y < low:
            x = x0 + wave * math.sin(y / 9) + R.uniform(-jag * 1.5, jag * .5)
            # a stroke now and then takes the colour of a neighbour: that is how the bands blend
            while x < x1:
                e = min(x + R.uniform(40, 130), x1 + R.uniform(-jag, jag * 1.4))
                if e > x and R.random() < .9:
                    c = at(max(top, min(low, y + R.gauss(0, 17))))
                    c = mix(c, '#FFFFFF' if k else '#3A3F5C', pale if k else pale * .7)
                    q = '#' + ''.join(f'{min(255, round(int(c[i:i+2], 16) / 6) * 6):02x}' for i in (1, 3, 5))
                    yy = y + R.uniform(-1, 1)
                    fine.setdefault((k, q), []).append(
                        f'M{f(x)} {f(yy)}Q{f((x+e)/2)} {f(yy+R.uniform(-2.5,2.5)-2)} {f(e)} {f(yy+R.uniform(-1.5,1.5))}')
                x = e + R.uniform(1, 7)
            y += R.uniform(*gap)
    return s + tooth(''.join(strokes(v, q, 2.2 - .5 * k, .62) for (k, q), v in sorted(fine.items())))


def lamp(q, steps, ang=-7, gap=2.5, w=1.7, seg=(8, 30), cover=.88, over=3):
    """lamplight: steps of (points, colour, opacity), the brightest last. Strokes, no glow and no blur."""
    return tooth(''.join(hatch(p, col, ang, gap, w, op, seg, cover, over) for p, col, op in (steps if q is None else [
        (q, c, o) for c, o in steps])))


def stars(pts, col='#F3E6C8'):
    out = []
    for x, y in pts:
        r = R.uniform(1.2, 2.6)
        out += [f'M{f(x-r)} {f(y)}L{f(x+r)} {f(y)}', f'M{f(x)} {f(y-r)}L{f(x)} {f(y+r)}']
    return tooth(strokes(out, col, 1, .9))


def crescent(x, y, col='#F7E9C4', halo='#8C93B4', k=1.0):
    p = [(x + 13 * k * math.cos(a / 5), y + 13 * k * math.sin(a / 5)) for a in range(5, 24)]
    p += [(x + 6 * k + 11 * k * math.cos(a / 5), y - 3 * k + 11 * k * math.sin(a / 5)) for a in range(23, 5, -1)]
    return tooth(hatch(ring(x, y, 27 * k), halo, -8, 2.6, 1.6, .5)) + tooth(fill(d(p), col))


DEFS = '''<defs>
<filter id="tooth" x="-5%" y="-5%" width="110%" height="110%" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".7" numOctaves="2" seed="3" result="n"/><feColorMatrix in="n" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -3.1 2.35" result="m"/><feComposite in="SourceGraphic" in2="m" operator="in"/></filter>
</defs>'''
