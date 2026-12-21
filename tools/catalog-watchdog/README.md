# catalog-watchdog: the alarm for the catalog (M2.1)

Cloudflare Worker `mukihylly-watchdog`, daily at 07:20 UTC. A separate Worker, so a bug in `catalog-worker` cannot silence it.
It only reads the public bucket. Its one write is its own note `watchdog.json` (and the weekly digest) in the private STATE bucket.

Checks, each with the resend limit of its mail:

| Alert | When | At most |
|---|---|---|
| no heartbeat | no `status.json` update for 10 days (`STALE_DAYS`), counted from the first look when there is no file | weekly |
| detect or confirm stopped | no good run for 4 days (`GOOD_DAYS`). Skipped, blocked, held and failed runs are not good | weekly |
| new mugs held back | the last detect run found more than 25 new mugs at once | weekly |
| manifest broken | wrong schema, or a listed file missing, of the wrong size or (catalog) not matching its SHA-256 | daily |
| version went down | the live version is lower than before. Said once (a rollback does this on purpose) | once |

A mail that fails is logged with its error code (also a `MAIL FAILED` line in the digest) and tried again at the next run.

## Alerts are OFF until ALERT_TO is set (owner steps)

Mail goes out through Cloudflare Email Sending on the domain `alerts.slob.no` (already onboarded), from `MAIL_FROM` in
`wrangler.toml`. The apex domain's mail is not touched and Email Routing is not enabled. The recipient is never in the repo.

1. The recipient must be a verified destination address: dashboard, Compute, Email Service, Email Routing, Destination Addresses.
2. In your own terminal (hidden prompt, nothing goes through chat):

       npx wrangler secret put ALERT_TO --config <abs path>/tools/catalog-watchdog/wrangler.toml

Without `ALERT_TO` the Worker sends nothing and writes "ALERT NOT SENT" lines to the digest.

## Send one test mail

A new `TEST_MAIL_ID` makes the next run send one "watchdog test" mail. To get a run within 5 minutes:

    D=<abs path>/tools/catalog-watchdog
    npm --prefix $D exec -- wrangler deploy --config $D/wrangler.toml --var TEST_MAIL_ID:test-1 --triggers "*/5 * * * *"
    # after the mail has arrived (check spam too), put the daily cron back:
    npm --prefix $D exec -- wrangler deploy --config $D/wrangler.toml

No mail: `npm --prefix $D exec -- wrangler tail mukihylly-watchdog --config $D/wrangler.toml` shows `mail_failed` with the code.

## Tests

    D=<abs path>/tools/catalog-watchdog
    npm --prefix $D install && npm --prefix $D exec -- vitest run --root $D
