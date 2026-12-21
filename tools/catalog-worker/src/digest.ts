import type { Store } from "./store";

/** ISO 8601 week label, for example 2026-W52. */
export function isoWeek(ms: number): string {
  const d = new Date(ms);
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  const day = t.getUTCDay() || 7;
  t.setUTCDate(t.getUTCDate() + 4 - day);
  const y = t.getUTCFullYear();
  const w = Math.ceil(((t.getTime() - Date.UTC(y, 0, 1)) / 86400000 + 1) / 7);
  return `${y}-W${String(w).padStart(2, "0")}`;
}

/** Adds lines to the weekly digest in STATE (digest/YYYY-Www.md). Nothing is written for an empty list. */
export async function appendDigest(state: Store, now: number, lines: string[]): Promise<void> {
  if (!lines.length) return;
  const key = `digest/${isoWeek(now)}.md`;
  const cur = await state.getText(key);
  const stamp = new Date(now).toISOString().slice(0, 16) + "Z";
  const body = (cur?.text ?? `# Catalog digest ${isoWeek(now)}\n\n`) + lines.map((l) => `- ${stamp} ${l}\n`).join("");
  await state.putText(key, body, "text/markdown");
}
