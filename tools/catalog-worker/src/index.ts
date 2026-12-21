import { jobFor, runJob } from "./run";
import type { Env } from "./types";

const realDeps = {
  fetch: (...a: Parameters<typeof fetch>) => fetch(...a),
  now: () => Date.now(),
  sleep: (ms: number) => new Promise<void>((r) => setTimeout(r, ms)),
};

export default {
  async scheduled(controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    const job = jobFor(controller.cron, env);
    if (!job) {
      console.log(`unknown cron ${controller.cron}`);
      return;
    }
    ctx.waitUntil(runJob(job, env, realDeps));
  },
} satisfies ExportedHandler<Env>;
