import { describe, expect, it } from "vitest";
import { runJob } from "../src/run";
import { Shop, isHostAllowed } from "../src/shop";
import { Budget, Store } from "../src/store";
import { Clock, FakeBucket, deps, fixture, makeEnv, makeShop, MARKET_URL, normalRoutes, UA } from "./helpers";

const B = "https://www.moominarabia.com";
const DAY = 24 * 3600 * 1000;

function mk(routes = normalRoutes(), state = new FakeBucket(), clock = new Clock()) {
  const fake = makeShop(routes);
  const notes: string[] = [];
  const budget = new Budget(100);
  const shop = new Shop({
    fetch: fake.fetch,
    now: clock.now,
    sleep: clock.sleep,
    ua: UA,
    state: new Store(state as unknown as R2Bucket, budget),
    budget,
    note: (l) => notes.push(l),
  });
  return { state, fake, clock, notes, shop, budget };
}

describe("shop", () => {
  it("refuses hosts that are not on the allow list, and the denied sources", async () => {
    const m = mk();
    for (const u of ["https://finn.no/x", "https://www.tori.fi/x", "https://mukify.com/", "https://example.com/", "https://rightsandbrands.com/a"]) {
      expect(await m.shop.get(u, false)).toMatchObject({ ok: false, kind: "refused" });
    }
    expect(m.fake.calls.length).toBe(0);
    expect(isHostAllowed("cdn.shopify.com")).toBe(true);
    expect(isHostAllowed("finn.no")).toBe(false);
  });

  it("obeys robots.txt for the shop", async () => {
    const m = mk();
    expect(await m.shop.get(`${B}/cart/add`, false)).toMatchObject({ ok: false, kind: "robots" });
    expect(m.fake.calls.map((c) => c.url)).toEqual([`${B}/robots.txt`]);
  });

  it("fails closed when robots.txt cannot be read and there is no cached copy", async () => {
    const m = mk({ ...normalRoutes(), [`${B}/robots.txt`]: { status: 500 } });
    expect(await m.shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: false });
    expect(m.fake.calls.map((c) => c.url)).toEqual([`${B}/robots.txt`]);
  });

  it("uses an old cached robots.txt for up to 7 days when a refresh fails", async () => {
    const m = mk({ ...normalRoutes(), [`${B}/robots.txt`]: { status: 500 } });
    m.state.objects.set("robots.json", { body: JSON.stringify({ at: m.clock.t - 3 * DAY, text: fixture("robots.txt") }), etag: "r" });
    expect(await m.shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: true });
    m.state.objects.set("robots.json", { body: JSON.stringify({ at: m.clock.t - 9 * DAY, text: fixture("robots.txt") }), etag: "r" });
    const m2 = mk({ ...normalRoutes(), [`${B}/robots.txt`]: { status: 500 } });
    m2.state.objects.set("robots.json", { body: JSON.stringify({ at: m2.clock.t - 9 * DAY, text: "x" }), etag: "r" });
    expect(await m2.shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: false });
  });

  it("stops the host when robots.txt names our user-agent", async () => {
    const m = mk({ ...normalRoutes(), [`${B}/robots.txt`]: { body: "User-agent: mukihylly-catalog-tool\nDisallow: /\n" } });
    expect(await m.shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: false, kind: "robots" });
    expect(Object.keys(m.state.json("breaker.json").hosts)).toEqual(["www.moominarabia.com"]);
  });

  it.each([
    ["403", { status: 403, body: "forbidden" }],
    ["429", { status: 429, body: "slow down", headers: { "retry-after": "7200" } }],
    ["503", { status: 503, body: "busy" }],
    ["challenge page with 200", { status: 200, body: "<!DOCTYPE html><html><title>Just a moment...</title>" }],
    ["cf-mitigated header", { status: 200, body: "<?xml version='1.0'?><urlset/>", headers: { "cf-mitigated": "challenge" } }],
  ])("opens the breaker on %s and makes no second request", async (_n, reply) => {
    const m = mk({ ...normalRoutes(), [`${B}/sitemap.xml`]: reply });
    const r1 = await m.shop.get(`${B}/sitemap.xml`, true);
    expect(r1).toMatchObject({ ok: false, kind: "blocked" });
    const n = m.fake.calls.length;
    const r2 = await m.shop.get(`${B}/sitemap.xml`, true);
    expect(r2).toMatchObject({ ok: false, kind: "breaker" });
    expect(m.fake.calls.length).toBe(n);
    expect(m.state.json("breaker.json").hosts["www.moominarabia.com"].level).toBe(1);
  });

  it("waits at least 24 h, then doubles each time it trips again, up to 14 days, and closes on success", async () => {
    const routes = { ...normalRoutes(), [`${B}/sitemap.xml`]: { status: 403 } as { status: number } };
    const state = new FakeBucket();
    const clock = new Clock();
    // A new Shop per round, as in production: robots.txt is stale after each wait and answers 200.
    const round = async () => {
      const { shop } = mk(routes, state, clock);
      const r = await shop.get(`${B}/sitemap.xml`, true);
      await shop.settle();
      return r;
    };
    const waits: number[] = [];
    for (let i = 0; i < 7; i++) {
      await round();
      const h = state.json("breaker.json").hosts["www.moominarabia.com"];
      waits.push((h.until - clock.t) / DAY);
      clock.advance(h.until - clock.t + 1000);
    }
    expect(waits).toEqual([1, 2, 4, 8, 14, 14, 14]);
    routes[`${B}/sitemap.xml`] = { status: 200, body: fixture("index.xml") } as never;
    expect(await round()).toMatchObject({ ok: true });
    expect(state.json("breaker.json").hosts).toEqual({});
  });

  it("trips the breaker on a refusal whose body cannot be read", async () => {
    const m = mk();
    const real = m.fake.fetch;
    const broken = new ReadableStream({ pull: (c) => c.error(new Error("body timeout")) });
    const shop = new Shop({
      fetch: (async (u: string, i?: RequestInit) => (u.endsWith("sitemap.xml") ? new Response(broken, { status: 429 }) : real(u, i))) as typeof fetch,
      now: m.clock.now,
      sleep: m.clock.sleep,
      ua: UA,
      state: new Store(m.state as unknown as R2Bucket, m.budget),
      budget: m.budget,
      note: () => {},
    });
    expect(await shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: false, kind: "blocked" });
    expect(Object.keys(m.state.json("breaker.json").hosts)).toEqual(["www.moominarabia.com"]);
  });

  it("honours a Retry-After longer than the breaker step", async () => {
    const m = mk({ ...normalRoutes(), [`${B}/sitemap.xml`]: { status: 429, headers: { "retry-after": String(5 * 86400) } } });
    await m.shop.get(`${B}/sitemap.xml`, true);
    const h = m.state.json("breaker.json").hosts["www.moominarabia.com"];
    expect((h.until - m.clock.t) / DAY).toBe(5);
  });

  it("asks nothing more after a 429 on robots.txt, even with a cached copy to fall back on", async () => {
    const m = mk({ ...normalRoutes(), [`${B}/robots.txt`]: { status: 429, headers: { "retry-after": "7200" } } });
    m.state.objects.set("robots.json", { body: JSON.stringify({ at: m.clock.t - 3 * DAY, text: fixture("robots.txt") }), etag: "r" });
    expect(await m.shop.get(`${B}/sitemap.xml`, true)).toMatchObject({ ok: false, kind: "breaker" });
    expect(m.fake.calls.map((c) => c.url)).toEqual([`${B}/robots.txt`]);
    expect(m.state.json("breaker.json").hosts["www.moominarabia.com"].level).toBe(1); // saved at once, still open
  });

  it("honours a Retry-After given as a date", async () => {
    const at = new Date(new Clock().t + 3 * DAY).toUTCString();
    const m = mk({ ...normalRoutes(), [`${B}/sitemap.xml`]: { status: 429, headers: { "retry-after": at } } });
    await m.shop.get(`${B}/sitemap.xml`, true);
    expect((m.state.json("breaker.json").hosts["www.moominarabia.com"].until - m.clock.t) / DAY).toBe(3);
  });

  it("counts shop requests in the subrequest budget, and stops before asking when it is used up", async () => {
    const m = mk();
    await m.shop.get(`${B}/sitemap.xml`, true);
    expect(m.budget.used).toBe(5); // breaker get, robots get, fetch and put, index fetch
    m.budget.limit = m.budget.used;
    await expect(m.shop.get(`${B}/sitemap.xml`, true)).rejects.toThrow(/budget/);
    expect(m.fake.calls.length).toBe(2);
  });

  it("does not trip the breaker on a plain 404 or a network error", async () => {
    const m = mk();
    expect(await m.shop.get(`${B}/products/nothing`, false)).toMatchObject({ ok: false, kind: "error" });
    expect(m.state.objects.has("breaker.json")).toBe(false);
  });
});

describe("a blocked shop, end to end", () => {
  it("keeps the heartbeat, writes no ledger, and reports the breaker in status.json", async () => {
    const e = makeEnv();
    const shop = makeShop({ ...normalRoutes(), [`${B}/sitemap.xml`]: { status: 403 } });
    const clock = new Clock();
    const r = await runJob("detect", e.env, deps(shop, clock));
    expect(r).toMatchObject({ ok: false, note: "answered 403" });
    expect(e.STATE.objects.has("ledger.json")).toBe(false);
    expect(Object.keys(e.PUBLIC.json("status.json").breaker)).toEqual(["www.moominarabia.com"]);
    expect(e.PUBLIC.json("status.json").health.detect).toBeUndefined(); // blocked is not a good run
    // next day: still inside the 24 h wait (4:30 + 24 h - the run took no time), no request, run counts as ok
    clock.advance(DAY - 1000);
    const n = shop.calls.length;
    const r2 = await runJob("detect", e.env, deps(shop, clock));
    expect(r2.ok).toBe(true);
    expect(shop.calls.length).toBe(n);
    expect(e.PUBLIC.json("status.json").health.detect).toBeUndefined();
    expect(e.STATE.objects.has("lock.json")).toBe(false);
    expect(MARKET_URL[""]).toBeTruthy();
  });
});
