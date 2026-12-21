import type { Store } from "./store";
import type { Job } from "./types";

export interface JobStatus {
  at: string;
  ok: boolean;
  note?: string;
  [k: string]: unknown;
}

export interface Status {
  schema: 1;
  updated: string;
  publish: string;
  images: string;
  jobs: Partial<Record<Job, JobStatus>>;
  /** When each job last did its real work; `since` is when this record began. Read by the watchdog. */
  health?: { since: string; detect?: string; confirm?: string };
  /** Hosts whose circuit breaker is open, with the time it ends. */
  breaker: Record<string, string>;
}

/** The heartbeat in the public bucket: what ran last and how it went. No addresses, no secrets, no shop text. */
export async function writeStatus(
  pub: Store,
  now: number,
  mode: { publish: string; images: string },
  job: Job,
  js: JobStatus,
  breaker: Record<string, string>,
  good: boolean,
): Promise<Status> {
  const cur = (await pub.getJson<Status>("status.json"))?.value;
  const st: Status = {
    schema: 1,
    updated: new Date(now).toISOString(),
    publish: mode.publish,
    images: mode.images,
    jobs: { ...(cur?.jobs ?? {}), [job]: js },
    health: { since: new Date(now).toISOString(), ...cur?.health, ...(good ? { [job]: js.at } : {}) },
    breaker,
  };
  await pub.putJson("status.json", st, "public, max-age=60");
  return st;
}
