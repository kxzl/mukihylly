import { runConfirm } from "./confirm";
import { runDetect } from "./detect";
import { appendDigest } from "./digest";
import { Shop } from "./shop";
import { Budget, Store, takeLock } from "./store";
import { writeStatus, type JobStatus } from "./status";
import type { Env, Job } from "./types";

export interface Deps {
  fetch: typeof fetch;
  now: () => number;
  sleep: (ms: number) => Promise<void>;
  pauseMs?: () => number;
}

export function jobFor(cron: string, env: Pick<Env, "CRON_DETECT" | "CRON_CONFIRM" | "CRON_BUILD">): Job | null {
  if (cron === env.CRON_DETECT) return "detect";
  if (cron === env.CRON_CONFIRM) return "confirm";
  if (cron === env.CRON_BUILD) return "build";
  return null;
}

/** One cron run: lock, work, heartbeat, digest. Errors are caught and recorded; nothing here writes outside status.json and STATE. */
export async function runJob(job: Job, env: Env, deps: Deps): Promise<JobStatus> {
  const budget = new Budget(44);
  const state = new Store(env.STATE, budget);
  const pub = new Store(env.PUBLIC, budget);
  const notes: string[] = [];
  const note = (l: string) => notes.push(`${job}: ${l}`);
  const mode = { publish: env.PUBLISH === "off" ? "off" : "off", images: env.IMAGES };
  if (env.PUBLISH !== "off") note(`PUBLISH=${env.PUBLISH} ignored: M2.1 never publishes`);
  const t0 = deps.now();
  let js: JobStatus;
  let good = false;
  const shop = new Shop({ fetch: deps.fetch, now: deps.now, sleep: deps.sleep, ua: env.UA, state, budget, note });
  let release: (() => Promise<void>) | null = null;
  try {
    release = await takeLock(state, job, t0);
    if (!release) {
      js = { at: new Date(t0).toISOString(), ok: true, note: "skipped: another run holds the lock" };
    } else if (job === "detect") {
      const { good: g, ...r } = await runDetect({ shop, state, now: deps.now, note });
      good = g === true;
      js = { at: new Date(t0).toISOString(), ...r };
    } else if (job === "confirm") {
      const { good: g, ...r } = await runConfirm({ shop, state, now: deps.now, sleep: deps.sleep, note, pauseMs: deps.pauseMs });
      good = g === true;
      js = { at: new Date(t0).toISOString(), ...r };
    } else {
      js = { at: new Date(t0).toISOString(), ok: true, note: "build is not active in M2.1" };
    }
  } catch (e) {
    js = { at: new Date(t0).toISOString(), ok: false, note: `error: ${String(e).slice(0, 200)}` };
    note(js.note!);
  }
  js.requests = shop.requests;
  js.subrequests = budget.used;
  budget.limit = 50; // the job stops at 44; the rest is kept for the bookkeeping below
  // Each step on its own: a failed one must not cost the digest or leave the lock.
  const step = async (name: string, run: () => Promise<unknown>) => {
    try {
      await run();
    } catch (e) {
      const line = `${name} failed: ${String(e).slice(0, 200)}`;
      console.log(line);
      note(line);
    }
  };
  await step("breaker save", () => shop.settle());
  await step("status write", async () => writeStatus(pub, deps.now(), mode, job, js, await shop.openHosts().catch(() => ({})), good));
  await step("digest write", () => appendDigest(state, deps.now(), notes));
  await step("lock release", async () => release?.());
  console.log(JSON.stringify({ job, ...js }));
  return js;
}
