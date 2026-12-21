import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it, vi } from "vitest";
import { runWatchdog, type Cfg, type Io, type Mail } from "../src/run";
import type { WatchState } from "../src/checks";

const DAY = 86400000;
const T0 = Date.parse("2026-12-22T07:20:00Z");

class Pub {
  files = new Map<string, string | Uint8Array>();
  async get(k: string) {
    const v = this.files.get(k);
    if (v === undefined) return null;
    const buf = typeof v === "string" ? new TextEncoder().encode(v) : v;
    return { text: async () => new TextDecoder().decode(buf), arrayBuffer: async () => buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength) as ArrayBuffer };
  }
  async head(k: string) {
    const v = this.files.get(k);
    return v === undefined ? null : { size: typeof v === "string" ? new TextEncoder().encode(v).length : v.length };
  }
}

function good(pub: Pub, version = 9004) {
  const cat = JSON.stringify({ v: version });
  pub.files.set(`catalog.v${version}.json`, cat);
  pub.files.set("pack.bin", new Uint8Array(10));
  pub.files.set(
    "manifest.json",
    JSON.stringify({
      schema: 1,
      version,
      files: {
        catalog: { url: `catalog.v${version}.json`, bytes: cat.length, sha256: createHash("sha256").update(cat).digest("hex") },
        images: { url: "pack.bin", bytes: 10, sha256: "x" },
      },
    }),
  );
}

function rig(over: Partial<Cfg> = {}, withSend = true) {
  const pub = new Pub();
  const mails: Mail[] = [];
  const broken = { code: "" }; // set to make every send fail with this code
  const digest: string[] = [];
  let state: WatchState | null = null;
  let now = T0;
  const io: Io = {
    pub,
    getState: async () => (state ? { st: structuredClone(state) } : null),
    putState: async (s) => void (state = structuredClone(s)),
    appendDigest: async (l) => void digest.push(...l),
    send: withSend
      ? async (mail) => {
          if (broken.code) throw Object.assign(new Error("send failed"), { code: broken.code });
          mails.push(mail);
        }
      : undefined,
    now: () => now,
  };
  const cfg: Cfg = { staleDays: 10, goodDays: 4, testId: "", to: "owner@example.invalid", from: "dog@example.invalid", ...over };
  return { pub, mails, broken, digest, cfg, io, run: () => runWatchdog(cfg, io), advance: (ms: number) => (now += ms), get state() { return state; } };
}

const fresh = (pub: Pub, ms: number) => pub.files.set("status.json", JSON.stringify({ schema: 1, updated: new Date(ms).toISOString() }));

describe("watchdog", () => {
  it("stays quiet when the heartbeat is fresh and the manifest is sound", async () => {
    const r = rig();
    good(r.pub);
    fresh(r.pub, T0 - DAY);
    expect(await r.run()).toEqual({ alerts: [], sent: [], failed: [] });
    expect(r.mails).toEqual([]);
  });

  it("alerts when the heartbeat is 10 days old, then at most once a week", async () => {
    const r = rig();
    good(r.pub);
    fresh(r.pub, T0 - 11 * DAY);
    expect((await r.run()).sent).toEqual(["heartbeat"]);
    r.advance(DAY);
    expect((await r.run()).sent).toEqual([]);
    r.advance(7 * DAY);
    expect((await r.run()).sent).toEqual(["heartbeat"]);
    expect(r.mails.length).toBe(2);
  });

  it("does not alert about a missing status.json until 10 days after it first looked", async () => {
    const r = rig();
    good(r.pub);
    expect((await r.run()).alerts).toEqual([]);
    r.advance(9 * DAY);
    expect((await r.run()).alerts).toEqual([]);
    r.advance(2 * DAY);
    expect((await r.run()).sent).toEqual(["heartbeat"]);
  });

  it.each([
    ["a missing manifest", (p: Pub) => p.files.delete("manifest.json")],
    ["a manifest that does not parse", (p: Pub) => p.files.set("manifest.json", "{nope")],
    ["a wrong schema", (p: Pub) => p.files.set("manifest.json", JSON.stringify({ schema: 2, version: 1, files: {} }))],
    ["a missing file", (p: Pub) => p.files.delete("pack.bin")],
    ["a file of the wrong size", (p: Pub) => p.files.set("pack.bin", new Uint8Array(11))],
    ["a catalog with the wrong hash", (p: Pub) => p.files.set("catalog.v9004.json", '{"v":9005}')],
  ])("alerts on %s", async (_n, break_) => {
    const r = rig();
    good(r.pub);
    fresh(r.pub, T0);
    break_(r.pub);
    expect((await r.run()).sent).toEqual(["manifest"]);
    expect(r.mails[0].subject).toBe("Mukihylly catalog: live manifest is broken");
  });

  it.each(["null", '{"schema":1,"version":1,"files":{"catalog":null}}'])("calls the manifest %s broken and still sends the other alerts", async (m) => {
    const r = rig();
    r.pub.files.set("manifest.json", m);
    fresh(r.pub, T0 - 20 * DAY);
    expect((await r.run()).sent).toEqual(["heartbeat", "manifest"]);
  });

  it("resends the daily alert every day although the cron start jitters", async () => {
    const r = rig();
    fresh(r.pub, T0);
    const sent: number[] = [];
    let jitter = 0;
    for (const next of [9000, 4000, 7000, 2000, 8000, 3000]) {
      sent.push((await r.run()).sent.length);
      r.advance(DAY + next - jitter);
      jitter = next;
    }
    expect(sent).toEqual([1, 1, 1, 1, 1, 1]);
  });

  it("reports a lower version once, then takes it as normal but still checks the files", async () => {
    const r = rig();
    good(r.pub, 9010);
    fresh(r.pub, T0);
    await r.run();
    r.advance(DAY);
    fresh(r.pub, T0 + DAY);
    good(r.pub, 9004);
    expect((await r.run()).sent).toEqual(["manifest"]);
    r.advance(DAY);
    fresh(r.pub, T0 + 2 * DAY);
    expect((await r.run()).sent).toEqual([]);
    r.pub.files.delete("pack.bin");
    expect((await r.run()).sent).toEqual(["manifest"]);
  });

  it("is off without the secrets: nothing is sent, the digest says so, and it alerts once they exist", async () => {
    const r = rig({ to: undefined, from: undefined });
    fresh(r.pub, T0);
    await r.run();
    expect(r.mails).toEqual([]);
    expect(r.digest.join("\n")).toMatch(/ALERT NOT SENT/);
    const n = r.digest.length;
    r.advance(3600_000);
    await r.run();
    expect(r.digest.length).toBe(n); // not repeated within a day
    r.cfg.to = "owner@example.invalid";
    r.cfg.from = "dog@example.invalid";
    r.advance(3600_000);
    expect((await r.run()).sent).toEqual(["manifest"]);
  });

  it("is off when the send binding is missing, even with secrets", async () => {
    const r = rig({}, false);
    fresh(r.pub, T0);
    expect((await r.run()).sent).toEqual([]);
  });

  it("sends a test mail once per TEST_MAIL_ID", async () => {
    const r = rig({ testId: "t1" });
    good(r.pub);
    fresh(r.pub, T0);
    expect((await r.run()).sent).toEqual(["test"]);
    expect((await r.run()).sent).toEqual([]);
    r.cfg.testId = "t2";
    expect((await r.run()).sent).toEqual(["test"]);
    expect(r.mails.map((m) => m.subject)).toEqual(["watchdog test", "watchdog test"]);
  });

  it("keeps state and digest when a mail fails, logs the code, and tries again next run", async () => {
    const r = rig({ testId: "t1" });
    good(r.pub, 9010);
    fresh(r.pub, T0);
    await r.run();
    good(r.pub, 9004);
    r.cfg.testId = "t2";
    r.broken.code = "E_EMAIL_SENDING_NOT_READY";
    const log = vi.spyOn(console, "error").mockImplementation(() => {});
    r.advance(DAY);
    expect(await r.run()).toEqual({ alerts: ["manifest"], sent: [], failed: ["manifest", "test"] });
    expect(log.mock.calls.join("\n")).toMatch(/E_EMAIL_SENDING_NOT_READY/);
    log.mockRestore();
    expect(r.digest.join("\n")).toMatch(/MAIL FAILED \(E_EMAIL_SENDING_NOT_READY\)/);
    expect(r.state).toMatchObject({ lastVersion: 9010, testId: "t1" });
    r.broken.code = "";
    r.advance(DAY);
    expect((await r.run()).sent).toEqual(["manifest", "test"]);
    expect(r.state).toMatchObject({ lastVersion: 9004, testId: "t2" });
    expect(r.mails.every((m) => m.to === "owner@example.invalid" && m.from === "dog@example.invalid")).toBe(true);
  });
});

describe("jobs behind the heartbeat", () => {
  const status = (pub: Pub, extra: Record<string, unknown>) =>
    pub.files.set("status.json", JSON.stringify({ schema: 1, updated: new Date(T0).toISOString(), jobs: {}, breaker: {}, ...extra }));
  const ago = (days: number) => new Date(T0 - days * DAY).toISOString();

  it("alerts when a job has had no good run for 4 days, then at most weekly", async () => {
    const r = rig();
    good(r.pub);
    status(r.pub, { health: { since: ago(20), detect: ago(5), confirm: ago(1) }, jobs: { detect: { note: "answered 429" } } });
    expect((await r.run()).sent).toEqual(["detect"]);
    expect(r.mails[0].text).toContain("answered 429");
    expect(r.mails[0].text).toMatch(/What to do/);
    r.advance(DAY);
    expect((await r.run()).sent).toEqual([]);
  });

  it("counts a job that was never good from the day the record began", async () => {
    const r = rig();
    good(r.pub);
    status(r.pub, { health: { since: ago(3) } });
    expect((await r.run()).alerts).toEqual([]);
    status(r.pub, { health: { since: ago(5), detect: ago(1) } });
    expect((await r.run()).sent).toEqual(["confirm"]);
  });

  it("alerts on held mugs, with the way out", async () => {
    const r = rig();
    good(r.pub);
    status(r.pub, { health: { since: ago(20), detect: ago(9), confirm: ago(0) }, jobs: { detect: { ok: true, held: 30 } } });
    expect((await r.run()).sent).toEqual(["held"]);
    expect(r.mails[0].text).toContain("ledger.json");
  });

  it("reads a status.json of the older Worker, which has no health", async () => {
    const r = rig();
    good(r.pub);
    status(r.pub, { jobs: { detect: { ok: true, at: ago(0) } } });
    expect((await r.run()).alerts).toEqual([]);
    status(r.pub, { jobs: { detect: { ok: true, held: 26 } } });
    expect((await r.run()).sent).toEqual(["held"]);
  });
});

describe("repository hygiene", () => {
  const dir = join(import.meta.dirname, "..");
  it("has no email address in the config or the source", () => {
    for (const f of ["wrangler.toml", "src/index.ts", "src/run.ts", "src/checks.ts"]) {
      // The one address allowed is our own sender.
      expect(readFileSync(join(dir, f), "utf8").replaceAll("alerts@alerts.slob.no", "")).not.toMatch(/[\w.+-]+@[\w-]+\.[a-z]{2,}/i);
    }
  });
  it("declares the send binding without a destination", () => {
    const t = readFileSync(join(dir, "wrangler.toml"), "utf8");
    expect(t).toMatch(/\[\[send_email\]\]\nname = "ALERT_MAIL"/);
    expect(t).not.toMatch(/^destination_address/m);
  });
});
