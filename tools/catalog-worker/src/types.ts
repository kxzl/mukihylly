export interface Env {
  PUBLIC: R2Bucket;
  STATE: R2Bucket;
  IMAGES: string;
  PUBLISH: string;
  UA: string;
  PUBLIC_URL: string;
  MAX_NEW_PER_RUN: string;
  CRON_DETECT: string;
  CRON_CONFIRM: string;
  CRON_BUILD: string;
}

export type Job = "detect" | "confirm" | "build";

/** One mug-like product found in a sitemap. */
export interface Entry {
  handle: string;
  art?: string;
  title?: string;
  image?: string;
}

/** A product the detector has seen. Key: article number, or `h:handle` when the image gives none. */
export interface LedgerEntry {
  handle: string;
  art?: string;
  title?: string;
  first: string;
  last: string;
}

export interface Ledger {
  schema: 1;
  seeded: string;
  entries: Record<string, LedgerEntry>;
}

export interface Observation {
  t: number;
  present: number;
  of: number;
}

/** A new product waiting for its second market check. */
export interface Candidate {
  handle: string;
  art?: string;
  title?: string;
  image?: string;
  first: string;
  obs: Observation[];
  confirmed?: string;
  expired?: string;
}

export interface Candidates {
  schema: 1;
  items: Record<string, Candidate>;
}

export const MARKETS = ["", "no-no", "sv-se", "en-gb", "fi-fi"] as const;
