export interface Alert {
  key: string;
  subject: string;
  body: string;
  /** Hours before the same alert may be sent again. */
  resendHours: number;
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
    body: `The catalog Worker has not reported for ${staleDays} days or more (${what}).\nCheck the cron triggers of the Worker mukihylly-catalog in the Cloudflare dashboard.\n`,
    resendHours: 7 * 24,
  };
}

async function sha256Hex(buf: ArrayBuffer): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", buf));
  return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Does the live manifest hold together: schema, version not going down, every file there with its size, catalog hash right. */
export async function checkManifest(pub: Bucketish, st: WatchState): Promise<{ alert: Alert | null; version?: number }> {
  const bad = (why: string): { alert: Alert } => ({
    alert: {
      key: "manifest",
      subject: "Mukihylly catalog: live manifest is broken",
      body: `Phones may not be able to update the catalog: ${why}.\nRun: publish.py status, then publish.py rollback if needed.\n`,
      resendHours: 24,
    },
  });
  const o = await pub.get("manifest.json");
  if (!o) return bad("manifest.json is missing");
  let m: { schema?: number; version?: number; files?: Record<string, { url?: string; bytes?: number; sha256?: string }> };
  try {
    m = JSON.parse(await o.text());
  } catch {
    return bad("manifest.json does not parse");
  }
  if (m.schema !== 1 || !Number.isInteger(m.version) || !m.files) return bad("manifest.json has the wrong shape");
  if (st.lastVersion !== undefined && (m.version as number) < st.lastVersion) {
    return { ...bad(`the version went down from ${st.lastVersion} to ${m.version}`), version: m.version };
  }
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
  return { alert: null, version: m.version };
}
