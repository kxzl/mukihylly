# catalog-watchdog: the alarm for the catalog (M2.1)

Cloudflare Worker `mukihylly-watchdog`, daily at 07:20 UTC. A separate Worker, so a bug in `catalog-worker` cannot silence it.
It only reads the public bucket. Its one write is its own note `watchdog.json` (and the weekly digest) in the private STATE bucket.

Checks: no `status.json` heartbeat for 10 days (counted from the day it first looked when there is none); the live
`manifest.json` does not hold together (schema, version going down, a listed file missing or of the wrong size, the catalog
file not matching its SHA-256). Heartbeat alert: at most once a week. Manifest alert: at most once a day.

## Alerts are OFF until you do these (owner steps)

The alert address is never in the repo. Until both secrets exist the Worker sends nothing and writes "ALERT NOT SENT" lines
to the digest.

1. Cloudflare dashboard, your domain, Email, Email Routing: enable it (adds MX and SPF records; use a domain or subdomain whose mail is not used elsewhere).
2. Destination addresses, Add, your address, click the link in the verification mail. It must show "Verified".
3. In your own terminal (hidden prompts, nothing goes through chat):

       npx wrangler secret put ALERT_TO   --config <abs path>/tools/catalog-watchdog/wrangler.toml
       npx wrangler secret put ALERT_FROM --config <abs path>/tools/catalog-watchdog/wrangler.toml

   `ALERT_TO` is the verified address, `ALERT_FROM` a sender on the Email Routing domain (for example `watchdog@` plus that domain).
4. Ask the agent for the test mail: it sets `TEST_MAIL_ID` to a new value and redeploys; the next run sends one "watchdog test" mail.

## Tests

    D=<abs path>/tools/catalog-watchdog
    npm --prefix $D install && npm --prefix $D exec -- vitest run --root $D
