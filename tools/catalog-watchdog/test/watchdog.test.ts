import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { buildMime } from "../src/mail";
import { runWatchdog, type Cfg, type Io } from "../src/run";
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
  const mails: { from: string; to: string; raw: string }[] = [];
  const digest: string[] = [];
  let state: WatchState | null = null;
  let now = T0;
  const io: Io = {
    pub,
    getState: async () => (state ? { st: structuredClone(state) } : null),
    putState: async (s) => void (state = structuredClone(s)),
    appendDigest: async (l) => void digest.push(...l),
    send: withSend ? async (from, to, raw) => void mails.push({ from, to, raw }) : undefined,
    now: () => now,
  };
  const cfg: Cfg = { staleDays: 10, testId: "", to: "owner@example.invalid", from: "dog@example.invalid", ...over };
  return { pub, mails, digest, cfg, io, run: () => runWatchdog(cfg, io), advance: (ms: number) => (now += ms), get state() { return state; } };
}

const fresh = (pub: Pub, ms: number) => pub.files.set("status.json", JSON.stringify({ schema: 1, updated: new Date(ms).toISOString() }));

describe("watchdog", () => {
  it("stays quiet when the heartbeat is fresh and the manifest is sound", async () => {
    const r = rig();
    good(r.pub);
    fresh(r.pub, T0 - DAY);
    expect(await r.run()).toEqual({ alerts: [], sent: [] });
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
    expect(r.mails[0].raw).toMatch(/Subject: Mukihylly catalog: live manifest is broken/);
  });

  it("alerts when the version goes down, and resends after a day", async () => {
    const r = rig();
    good(r.pub, 9010);
    fresh(r.pub, T0);
    await r.run();
    r.advance(DAY);
    fresh(r.pub, T0 + DAY);
    good(r.pub, 9004);
    expect((await r.run()).sent).toEqual(["manifest"]);
    r.advance(3600_000);
    expect((await r.run()).sent).toEqual([]);
    r.advance(DAY);
    fresh(r.pub, T0 + 2 * DAY);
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
    expect(r.mails.map((m) => /Subject: (.*)\r/.exec(m.raw)![1])).toEqual(["watchdog test", "watchdog test"]);
  });
});

describe("mail", () => {
  it("builds a CRLF mime message and strips header injection", () => {
    const raw = buildMime("a@x.invalid", "b@y.invalid", "Hi\r\nBcc: z@z.invalid", "line1\nline2", new Date("2026-12-22T00:00:00Z"));
    expect(raw).toContain("Subject: Hi Bcc: z@z.invalid\r\n");
    expect(raw).not.toMatch(/\r\nBcc:/);
    expect(raw).toMatch(/\r\n\r\nline1\r\nline2$/);
    expect(raw).toMatch(/^From: a@x\.invalid\r\nTo: b@y\.invalid\r\n/);
  });
});

describe("repository hygiene", () => {
  const dir = join(import.meta.dirname, "..");
  it("has no email address in the config or the source", () => {
    for (const f of ["wrangler.toml", "src/index.ts", "src/run.ts", "src/checks.ts", "src/mail.ts"]) {
      expect(readFileSync(join(dir, f), "utf8")).not.toMatch(/[\w.+-]+@[\w-]+\.[a-z]{2,}/i);
    }
  });
  it("declares the send binding without a destination", () => {
    const t = readFileSync(join(dir, "wrangler.toml"), "utf8");
    expect(t).toMatch(/\[\[send_email\]\]\nname = "ALERT_MAIL"/);
    expect(t).not.toMatch(/^destination_address/m);
  });
});
