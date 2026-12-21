/** Thin JSON layer over an R2 bucket. Every call counts against the free plan's 50 subrequests per run. */

export class Budget {
  used = 0;
  constructor(public limit = 45) {}
  spend(what: string): void {
    this.used += 1;
    if (this.used > this.limit) throw new Error(`subrequest budget of ${this.limit} used up at ${what}`);
  }
}

export interface Stored<T> {
  value: T;
  etag: string;
}

export class Store {
  constructor(private bucket: R2Bucket, private budget: Budget) {}

  async getText(key: string): Promise<{ text: string; etag: string } | null> {
    this.budget.spend(`get ${key}`);
    const o = await this.bucket.get(key);
    if (!o) return null;
    return { text: await o.text(), etag: o.etag };
  }

  async getJson<T>(key: string): Promise<Stored<T> | null> {
    const t = await this.getText(key);
    if (!t) return null;
    return { value: JSON.parse(t.text) as T, etag: t.etag };
  }

  async putText(key: string, body: string, contentType: string, cacheControl?: string): Promise<void> {
    this.budget.spend(`put ${key}`);
    await this.bucket.put(key, body, { httpMetadata: { contentType, cacheControl } });
  }

  async putJson(key: string, value: unknown, cacheControl?: string): Promise<void> {
    await this.putText(key, JSON.stringify(value), "application/json", cacheControl);
  }

  /** Writes only if nothing changed since `etag` was read (null: only if the key is absent). False when refused. */
  async putIf(key: string, body: string, etag: string | null): Promise<boolean> {
    this.budget.spend(`putIf ${key}`);
    const onlyIf = etag ? { etagMatches: etag } : { etagDoesNotMatch: "*" };
    const r = await this.bucket.put(key, body, { onlyIf, httpMetadata: { contentType: "application/json" } });
    return r !== null;
  }

  async delete(key: string): Promise<void> {
    this.budget.spend(`delete ${key}`);
    await this.bucket.delete(key);
  }
}

const LOCK = "lock.json";
const LOCK_TTL_MS = 30 * 60 * 1000;

/** Takes the run lock in STATE (expires after 30 minutes). Returns a release function, or null if another run holds it. */
export async function takeLock(state: Store, holder: string, now: number): Promise<(() => Promise<void>) | null> {
  const cur = await state.getJson<{ holder: string; expires: number }>(LOCK);
  if (cur && cur.value.expires > now) return null;
  const ok = await state.putIf(LOCK, JSON.stringify({ holder, expires: now + LOCK_TTL_MS }), cur ? cur.etag : null);
  if (!ok) return null;
  return () => state.delete(LOCK);
}
