import { EmailMessage } from "cloudflare:email";
import { runWatchdog, type Io } from "./run";

interface Env {
  PUBLIC: R2Bucket;
  STATE: R2Bucket;
  ALERT_MAIL?: SendEmail;
  ALERT_TO?: string;
  ALERT_FROM?: string;
  STALE_DAYS: string;
  TEST_MAIL_ID: string;
}

function isoWeek(ms: number): string {
  const d = new Date(ms);
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
  const y = t.getUTCFullYear();
  return `${y}-W${String(Math.ceil(((t.getTime() - Date.UTC(y, 0, 1)) / 86400000 + 1) / 7)).padStart(2, "0")}`;
}

export default {
  async scheduled(_c: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    const io: Io = {
      pub: {
        get: (k) => env.PUBLIC.get(k),
        head: (k) => env.PUBLIC.head(k),
      },
      async getState() {
        const o = await env.STATE.get("watchdog.json");
        return o ? { st: JSON.parse(await o.text()) } : null;
      },
      async putState(st) {
        await env.STATE.put("watchdog.json", JSON.stringify(st), { httpMetadata: { contentType: "application/json" } });
      },
      async appendDigest(lines) {
        if (!lines.length) return;
        const key = `digest/${isoWeek(Date.now())}.md`;
        const cur = await env.STATE.get(key);
        const stamp = new Date().toISOString().slice(0, 16) + "Z";
        const body = (cur ? await cur.text() : `# Catalog digest ${isoWeek(Date.now())}\n\n`) + lines.map((l) => `- ${stamp} ${l}\n`).join("");
        await env.STATE.put(key, body, { httpMetadata: { contentType: "text/markdown" } });
      },
      send: env.ALERT_MAIL
        ? async (from, to, raw) => {
            await env.ALERT_MAIL!.send(new EmailMessage(from, to, raw));
          }
        : undefined,
      now: () => Date.now(),
    };
    ctx.waitUntil(
      runWatchdog(
        {
          staleDays: Number(env.STALE_DAYS) || 10,
          testId: env.TEST_MAIL_ID ?? "",
          to: env.ALERT_TO,
          from: env.ALERT_FROM,
        },
        io,
      ).then((r) => console.log(JSON.stringify({ watchdog: r }))),
    );
  },
};
