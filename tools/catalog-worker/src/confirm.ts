import type { Candidates } from "./types";
import { MARKETS } from "./types";
import { presentIn, productSitemaps, SHOP_HOST } from "./sitemap";
import type { Shop } from "./shop";
import type { Store } from "./store";

export const MIN_MARKETS = 3;
/** 24 hours between two observations; a 10 minute allowance covers cron start jitter. */
export const MIN_GAP_MS = 24 * 3600 * 1000 - 10 * 60 * 1000;
export const EXPIRE_MS = 30 * 24 * 3600 * 1000;

export interface ConfirmResult {
  ok: boolean;
  /** True when every due candidate got an observation, or nothing is waiting. */
  good?: boolean;
  note?: string;
  checked?: number;
  confirmed?: number;
  expired?: number;
  waiting?: number;
}

/** Cron 2: for candidates only, look for them in the four other market sitemaps. */
export async function runConfirm(d: {
  shop: Shop;
  state: Store;
  now: () => number;
  sleep: (ms: number) => Promise<void>;
  note: (l: string) => void;
  pauseMs?: () => number;
}): Promise<ConfirmResult> {
  const stored = await d.state.getJson<Candidates>("candidates.json");
  const open = Object.entries(stored?.value.items ?? {}).filter(([, c]) => !c.confirmed && !c.expired);
  if (!stored || !open.length) return { ok: true, good: true, checked: 0, confirmed: 0, waiting: 0 };

  const now = d.now();
  const iso = new Date(now).toISOString();
  const cands = stored.value;
  let expired = 0;
  const live = open.filter(([k, c]) => {
    if (now - Date.parse(c.first) > EXPIRE_MS) {
      c.expired = iso;
      expired += 1;
      d.note(`candidate ${k} ${c.handle} expired after 30 days without two good observations`);
      return false;
    }
    return true;
  });
  // One observation per candidate per run, and never two within 20 hours (a manual re-run must not count twice).
  const due = live.filter(([, c]) => !c.obs.length || now - c.obs[c.obs.length - 1].t > 20 * 3600 * 1000);

  let confirmed = 0;
  let note: string | undefined;
  let observed = false;
  if (due.length) {
    const idx = await d.shop.get(`https://${SHOP_HOST}/sitemap.xml`, true);
    if (!idx.ok) return finish({ ok: idx.kind === "breaker", note: idx.reason });
    const maps = productSitemaps(idx.text);
    const others = MARKETS.filter((m) => m !== "");
    const probe = due.map(([key, c]) => ({ key, handle: c.handle, art: c.art, image: c.image }));
    const found = new Map<string, number>(probe.map((p) => [p.key, 0]));
    let answered = 0;
    for (const m of others) {
      const urls = maps[m];
      if (!urls?.length) {
        note = `no products sitemap for ${m} in the index`;
        continue;
      }
      await d.sleep(d.pauseMs ? d.pauseMs() : 10000 + Math.random() * 5000);
      let ok = true;
      const present = new Set<string>();
      for (const u of urls.slice(0, 3)) {
        const r = await d.shop.get(u, true);
        if (!r.ok) {
          note = `${m}: ${r.reason}`;
          ok = false;
          if (r.kind === "blocked" || r.kind === "breaker" || r.kind === "robots") return finish({ ok: r.kind === "breaker", note });
          break;
        }
        for (const k of presentIn(r.text, probe)) present.add(k);
      }
      if (!ok) continue;
      answered += 1;
      for (const k of present) found.set(k, (found.get(k) ?? 0) + 1);
    }
    // An observation counts only if all four markets answered.
    if (answered === others.length) {
      observed = true;
      for (const [k, c] of due) {
        c.obs.push({ t: now, present: found.get(k) ?? 0, of: others.length });
        c.obs = c.obs.slice(-10);
        const good = c.obs.filter((o) => o.present >= MIN_MARKETS);
        const pair = good.some((a, i) => good.slice(i + 1).some((b) => b.t - a.t >= MIN_GAP_MS));
        if (pair) {
          c.confirmed = iso;
          confirmed += 1;
          d.note(`candidate ${k} ${c.handle} confirmed (${found.get(k)} of ${others.length} markets, two observations 24 h apart)`);
        }
      }
    } else {
      note = note ?? "not all markets answered; no observation recorded";
    }
  }
  return finish({ ok: true, note });

  async function finish(r: { ok: boolean; note?: string }): Promise<ConfirmResult> {
    await d.state.putJson("candidates.json", cands);
    const waiting = live.filter(([, c]) => !c.confirmed).length;
    return { ...r, good: observed || waiting === 0, checked: due.length, confirmed, expired, waiting };
  }
}
