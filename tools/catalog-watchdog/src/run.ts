import { checkHeartbeat, checkJobs, checkManifest, type Alert, type Bucketish, type WatchState } from "./checks";

export interface Cfg {
  staleDays: number;
  /** Days without a good detect or confirm run before an alert. */
  goodDays: number;
  testId: string;
  to?: string;
  from?: string;
}

export interface Mail {
  from: string;
  to: string;
  subject: string;
  text: string;
}

export interface Io {
  pub: Bucketish;
  getState(): Promise<{ st: WatchState } | null>;
  putState(st: WatchState): Promise<void>;
  appendDigest(lines: string[]): Promise<void>;
  /** Sends one mail; absent when alerts are off. */
  send?: (mail: Mail) => Promise<void>;
  now: () => number;
}

/** Alerts are on only when the recipient, the sender and the send binding are all there. */
export function alertsOn(c: Cfg, io: Io): boolean {
  return Boolean(c.to && c.from && io.send);
}

export async function runWatchdog(cfg: Cfg, io: Io): Promise<{ alerts: string[]; sent: string[]; failed: string[] }> {
  const now = io.now();
  const st: WatchState = (await io.getState())?.st ?? { sent: {} };
  st.sent ??= {};
  st.firstSeen ??= new Date(now).toISOString();
  const found: Alert[] = [];
  const hb = await checkHeartbeat(io.pub, st, now, cfg.staleDays);
  if (hb) found.push(hb);
  // With no heartbeat at all, the per-job alerts would only repeat it.
  else found.push(...(await checkJobs(io.pub, now, cfg.goodDays)));
  const mf = await checkManifest(io.pub, st);
  if (mf.alert) found.push(mf.alert);
  else if (mf.version !== undefined) st.lastVersion = Math.max(st.lastVersion ?? 0, mf.version);

  const on = alertsOn(cfg, io);
  const sent: string[] = [];
  const failed: string[] = [];
  const digest: string[] = [];

  /** A mail that fails is logged and left unmarked, so the next run tries it again. */
  const mail = async (key: string, subject: string, text: string): Promise<boolean> => {
    try {
      await io.send!({ from: cfg.from!, to: cfg.to!, subject, text });
      sent.push(key);
      return true;
    } catch (e) {
      // Only the code: an error message may carry the address.
      const code = (e as { code?: string }).code ?? (e as Error).name ?? "unknown";
      console.error(JSON.stringify({ mail_failed: key, code }));
      failed.push(key);
      digest.push(`watchdog: MAIL FAILED (${code}), will retry next run: ${subject}`);
      return false;
    }
  };

  for (const a of found) {
    const key = on ? a.key : `off:${a.key}`;
    const lastAt = st.sent[key];
    // One hour of slack: cron starts jitter, and an exact 24 h would skip every second day.
    if (lastAt && now - lastAt < (a.resendHours - 1) * 3600 * 1000) continue;
    if (on) {
      if (!(await mail(a.key, a.subject, a.body))) continue;
      // Told once: take the lower version as the new normal (a rollback lowers it on purpose).
      if (a.newVersion !== undefined) st.lastVersion = a.newVersion;
    } else {
      digest.push(`watchdog: ALERT NOT SENT (alerts are off, no ALERT_TO/MAIL_FROM): ${a.subject}: ${a.body.split("\n")[0]}`);
    }
    st.sent[key] = now;
  }
  if (cfg.testId && st.testId !== cfg.testId) {
    if (on) {
      if (await mail("test", "watchdog test", "This is the test mail of the Mukihylly watchdog. Nothing to do.\n")) st.testId = cfg.testId;
    } else digest.push("watchdog: test mail wanted but alerts are off");
  }
  await io.putState(st);
  await io.appendDigest(digest);
  return { alerts: found.map((a) => a.key), sent, failed };
}
