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
): Promise<Status> {
  const cur = (await pub.getJson<Status>("status.json"))?.value;
  const st: Status = {
    schema: 1,
    updated: new Date(now).toISOString(),
    publish: mode.publish,
    images: mode.images,
    jobs: { ...(cur?.jobs ?? {}), [job]: js },
    breaker,
  };
  await pub.putJson("status.json", st, "public, max-age=60");
  return st;
}
