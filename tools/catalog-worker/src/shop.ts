import type { Budget, Store } from "./store";
import { parseRobots, type Robots } from "./robots";

export const ALLOWED_HOSTS = ["www.moominarabia.com", "cdn.shopify.com"];
/** Sources the owner ruled out. The fetcher refuses them even if a config asks. */
export const DENIED_HOSTS = ["finn.no", "tori.fi", "muumimukitrahaksi.fi", "mukify.com", "rightsandbrands.com"];

const DAY = 24 * 3600 * 1000;
const MAX_WAIT = 14 * DAY;
/** Upper bound for Retry-After, so a nonsense value cannot close the shop for years. */
const MAX_RETRY_AFTER = 90 * DAY;
const ROBOTS_TTL = DAY;
const ROBOTS_STALE_OK = 7 * DAY;
const SHOP = "www.moominarabia.com";

interface BreakerHost {
  until: number;
  level: number;
  reason: string;
  at: number;
}
interface BreakerState {
  hosts: Record<string, BreakerHost>;
}

export type Fetched =
  | { ok: true; status: number; text: string }
  | { ok: false; kind: "blocked" | "breaker" | "robots" | "error" | "refused"; reason: string };

export interface ShopDeps {
  fetch: typeof fetch;
  now: () => number;
  sleep: (ms: number) => Promise<void>;
  ua: string;
  state: Store;
  /** Shop requests count against the same subrequest budget as R2 calls. */
  budget: Budget;
  /** Called for each note worth a line in the weekly digest. */
  note: (line: string) => void;
}

export function uaToken(ua: string): string {
  return ua.split(/[\s\/]/)[0];
}

export function isHostAllowed(host: string): boolean {
  const h = host.toLowerCase();
  if (DENIED_HOSTS.some((d) => h === d || h.endsWith("." + d))) return false;
  return ALLOWED_HOSTS.includes(h);
}

function looksLikeChallenge(r: Response, body: string, wantXml: boolean): boolean {
  if (r.headers.get("cf-mitigated")) return true;
  const head = body.slice(0, 600).toLowerCase();
  if (wantXml && !head.includes("<?xml") && !head.includes("<urlset") && !head.includes("<sitemapindex")) return true;
  return head.includes("just a moment") || head.includes("captcha") || head.includes("access denied");
}

/** The only door to the shop: allow list, deny list, robots.txt, circuit breaker, our User-Agent, nothing else. */
export class Shop {
  private breaker: BreakerState | null = null;
  private robots: Robots | null = null;
  private unsaved = false;
  /** Hosts that served a page through get(). robots.txt does not count. */
  private served = new Set<string>();
  requests = 0;

  constructor(private d: ShopDeps) {}

  private async loadBreaker(): Promise<BreakerState> {
    if (!this.breaker) this.breaker = (await this.d.state.getJson<BreakerState>("breaker.json"))?.value ?? { hosts: {} };
    return this.breaker;
  }

  /** Open breaker hosts, for status.json. */
  async openHosts(): Promise<Record<string, string>> {
    const b = await this.loadBreaker();
    const now = this.d.now();
    const out: Record<string, string> = {};
    for (const [h, v] of Object.entries(b.hosts)) if (v.until > now) out[h] = new Date(v.until).toISOString();
    return out;
  }

  /** Saved at once, so a job that throws or is killed later cannot lose it. */
  private async saveBreaker(): Promise<void> {
    this.unsaved = true;
    const put = () => this.d.state.putJson("breaker.json", this.breaker);
    // R2 refuses a second write to one key within a second.
    await put().catch(async () => {
      await this.d.sleep(1100);
      await put();
    });
    this.unsaved = false;
  }

  private async trip(host: string, reason: string, retryAfterMs: number): Promise<void> {
    const b = await this.loadBreaker();
    const level = (b.hosts[host]?.level ?? 0) + 1;
    const wait = Math.max(retryAfterMs, Math.min(MAX_WAIT, DAY * 2 ** (level - 1)));
    const now = this.d.now();
    b.hosts[host] = { until: now + wait, level, reason, at: now };
    await this.saveBreaker();
    this.d.note(`breaker open for ${host}: ${reason}; no requests until ${new Date(now + wait).toISOString()}`);
  }

  /**
   * End of the job: closes the breaker of hosts that served a page and did not refuse later, and retries a failed save.
   * Closing on the first 200 (robots.txt) would forget the level, so the wait would never grow.
   */
  async settle(): Promise<void> {
    if (!this.unsaved && !this.served.size) return;
    const b = await this.loadBreaker();
    const closed = [...this.served].filter((h) => b.hosts[h] && b.hosts[h].until <= this.d.now());
    for (const h of closed) delete b.hosts[h];
    if (closed.length || this.unsaved) await this.saveBreaker();
    for (const h of closed) this.d.note(`breaker closed for ${h}`);
  }

  /** robots.txt, cached 24 h in STATE. Fails closed: no robots.txt (and no cache under 7 days) means no requests. */
  private async loadRobots(): Promise<Robots | { error: Fetched }> {
    if (this.robots) return this.robots;
    const cached = (await this.d.state.getJson<{ at: number; text: string }>("robots.json"))?.value;
    const now = this.d.now();
    let text: string | null = null;
    if (cached && now - cached.at < ROBOTS_TTL) text = cached.text;
    else {
      const r = await this.request(`https://${SHOP}/robots.txt`, false);
      if (r.ok) {
        text = r.text;
        await this.d.state.putJson("robots.json", { at: now, text });
        if (cached && cached.text !== text) this.d.note("robots.txt changed");
      } else if (cached && now - cached.at < ROBOTS_STALE_OK) {
        text = cached.text;
        this.d.note(`robots.txt fetch failed (${r.reason}); using the copy from ${new Date(cached.at).toISOString()}`);
      } else return { error: r };
    }
    const rb = parseRobots(text, uaToken(this.d.ua));
    if (rb.namesUs) {
      await this.trip(SHOP, "robots.txt names our user-agent", 0);
      return { error: { ok: false, kind: "robots", reason: "robots.txt names our user-agent" } };
    }
    this.robots = rb;
    return rb;
  }

  /** GET with every guard. `xml`: the body must look like a sitemap, else it is treated as a challenge page. */
  async get(url: string, xml: boolean): Promise<Fetched> {
    const u = new URL(url);
    if (!isHostAllowed(u.hostname)) return { ok: false, kind: "refused", reason: `host ${u.hostname} not allowed` };
    const shut = await this.shut(u.hostname);
    if (shut) return shut;
    const rb = await this.loadRobots();
    if ("error" in rb) return rb.error;
    if (u.hostname === SHOP && !rb.allowed(u.pathname + u.search)) {
      return { ok: false, kind: "robots", reason: `robots.txt disallows ${u.pathname}` };
    }
    const r = await this.request(url, xml);
    if (r.ok) this.served.add(u.hostname);
    return r;
  }

  /** The refusal for a host whose breaker is open, else null. */
  private async shut(host: string): Promise<Fetched | null> {
    const open = (await this.loadBreaker()).hosts[host];
    if (!open || open.until <= this.d.now()) return null;
    return { ok: false, kind: "breaker", reason: `breaker open until ${new Date(open.until).toISOString()}` };
  }

  private async request(url: string, xml: boolean): Promise<Fetched> {
    const u = new URL(url);
    // Checked on every request: robots.txt itself may just have tripped the breaker.
    const shut = await this.shut(u.hostname);
    if (shut) return shut;
    this.d.budget.spend(`fetch ${url}`);
    this.requests += 1;
    let r: Response;
    try {
      r = await this.d.fetch(url, {
        headers: { "User-Agent": this.d.ua, Accept: xml ? "application/xml" : "*/*" },
        redirect: "manual",
        signal: AbortSignal.timeout(20000),
      });
    } catch (e) {
      return { ok: false, kind: "error", reason: `fetch failed: ${String(e).slice(0, 120)}` };
    }
    // A refusal must trip the breaker even when its body cannot be read.
    const body = await r.text().catch((e) => {
      if (r.status === 200 && !r.headers.get("cf-mitigated")) throw e;
      return "";
    });
    // Retry-After is either seconds or an HTTP date.
    const retry = r.headers.get("retry-after") ?? "";
    const asked = /^\d+$/.test(retry) ? Number(retry) * 1000 : Date.parse(retry) - this.d.now();
    const retryMs = asked > 0 ? Math.min(asked, MAX_RETRY_AFTER) : 0;
    if ([403, 429, 503].includes(r.status) || looksLikeChallenge(r, body, xml && r.status === 200)) {
      const why = `${r.status}${r.headers.get("cf-mitigated") ? " challenge" : ""}`;
      await this.trip(u.hostname, `answered ${why}`, retryMs);
      return { ok: false, kind: "blocked", reason: `answered ${why}` };
    }
    if (r.status !== 200) return { ok: false, kind: "error", reason: `status ${r.status}` };
    return { ok: true, status: r.status, text: body };
  }
}
