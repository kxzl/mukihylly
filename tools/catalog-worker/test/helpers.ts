import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import type { Env } from "../src/types";
import type { Deps } from "../src/run";

const here = dirname(fileURLToPath(import.meta.url));
export const fixture = (name: string) => readFileSync(join(here, "fixtures", name), "utf8");

/** In-memory stand-in for an R2 bucket: etags, onlyIf, and a log of every write. */
export class FakeBucket {
  objects = new Map<string, { body: string; etag: string; meta?: unknown }>();
  writes: string[] = [];
  n = 0;
  async get(key: string) {
    const o = this.objects.get(key);
    if (!o) return null;
    return { etag: o.etag, text: async () => o.body };
  }
  async put(key: string, body: string, opts?: { onlyIf?: { etagMatches?: string; etagDoesNotMatch?: string }; httpMetadata?: unknown }) {
    const cur = this.objects.get(key);
    const c = opts?.onlyIf;
    if (c?.etagMatches && cur?.etag !== c.etagMatches) return null;
    if (c?.etagDoesNotMatch === "*" && cur) return null;
    this.n += 1;
    this.objects.set(key, { body, etag: `e${this.n}`, meta: opts?.httpMetadata });
    this.writes.push(key);
    return { key };
  }
  async delete(key: string) {
    this.objects.delete(key);
  }
  json(key: string) {
    const o = this.objects.get(key);
    return o ? JSON.parse(o.body) : undefined;
  }
}

export const UA = "mukihylly-catalog-tool/0.1 (+https://github.com/kxzl/mukihylly)";

export function makeEnv(over: Partial<Env> = {}) {
  const PUBLIC = new FakeBucket();
  const STATE = new FakeBucket();
  const env = {
    PUBLIC,
    STATE,
    IMAGES: "auto",
    PUBLISH: "off",
    UA,
    PUBLIC_URL: "https://example.invalid",
    MAX_NEW_PER_RUN: "3",
    CRON_DETECT: "30 4 * * *",
    CRON_CONFIRM: "40 4 * * *",
    CRON_BUILD: "50 4 * * *",
    ...over,
  } as unknown as Env;
  return { env, PUBLIC, STATE };
}

export interface Reply {
  status?: number;
  body?: string;
  headers?: Record<string, string>;
}

/** A fake shop. `routes` maps URL to a reply; unknown URLs give 404. Records every call. */
export function makeShop(routes: Record<string, Reply | (() => Reply)>) {
  const calls: { url: string; headers: Record<string, string> }[] = [];
  const f = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({ url, headers: { ...(init?.headers as Record<string, string>) } });
    const r = routes[url];
    const rep = typeof r === "function" ? r() : r;
    if (!rep) return new Response("not found", { status: 404 });
    return new Response(rep.body ?? "", { status: rep.status ?? 200, headers: rep.headers });
  }) as typeof fetch;
  return { fetch: f, calls, routes };
}

const B = "https://www.moominarabia.com";
export const MARKET_URL: Record<string, string> = {
  "": `${B}/sitemap_products_1.xml?from=15153517560185&to=15493023170937`,
  "no-no": `${B}/no-no/sitemap_products_1.xml?from=15153517560185&to=15493023170937`,
  "sv-se": `${B}/sv-se/sitemap_products_1.xml?from=15153517560185&to=15493023170937`,
  "en-gb": `${B}/en-gb/sitemap_products_1.xml?from=15153517560185&to=15493023170937`,
  "fi-fi": `${B}/fi-fi/sitemap_products_1.xml?from=15153517560185&to=15493023170937`,
};

export function normalRoutes(over: Record<string, Reply> = {}): Record<string, Reply> {
  const r: Record<string, Reply> = {
    [`${B}/robots.txt`]: { body: fixture("robots.txt"), headers: { "content-type": "text/plain" } },
    [`${B}/sitemap.xml`]: { body: fixture("index.xml") },
    [MARKET_URL[""]]: { body: fixture("products-default.xml") },
    [MARKET_URL["no-no"]]: { body: fixture("products-no-no.xml") },
    [MARKET_URL["sv-se"]]: { body: fixture("products-sv-se.xml") },
    [MARKET_URL["en-gb"]]: { body: fixture("products-en-gb.xml") },
    [MARKET_URL["fi-fi"]]: { body: fixture("products-fi-fi.xml") },
  };
  return { ...r, ...over };
}

export class Clock {
  constructor(public t = Date.parse("2026-12-22T04:30:00Z")) {}
  now = () => this.t;
  advance(ms: number) {
    this.t += ms;
  }
  sleep = async (ms: number) => {
    this.t += ms;
  };
}

export function deps(shop: { fetch: typeof fetch }, clock: Clock): Deps {
  return { fetch: shop.fetch, now: clock.now, sleep: clock.sleep, pauseMs: () => 10000 };
}
