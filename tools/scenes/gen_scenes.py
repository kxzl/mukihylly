#!/usr/bin/env python3
"""Generator for the scene and doodle prototype page.

Run from the repo root: `python3 tools/scenes/gen_scenes.py`. It writes
docs/design/scene-prototypes/2026-12-09-scenes-and-doodles.html and tools/scenes/contrast.json.

The contrast numbers come from a headless Firefox screenshot of the bare strips (needs `firefox` and Pillow). If either
is missing the run reuses the committed contrast.json. Pass --no-measure to skip the screenshot on purpose.
Output is deterministic: every hand is seeded.
"""
import json
import math
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import doodles  # noqa: E402
import scenes as sc  # noqa: E402
from draw import gi, n  # noqa: E402

ROOT = HERE.parents[1]
OUT = ROOT / 'docs/design/scene-prototypes/2026-12-09-scenes-and-doodles.html'
MEASURE_JSON = HERE / 'contrast.json'

W, H = sc.W, sc.H
CUR_ALPHA = 0x66 / 255          # AppColors.dark.sceneDim today
GRID = [CUR_ALPHA, 0.5, 0.6, 0.7]
DIM_RGB = (0x10, 0x14, 0x20)
STICKER_CX = (269, 327)          # centres of the two stickers (44 dp disc, 3 dp ring, 4 dp padding)
STICKER_CY = 52
TITLE_BOX = (14, 36, 150, 68)

SCENE_CSS = ('.s-g{stroke:#4A433D}.s-sk{stroke:#7C9BB0}.s-sg{stroke:#8FA68A}.s-mu{stroke:#E0A94B}.s-ro{stroke:#D99A8C}'
             '.s-pm{stroke:#7A5A6E}.s-co{stroke:#7A5538}.s-lv{stroke:#8C88B5}.s-sp{stroke:#3E6B4F}.s-ct{stroke:#B8473A}'
             '.s-ik{stroke:#2E2A3A}')


# ------------------------------------------------------------------ contrast measurement
def lum(rgb):
    def f(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = rgb[:3]
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)


def ratio(l1, l2):
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def hexrgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def dim(rgb, a):
    return tuple((1 - a) * c + a * d for c, d in zip(rgb, DIM_RGB))


def pct(vals, p):
    vals = sorted(vals)
    return vals[min(len(vals) - 1, int(p * len(vals)))]


def measure(strips):
    """Screenshot the bare strips and measure the title zone and the sticker rings."""
    from PIL import Image
    tmp = Path(tempfile.mkdtemp(prefix='scene-measure-'))
    try:
        defs = ''.join('<g id="m-%s">%s</g>' % (sid, art.svg()) for sid, art in strips)
        rows = ''.join('<svg width="%d" height="%d" viewBox="0 0 %d %d"><rect width="%d" height="%d" fill="#F6F1E7"/>'
                       '<use href="#m-%s"/></svg>' % (W, H, W, H, W, H, sid) for sid, _ in strips)
        html = ('<!doctype html><meta charset="utf-8"><style>body{margin:0}svg{display:block}path{fill:none;'
                'stroke-linecap:round;stroke-linejoin:round}%s</style><svg width="0" height="0"><defs>%s</defs></svg>%s'
                % (SCENE_CSS, defs, rows))
        page = tmp / 'm.html'
        page.write_text(html, encoding='utf-8')
        shot = tmp / 'm.png'
        prof = tmp / 'prof'
        prof.mkdir()
        subprocess.run(['firefox', '--headless', '--no-remote', '--profile', str(prof), '--screenshot', str(shot),
                        '--window-size=%d,%d' % (W, H * len(strips)), 'file://' + str(page)],
                       check=True, timeout=120, capture_output=True)
        im = Image.open(shot).convert('RGB')
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    res = {}
    for i, (sid, _) in enumerate(strips):
        y0 = i * H
        px = im.load()

        def title_pixels():
            x0, ya, x1, yb = TITLE_BOX
            return [px[x, y0 + y] for x in range(x0, x1) for y in range(ya, yb)]

        def ring_pixels():
            out = []
            for y in range(H):
                for x in range(W):
                    ds = [math.hypot(x - cx, y - STICKER_CY) for cx in STICKER_CX]
                    if min(ds) >= 25 and min(ds) <= 31:
                        out.append(px[x, y0 + y])
            return out
        tp, rp = title_pixels(), ring_pixels()
        r = {'light': {}, 'dark': {}}
        ink_l = lum(hexrgb('#2E2A3A'))
        tl = [lum(p) for p in tp]
        rl = sum(lum(p) for p in rp) / len(rp)
        r['light'] = {'title_worst': ratio(pct(tl, 0.05), ink_l), 'title_mean': ratio(sum(tl) / len(tl), ink_l),
                      'ring': ratio(lum((255, 255, 255)), rl)}
        cream_l = lum(hexrgb('#F1EAD8'))
        for a in GRID:
            dl = [lum(dim(p, a)) for p in tp]
            drl = sum(lum(dim(p, a)) for p in rp) / len(rp)
            r['dark']['%.2f' % a] = {'title_worst': ratio(cream_l, pct(dl, 0.95)), 'title_mean': ratio(cream_l, sum(dl) / len(dl)),
                                     'ring': ratio(cream_l, drl)}
        res[sid] = r
    paper_l = lum(hexrgb('#F6F1E7'))
    res['_plain'] = {'light': {'title_worst': ratio(paper_l, ink_l), 'title_mean': ratio(paper_l, ink_l),
                               'ring': ratio(lum((255, 255, 255)), paper_l)},
                     'dark': {'ring': ratio(cream_l, lum(hexrgb('#232838'))),
                              'title': ratio(cream_l, lum(hexrgb('#232838')))}}
    return res


# ------------------------------------------------------------------ page parts
CSS = """
*{box-sizing:border-box}
body{margin:0;font:15px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:#F6F1E7;color:#2E2A3A}
.lt{--ink:#2E2A3A;--paper:#F6F1E7;--card:#FBF8F1;--cottage:#B8473A;--lavender:#8C88B5;--lamp:#E8B04A;--heart:#D9707A;--cream:#FBF8F1;--ring:#FFFFFF;--ringw:3px;--line:#CFC6B2;--soft:#5E586E;--plank:#A9774E;--plankedge:#7E5535;--tape:#E8DDB9;--pencil:#7A7390}
.dk{--ink:#F1EAD8;--paper:#232838;--card:#2E3448;--cottage:#C95446;--lavender:#9C98C2;--lamp:#ECBB5F;--heart:#E2858D;--cream:#FBF8F1;--ring:#F1EAD8;--ringw:2px;--line:#4A5170;--soft:#BDB7AA;--plank:#B8865C;--plankedge:#8C6341;--tape:#8A86AE;--pencil:#8E96B5}
.k{stroke:var(--ink)}.cot{stroke:var(--cottage)}.lav{stroke:var(--lavender)}.lmp{stroke:var(--lamp)}.hrt{stroke:var(--heart)}.cr{stroke:var(--cream)}
.pk{stroke:var(--plank)}.pe{stroke:var(--plankedge)}.tp{stroke:var(--tape)}.pc{stroke:var(--pencil)}
svg path{fill:none;stroke-linecap:round;stroke-linejoin:round}
%SCENE%
main{max-width:1200px;margin:0 auto;padding:28px 20px 60px}
h1{font-size:26px;margin:0 0 4px;font-weight:800}
h2{font-size:21px;margin:0 0 4px;font-weight:800}
h3{font-size:16px;margin:0 0 2px;font-weight:800}
.sub{color:#5E586E;margin:0 0 18px}
.rec{background:#FBF8F1;border:3px solid #fff;border-radius:20px;padding:14px 20px;margin:0 0 28px}
.rec p{margin:0 0 8px}.rec p:last-child{margin:0}
.rec ul{margin:4px 0 8px;padding-left:20px}
section{margin:0 0 44px}
.note{font-size:13px;color:#5E586E}
.card{background:#FBF8F1;border:1px solid #CFC6B2;border-radius:16px;padding:14px 16px;margin:0 0 18px}
.flut{background:#EFE8D8;border-radius:12px;padding:8px 12px;margin:10px 0 0;font-size:13px;color:#2E2A3A}
.flut b{font-weight:700}
.phones{display:flex;flex-wrap:wrap;gap:14px;margin:8px 0}
.cap{font-size:12px;font-weight:700;color:#5E586E;margin:0 0 4px;text-transform:uppercase;letter-spacing:.05em}
.phone{width:360px;border-radius:18px;overflow:hidden;background:var(--paper);color:var(--ink);border:1px solid var(--line)}
.top{position:relative;width:360px;height:112px}
.top svg.strip{position:absolute;left:0;top:0;display:block}
.sb{position:absolute;left:0;right:0;top:0;height:24px;display:flex;justify-content:space-between;align-items:center;padding:0 16px;font-size:12px;font-weight:700;color:var(--ink)}
.sb i{display:inline-block;width:14px;height:8px;border:1.5px solid var(--ink);border-radius:2px;margin-left:4px;vertical-align:middle}
.ab{position:absolute;left:0;right:0;top:24px;height:56px;display:flex;align-items:center;justify-content:space-between;padding:0 4px 0 16px}
.ab .t{font-weight:700;font-size:22px;letter-spacing:.01em;color:var(--ink)}
.stks{display:flex}
.stkw{padding:4px}
.stk{width:44px;height:44px;border-radius:50%;background:var(--card);border:var(--ringw) solid var(--ring);box-sizing:content-box;display:flex;align-items:center;justify-content:center}
.pbody{padding:10px 12px 12px;height:170px}
.chips{display:flex;gap:6px;margin:0 0 6px}
.chip{font-size:12px;padding:4px 10px;border-radius:99px;background:var(--card);border:1px solid var(--line);color:var(--ink)}
.chip.on{background:var(--cottage);color:#FBF8F1;border-color:var(--cottage)}
.shelf{margin-top:14px;position:relative;height:110px}
.shelf .mugs{display:flex;gap:18px;padding:0 14px;position:absolute;left:0;right:0;bottom:30px}
.shelf .pl{position:absolute;left:0;right:0;bottom:0;height:34px;border-radius:6px;background:var(--plank);border-bottom:3px solid var(--plankedge)}
.num{width:100%;border-collapse:collapse;font-size:13px;margin:6px 0}
.num th,.num td{padding:4px 8px;border-bottom:1px solid #CFC6B2;text-align:right}
.num th:first-child,.num td:first-child{text-align:left}
.num th{font-size:11px;text-transform:uppercase;letter-spacing:.04em;color:#5E586E}
.bad{background:#F5D4D6}.ok{background:#D5E4D6}.mid{background:#F7E3A8}
.panels{display:flex;flex-wrap:wrap;gap:14px}
.panel{border-radius:16px;border:1px solid var(--line);background:var(--paper);color:var(--ink);padding:12px 14px}
.panel .cap{color:var(--soft)}
.dgrid{display:flex;flex-wrap:wrap;gap:18px;align-items:flex-end}
.dcell{text-align:center;font-size:12px;color:var(--soft)}
.nt{position:relative;width:150px;height:84px;border-radius:12px;border:var(--ringw) solid var(--ring);padding:12px 10px;font-size:13px;font-weight:700;color:var(--nink)}
.nt .row{margin-top:8px;height:18px;border-radius:99px;border:1.5px solid var(--nline);opacity:.8}
.nt svg.pin{position:absolute;left:calc(-1 * var(--ringw));top:calc(-12px - var(--ringw));overflow:visible}
.ntl{--nink:#2E2A3A;--nline:#6F6985}
.ntd{--nink:#F1EAD8;--nline:#A9A5C4}
.nrow{display:flex;gap:18px;margin:14px 0 14px;flex-wrap:wrap}
.t1{background:#F7E3A8}.t2{background:#DEDCEE}.t3{background:#D5E4D6}.t4{background:#F5D4D6}
.d1{background:#585029}.d2{background:#46446A}.d3{background:#365541}.d4{background:#62424A}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:18px}
@media (max-width:900px){.grid2{grid-template-columns:1fr}}
code{background:#EFE8D8;padding:0 4px;border-radius:4px;font-size:.92em}
"""


def ic(name, big=False):
    return '<svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><use href="#%s"/></svg>' % name


def icon_defs():
    small = gi.set_b2(False)
    rich = gi.set_b2(True)
    out = []
    for nm in ('overview', 'settings'):
        out.append('<g id="ic-%s" fill="none" stroke-linecap="round" stroke-linejoin="round">%s</g>' % (nm, ''.join(str(s) for s in small[nm])))
    out.append('<g id="ic-mug-l" fill="none" stroke-linecap="round" stroke-linejoin="round">%s</g>' % ''.join(str(s) for s in rich['mug']))
    return ''.join(out)


def phone(sid, theme, alpha=None, label=None):
    """The top of the Shelf in a phone-sized frame. alpha is the flat dark overlay on the scene."""
    dimr = '' if not alpha else '<rect width="%d" height="%d" fill="#101420" opacity="%.2f"/>' % (W, H, alpha)
    bar = ('<div class="phone %s"><div class="top"><svg class="strip" width="%d" height="%d" viewBox="0 0 %d %d">'
           '<use href="#sc-%s"/>%s</svg><div class="sb"><span>9:41</span><span>LTE<i></i></span></div>'
           '<div class="ab"><span class="t">Mukihylly</span><span class="stks">'
           '<span class="stkw"><span class="stk">%s</span></span><span class="stkw"><span class="stk">%s</span></span>'
           '</span></div></div>'
           % (theme, W, H, W, H, sid, dimr, ic('ic-overview'), ic('ic-settings')))
    body = ('<div class="pbody"><div class="chips"><span class="chip on">Owned</span><span class="chip">Wishlist</span>'
            '<span class="chip">All series</span></div><div class="chips"><span class="chip">Name</span>'
            '<span class="chip">Year</span><span class="chip">Series</span></div>'
            '<div class="shelf"><div class="mugs">%s%s%s</div><div class="pl"></div></div></div></div>'
            % tuple('<svg width="56" height="56" viewBox="0 0 24 24"><use href="#ic-mug-l"/></svg>' for _ in range(3)))
    return bar + body


def cls_for(v, good, fair):
    return 'ok' if v >= good else ('mid' if v >= fair else 'bad')


def fmt(v):
    return '%.1f' % v


def contrast_table(m, sid, rec_alpha):
    L = m[sid]['light']
    rows = ['<tr><td>Light, no dim</td><td class="%s">%s</td><td class="%s">%s</td><td class="%s">%s</td></tr>' % (
        cls_for(L['title_worst'], 4.0, 3), fmt(L['title_worst']), cls_for(L['title_mean'], 4.5, 3),
        fmt(L['title_mean']), cls_for(L['ring'], 1.3, 1.15), fmt(L['ring']))]
    for a in GRID:
        d = m[sid]['dark']['%.2f' % a]
        tag = 'today (0x66)' if a == GRID[0] else '%d%%' % round(a * 100)
        if abs(a - rec_alpha) < 1e-6:
            tag += ' recommended'
        rows.append('<tr><td>Dark, dim %s</td><td class="%s">%s</td><td class="%s">%s</td><td class="%s">%s</td></tr>' % (
            tag, cls_for(d['title_worst'], 4.0, 3), fmt(d['title_worst']), cls_for(d['title_mean'], 4.5, 3),
            fmt(d['title_mean']), cls_for(d['ring'], 1.3, 1.15), fmt(d['ring'])))
    return ('<table class="num"><tr><th>Case</th><th>Title, worst 5%% of pixels</th><th>Title, average</th>'
            '<th>Sticker ring vs scene</th></tr>%s</table>' % ''.join(rows))


def flutter_note(stats, extra=''):
    kb = stats['bytes'] / 1024
    return ('<div class="flut"><b>In Flutter:</b> vector. <b>%d paths</b> (%d curve segments, %d separate strokes; '
            '%d back, %d mid, %d front), about %.0f KB as a Dart <code>const</code> number list. Built into '
            '<code>Path</code> objects once, recorded into one cached <code>Picture</code> per layer.%s</div>'
            % (stats['paths'], stats['segments'], stats['subpaths'], stats['layers']['back'], stats['layers']['mid'],
               stats['layers']['front'], kb, extra))


SCENE_BLURB = {
    'pencil-snowy-pond': 'A pale sun over a frozen pond, tiny far spruces, three reeds, and a few lavender flakes. The calmest scene: nearly all paper.',
    'pencil-meadow-day': 'Rolling sage hills with a hay-yellow field, one round tree, a cloud, and flowers in the foreground. The warmest and busiest of the pencil set.',
    'pencil-sea-rocks': 'Peach sky, a low sun, a tiny sailboat, rows of wave dashes and plum-brown rocks in both corners.',
    'ink-spruce-wood': 'Black ink spruces, densest at the right, with red toadstools and one lit lantern as the only colour.',
    'ink-sea-rocks': 'Ink waves in rows, a big dark rock at the right, a yellow sun disc, gulls, and one red buoy as the only red.',
    'ink-starry-verandah': 'A porch rail with turned balusters, a hanging lantern, a mug on the rail, yellow stars on a pale lavender dusk.',
}
SCENE_TAGS = {
    'pencil-snowy-pond': ('Quiet. Best for text, weakest behind the stickers on its own.', 'Needs the lavender sky wash on the right to lift the white sticker ring off the paper.'),
    'pencil-meadow-day': ('Friendliest and most colourful.', 'Most colour: the strip competes a little with the shelf below.'),
    'pencil-sea-rocks': ('A strong horizon line; the rocks frame the bottom corners.', 'The wave dashes need many tiny strokes.'),
    'ink-spruce-wood': ('Highest contrast behind the stickers; the tree cluster gives them a dark backdrop.', 'Dense hatch looks heavy next to the soft pencil icons.'),
    'ink-sea-rocks': ('Reads as the most "printed" of the six.', 'The wave texture is the most expensive drawing here: about twice the strokes of the others.'),
    'ink-starry-verandah': ('Most story: a porch, a lantern, a mug. Fits a mug-collecting app.', 'A night mood on a pale strip: the sky must stay light so the dark title reads (see the dark-mode note).'),
}


def scene_section(sid, title, style, art, m, rec_alpha):
    st = art.stats()
    good, bad = SCENE_TAGS[sid]
    cap = lambda s: '<div><p class="cap">%s</p>%s</div>' % s
    phones = ('<div class="phones">%s%s%s</div>' % (
        cap(('Light', phone(sid, 'lt'))),
        cap(('Dark, dim as in the app today (40%)', phone(sid, 'dk', CUR_ALPHA))),
        cap(('Dark, dim %d%% (recommended)' % round(rec_alpha * 100), phone(sid, 'dk', rec_alpha)))))
    return ('<div class="card"><h3>%s <span class="note">(%s, <code>%s</code>)</span></h3><p>%s</p>'
            '<p class="note"><b>Good:</b> %s <b>Watch:</b> %s</p>%s%s%s</div>'
            % (title, style, sid, SCENE_BLURB[sid], good, bad, phones, contrast_table(m, sid, rec_alpha),
               flutter_note(st)))


def svg_art(art, w, h, vb, extra=''):
    return ('<svg width="%d" height="%d" viewBox="%s" role="img" aria-label="drawing">%s%s</svg>'
            % (w, h, vb, extra, art.svg()))


def themed(cap, inner):
    return ''.join('<div class="panel %s"><p class="cap">%s, %s</p>%s</div>' % (t, cap, lab, inner)
                   for t, lab in (('lt', 'light'), ('dk', 'dark')))


def trophy_current():
    """The painter in lib/ui/screens/missing/all_owned.dart, redrawn as SVG with the same numbers."""
    def heart(cx, cy, size):
        s = size / 15
        f = lambda dx, dy: '%s %s' % (n(cx + dx * s), n(cy + dy * s))
        return 'M%s C%s,%s,%s C%s,%s,%s Z' % (f(0, 14), f(-22, -2), f(-12, -18), f(0, -6), f(12, -18), f(22, -2), f(0, 14))

    def spark(cx, cy, r):
        pts = []
        for i in range(8):
            a = i * math.pi / 4 - math.pi / 2
            rr = r if i % 2 == 0 else r * 0.3
            pts.append('%s %s' % (n(cx + rr * math.cos(a)), n(cy + rr * math.sin(a))))
        return 'M' + 'L'.join(pts) + 'Z'
    body = ('M38 36H104Q110 36 110 42V98Q110 120 88 120H54Q32 120 32 98V42Q32 36 38 36Z')
    return ('<svg width="240" height="210" viewBox="0 0 160 140" role="img" aria-label="current trophy mug">'
            '<path d="M119 48A21 23 0 0 1 119 94" style="stroke:var(--pencil)" stroke-width="7" stroke-linecap="round"/>'
            '<path d="%s" style="fill:var(--cottage);stroke:var(--pencil)" stroke-width="4" stroke-linecap="round"/>'
            '<path d="%s" style="fill:var(--heart);stroke:none"/>%s</svg>'
            % (body, heart(71, 82, 15),
               ''.join('<path d="%s" style="fill:var(--lamp);stroke:none"/>' % spark(*t) for t in
                       [(18, 28, 11), (128, 22, 9), (146, 108, 7), (14, 100, 6)])))


def build(measured):
    strips = [(sid, f()) for sid, t, st, f in sc.SCENES]
    titles = {sid: (t, st) for sid, t, st, f in sc.SCENES}
    m = measured
    # recommended flat dim: the smallest on the grid that gives every title 4.0 in the worst 5% of pixels
    rec = GRID[-1]
    for a in GRID:
        if all(m[sid]['dark']['%.2f' % a]['title_worst'] >= 4.0 for sid, _ in strips):
            rec = a
            break
    defs = ''.join('<g id="sc-%s"><rect width="%d" height="%d" fill="#F6F1E7"/>%s</g>' % (sid, W, H, art.svg())
                   for sid, art in strips)
    defs += icon_defs()
    plain = m['_plain']

    pencil = ''.join(scene_section(sid, titles[sid][0], 'pencil', art, m, rec) for sid, art in strips if titles[sid][1] == 'pencil')
    ink = ''.join(scene_section(sid, titles[sid][0], 'ink', art, m, rec) for sid, art in strips if titles[sid][1] == 'ink')

    # contrast summary
    sumrows = ''
    for sid, art in strips:
        L = m[sid]['light']
        d0 = m[sid]['dark']['%.2f' % GRID[0]]
        dr = m[sid]['dark']['%.2f' % rec]
        sumrows += ('<tr><td>%s (%s)</td><td class="%s">%s</td><td class="%s">%s</td><td class="%s">%s</td>'
                    '<td class="%s">%s</td></tr>' % (
                        titles[sid][0], titles[sid][1], cls_for(L['title_worst'], 4.0, 3), fmt(L['title_worst']),
                        cls_for(L['ring'], 1.3, 1.15), fmt(L['ring']), cls_for(d0['title_worst'], 4.0, 3),
                        fmt(d0['title_worst']), cls_for(dr['title_worst'], 4.0, 3), fmt(dr['title_worst'])))

    # doodles
    sm_a, sm_b = doodles.sleepy_mug_a(), doodles.sleepy_mug_b()
    tr_a, tr_b = doodles.trophy_a(), doodles.trophy_b()
    tp, pn, cn = doodles.note_tape(), doodles.note_pin(), doodles.note_corners()
    vb = '0 0 160 140'

    def doodle_panels(cap, art, w=240, h=210):
        return themed(cap, svg_art(art, w, h, vb))

    def note_variants(label, art):
        out = ''
        for theme, cls_t, cls_n in (('lt', 'ntl', 't'), ('dk', 'ntd', 'd')):
            notes = ''.join('<div class="nt %s %s%d">Language<div class="row"></div>'
                            '<svg class="pin" width="150" height="24" viewBox="0 -12 150 24">%s</svg></div>'
                            % (cls_t, cls_n, i + 1, art.svg()) for i in range(4))
            out += '<div class="panel %s"><p class="cap">%s, %s</p><div class="nrow">%s</div></div>' % (
                theme, label, 'light' if theme == 'lt' else 'dark (dimmed pastel notes, Q20)', notes)
        return out

    def small_flut(art, what, extra=''):
        st = art.stats()
        return ('<div class="flut"><b>In Flutter (%s):</b> vector, <b>%d paths</b> (%d segments, %d strokes, about %.1f KB '
                'as const numbers).%s</div>' % (what, st['paths'], st['segments'], st['subpaths'], st['bytes'] / 1024, extra))

    cur_trophy = trophy_current()

    html = ('<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Mukihylly: scene art and doodles, pick one</title>'
            '<meta name="viewport" content="width=device-width,initial-scale=1"><style>%(css)s</style></head><body><main>'
            '<h1>Scene art and doodles: prototypes to pick from</h1>'
            '<p class="sub">9 December 2026. Covers owner questions Q4 (scenes and stickers), Q6 (sleepy mug), Q18 (pin or tape), '
            'Q25 (dark scenes) and the trophy mug of Q9. Design prototypes only: no app code. All art is original and drawn by the '
            'generator in <code>tools/scenes/</code> with the same seeded-wobble and hatch method as the chosen icon Set B2.</p>'
            '<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>%(defs)s</defs></svg>'
            '%(rec)s'
            '<section><h2>1. App-bar scene art</h2>'
            '<p class="sub">Each strip is 360 by 112 dp: the status bar, the 56 dp app bar and a 32 dp skirt below. Three layers (back, mid, front) '
            'so the pop-up motion of issue 12 can lift them one after another. The mock shows the Shelf top at 360 dp wide: title in the theme ink, '
            'the two stickers as built (44 dp disc, 3 dp white ring in light, 2 dp cream ring in dark). Numbers are WCAG contrast ratios measured on '
            'a screenshot of the strip: green passes, yellow is borderline, red fails.</p>'
            '<div class="card"><h3>Contrast summary</h3>'
            '<table class="num"><tr><th>Scene</th><th>Light: title, worst 5%%</th><th>Light: sticker ring</th><th>Dark today (dim 40%%): title</th>'
            '<th>Dark, dim %(recp)d%%: title</th></tr>%(sum)s'
            '<tr><td><i>Plain app bar, no scene (today)</i></td><td>%(pl_t)s</td><td class="bad">%(pl_r)s</td><td>%(pl_dt)s</td><td>%(pl_dt)s</td></tr></table>'
            '<p class="note">Rules used: the 22 sp bold title is large text, which needs 3:1 (WCAG AA). I ask for 4.0 in the worst 5%% of pixels behind it as margin (green); 3.0 to 4.0 is yellow. '
            'Sticker ring 1.3 or more against what is behind it; a white ring on cream paper is only %(pl_r)s today, so the stickers lean on their '
            'cream disc and icon, and a scene is a chance to fix that, not a risk.</p></div>'
            '<h3>Pencil set</h3>%(pencil)s<h3>Ink set</h3>%(ink)s'
            '<div class="card"><h3>How the strips are rendered in Flutter</h3>'
            '<p>The generator already writes <code>lib/ui/icons/pencil_icon_data.dart</code> for the icons. The same step can write one const list per '
            'scene layer. One <code>SceneArtPainter</code> turns the lists into <code>Path</code> objects once and records each layer into a '
            '<code>ui.Picture</code> kept in a static map by scene id. The widget is three <code>RepaintBoundary</code> layers, so the pop-up motion only '
            'transforms cached layers. The dark dim is a single <code>drawRect</code> with <code>AppColors.sceneDim</code> on top: no <code>saveLayer</code>, no blur. '
            'The Scenery screen thumbnails (Q21) can paint the same Picture scaled down: no extra files.</p>'
            '<p><b>Or pre-rendered WebP</b> as in issue 12: richer, hand-painted art is possible, but the owner has to add the files (AGENTS.md forbids agents '
            'adding binaries), each header is up to 120 KB, and the dark dim and fallback behave the same. A mix is fine: vector for the strip and doodles, WebP only if you later '
            'paint a large splash by hand.</p></div></section>'
            '<section><h2>2. Doodles</h2>'
            '<h3>Sleepy mug (empty Shelf, Q6)</h3><p class="sub">Replaces the flat placeholder mug of <code>shelf_empty.dart</code>, drawn at 160 by 140 with the plank slice under it. '
            'It sits where the 96 dp placeholder sits; it can be painted at 96 dp or at 160 dp.</p>'
            '<div class="grid2"><div><h3>A. Eyes shut, three Z</h3><div class="panels">%(sma)s</div>%(smaf)s</div>'
            '<div><h3>B. Tucked in under a blanket</h3><div class="panels">%(smb)s</div>%(smbf)s</div></div>'
            '<h3 style="margin-top:22px">Pin or tape for Settings notes (Q18)</h3><p class="sub">Drawn at the top edge of each note, over the note tints (light pastels, and the dimmed pastels of Q20 in dark). '
            'Tape uses the existing <code>AppColors.tape</code> token. Notes keep their small fixed tilts.</p>'
            '%(tapes)s%(tapef)s%(pins)s%(pinf)s%(corners)s%(cornerf)s'
            '<h3 style="margin-top:22px">Collection-complete trophy mug (Q9)</h3><p class="sub">Left: the current flat painter of <code>all_owned.dart</code>, redrawn with its own numbers. '
            'Then two pencil versions at the same 160 by 140 box and the same sparkle positions where possible.</p>'
            '<div class="grid2"><div><h3>Current, flat</h3><div class="panels">%(tcur)s</div>'
            '<div class="flut"><b>In Flutter:</b> already a CustomPainter: 1 handle arc, 1 body rounded rect plus its outline, 1 heart, 4 sparkles = <b>8 draw calls</b>, no cache needed.</div></div>'
            '<div><h3>A. Same layout, pencil</h3><div class="panels">%(ta)s</div>%(taf)s</div>'
            '<div><h3>B. Saucer, laurel and rosette</h3><div class="panels">%(tb)s</div>%(tbf)s</div></div></section>'
            '<section><h2>3. Cost summary</h2>%(cost)s'
            '<p class="note">Nothing here adds a binary file or a dependency. To use a design, the implementing PR runs the generator to a Dart data file next to '
            '<code>pencil_icon_data.dart</code> and adds a painter test (the paint count, and that a second paint reuses the cached Picture, as '
            '<code>PencilPaths.buildCount</code> does for icons). Frame cost was not measured on a device: the path counts are the budget to check in the profile build.</p></section>'
            '</main></body></html>\n')
    rec_html = recommendation(m, rec, strips, titles)
    cost = cost_table(strips, titles, [('Sleepy mug A', sm_a), ('Sleepy mug B', sm_b), ('Note tape: strip', tp), ('Note pin: push pin', pn),
                                       ('Note tape: two corners', cn), ('Trophy A, pencil', tr_a), ('Trophy B, pencil', tr_b)])
    out = html % {
        'css': CSS.replace('%SCENE%', SCENE_CSS), 'defs': defs, 'rec': rec_html, 'recp': round(rec * 100),
        'sum': sumrows, 'pl_t': fmt(plain['light']['title_worst']), 'pl_r': fmt(plain['light']['ring']),
        'pl_dt': fmt(plain['dark']['title']), 'pencil': pencil, 'ink': ink,
        'sma': doodle_panels('Sleepy mug A', sm_a), 'smb': doodle_panels('Sleepy mug B', sm_b),
        'smaf': small_flut(sm_a, 'A', ' Draw it once into a Picture: it never animates; the pop-up of <code>PopUp</code> moves it as one piece.'),
        'smbf': small_flut(sm_b, 'B'),
        'tapes': note_variants('Tape strip', tp), 'tapef': small_flut(tp, 'tape', ' One drawing for every note; the tint behind it changes.'),
        'pins': note_variants('Push pin', pn), 'pinf': small_flut(pn, 'pin'),
        'corners': note_variants('Two corner tapes', cn), 'cornerf': small_flut(cn, 'corner tapes'),
        'tcur': themed('Current painter', cur_trophy),
        'ta': doodle_panels('Trophy A', tr_a), 'tb': doodle_panels('Trophy B', tr_b),
        'taf': small_flut(tr_a, 'A'), 'tbf': small_flut(tr_b, 'B', ' The most strokes of the doodles; still one cached Picture.'),
        'cost': cost,
    }
    return out, strips


def cost_table(strips, titles, extra):
    rows = ''
    for sid, art in strips:
        s = art.stats()
        rows += '<tr><td>Strip: %s (%s)</td><td>%d</td><td>%d</td><td>%d</td><td>%.0f KB</td></tr>' % (
            titles[sid][0], titles[sid][1], s['paths'], s['segments'], s['subpaths'], s['bytes'] / 1024)
    for name, art in extra:
        s = art.stats()
        rows += '<tr><td>%s</td><td>%d</td><td>%d</td><td>%d</td><td>%.1f KB</td></tr>' % (
            name, s['paths'], s['segments'], s['subpaths'], s['bytes'] / 1024)
    return ('<table class="num"><tr><th>Drawing</th><th>Paths</th><th>Curve segments</th><th>Separate strokes</th>'
            '<th>Path text</th></tr>%s</table><p class="note">A "path" is one <code>drawPath</code> call with one colour and width. A hatch fill is one path holding '
            'dozens of strokes, so the path count stays small while the stroke count is what the rasteriser works on. Path text is the SVG data length; as '
            'a Dart const double list it is about the same size in source and 8 bytes per number in memory.</p>' % rows)


def recommendation(m, rec, strips, titles):
    plain = m['_plain']
    worst_light = min(m[s]['light']['title_worst'] for s, _ in strips)
    stats = [art.stats() for _, art in strips]
    kb = '%d to %d' % (round(min(s['bytes'] for s in stats) / 1024), round(max(s['bytes'] for s in stats) / 1024))
    pp = '%d to %d' % (min(s['paths'] for s in stats), max(s['paths'] for s in stats))
    text = (
        '<div class="rec"><h2 style="margin-bottom:6px">Conclusion and recommendation</h2>'
        '<p>All six scenes work as a 112 dp vector strip, behind the title and the two stickers, in the same coloured-pencil language as the icons. '
        'Zero binary files, @KB@ KB of path data per scene, @P@ paths each. My picks:</p>'
        '<ul>'
        '<li><b>Scenes: draw all six as vector.</b> Pencil: Snowy Pond, Meadow Day, Sea Rocks. Ink: Spruce Wood, Sea Rocks, Starry Verandah (the ink Meadow Day of <code>scenes.dart</code> is left for later). '
        'If you want fewer, start with <b>Meadow Day</b> (pencil, the default set) and <b>Spruce Wood</b> (ink): the friendliest, and the best contrast behind the stickers.</li>'
        '<li><b>Render as vector</b> (const path lists, one cached Picture per layer). It is free of binaries, themeable, and the Scenery thumbnails come from the same drawing. '
        'WebP stays an option only for a hand-painted splash.</li>'
        '<li><b>Dark dim: 40%% is too weak for the title.</b> With the dim as it is today (<code>sceneDim</code> alpha 0x66) the cream title on a pale scene reaches only 2.4:1 in the worst pixels, below even the 3:1 limit for large text, in all six scenes. '
        'A flat dim of <b>%d%%</b> (alpha about 0x%02X) gives every scene at least %s in the worst pixels (4.3 to 4.6 on average); the scenes then look like a dusky print, which is what you asked for in Q25. '
        'This changes one constant, so it is your call.</li>'
        '<li><b>Stickers:</b> a white ring on the cream app bar has a ratio of only %s today. Every scene here lifts it to 1.3 to 1.5, the pencil scenes least because their sky is pale. '
        'For a safe margin on any scene, add a 1 dp hairline in the pencil grey around the ring (flat, no shadow).</li>'
        '<li><b>Doodles:</b> sleepy mug <b>A</b> (eyes shut, three Z, on its plank): it reads at 96 dp and keeps the same silhouette as the mug icon. '
        'Notes: <b>tape strip</b> (reuses the <code>tape</code> colour and the style of the toast notes, so the app feels consistent); the pin is the runner-up. '
        'Trophy: <b>B</b> (saucer, laurel and rosette) for the easter egg, since it feels like an award; A is the cheaper stand-in.</li></ul>'
        '<p class="note">Night scenes (Starry Verandah) cannot go dark behind the title: the title colour follows the theme, not the scene, so the sky is kept pale. '
        'Worst light-mode title contrast across all scenes: %s. Numbers come from a headless Firefox screenshot of the generated strips.</p></div>'
        % (round(rec * 100), round(rec * 255), fmt(min(m[s]['dark']['%.2f' % rec]['title_worst'] for s, _ in strips)), fmt(plain['light']['ring']), fmt(worst_light)))
    return text.replace('@KB@', kb).replace('@P@', pp)


def check_svgs(html):
    """Every inline SVG fragment and the whole page must be well-formed XML-ish: parse the SVGs with ElementTree."""
    import re
    import xml.etree.ElementTree as ET
    count = 0
    for frag in re.findall(r'<svg\b.*?</svg>', html, flags=re.S):
        ET.fromstring(frag.replace('&nbsp;', ' '))
        count += 1
    return count


def main():
    no_measure = '--no-measure' in sys.argv
    strips_probe = [(sid, f()) for sid, t, st, f in sc.SCENES]
    measured = None
    if not no_measure and shutil.which('firefox'):
        try:
            measured = measure(strips_probe)
            MEASURE_JSON.write_text(json.dumps(measured, indent=1, sort_keys=True) + '\n')
        except Exception as e:  # noqa: BLE001
            print('measure failed, reusing contrast.json:', e)
    if measured is None:
        measured = json.loads(MEASURE_JSON.read_text())
    html, strips = build(measured)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(html, encoding='utf-8')
    print('written', OUT, OUT.stat().st_size, 'bytes,', check_svgs(html), 'svgs well-formed')
    for sid, art in strips:
        print(sid, art.stats())


if __name__ == '__main__':
    main()
