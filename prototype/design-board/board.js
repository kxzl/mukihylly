'use strict';
/* Mukihylly design board. Plain JS, no build. Serve the repo root and open /prototype/design-board/. */

const A = '../../assets/';
const ABS = (p) => new URL(A + p, location.href).href;
const INK = '#2E2A3A', CREAM = '#FBF8F1', EDGE = '#E2D8C3';
const COL = { cottage: '#B8473A', spruce: '#3E6B4F', lavender: '#8C88B5', lamp: '#E8B04A', heart: '#D9707A' };

/* kit pieces drawn with border-image: slice in px of the SVG's own size */
/* value = border-image slice in px; 0 = the SVG is used at its own size as a background */
const KIT = {
  card: 28, 'card-small': 24, 'button-primary': 24, 'button-secondary': 24, chip: 14, 'chip-selected': 14,
  'text-field': 18, tab: 14, 'tab-active': 14, tag: 0, 'title-tag': 0, 'icon-button': 0, 'nav-strip': 0, badge: 10,
  'note-lamp': 34, 'note-lavender': 34, 'note-spruce': 34, 'note-heart': 34,
};
/* real night variants written by tools/pencil/kit.py (<name>-dark.svg), used in dark frames with no CSS filter */
const KIT_DARK = ['card', 'card-small', 'button-primary', 'button-secondary', 'chip', 'chip-selected', 'text-field', 'tab', 'tab-active', 'tag', 'title-tag', 'icon-button', 'nav-strip', 'divider'];
const KIT_FILES = [...Object.keys(KIT), ...KIT_DARK.map((n) => n + '-dark'), 'plank', 'divider', 'tape', 'pin', 'mug-placeholder-cottage', 'mug-placeholder-lavender'];
const ICONS = ['shelf', 'overview', 'settings', 'search', 'heart', 'heart-filled', 'back', 'check', 'plus', 'minus', 'chevron'];
const DOODLES = ['mountain', 'box', 'cup', 'globe', 'steam-curl', 'stars-burst', 'sleepy-mug'];

const VARIANTS = [
  { id: 'a', letter: 'A', name: 'Paper cut-outs', color: COL.cottage, scene: 'pencil-meadow-day', night: false,
    blurb: 'Exactly as the style guide: cut-out cards stand on pencil planks, name tags hang below, paper strip nav. Scene: Meadow Day.',
    pc: [
      ['pro', 'Matches the guide to the letter, so it is the safest to build. Every mug gets a clear card and a clear tap area.'],
      ['pro', 'Cards and tags keep text on paper in every scene, so contrast never depends on the art.'],
      ['con', 'Many paper pieces cover the scene; with three planks the page feels full, less like a landscape.'],
    ] },
  { id: 'b', letter: 'B', name: 'Shelf in the landscape', color: COL.spruce, scene: 'pencil-sea-rocks', night: false,
    blurb: 'Planks stand straight in the scene and the mugs stand on them with no card. Only name tags and the title tag are paper. Scene: Sea Rocks.',
    pc: [
      ['pro', 'Most of the art stays visible. The mugs look like real things standing in the scene.'],
      ['con', 'A mug with no card can get lost against busy art (rocks, trees); some mugs need a pale outline.'],
      ['con', 'Search and tabs shrink to small tags: harder to read and to hit than a strip or a tab.'],
    ] },
  { id: 'c', letter: 'C', name: 'Open book', color: COL.lavender, scene: 'pencil-snowy-pond', night: false,
    blurb: 'A cream page with a die-cut window on top where the scene shows. The front strip pokes over the window edge. The list is on paper. Scene: Snowy Pond.',
    pc: [
      ['pro', 'The calmest and most readable: a long list sits on plain paper, with good contrast and room for 500 mugs.'],
      ['pro', 'Cheapest to draw and to run: the scene lives only in the window.'],
      ['con', 'Only the top 35 percent shows the art, so the "scene as stage" idea gets weaker.'],
    ] },
  { id: 'd', letter: 'D', name: 'Night ink', color: '#4B5478', scene: 'ink-starry-verandah', night: true,
    blurb: 'Dark mode: an ink scene in its evening version (no wash over the scene), night cut-outs, cream text. Same layout as A. Scene: Starry Verandah. Always dark.',
    pc: [
      ['pro', 'Easy on the eyes at night, and an evening version of the scene (own art, no wash) feels cosier than a dimmed day.'],
      ['con', 'Soft pencil hatching loses charm on dark paper; the kit pieces here are colour-flipped and need their own night art.'],
      ['con', 'Every scene needs a second, evening version drawn; until it exists the day scene shows as is. Text-carrying fills (buttons) cannot be lifted.'],
    ] },
];

/* ---------- seeded pencil drawing helpers (inline SVG, the guide's recipe) ---------- */
let UID = 0;
const uid = (p = 'u') => `${p}${++UID}`;
const f1 = (n) => Math.round(n * 10) / 10;
function rng(s) { return () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
function rrPts(x, y, w, h, r) {
  const p = [];
  const arc = (cx, cy, a0) => { for (let i = 0; i <= 4; i++) { const a = a0 + i * Math.PI / 8; p.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]); } };
  arc(x + r, y + r, Math.PI); arc(x + w - r, y + r, 1.5 * Math.PI); arc(x + w - r, y + h - r, 0); arc(x + r, y + h - r, 0.5 * Math.PI);
  return p;
}
function wob(pts, seed, amp = 1, step = 14, closed = true) {
  const r = rng(seed), out = [], n = pts.length;
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const a = pts[i], b = pts[(i + 1) % n];
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, k = Math.max(1, Math.round(len / step));
    const nx = -(b[1] - a[1]) / len, ny = (b[0] - a[0]) / len;
    for (let j = 0; j < k; j++) { const t = j / k, o = (r() * 2 - 1) * amp; out.push([a[0] + (b[0] - a[0]) * t + nx * o, a[1] + (b[1] - a[1]) * t + ny * o]); }
  }
  if (!closed) out.push(pts[n - 1]);
  return out;
}
function sm(p, closed = true) {
  const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], n = p.length;
  if (closed) {
    let d = 'M' + mid(p[n - 1], p[0]).map(f1).join(' ');
    for (let i = 0; i < n; i++) d += `Q${p[i].map(f1).join(' ')} ${mid(p[i], p[(i + 1) % n]).map(f1).join(' ')}`;
    return d + 'Z';
  }
  let d = 'M' + p[0].map(f1).join(' ');
  for (let i = 1; i < n - 1; i++) d += `Q${p[i].map(f1).join(' ')} ${mid(p[i], p[i + 1]).map(f1).join(' ')}`;
  return d + `L${p[n - 1].map(f1).join(' ')}`;
}
/* two-pass graphite line */
function pen(pts, o = {}) {
  const { seed = 1, w = 1.4, amp = 0.9, closed = true, col = INK, step = 14 } = o;
  const a = sm(wob(pts, seed, amp, step, closed), closed), b = sm(wob(pts, seed + 7, amp, step, closed), closed);
  return `<path d="${a}" fill="none" stroke="${col}" stroke-width="${w}" stroke-opacity=".85" stroke-linecap="round" stroke-linejoin="round"/>` +
    `<path d="${b}" fill="none" stroke="${col}" stroke-width="${f1(w * 0.62)}" stroke-opacity=".5" stroke-linecap="round" transform="translate(.5 .6)"/>`;
}
/* hatching pattern: broken strokes at -20 degrees; cross = lighter second layer at about 60 degrees */
function hatchDef(id, col, o = {}) {
  const { gap = 4, w = 1, op = 0.6, rot = -20 } = o, y1 = gap / 2, y2 = gap * 1.5;
  return `<pattern id="${id}" patternUnits="userSpaceOnUse" width="50" height="${gap * 2}" patternTransform="rotate(${rot})">` +
    `<path d="M0 ${y1}H21M25 ${y1}H43M46 ${y1}H50M7 ${y2}H31M36 ${y2}H50" stroke="${col}" stroke-width="${w}" stroke-opacity="${op}" stroke-linecap="round" fill="none"/></pattern>`;
}
/* flat wash, then hatching, on an outline; the wash is nudged so it may miss the outline in places */
function fillShape(pts, col, o = {}) {
  const { seed = 3, wash = 0.22, gap = 4, w = 1, op = 0.6, cross = false, defsOut } = o;
  const id = uid('h'), id2 = uid('x'), d = sm(wob(pts, seed + 3, 0.8, 16)), d2 = sm(pts);
  defsOut.push(hatchDef(id, col, { gap, w, op }));
  let s = `<path d="${d}" fill="${col}" fill-opacity="${wash}" transform="translate(-.4 .3)"/><path d="${d2}" fill="url(#${id})"/>`;
  if (cross) { defsOut.push(hatchDef(id2, col, { gap: gap * 1.9, w: w * 0.8, op: op * 0.6, rot: 60 })); s += `<path d="${d2}" fill="url(#${id2})" clip-path="${cross}"/>`; }
  return s;
}
const svg = (w, h, defs, inner, extra = '') => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" ${extra}><defs>${defs.join('')}</defs>${inner}</svg>`;
const svgURI = (s) => `url("data:image/svg+xml,${encodeURIComponent(s)}")`;

/* a small pencil mug, used as fallback and in the element samples (cx,cy = centre, s = scale) */
function mugInner(cx, cy, s, col, seed, defs, w = 1.4) {
  const P = (arr) => arr.map(([x, y]) => [cx + x * s, cy + y * s]);
  const body = P([[-20, -22], [0, -23], [20, -22], [19, 6], [14, 22], [0, 25], [-14, 22], [-19, 6]]);
  const handle = P([[19, -14], [31, -14], [36, -2], [31, 10], [18, 11]]);
  const cid = uid('c');
  defs.push(`<clipPath id="${cid}"><rect x="${f1(cx + 2 * s)}" y="${f1(cy - 30 * s)}" width="${f1(40 * s)}" height="${f1(60 * s)}"/></clipPath>`);
  return fillShape(body, col, { seed, defsOut: defs, gap: 4, w: w * 0.75, cross: `url(#${cid})` }) +
    pen(body, { seed, w, amp: 0.7, step: 12 }) + pen(handle, { seed: seed + 2, w, amp: 0.6, closed: false, step: 10 }) +
    pen(P([[-14, -14], [14, -14]]), { seed: seed + 4, w: w * 0.7, amp: 0.4, closed: false });
}
window.__mugFB = (c) => { const d = []; const inner = mugInner(48, 46, 1.5, COL[c] || COL.cottage, 5, d); return svg(96, 92, d, inner, 'class="mug"'); };

/* ---------- data ---------- */
const state = { scene: null, dark: false, full: false, real: false };
const data = { scenes: [], mugs: [], kit: {}, real: [], realUrl: {}, ready: false };
const realOn = () => state.real && data.real.length > 0;
const SERIES_COL = { 'Harbour Lights': 'lavender', 'Orchard Hours': 'cottage', 'Pine Trail': 'lavender', 'Pantry Parade': 'cottage', 'Blue Hour': 'lavender' };
const FALLBACK_NAMES = [['Crab Pot Morning', 'Harbour Lights', 1994], ['Buoy Bell', 'Harbour Lights', 1996], ['Apple Ladder', 'Orchard Hours', 1991], ['Bramble Basket', 'Orchard Hours', 2000], ['Moss Boots', 'Pine Trail', 1997], ['Fox Tracks', 'Pine Trail', 2003], ['Tea Cosy', 'Pantry Parade', 1995], ['Window Snow', 'Blue Hour', 2020], ['Lamp Post Walk', 'Blue Hour', 2022]];

const probe = (url) => new Promise((res) => { const i = new Image(); i.onload = () => res(true); i.onerror = () => res(false); i.src = url; });

/* ---------- small html helpers ---------- */
/* pencil icons are masks painted in the text colour, so ink on paper and cream on night need no filter; coloured icons stay images */
const IC = (n, c = '') => n === 'heart-filled'
  ? `<img class="ic col ${c}" src="${A}ui/icons/${n}.svg" alt="" draggable="false" onerror="this.style.visibility='hidden'">`
  : `<i class="ic mono ${c}" style="--m:url('${A}ui/icons/${n}.svg')"></i>`;
const DOODLE = (n, c = '') => `<img class="${c}" src="${A}ui/doodles/${n}.svg" alt="" draggable="false" onerror="this.style.visibility='hidden'">`;
/* the drawn placeholder, or (toggle on) a local product photo on a paper sheet; the file name only comes from the local manifest */
const MUG = (m, c = '') => realOn() && m.photo
  ? `<span class="mug pp ${c}"><img src="${data.realUrl[m.photo] || ''}" alt="" draggable="false"></span>`
  : `<img class="mug ${c}" src="${A}ui/kit/mug-placeholder-${m.col}.svg" alt="" draggable="false" onerror="this.outerHTML=window.__mugFB('${m.col}')">`;
const K = (kit, cls, inner, style = '') => `<div class="cut ${cls}" data-kit="${kit}" style="${style}">${inner}</div>`;
const chip = (t, sel) => sel ? K('chip-selected', 'chip sel', `${IC('check')}${t}`) : K('chip', 'chip', t);
const btnP = (t, ic = '') => K('button-primary', 'btn primary', `${ic}${t}`);
const btnS = (t, ic = '') => K('button-secondary', 'btn', `${ic}${t}`);
const ib = (n, style = '') => K('icon-button', 'ib', IC(n), style);
const tagEl = (t) => K('tag', 'nametag', `<span>${t}</span>`);
const markURI = (() => { const d = []; return svgURI(svg(36, 8, d, fillShape(rrPts(2, 1.5, 32, 5, 2.4), COL.lavender, { seed: 4, wash: 0.35, gap: 2.4, w: 1, op: 0.8, defsOut: d }))); })();
const T = { shelf: 'Shelf', missing: 'Not yet owned', search: 'Search by name', overview: 'Overview', settings: 'Settings', owned: 'On the shelf!' };

function navHTML() {
  const it = (n, l, on) => `<div class="it">${IC(n)}<span>${l}</span>${on ? `<i class="mark" style='background-image:${markURI}'></i>` : ''}</div>`;
  return K('nav-strip', 'nav', it('shelf', 'Shelf', true) + it('overview', 'Overview') + it('settings', 'Settings'));
}
function titleTag(text, left = 24) {
  return K('title-tag', 'tt', text, `left:${left}px;top:0px`);
}
function searchField(left, top, w = 342) {
  return K('text-field', 'sf', `${IC('search')}<span>${T.search}</span>`, `position:absolute;left:${left}px;top:${top}px;width:${w}px;`);
}
function owned() {
  const m = data.mugs, n = data.real.length;
  return m.map((x, i) => ({ ...x, col: SERIES_COL[x.series] || 'cottage', photo: n ? data.real[i % n].file : null }));
}

/* ---------- scene layers ---------- */
function sceneParts(id, night) {
  const sc = data.scenes.find((s) => s.id === id);
  const res = (file) => ABS('scenes/' + (file.includes('/') ? file : id + '/' + file));
  const out = { skyCss: '', mid: '', front: '', frontMask: 'none', fr: null };
  if (!sc) return out;
  const dd = night && sc.diorama_dark ? sc.diorama_dark : null;
  const d = dd || sc.diorama;
  out.dark = !!dd;
  const skies = [d && d.sky ? res(d.sky) : res('sky-tall.webp'), res(sc.splash || 'splash.webp')];
  out.skyCss = skies.map((u) => `url("${u}")`).join(',');
  if (d && d.strips) {
    d.strips.forEach((s, i) => {
      const style = `left:${s.x * 100}%;width:${s.w * 100}%;bottom:${s.y * 100}%;`;
      const u = res(s.file);
      if (i === d.front) { out.fr = { style, u, y: s.y }; }
      else out.mid += `<img class="strip" src="${u}" alt="" style="${style}" onerror="this.style.display='none'">`;
    });
  }
  return out;
}

/* ---------- frame ---------- */
function frame(v, screen) {
  const night = v.night || state.dark;
  const sceneId = state.scene || v.scene;
  const sp = sceneParts(sceneId, night);
  const isC = v.id === 'c';
  const fy = sp.fr ? sp.fr.y : 0;
  const shift = isC ? Math.round(317 - 844 * (1 - fy)) : 0;
  let washc = 'transparent', washc2 = 'transparent';
  if (screen === 'settings' && !isC) { washc = washc2 = night ? 'rgba(35,40,56,.7)' : 'rgba(246,241,231,.7)'; }
  const frontHTML = sp.fr
    ? `<div class="fstrip" style="${sp.fr.style}"><img src="${sp.fr.u}" alt="" onerror="this.style.display='none'"><div class="fw" style="--fmask:url('${sp.fr.u}')"></div></div>` : '';
  const ui = UI[v.id][screen](night);
  return `<div class="f v-${v.id}${night ? ' night' : ''}" style="--shift:${shift}px;--washc:${washc};--washc2:${washc2}">` +
    `<div class="scenebox"><div class="sky" style='background-image:${sp.skyCss}'></div>${sp.mid}<div class="wash"></div></div>` +
    (isC ? pageC(night) : '') +
    `<div class="ui">${ui.ui}</div><div class="frontbox">${frontHTML}</div><div class="topl">${ui.top || ''}</div></div>`;
}

/* C: cream page with a die-cut window */
function pageC(night) {
  const d = [], x = 16, y = 16, w = 358, h = 279, r = 24;
  const hole = `M${x + r} ${y}H${x + w - r}A${r} ${r} 0 0 1 ${x + w} ${y + r}V${y + h - r}A${r} ${r} 0 0 1 ${x + w - r} ${y + h}H${x + r}A${r} ${r} 0 0 1 ${x} ${y + h - r}V${y + r}A${r} ${r} 0 0 1 ${x + r} ${y}Z`;
  const line = pen(rrPts(x, y, w, h, r), { seed: 11, w: 1.5, amp: 1, col: night ? '#D9D2C0' : INK, step: 16 });
  const edge = `<path d="M${x + 2} ${y + h + 3}H${x + w - 6}" stroke="${night ? '#1B1F2B' : EDGE}" stroke-width="3" stroke-linecap="round"/>`;
  let stitches = '';
  for (let i = 0; i < 20; i++) stitches += `M7 ${330 + i * 25}v10`;
  return `<div class="page">` + svg(390, 844, d, `<path d="M0 0H390V844H0Z${hole}" fill="${night ? '#232838' : '#F6F1E7'}" fill-rule="evenodd"/>${edge}${line}` +
    `<path d="${stitches}" stroke="${night ? '#D9D2C0' : INK}" stroke-opacity=".35" stroke-width="1.2" stroke-linecap="round" fill="none"/>`) + `</div><div class="pagegrain"></div>`;
}

/* ---------- screens ---------- */
const UI = { a: {}, b: {}, c: {}, d: {} };

function shelfRows(o) { // o: {top, pitch, hop}
  const mugs = owned();
  return [0, 1, 2].map((r) => {
    const cards = [0, 1, 2].map((c) => {
      const m = mugs[r * 3 + c], first = r === 0 && c === 0;
      const hop = o.hop && first ? ' hop' : '';
      const steam = o.hop && first ? `<img class="steam" src="${A}ui/doodles/steam-curl.svg" alt="" style="${o.cards ? 'left:34px;top:-4px;width:36px;height:36px;z-index:2' : 'left:30px;top:-34px'}" onerror="this.remove()">` : '';
      if (o.cards) return `<div style="position:relative">${steam}${K('card-small', 'mcard' + hop, MUG(m)) + (c === 1 && r === 0 ? K('badge', 'badge', 'x2', 'right:-6px;top:-1px;position:absolute') : '')}</div>`;
      return `<div class="mc" style="position:relative">${steam}<div class="${hop}">${MUG(m)}</div>${c === 1 && r === 0 ? K('badge', 'badge', 'x2', 'right:2px;top:-4px;position:absolute') : ''}</div>`;
    }).join('');
    const tags = [0, 1, 2].map((c) => `<div>${tagEl(mugs[r * 3 + c].name)}</div>`).join('');
    return `<div class="srow" style="top:${o.top + r * o.pitch}px"><div class="cards">${cards}</div><div class="plank" data-kit="plank"></div><div class="tags">${tags}</div></div>`;
  }).join('');
}
const tabsA = (top) => `<div class="tabs" style="left:24px;top:${top}px">${K('tab-active', 'tab on', T.shelf, 'width:96px')}${K('tab', 'tab', T.missing, 'width:134px')}</div>`;
const toastEl = (style) => K('note-spruce', 'toast note', `${IC('check', 'col')}<span>${T.owned}</span>`, style);

UI.a.shelf = () => ({ ui: titleTag(T.shelf) + searchField(24, 112) + tabsA(172) + shelfRows({ top: 218, pitch: 182, cards: true }), top: navHTML() });
UI.a.toast = () => ({ ui: titleTag(T.shelf) + searchField(24, 112) + tabsA(172) + shelfRows({ top: 218, pitch: 182, cards: true, hop: true }), top: navHTML() + toastEl('left:65px;top:632px;') });
UI.a.detail = () => {
  const m = detailMug();
  return {
    ui: ib('back', 'position:absolute;left:20px;top:20px') + ib('heart', 'position:absolute;right:20px;top:20px') +
      K('card-small', 'mcard big', MUG(m), 'position:absolute;left:95px;top:78px;width:200px;height:216px;padding-bottom:10px') +
      detailInfo(300),
    top: '',
  };
};
const detailMug = () => ({ col: 'cottage', photo: data.real.length ? data.real[0].file : null });
function detailInfo(top) {
  return K('card', 'dcard', `<div class="nm">Crab Pot Morning</div><div class="sub">Harbour Lights, 1994</div>` +
    `<div class="chiprow">${chip('Regular', false)}${chip('Retired 2000', true)}</div>` +
    `<div class="kv"><span class="k">Rough value</span><span>35 to 60</span></div><div class="note12">A rough guide, not a valuation.</div>` +
    `<div class="kv"><span class="k">Extra copies</span><span class="stepper">${ib('minus')}<span class="n">0</span>${ib('plus')}</span></div>` +
    `<div class="acts">${btnP('Mark as owned')}${ib('heart')}</div>`, `top:${top}px;`);
}
function settingsNotes() {
  const lab = (l) => `<div class="rl">${l}</div>`;
  const chips = (arr, on) => `<div class="chips">${arr.map((t, i) => chip(t, i === on)).join('')}</div>`;
  const note = (kit, tint, doodle, title, body, ml, rot) => K(kit, 'note', `<div class="nh">${DOODLE(doodle)}${title}</div>${body}`, `--tint:${tint};margin-left:${ml}px;transform:rotate(${rot}deg)`);
  return `<div class="notes">` +
    note('note-lamp', '#F7E3A8', 'mountain', 'Look', `<div class="rw">${lab('Theme')}${chips(['Light', 'Dark', 'System'], 0)}</div><div class="rw"><div class="rl"><span>Scenery</span><span class="sm12" style="font-weight:600">Changes each time</span></div></div>`, 18, -1.2) +
    note('note-lavender', '#DEDCEE', 'cup', 'Collection', `<div class="rw">${lab('Opens with')}${chips(['Shelf', 'Not yet owned'], 0)}</div><div class="rw">${lab('Sort mugs by')}${chips(['Name', 'Year', 'Series'], 0)}</div><div class="rw">${lab('Currency')}${chips(['EUR', 'NOK', 'SEK'], 0)}</div>`, 56, 1.3) +
    note('note-spruce', '#D5E4D6', 'box', 'Backup', `<div class="rw" style="display:flex;gap:10px;margin-top:10px">${btnS('Export', IC('export')).replace('btn"', 'btn sm"')}${btnS('Import', IC('import')).replace('btn"', 'btn sm"')}</div>`, 18, -0.8) +
    `</div>`;
}
UI.a.settings = () => ({ ui: titleTag(T.settings) + settingsNotes(), top: navHTML() });

/* D = A, drawn at night (the frame gets the night class) */
['shelf', 'detail', 'settings', 'toast'].forEach((k) => { UI.d[k] = UI.a[k]; });

/* B: planks stand in the landscape, mugs without cards, name tags only */
/* a sign hanging from the top of the page on one string; the string ends on the hole in the kit tag (hole at the tag's centre) */
const hangString = (left, len) => `<svg class="strings" width="4" height="${len}" style="left:${left + 50}px;top:0" viewBox="0 0 4 ${len}"><path d="M2 0Q3 ${len / 2} 2 ${len}" fill="none" stroke-width="1.3" stroke-linecap="round"/></svg>`;
const hangTag = (inner, left, len, one = false) => K('tag', 'nametag' + (one ? ' one' : ''), inner, `position:absolute;left:${left}px;top:${len}px`);
/* strings first, so a long string passes behind the shorter sign */
const bSigns = () => hangString(236, 34) + hangString(274, 100) + hangTag(`${IC('search')}<span>Search</span>`, 236, 34, true) + hangTag(`<span>${T.missing}</span>`, 274, 100);
const bTop = (extra = '') => ({ ui: titleTag(T.shelf, 4) + bSigns() + shelfRows({ top: 232, pitch: 172, cards: realOn(), hop: extra === 'hop' }), top: navHTML() + (extra === 'hop' ? toastEl('left:65px;top:632px;') : '') });
UI.b.shelf = () => bTop();
UI.b.toast = () => bTop('hop');
UI.b.detail = () => {
  const m = detailMug(), photo = realOn();
  return {
    ui: ib('back', 'position:absolute;left:20px;top:20px') + ib('heart', 'position:absolute;right:20px;top:20px') +
      (photo ? K('card-small', 'mcard big', MUG(m), 'position:absolute;left:95px;top:156px;width:200px;height:216px;padding-bottom:10px')
             : `<div class="abs" style="left:95px;top:196px;width:200px">${MUG(m)}</div>`.replace('class="mug "', 'class="mug" style="width:200px"')) +
      `<div class="plank" data-kit="plank" style="left:45px;top:376px;width:300px;height:28px"></div>` +
      detailInfo(422),
    top: '',
  };
};
UI.b.settings = () => ({ ui: titleTag(T.settings, 4) + settingsNotes(), top: navHTML() });

/* C: open book, list on the page */
const wtitle = (t, top) => `<div class="wtitle" style="top:${top}px">${t}</div>`;
function listRows(top, n) {
  const mugs = owned();
  return Array.from({ length: n }, (_, i) => {
    const m = mugs[i];
    return `<div class="lrow" style="top:${top + i * 64}px">${MUG(m)}<div class="t"><b>${m.name}</b><span>${m.series}, ${m.year}</span></div>${IC(i % 2 ? 'heart-filled' : 'heart', i % 2 ? 'col' : '')}</div>` +
      `<div class="rule${KIT_OK('divider') ? ' kit-on' : ''}" data-div style="position:absolute;left:30px;width:330px;top:${top + i * 64 + 60}px"></div>`;
  }).join('');
}
const KIT_OK = (n) => !!data.kit[n];
function cSearchTabs() {
  return searchField(24, 380) + `<div class="tabs" style="left:24px;top:432px">${K('tab-active', 'tab on', T.shelf, 'width:96px')}${K('tab', 'tab', T.missing, 'width:134px')}</div>`;
}
UI.c.shelf = () => ({ ui: wtitle(T.shelf, 326) + cSearchTabs().replace('top:380px', 'top:378px') + listRows(484, 4), top: navHTML() });
UI.c.toast = () => ({ ui: UI.c.shelf().ui, top: navHTML() + toastEl('left:65px;top:632px;') });
UI.c.detail = () => {
  const m = detailMug();
  return {
    ui: ib('back', 'position:absolute;left:28px;top:26px') + ib('heart', 'position:absolute;right:28px;top:26px') +
      K('card-small', 'mcard big', MUG(m), 'position:absolute;left:120px;top:126px;width:150px;height:174px;padding-bottom:8px;z-index:3') +
      `<div class="ps" style="top:322px"><div class="hand" style="font-size:32px;line-height:1.05">Crab Pot Morning</div><div style="font-weight:700;font-size:13.5px;margin:4px 0 10px">Harbour Lights, 1994</div>` +
      `<div class="chiprow">${chip('Regular', false)}${chip('Retired 2000', true)}</div>` +
      `<div class="rule${KIT_OK('divider') ? ' kit-on' : ''}" data-div></div>` +
      `<div class="kv"><span class="k">Rough value</span><span>35 to 60</span></div><div class="note12">A rough guide, not a valuation.</div>` +
      `<div class="kv"><span class="k">Extra copies</span><span class="stepper">${ib('minus')}<span class="n">0</span>${ib('plus')}</span></div>` +
      `<div class="acts" style="margin-top:14px">${btnP('Mark as owned')}${ib('heart')}</div></div>`,
    top: '',
  };
};
UI.c.settings = () => {
  const chips = (arr, on) => `<div class="chips">${arr.map((t, i) => chip(t, i === on)).join('')}</div>`;
  const rule = `<div class="rule${KIT_OK('divider') ? ' kit-on' : ''}" data-div></div>`;
  const grp = (d, t, body) => `<div class="grp"><div class="gh">${DOODLE(d)}${t}</div>${body}</div>${rule}`;
  return {
    ui: wtitle(T.settings, 326) + `<div class="ps" style="top:376px">` +
      grp('mountain', 'Look', `<div class="rl">Theme</div>${chips(['Light', 'Dark', 'System'], 0)}`) +
      grp('cup', 'Collection', `<div class="rl">Opens with</div>${chips(['Shelf', 'Not yet owned'], 0)}<div class="rl">Sort mugs by</div>${chips(['Name', 'Year', 'Series'], 0)}`) +
      `<div class="gh hand" style="display:flex;gap:8px;margin-top:8px">${btnS('Export', IC('export')).replace('btn"', 'btn sm"')}${btnS('Import', IC('import')).replace('btn"', 'btn sm"')}</div></div>`,
    top: navHTML(),
  };
};

/* ---------- element alternatives (inline SVG, pencil recipe) ---------- */
const PAPER = '#F6F1E7';
const FONT_B = "font-family=\"'Nunito', ui-rounded, system-ui, sans-serif\"";
const FONT_H = "font-family=\"'Patrick Hand', 'Kalam', cursive\"";

function btn1() {
  const w = 232, h = 58, d = [], pts = rrPts(4, 4, w - 8, h - 8, (h - 8) / 2), inn = rrPts(13, 13, w - 26, h - 26, (h - 26) / 2), id = uid('h');
  d.push(hatchDef(id, COL.cottage, { gap: 3.4, w: 1.2, op: 0.6 }));
  const s = `<path d="${sm(wob(pts, 2, 0.8, 16))}" fill="${EDGE}" transform="translate(1.5 2.2)"/><path d="${sm(pts)}" fill="${CREAM}"/>` +
    `<path d="${sm(wob(pts, 5, 0.8, 16))}" fill="${COL.cottage}" fill-opacity=".32" transform="translate(-.4 .3)"/>` +
    `<path d="${sm(pts)}${sm(inn)}" fill-rule="evenodd" fill="url(#${id})"/>` + pen(pts, { seed: 2, w: 1.4 }) +
    `<text x="${w / 2}" y="${h / 2 + 5.5}" text-anchor="middle" ${FONT_B} font-weight="800" font-size="15" fill="${INK}">Mark as owned</text>`;
  return svg(w, h, d, s);
}
function btn2() {
  const w = 232, h = 58, d = [], pts = rrPts(4, 4, w - 8, h - 8, (h - 8) / 2);
  const band = rrPts(w / 2 - 74, h / 2 + 10, 148, 7, 3);
  const s = `<path d="${sm(wob(pts, 31, 0.5, 16))}" fill="${EDGE}" transform="translate(1.5 2.2)"/><path d="${sm(pts)}" fill="${CREAM}"/>` + pen(pts, { seed: 8, w: 1.4 }) +
    fillShape(band, COL.cottage, { seed: 9, wash: 0.3, gap: 2.8, w: 1.1, op: 0.8, defsOut: d }) +
    `<text x="${w / 2}" y="${h / 2 + 3}" text-anchor="middle" ${FONT_B} font-weight="800" font-size="15" fill="${INK}">Mark as owned</text>`;
  return svg(w, h, d, s);
}
function btn3() {
  const w = 232, h = 58, d = [], r = rng(44);
  let spk = '';
  for (let i = 0; i < 70; i++) spk += `<circle cx="${f1(r() * w)}" cy="${f1(r() * h)}" r="${f1(0.4 + r() * 1.1)}" fill="${PAPER}"/>`;
  const out = rrPts(5, 5, w - 10, h - 10, 8), inn = rrPts(11, 11, w - 22, h - 22, 5);
  const s = `<g transform="rotate(-2 ${w / 2} ${h / 2})">` +
    `<path d="${sm(wob(out, 3, 0.9, 10))}" fill="none" stroke="${COL.cottage}" stroke-width="2.4" stroke-dasharray="46 2 30 3 52 2 20 2" stroke-linecap="round"/>` +
    `<path d="${sm(wob(inn, 5, 0.7, 10))}" fill="none" stroke="${COL.cottage}" stroke-width="1" stroke-opacity=".85" stroke-dasharray="30 3 44 2 24 3"/>` +
    `<text x="${w / 2}" y="${h / 2 + 6}" text-anchor="middle" ${FONT_B} font-weight="800" font-size="17" letter-spacing="1.6" fill="${COL.cottage}">MARK AS OWNED</text>${spk}</g>`;
  return svg(w, h, d, s);
}

function cardContent(x, w, d) {
  return mugInner(x + w / 2, 64, 1.35, COL.lavender, 12, d) +
    `<text x="${x + w / 2}" y="132" text-anchor="middle" ${FONT_B} font-weight="800" font-size="15" fill="${INK}">Crab Pot Morning</text>` +
    `<text x="${x + w / 2}" y="152" text-anchor="middle" ${FONT_B} font-weight="600" font-size="12.5" fill="${INK}">Harbour Lights, 1994</text>`;
}
function card1() {
  const w = 190, h = 176, d = [], pts = rrPts(7, 6, w - 16, h - 14, 18), pw = wob(pts, 21, 1.1, 18);
  const s = `<path d="${sm(pw)}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(pw)}" fill="${CREAM}"/>` + pen(pts, { seed: 21, w: 1.4, amp: 1.1, step: 18 }) + cardContent(0, w, d);
  return svg(w, h, d, s);
}
function card2() {
  const w = 190, h = 176, d = [], r = rng(61);
  const corners = [[9, 9], [w - 11, 9], [w - 11, h - 12], [9, h - 12]];
  const tear = (a, b) => { const n = Math.round(Math.hypot(b[0] - a[0], b[1] - a[1]) / 6), nx = -(b[1] - a[1]), ny = b[0] - a[0], l = Math.hypot(nx, ny), o = []; for (let i = 0; i < n; i++) { const t = i / n, k = (r() * 2 - 1) * 3.2; o.push([a[0] + (b[0] - a[0]) * t + nx / l * k, a[1] + (b[1] - a[1]) * t + ny / l * k]); } return o; };
  const poly = [...tear(corners[0], corners[1]), ...tear(corners[1], corners[2]), ...tear(corners[2], corners[3]), ...tear(corners[3], corners[0])];
  const dd = 'M' + poly.map((p) => p.map(f1).join(' ')).join('L') + 'Z';
  const s = `<path d="${dd}" fill="${EDGE}" transform="translate(2 3)"/><path d="${dd}" fill="${CREAM}" stroke="#FFFFFF" stroke-width="2.6" stroke-linejoin="round"/><path d="${dd}" fill="none" stroke="${EDGE}" stroke-width=".8"/>` + cardContent(0, w, d);
  return svg(w, h, d, s);
}
function card3() {
  const w = 190, h = 176, d = [], pts = rrPts(10, 9, w - 20, h - 19, 3);
  const tri = (x, y, sx, sy) => [[x, y], [x + 26 * sx, y], [x, y + 26 * sy]];
  const cs = [tri(10, 9, 1, 1), tri(w - 10, 9, -1, 1), tri(10, h - 10, 1, -1), tri(w - 10, h - 10, -1, -1)];
  const corners = cs.map((t, i) => fillShape(t, COL.lavender, { seed: 40 + i, wash: 0.4, gap: 2.8, w: 1, op: 0.75, defsOut: d }) + pen(t, { seed: 50 + i, w: 1.2, amp: 0.3, step: 30 })).join('');
  const s = `<g transform="rotate(-1.5 ${w / 2} ${h / 2})"><path d="${sm(pts)}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(pts)}" fill="${CREAM}"/>` + pen(pts, { seed: 33, w: 1.4, amp: 0.5, step: 30 }) + corners + cardContent(0, w, d) + '</g>';
  return svg(w, h, d, s);
}

const IMG = (n, x, y, s = 26) => `<image href="${A}ui/icons/${n}.svg" x="${f1(x)}" y="${f1(y)}" width="${s}" height="${s}"/>`;
function nav1() {
  const w = 380, h = 96, d = [], r = rng(71), top = [];
  for (let x = 0; x <= w; x += 9) top.push([x, 20 + (r() * 2 - 1) * 3.2]);
  const dd = 'M0 ' + h + 'L' + top.map((p) => p.map(f1).join(' ')).join('L') + `L${w} ${h}Z`, rim = 'M' + top.map((p) => p.map(f1).join(' ')).join('L');
  let s = `<path d="${dd}" fill="${EDGE}" transform="translate(0 -2.5)"/><path d="${dd}" fill="${CREAM}"/><path d="${rim}" fill="none" stroke="#FFFFFF" stroke-width="2.4" stroke-linejoin="round"/>`;
  [['shelf', 'Shelf'], ['overview', 'Overview'], ['settings', 'Settings']].forEach(([n, l], i) => {
    const cx = w * (i * 2 + 1) / 6;
    if (!i) s += fillShape(rrPts(cx - 20, 63, 40, 6, 3), COL.lavender, { seed: 6, wash: 0.35, gap: 2.4, w: 1, op: 0.8, defsOut: d });
    s += IMG(n, cx - 14, 32, 28) + `<text x="${cx}" y="${h - 14}" text-anchor="middle" ${FONT_B} font-weight="800" font-size="12" fill="${INK}">${l}</text>`;
  });
  return svg(w, h, d, s);
}
function nav2() {
  const w = 380, h = 220, d = [];
  let s = '';
  [['shelf', 'Shelf', true], ['overview', 'Overview'], ['settings', 'Settings']].forEach(([n, l, on], i) => {
    const tw = on ? 92 : 74, x = w - tw, y = 22 + i * 66, pts = rrPts(x, y, tw + 14, 56, 16);
    const pw = wob(pts, 80 + i, 0.8, 14);
    s += `<path d="${sm(pw)}" fill="${EDGE}" transform="translate(-2 2.5)"/><path d="${sm(pw)}" fill="${CREAM}"/>`;
    if (on) s += fillShape(rrPts(x + 3, y + 5, 12, 46, 5), COL.lavender, { seed: 88, wash: 0.35, gap: 2.8, w: 1, op: 0.8, defsOut: d });
    s += pen(pts, { seed: 80 + i, w: 1.4, amp: 0.8 }) + IMG(n, x + tw / 2 - 11 + (on ? 6 : 0), y + 6, 24) + `<text x="${x + tw / 2 + (on ? 6 : 0)}" y="${y + 47}" text-anchor="middle" ${FONT_B} font-weight="800" font-size="11" fill="${INK}">${l}</text>`;
  });
  return svg(w, h, d, s);
}
function nav3() {
  const w = 380, h = 130, d = [];
  let s = '';
  [['shelf', 'Shelf', true], ['overview', 'Overview'], ['settings', 'Settings']].forEach(([n, l, on], i) => {
    const cx = w * (i * 2 + 1) / 6, cy = on ? 44 : 52, circ = Array.from({ length: 14 }, (_, k) => [cx + 31 * Math.cos(k / 14 * 6.2832), cy + 31 * Math.sin(k / 14 * 6.2832)]);
    s += `<path d="${sm(wob(circ, 90 + i, 0.6, 16))}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(wob(circ, 90 + i, 0.6, 16))}" fill="${CREAM}"/>`;
    if (on) s += fillShape(circ.map(([x, y]) => [cx + (x - cx) * 0.78, cy + (y - cy) * 0.78]), COL.lavender, { seed: 95, wash: 0.3, gap: 3, w: 1, op: 0.55, defsOut: d });
    s += pen(circ, { seed: 90 + i, w: 1.4, amp: 0.6 }) + IMG(n, cx - 13, cy - 13, 26) +
      `<path d="${sm(rrPts(cx - 36, 94, 72, 22, 11))}" fill="${CREAM}"/>` + pen(rrPts(cx - 36, 94, 72, 22, 11), { seed: 100 + i, w: 1, amp: 0.4 }) +
      `<text x="${cx}" y="109" text-anchor="middle" ${FONT_B} font-weight="800" font-size="11.5" fill="${INK}">${l}</text>`;
  });
  return svg(w, h, d, s);
}
function title1() {
  const w = 300, h = 120, d = [], pts = rrPts(70, 36, 160, 62, 14);
  const s = `<path d="M150 0L150 44M150 44L126 0M150 44L176 0" stroke="${INK}" stroke-opacity=".75" stroke-width="1.2" fill="none"/>` +
    `<path d="${sm(wob(pts, 5, 0.7, 14))}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(wob(pts, 5, 0.7, 14))}" fill="${CREAM}"/>` + pen(pts, { seed: 5, w: 1.4 }) +
    `<circle cx="150" cy="47" r="3.2" fill="${PAPER}" stroke="${INK}" stroke-width="1.2"/>` +
    `<text x="150" y="85" text-anchor="middle" ${FONT_H} font-size="32" fill="${INK}">Shelf</text>`;
  return svg(w, h, d, s);
}
function title2() {
  const w = 300, h = 120, d = [];
  const t = (extra) => `<text x="150" y="78" text-anchor="middle" ${FONT_H} font-size="62" ${extra}>Shelf</text>`;
  const s = t(`fill="${EDGE}" stroke="${EDGE}" stroke-width="13" stroke-linejoin="round" transform="translate(2 3)"`) +
    t(`fill="${INK}" stroke="${CREAM}" stroke-width="13" stroke-linejoin="round" paint-order="stroke"`) + t(`fill="${INK}"`);
  return svg(w, h, d, s);
}
function title3() {
  const w = 300, h = 120, d = [];
  const body = rrPts(52, 32, 196, 52, 4);
  const tl = [[14, 44], [64, 44], [64, 96], [14, 96], [30, 70]], tr = [[286, 44], [236, 44], [236, 96], [286, 96], [270, 70]];
  let s = '';
  [tl, tr].forEach((t, i) => { s += fillShape(t, COL.lavender, { seed: 7 + i, wash: 0.3, gap: 3.2, w: 1.1, op: 0.7, defsOut: d }) + pen(t, { seed: 17 + i, w: 1.4, amp: 0.5, step: 20 }); });
  s += `<path d="M52 84L64 96L64 84Z" fill="${EDGE}" stroke="${INK}" stroke-width="1" stroke-opacity=".7"/><path d="M248 84L236 96L236 84Z" fill="${EDGE}" stroke="${INK}" stroke-width="1" stroke-opacity=".7"/>`;
  s += `<path d="${sm(wob(body, 4, 0.5, 18))}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(body)}" fill="${CREAM}"/>` + pen(body, { seed: 4, w: 1.4, amp: 0.6, step: 20 }) +
    `<text x="150" y="68" text-anchor="middle" ${FONT_H} font-size="32" fill="${INK}">Shelf</text>`;
  return svg(w, h, d, s);
}
function lineCard(wt, seed) {
  const w = 190, h = 176, d = [], pts = rrPts(7, 6, w - 16, h - 14, 18);
  const pw = wob(pts, seed, 1.1, 18);
  const s = `<path d="${sm(pw)}" fill="${EDGE}" transform="translate(2 3)"/><path d="${sm(pw)}" fill="${CREAM}"/>` + pen(pts, { seed, w: wt, amp: 1.0, step: 18 }) +
    mugInner(w / 2, 64, 1.35, COL.lavender, 12, d, wt) +
    `<text x="${w / 2}" y="132" text-anchor="middle" ${FONT_B} font-weight="800" font-size="15" fill="${INK}">Crab Pot Morning</text>` +
    `<text x="${w / 2}" y="152" text-anchor="middle" ${FONT_B} font-weight="600" font-size="12.5" fill="${INK}">Harbour Lights, 1994</text>`;
  return svg(w, h, d, s);
}

const ALTS = [
  ['Primary button', 'paper', [
    ['Button 1', 'One pill: soft wash, light hatching at the edge only, the label straight on the wash. The guide.', btn1],
    ['Button 2', 'Outline pill with a hand-hatched underline. Lightest, most bare paper.', btn2],
    ['Button 3', 'Rubber-stamp look with uneven ink. Playful, but thin gaps cost some contrast.', btn3]]],
  ['Card edge', 'scene', [
    ['Card 1', 'Scissor cut: gentle wobble, pencil outline, paper-edge sliver.', card1],
    ['Card 2', 'Torn paper: jagged edge with white fibres, no outline.', card2],
    ['Card 3', 'Photo corners: straight edges, hatched lavender corners, a slight tilt.', card3]]],
  ['Bottom navigation', 'scene', [
    ['Nav 1', 'Paper strip with a torn top edge. Familiar, easy to hit.', nav1],
    ['Nav 2', 'Index tabs on the right edge. Frees the bottom, but a thumb has to reach across.', nav2],
    ['Nav 3', 'Three paper medallions floating over the grass. Shows the most art, labels on small tags.', nav3]]],
  ['Page title', 'sky', [
    ['Title 1', 'Hanging tag on a string. In the guide.', title1],
    ['Title 2', 'Hand-lettered, cut out of paper with a thick cream rim, straight on the sky.', title2],
    ['Title 3', 'Ribbon banner with hatched tails.', title3]]],
  ['Line weight', 'scene', [
    ['Line 1', 'Marker, 2.2 px. Bold, reads well at a glance. Less storybook.', () => lineCard(2.2, 21)],
    ['Line 2', 'Pencil, 1.4 px. The guide default, the same as the kit.', () => lineCard(1.4, 21)],
    ['Line 3', 'Fine pen, 1.0 px. Most delicate, can look faint on a phone in sun.', () => lineCard(1.0, 21)]]],
];

function renderAlts() {
  const sid = state.scene || 'pencil-meadow-day';
  const sp = sceneParts(sid, false);
  const bgs = {
    paper: '',
    scene: `background-image:url("${ABS('scenes/' + sid + '/splash.webp')}");background-position:center bottom;`,
    sky: `background-image:url("${ABS('scenes/' + sid + '/splash.webp')}");background-position:center top;`,
  };
  document.getElementById('alts').innerHTML = ALTS.map(([title, bg, items]) =>
    `<div class="rowtitle">${title}</div>` + items.map(([lab, txt, fn]) =>
      `<div class="alt"><figure><div class="demo" style='${bgs[bg]}'>${fn()}</div><figcaption><b>${lab}.</b> ${txt}</figcaption></figure></div>`).join('')).join('');
  void sp;
}

/* ---------- render ---------- */
const SCREENS = [['shelf', 'Shelf page'], ['detail', 'Mug detail (pop-up spread)'], ['settings', 'Settings (note pad)'], ['toast', 'Shelf with toast']];
function renderSuggestions() {
  document.getElementById('suggestions').innerHTML = VARIANTS.map((v) =>
    `<section class="sugg" id="s-${v.id}"><h2><b style="background:${v.color}">${v.letter}</b>${v.name}</h2><p class="desc">${v.blurb}</p>` +
    `<div class="frames">${SCREENS.map(([k, label]) => `<div class="fcol"><div class="fwrap">${frame(v, k)}</div><p class="fcap">${label}</p></div>`).join('')}</div>` +
    `<ul class="pc">${v.pc.map(([t, x]) => `<li class="${t}">${x}</li>`).join('')}</ul></section>`).join('');
  applyKit(document);
}
function applyKit(root) {
  root.querySelectorAll('[data-kit]').forEach((el) => {
    const n = el.dataset.kit;
    if (!data.kit[n]) return;
    el.classList.add('kit-on');
    const night = el.closest('.f.night') && !el.closest('.note, .toast, .badge') && data.kit[n + '-dark'];
    const u = ABS('ui/kit/' + n + (night ? '-dark' : '') + '.svg');
    el.style.setProperty('--kit', `url("${u}")`);
    if (KIT[n] === 0) el.classList.add('bgm');
    else if (KIT[n]) { const s = KIT[n]; el.style.setProperty('--bw', s + 'px'); el.style.setProperty('--bi', `url("${u}") ${s} fill / ${s}px stretch`); }
  });
  root.querySelectorAll('[data-div]').forEach((el) => { if (data.kit.divider) { el.classList.add('kit-on'); el.style.setProperty('--kit', `url("${ABS('ui/kit/divider' + (el.closest('.f.night') && data.kit['divider-dark'] ? '-dark' : '') + '.svg')}")`); } });
}
function fit() {
  const W = document.querySelector('main').clientWidth - 64 - 8, gap = 24;
  const s = state.full ? 1 : Math.max(0.4, Math.min(1, (W - 3 * gap) / 4 / 390));
  document.documentElement.style.setProperty('--s', f1(s * 100) / 100);
}
function renderAll() { fit(); renderSuggestions(); renderAlts(); }

function controls() {
  const box = document.getElementById('scene-btns');
  const mk = (id, label) => `<button data-scene="${id}" aria-pressed="${(state.scene || '') === id}">${label}</button>`;
  box.innerHTML = mk('', 'As suggested') + data.scenes.map((s) => mk(s.id, `${s.title} (${s.style})`)).join('');
  box.onclick = (e) => { const b = e.target.closest('button'); if (!b) return; state.scene = b.dataset.scene || null; controls(); renderAll(); };
  document.getElementById('b-light').setAttribute('aria-pressed', !state.dark);
  document.getElementById('b-dark').setAttribute('aria-pressed', state.dark);
  document.getElementById('b-full').setAttribute('aria-pressed', state.full);
  const r = document.getElementById('b-real');
  r.setAttribute('aria-pressed', realOn());
  r.disabled = !data.real.length;
  document.getElementById('real-note').textContent = data.real.length ? `${data.real.length} local photos, shown in turn.` : 'Disabled: no local-mugs/manifest.json here.';
}
document.getElementById('b-light').onclick = () => { state.dark = false; controls(); renderAll(); };
document.getElementById('b-dark').onclick = () => { state.dark = true; controls(); renderAll(); };
document.getElementById('b-full').onclick = () => { state.full = !state.full; controls(); renderAll(); };
document.getElementById('b-real').onclick = () => { if (!data.real.length) return; state.real = !state.real; controls(); renderAll(); };

/* Local product photos (never committed): manifest.json lists {file, name}. Each is decoded once at 640 px, cropped
   to the mugs' common bounding box (the packshots have wide white margins) and kept at 480 px max, so the
   1280 to 1920 px originals are not kept decoded and every mug fills the same box. */
async function loadRealMugs() {
  const list = await fetch('local-mugs/manifest.json').then((r) => (r.ok ? r.json() : [])).catch(() => []);
  const ok = (Array.isArray(list) ? list : []).filter((e) => e && /^[\w.-]+\.(jpe?g|png|webp)$/i.test(e.file || ''));
  const S = 640, got = [];
  let x0 = S, y0 = S, x1 = 0, y1 = 0;
  for (const e of ok) {
    try {
      const blob = await fetch('local-mugs/' + encodeURIComponent(e.file)).then((r) => r.blob());
      const bmp = await createImageBitmap(blob, { resizeWidth: S, resizeHeight: S, resizeQuality: 'high' });
      const c = document.createElement('canvas'); c.width = c.height = S;
      const g = c.getContext('2d', { willReadFrequently: true }); g.fillStyle = '#fff'; g.fillRect(0, 0, S, S); g.drawImage(bmp, 0, 0, S, S);
      const px = g.getImageData(0, 0, S, S).data;
      for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const i = (y * S + x) * 4; if (Math.min(px[i], px[i + 1], px[i + 2]) < 238) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } }
      got.push({ e, c });
    } catch (err) { /* skip a file that does not load */ }
  }
  if (!got.length) return;
  const m = Math.round(S * 0.02), bx = Math.max(0, x0 - m), by = Math.max(0, y0 - m), bw = Math.min(S, x1 + m) - bx, bh = Math.min(S, y1 + m) - by, k = 480 / Math.max(bw, bh);
  for (const { e, c } of got) {
    const o = document.createElement('canvas'); o.width = Math.round(bw * k); o.height = Math.round(bh * k);
    const g = o.getContext('2d'); g.drawImage(c, bx, by, bw, bh, 0, 0, o.width, o.height);
    data.realUrl[e.file] = await new Promise((res) => o.toBlob((bl) => res(URL.createObjectURL(bl)), 'image/webp', 0.9));
    data.real.push({ file: e.file, name: e.name || e.file });
  }
}
let rt; window.addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => { if (!state.full) renderAll(); }, 150); });

document.getElementById('legend').innerHTML = VARIANTS.map((v) => `<div><h3><b style="background:${v.color}">${v.letter}</b>${v.name}</h3><span>${v.blurb.split('. ')[0]}.</span></div>`).join('');

(async function init() {
  const [sc, cat] = await Promise.all([
    fetch(A + 'scenes/scenes.json').then((r) => r.json()).catch(() => []),
    fetch('../menu/mock-catalog.json').then((r) => r.json()).catch(() => null),
  ]);
  data.scenes = sc;
  const names = cat && cat.mugs ? cat.mugs : null;
  const pick = [0, 1, 8, 10, 16, 17, 26, 32, 34];
  data.mugs = names ? pick.map((i) => names[i]) : FALLBACK_NAMES.map(([name, series, year]) => ({ name, series, year }));
  await Promise.all([...KIT_FILES.map(async (n) => { data.kit[n] = await probe(ABS('ui/kit/' + n + '.svg')); }), loadRealMugs()]);
  data.ready = true;
  controls(); renderAll();
  /* debug helper for the report: which referenced files exist */
  window.__missing = async () => {
    const want = [...KIT_FILES.map((n) => 'ui/kit/' + n + '.svg'), ...ICONS.map((n) => 'ui/icons/' + n + '.svg'), ...DOODLES.map((n) => 'ui/doodles/' + n + '.svg'), 'ui/grain.png'];
    sc.forEach((s) => { want.push('scenes/' + s.id + '/sky-tall.webp'); if (s.diorama) s.diorama.strips.forEach((t) => want.push('scenes/' + (t.file.includes('/') ? t.file : s.id + '/' + t.file))); });
    const res = await Promise.all(want.map(async (p) => [p, (await fetch(A + p, { method: 'HEAD' })).ok]));
    return res.filter((r) => !r[1]).map((r) => r[0]);
  };
})();
