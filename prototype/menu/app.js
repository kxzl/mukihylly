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
  const col = (state.seriesIdx.get(m.series) || 0) % 2 ? 'cottage' : 'lavender';
  return `<img class="mug ${ghost ? 'ghost ' : ''}${cls}" src="${ART}kit/mug-placeholder-${col}.svg" alt="" draggable="false">`;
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
  renderScene();
  renderNav();
  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applySettings);

  window.addEventListener('hashchange', () => { state.navigated = true; render(); });
  if (!location.hash || location.hash === '#') history.replaceState(null, '', homeHash());
  render();
}

init();
