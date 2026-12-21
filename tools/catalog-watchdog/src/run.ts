import { checkHeartbeat, checkManifest, type Alert, type Bucketish, type WatchState } from "./checks";
import { buildMime } from "./mail";

export interface Cfg {
  staleDays: number;
  testId: string;
  to?: string;
  from?: string;
}

export interface Io {
  pub: Bucketish;
  getState(): Promise<{ st: WatchState } | null>;
  putState(st: WatchState): Promise<void>;
  appendDigest(lines: string[]): Promise<void>;
  /** Sends one raw mail; absent when alerts are off. */
  send?: (from: string, to: string, raw: string) => Promise<void>;
  now: () => number;
}

/** Alerts are on only when the owner has set both secrets. */
export function alertsOn(c: Cfg, io: Io): boolean {
  return Boolean(c.to && c.from && io.send);
}

export async function runWatchdog(cfg: Cfg, io: Io): Promise<{ alerts: string[]; sent: string[] }> {
  const now = io.now();
  const st: WatchState = (await io.getState())?.st ?? { sent: {} };
  st.sent ??= {};
  st.firstSeen ??= new Date(now).toISOString();
  const found: Alert[] = [];
  const hb = await checkHeartbeat(io.pub, st, now, cfg.staleDays);
  if (hb) found.push(hb);
  const mf = await checkManifest(io.pub, st);
  if (mf.alert) found.push(mf.alert);
  else if (mf.version !== undefined) st.lastVersion = Math.max(st.lastVersion ?? 0, mf.version);

  const on = alertsOn(cfg, io);
  const sent: string[] = [];
  const digest: string[] = [];
  for (const a of found) {
    const last = st.sent[a.key];
    const key = on ? a.key : `off:${a.key}`;
    const lastAt = on ? last : st.sent[key];
    if (lastAt && now - lastAt < a.resendHours * 3600 * 1000) continue;
    if (on) {
      await io.send!(cfg.from!, cfg.to!, buildMime(cfg.from!, cfg.to!, a.subject, a.body, new Date(now)));
      sent.push(a.key);
    } else {
      digest.push(`watchdog: ALERT NOT SENT (alerts are off, no ALERT_TO/ALERT_FROM): ${a.subject}: ${a.body.split("\n")[0]}`);
    }
    st.sent[key] = now;
  }
  if (cfg.testId && st.testId !== cfg.testId) {
    if (on) {
      await io.send!(cfg.from!, cfg.to!, buildMime(cfg.from!, cfg.to!, "watchdog test", "This is the test mail of the Mukihylly watchdog.\n", new Date(now)));
      st.testId = cfg.testId;
      sent.push("test");
    } else digest.push("watchdog: test mail wanted but alerts are off");
  }
  await io.putState(st);
  await io.appendDigest(digest);
  return { alerts: found.map((a) => a.key), sent };
}
