# Catalog M2.1: Worker reach and CPU, measured 21 Dec 2026

Plan: `docs/plans/catalog-m2.html`. Worker: `tools/catalog-worker`. Watchdog: `tools/catalog-watchdog`.

## Can a Worker reach the shop?

Test 1, a throwaway Worker (deleted after), 10 requests 4 s apart, our User-Agent
`mukihylly-catalog-tool/0.1 (+https://github.com/kxzl/mukihylly)`:

| URL type | Status | Time | Bytes | Blocked? |
|---|---|---|---|---|
| robots.txt | 200 | 103 ms | 2.2 KB | no |
| sitemap index | 200 | 93 ms | 2.9 KB | no |
| products sitemap, 5 markets (default, no-no, sv-se, en-gb, fi-fi) | 200 each | 142 to 269 ms | 271 to 362 KB | no |
| product page | 200 | 366 ms | 400 KB | no |
| product image (cdn.shopify.com) | 200 | 353 ms | 80 KB | no |

No `cf-mitigated` header, no `Retry-After`, no challenge page.

Test 2, the deployed detector on a cron about 10 minutes later (same UA, about 17 shop requests from Cloudflare in the
previous hour, plus 7 from the maintainer's Mac): its first request, `robots.txt`, was answered **429 with a challenge**.
The circuit breaker opened for 24 h and nothing was retried. The first real detect is therefore 2026-12-23 04:30 UTC
(2026-12-22 is skipped by the breaker). One 429 after a burst of testing says "our rate", not "Cloudflare addresses are blocked",
but it is not proven either way until that run. If it is a block: pictures go manual (decision 8), no other route.

## CPU (free plan limit: 10 ms per run)

Tail `cpuTime`, the real code on the Workers runtime. The shop traffic was replayed from the real sitemaps bundled in a
throwaway Worker (no shop request), in-memory buckets.

| Run | Warm | First request after a deploy |
|---|---|---|
| detect, first run (parse 362 KB, 88 mugs, seed ledger) | 3 to 4 ms | not seen |
| detect, normal day, 3 new mugs | 2 to 3 ms | 6 to 10 ms |
| confirm, 3 candidates, 4 sitemaps of 270 to 360 KB | 3 to 4 ms | 7 to 8 ms |

Live cron runs (cold, real network): build no-op 3 ms; detect ending at the 429 7.5 ms (8 as reported).
The throwaway spike (10 requests, all sitemaps decoded and scanned) used 19 ms and ended "ok", so the 10 ms limit was not
enforced as a hard stop in that case. It fits with little margin when cold. Nothing was switched to the paid plan.
Options if a run is ever cut off: nothing is lost (no partial write, retry next day); or skip parsing when the sitemap
changed only in lastmod; or Workers Paid (the owner's call).

## Finding that changes the plan

The localized sitemaps (no-no, sv-se, fi-fi) translate the product handle (`mummi-kopp-0-3l-...`). Only en-gb keeps the
English handle. The confirm step matches a mug across markets by the article number in the image file name (same file in
every market), or by the image file name when the file has no number (one mug today). The plan text is fixed.
Also: the default sitemap has 88 products that pass the mug test (the plan said 92 with a looser test), and the sitemap
URLs in the index contain `&amp;`, which must be decoded.
