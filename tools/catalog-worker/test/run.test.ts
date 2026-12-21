import { describe, expect, it } from "vitest";
import { ANOMALY_NEW } from "../src/detect";
import { jobFor, runJob } from "../src/run";
import type { Ledger, Candidates } from "../src/types";
import { Clock, deps, fixture, makeEnv, makeShop, MARKET_URL, normalRoutes, UA } from "./helpers";

const B = "https://www.moominarabia.com";
const DAY = 24 * 3600 * 1000;

function setup(routes = normalRoutes()) {
  const e = makeEnv();
  const shop = makeShop(routes);
  const clock = new Clock();
  const run = (job: "detect" | "confirm" | "build") => runJob(job, e.env, deps(shop, clock));
  return { ...e, shop, clock, run };
}

describe("detect", () => {
  it("seeds the ledger on the first run and reports no candidate", async () => {
    const s = setup();
    const r = await s.run("detect");
    expect(r).toMatchObject({ ok: true, seeded: true, new: 0, candidates: 0 });
    const ledger = s.STATE.json("ledger.json") as Ledger;
    expect(Object.keys(ledger.entries).length).toBe(r.mugs);
    expect(s.STATE.json("candidates.json")).toBeUndefined();
    expect(Object.keys(ledger.entries)).toContain("1006331");
  });

  it("finds exactly the last dozen mugs after they are removed from the ledger (replay)", async () => {
    const s = setup();
    await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    const keys = Object.keys(ledger.entries);
    const dozen = keys.slice(-12);
    for (const k of dozen) delete ledger.entries[k];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    s.clock.advance(DAY);
    const r = await s.run("detect");
    expect(r).toMatchObject({ ok: true, seeded: false, new: 12, candidates: 12 });
    const cands = s.STATE.json("candidates.json") as Candidates;
    expect(Object.keys(cands.items).sort()).toEqual([...dozen].sort());
    // and a third run finds nothing new
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ new: 0 });
  });

  it("does not call a renamed handle with a known article number a new mug", async () => {
    const s = setup();
    await s.run("detect");
    const xml = fixture("products-default.xml").replace("moomin-mug-0-3l-adventure-move<", "moomin-mug-0-3l-adventure-move-renamed<");
    s.shop.routes[MARKET_URL[""]] = { body: xml };
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ ok: true, new: 0 });
  });

  it("holds everything when too many mugs look new at once", async () => {
    const s = setup();
    await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    for (const k of Object.keys(ledger.entries).slice(0, ANOMALY_NEW + 1)) delete ledger.entries[k];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    const before = s.STATE.objects.get("ledger.json")!.body;
    s.clock.advance(DAY);
    const r = await s.run("detect");
    expect(r).toMatchObject({ ok: true, new: 0, held: ANOMALY_NEW + 1 });
    expect(s.STATE.objects.get("ledger.json")!.body).toBe(before);
    expect(s.STATE.json("candidates.json")).toBeUndefined();
    expect([...s.STATE.objects.keys()].some((k) => k.startsWith("digest/"))).toBe(true);
  });

  /** Seeds, then lists one mug as new without its photo (so without an article number). */
  async function newMugWithoutPhoto(s: ReturnType<typeof setup>) {
    await s.run("detect");
    const xml = fixture("products-default.xml");
    const add = (body: string) => xml.replace("</urlset>", `<url><loc>${B}/products/moomin-mug-test-new</loc>${body}</url></urlset>`);
    s.shop.routes[MARKET_URL[""]] = { body: add("") };
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ new: 1 });
    return add;
  }

  it("takes over the photo and article number a candidate gets later", async () => {
    const s = setup();
    const add = await newMugWithoutPhoto(s);
    const image = "https://cdn.shopify.com/s/files/1/files/9999999_a.jpg";
    s.shop.routes[MARKET_URL[""]] = { body: add(`<image:image><image:loc>${image}</image:loc><image:title>Test</image:title></image:image>`) };
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ new: 0, candidates: 1 });
    expect(s.STATE.json("candidates.json").items["h:moomin-mug-test-new"]).toMatchObject({ art: "9999999", image, title: "Test" });
  });

  it("saves candidates before the ledger, so a failed write cannot lose a new mug", async () => {
    const s = setup();
    await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    const lost = Object.keys(ledger.entries)[0];
    delete ledger.entries[lost];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    const put = s.STATE.put.bind(s.STATE);
    s.STATE.put = async (key, ...rest) => {
      if (key === "ledger.json") throw new Error("R2 down");
      return put(key, ...rest);
    };
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ ok: false });
    expect(Object.keys(s.STATE.json("candidates.json").items)).toEqual([lost]);
    const first = s.STATE.json("candidates.json").items[lost].first;
    s.STATE.put = put;
    s.clock.advance(DAY);
    expect(await s.run("detect")).toMatchObject({ ok: true, candidates: 1 });
    expect(s.STATE.json("candidates.json").items[lost].first).toBe(first);
  });

  it("does not trust a sitemap with far too few products", async () => {
    const s = setup();
    s.shop.routes[MARKET_URL[""]] = { body: fixture("products-no-no.xml") };
    const r = await s.run("detect");
    expect(r.ok).toBe(false);
    expect(s.STATE.objects.has("ledger.json")).toBe(false);
  });

  it("sends our User-Agent on every request and never asks for a disallowed path", async () => {
    const s = setup();
    await s.run("detect");
    expect(s.shop.calls.length).toBe(3); // robots.txt, index, default sitemap
    for (const c of s.shop.calls) expect(c.headers["User-Agent"]).toBe(UA);
    expect(s.shop.calls.map((c) => c.url)).toEqual([`${B}/robots.txt`, `${B}/sitemap.xml`, MARKET_URL[""]]);
  });

  it("reads robots.txt from the cache on the second day, and again after 24 h", async () => {
    const s = setup();
    await s.run("detect");
    s.clock.advance(60_000);
    await s.run("detect");
    expect(s.shop.calls.filter((c) => c.url.endsWith("robots.txt")).length).toBe(1);
    s.clock.advance(DAY);
    await s.run("detect");
    expect(s.shop.calls.filter((c) => c.url.endsWith("robots.txt")).length).toBe(2);
  });
});

describe("run bookkeeping", () => {
  it("writes only status.json to the public bucket, with a heartbeat per job", async () => {
    const s = setup();
    await s.run("detect");
    await s.run("confirm");
    await s.run("build");
    expect([...new Set(s.PUBLIC.writes)]).toEqual(["status.json"]);
    const st = s.PUBLIC.json("status.json");
    expect(st).toMatchObject({ schema: 1, publish: "off", images: "auto" });
    expect(Object.keys(st.jobs).sort()).toEqual(["build", "confirm", "detect"]);
    expect(st.jobs.detect.ok).toBe(true);
    expect(JSON.stringify(st)).not.toMatch(/@/);
  });

  it("stays off whatever PUBLISH says", async () => {
    const e = makeEnv({ PUBLISH: "live" });
    const shop = makeShop(normalRoutes());
    await runJob("detect", e.env, deps(shop, new Clock()));
    expect([...new Set(e.PUBLIC.writes)]).toEqual(["status.json"]);
    expect(e.PUBLIC.json("status.json").publish).toBe("off");
  });

  it("skips a run while another holds the lock, and takes it after 30 minutes", async () => {
    const s = setup();
    s.STATE.objects.set("lock.json", { body: JSON.stringify({ holder: "x", expires: s.clock.t + 10 * 60_000 }), etag: "l1" });
    const r = await s.run("detect");
    expect(r.note).toMatch(/lock/);
    expect(s.shop.calls.length).toBe(0);
    s.clock.advance(31 * 60_000);
    expect(await s.run("detect")).toMatchObject({ seeded: true });
    expect(s.STATE.objects.has("lock.json")).toBe(false);
  });

  it("records an error in status.json instead of throwing, and frees the lock", async () => {
    const s = setup();
    s.shop.routes[`${B}/robots.txt`] = () => {
      throw new Error("boom");
    };
    const r = await s.run("detect");
    expect(r.ok).toBe(false);
    expect(s.PUBLIC.json("status.json").jobs.detect.ok).toBe(false);
    expect(s.STATE.objects.has("lock.json")).toBe(false);
  });

  it("keeps the time of the last good run through skipped, held, blocked and no-op runs", async () => {
    const s = setup();
    const health = () => s.PUBLIC.json("status.json").health;
    await s.run("detect");
    await s.run("confirm"); // nothing waiting: that is all the work there is
    await s.run("build");
    const good = health();
    expect(good).toMatchObject({ detect: expect.any(String), confirm: expect.any(String), since: expect.any(String) });
    expect(good.build).toBeUndefined();

    s.clock.advance(DAY);
    s.STATE.objects.set("lock.json", { body: JSON.stringify({ holder: "x", expires: s.clock.t + 60_000 }), etag: "l1" });
    await s.run("detect");
    expect(health()).toEqual(good);
    s.STATE.objects.delete("lock.json");

    const ledger = s.STATE.json("ledger.json") as Ledger;
    for (const k of Object.keys(ledger.entries).slice(0, ANOMALY_NEW + 1)) delete ledger.entries[k];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    await s.run("detect");
    expect(health()).toEqual(good);
    expect(s.PUBLIC.json("status.json").jobs.detect.held).toBe(ANOMALY_NEW + 1);

    s.shop.routes[`${B}/sitemap.xml`] = { status: 429 };
    await s.run("detect");
    expect(health()).toEqual(good);
  });

  it("does not call a confirm run good when a market is missing", async () => {
    const s = setup();
    await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    delete ledger.entries[Object.keys(ledger.entries)[0]];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    s.clock.advance(DAY);
    await s.run("detect");
    s.shop.routes[MARKET_URL["fi-fi"]] = { status: 500 };
    expect(await s.run("confirm")).toMatchObject({ note: "fi-fi: status 500" });
    expect(s.PUBLIC.json("status.json").health.confirm).toBeUndefined();
  });

  it("keeps an open breaker when the job throws later", async () => {
    const s = setup();
    await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    delete ledger.entries[Object.keys(ledger.entries)[0]];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    s.clock.advance(DAY);
    await s.run("detect");
    s.shop.routes[MARKET_URL["no-no"]] = { status: 429 };
    const put = s.STATE.put.bind(s.STATE);
    s.STATE.put = async (key, ...rest) => {
      if (key === "candidates.json") throw new Error("R2 down");
      return put(key, ...rest);
    };
    const r = await s.run("confirm");
    expect(r.note).toMatch(/R2 down/);
    expect(Object.keys(s.STATE.json("breaker.json").hosts)).toEqual(["www.moominarabia.com"]);
    expect(Object.keys(s.PUBLIC.json("status.json").breaker)).toEqual(["www.moominarabia.com"]);
  });

  /** A breaker whose wait has just ended, with `level` trips behind it. */
  const expired = (s: ReturnType<typeof setup>, level: number) =>
    s.STATE.objects.set("breaker.json", {
      body: JSON.stringify({ hosts: { "www.moominarabia.com": { until: s.clock.t - 1000, level, reason: "x", at: 0 } } }),
      etag: "b",
    });

  it("backs off across runs although robots.txt answers 200", async () => {
    const s = setup(normalRoutes({ [`${B}/sitemap.xml`]: { status: 429 } }));
    const start = s.clock.t;
    for (let d = 0; d < 30; d++) {
      s.clock.t = start + d * DAY + (d % 2) * 2000;
      await s.run("detect");
    }
    expect(s.STATE.json("breaker.json").hosts["www.moominarabia.com"].level).toBeGreaterThanOrEqual(5);
    expect(s.shop.calls.length).toBeLessThanOrEqual(12);
  });

  it("closes an ended breaker only after a page was served", async () => {
    const s = setup();
    expired(s, 2);
    await s.run("detect");
    expect(s.STATE.json("breaker.json").hosts).toEqual({});
  });

  it("does not lose the breaker when R2 refuses a second write within a second", async () => {
    const s = setup(normalRoutes({ [`${B}/sitemap.xml`]: { status: 429, headers: { "retry-after": "432000" } } }));
    expired(s, 2);
    const put = s.STATE.put.bind(s.STATE);
    const last: Record<string, number> = {};
    s.STATE.put = async (key, ...rest) => {
      if (last[key] !== undefined && s.clock.t - last[key] < 1000) throw new Error("put: 429");
      last[key] = s.clock.t;
      return put(key, ...rest);
    };
    last["breaker.json"] = s.clock.t; // the key was written just now
    await s.run("detect");
    expect(s.STATE.json("breaker.json").hosts["www.moominarabia.com"].level).toBe(3);
    const n = s.shop.calls.length;
    s.clock.advance(600_000);
    await s.run("detect");
    expect(s.shop.calls.length).toBe(n);
  });

  it("writes the digest and frees the lock when the status write fails", async () => {
    const s = setup();
    s.PUBLIC.put = async () => {
      throw new Error("R2 down");
    };
    await s.run("detect");
    expect(s.STATE.objects.has("lock.json")).toBe(false);
    const digest = [...s.STATE.objects.entries()].find(([k]) => k.startsWith("digest/"))![1].body;
    expect(digest).toMatch(/status write failed/);
    expect(digest).toMatch(/ledger seeded/);
  });

  it("maps a cron string to its job", () => {
    const env = { CRON_DETECT: "a", CRON_CONFIRM: "b", CRON_BUILD: "c" };
    expect([jobFor("a", env), jobFor("b", env), jobFor("c", env), jobFor("d", env)]).toEqual(["detect", "confirm", "build", null]);
  });

  it("stays far under the subrequest limit", async () => {
    const s = setup();
    const a = await s.run("detect");
    const ledger = s.STATE.json("ledger.json") as Ledger;
    for (const k of Object.keys(ledger.entries).slice(-3)) delete ledger.entries[k];
    s.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
    s.clock.advance(DAY);
    const b = await s.run("detect");
    const c = await s.run("confirm");
    for (const r of [a, b, c]) expect(r.subrequests as number).toBeLessThan(25);
  });
});
