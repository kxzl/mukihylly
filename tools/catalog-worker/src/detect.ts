import type { Candidates, Entry, Ledger } from "./types";
import { ledgerKey, parseMugEntries, productSitemaps, SHOP_HOST } from "./sitemap";
import type { Shop } from "./shop";
import type { Store } from "./store";

/** More new mugs than this in one run looks like a changed sitemap, not a launch: hold everything. */
export const ANOMALY_NEW = 25;

export interface DetectResult {
  ok: boolean;
  /** True only when the sitemap was read and the ledger updated. */
  good?: boolean;
  note?: string;
  products?: number;
  mugs?: number;
  new?: number;
  held?: number;
  seeded?: boolean;
  candidates?: number;
}

/** Cron 1: read the default products sitemap, keep mug entries, diff against the ledger. */
export async function runDetect(d: { shop: Shop; state: Store; now: () => number; note: (l: string) => void }): Promise<DetectResult> {
  const idx = await d.shop.get(`https://${SHOP_HOST}/sitemap.xml`, true);
  if (!idx.ok) return { ok: idx.kind === "breaker", note: idx.reason };
  const urls = productSitemaps(idx.text)[""];
  if (!urls?.length) return { ok: false, note: "no default products sitemap in the index" };

  let products = 0;
  const seen: Entry[] = [];
  for (const u of urls.slice(0, 3)) {
    const r = await d.shop.get(u, true);
    if (!r.ok) return { ok: r.kind === "breaker", note: r.reason };
    const p = parseMugEntries(r.text);
    products += p.products;
    seen.push(...p.mugs);
  }
  if (products < 50) return { ok: false, note: `only ${products} products in the sitemap; not trusted` };

  const now = d.now();
  const iso = new Date(now).toISOString();
  const stored = await d.state.getJson<Ledger>("ledger.json");
  const seeding = !stored;
  const ledger: Ledger = stored?.value ?? { schema: 1, seeded: iso, entries: {} };
  const cands = (await d.state.getJson<Candidates>("candidates.json"))?.value ?? { schema: 1, items: {} };

  const handles = new Map(Object.entries(ledger.entries).map(([k, e]) => [e.handle, k]));
  const fresh: Entry[] = [];
  for (const e of seen) {
    const k = ledgerKey(e);
    if (ledger.entries[k] || handles.has(e.handle)) continue;
    fresh.push(e);
  }

  if (!seeding && fresh.length > ANOMALY_NEW) {
    const names = fresh.slice(0, 40).map((e) => e.handle).join(", ");
    d.note(`detect held: ${fresh.length} mug entries look new at once (limit ${ANOMALY_NEW}); ledger unchanged: ${names}`);
    return { ok: true, note: "held: too many new entries", products, mugs: seen.length, new: 0, held: fresh.length };
  }

  for (const e of seen) {
    const k = ledgerKey(e);
    const known = ledger.entries[k] ?? ledger.entries[handles.get(e.handle) ?? ""];
    if (known) known.last = iso;
  }
  // A mug may get its photo (and with it the article number) after it is first listed, or change it.
  const open = Object.entries(cands.items).filter(([, c]) => !c.confirmed && !c.expired);
  const byHandle = new Map(open.map(([, c]) => [c.handle, c]));
  const before = JSON.stringify(cands);
  for (const e of seen) {
    const c = byHandle.get(e.handle) ?? cands.items[ledgerKey(e)];
    if (!c || c.confirmed || c.expired) continue;
    Object.assign(c, { handle: e.handle, art: e.art ?? c.art, title: e.title ?? c.title, image: e.image ?? c.image });
  }
  for (const e of fresh) {
    const k = ledgerKey(e);
    ledger.entries[k] = { handle: e.handle, art: e.art, title: e.title, first: iso, last: iso };
    if (!seeding) {
      // Kept if it exists: an earlier run may have saved it and then failed to save the ledger.
      cands.items[k] ??= { handle: e.handle, art: e.art, title: e.title, image: e.image, first: iso, obs: [] };
      d.note(`new candidate ${k} ${e.handle}${e.title ? ` "${e.title}"` : ""}`);
    }
  }
  if (seeding) d.note(`ledger seeded with ${fresh.length} mug entries`);

  // Candidates first: once the ledger knows a mug it is never new again.
  if (JSON.stringify(cands) !== before) await d.state.putJson("candidates.json", cands);
  await d.state.putJson("ledger.json", ledger);
  return {
    ok: true,
    good: true,
    products,
    mugs: seen.length,
    new: seeding ? 0 : fresh.length,
    seeded: seeding,
    candidates: Object.values(cands.items).filter((c) => !c.confirmed && !c.expired).length,
  };
}
