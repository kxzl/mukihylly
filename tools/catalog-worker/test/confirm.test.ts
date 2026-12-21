import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { EXPIRE_MS } from "../src/confirm";
import { runJob } from "../src/run";
import { takeLock, Budget, Store } from "../src/store";
import type { Candidates, Ledger } from "../src/types";
import { Clock, FakeBucket, deps, fixture, makeEnv, makeShop, MARKET_URL, normalRoutes } from "./helpers";
import { join } from "node:path";

/** A localized fixture without the entry whose image file is `image`. */
function withoutMug(market: string, image: string): string {
  const file = image.split("?")[0].split("/").pop()!;
  return fixture(`products-${market}.xml`).split("</url>\n").filter((b) => !b.includes(`/${file}`)).join("</url>\n");
}

const DAY = 24 * 3600 * 1000;
const MIN = 60_000;

async function withCandidates(n = 2, routes = normalRoutes()) {
  const e = makeEnv();
  const shop = makeShop(routes);
  const clock = new Clock();
  const run = (j: "detect" | "confirm") => runJob(j, e.env, deps(shop, clock));
  await run("detect");
  const ledger = e.STATE.json("ledger.json") as Ledger;
  const gone = Object.keys(ledger.entries).slice(-n);
  for (const k of gone) delete ledger.entries[k];
  e.STATE.objects.get("ledger.json")!.body = JSON.stringify(ledger);
  clock.advance(DAY);
  await run("detect");
  clock.advance(10 * MIN);
  const cands = () => e.STATE.json("candidates.json") as Candidates;
  return { ...e, shop, clock, run, gone, cands };
}

describe("confirm", () => {
  it("does nothing without candidates and makes no request", async () => {
    const e = makeEnv();
    const shop = makeShop(normalRoutes());
    const r = await runJob("confirm", e.env, deps(shop, new Clock()));
    expect(r).toMatchObject({ ok: true, checked: 0 });
    expect(shop.calls.length).toBe(0);
  });

  it("confirms a candidate on two observations 24 h apart, each with at least 3 of 4 markets", async () => {
    const t = await withCandidates(2);
    const before = t.shop.calls.length;
    const r1 = await t.run("confirm");
    expect(r1).toMatchObject({ ok: true, checked: 2, confirmed: 0, waiting: 2 });
    // robots cached, index + 4 market sitemaps
    expect(t.shop.calls.length - before).toBe(5);
    for (const k of t.gone) expect(t.cands().items[k].obs).toEqual([{ t: expect.any(Number), present: 4, of: 4 }]);
    t.clock.advance(DAY - 10 * MIN + 10 * MIN); // next day, same minute
    const r2 = await t.run("confirm");
    expect(r2).toMatchObject({ confirmed: 2, waiting: 0 });
    for (const k of t.gone) expect(t.cands().items[k].confirmed).toBeTruthy();
    // confirmed candidates are not looked at again
    const n = t.shop.calls.length;
    await t.run("confirm");
    expect(t.shop.calls.length).toBe(n);
  });

  it("takes about a quarter hour of wall time but pauses between market requests", async () => {
    const t = await withCandidates(1);
    const t0 = t.clock.t;
    await t.run("confirm");
    expect(t.clock.t - t0).toBe(4 * 10_000); // four pauses of 10 s (the fake clock)
  });

  it("does not count two runs less than 24 h apart as two observations", async () => {
    const t = await withCandidates(1);
    await t.run("confirm");
    t.clock.advance(21 * 3600 * 1000);
    const r = await t.run("confirm");
    expect(r.confirmed).toBe(0);
    expect(t.cands().items[t.gone[0]].obs.length).toBe(2);
    const k = t.gone[0];
    const c = t.cands().items[k];
    expect(c.confirmed).toBeUndefined();
  });

  it("does not confirm a mug that only 2 of 4 markets list", async () => {
    const t = await withCandidates(1);
    const k = t.gone[0];
    const strip = (name: string) => withoutMug(name, t.cands().items[k].image!);
    t.shop.routes[MARKET_URL["no-no"]] = { body: strip("no-no") };
    t.shop.routes[MARKET_URL["sv-se"]] = { body: strip("sv-se") };
    await t.run("confirm");
    t.clock.advance(DAY);
    await t.run("confirm");
    const c = t.cands().items[k];
    expect(c.obs.map((o) => o.present)).toEqual([2, 2]);
    expect(c.confirmed).toBeUndefined();
  });

  it("confirms with exactly 3 of 4 markets", async () => {
    const t = await withCandidates(1);
    const k = t.gone[0];
    t.shop.routes[MARKET_URL["fi-fi"]] = { body: withoutMug("fi-fi", t.cands().items[k].image!) };
    await t.run("confirm");
    t.clock.advance(DAY);
    await t.run("confirm");
    expect(t.cands().items[k].confirmed).toBeTruthy();
  });

  it("records no observation when a market does not answer, and stops on a block", async () => {
    const t = await withCandidates(1);
    t.shop.routes[MARKET_URL["sv-se"]] = { status: 500 };
    const r = await t.run("confirm");
    expect(r.ok).toBe(true);
    expect(t.cands().items[t.gone[0]].obs).toEqual([]);
    t.shop.routes[MARKET_URL["sv-se"]] = { status: 403 };
    const n = t.shop.calls.length;
    const r2 = await t.run("confirm");
    expect(r2.ok).toBe(false);
    const asked = t.shop.calls.slice(n).map((c) => c.url);
    expect(asked).not.toContain(MARKET_URL["en-gb"]); // no more requests to the host after the 403
    expect(t.cands().items[t.gone[0]].obs).toEqual([]);
  });

  it("lets a candidate expire after 30 days", async () => {
    const t = await withCandidates(1);
    t.clock.advance(EXPIRE_MS + DAY);
    const r = await t.run("confirm");
    expect(r).toMatchObject({ expired: 1, waiting: 0 });
    expect(t.cands().items[t.gone[0]].expired).toBeTruthy();
  });

  it("never writes anything but status.json to the public bucket", async () => {
    const t = await withCandidates(2);
    await t.run("confirm");
    t.clock.advance(DAY);
    await t.run("confirm");
    expect([...new Set(t.PUBLIC.writes)]).toEqual(["status.json"]);
    const digest = [...t.STATE.objects.entries()].find(([k]) => k.startsWith("digest/"))![1].body;
    expect(digest).toMatch(/new candidate/);
    expect(digest).toMatch(/confirmed/);
  });

  it("uses fewer than 25 subrequests in a confirm run", async () => {
    const t = await withCandidates(3);
    const r = await t.run("confirm");
    expect(r.subrequests as number).toBeLessThan(25);
    expect(r.requests).toBe(5);
  });
});

describe("lock", () => {
  it("is refused while held and conditional on the etag", async () => {
    const b = new FakeBucket();
    const s = new Store(b as unknown as R2Bucket, new Budget(50));
    const rel = await takeLock(s, "a", 1000);
    expect(rel).not.toBeNull();
    expect(await takeLock(s, "b", 2000)).toBeNull();
    await rel!();
    expect(await takeLock(s, "b", 2000)).not.toBeNull();
  });
});

describe("repository hygiene", () => {
  const dir = join(import.meta.dirname, "..");
  const toml = readFileSync(join(dir, "wrangler.toml"), "utf8");
  it("keeps the crons and the CRON_* vars in sync, staggered by 10 minutes", () => {
    const crons = [...toml.matchAll(/^\s*(?:crons = \[)?"([^"]+\* \* \*)"/gm)].map((m) => m[1]);
    expect(crons).toEqual(["30 4 * * *", "40 4 * * *", "50 4 * * *"]);
    for (const [name, c] of [["CRON_DETECT", crons[0]], ["CRON_CONFIRM", crons[1]], ["CRON_BUILD", crons[2]]]) {
      expect(toml).toMatch(new RegExp(`^${name} = "${c.replaceAll("*", "\\*")}"`, "m"));
    }
  });
  it("binds both buckets, publishes nothing and uses the agreed User-Agent", () => {
    expect(toml).toMatch(/bucket_name = "mukihylly-catalog-public"/);
    expect(toml).toMatch(/bucket_name = "mukihylly-catalog-state"/);
    expect(toml).toMatch(/^PUBLISH = "off"/m);
    expect(toml).toMatch(/^UA = "mukihylly-catalog-tool\/0\.1 \(\+https:\/\/github\.com\/kxzl\/mukihylly\)"/m);
  });
  it("keeps email addresses out of the source", () => {
    for (const f of ["wrangler.toml", "src/index.ts", "src/run.ts", "src/status.ts"]) {
      expect(readFileSync(join(dir, f), "utf8")).not.toMatch(/[\w.+-]+@[\w-]+\.[a-z]{2,}/i);
    }
  });
});
