# Catalog data, images, prices and hosting

> **Correction, 2026-12-07.** Embeddings do not ship in the APK and are not listed in the manifest (recommendation 5 and the last section below). No ML model or vector file is in the APK. The v1 "Is this mine?" vectors are built on the phone from the user's own side photos; catalog-wide vectors are v2. Catalog images are an optional image pack of the maintainer's own photos with a kill switch, not placeholders only (recommendation 2). See `docs/SPEC.md` sections 3, 4 and 6. The text below is unchanged history.

Research date: 2026-12-03. Not legal advice. Items I could not check are marked **unverified**.

## Recommendation

1. **Data.** The maintainer writes the catalog by hand, from facts (name, year in, year out, edition type). Own wording only. No scraping and no copying of another site's list. Keep the work in a Forgejo repo. Accept corrections and new mugs as Forgejo issues from a template. Publish the data as CC0.
2. **Images.** Ship no Moomin art in the catalog. No official images, no hotlinking, no cut-outs from shop photos. Show a plain tinted mug placeholder in the app's own style, plus a "see official product page" link (`source_url`). Let users add their own photos on the phone (NICE item, stays local). This keeps the Play Store IP risk low.
3. **Value.** v1: the user types the price they paid. The total is the sum of those. Later and optional: a rough value range per mug that the maintainer curates, shown as "rough, asking prices". Use no marketplace API and no scraping of marketplaces.
4. **Hosting.** One `catalog.json` (about 30 KB gzipped) plus a small `manifest.json` with version and SHA-256. Serve it as static files from Cloudflare Pages (or an R2 bucket behind a custom domain). Cost: 0 USD at 10k users. Ship a bundled snapshot in the APK. Refresh in the background with `If-None-Match`. Use JSON, not Parquet.
5. **Embeddings.** One small binary file (about 0.25 to 1 MB), shipped in the APK and refreshed from the same host, versioned with the model that made it.

Two issues to decide before launch:

- **Moomin names in the data.** SPEC and AGENTS.md ban Moomin names in app text. The catalog will hold mug names such as "Snorkmaiden". Either allow descriptive product names in the data file only (nominative use), or accept that this rule has an exception. See section 2.
- **Size of the catalog.** SPEC says about 500 mugs. The sources below show about 150 to 200 mugs (Mukify lists 194 in 2026). 500 only holds if plates, bowls and other items are in. Plan for roughly 200 mugs, with room to grow.

## 1. Catalog data source

### What exists

| Source | What it has | Complete? | Terms / reuse |
|---|---|---|---|
| Moomin.com blog "Moomin mugs - the complete guide" | A list of mugs; says "more than 150 different Moomin mugs" and that the list "might not include" all. | Official but self-described as maybe incomplete | I could not open it: Cloudflare returns 403 to scripts. Treat as "do not automate". Text is Moomin Characters / Fiskars copyright. |
| Moomin Arabia shop, "Moomin mugs of all time" (moominarabia.com) | About 183 image cards in decade groups, name plus year or year range, sometimes size (0.3 L / 0.4 L) and "Japan exclusive". | Good for years. Does not flag limited or seasonal per mug. No designer per mug. No EAN seen. | Footer: "(c) Fiskars Group, (c) Moomin Characters, all rights reserved". No reuse licence. |
| Mukify (app and web, mukify.com) | 194 mugs in 2026, numbered, with name, year range, thumbnail, ratings. Free printable catalogue "up to June 2026". | Most complete I found | No licence on the site. No API or download seen. It is a competitor. Its list is a compilation (see database right below). Its sources are not stated. |
| Finmug (finmug.fi, retailer) | Mug list with years, price or price range, thumbnail, product link. Also plates, bowls and accessories. | Partial for mugs (about 80 on the page I read) | (c) Finmug Oy. No reuse licence. No EAN, no per-item retired flag. |
| Kjokkenutstyr.net list (affiliate blog) | About 114 mugs to 2022, English and Finnish or Swedish name, years, notes such as "Limited Edition, 400 copies" (Fazer 2004), country-only releases. | Stops at 2022 | No licence text. It cites Arabia.fi, moominmad.blogspot.fi, moominmugs.com, Flickr, moomin.com, moominfans.com. |
| Wikipedia "Moomin mugs" | Prose. Designer (Tove Slotte), images based on Tove and Lars Jansson drawings, Teema shape by Kaj Franck, mug line since 1990. No mug-by-mug list. | No | CC BY-SA 4.0 for the text. Good for citing background facts only. |
| Books | I found no mug catalogue book in this search. | Unverified | Unverified |
| Fiskars press releases and product pages per season | Likely source for release dates and edition type. | Unverified | Unverified |

### Fields and where they can come from

- **Name, year introduced:** Arabia shop pages, the mug itself (backstamp), retailer pages. All sources agree on these.
- **Retired year:** the year range in the Arabia and retailer titles ("1990-1993", "2022-" means still sold). Treat an open range as "current".
- **Designer:** not published per mug. Known: Tove Slotte for the 1990s designs (retired end of 2022), Parvati Pillai for the 2023 Journey mug (per the Arabia page). Make `designer` optional and mostly empty.
- **Seasonal, limited, special:** not flagged by the official list. Notes exist in blogs (Fazer 400 copies, Stockmann 150, Moomin's Day 2018 and 2021, Finland-only or Sweden-only). The maintainer has to record these by hand.
- **EAN:** not seen on any list page. Official product pages may carry an article number or EAN (**unverified**). GS1 data is not open. Make `ean` optional, fill it from the maintainer's own boxes or from community issues.

### Is reuse allowed?

- Facts alone (a mug named X sold from 1998 to 2001) are not protected by copyright. Own text and own structure are fine.
- The EU database right (Directive 96/9/EC) and the Finnish catalogue protection in the Copyright Act (section 49) protect a whole list when a lot of effort went into making it, against taking a substantial part of it. I could not read section 49 here (**unverified**: term and exact test). So do not copy Mukify's or anyone's list wholesale, not even by script. Re-derive each row from a primary source (the product page, the physical mug, a photo of the box) and keep a note of the source.
- Scraping: moomin.com blocks scripts (Cloudflare 403 for me). Mukify, Finmug and the Arabia shop show no scraping permission. Shop terms were not readable. Do not build the planned scraper for these sites. A scraper for the maintainer's own hand-kept source notes is fine.
- Asking Fiskars / Moomin Characters for an official data feed or permission is cheap and could turn the answer into "yes". Worth one e-mail. No reply is not permission.

### Legal build and update process

1. Repo `catalog` on Forgejo. One file `catalog.json` (or one file per series, merged by CI). A `sources.md` holds a source note per mug (URL or "own mug, box").
2. Maintainer reads official pages by hand, once or twice a year (Arabia adds a spring and an autumn collection). Writes rows in own words.
3. Community: issue template "New or wrong mug" with fields: name, year in, year out, edition type, EAN, source link. No image upload of official art. Contributors confirm "facts from my own knowledge or a public product page, I release them as CC0".
4. CI validates (schema, unique ids, no reused ids), builds `catalog.json` and `manifest.json`, and publishes.
5. Licence for the data: CC0. Add `replaced_by` for merged ids so marks never get lost.

### Fields to add to the data model (SPEC section 6)

`introduced` and `retired` (year or null) instead of one `year`; `edition` (regular, seasonal, limited, special, exclusive); `volume_dl`; `market` (for country-only releases); `ean`; `designer`; `aliases` (Finnish, Swedish, Norwegian names for search); `replaced_by`; later `value_hint`.

## 2. Images

- The mug prints are Moomin Characters art. The Arabia shop footer reserves all rights. I found no fan-use or open licence on the sites I could read. moomin.com's own terms could not be opened (403).
- Google Play policy: apps may not infringe copyright or trademark, and developers may have to prove rights. Marketing images and similar art are named as common violations. Owners can file a DMCA notice or a trademark complaint. Trademark confusion can lead to suspension. If the maintainer uses the official art, a takedown of the app is a real risk. The policy itself advises getting written permission first.
- Options:

| Option | Risk | Fit with SPEC |
|---|---|---|
| No images, own placeholder | Lowest | Works. Same look for all mugs, which SPEC wants. |
| User's own photos, stored only on the phone | Low. App does not distribute the art. | NICE item. Good. |
| Link to the official product page | Low. A link is not a copy. | Already `source_url`. |
| Hotlink official or retailer images | Medium to high. Still shows the art in the app. Hosts may block or change URLs. | Reject. |
| Own small thumbnails of the art | High. A copy of the art, even small. Mukify does this with no stated licence, and I cannot tell if it has permission. | Reject unless Moomin Characters agrees in writing. |
| Own drawings of mugs (shape, colour, no character) | Low if no character is recognisable | Possible later. Costs effort. |

- **Recommendation:** placeholder + `source_url` + user photos. If the owner wants real pictures, ask Moomin Characters (via Arabia / Fiskars) for a written licence first. Keep the `image` field in the schema so a licence can switch it on without an app update.
- The app already avoids Moomin names in its own name, icon and text. For the data file, use the real mug names as plain descriptions of products. Do not use them in the store title, short description or icon. Say in the listing that the app is fan-made and not affiliated.

## 3. Value and price data

| Source | API? | Terms | Verdict |
|---|---|---|---|
| eBay sold listings | Browse API shows active items. "Marketplace Insights" (sold items) is a restricted API. I could not confirm who gets access (**unverified**). | The user agreement bans robots, scrapers and data-gathering tools without eBay's written permission, and bans commercialising eBay data. | No scraping. API use needs approval and probably cannot be turned into a public dataset. |
| Tori.fi | No public API found | Terms page not found or not readable | Do not use |
| Huuto.net | No public API found | Terms page returned 403 to me | Do not use |
| Price guides (Mukify "price estimates", Finmug price ranges) | No | Mukify says its prices are estimates from asking prices in online stores. No reuse licence on either. | Do not copy. Look at them only as a sanity check. |

- A sold price is a fact, but a price table for hundreds of items is again a compiled database. Copying it at scale can hit the same database right.
- **Cheap honest approach:**
  1. User enters "price paid" and optionally "date" per owned mug. Stored on the phone. Total = sum of prices paid. This is exact, private and needs no data.
  2. For mugs still sold: `retail_price_hint` is not needed. The user can follow `source_url`.
  3. Optional later: the maintainer adds `value_hint` for retired mugs: `{low, high, currency, as_of}`. Rounded to 10 EUR steps, from the maintainer's own look at public asking prices, a few times a year. Label it "rough guide from asking prices, not a valuation". Show the total as a range, separate from the sum paid.
  4. Do not promise insurance-grade values.

## 4. Hosting and format

### JSON or Parquet

- About 200 to 500 rows at about 250 bytes each is 50 to 125 KB of JSON, about 20 to 35 KB gzipped. Brotli or gzip comes free from the CDN.
- Parquet has one pure-Dart package on pub.dev, `parquet` v3.0.0 (VM and web, Android and iOS). It adds a dependency, a reader on the device, and a build step, and it saves nothing at this size. It is built for large columnar data. SPEC section 3 says few dependencies and parse off the UI thread. JSON with `compute` fits.
- **Pick JSON.** Reconsider only if the catalog passes about 50k rows.

### Hosts

Cost at 10k monthly users, one check per week (about 43k requests a month). A check that returns 304 costs a few hundred bytes. A full download is about 30 KB. With 4 releases a year, full downloads are at most 10k x 4 x 30 KB = 1.2 GB a year. Even with no ETag at all it is about 1.3 GB a month.

| Host | Free tier / price (checked) | Egress | Fit |
|---|---|---|---|
| Cloudflare Pages | Free static hosting. Files up to 25 MiB, 20,000 files per site on free. The limits page lists no bandwidth cap (not a statement that it is unmetered). | Not metered in the docs I read | Best fit. Simple deploy from CI. ETag and compression automatic. |
| Cloudflare R2 | 10 GB storage, 1M Class A, 10M Class B requests free each month. Then 0.015 USD per GB-month and 0.36 USD per million Class B. | Free to the internet via S3 API, Workers or r2.dev | Also 0 USD here (43k reads vs 10M). Use a custom domain, not r2.dev, for production (recall, unverified). Good if images or embeddings grow. |
| GitHub Pages | Free. Site up to 1 GB, soft limit 100 GB a month, soft 10 builds an hour. Not for commercial sites. | Within the soft limit | Works. Ties the project to GitHub. The repo is on Forgejo. |
| Codeberg Pages | Free for static sites from public repos. Pages server v2 was disabled for new users because of abuse. A newer `git-pages` exists. | Not stated | Possible, but the platform is in flux. No SLA. |
| Backblaze B2 | From 6.95 USD per TB-month. Egress free up to 3x stored data. Class B and C free (pay as you go). | Free at this size | Cheap, but no easy custom-domain CDN. Not needed here. |
| AWS S3 + CloudFront | Free plan page: 1M requests, 100 GB transfer, 5 GB S3 per month, no overage charge listed. I could not confirm that it is permanent. | Free within plan | Works. More setup and a billing account. Not needed. |
| Forgejo raw URL (self-hosted) | 0 USD, but from a home or cluster server | Your uplink | Avoid. No CDN. Downtime and traffic land on the maintainer. A raw endpoint is also not meant for app clients (unverified for ETag). |

- **Pick:** Cloudflare Pages. Fallback: the same files on R2. Both keep the URL stable under a custom domain, so the host can change without an app update. Keep the URL configurable (SPEC already says so).

### Versioning and integrity

- `manifest.json`: `{ "schema": 1, "version": 42, "updated": "2026-12-02", "min_app": "1.0.0", "files": { "catalog": { "url": "catalog.v42.json", "sha256": "..." }, "embeddings": { "url": "...", "sha256": "...", "model": "..." } } }`.
- Publish versioned file names (`catalog.v42.json`) with long cache life. Only `manifest.json` has a short cache.
- The app checks the manifest with `If-None-Match`. On 304 it stops. On a new version it downloads the file, checks length and SHA-256 (the first-party `crypto` package), parses it, and only then swaps the cache. Any failure keeps the old cache.
- HTTPS already protects the transport. The hash protects against a cut or corrupt download. Signing (Ed25519) would protect against a hacked host. It is optional and adds a dependency, so leave it out of v1.
- Unknown `schema` shows the SPEC error. Unknown fields are ignored.

### Offline first: bundled snapshot and background refresh

- Bundle `assets/catalog/snapshot.json` in the APK, about 30 KB compressed, refreshed at every app release.
- Start: load the newest valid of (cache, snapshot). Show it at once. After the first frame, run one conditional GET with a timeout, at most once a day. Next start uses the new data. This also lets the app work with no network.
- No background services (WorkManager and similar) in v1. Refresh on launch is enough for a few releases a year.
- On-device file vs online registry: no server means no cost, no outage and no privacy issue. An online registry (accounts, live prices, shared collections) needs a server and runs against SPEC "no server of our own". Stay on-device.

### Embedding vectors for image recognition

- 500 x 512 floats: float32 is 1.0 MB, float16 is 0.5 MB, int8 is 0.25 MB. Gzip barely shrinks them. 200 mugs is less than half of that.
- Store as one flat binary file (header with model id, dimension, dtype, row ids; then the matrix). Not JSON.
- Where: bundled in the APK, and also listed in `manifest.json` so a new set can be fetched without an app update. Tie it to the model id. A new on-device model needs a new file. Old file plus new model gives wrong matches.
- Be careful: the vectors are made from photos of the mugs. They are derived data, not the art, which is lower risk. But the source photos should be the maintainer's own, not scraped shop images.
- A 1 MB download once per model change is fine on the free tier.

## Sources

- Moomin.com, "Moomin mugs - the complete guide" (search result text only; page returns 403 to scripts): https://www.moomin.com/en/blog/moomin-mugs/
- Moomin Arabia, mugs of all time: https://www.moominarabia.com/pages/moomin-mugs-of-all-time
- Mukify list (194 mugs): https://www.mukify.com/en/moomin-mugs
- Mukify printable catalogue: https://blog.mukify.com/en/moomin-collectors-mug-catalogue/
- Finmug list: https://finmug.fi/en/pages/moomin-mug-list
- Kjokkenutstyr list: https://www.kjokkenutstyr.net/moomin-mugs-list/
- Wikipedia, Moomin mugs (CC BY-SA 4.0): https://en.wikipedia.org/wiki/Moomin_mugs
- Google Play intellectual property policy: https://support.google.com/googleplay/android-developer/answer/9888072
- eBay user agreement (robots and scrapers, content): https://www.ebay.com/help/policies/member-behaviour-policies/user-agreement?id=4259
- eBay developer program page (free tier 5,000 calls a day): https://developer.ebay.com/api-docs/buy/marketplace-insights/overview.html
- Cloudflare R2 pricing: https://developers.cloudflare.com/r2/pricing/
- Cloudflare Pages limits: https://developers.cloudflare.com/pages/platform/limits/
- GitHub Pages limits: https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits
- Codeberg Pages: https://docs.codeberg.org/codeberg-pages/
- Backblaze B2 pricing: https://www.backblaze.com/cloud-storage/pricing
- AWS CloudFront pricing page: https://aws.amazon.com/cloudfront/pricing/
- Dart `parquet` package (found by searching pub.dev): https://pub.dev/packages?q=parquet
- Finnish Copyright Act (English translation, not read in full): https://www.finlex.fi/en/legislation/translations/1961/eng/404

Not reached: Tori.fi and Huuto.net terms (404 and 403), moomin.com terms (403), Mukify terms (404), Finnish Copyright Act section 49 text, eBay Marketplace Insights access rules, any mug book.
