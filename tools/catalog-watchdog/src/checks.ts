export interface Alert {
  key: string;
  subject: string;
  body: string;
  /** Hours before the same alert may be sent again. */
  resendHours: number;
  /** Set on "version went down": the version to accept once the owner has been told. */
  newVersion?: number;
}

export interface Bucketish {
  get(key: string): Promise<{ text(): Promise<string>; arrayBuffer(): Promise<ArrayBuffer> } | null>;
  head(key: string): Promise<{ size: number } | null>;
}

export interface WatchState {
  firstSeen?: string;
  lastVersion?: number;
  sent: Record<string, number>;
  testId?: string;
}

const DAY = 86400000;

/** The heartbeat is status.json in the public bucket. No file yet counts from the day the watchdog first looked. */
export async function checkHeartbeat(pub: Bucketish, st: WatchState, now: number, staleDays: number): Promise<Alert | null> {
  const o = await pub.get("status.json");
  let since: number;
  let what: string;
  if (o) {
    try {
      const j = JSON.parse(await o.text()) as { updated?: string };
      since = Date.parse(j.updated ?? "");
      if (!Number.isFinite(since)) throw new Error("no date");
      what = `last heartbeat ${j.updated}`;
    } catch {
      since = now - (staleDays + 1) * DAY;
      what = "status.json does not parse";
    }
  } else {
    since = Date.parse(st.firstSeen ?? "") || now;
    what = `no status.json since the watchdog first looked (${st.firstSeen})`;
  }
  if (now - since < staleDays * DAY) return null;
  return {
    key: "heartbeat",
    subject: "Mukihylly catalog: no heartbeat",
    body: `The catalog Worker has not reported for ${staleDays} days or more (${what}).\nWhat to do: in the Cloudflare dashboard, check that the Worker mukihylly-catalog still has its cron triggers, and look at its logs.\n`,
    resendHours: 7 * 24,
  };
}

const DIGEST = "npx wrangler r2 object get mukihylly-catalog-state/digest/YYYY-Www.md --remote --pipe";

interface Heartbeat {
  jobs?: Partial<Record<"detect" | "confirm", { note?: string; held?: number }>>;
  health?: { since?: string; detect?: string; confirm?: string };
  breaker?: Record<string, string>;
}

/**
 * The jobs behind the heartbeat: new mugs held back, and no good detect or confirm run for `goodDays` days.
 * A status.json without `health` (an older Worker) is only checked for held mugs.
 */
export async function checkJobs(pub: Bucketish, now: number, goodDays: number): Promise<Alert[]> {
  const o = await pub.get("status.json");
  if (!o) return [];
  let s: Heartbeat;
  try {
    s = JSON.parse(await o.text()) as Heartbeat;
  } catch {
    return []; // checkHeartbeat reports that
  }
  const out: Alert[] = [];
  const held = s?.jobs?.detect?.held ?? 0;
  if (held > 0) {
    out.push({
      key: "held",
      subject: "Mukihylly catalog: new mugs are held back",
      body:
        `${held} mugs looked new at once, which is over the limit, so none were recorded. This repeats every day until you act.\n` +
        `What to do:\n1. Read the list in this week's digest: ${DIGEST}\n` +
        `2. If they are real new mugs, ask an agent to raise the limit for one run.\n` +
        `3. If the shop only changed its sitemap, delete the ledger so the next run starts over (those mugs then count as old): ` +
        `npx wrangler r2 object delete mukihylly-catalog-state/ledger.json --remote\n`,
      resendHours: 7 * 24,
    });
  }
  if (!s?.health) return out;
  for (const job of ["detect", "confirm"] as const) {
    if (job === "detect" && held > 0) continue; // same cause
    const last = s.health[job];
    const since = Date.parse(last ?? s.health.since ?? "");
    if (!Number.isFinite(since) || now - since < goodDays * DAY) continue;
    const shut = Object.entries(s.breaker ?? {}).map(([h, t]) => `${h} until ${t}`);
    const what = job === "detect" ? "The search for new mugs" : "The second check of new mugs";
    out.push({
      key: job,
      subject: `Mukihylly catalog: ${job} has stopped working`,
      body:
        `${what} has not worked for ${goodDays} days or more (${last ? `last good run ${last}` : `no good run since ${s.health.since}`}).\n` +
        `Last result: ${String(s.jobs?.[job]?.note ?? "no note").slice(0, 200)}\n` +
        (shut.length
          ? `The shop refused us and we are waiting: ${shut.join(", ")}. Do not force a run. If this mail comes again next week, ask an agent to look.\n`
          : `What to do: ask an agent to look at the logs of the Worker mukihylly-catalog. Digest: ${DIGEST}\n`),
      resendHours: 7 * 24,
    });
  }
  return out;
}

async function sha256Hex(buf: ArrayBuffer): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", buf));
  return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
}

type ManifestResult = { alert: Alert | null; version?: number };

const bad = (why: string): ManifestResult => ({
  alert: {
    key: "manifest",
    subject: "Mukihylly catalog: live manifest is broken",
    body: `Phones may not be able to update the catalog: ${why}.\nWhat to do: run publish.py status. If it confirms the problem, run publish.py rollback once (a second rollback can bring the bad catalog back).\n`,
    resendHours: 24,
  },
});

/** Does the live manifest hold together: schema, version not going down, every file there with its size, catalog hash right. */
export async function checkManifest(pub: Bucketish, st: WatchState): Promise<ManifestResult> {
  // A check that throws (a null where an object belongs) must not stop the other alerts.
  try {
    return await inspectManifest(pub, st);
  } catch (e) {
    return bad(`the manifest check itself failed (${String(e).slice(0, 120)})`);
  }
}

async function inspectManifest(pub: Bucketish, st: WatchState): Promise<ManifestResult> {
  const o = await pub.get("manifest.json");
  if (!o) return bad("manifest.json is missing");
  let m: { schema?: number; version?: number; files?: Record<string, { url?: string; bytes?: number; sha256?: string }> };
  try {
    m = JSON.parse(await o.text());
  } catch {
    return bad("manifest.json does not parse");
  }
  if (m.schema !== 1 || !Number.isInteger(m.version) || !m.files) return bad("manifest.json has the wrong shape");
  for (const [name, f] of Object.entries(m.files)) {
    if (!f.url || /[\/\\]|\.\./.test(f.url)) return bad(`file ${name} has no usable url`);
    const h = await pub.head(f.url);
    if (!h) return bad(`file ${name} (${f.url}) is missing`);
    if (typeof f.bytes === "number" && h.size !== f.bytes) return bad(`file ${name} has ${h.size} bytes, the manifest says ${f.bytes}`);
  }
  const cat = m.files.catalog;
  if (cat?.url && cat.sha256) {
    const c = await pub.get(cat.url);
    if (!c || (await sha256Hex(await c.arrayBuffer())) !== cat.sha256) return bad("the catalog file does not match its hash");
  }
  const version = m.version as number;
  if (st.lastVersion !== undefined && version < st.lastVersion) {
    return {
      version,
      alert: {
        key: "manifest",
        subject: "Mukihylly catalog: live catalog version went down",
        body: `The live catalog went from version ${st.lastVersion} to ${version}. Its files are all there.\nIf you just ran publish.py rollback, this is expected: do nothing. Otherwise run publish.py status.\n`,
        resendHours: 24,
        newVersion: version,
      },
    };
  }
  return { alert: null, version };
}
