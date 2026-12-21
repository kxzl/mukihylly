# catalog-worker: finds new mugs in the shop sitemaps (M2.1, shadow mode)

Cloudflare Worker `mukihylly-catalog`. Plan: `docs/plans/catalog-m2.html`, section 4. In M2.1 it only **detects**: it reads
the shop's sitemaps, keeps a ledger of mug products, and records new ones as candidates. It publishes nothing and fetches
no photo. `PUBLISH` stays `off`.

## What runs (UTC, staggered 10 minutes, one heavy job per run)

| Cron | Job | Does |
|---|---|---|
| `30 4 * * *` | detect | robots.txt (cached 24 h), sitemap index, default products sitemap. Mug entries diffed against the ledger. First run seeds the ledger. |
| `40 4 * * *` | confirm | For candidates only: the 4 other market sitemaps (10 to 15 s apart). Confirmed = in at least 3 of 4 on two observations 24 h apart (10 minute allowance for cron jitter). Expires after 30 days. |
| `50 4 * * *` | build | No-op until M2.3. |

Localized sitemaps translate the handle, so a mug is matched across markets by the article number in its image file name
(or the image file name when it has none), not by handle.

## Where things are written

- Public bucket `mukihylly-catalog-public`: **only `status.json`** (heartbeat, per-job result, open breakers, mode). No other object.
- Private bucket `mukihylly-catalog-state` (binding `STATE`, no key exists, only this Worker and the watchdog reach it):
  `ledger.json`, `candidates.json`, `breaker.json`, `robots.json`, `lock.json`, `digest/YYYY-Www.md`.
  Read the digest: `npx wrangler r2 object get mukihylly-catalog-state/digest/2026-W52.md --remote --pipe`.

## Guards

User-Agent `mukihylly-catalog-tool/0.1 (+https://github.com/kxzl/mukihylly)`, never changed. Allow list `www.moominarabia.com`,
`cdn.shopify.com`; denied hosts (finn.no, tori.fi, muumimukitrahaksi.fi, mukify.com, rightsandbrands.com) are refused in code.
robots.txt is obeyed (fails closed if it cannot be read, stops if it names our User-Agent). Circuit breaker per host: 403,
429, 503 or a challenge page stops the host for at least 24 h (longer if Retry-After says so), doubling to 14 days. It is saved
at once and checked before every request, robots.txt included. It closes at the end of a job that got a page after the
wait (an answer to robots.txt alone does not close it); no retry loop, no proxy, no User-Agent change. A run lock in STATE expires after 30 minutes. A run counts its R2 and shop calls; the job stops at 44 of
the free plan's 50 subrequests and the rest is for status, digest and lock. More than 25 mugs looking new at once holds
everything; the watchdog mails the owner about it.

Open candidates get the photo, article number and title the shop shows now, so a mug first listed without a photo is not lost.

`status.json` has `health`: when detect and confirm last did their real work (`since` is when the record began). Skipped,
blocked, held and failed runs do not move it. The watchdog alerts on it.

## Commands

Everything with absolute paths, no `cd`:

    D=~/git/mukihylly/tools/catalog-worker      # or the worktree path
    npm --prefix $D install
    npm --prefix $D exec -- vitest run --root $D
    npm --prefix $D exec -- tsc -p $D/tsconfig.json
    npm --prefix $D exec -- wrangler deploy --config $D/wrangler.toml
    npm --prefix $D exec -- wrangler tail mukihylly-catalog --config $D/wrangler.toml --format json   # cpuTime per run

`wrangler.toml` keeps `[triggers].crons` and the `CRON_*` vars in step (a test checks it): the Worker picks its job by the
cron string.

## Switches

`PUBLISH` (`off`, others behave as off in M2.1), `IMAGES` (`auto`|`manual`, used from M2.3). Faster than a deploy: disable the
cron triggers in the Cloudflare dashboard.

## Tests

`test/` runs on plain vitest with an in-memory R2 stand-in and fixtures of the real sitemaps of 21 Dec 2026 (trimmed to mug
entries, `test/fixtures/`). No test opens a socket. Replay test: take the last 12 mugs out of the ledger and the detector
finds exactly those 12.
