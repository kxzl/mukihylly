'use strict';

/* Mukihylly menu prototype. Plain JS, no build step.
   All user-visible text is in STRINGS (mirrors lib/strings.dart): numbers and plurals go through functions. */
const STRINGS = {
  appName: 'Mukihylly',
  comingLater: 'Coming later',
  loadError: 'Could not load the prototype data. Serve the repo root with "python3 -m http.server" and open /prototype/menu/.',
  notFound: 'That mug is not in the catalog.',
  back: 'Back',
  nav: { shelf: 'Shelf', overview: 'Overview', settings: 'Settings' },
  tabs: { shelf: 'Shelf', missing: 'Not yet owned' },
  search: { placeholder: 'Search by name', label: 'Search mugs' },
  emptyShelf: {
    title: 'Your shelf is waiting for its first mug.',
    button: 'Browse mugs',
  },
  /* Voice texts, style guide section 10. Backup, catalog and failed are not reachable in the prototype yet. */
  toast: {
    owned: 'On the shelf!',
    wishlist: 'Added to your wishlist.',
    backup: 'Tucked away safely.',
    catalog: 'New mugs have arrived.',
    failed: 'That did not work. Your mugs are safe.',
  },
  noMatch: 'No mugs match your search.',
  allOwned: 'You own every mug in the catalog.',
  copiesBadge: (n) => `x${n}`,
  mugCount: (n) => `${n} ${n === 1 ? 'mug' : 'mugs'}`,
  filters: {
    all: 'All',
    shops: 'In shops now',
    retired: 'Retired',
    seasonal: 'Seasonal',
    limited: 'Limited',
  },
  edition: { regular: 'Regular', seasonal: 'Seasonal', limited: 'Limited' },
  inShops: 'In shops now',
  retiredIn: (y) => `Retired ${y}`,
  wish: { add: 'Add to wishlist', remove: 'Remove from wishlist' },
  detail: {
    title: 'Mug',
    year: 'Year',
    series: 'Series',
    edition: 'Edition',
    status: 'Status',
    guide: 'Rough value',
    guideRange: (lo, hi) => `${lo} to ${hi}`,
    guideSingle: (v) => `${v}`,
    guideNote: 'A rough guide, not a valuation.',
    owned: 'Owned',
    wishlist: 'Wishlist',
    markOwned: 'Mark as owned',
    mark: 'My mark',
    value: 'My value per copy',
    valueHint: (cur) => `In ${cur}. Empty uses the rough guide.`,
    copies: 'Extra copies',
    copiesHint: 'Besides the first one',
    added: 'Date added',
    more: 'More copies',
    fewer: 'Fewer copies',
  },
  overview: {
    title: 'Overview',
    owned: 'Mugs I own',
    copies: 'Copies in total',
    wishlist: 'On my wishlist',
    notOwned: 'Not yet owned',
    catalog: 'Mugs in the catalog',
    worth: 'Roughly worth',
    about: (amount) => `about ${amount}`,
    fromGuide: (n, m) => `${n} of ${m} from the rough guide`,
    noValue: (k) => `${k} with no value`,
    note: 'Values are rough guides, not valuations.',
  },
  settings: {
    title: 'Settings',
    groups: {
      look: 'Look',
      collection: 'Collection',
      language: 'Language',
      catalog: 'Catalog',
      backup: 'Backup',
      pictures: 'Pictures',
      thanks: 'Thanks',
      about: 'About',
    },
    scenery: { title: 'Scenery', random: 'Changes each time', fixed: (name) => `Always ${name}` },
    theme: {
      title: 'Theme',
      options: { light: 'Light', dark: 'Dark', system: 'System' },
      state: { light: 'Light', dark: 'Dark', system: 'Follows my phone' },
    },
    motion: {
      title: 'Motion',
      options: { system: 'System', reduced: 'Reduced' },
      state: { system: 'Follows my phone', reduced: 'Calm, no movement' },
    },
    photos: {
      title: 'Local photos',
      options: { on: 'On', off: 'Off' },
      state: { on: 'Your own photos on the mugs', off: 'Drawn mugs' },
    },
    defaultView: {
      title: 'Opens with',
      options: { shelf: 'Shelf', missing: 'Not yet owned' },
      state: { shelf: 'My shelf', missing: 'Mugs I do not have yet' },
    },
    sort: {
      title: 'Sort mugs by',
      options: { name: 'Name', year: 'Year', series: 'Series' },
      state: { name: 'A to Z', year: 'Newest first', series: 'Grouped by series' },
    },
    currency: {
      title: 'Currency',
      options: { EUR: 'EUR', NOK: 'NOK', SEK: 'SEK' },
      state: (c) => `Values shown in ${c}`,
      note: 'Catalog values are in EUR and converted roughly.',
    },
    language: {
      title: 'Language',
      state: 'English. Norsk, Suomi and Svenska are coming later.',
      options: { en: 'English', nb: 'Norsk', fi: 'Suomi', sv: 'Svenska' },
    },
    catalog: {
      title: 'Mug catalog',
      state: (n, date) => `${n} mugs, updated ${date}`,
      check: 'Check for new mugs',
    },
    backup: {
      export: { title: 'Export my collection', state: 'Save a backup file' },
      import: { title: 'Import a backup', state: 'Bring a collection back' },
    },
    pictures: {
      title: 'Mug pictures',
      state: 'Not downloaded, about 6 MB',
      download: 'Download',
    },
    thanks: { title: 'Say thanks', state: 'Optional tips, nothing is locked' },
    about: { title: 'About Mukihylly', state: 'An unofficial fan project' },
    reset: 'Reset prototype',
    resetConfirm: 'Clear all marks and settings and start again with the sample shelf?',
  },
  scenery: {
    title: 'Scenery',
    style: 'Style for changing scenes',
    styleOptions: { pencil: 'Pencil', ink: 'Ink', both: 'Both' },
    styleNote: 'Used when the scene changes each time.',
    scenes: 'Scene',
    random: 'Change each time I open the app',
    randomState: 'A new picture every start',
    styleName: { pencil: 'Coloured pencil', ink: 'Ink print' },
  },
  thanks: {
    title: 'Say thanks',
    text: [
      'Mukihylly is free. It has no limit on mugs and no account.',
      'If you like it, you can leave a small tip. A tip unlocks one extra scene. No feature is ever locked, with or without a tip.',
    ],
    tips: ['Small tip', 'Medium tip', 'Big tip'],
  },
  about: {
    title: 'About Mukihylly',
    text: [
      'Mukihylly is an unofficial fan and passion project. It is not affiliated with the maker of the mugs or with any rights holder.',
      'It is non-profit, free, and built with AI coding agents. Your data stays on your phone.',
    ],
  },
};

const CONFIG = {
  catalogUrl: 'mock-catalog.json',
  photosUrl: '../design-board/local-mugs/',
  scenesIndex: '../../assets/scenes/scenes.json',
  scenesBase: '../../assets/scenes/',
  catalogCurrency: 'EUR',
  // Rough rates from EUR, for the prototype only
  rates: { EUR: 1, NOK: 11.6, SEK: 11.2 },
  keys: {
    collection: 'mukihylly.proto.collection',
    settings: 'mukihylly.proto.settings',
    lastScene: 'mukihylly.proto.lastScene',
  },
  defaults: {
    scenery: 'random',
    styleSet: 'pencil',
    theme: 'system',
    motion: 'system',
    defaultView: 'shelf',
    sort: 'name',
    photos: 'on',
    currency: 'EUR',
    language: 'en',
  },
  // First-load sample data: ids from mock-catalog.json, with days ago the mark was set
  seed: {
    owned: {
      'hl-1994-crab-pot-morning': { value: 30, duplicates: 1, ago: 400 },
      'hl-1999-salt-wind': { ago: 380 },
      'hl-2011-ferry-at-dusk': { ago: 300 },
      'oh-1991-apple-ladder': { duplicates: 2, ago: 250 },
      'oh-xxxx-plum-wasps': { ago: 210 },
      'oh-1998-cider-barrel': { value: 45, ago: 190 },
      'pt-1997-moss-boots': { ago: 120 },
      'pt-2003-cone-collector': { ago: 90 },
      'pp-1992-jam-jar-choir': { ago: 60 },
      'pp-2000-tea-cosy': { duplicates: 1, ago: 40 },
      'pp-2013-flour-cloud': { ago: 20 },
      'bh-2020-window-snow': { ago: 9 },
      'bh-2021-quiet-skates': { ago: 3 },
    },
    wishlist: {
      'hl-2015-fog-horn': 14,
      'pt-2012-birch-bridge': 10,
      'pp-2017-honey-spiral': 6,
      'bh-2024-star-kettle': 4,
      'oh-2010-blossom-rain': 2,
    },
  },
};

/* Art: the pencil icons, doodles and mugs in assets/ui, the same files the design board uses. */
const ART = '../../assets/ui/';
const ICON_FILE = { chev: 'chevron', coin: 'currency' };

/** A pencil icon: a mask painted in the text colour (ink on paper, cream on night paper). */
function icon(name, cls = '') {
  return `<i class="ic ${cls}" style="--m:url('${ART}icons/${ICON_FILE[name] || name}.svg')" aria-hidden="true"></i>`;
}

function heartIcon(filled) {
  return filled ? `<img class="ic" src="${ART}icons/heart-filled.svg" alt="" draggable="false">` : icon('heart');
}

/** The heart with tiny stars around it. The stars only play when the button gets the .pop class. */
function heartButtonIcon(filled) {
  return `<span class="heart-ico">${heartIcon(filled)}<img class="stars" src="${ART}doodles/stars-burst.svg" alt="" draggable="false"></span>`;
}

/* One small doodle per settings note */
const DOODLES = {
  look: 'mountain', collection: 'cup', language: 'globe', catalog: 'book',
  backup: 'box', pictures: 'frame', thanks: 'flower', about: 'letter',
};

/* ---------- state ---------- */

const state = {
  catalog: null,
  mugsById: new Map(),
  seriesIdx: new Map(),
  catalogIdx: new Map(),
  backs: new Map(),
  scenes: [],
  scene: null,
  photos: [],
  photoUrl: {},
  settings: { ...CONFIG.defaults },
  collection: { version: 1, entries: {} },
  query: { shelf: '', missing: '' },
  filters: { avail: 'all', editions: new Set() },
  rendered: false,
  navigated: false,
  steam: null,
};

const store = {
  get(key, fallback) {
    try {
      const v = localStorage.getItem(key);
      return v === null ? fallback : JSON.parse(v);
    } catch (e) {
      return fallback;
    }
  },
  set(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* private mode: keep going */ }
  },
  remove(key) {
    try { localStorage.removeItem(key); } catch (e) { /* ignore */ }
  },
};

const $ = (sel, root = document) => root.querySelector(sel);

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function isoToday(daysAgo = 0) {
  const d = new Date();
  d.setDate(d.getDate() - daysAgo);
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}

function fmtDate(iso) {
  const d = new Date(`${iso}T00:00:00`);
  return Number.isNaN(d.getTime()) ? iso : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
}

/* ---------- settings, money ---------- */

/** Night or day, from the theme setting (System follows the phone). Picks the kit set and the scene version. */
function isNight() {
  const t = state.settings.theme;
  return t === 'dark' || (t === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches);
}

function applySettings() {
  const root = document.documentElement;
  root.dataset.theme = state.settings.theme;
  root.dataset.motion = state.settings.motion;
  const mode = isNight() ? 'night' : 'day';
  if (root.dataset.mode !== mode) {
    root.dataset.mode = mode;
    renderScene();
  }
}

function saveSettings() {
  store.set(CONFIG.keys.settings, state.settings);
  applySettings();
}

/** Value in EUR (catalog currency) to the chosen currency. */
function toDisplay(eur) {
  return eur * (CONFIG.rates[state.settings.currency] || 1);
}

function fromDisplay(x) {
  return x / (CONFIG.rates[state.settings.currency] || 1);
}

function money(eur) {
  const cur = state.settings.currency;
  return new Intl.NumberFormat('en', { style: 'currency', currency: cur, maximumFractionDigits: 0 }).format(Math.round(toDisplay(eur)));
}

/** Middle of the catalog range, or null. Hints in another currency are ignored. */
function hintMid(m) {
  const h = m.value_hint;
  if (!h || !Number.isFinite(h.low) || !Number.isFinite(h.high)) return null;
  if ((h.currency || CONFIG.catalogCurrency) !== CONFIG.catalogCurrency) return null;
  return (h.low + h.high) / 2;
}

/* ---------- collection ---------- */

function entry(id) { return state.collection.entries[id]; }
function markOf(id) { const e = entry(id); return e ? e.mark : null; }

function saveCollection() { store.set(CONFIG.keys.collection, state.collection); }

function seedCollection() {
  const entries = {};
  for (const [id, s] of Object.entries(CONFIG.seed.owned)) {
    const e = { mark: 'owned', duplicates: s.duplicates || 0, added: isoToday(s.ago) };
    if (s.value != null) e.value = s.value;
    entries[id] = e;
  }
  for (const [id, ago] of Object.entries(CONFIG.seed.wishlist)) {
    entries[id] = { mark: 'wishlist', duplicates: 0, added: isoToday(ago) };
  }
  state.collection = { version: 1, entries };
  saveCollection();
}

/** Set a mark ('owned', 'wishlist' or null). The date is set again when the mark changes. */
function setMark(id, mark) {
  const entries = state.collection.entries;
  const e = entries[id];
  if (!mark) {
    delete entries[id];
  } else if (!e) {
    entries[id] = { mark, duplicates: 0, added: isoToday() };
  } else if (e.mark !== mark) {
    e.mark = mark;
    e.added = isoToday();
    if (mark === 'wishlist') e.duplicates = 0;
  }
  saveCollection();
}

/** Counts and total value, per SPEC section 6. */
function summarize() {
  const mugs = state.catalog.mugs;
  let owned = 0, copies = 0, wishlist = 0, total = 0, fromGuide = 0, noValue = 0, ownedInCatalog = 0;
  for (const [id, e] of Object.entries(state.collection.entries)) {
    if (e.mark === 'wishlist') { wishlist += 1; continue; }
    if (e.mark !== 'owned') continue;
    const m = state.mugsById.get(id);
    const n = 1 + (e.duplicates || 0);
    owned += 1;
    copies += n;
    if (m) ownedInCatalog += 1;
    let v = null;
    if (typeof e.value === 'number') {
      v = e.value;
    } else if (m && hintMid(m) !== null) {
      v = hintMid(m);
      fromGuide += 1;
    }
    if (v === null) noValue += 1; else total += v * n;
  }
  return { owned, copies, wishlist, total, fromGuide, noValue, catalog: mugs.length, notOwned: mugs.length - ownedInCatalog };
}

/* ---------- scenes ---------- */

function freeScenes() { return state.scenes.filter((s) => !s.unlock); }

function scenePool() {
  const { styleSet } = state.settings;
  const free = freeScenes();
  const pool = free.filter((s) => styleSet === 'both' || s.style === styleSet);
  return pool.length ? pool : free;
}

/** Pick the header scene: the chosen one, else random from the style set, not the same as `avoid` when possible. */
function pickScene(avoid) {
  const chosen = state.settings.scenery;
  if (chosen !== 'random') {
    const one = freeScenes().find((s) => s.id === chosen);
    if (one) return one;
  }
  let pool = scenePool();
  if (pool.length > 1 && avoid) pool = pool.filter((s) => s.id !== avoid);
  return pool[Math.floor(Math.random() * pool.length)] || null;
}

/** After a settings change: keep the current scene if it still fits, else pick a new one. */
function refreshScene() {
  const cur = state.scene;
  const fits = cur && (state.settings.scenery === 'random' ? scenePool().some((s) => s.id === cur.id) : cur.id === state.settings.scenery);
  if (!fits) {
    state.scene = pickScene(cur && cur.id);
    if (state.scene) store.set(CONFIG.keys.lastScene, state.scene.id);
    renderScene();
  }
}

/** Small header picture of a scene, for the scenery picker. */
function sceneArt(scene) {
  return scene ? `<img src="${esc(CONFIG.scenesBase + scene.header)}" alt="" decoding="async">` : '';
}

/** The scene as a diorama (guide 2): tall sky and middle strips behind the pages, the front strip in front of them.
    Day shows the `diorama` block, night the `diorama_dark` block when the scene has one. */
function renderScene() {
  const box = $('#scenebox');
  const front = $('#frontbox');
  if (!box || !front) return;
  const sc = state.scene;
  const d = sc && ((isNight() && sc.diorama_dark) || sc.diorama);
  if (!sc || !d) {
    box.innerHTML = '';
    front.innerHTML = '';
    return;
  }
  const url = (file) => CONFIG.scenesBase + (file.includes('/') ? file : `${sc.id}/${file}`);
  const sky = [d.sky ? url(d.sky) : null, sc.splash ? url(sc.splash) : null].filter(Boolean).map((u) => `url("${u}")`).join(',');
  const place = (st) => `left:${st.x * 100}%;width:${st.w * 100}%;bottom:${st.y * 100}%;`;
  let mid = '';
  let fr = '';
  (d.strips || []).forEach((st, i) => {
    if (i === d.front) {
      fr = `<div class="fstrip" style="${place(st)}"><img src="${esc(url(st.file))}" alt=""><div class="fw" style="--fmask:url('${esc(url(st.file))}')"></div></div>`;
    } else {
      mid += `<img class="strip" src="${esc(url(st.file))}" alt="" style="${place(st)}">`;
    }
  });
  box.innerHTML = `<div class="sky" style='background-image:${sky}'></div>${mid}<div class="wash"></div>`;
  front.innerHTML = fr;
}

/* ---------- drawing ---------- */

/** A pencil mug from the kit, in cottage or lavender by series. A ghost (not owned yet) is the same mug, paler. */
function mugSvg(m, { ghost = false, cls = '' } = {}) {
  const ph = photoOf(m);
  if (ph) return `<span class="mug pp ${cls}">${photoBack(ph, m)}<img src="${state.photoUrl[ph.file]}" alt="${esc(ph.name)}" draggable="false"></span>`;
  const col = (state.seriesIdx.get(m.series) || 0) % 2 ? 'cottage' : 'lavender';
  return `<img class="mug ${ghost ? 'ghost ' : ''}${cls}" src="${ART}kit/mug-placeholder-${col}.svg" alt="" draggable="false">`;
}

/** The owner's local photo for a mug, or null: photo i goes to catalog mug i mod the number of photos. */
function photoOf(m) {
  if (!state.photos.length || state.settings.photos !== 'on') return null;
  return state.photos[state.catalogIdx.get(m.id) % state.photos.length];
}

/** Pencil backdrop for a mug photo, built once per mug and seeded from the mug id, so each card differs but never
    changes between renders. Style guide section 3, fill: a lopsided hand-drawn blob that covers the whole cup (handle
    and base included) with a margin, a pale wash that misses the outline in places, near-horizontal hatching (about
    minus 20 degrees, each stroke a little off-angle, slightly curved, broken into 1 to 3 pieces, three pressures,
    stopping short of the edge), and a sparse lighter cross-hatch at 60 degrees on the shade side (bottom right).
    Colour is the mug's own dominant colour; chalk and outline colours come from CSS (--hatch-chalk, --hatch-ink),
    so day and night each get their own. ph.box and ph.base are in 0 to 100 sheet units. */
function photoBack(ph, m) {
  if (state.backs.has(m.id)) return state.backs.get(m.id);
  let h = 2166136261;
  for (const ch of m.id) { h ^= ch.charCodeAt(0); h = Math.imul(h, 16777619); }
  const rnd = () => { h = (Math.imul(h, 1664525) + 1013904223) >>> 0; return h / 4294967296; };
  const f = (n) => n.toFixed(1);
  const [bx, by, bw, bh] = ph.box, cx = bx + bw / 2, cy = by + bh / 2;
  /* the blob: points round the patch rectangle, pushed in and out, with one lopsided side */
  const N = 16, phase = rnd() * 6.283, pts = [];
  for (let i = 0; i < N; i++) {
    const th = ((i + (rnd() - 0.5) * 0.5) / N) * 6.283, dx = Math.cos(th), dy = Math.sin(th);
    const t = Math.min(dx ? bw / 2 / Math.abs(dx) : 1e9, dy ? bh / 2 / Math.abs(dy) : 1e9);
    const r = t * 1.07 * (0.94 + rnd() * 0.12) * (1 + 0.05 * Math.cos(th - phase));
    pts.push([cx + dx * r, cy + dy * r]);
  }
  const mid = (a, b) => `${f((a[0] + b[0]) / 2)} ${f((a[1] + b[1]) / 2)}`;
  let blob = `M${mid(pts[N - 1], pts[0])}`;
  for (let i = 0; i < N; i++) blob += `Q${f(pts[i][0])} ${f(pts[i][1])} ${mid(pts[i], pts[(i + 1) % N])}`;
  blob += 'Z';
  /* where a line P0 + t*d crosses the blob's control polygon: pairs of [t0, t1] */
  const chords = (px, py, dx, dy) => {
    const ts = [];
    for (let i = 0; i < N; i++) {
      const a = pts[i], b = pts[(i + 1) % N], ex = b[0] - a[0], ey = b[1] - a[1], den = dx * ey - dy * ex;
      if (Math.abs(den) < 1e-9) continue;
      const t = ((a[0] - px) * ey - (a[1] - py) * ex) / den, s = ((a[0] - px) * dy - (a[1] - py) * dx) / den;
      if (s >= 0 && s < 1) ts.push(t);
    }
    ts.sort((p, q) => p - q);
    const out = [];
    for (let i = 0; i + 1 < ts.length; i += 2) out.push([ts[i], ts[i + 1]]);
    return out;
  };
  const stroke = (px, py, dx, dy, nx, ny, t0, t1) => {
    const bow = (rnd() - 0.5) * 1.4, tm = (t0 + t1) / 2;
    return `M${f(px + dx * t0)} ${f(py + dy * t0)}Q${f(px + dx * tm + nx * bow)} ${f(py + dy * tm + ny * bow)} ${f(px + dx * t1)} ${f(py + dy * t1)}`;
  };
  const bins = ['', '', ''];
  let chalk = '', cross = '';
  const R = Math.max(bw, bh) * 0.8;
  const base = -0.349; // minus 20 degrees
  for (let off = -R; off < R; off += 2.6 + rnd() * 1.6) {
    const a = base + (rnd() - 0.5) * 0.22, dx = Math.cos(a), dy = Math.sin(a), nx = -dy, ny = dx;
    const px = cx + nx * off, py = cy + ny * off;
    for (const [c0, c1] of chords(px, py, dx, dy)) {
      let t0 = c0 + rnd() * 2.2 - 0.6;
      const t1 = c1 - rnd() * 2.2 + 0.6;
      if (t1 - t0 < 3) continue;
      const pieces = rnd() < 0.55 ? 1 : rnd() < 0.67 ? 2 : 3, len = (t1 - t0) / pieces, bin = Math.floor(rnd() * 3);
      for (let k = 0; k < pieces; k++) {
        const s0 = t0 + k * len + (k ? 0.8 + rnd() * 1.2 : 0), s1 = t0 + (k + 1) * len - (k < pieces - 1 ? 0.8 + rnd() * 1.2 : 0);
        if (s1 - s0 < 2) continue;
        const d = stroke(px, py, dx, dy, nx, ny, s0, s1);
        bins[bin] += d; chalk += d;
      }
    }
  }
  const ca = 1.047, cdx = Math.cos(ca), cdy = Math.sin(ca), cnx = -cdy, cny = cdx;
  for (let off = -R; off < R; off += 8 + rnd() * 4) {
    const px = cx + cnx * off, py = cy + cny * off;
    for (const [c0, c1] of chords(px, py, cdx, cdy)) {
      for (let t = c0 + rnd() * 4; t < c1 - 3; t += 8 + rnd() * 8) {
        const t1 = Math.min(c1 - 1, t + 4 + rnd() * 7), mx = px + cdx * (t + t1) / 2 - cx, my = py + cdy * (t + t1) / 2 - cy;
        if (mx / bw + my / bh > 0.12 && rnd() < 0.6) cross += stroke(px, py, cdx, cdy, cnx, cny, t, t1);
      }
    }
  }
  /* the shadow strokes under the base */
  let shade = '';
  for (let i = 0; i < 3; i++) shade += `M${f(ph.base[0] - ph.base[1] / 2 + i * 3 + rnd() * 2)} ${f(ph.base[2] + i * 1.4)}L${f(ph.base[0] + ph.base[1] / 2 - i * 3 + rnd() * 2)} ${f(ph.base[2] + i * 1.4 + rnd() * 0.6)}`;
  const [R0, G0, B0] = ph.tint, tint = `rgb(${R0} ${G0} ${B0})`, id = `pb${state.catalogIdx.get(m.id)}`;
  const sw = 'stroke-width="1.1"';
  const svg = `<svg class="pback" viewBox="0 0 100 100" aria-hidden="true" focusable="false">` +
    `<clipPath id="${id}"><path d="${blob}"/></clipPath>` +
    `<path d="${blob}" fill="${tint}" opacity=".15" transform="matrix(.97 0 0 .97 ${f(cx * 0.03 + 0.8)} ${f(cy * 0.03 + 0.6)})"/>` +
    `<g fill="none" stroke-linecap="round"><g clip-path="url(#${id})">` +
    `<path d="${bins[0]}" ${sw} opacity=".26" stroke="${tint}"/><path d="${bins[1]}" ${sw} opacity=".34" stroke="${tint}"/><path d="${bins[2]}" ${sw} opacity=".44" stroke="${tint}"/>` +
    `<path d="${chalk}" ${sw} opacity=".12" style="stroke:var(--hatch-chalk)"/>` +
    `<path d="${cross}" ${sw} opacity=".18" stroke="${tint}"/><path d="${cross}" ${sw} opacity=".08" style="stroke:var(--hatch-chalk)"/></g>` +
    `<path d="${blob}" stroke-width=".9" opacity=".8" style="stroke:var(--hatch-ink)"/>` +
    `<path d="${shade}" stroke-width="1.2" style="stroke:var(--hatch-ink)"/></g></svg>`;
  state.backs.set(m.id, svg);
  return svg;
}

/** Local product photos (never committed): local-mugs/manifest.json lists {file, name}. Each is decoded once at
    640 px, its white backdrop made transparent, then drawn into a square 480 px canvas, each photo fitted to its own
    box (the packshots have wide white margins). Optical centring: the mug body is centred, nudged a third of the way towards the handle, so a mug with
    a handle on one side does not look pushed off the sheet. The cup and a 10 percent margin fill the sheet.
    A missing manifest does nothing. */
async function loadPhotos() {
  const list = await fetch(CONFIG.photosUrl + 'manifest.json').then((r) => (r.ok ? r.json() : [])).catch(() => []);
  const ok = (Array.isArray(list) ? list : []).filter((e) => e && /^[\w.-]+\.(jpe?g|png|webp)$/i.test(e.file || ''));
  const S = 640, OUT = 480, got = [];
  for (const e of ok) {
    try {
      const blob = await fetch(CONFIG.photosUrl + encodeURIComponent(e.file)).then((r) => r.blob());
      const bmp = await createImageBitmap(blob, { resizeWidth: S, resizeHeight: S, resizeQuality: 'high' });
      const c = document.createElement('canvas'); c.width = c.height = S;
      const g = c.getContext('2d', { willReadFrequently: true }); g.fillStyle = '#fff'; g.fillRect(0, 0, S, S); g.drawImage(bmp, 0, 0, S, S);
      bmp.close();
      const img = g.getImageData(0, 0, S, S), px = img.data, col = new Array(S).fill(0);
      /* The white backdrop goes transparent: flood fill from the edges, so white glaze inside the mug stays. */
      const bg = new Uint8Array(S * S), stack = [];
      const isBg = (j) => Math.min(px[j * 4], px[j * 4 + 1], px[j * 4 + 2]) >= 251;
      const seed = (j) => { if (!bg[j] && isBg(j)) { bg[j] = 1; stack.push(j); } };
      for (let i = 0; i < S; i++) { seed(i); seed((S - 1) * S + i); seed(i * S); seed(i * S + S - 1); }
      while (stack.length) {
        const j = stack.pop(), x = j % S;
        if (x > 0) seed(j - 1);
        if (x < S - 1) seed(j + 1);
        if (j >= S) seed(j - S);
        if (j < S * (S - 1)) seed(j + S);
      }
      for (let j = 0; j < S * S; j++) if (!bg[j]) col[j % S]++;
      const tall = Math.max(...col), body = col.map((n, x) => (n >= tall * 0.8 ? x : -1)).filter((x) => x >= 0);
      const bl = body[0], br = body[body.length - 1];
      /* The backdrop seen through the handle is enclosed, so the fill missed it: clear big pure-white areas that lie
         wholly beside the body (white print inside the body is never touched). */
      const pure = (j) => !bg[j] && Math.min(px[j * 4], px[j * 4 + 1], px[j * 4 + 2]) >= 251;
      const beside = (x) => x < bl || x > br;
      const seen = new Uint8Array(S * S);
      for (let j0 = 0; j0 < S * S; j0++) {
        if (seen[j0] || !pure(j0) || !beside(j0 % S)) continue;
        const comp = [j0]; seen[j0] = 1;
        for (let n = 0; n < comp.length; n++) {
          const j = comp[n], x = j % S;
          for (const q of [x > 0 ? j - 1 : -1, x < S - 1 ? j + 1 : -1, j >= S ? j - S : -1, j < S * (S - 1) ? j + S : -1]) {
            if (q >= 0 && !seen[q] && pure(q) && beside(q % S)) { seen[q] = 1; comp.push(q); }
          }
        }
        if (comp.length >= 300) for (const j of comp) bg[j] = 1;
      }
      /* Soft edge: the two rings of mug pixels next to the backdrop get partial alpha. */
      const edge = (j, ring) => { for (let dy = -ring; dy <= ring; dy++) for (let dx = -ring; dx <= ring; dx++) { const x = (j % S) + dx, y = Math.floor(j / S) + dy; if (x >= 0 && x < S && y >= 0 && y < S && bg[y * S + x]) return true; } return false; };
      let x0 = S, y0 = S, x1 = -1, y1 = -1, tr = 0, tg = 0, tb = 0, tn = 0;
      for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
        const j = y * S + x;
        if (bg[j]) { px[j * 4 + 3] = 0; continue; }
        px[j * 4 + 3] = edge(j, 1) ? 110 : edge(j, 2) ? 200 : 255;
        const r = px[j * 4], gg = px[j * 4 + 1], b = px[j * 4 + 2];
        if (Math.max(r, gg, b) - Math.min(r, gg, b) > 50) { tr += r; tg += gg; tb += b; tn++; }
        if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y;
      }
      if (x1 < 0) continue;
      g.putImageData(img, 0, 0);
      const cx = (bl + br) / 2 + 0.33 * ((x1 - br) - (bl - x0)), cy = (y0 + y1) / 2;
      const tint = tn ? [Math.round(tr / tn), Math.round(tg / tn), Math.round(tb / tn)] : [140, 136, 181];
      got.push({ e, c, x0, x1, y0, y1, cx, cy, tint });
    } catch (err) { /* skip a file that does not load */ }
  }
  if (!got.length) return;
  for (const p of got) {
    /* Scale so the whole cup plus 10 percent of its width as margin on every side fits the sheet. */
    const w = p.x1 - p.x0, m = 0.1 * w;
    const k = 0.86 * (OUT / 2) / Math.max(p.cx - p.x0 + m, p.x1 - p.cx + m, p.cy - p.y0 + m, p.y1 - p.cy + m);
    const u = 100 / OUT, left = OUT / 2 - (p.cx - p.x0) * k, right = OUT / 2 + (p.x1 - p.cx) * k, top = OUT / 2 - (p.cy - p.y0) * k, bottom = OUT / 2 + (p.y1 - p.cy) * k;
    const box = [(left - m * k) * u, (top - m * k) * u, (right - left + 2 * m * k) * u, (bottom - top + 2 * m * k) * u];
    const base = [((left + right) / 2) * u, (right - left) * 0.6 * u, (bottom + 0.2 * m * k) * u];
    const o = document.createElement('canvas'); o.width = o.height = OUT;
    const g = o.getContext('2d');
    g.drawImage(p.c, OUT / 2 - p.cx * k, OUT / 2 - p.cy * k, S * k, S * k);
    state.photoUrl[p.e.file] = await new Promise((res) => o.toBlob((bl) => res(URL.createObjectURL(bl)), 'image/webp', 0.9));
    state.photos.push({ file: p.e.file, name: p.e.name || '', tint: p.tint, box, base });
  }
}

/** Steam curl over a mug that was just added to the shelf. */
const STEAM = `<img class="steam" src="${ART}doodles/steam-curl.svg" alt="" draggable="false">`;

/** The sleepy mug for an empty shelf. */
const sleepyMug = () => `<img class="mug" src="${ART}doodles/sleepy-mug.svg" alt="" width="96" draggable="false">`;

/* ---------- lists ---------- */

const SORTERS = {
  name: (a, b) => a.name.localeCompare(b.name),
  year: (a, b) => (a.year == null) - (b.year == null) || (b.year || 0) - (a.year || 0) || a.name.localeCompare(b.name),
  series: (a, b) => (a.series || '￿').localeCompare(b.series || '￿') || a.name.localeCompare(b.name),
};

function matchesQuery(m, q) {
  return !q || m.name.toLowerCase().includes(q.trim().toLowerCase());
}

function passesFilters(m) {
  const { avail, editions } = state.filters;
  const retired = m.retired != null;
  if (avail === 'shops' && retired) return false;
  if (avail === 'retired' && !retired) return false;
  if (editions.size && !editions.has(m.edition || 'regular')) return false;
  return true;
}

function shelfBody() {
  const q = state.query.shelf;
  const all = state.catalog.mugs.filter((m) => markOf(m.id) === 'owned');
  if (!all.length) {
    return `<div class="empty"><div class="shelf-row pu">${sleepyMug()}</div>` +
      `<h2 class="cut pu">${esc(STRINGS.emptyShelf.title)}</h2><a class="btn cut pu" href="#/missing">${esc(STRINGS.emptyShelf.button)}</a></div>`;
  }
  const shown = all.filter((m) => matchesQuery(m, q)).sort(SORTERS[state.settings.sort]);
  if (!shown.length) return `<p class="note cut">${esc(STRINGS.noMatch)}</p>`;
  let html = '';
  for (let i = 0; i < shown.length; i += 3) {
    const cards = shown.slice(i, i + 3).map((m) => {
      const n = 1 + ((entry(m.id) || {}).duplicates || 0);
      return `<a class="mug-card pu" href="#/mug/${encodeURIComponent(m.id)}"><span class="mcard cut">${mugSvg(m)}` +
        `${n > 1 ? `<span class="badge cut">${esc(STRINGS.copiesBadge(n))}</span>` : ''}</span>` +
        `<span class="nametag cut bgm"><span>${esc(m.name)}</span></span></a>`;
    }).join('');
    html += `<div class="shelf-row">${cards}</div>`;
  }
  return html;
}

function chip(act, val, label, pressed) {
  return `<button class="chip cut" data-act="${act}" data-val="${val}" aria-pressed="${pressed}">${pressed ? icon('check') : ''}${esc(label)}</button>`;
}

function missingBody() {
  const { avail, editions } = state.filters;
  const chips = '<div class="chips">' +
    ['all', 'shops', 'retired'].map((v) => chip('filter-avail', v, STRINGS.filters[v], avail === v)).join('') +
    '<span class="chip-sep"></span>' +
    ['seasonal', 'limited'].map((v) => chip('filter-edition', v, STRINGS.filters[v], editions.has(v))).join('') +
    '</div>';
  const base = state.catalog.mugs.filter((m) => markOf(m.id) !== 'owned');
  if (!base.length) return `${chips}<p class="note cut">${esc(STRINGS.allOwned)}</p>`;
  const shown = base.filter((m) => passesFilters(m) && matchesQuery(m, state.query.missing)).sort(SORTERS[state.settings.sort]);
  const count = `<div class="count cut">${esc(STRINGS.mugCount(shown.length))}</div>`;
  if (!shown.length) return `${chips}${count}<p class="note cut">${esc(STRINGS.noMatch)}</p>`;
  const rows = shown.map((m) => {
    const wished = markOf(m.id) === 'wishlist';
    const meta = [m.year, m.series].filter((x) => x != null && x !== '').join(' · ');
    const tags = (m.retired != null ? `<span class="tag retired cut">${esc(STRINGS.retiredIn(m.retired))}</span>` : `<span class="tag cut">${esc(STRINGS.inShops)}</span>`) +
      (m.edition && m.edition !== 'regular' ? `<span class="tag cut">${esc(STRINGS.edition[m.edition] || m.edition)}</span>` : '');
    return `<div class="row cut pu"><a class="grow" href="#/mug/${encodeURIComponent(m.id)}">${mugSvg(m, { ghost: true, cls: 'mug-s' })}` +
      `<span class="txt"><span class="name">${esc(m.name)}</span>${meta ? `<span class="meta">${esc(meta)}</span>` : ''}<span>${tags}</span></span></a>` +
      `<button class="icon-btn cut bgm heart" data-act="wish" data-id="${esc(m.id)}" aria-pressed="${wished}" aria-label="${esc(wished ? STRINGS.wish.remove : STRINGS.wish.add)}">${heartButtonIcon(wished)}</button></div>`;
  }).join('');
  return `${chips}${count}<div class="list">${rows}</div>`;
}

/* ---------- screens ---------- */

function homeHash() { return `#/${state.settings.defaultView}`; }

function backButton(fallback) {
  return `<button class="icon-btn cut bgm" data-act="back" data-fallback="${esc(fallback)}" aria-label="${esc(STRINGS.back)}">${icon('back')}</button>`;
}

/** The top of a page. With a title: a paper tag hanging from the top. Sub screens get a back button beside it. */
function topbar(title, fallback, { back = true, end = '' } = {}) {
  return `<div class="topbar">${back ? backButton(fallback) : ''}${title ? `<h1 class="title-tag cut bgm">${esc(title)}</h1>` : ''}${end}</div>`;
}

function homeScreen(tab) {
  const tabLink = (t) => `<a class="tab cut" role="tab" href="#/${t}" aria-selected="${t === tab}">${esc(STRINGS.tabs[t])}</a>`;
  return `<div class="screen">${topbar(STRINGS.tabs[tab], '', { back: false })}` +
    `<label class="search cut">${icon('search')}<input id="q" type="search" autocomplete="off" placeholder="${esc(STRINGS.search.placeholder)}" aria-label="${esc(STRINGS.search.label)}" value="${esc(state.query[tab])}"></label>` +
    `<div class="tabs" role="tablist">${tabLink('shelf')}${tabLink('missing')}</div>` +
    `<div id="list">${tab === 'shelf' ? shelfBody() : missingBody()}</div></div>`;
}

function overviewScreen() {
  const s = summarize();
  const tile = (cls, big, label) => `<div class="tile cut pu ${cls}"><span class="big">${esc(big)}</span><span class="label">${esc(label)}</span></div>`;
  return `<div class="screen">${topbar(STRINGS.overview.title, '', { back: false })}<div class="tiles">` +
    tile('wide', STRINGS.overview.about(money(s.total)), STRINGS.overview.worth) +
    tile('t-owned', s.owned, STRINGS.overview.owned) +
    tile('t-copies', s.copies, STRINGS.overview.copies) +
    tile('t-wish', s.wishlist, STRINGS.overview.wishlist) +
    tile('t-missing', s.notOwned, STRINGS.overview.notOwned) +
    tile('t-catalog', s.catalog, STRINGS.overview.catalog) +
    `</div><p class="fine cut">${esc(STRINGS.overview.fromGuide(s.fromGuide, s.owned))}<br>${esc(STRINGS.overview.noValue(s.noValue))}<br>${esc(STRINGS.overview.note)}</p></div>`;
}

function kv(label, value) {
  return value == null || value === '' ? '' : `<div class="kv"><dt>${esc(label)}</dt><dd>${esc(value)}</dd></div>`;
}

function mugScreen(id) {
  const m = state.mugsById.get(id);
  if (!m) return `<div class="screen">${topbar('', homeHash())}<p class="note cut">${esc(STRINGS.notFound)}</p></div>`;
  const e = entry(id);
  const mark = e ? e.mark : null;
  const h = m.value_hint;
  let guide = '';
  if (h && Number.isFinite(h.low) && Number.isFinite(h.high) && (h.currency || CONFIG.catalogCurrency) === CONFIG.catalogCurrency) {
    guide = h.low === h.high ? STRINGS.detail.guideSingle(money(h.low)) : STRINGS.detail.guideRange(money(h.low), money(h.high));
  }
  const retired = m.retired != null;
  const sub = [m.series, m.year].filter((x) => x != null && x !== '').join(', ');
  const chips = `<span class="chip cut">${esc(STRINGS.edition[m.edition || 'regular'] || m.edition)}</span>` +
    `<span class="chip cut"${retired ? ' aria-pressed="true"' : ''}>${retired ? icon('check') : ''}${esc(retired ? STRINGS.retiredIn(m.retired) : STRINGS.inShops)}</span>`;
  const facts = kv(STRINGS.detail.guide, guide);
  const mid = hintMid(m);
  let controls = '';
  if (mark === 'owned') {
    const val = typeof e.value === 'number' ? Math.round(toDisplay(e.value)) : '';
    const ph = mid !== null ? Math.round(toDisplay(mid)) : '';
    const dup = e.duplicates || 0;
    controls += `<div class="field"><label for="val"><span class="lab">${esc(STRINGS.detail.value)}</span><span class="hint">${esc(STRINGS.detail.valueHint(state.settings.currency))}</span></label>` +
      `<span class="numw cut"><input id="val" class="num" type="number" inputmode="decimal" min="0" step="1" data-field="value" data-id="${esc(id)}" placeholder="${ph}" value="${val}"></span></div>` +
      `<div class="field"><span><span class="lab">${esc(STRINGS.detail.copies)}</span><span class="hint">${esc(STRINGS.detail.copiesHint)}</span></span>` +
      `<span class="stepper"><button class="icon-btn cut bgm" data-act="dup" data-id="${esc(id)}" data-d="-1" aria-label="${esc(STRINGS.detail.fewer)}">${icon('minus')}</button>` +
      `<output>${dup}</output><button class="icon-btn cut bgm" data-act="dup" data-id="${esc(id)}" data-d="1" aria-label="${esc(STRINGS.detail.more)}">${icon('plus')}</button></span></div>`;
  }
  if (e && e.added) controls += `<dl>${kv(STRINGS.detail.added, fmtDate(e.added))}</dl>`;
  const wished = mark === 'wishlist';
  const wishBtn = (cls = '') => `<button class="icon-btn cut bgm ${cls}" data-act="mark" data-id="${esc(id)}" data-v="wishlist" aria-pressed="${wished}" aria-label="${esc(wished ? STRINGS.wish.remove : STRINGS.wish.add)}">${heartIcon(wished)}</button>`;
  const markBtn = `<button class="btn cut" data-act="mark" data-id="${esc(id)}" data-v="owned" aria-pressed="${mark === 'owned'}">${mark === 'owned' ? icon('check') + esc(STRINGS.detail.owned) : esc(STRINGS.detail.markOwned)}</button>`;
  const steam = state.steam === id ? STEAM : '';
  return `<div class="screen">${topbar('', homeHash(), { end: wishBtn('end') })}` +
    `<div class="stage"><div class="mcard big cut"><span class="stand pu">${mugSvg(m, { cls: 'mug-xl' })}${steam}</span></div></div>` +
    `<div class="dcard cut pu"><h2 class="nm">${esc(m.name)}</h2><div class="sub">${esc(sub)}</div><div class="chiprow">${chips}</div>` +
    `<dl>${facts}</dl>${guide ? `<p class="note12">${esc(STRINGS.detail.guideNote)}</p>` : ''}${controls}` +
    `<div class="acts">${markBtn}${wishBtn()}</div></div></div>`;
}

function seg(key, options, current, disabledKeys = []) {
  return `<div class="seg" role="group">${Object.entries(options).map(([val, label]) =>
    `<button class="cut" data-act="set" data-key="${key}" data-val="${esc(val)}" aria-pressed="${current === val}"${disabledKeys.includes(val) ? ' disabled' : ''}>${current === val ? icon('check') : ''}${esc(label)}</button>`).join('')}</div>`;
}

/** A pinned sticky note (the kit note draws its own tape). The tilt is fixed per note, between -2 and 2 degrees. */
const NOTE_TILTS = [-1.6, 1.2, -0.8, 1.8, -1.9, 0.9, -1.2, 1.5];
function stickyNote({ tint, i, title, doodle, body, cls = '' }) {
  const draw = doodle ? `<img class="doodle" src="${ART}doodles/${DOODLES[doodle]}.svg" alt="" draggable="false">` : '';
  return `<section class="note-card cut pu t-${tint} ${i % 2 ? 'r' : 'l'} ${cls}" style="--tilt:${NOTE_TILTS[i % NOTE_TILTS.length]}deg">` +
    `<div class="stick-head"><h2>${esc(title)}</h2>${draw}</div>${body}</section>`;
}

function settingRow(r) {
  const head = `<span class="set-head">${icon(r.icon)}<span class="set-txt"><span class="set-title">${esc(r.title)}</span><span class="set-state">${esc(r.state)}</span></span>${r.href || r.stub ? icon('chev', 'chev') : ''}</span>`;
  if (r.href) return `<a class="set-row" href="${r.href}">${head}</a>`;
  if (r.stub) return `<button class="set-row" data-act="stub">${head}</button>`;
  return `<div class="set-row">${head}${r.note ? `<div class="set-note">${esc(r.note)}</div>` : ''}${r.control ? `<div class="set-ctl">${r.control}</div>` : ''}</div>`;
}

function sceneryState() {
  const s = state.settings;
  const one = s.scenery !== 'random' && freeScenes().find((x) => x.id === s.scenery);
  return one ? STRINGS.settings.scenery.fixed(one.title) : STRINGS.settings.scenery.random;
}

function settingsScreen() {
  const s = state.settings;
  const T = STRINGS.settings;
  const catalogDate = fmtDate(state.catalog.updated);
  /* [group, note tint, doodle, rows] */
  const groups = [
    ['look', 'lamp', 'look', [
      { icon: 'scenery', title: T.scenery.title, state: sceneryState(), href: '#/settings/scenery' },
      { icon: 'theme', title: T.theme.title, state: T.theme.state[s.theme], control: seg('theme', T.theme.options, s.theme) },
      { icon: 'motion', title: T.motion.title, state: T.motion.state[s.motion], control: seg('motion', T.motion.options, s.motion) },
      ...(state.photos.length ? [{ icon: 'picture', title: T.photos.title, state: T.photos.state[s.photos], control: seg('photos', T.photos.options, s.photos) }] : []),
    ]],
    ['collection', 'lavender', 'collection', [
      { icon: 'shelf', title: T.defaultView.title, state: T.defaultView.state[s.defaultView], control: seg('defaultView', T.defaultView.options, s.defaultView) },
      { icon: 'sort', title: T.sort.title, state: T.sort.state[s.sort], control: seg('sort', T.sort.options, s.sort) },
      { icon: 'coin', title: T.currency.title, state: T.currency.state(s.currency), note: T.currency.note, control: seg('currency', T.currency.options, s.currency) },
    ]],
    ['language', 'spruce', 'language', [
      { icon: 'language', title: T.language.title, state: T.language.state, control: seg('language', T.language.options, s.language, ['nb', 'fi', 'sv']) },
    ]],
    ['catalog', 'heart', 'catalog', [
      { icon: 'catalog', title: T.catalog.title, state: T.catalog.state(state.catalog.mugs.length, catalogDate),
        control: `<button class="btn secondary sm cut" data-act="stub">${esc(T.catalog.check)}</button>` },
    ]],
    ['backup', 'lamp', 'backup', [
      { icon: 'backup', title: T.backup.export.title, state: T.backup.export.state, stub: true },
      { icon: 'import', title: T.backup.import.title, state: T.backup.import.state, stub: true },
    ]],
    ['pictures', 'lavender', 'pictures', [
      { icon: 'picture', title: T.pictures.title, state: T.pictures.state, control: `<button class="btn secondary sm cut" data-act="stub">${esc(T.pictures.download)}</button>` },
    ]],
    ['thanks', 'heart', 'thanks', [
      { icon: 'thanks', title: T.thanks.title, state: T.thanks.state, href: '#/settings/thanks' },
    ]],
    ['about', 'spruce', 'about', [
      { icon: 'about', title: T.about.title, state: T.about.state, href: '#/settings/about' },
    ]],
  ];
  const notes = groups.map(([g, tint, doodle, rows], i) =>
    stickyNote({ tint, i, title: T.groups[g], doodle, body: rows.map(settingRow).join('') })).join('');
  return `<div class="screen">${topbar(T.title, '', { back: false })}<div class="notes">${notes}</div>` +
    `<button class="btn secondary sm cut link-btn" data-act="reset">${esc(T.reset)}</button></div>`;
}

function scenerySettingsScreen() {
  const S = STRINGS.scenery;
  const cur = state.settings.scenery;
  const pick = (val, thumb, name, meta) => `<button class="pick" data-act="set" data-key="scenery" data-val="${esc(val)}" aria-pressed="${cur === val}">` +
    `<span class="radio"></span><span class="thumb">${thumb}</span><span class="txt"><span class="name">${esc(name)}</span><span class="meta">${esc(meta)}</span></span></button>`;
  const items = [pick('random', icon('shuffle'), S.random, S.randomState)].concat(freeScenes().map((sc) =>
    pick(sc.id, `<img src="${esc(CONFIG.scenesBase + sc.header)}" alt="" loading="lazy" decoding="async">`, sc.title, S.styleName[sc.style] || sc.style)));
  const body = `<h3 class="sub-title">${esc(S.style)}</h3>${seg('styleSet', S.styleOptions, state.settings.styleSet)}` +
    `<span class="set-state">${esc(S.styleNote)}</span><h3 class="sub-title">${esc(S.scenes)}</h3>${items.join('')}`;
  return `<div class="screen">${topbar(S.title, '#/settings')}<div class="notes">` +
    `${stickyNote({ tint: 'lavender', i: 0, title: S.title, doodle: 'look', body, cls: 'wide flat' })}</div></div>`;
}

function thanksScreen() {
  const tips = `<div class="tips">${STRINGS.thanks.tips.map((t) => `<button class="btn cut" data-act="stub">${esc(t)}</button>`).join('')}</div>`;
  const body = `<div class="prose">${STRINGS.thanks.text.map((p) => `<p>${esc(p)}</p>`).join('')}</div>${tips}`;
  return `<div class="screen">${topbar(STRINGS.thanks.title, '#/settings')}<div class="notes">` +
    `${stickyNote({ tint: 'heart', i: 2, title: STRINGS.thanks.title, doodle: 'thanks', body, cls: 'wide' })}</div></div>`;
}

/** About: a note tucked in the back of the book. */
function aboutScreen() {
  const body = `<div class="prose">${STRINGS.about.text.map((p) => `<p>${esc(p)}</p>`).join('')}</div>`;
  return `<div class="screen">${topbar(STRINGS.about.title, '#/settings')}<div class="notes">` +
    `${stickyNote({ tint: 'spruce', i: 4, title: STRINGS.about.title, doodle: 'about', body, cls: 'wide' })}</div></div>`;
}

/* ---------- router and motion ---------- */

const root = () => $('#app');

/** A duration token from styles.css, in ms. */
function cssMs(name) {
  return parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name)) || 0;
}

/** Reduced motion: the prototype setting, or the system setting when the prototype follows the phone. */
function reducedMotion() {
  const m = state.settings.motion;
  return m === 'reduced' || (m === 'system' && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
}

function resolve() {
  const parts = location.hash.replace(/^#\/?/, '').split('/').map(decodeURIComponent);
  switch (parts[0]) {
    case 'shelf': return { name: 'shelf', home: true, html: () => homeScreen('shelf') };
    case 'missing': return { name: 'missing', home: true, html: () => homeScreen('missing') };
    case 'overview': return { name: 'overview', html: overviewScreen };
    case 'mug': return { name: 'mug', html: () => mugScreen(parts.slice(1).join('/')) };
    case 'settings':
      if (parts[1] === 'scenery') return { name: 'scenery', html: scenerySettingsScreen };
      if (parts[1] === 'thanks') return { name: 'thanks', html: thanksScreen };
      if (parts[1] === 'about') return { name: 'about', html: aboutScreen };
      return { name: 'settings', html: settingsScreen };
    default: return null;
  }
}

let current = '';

/** Mark the items on screen right now (and only those) to pop up, one after the other.
    The step shrinks when there are many, so the last one settles within 300 ms after the turn. */
function markPopUp(screen) {
  const box = root().getBoundingClientRect();
  const items = [...screen.querySelectorAll('.pu')].filter((el) => {
    const r = el.getBoundingClientRect();
    return r.height > 0 && r.bottom > box.top && r.top < box.bottom;
  });
  const budget = cssMs('--settle') - cssMs('--pop');
  const step = items.length > 1 ? Math.min(cssMs('--stagger'), budget / (items.length - 1)) : 0;
  screen.style.setProperty('--stagger-step', `${step}ms`);
  items.forEach((el, i) => { el.style.setProperty('--i', i); el.classList.add('pu-go'); });
}

/** Draw the current route. `keep` keeps the scroll position (a change on the same screen). */
function render(keep = false) {
  const r = resolve();
  if (!r) {
    history.replaceState(null, '', homeHash());
    return render();
  }
  const host = root();
  const old = $('.screen:not(.leaving)', host);
  const scrollTop = keep && old ? old.scrollTop : 0;
  const tpl = document.createElement('template');
  tpl.innerHTML = r.html();
  const el = tpl.content.firstElementChild;
  host.querySelectorAll('.leaving').forEach((n) => n.remove());
  const reduced = reducedMotion();
  const turning = !keep && state.rendered && !!old && !reduced;

  if (keep && old) {
    old.replaceWith(el);
  } else if (turning) {
    host.append(el);
  } else {
    if (old) old.remove();
    host.append(el);
    if (!keep && state.rendered && reduced) el.classList.add('fade-in');
  }
  el.scrollTop = scrollTop;
  if (!keep && !reduced) markPopUp(el);

  if (turning) {
    /* The old page folds away, inert: input goes to the new page at once. */
    old.classList.add('leaving');
    old.inert = true;
    old.setAttribute('aria-hidden', 'true');
    old.querySelectorAll('[id]').forEach((n) => n.removeAttribute('id'));
    el.classList.add('turning');
    old.classList.add('turn-out');
    setTimeout(() => old.remove(), cssMs('--turn') + 40);
  }
  current = r.name;
  state.rendered = true;
  syncChrome(r.name);
}

/** Navigation strip and scene wash for the current page. Top level pages show the navigation, sub screens do not.
    Settings and its sub screens put the scene under a paper wash. */
const NAV_ACTIVE = { shelf: 'shelf', missing: 'shelf', overview: 'overview', settings: 'settings' };
const WASHED = new Set(['settings', 'scenery', 'thanks', 'about']);
function syncChrome(name) {
  const active = NAV_ACTIVE[name];
  const nav = $('#nav');
  const phone = $('#phone');
  nav.hidden = !active;
  phone.dataset.nav = active ? 'on' : 'off';
  if (WASHED.has(name)) phone.dataset.wash = ''; else delete phone.dataset.wash;
  nav.querySelectorAll('a').forEach((a) => {
    if (a.dataset.nav === active) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
  });
}

function renderNav() {
  const items = [['shelf', STRINGS.nav.shelf, '#/shelf'], ['overview', STRINGS.nav.overview, '#/overview'], ['settings', STRINGS.nav.settings, '#/settings']];
  $('#nav').innerHTML = items.map(([k, label, href]) => `<a href="${href}" data-nav="${k}">${icon(k)}<span>${esc(label)}</span></a>`).join('');
}

function refreshList() {
  const tab = current;
  const list = $('#list');
  if (list) list.innerHTML = tab === 'shelf' ? shelfBody() : missingBody();
}

/** A sticky note that flips down from the top edge and peels off. `tint` is lamp, spruce, heart or lavender. */
let toastTimer = 0;
let toastOutTimer = 0;
function toast(msg, tint = 'lamp') {
  const t = $('#toast');
  t.innerHTML = `${tint === 'spruce' ? icon('check') : ''}<span>${esc(msg)}</span>`;
  t.className = `toast cut t-${tint}`;
  t.hidden = false;
  t.style.animation = 'none';
  void t.offsetWidth;
  t.style.animation = '';
  clearTimeout(toastTimer);
  clearTimeout(toastOutTimer);
  toastTimer = setTimeout(() => {
    t.classList.add('out');
    toastOutTimer = setTimeout(() => { t.hidden = true; }, cssMs('--note-out'));
  }, 1800);
}

function setSetting(key, val) {
  state.settings[key] = val;
  saveSettings();
  if (key === 'scenery' || key === 'styleSet') refreshScene();
  render(true);
}

function resetPrototype() {
  if (!window.confirm(STRINGS.settings.resetConfirm)) return;
  store.remove(CONFIG.keys.settings);
  store.remove(CONFIG.keys.collection);
  store.remove(CONFIG.keys.lastScene);
  state.settings = { ...CONFIG.defaults };
  state.query = { shelf: '', missing: '' };
  state.filters = { avail: 'all', editions: new Set() };
  seedCollection();
  applySettings();
  state.scene = null;
  refreshScene();
  render(true);
}

function onClick(e) {
  const el = e.target.closest('[data-act]');
  if (!el) return;
  const d = el.dataset;
  switch (d.act) {
    case 'back':
      if (state.navigated) history.back(); else location.hash = d.fallback;
      break;
    case 'stub': toast(STRINGS.comingLater); break;
    case 'set': setSetting(d.key, d.val); break;
    case 'filter-avail': state.filters.avail = d.val; refreshList(); break;
    case 'filter-edition':
      if (state.filters.editions.has(d.val)) state.filters.editions.delete(d.val); else state.filters.editions.add(d.val);
      refreshList();
      break;
    case 'wish': {
      const now = markOf(d.id) === 'wishlist' ? null : 'wishlist';
      setMark(d.id, now);
      refreshList();
      const btn = $(`[data-act="wish"][data-id="${CSS.escape(d.id)}"]`);
      if (btn) btn.classList.add('pop');
      if (now) toast(STRINGS.toast.wishlist, 'heart');
      break;
    }
    case 'mark': {
      const next = markOf(d.id) === d.v ? null : d.v;
      setMark(d.id, next);
      state.steam = next === 'owned' ? d.id : null;
      render(true);
      state.steam = null;
      const stand = $('.stand');
      if (stand) stand.classList.add('hop');
      if (next === 'owned') toast(STRINGS.toast.owned, 'spruce');
      else if (next === 'wishlist') toast(STRINGS.toast.wishlist, 'heart');
      break;
    }
    case 'dup': {
      const en = entry(d.id);
      if (en) {
        en.duplicates = Math.max(0, Math.min(99, (en.duplicates || 0) + Number(d.d)));
        saveCollection();
        render(true);
      }
      break;
    }
    case 'reset': resetPrototype(); break;
    default: break;
  }
}

function onInput(e) {
  if (e.target.id === 'q') {
    state.query[current] = e.target.value;
    refreshList();
  }
}

function onChange(e) {
  const f = e.target.dataset && e.target.dataset.field;
  if (f !== 'value') return;
  const en = entry(e.target.dataset.id);
  if (!en) return;
  const raw = e.target.value.trim();
  if (raw === '') {
    delete en.value;
  } else {
    const n = Number(raw);
    if (!Number.isFinite(n) || n < 0) return;
    en.value = Math.round(fromDisplay(n) * 100) / 100;
  }
  saveCollection();
  render(true);
}

/* ---------- start ---------- */

async function loadJson(url) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: ${res.status}`);
  return res.json();
}

async function init() {
  state.settings = { ...CONFIG.defaults, ...store.get(CONFIG.keys.settings, {}) };
  applySettings();
  const host = root();
  host.addEventListener('click', onClick);
  host.addEventListener('input', onInput);
  host.addEventListener('change', onChange);
  // A missing or broken picture falls back to the flat colour behind it
  $('#phone').addEventListener('error', (e) => { if (e.target.tagName === 'IMG') e.target.classList.add('broken'); }, true);

  try {
    const [catalog, scenes] = await Promise.all([loadJson(CONFIG.catalogUrl), loadJson(CONFIG.scenesIndex).catch(() => []), loadPhotos().catch(() => {})]);
    state.catalog = catalog;
    state.scenes = Array.isArray(scenes) ? scenes : [];
  } catch (err) {
    host.innerHTML = `<div class="screen"><p class="note">${esc(STRINGS.loadError)}</p></div>`;
    return;
  }
  state.catalog.mugs.forEach((m, i) => { state.mugsById.set(m.id, m); state.catalogIdx.set(m.id, i); });
  [...new Set(state.catalog.mugs.map((m) => m.series).filter(Boolean))].sort().forEach((s, i) => state.seriesIdx.set(s, (i % 5) + 1));

  const saved = store.get(CONFIG.keys.collection, null);
  if (saved && saved.entries) state.collection = saved; else seedCollection();

  state.scene = pickScene(store.get(CONFIG.keys.lastScene, null));
  if (state.scene) store.set(CONFIG.keys.lastScene, state.scene.id);
  renderScene();
  renderNav();
  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applySettings);

  window.addEventListener('hashchange', () => { state.navigated = true; render(); });
  if (!location.hash || location.hash === '#') history.replaceState(null, '', homeHash());
  render();
}

init();
