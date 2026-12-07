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

/* Icons: our own pencil-line set, inline SVG, 24 x 24. Rounded caps, 2 px stroke, paths a little off true like a
   hand drawn line. Colour follows the text colour. */
const num = (x) => Math.round(x * 100) / 100;

/** A slightly uneven circle, as a path. `cls` goes on the path. */
function ring(cx, cy, r, cls = '') {
  const k = r * 0.56;
  const w = r * 0.07;
  const p = (x, y) => `${num(x)} ${num(y)}`;
  return `<path${cls ? ` class="${cls}"` : ''} d="M${p(cx - w, cy - r)} C${p(cx + k, cy - r - w)} ${p(cx + r + w, cy - k)} ${p(cx + r, cy + w)} ` +
    `C${p(cx + r - w, cy + k)} ${p(cx + k, cy + r + w)} ${p(cx + w, cy + r)} C${p(cx - k, cy + r - w)} ${p(cx - r - w, cy + k)} ${p(cx - r, cy - w)} ` +
    `C${p(cx - r + w, cy - k)} ${p(cx - k, cy - r + w)} ${p(cx - w, cy - r)}z"/>`;
}

const ICONS = {
  back: '<path d="M15.2 4.8C13 7.4 10.2 9.6 7.8 12.1c2.6 2.3 5.1 4.5 7.6 7.2"/>',
  chev: '<path d="M8.8 4.9c2.2 2.6 4.9 4.8 7.4 7.1-2.6 2.3-5.1 4.7-7.6 7.2"/>',
  overview: '<path d="M5.3 19.6L5.1 10.2M12.2 19.7L11.9 4.3M18.9 19.5l.3-6.7"/>',
  settings: `<path d="M4 7.2c3-.4 6 .1 9-.2M17.5 7.1l2.7-.2M3.9 17.1l2.1.2M10.6 16.9c3.2.3 6.4-.1 9.5.2"/>${ring(15.3, 7.1, 2.1)}${ring(8.3, 17.1, 2.1)}`,
  search: `${ring(10.8, 10.8, 6)}<path d="M15.3 15.4L20 20.2"/>`,
  heart: '<path d="M12 19.8C8 17 4.6 14 4.5 10.4 4.4 7.8 6.3 6.2 8.3 6.3c1.7.1 3.1 1.2 3.7 2.6.7-1.5 2.1-2.6 3.8-2.6 2.1 0 3.8 1.7 3.7 4.2-.2 3.5-3.6 6.5-7.5 9.3z"/>',
  star: '<path d="M12 3.8l2.2 5.4 5.7.4-4.4 3.7 1.4 5.7-4.9-3.1-4.9 3.2 1.4-5.7L4 9.7l5.8-.4z"/>',
  plus: '<path d="M12 5.2l-.2 13.7M5.1 12.1l13.8-.2"/>',
  minus: '<path d="M5.2 12.2c3.8-.4 9.8.1 13.6-.3"/>',
  scenery: `<path d="M3.4 19.2L9.3 9.6 13 15.2l2.6-3.6 5 7.8z"/>${ring(17.6, 6, 1.9)}`,
  shuffle: '<path d="M4 7.2c3-.2 5 .2 7 2.2l3.6 5.2c1.6 1.7 3.4 2.4 5.4 2.3M4 16.9c2.6.1 4.4-.5 6-2.1M14.2 9.2c1.4-1.4 3.2-2.2 5.8-2.1M17.6 4.6l2.7 2.5-2.6 2.5M17.6 14.5l2.7 2.5-2.7 2.4"/>',
  theme: `${ring(12, 12, 7.6)}<path d="M12 4.4c4.2.1 7.6 3.4 7.6 7.6 0 4.2-3.4 7.5-7.6 7.6z" fill="currentColor"/>`,
  motion: '<path d="M3.2 12.3C5.5 7.4 8.4 7.3 10.9 11.9c2.5 4.7 5.5 4.5 9.9-.2"/>',
  shelf: '<path d="M3.6 17.6l16.8-.2M5 17.6V20M19 17.5v2.4M7.4 8.4l.3 6.4c.1 1.2.9 2.6 2.3 2.6h2.4c1.4 0 2.2-1.4 2.3-2.6l.2-6.4zM14.8 9.8c2.6-.4 3.2 2.8-.1 3.4"/>',
  sort: '<path d="M4.2 7.1l15.6-.2M4.1 12.2l10.8-.3M4.3 17.2l5.5-.2"/>',
  coin: `${ring(12, 12, 8)}<path d="M14.4 9.6C13.9 8.7 13 8.3 12 8.3c-1.4 0-2.3.7-2.3 1.8 0 1.3 1.3 1.6 2.3 1.9 1.2.3 2.4.7 2.4 2 0 1.1-1 1.8-2.4 1.8-1.1 0-2-.5-2.5-1.4M12 6.2v2M12 15.8v2"/>`,
  language: `${ring(12, 12, 8)}<path d="M4.2 12.1c4.8-.5 10.8.2 15.6-.2M12 4.1c2.6 2.9 2.8 12.7 0 15.8M12 4c-2.6 3.2-2.7 12.6.1 16"/>`,
  catalog: '<path d="M5.3 5.4c0-1.2.8-1.9 2-1.8l11.4.1-.1 13.2-11.3.2c-1.2 0-2 .8-2 2zM5.4 19.2l13.2.2.1-2.5"/>',
  backup: '<path d="M5 12.4l.3 7.2 13.5-.1.2-7.3M12 15l.1-10.8M7.9 8.2L12 4l4.2 4.1"/>',
  import: '<path d="M5 12.4l.3 7.2 13.5-.1.2-7.3M12 3.9l.1 10.9M7.9 11l4.1 4 4.1-4"/>',
  picture: `<path d="M4.6 6.6C4.6 5.6 5.4 5 6.4 5l11.2.1c1.1 0 1.8.7 1.8 1.8l-.1 10.2c0 1.1-.7 1.8-1.8 1.8L6.5 19c-1.1 0-1.9-.7-1.8-1.8z"/>${ring(9.3, 10, 1.5)}<path d="M5 17.5l4.4-4.1 3.2 3 2.4-2.2 4 3.4"/>`,
  thanks: '<path d="M5 10.2l14-.1v9.5l-13.9.1zM4.3 7.2l15.5-.1-.1 3.1-15.3.1zM12 7.1v12.5M12 7C10.4 3.6 7.2 4.4 8.2 6.3c.5.9 2.3.9 3.8.7 1.5.2 3.4.2 3.9-.7.9-1.9-2.3-2.7-3.9.7z"/>',
  about: `${ring(12, 12, 8.2)}<path d="M12 11v5.2M12 7.8l.05.5"/>`,
};

function icon(name, cls = '') {
  return `<svg class="ico ${cls}" viewBox="0 0 24 24" aria-hidden="true">${ICONS[name]}</svg>`;
}

function heartIcon(filled) {
  return `<svg class="ico" viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" aria-hidden="true">${ICONS.heart}</svg>`;
}

/** The heart with tiny stars around it. The stars only play when the button gets the .pop class. */
const STAR_SPOTS = [[8, 12], [36, 9], [39, 34], [5, 35]];
function heartButtonIcon(filled) {
  const stars = STAR_SPOTS.map(([x, y]) => `<path class="s" d="M${x} ${y - 4}L${x + 1.2} ${y - 1.2} ${x + 4} ${y} ${x + 1.2} ${y + 1.2} ${x} ${y + 4} ${x - 1.2} ${y + 1.2} ${x - 4} ${y} ${x - 1.2} ${y - 1.2}z"/>`).join('');
  return `<span class="heart-ico">${heartIcon(filled)}<svg class="stars" viewBox="0 0 44 44" aria-hidden="true">${stars}</svg></span>`;
}

/* Tiny doodles for the settings notes, 44 x 34, pencil with one coloured fill */
const DOODLES = {
  look: `<path d="M3 29L15 11l7 10 5-6 14 14z"/><path d="M12.4 15L15 11l2.6 4-2-.9-1.6 1.4z"/>${ring(34, 8, 4, 'f-lamp')}`,
  collection: '<path d="M3.6 29.4l36.8-.6"/><path class="f-cottage" d="M12 12l.6 13c.1 2 1.4 3 3.4 3h6c2 0 3.3-1 3.4-3L26 12z"/><path d="M26 15c5-1 6 7-.4 7.4M16 8c-2-3 2-4 0-7"/>',
  language: '<path d="M5 6l19-.2c2 0 3 1.2 3 3.2v6c0 2-1 3-3 3l-12 .2-5 4.8.4-5c-1.8-.2-2.8-1.2-2.8-3z"/><path class="f-lavender" d="M20 22l14-.2c2 0 3.4 1.2 3.4 3.2v4c0 1.6-1.3 2.8-2.9 2.8L32 32l-2-2.200"/><path d="M11 11.4h.1M16 11.4h.1M21 11.4h.1"/>',
  catalog: '<path d="M5 28l33 .2-.2-5.2-32.600-.2z"/><path class="f-lamp" d="M8 22.600l28-.2-.2-5-27.600.1z"/><path d="M6 17.200l27-.2-.2-5.400-26.600.2z"/>',
  backup: '<path d="M5 15l.4 14h33.200l.4-14.200z"/><path class="f-lavender" d="M3.600 10l36.800-.2-.2 5.200-36.400.2z"/><path d="M16 20l12 .2"/>',
  pictures: `<path d="M5 5l34 .4-.4 23.600-33.200-.4z"/><path d="M6 27l10-11 7 7 5-5 10 9"/>${ring(31, 11, 3, 'f-lamp')}`,
  thanks: '<path class="f-heart" d="M22 30C13 24 6 18 6 11.500 6 7.500 9 5 12.500 5.200 16.500 5.500 20 8 22 11.600 24 8 27.400 5.400 31.400 5.200 35 5 38 7.800 38 11.800 38 18.200 31 24 22 30z"/>',
  about: '<path d="M5 8l34 .2-.2 19.800-33.600-.2z"/><path d="M5.500 9l16.500 11 16.600-11"/>',
};

/* One small motif per series, drawn on the mug body */
const MOTIFS = [
  ring(37.5, 46, 7.5, 'mark'),
  '<path class="wave" d="M25 46q3.2-6 6.4 0t6.4 0 6.400 0 6.400 0"/>',
  '<path class="mark" d="M37.500 35.500L46 54.500l-17.500-.5z"/>',
  '<path class="mark" d="M37.500 34l9 12-9.200 12.500-8.700-12.300z"/>',
  `${ring(30, 46, 4.3, 'mark')}${ring(44.500, 46, 4.3, 'mark')}`,
];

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

const MUG = {
  body: 'M16 15C27 13.600 48 13.600 59 15c2.400 15 1.600 35-.400 46-.600 4-3.600 6-7.600 6H24c-4 0-7-2-7.600-6C14.400 50 13.600 30 16 15z',
  handle: 'M59.600 27c5.900-1.200 10.900 2.200 10.600 9.200-.200 7.200-5.200 11-11.200 10.800',
  band: 'M15 24.500c13-1.500 32-1.500 45.400 0',
};

/** A sticker mug: white outline layer, colour layer, pencil marks. `inner` is drawn on top of the body. */
function mugDraw({ color, ghost = false, cls = '', inner = '', box = '5 7 76 66' }) {
  return `<svg class="mug ${ghost ? 'ghost ' : ''}${cls}" viewBox="${box}" style="--mug:${color}" aria-hidden="true">` +
    `<path class="oh" d="${MUG.handle}"/><path class="ob" d="${MUG.body}"/>` +
    `<path class="handle" d="${MUG.handle}"/><path class="body" d="${MUG.body}"/>` +
    `<path class="band" d="${MUG.band}"/>${inner}</svg>`;
}

function mugSvg(m, { ghost = false, cls = '' } = {}) {
  const i = state.seriesIdx.get(m.series) || 0;
  return mugDraw({ color: `var(--series-${i})`, ghost, cls, inner: MOTIFS[(i || 1) - 1] });
}

/** Steam curls over a mug that was just added to the shelf. */
const STEAM = '<svg class="steam" viewBox="0 0 56 36" aria-hidden="true"><path d="M14 34c-5-6 4-9 0-15-3-5 2-8 0-15M28 34c-5-6 4-9 0-15-3-5 2-8 0-15M42 34c-5-6 4-9 0-15-3-5 2-8 0-15"/></svg>';

/** The sleepy mug for an empty shelf. */
function sleepyMug() {
  const inner = '<path class="face" d="M26 39q4 4 8 0M42 39q4 4 8 0M34 50q4 3 8 0"/>' +
    '<path class="zzz" d="M60 6h7l-7 8h7M70 -3h5l-5 6h5"/>';
  return mugDraw({ color: 'var(--lavender)', cls: 'mug-l', inner, box: '5 -6 80 79' });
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
    return `<div class="empty"><div class="shelf-row"><div class="mug-card pu">${sleepyMug()}<div class="tagwrap"></div></div></div>` +
      `<h2>${esc(STRINGS.emptyShelf.title)}</h2><a class="btn" href="#/missing">${esc(STRINGS.emptyShelf.button)}</a></div>`;
  }
  const shown = all.filter((m) => matchesQuery(m, q)).sort(SORTERS[state.settings.sort]);
  if (!shown.length) return `<p class="note">${esc(STRINGS.noMatch)}</p>`;
  let html = '';
  for (let i = 0; i < shown.length; i += 3) {
    const cards = shown.slice(i, i + 3).map((m) => {
      const n = 1 + ((entry(m.id) || {}).duplicates || 0);
      return `<a class="mug-card pu" href="#/mug/${encodeURIComponent(m.id)}">${n > 1 ? `<span class="badge">${esc(STRINGS.copiesBadge(n))}</span>` : ''}` +
        `${mugSvg(m)}<span class="tagwrap"><span class="tag-paper">${esc(m.name)}</span></span></a>`;
    }).join('');
    html += `<div class="shelf-row">${cards}</div>`;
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
    return `<div class="row pu"><a class="grow" href="#/mug/${encodeURIComponent(m.id)}">${mugSvg(m, { ghost: true, cls: 'mug-s' })}` +
      `<span class="txt"><span class="name">${esc(m.name)}</span>${meta ? `<span class="meta">${esc(meta)}</span>` : ''}<span>${tags}</span></span></a>` +
      `<button class="icon-btn-plain heart" data-act="wish" data-id="${esc(m.id)}" aria-pressed="${wished}" aria-label="${esc(wished ? STRINGS.wish.remove : STRINGS.wish.add)}">${heartButtonIcon(wished)}</button></div>`;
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
  const tile = (cls, big, label) => `<div class="tile pu ${cls}"><span class="big">${esc(big)}</span><span class="label">${esc(label)}</span></div>`;
  return `<div class="screen">${topbar(STRINGS.overview.title, homeHash())}<div class="tiles">` +
    tile('wide', STRINGS.overview.about(money(s.total)), STRINGS.overview.worth) +
    tile('t-owned', s.owned, STRINGS.overview.owned) +
    tile('t-copies', s.copies, STRINGS.overview.copies) +
    tile('t-wish', s.wishlist, STRINGS.overview.wishlist) +
    tile('t-missing', s.notOwned, STRINGS.overview.notOwned) +
    tile('t-catalog', s.catalog, STRINGS.overview.catalog) +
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
  const steam = state.steam === id ? STEAM : '';
  return `<div class="screen">${topbar(STRINGS.detail.title, homeHash())}` +
    `<div class="stage"><div class="spread" aria-hidden="true"><span></span><span></span></div><div class="mini-plank"></div>` +
    `<div class="stand pu">${mugSvg(m, { cls: 'mug-xl' })}${steam}</div></div>` +
    `<div class="detail-head pu"><h2>${esc(m.name)}</h2></div><dl class="panel pu">${facts}</dl>` +
    `<div class="panel controls pu">${controls}</div>${tail}</div>`;
}

function seg(key, options, current, disabledKeys = []) {
  return `<div class="seg" role="group">${Object.entries(options).map(([val, label]) =>
    `<button data-act="set" data-key="${key}" data-val="${esc(val)}" aria-pressed="${current === val}"${disabledKeys.includes(val) ? ' disabled' : ''}>${esc(label)}</button>`).join('')}</div>`;
}

/** A pinned sticky note. The tilt is fixed per note (between -2 and 2 degrees), tape and pin alternate. */
const NOTE_TILTS = [-1.6, 1.2, -0.8, 1.8, -1.9, 0.9, -1.2, 1.5];
function stickyNote({ tint, i, title, doodle, body, cls = '' }) {
  const hang = i % 2 ? '<span class="pin"></span>' : '<span class="tape"></span>';
  const draw = doodle ? `<svg class="doodle" viewBox="0 0 44 34" aria-hidden="true">${DOODLES[doodle]}</svg>` : '';
  return `<section class="note-card pu t-${tint} ${i % 2 ? 'r' : 'l'} ${cls}" style="--tilt:${NOTE_TILTS[i % NOTE_TILTS.length]}deg">${hang}` +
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
        control: `<button class="btn secondary" data-act="stub">${esc(T.catalog.check)}</button>` },
    ]],
    ['backup', 'lamp', 'backup', [
      { icon: 'backup', title: T.backup.export.title, state: T.backup.export.state, stub: true },
      { icon: 'import', title: T.backup.import.title, state: T.backup.import.state, stub: true },
    ]],
    ['pictures', 'lavender', 'pictures', [
      { icon: 'picture', title: T.pictures.title, state: T.pictures.state, control: `<button class="btn secondary" data-act="stub">${esc(T.pictures.download)}</button>` },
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
  return `<div class="screen cover">${topbar(T.title, homeHash())}<div class="notes">${notes}</div>` +
    `<button class="link-btn" data-act="reset">${esc(T.reset)}</button></div>`;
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
  return `<div class="screen cover">${topbar(S.title, '#/settings')}<div class="notes">` +
    `${stickyNote({ tint: 'lavender', i: 0, title: S.title, doodle: 'look', body, cls: 'wide' })}</div></div>`;
}

function thanksScreen() {
  const tips = `<div class="tips">${STRINGS.thanks.tips.map((t) => `<button class="btn" data-act="stub">${esc(t)}</button>`).join('')}</div>`;
  const body = `<div class="prose">${STRINGS.thanks.text.map((p) => `<p>${esc(p)}</p>`).join('')}</div>${tips}`;
  return `<div class="screen cover">${topbar(STRINGS.thanks.title, '#/settings')}<div class="notes">` +
    `${stickyNote({ tint: 'heart', i: 2, title: STRINGS.thanks.title, doodle: 'thanks', body, cls: 'wide' })}</div></div>`;
}

/** About: a note tucked in a pocket at the back of the book. */
function aboutScreen() {
  const body = `<div class="prose">${STRINGS.about.text.map((p) => `<p>${esc(p)}</p>`).join('')}</div>`;
  return `<div class="screen cover">${topbar(STRINGS.about.title, '#/settings')}<div class="tuck">` +
    `${stickyNote({ tint: 'spruce', i: 4, title: STRINGS.about.title, doodle: 'about', body })}<div class="pocket"></div></div></div>`;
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

/* Page order in the book: going to a later page turns the current page away, going back turns a page in. */
const PAGE_RANK = { shelf: 0, missing: 1, overview: 2, mug: 3, settings: 4, scenery: 5, thanks: 5, about: 5 };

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
    /* The old page stays one more turn, inert: input goes to the new page at once. */
    old.classList.add('leaving');
    old.inert = true;
    old.setAttribute('aria-hidden', 'true');
    old.querySelectorAll('[id]').forEach((n) => n.removeAttribute('id'));
    el.classList.add('turning');
    if ((PAGE_RANK[r.name] ?? 0) >= (PAGE_RANK[current] ?? 0)) {
      host.insertBefore(el, old);
      old.classList.add('turn-out');
    } else {
      el.classList.add('turn-in');
    }
    setTimeout(() => old.remove(), cssMs('--turn') + 40);
  }
  current = r.name;
  state.rendered = true;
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
  t.textContent = msg;
  t.className = `toast t-${tint}`;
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
