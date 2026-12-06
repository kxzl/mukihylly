'use strict';

/* Mukihylly menu prototype. Plain JS, no build step.
   All user-visible text is in STRINGS (mirrors lib/strings.dart): numbers and plurals go through functions. */
const STRINGS = {
  appName: 'Mukihylly',
  comingLater: 'Coming later',
  loadError: 'Could not load the prototype data. Serve the repo root with "python3 -m http.server" and open /prototype/menu/.',
  notFound: 'That mug is not in the catalog.',
  back: 'Back',
  nav: { overview: 'Overview', settings: 'Settings' },
  tabs: { shelf: 'Shelf', missing: 'Not yet owned' },
  search: { placeholder: 'Search by name', label: 'Search mugs' },
  emptyShelf: {
    title: 'Your shelf is empty',
    text: 'Mugs you own will stand here. Find your first one in the Not yet owned tab.',
    button: 'Browse mugs',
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

/* Icons: inline SVG, 24 x 24, stroke follows the text colour */
const ICONS = {
  back: '<path d="M15 5l-7 7 7 7"/>',
  overview: '<path d="M5 20V10M12 20V4M19 20v-7"/>',
  settings: '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
  search: '<circle cx="11" cy="11" r="6"/><path d="M20 20l-4.5-4.5"/>',
  heart: '<path d="M12 20s-7-4.5-7-10a4 4 0 0 1 7-2.5A4 4 0 0 1 19 10c0 5.5-7 10-7 10z"/>',
  chev: '<path d="M9 5l7 7-7 7"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  scenery: '<path d="M3 19l6-9 4 6 3-4 5 7z"/><circle cx="17" cy="6" r="2"/>',
  shuffle: '<path d="M4 7h4l8 10h4M4 17h4l2-2.5M14 9.5L16 7h4M18 5l2 2-2 2M18 15l2 2-2 2"/>',
  theme: '<circle cx="12" cy="12" r="8"/><path d="M12 4a8 8 0 0 1 0 16z" fill="currentColor"/>',
  motion: '<path d="M3 12c3-6 6-6 9 0s6 6 9 0"/>',
  view: '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
  sort: '<path d="M4 7h16M4 12h11M4 17h6"/>',
  coin: '<circle cx="12" cy="12" r="8"/><path d="M14.5 9.5c-.5-1-1.5-1.5-2.5-1.5-1.5 0-2.5.8-2.5 2s1 1.7 2.5 2 2.5.8 2.5 2-1 2-2.5 2c-1 0-2-.5-2.5-1.5M12 6.5V8m0 8v1.5"/>',
  language: '<circle cx="12" cy="12" r="8"/><path d="M4 12h16M12 4c3 3 3 13 0 16M12 4c-3 3-3 13 0 16"/>',
  catalog: '<path d="M5 5a2 2 0 0 1 2-2h12v16H7a2 2 0 0 0-2 2z"/><path d="M5 19V5"/>',
  export: '<path d="M12 16V4M7 9l5-5 5 5M5 20h14"/>',
  import: '<path d="M12 4v12M7 11l5 5 5-5M5 20h14"/>',
  picture: '<rect x="3" y="5" width="18" height="14" rx="3"/><circle cx="9" cy="10" r="1.5"/><path d="M4 18l5-5 4 4 3-3 4 4"/>',
  info: '<circle cx="12" cy="12" r="8"/><path d="M12 11v5M12 8v.5"/>',
};

function icon(name, extra = '') {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" ${extra}>${ICONS[name]}</svg>`;
}

function heartIcon(filled) {
  return `<svg viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS.heart}</svg>`;
}

/* One small motif per series, drawn on the mug body */
const MOTIFS = [
  '<circle class="mark" cx="37" cy="47" r="8"/>',
  '<path class="wave" d="M25 47q3-6 6 0t6 0t6 0t6 0"/>',
  '<path class="mark" d="M37 38l9 16h-18z"/>',
  '<path class="mark" d="M37 36l9 11-9 11-9-11z"/>',
  '<circle class="mark" cx="30" cy="47" r="4"/><circle class="mark" cx="44" cy="47" r="4"/>',
];

const SHELF_ART = '<svg viewBox="0 0 140 90" aria-hidden="true"><rect x="8" y="64" width="124" height="12" rx="5" style="fill:var(--board)"/><rect x="8" y="72" width="124" height="6" rx="3" style="fill:var(--board-edge)"/><rect x="30" y="36" width="26" height="28" rx="7" style="fill:var(--surface-2)"/><path d="M56 42h4a6 6 0 0 1 0 14h-4" style="fill:none;stroke:var(--surface-2);stroke-width:5;stroke-linecap:round"/><rect x="82" y="26" width="26" height="38" rx="7" style="fill:var(--surface-2)"/><path d="M108 34h4a6 6 0 0 1 0 14h-4" style="fill:none;stroke:var(--surface-2);stroke-width:5;stroke-linecap:round"/></svg>';

/* ---------- state ---------- */

const state = {
  catalog: null,
  mugsById: new Map(),
  seriesIdx: new Map(),
  scenes: [],
  scene: null,
  settings: { ...CONFIG.defaults },
  collection: { version: 1, entries: {} },
  query: { shelf: '', missing: '' },
  filters: { avail: 'all', editions: new Set() },
  rendered: false,
  navigated: false,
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

function applySettings() {
  const root = document.documentElement;
  root.dataset.theme = state.settings.theme;
  root.dataset.motion = state.settings.motion;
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
  }
}

function sceneArt(scene) {
  return scene ? `<img src="${esc(CONFIG.scenesBase + scene.header)}" alt="" decoding="async">` : '';
}

/* ---------- drawing ---------- */

function mugSvg(m, { ghost = false, cls = '' } = {}) {
  const i = state.seriesIdx.get(m.series) || 0;
  const color = i ? `var(--series-${i})` : 'var(--rock)';
  return `<svg class="mug ${ghost ? 'ghost ' : ''}${cls}" viewBox="0 0 80 80" style="--mug:${color}" aria-hidden="true">` +
    '<path class="handle" d="M58 26h5a9 9 0 0 1 0 22h-5"/>' +
    '<rect class="body" x="14" y="14" width="46" height="52" rx="10"/>' +
    '<rect class="mark" x="14" y="22" width="46" height="5"/>' +
    `${MOTIFS[(i || 1) - 1]}</svg>`;
}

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
    return `<div class="empty">${SHELF_ART}<h2>${esc(STRINGS.emptyShelf.title)}</h2><p>${esc(STRINGS.emptyShelf.text)}</p>` +
      `<a class="btn" href="#/missing">${esc(STRINGS.emptyShelf.button)}</a></div>`;
  }
  const shown = all.filter((m) => matchesQuery(m, q)).sort(SORTERS[state.settings.sort]);
  if (!shown.length) return `<p class="note">${esc(STRINGS.noMatch)}</p>`;
  let html = '';
  for (let i = 0; i < shown.length; i += 3) {
    const cards = shown.slice(i, i + 3).map((m) => {
      const n = 1 + ((entry(m.id) || {}).duplicates || 0);
      return `<a class="mug-card" href="#/mug/${encodeURIComponent(m.id)}">${n > 1 ? `<span class="badge">${esc(STRINGS.copiesBadge(n))}</span>` : ''}` +
        `${mugSvg(m)}<span class="name">${esc(m.name)}</span></a>`;
    }).join('');
    html += `<div class="shelf-row">${cards}</div><div class="board"></div>`;
  }
  return html;
}

function chip(act, val, label, pressed) {
  return `<button class="chip" data-act="${act}" data-val="${val}" aria-pressed="${pressed}">${esc(label)}</button>`;
}

function missingBody() {
  const { avail, editions } = state.filters;
  const chips = '<div class="chips">' +
    ['all', 'shops', 'retired'].map((v) => chip('filter-avail', v, STRINGS.filters[v], avail === v)).join('') +
    '<span class="chip-sep"></span>' +
    ['seasonal', 'limited'].map((v) => chip('filter-edition', v, STRINGS.filters[v], editions.has(v))).join('') +
    '</div>';
  const base = state.catalog.mugs.filter((m) => markOf(m.id) !== 'owned');
  if (!base.length) return `${chips}<p class="note">${esc(STRINGS.allOwned)}</p>`;
  const shown = base.filter((m) => passesFilters(m) && matchesQuery(m, state.query.missing)).sort(SORTERS[state.settings.sort]);
  const count = `<div class="count">${esc(STRINGS.mugCount(shown.length))}</div>`;
  if (!shown.length) return `${chips}${count}<p class="note">${esc(STRINGS.noMatch)}</p>`;
  const rows = shown.map((m) => {
    const wished = markOf(m.id) === 'wishlist';
    const meta = [m.year, m.series].filter((x) => x != null && x !== '').join(' · ');
    const tags = (m.retired != null ? `<span class="tag retired">${esc(STRINGS.retiredIn(m.retired))}</span>` : `<span class="tag shops">${esc(STRINGS.inShops)}</span>`) +
      (m.edition && m.edition !== 'regular' ? `<span class="tag">${esc(STRINGS.edition[m.edition] || m.edition)}</span>` : '');
    return `<div class="row"><a class="grow" href="#/mug/${encodeURIComponent(m.id)}">${mugSvg(m, { ghost: true, cls: 'mug-s' })}` +
      `<span class="txt"><span class="name">${esc(m.name)}</span>${meta ? `<span class="meta">${esc(meta)}</span>` : ''}<span>${tags}</span></span></a>` +
      `<button class="icon-btn heart" data-act="wish" data-id="${esc(m.id)}" aria-pressed="${wished}" aria-label="${esc(wished ? STRINGS.wish.remove : STRINGS.wish.add)}">${heartIcon(wished)}</button></div>`;
  }).join('');
  return `${chips}${count}<div class="list">${rows}</div>`;
}

/* ---------- screens ---------- */

function homeHash() { return `#/${state.settings.defaultView}`; }

function backButton(fallback) {
  return `<button class="icon-btn" data-act="back" data-fallback="${esc(fallback)}" aria-label="${esc(STRINGS.back)}">${icon('back')}</button>`;
}

function topbar(title, fallback) {
  return `<div class="topbar">${backButton(fallback)}<h1>${esc(title)}</h1></div>`;
}

function homeScreen(tab) {
  const tabLink = (t) => `<a class="tab" role="tab" href="#/${t}" aria-selected="${t === tab}">${esc(STRINGS.tabs[t])}</a>`;
  return `<div class="screen"><div class="scene">${sceneArt(state.scene)}` +
    `<div class="appbar"><span class="title">${esc(STRINGS.appName)}</span>` +
    `<a class="icon-btn" href="#/overview" aria-label="${esc(STRINGS.nav.overview)}">${icon('overview')}</a>` +
    `<a class="icon-btn" href="#/settings" aria-label="${esc(STRINGS.nav.settings)}">${icon('settings')}</a></div></div>` +
    `<div class="lip"></div><div class="tabs" role="tablist">${tabLink('shelf')}${tabLink('missing')}</div>` +
    `<label class="search">${icon('search')}<input id="q" type="search" autocomplete="off" placeholder="${esc(STRINGS.search.placeholder)}" aria-label="${esc(STRINGS.search.label)}" value="${esc(state.query[tab])}"></label>` +
    `<div id="list">${tab === 'shelf' ? shelfBody() : missingBody()}</div></div>`;
}

function overviewScreen() {
  const s = summarize();
  const tile = (cls, big, label) => `<div class="tile ${cls}"><span class="big">${esc(big)}</span><span class="label">${esc(label)}</span></div>`;
  return `<div class="screen">${topbar(STRINGS.overview.title, homeHash())}<div class="tiles">` +
    tile('wide', STRINGS.overview.about(money(s.total)), STRINGS.overview.worth) +
    tile('t-sea', s.owned, STRINGS.overview.owned) +
    tile('t-sand', s.copies, STRINGS.overview.copies) +
    tile('t-rose', s.wishlist, STRINGS.overview.wishlist) +
    tile('t-moss', s.notOwned, STRINGS.overview.notOwned) +
    tile('t-sun span', s.catalog, STRINGS.overview.catalog) +
    `</div><p class="fine">${esc(STRINGS.overview.fromGuide(s.fromGuide, s.owned))}<br>${esc(STRINGS.overview.noValue(s.noValue))}<br>${esc(STRINGS.overview.note)}</p></div>`;
}

function kv(label, value) {
  return value == null || value === '' ? '' : `<div class="kv"><dt>${esc(label)}</dt><dd>${esc(value)}</dd></div>`;
}

function mugScreen(id) {
  const m = state.mugsById.get(id);
  if (!m) return `<div class="screen">${topbar(STRINGS.detail.title, homeHash())}<p class="note">${esc(STRINGS.notFound)}</p></div>`;
  const e = entry(id);
  const mark = e ? e.mark : null;
  const h = m.value_hint;
  let guide = '';
  if (h && Number.isFinite(h.low) && Number.isFinite(h.high) && (h.currency || CONFIG.catalogCurrency) === CONFIG.catalogCurrency) {
    guide = h.low === h.high ? STRINGS.detail.guideSingle(money(h.low)) : STRINGS.detail.guideRange(money(h.low), money(h.high));
  }
  const status = m.retired != null ? STRINGS.retiredIn(m.retired) : STRINGS.inShops;
  const facts = kv(STRINGS.detail.year, m.year) + kv(STRINGS.detail.series, m.series) +
    kv(STRINGS.detail.edition, m.edition ? STRINGS.edition[m.edition] || m.edition : '') + kv(STRINGS.detail.status, status) + kv(STRINGS.detail.guide, guide);
  const mid = hintMid(m);
  let controls = `<div class="seg mark-seg" role="group" aria-label="${esc(STRINGS.detail.mark)}">` +
    `<button data-act="mark" data-id="${esc(id)}" data-v="owned" aria-pressed="${mark === 'owned'}">${esc(STRINGS.detail.owned)}</button>` +
    `<button data-act="mark" data-id="${esc(id)}" data-v="wishlist" aria-pressed="${mark === 'wishlist'}">${esc(STRINGS.detail.wishlist)}</button></div>`;
  if (mark === 'owned') {
    const val = typeof e.value === 'number' ? Math.round(toDisplay(e.value)) : '';
    const ph = mid !== null ? Math.round(toDisplay(mid)) : '';
    const dup = e.duplicates || 0;
    controls += `<div class="field"><label for="val"><span class="lab">${esc(STRINGS.detail.value)}</span><span class="hint">${esc(STRINGS.detail.valueHint(state.settings.currency))}</span></label>` +
      `<input id="val" class="num" type="number" inputmode="decimal" min="0" step="1" data-field="value" data-id="${esc(id)}" placeholder="${ph}" value="${val}"></div>` +
      `<div class="field"><span><span class="lab">${esc(STRINGS.detail.copies)}</span><span class="hint">${esc(STRINGS.detail.copiesHint)}</span></span>` +
      `<span class="stepper"><button data-act="dup" data-id="${esc(id)}" data-d="-1" aria-label="${esc(STRINGS.detail.fewer)}">${icon('minus')}</button>` +
      `<output>${dup}</output><button data-act="dup" data-id="${esc(id)}" data-d="1" aria-label="${esc(STRINGS.detail.more)}">${icon('plus')}</button></span></div>`;
  }
  if (e && e.added) controls = `${controls}<dl>${kv(STRINGS.detail.added, fmtDate(e.added))}</dl>`;
  const tail = guide ? `<p class="fine">${esc(STRINGS.detail.guideNote)}</p>` : '';
  return `<div class="screen">${topbar(STRINGS.detail.title, homeHash())}<div class="frame">${mugSvg(m, { cls: 'mug-xl' })}</div>` +
    `<div class="detail-head"><h2>${esc(m.name)}</h2></div><dl class="panel">${facts}</dl>` +
    `<div class="panel controls">${controls}</div>${tail}</div>`;
}

function seg(key, options, current, disabledKeys = []) {
  return `<div class="seg" role="group">${Object.entries(options).map(([val, label]) =>
    `<button data-act="set" data-key="${key}" data-val="${esc(val)}" aria-pressed="${current === val}"${disabledKeys.includes(val) ? ' disabled' : ''}>${esc(label)}</button>`).join('')}</div>`;
}

function settingRow(r) {
  const head = `<span class="set-head"><span class="set-ico">${icon(r.icon)}</span><span class="set-txt"><span class="set-title">${esc(r.title)}</span><span class="set-state">${esc(r.state)}</span></span>${r.href || r.stub ? icon('chev', 'class="chev"') : ''}</span>`;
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
  const groups = [
    ['look', [
      { icon: 'scenery', title: T.scenery.title, state: sceneryState(), href: '#/settings/scenery' },
      { icon: 'theme', title: T.theme.title, state: T.theme.state[s.theme], control: seg('theme', T.theme.options, s.theme) },
      { icon: 'motion', title: T.motion.title, state: T.motion.state[s.motion], control: seg('motion', T.motion.options, s.motion) },
    ]],
    ['collection', [
      { icon: 'view', title: T.defaultView.title, state: T.defaultView.state[s.defaultView], control: seg('defaultView', T.defaultView.options, s.defaultView) },
      { icon: 'sort', title: T.sort.title, state: T.sort.state[s.sort], control: seg('sort', T.sort.options, s.sort) },
      { icon: 'coin', title: T.currency.title, state: T.currency.state(s.currency), note: T.currency.note, control: seg('currency', T.currency.options, s.currency) },
    ]],
    ['language', [
      { icon: 'language', title: T.language.title, state: T.language.state, control: seg('language', T.language.options, s.language, ['nb', 'fi', 'sv']) },
    ]],
    ['catalog', [
      { icon: 'catalog', title: T.catalog.title, state: T.catalog.state(state.catalog.mugs.length, catalogDate),
        control: `<button class="btn secondary" data-act="stub">${esc(T.catalog.check)}</button>` },
    ]],
    ['backup', [
      { icon: 'export', title: T.backup.export.title, state: T.backup.export.state, stub: true },
      { icon: 'import', title: T.backup.import.title, state: T.backup.import.state, stub: true },
    ]],
    ['pictures', [
      { icon: 'picture', title: T.pictures.title, state: T.pictures.state, control: `<button class="btn secondary" data-act="stub">${esc(T.pictures.download)}</button>` },
    ]],
    ['thanks', [
      { icon: 'heart', title: T.thanks.title, state: T.thanks.state, href: '#/settings/thanks' },
    ]],
    ['about', [
      { icon: 'info', title: T.about.title, state: T.about.state, href: '#/settings/about' },
    ]],
  ];
  const body = groups.filter(([, rows]) => rows.length).map(([g, rows]) =>
    `<h2 class="group-title">${esc(T.groups[g])}</h2><div class="group g-${g}">${rows.map(settingRow).join('')}</div>`).join('');
  return `<div class="screen">${topbar(T.title, homeHash())}${body}<button class="link-btn" data-act="reset">${esc(T.reset)}</button></div>`;
}

function scenerySettingsScreen() {
  const S = STRINGS.scenery;
  const cur = state.settings.scenery;
  const pick = (val, thumb, name, meta) => `<button class="pick" data-act="set" data-key="scenery" data-val="${esc(val)}" aria-pressed="${cur === val}">` +
    `<span class="radio"></span><span class="thumb">${thumb}</span><span class="txt"><span class="name">${esc(name)}</span><span class="meta">${esc(meta)}</span></span></button>`;
  const items = [pick('random', icon('shuffle'), S.random, S.randomState)].concat(freeScenes().map((sc) =>
    pick(sc.id, `<img src="${esc(CONFIG.scenesBase + sc.header)}" alt="" loading="lazy" decoding="async">`, sc.title, S.styleName[sc.style] || sc.style)));
  return `<div class="screen">${topbar(S.title, '#/settings')}<h2 class="stack-title">${esc(S.style)}</h2>` +
    `<div class="stack">${seg('styleSet', S.styleOptions, state.settings.styleSet)}<span class="set-state">${esc(S.styleNote)}</span></div>` +
    `<h2 class="stack-title">${esc(S.scenes)}</h2><div class="stack">${items.join('')}</div></div>`;
}

function textScreen(title, paragraphs, extra = '') {
  return `<div class="screen">${topbar(title, '#/settings')}<div class="prose">${paragraphs.map((p) => `<p>${esc(p)}</p>`).join('')}</div>${extra}</div>`;
}

function thanksScreen() {
  const tips = `<div class="tips">${STRINGS.thanks.tips.map((t) => `<button class="btn" data-act="stub">${esc(t)}</button>`).join('')}</div>`;
  return textScreen(STRINGS.thanks.title, STRINGS.thanks.text, tips);
}

/* ---------- router ---------- */

const root = () => $('#app');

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
      if (parts[1] === 'about') return { name: 'about', html: () => textScreen(STRINGS.about.title, STRINGS.about.text) };
      return { name: 'settings', html: settingsScreen };
    default: return null;
  }
}

let current = '';

/** Draw the current route. `keep` keeps the scroll position (a change on the same screen). */
function render(keep = false) {
  const r = resolve();
  if (!r) {
    history.replaceState(null, '', homeHash());
    return render();
  }
  const host = root();
  const old = $('.screen', host);
  const top = keep && old ? old.scrollTop : 0;
  host.innerHTML = r.html();
  const el = $('.screen', host);
  el.scrollTop = top;
  if (!keep && state.rendered && !r.home) el.classList.add('enter-push');
  else if (!keep && state.rendered && r.home && !String(current).match(/^(shelf|missing)$/)) el.classList.add('enter-fade');
  current = r.name;
  state.rendered = true;
}

function refreshList() {
  const tab = current;
  const list = $('#list');
  if (list) list.innerHTML = tab === 'shelf' ? shelfBody() : missingBody();
}

let toastTimer = 0;
function toast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.hidden = false;
  t.style.animation = 'none';
  void t.offsetWidth;
  t.style.animation = '';
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { t.hidden = true; }, 1800);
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
      setMark(d.id, markOf(d.id) === 'wishlist' ? null : 'wishlist');
      refreshList();
      const btn = $(`[data-act="wish"][data-id="${CSS.escape(d.id)}"]`);
      if (btn) btn.classList.add('pop');
      break;
    }
    case 'mark':
      setMark(d.id, markOf(d.id) === d.v ? null : d.v);
      render(true);
      break;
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
  host.addEventListener('error', (e) => { if (e.target.tagName === 'IMG') e.target.classList.add('broken'); }, true);

  try {
    const [catalog, scenes] = await Promise.all([loadJson(CONFIG.catalogUrl), loadJson(CONFIG.scenesIndex).catch(() => [])]);
    state.catalog = catalog;
    state.scenes = Array.isArray(scenes) ? scenes : [];
  } catch (err) {
    host.innerHTML = `<div class="screen"><p class="note">${esc(STRINGS.loadError)}</p></div>`;
    return;
  }
  state.catalog.mugs.forEach((m) => state.mugsById.set(m.id, m));
  [...new Set(state.catalog.mugs.map((m) => m.series).filter(Boolean))].sort().forEach((s, i) => state.seriesIdx.set(s, (i % 5) + 1));

  const saved = store.get(CONFIG.keys.collection, null);
  if (saved && saved.entries) state.collection = saved; else seedCollection();

  state.scene = pickScene(store.get(CONFIG.keys.lastScene, null));
  if (state.scene) store.set(CONFIG.keys.lastScene, state.scene.id);

  window.addEventListener('hashchange', () => { state.navigated = true; render(); });
  if (!location.hash || location.hash === '#') history.replaceState(null, '', homeHash());
  render();
}

init();
