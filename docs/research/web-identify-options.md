# Web identify options: get structured mug data back into the app

> **Correction, 2026-12-07.** The owner parked web lookup: it is not planned, and the recommendation below is not the plan. The fallback for a base with no name is the Google Lens handoff (issue 36). See `docs/SPEC.md` section 4.

Date: 2026-12-07. Research only. No sign-ups, no API calls, no photos sent anywhere. Facts come from vendor pages fetched today. Anything I could not confirm is marked UNVERIFIED. Cost numbers marked "estimate" are my own arithmetic from the listed prices, not vendor figures.

## Recommendation

**v1: a multimodal model with Google Search grounding, behind a tiny proxy in our cluster.** Use Gemini on the paid tier (Flash-Lite first, Flash if quality is too low). The app sends a small cropped photo plus any OCR text, only after the user taps a consent button. The proxy calls Gemini with a JSON schema (design name, series, year, maker, price seen, source URLs, confidence) and returns it. The app shows it as a suggestion that the user confirms. Nothing is saved without the tap.

- PRO: cheapest option that returns structured data (about 0.3 to 1.5 cents per lookup, estimate; about 6 USD a month for 2,000 lookups), one vendor call, and Google's index covers Finnish shops and collector pages.
- CON: the model does not do reverse image search. It reads the picture, then searches with text. For a mug with only a curved-script name it may guess. We do not know the hit rate on the 13 no-name bases. Run a 30-photo test before building the UI (plan below).
- Keep the Google Lens handoff (issue 36) as the free escape hatch.

**Later: make the proxy provider-agnostic and add Cloud Vision Web Detection as a second, cheaper signal.** Vision returns page titles and URLs for visually matching pages (official API, clean terms, first 1,000 a month free). Feed those titles to the same extraction step. Also try Claude (Haiku 5.5 with web search) as the alternative model if Gemini's grounding terms get in the way. For other collectible types, eBay `searchByImage` is worth asking about, but it is limited release (see below).

**Do not use:** SerpApi or any Google Lens scraper (terms and legal risk, and it still needs a hosted image URL), Yandex (EU data to a Russian provider), Bing Visual Search (retired), Google Programmable Search (closed to new customers, ends 2027-01-01), TinEye (finds copies of the same image, not similar mugs).

## Comparison

Cost column assumes 100 users x 20 lookups = 2,000 a month (worst case). If only the ~40 % of scans with no name use the fallback, it is about 800 a month.

| Option | Returns what | Cost per 2,000 lookups (a month) | Privacy | Terms risk | Effort |
|---|---|---|---|---|---|
| Gemini Flash-Lite + Google Search grounding | Structured JSON from model, plus source URIs and titles | About 6 USD (estimate). Grounding: 5,000 a month free, then 14 USD per 1,000 | Photo to Google (US). Paid tier: not used for training. Free tier: used for training and human review | Medium: must show Search Suggestions, no caching of results beyond text for 2 years, no indexing links | Medium (proxy, schema, Search Suggestions widget) |
| Claude Haiku 5.5 + web search tool | Structured JSON, cited URLs | About 44 USD (estimate). Search is 10 USD per 1,000 | Photo to Anthropic (US). Not retained by default for training; retention rules per docs | Low: must show citations | Medium |
| Claude Sonnet 5.5 + web search | Same, better reasoning | About 128 USD (estimate) | Same | Low | Medium |
| Cloud Vision Web Detection | Web entities, matching page URLs and titles, best-guess labels | 3.50 USD (first 1,000 free) | Photo to Google Cloud (US) | Low (official API) | Low to medium (needs extraction step after) |
| SerpApi Google Lens | Visual matches: title, link, source, price (some) | 75 USD (Developer plan, 5,000). Free plan 250 | Photo to SerpApi, then Google. Image must be a URL or pre-uploaded | High: scraping Google. Google sued SerpApi in 2025 | Medium |
| Yandex Cloud image search by image | Image URL, pageTitle, pageUrl, host | UNVERIFIED | Photo to Russian provider | High for EU users | Medium |
| TinEye API | Matches of the same or edited image | 200 USD minimum bundle (price from 2015 post, UNVERIFIED) | Photo to TinEye (Canada) | Low | Low, but wrong tool |
| Bing Visual Search | n/a | n/a | n/a | Retired 2025-08-11 | n/a |
| Brave Search API (text) | Titles, URLs, snippets | About 5 USD after 5 USD monthly credit | Only text leaves the phone | Medium: no storing of results; AI use clause unclear | Low |
| Kagi Search API (text) | Titles, URLs, snippets | About 24 USD (12 USD per 1,000) | Only text leaves | UNVERIFIED storage terms | Low |
| Google Programmable Search JSON | Text results | n/a | n/a | Closed to new customers, ends 2027-01-01 | n/a |
| eBay Browse `searchByImage` | Item title, price, URL | Free API, but access limited | Photo to eBay | Limited release; eBay API license | Unknown |
| On-device: ML Kit labeling, Apple Visual Look Up, Apple/Google on-device LLM | Generic labels or a caption. No product names | 0 | Nothing leaves | None | Low, but not an answer |

## Details per option

### 1. Visual search APIs

**Google Cloud Vision Web Detection.**
- Returns: `webEntities` (description plus score), `fullMatchingImages`, `partialMatchingImages`, `pagesWithMatchingImages` (URL and page title), `visuallySimilarImages`, `bestGuessLabels`. Default 10 results.
- Price: first 1,000 units a month free, 3.50 USD per 1,000 up to 5 million. I confirmed this from localized copies of the pricing page in search results. The English page fetch came back truncated, so re-check the figure once before budgeting.
- Terms: official API under Google Cloud terms. Docs tell you not to rely on externally hosted image URLs, so send the bytes.
- Quality: no vendor accuracy numbers. A July 2025 Google developer forum thread reports weak matches and irrelevant links, and a Google reply says Lens uses ranking and filtering that Web Detection does not expose. Expect it to find the mug only when the same photo or the same product shot exists online. A photo of a user's own mug on a table is a hard case. Treat it as a hint, not an answer.
- Latency: UNVERIFIED, normally 1 to 3 s.

**SerpApi Google Lens API (and similar wrappers).**
- Input: `url` of the image, or an `image_id` from SerpApi's Image API after upload. Returns `visual_matches` (title, link, source, thumbnail, image), `related_content`, `organic_results`, `ai_overview` pointer. Price and in_stock appear on the products view. Cached results are free for 1 hour.
- Plans: Free 250 a month, 25 USD for 1,000, 75 USD for 5,000, 150 USD for 15,000. Whether one Lens call costs one credit is UNVERIFIED.
- Terms: Google's terms forbid automated access outside its interfaces. Google sued SerpApi in December 2025 (DMCA anti-circumvention). The court dismissed the DMCA claims on 2026-07-20, and later reports say it dismissed the amended complaint again in November 2026 (I could not confirm the November order or whether Google can amend again). The suit targets SerpApi, not its customers, and SerpApi offers a "U.S. Legal Shield" on Production plans and up, limited to US-law claims. For a published app the real risk is the service disappearing or being blocked, not a claim against us. Still not something to build the only path on.
- Quality: this is the closest to what the Lens app shows. It is the best match quality of the visual options, but the tab results are commerce-biased.

**Bing Visual Search.** Gone. Microsoft retired the public Bing Search APIs on 2025-08-11, and the retired-API page lists Bing Visual Search among them. The suggested replacement, Grounding with Bing Search in Azure AI Agents, is text grounding for agents and gives no raw results or image search.

**TinEye API.** Reverse image search for copies and edits of the same image. Commercial use needs the paid API (non-commercial web use is free). Bundles of 5,000 (200 USD) up to 1,000,000 (10,000 USD) come from a 2015 blog post and may be outdated. The API page returned 404. TinEye will not find a different photo of the same mug design. Wrong tool.

**Yandex.** Yandex Cloud has an official `search_by_image` method (URL, base64 data up to 3,145,728 characters, or id). It returns `images[]` with `url`, `pageTitle`, `pageUrl`, `host`, `passage`. Pricing and quotas not found (UNVERIFIED). It sends the photo and the user's IP to a Russian company. For EU users this is a GDPR transfer problem and a likely store-review problem. Skip.

**eBay Browse API `searchByImage`.** POST with a base64 image, returns item summaries (title, price, URL). The Browse API docs mark it limited release for approved developers (UNVERIFIED for this method alone). Good fit for the price part and for other collectibles, but eBay is mostly resale listings, so names are seller-written. Worth an application later, not for v1.

### 2. Text web search, then extraction

Use when OCR gives a partial name or a year ("Snorkmaiden 2019 Arabia").

| API | Status today | Price | Notes |
|---|---|---|---|
| Brave Search API | Open, prepaid, card needed | 5 USD per 1,000 requests; 5 USD free credit each month (about 1,000 requests) | Terms (3(b)(i)) bar storing or caching results beyond transient use, and bar using results to train or evaluate models. Brave says inference use is allowed on some plans. Plan details unclear, UNVERIFIED |
| Kagi Search API | Open to sign-up per pricing page (older docs said closed beta) | 12 USD per 1,000 | Storage terms not found. UNVERIFIED |
| Google Programmable Search JSON API | Closed to new customers; ends 2027-01-01 | 5 USD per 1,000 (existing customers) | Dead end |
| Bing Web Search | Retired 2025-08-11 | n/a | Dead end |
| Self-hosted SearXNG in our cluster | Exists in the owner's setup | Free | Calls upstream engines that may block or rate-limit us. Terms of those engines apply. Hobby only |

Not researched: Exa, Tavily, Perplexity Sonar, Jina. Add them to a later pass if needed.

**Extracting metadata from result pages** (server-side, in the proxy):
1. Fetch the top 3 to 5 result URLs with a short timeout, size cap, and an SSRF guard (block private IP ranges). Respect robots.txt.
2. Parse `<script type="application/ld+json">` for `@type: Product`: `name`, `brand`, `sku`/`mpn`, `description`, `offers.price`, `offers.priceCurrency`, `image`. Then Open Graph: `og:title`, `og:description`, `product:price:amount`. Then `<title>`.
3. Pass only the extracted fields and a short snippet to a cheap model with a strict JSON schema. Require a verbatim quote from the page for each field. Drop any field with no quote.
4. Snap the name to the app's own catalog (edit distance or ratio) and show the catalog entry, not the raw web string.
5. Prices are listing prices on one day. Show them as "seen at <site>, <date>", never as value.

Shops with clean JSON-LD (the producer's shop, big retailers) work well. Collector forums and marketplace listings have no structure, so the model has to read prose. This is where wrong answers come from.

### 3. Multimodal LLM with web search

How it works: the model reads the photo, forms text queries, calls a search tool, reads results, and fills a JSON schema. It is not reverse image search. If the base shows no name, the model must describe the artwork in words and hope the search finds the page.

| | Gemini 3.1 Flash-Lite + grounding | Gemini 3.6 Flash + grounding | Claude Haiku 5.5 + web search | Claude Sonnet 5.5 + web search | OpenAI |
|---|---|---|---|---|---|
| Tokens (per 1M, in / out) | 0.25 / 1.50 USD | 0.75 / 3.75 USD to 2026-12-31, then 1.50 / 7.50 | 0.10 / 0.50 USD (prompts up to 100k) | 2 / 10 USD | gpt-5-nano 0.05 / 0.40 (others higher) |
| Search price | 5,000 a month free (shared across Gemini 3 models), then 14 USD per 1,000, daily cap 1,500 | same | 10 USD per 1,000 searches | same | 10 USD per 1,000 calls |
| Cost per lookup (estimate) | about 0.3 cents | about 1.5 cents from 2027 | about 2.2 cents (2 searches) | about 6.4 cents | not computed |
| Free tier | Free tier exists but grounding is not available on it | same | None. Minimum 5 USD credit | None | None |

Estimates assume about 6,000 input tokens and 800 output tokens for Gemini, and about 18,000 input tokens (search results are input tokens), 800 output tokens and 2 searches for Claude. I did not measure these. Image tokens are small next to search results.

Latency: UNVERIFIED. Expect a few seconds for one grounded Gemini call and 5 to 20 s for Claude with several searches. Show a progress state and a cancel button.

**Accuracy risks.**
- Confident wrong answers. Moomin mugs from different years share art. A model can name a plausible series and year that fit no real mug. I found no measured hallucination rate for mug or collectible identification (UNVERIFIED either way).
- Mitigations: (a) schema with `null` allowed and a `confidence` enum, (b) every field needs a source URL and quote, (c) snap the name to our catalog, and show "no match" if it does not snap, (d) never auto-save, (e) a test set with a pass bar (below).
- Send the OCR text with the photo. It narrows the search a lot.

**Terms to note.**
- Gemini grounding (Gemini API terms): use only in an app we own and operate, show grounded results with Search Suggestions only to the user who sent the prompt, do not alter the results, do not cache or store beyond the text of grounded results for up to 2 years, do not use links to build an index or crawl, do not track clicks on suggestions. So our proxy must pass through the Search Suggestions HTML and the app must render it (a small WebView or chip row). Prefilling a form from the grounded text is within the spirit, but our own storing of extracted fields is a gray area. Ask Google's terms again before launch (UNVERIFIED reading).
- Gemini free tier: Google may use inputs and outputs to improve products and humans may read them. Do not use the free tier. Paid tier: not used to improve products (pricing page).
- Claude: citations must be shown to end users when displaying outputs. Retained data is not used for training without permission, and conversation content is not retained by default (data retention page). Web search tool `web_search_20260209` and later use dynamic filtering and are not eligible for zero data retention by default. Set `allowed_callers: ["direct"]` if that matters. Use `max_uses: 2` to cap cost.
- Claude Haiku 5.5 prompts over 100,000 tokens cost 5x more, so cap search result size.

**Test plan before building anything (about a day of work, a few dollars).**
1. Take the 13 no-name bases from the OCR spike, plus 10 bases with a readable name, plus 7 side photos.
2. Run each through Gemini Flash-Lite grounded, Gemini Flash grounded, Claude Haiku 5.5 and Cloud Vision Web Detection, from a script with the maintainer's own key and only the owner's own photos. (This needs an API key and spend, so ask before running.)
3. Score: name correct, series correct, year correct, wrong-but-confident count. Pass bar suggestion: at least 50 % correct name on the no-name bases and no more than 10 % wrong-but-confident after the catalog snap. If it fails, drop to the Lens handoff and stop.

### 4. On-device options (no network)

- **ML Kit Image Labeling (Android and iOS):** base model has more than 400 generic labels. It can say "mug" or "tableware", not "Moomin Snufkin 2019". Custom models are possible but need training images, which we do not have licensed. Useful at most to check that the photo shows a mug.
- **Apple Visual Look Up (VisionKit `ImageAnalyzer` with `.visualLookUp`):** shows Apple's own UI for recognized subjects (plants, pets, landmarks, art). I found no public API that returns the identified name to the app. UNVERIFIED but consistent with the docs, which describe an interaction UI only. Not for mugs.
- **ML Kit GenAI Image Description (Android):** on-device Gemini Nano, returns one short English caption. Beta, no SLA, needs a supported device (Pixel 9 and 10 and some recent Samsung, Xiaomi, OnePlus and others), Android 8+, locked bootloader. A caption like "a white mug with a cartoon troll" is not a product name.
- **Apple Foundation Models with image input (iOS 27):** the on-device model can take an image and Vision tools. It has no web knowledge of Arabia designs.
- **Idea for later:** an on-device caption plus the OCR text becomes a text-only query to Brave or Kagi. Only text leaves the phone, which is better for privacy and for the "photo leaves the device" consent. Quality unknown. Worth a test only if the grounded-LLM test passes but the privacy cost bothers the owner.

### 5. Cross-cutting

**Privacy and GDPR.** (I am not a lawyer. Have the owner's privacy text checked.)
- The SPEC promise is "all user data and photos stay on the device". This feature breaks it for one photo at a time. Say so in SPEC section on privacy: photos leave the device only when the user taps the identify button.
- A photo of a mug is usually not personal data. EXIF location, a face or a name tag in the background, the IP address and any device ID are. Reduce all of it: crop to the mug, resize to about 1,024 px on the long side, re-encode without EXIF, send no user ID, and have the proxy drop the IP from logs and not store the photo (memory only).
- Consent: a one-time dialog on first use, and the button label on every use. Wording draft: "Identify online: sends this photo and the text read from it to our server, which asks Google's Gemini to look it up. Google is in the US. We do not keep the photo. [Cancel] [Send photo]". Store the consent, allow revoking it in settings. Link the privacy policy.
- Transfers to US processors: Google and Anthropic have standard contract terms. Whether each is on the EU-US Data Privacy Framework list is UNVERIFIED.
- Abuse control: the proxy needs a per-device rate limit and a global daily spend cap, using App Attest (iOS) and Play Integrity (Android) to stop strangers using our key (UNVERIFIED details, standard practice). API keys never ship in the app.

**Apple App Store.** Guideline 5.1.2(i) (verified on Apple's page today) requires clear disclosure where personal data is shared with third parties, including third-party AI, and explicit permission before doing so. Developer forum threads show reviewers asking for an in-app permission step when data goes to a hosted AI. Our consent dialog covers it. Also answer the App Privacy questions: photos sent off device, not linked to identity, not used for tracking. Whether a mug photo even counts as personal data is a reviewer judgment, so build the consent anyway.

**Google Play.** Data safety: data counts as collected when it leaves the device. Photos are a listed data type. Declare "Photos: collected, shared with a service provider, processed ephemerally, optional". Transfers to a service provider acting on our behalf generally do not count as sharing. Keep the in-app disclosure prominent.

**Copyright.**
- Store facts and links only: name, series, year, maker, a price with date and source URL. Do not store or display images or long text from result pages. Facts are not protected by copyright. EU database rights could apply to taking a substantial part of a database. Single lookups for a user's own mug are far below that.
- Do not use the producer shop's images (already decided). A matching image URL from Vision or Lens is not a licence to use it.
- Gemini and Brave terms add their own storage limits, listed above. Claude and Brave attribution rules also apply.

**Rough monthly cost, hobby scale.**

| Scenario | Lookups a month | Gemini Flash-Lite grounded | Claude Haiku 5.5 + search | Vision Web Detection | Brave text only |
|---|---|---|---|---|---|
| Fallback only (about 40 % of scans) | 800 | about 2 USD | about 18 USD | 0 (under 1,000 free) | 0 (under free credit) |
| Everyone, 20 lookups each | 2,000 | about 6 USD | about 44 USD | 3.50 USD | about 5 USD |

Add: the proxy runs on the existing cluster, so its cost is about 0. Set a hard monthly spend limit at the provider and a daily cap in the proxy. If the free quota or the cap is hit, hide the button and show the Lens handoff.

## Open risks (biggest first)

1. Hit rate on no-name bases is unknown. This is the whole point of the feature. Run the test plan first.
2. Gemini grounding terms: Search Suggestions display and storage limits may not fit a form-prefill flow. Re-read the terms with the exact UI in hand. Claude is the fallback.
3. Consent and store review. Needs the dialog, privacy text and SPEC change before release.
4. Price drift: Gemini Flash prices double on 2027-01-01 (Flash-Lite does not). Google Programmable Search ends 2027-01-01. Check Vision pricing on the English page once.
5. Third-party SERP scraping (SerpApi) stays legally unsettled. Avoid for the app's main path.

## Sources

Vision and Google
- https://docs.cloud.google.com/vision/docs/detecting-web (response fields)
- https://cloud.google.com/vision/pricing (localized copies seen in search results: 1,000 free, 3.50 USD per 1,000; English fetch truncated)
- https://discuss.google.dev/t/difference-google-lens-vs-google-cloud-vision-api/193387 (Lens versus Vision)
- https://discuss.google.dev/t/cloud-vision-api/193455 (Web Detection quality complaint)
- https://developers.google.com/custom-search/v1/overview (closed to new customers, ends 2027-01-01)
- https://www.google.com/intl/en/policies/terms/ (automated access clause)

SerpApi and legal
- https://serpapi.com/pricing
- https://serpapi.com/google-lens-api
- https://serpapi.com/us-legal-shield
- https://blog.google/technology/safety-security/serpapi-lawsuit/
- https://searchenginejournal.com/court-dismisses-googles-dmca-claims-against-serpapi/583033
- https://serpapi.com/blog/court-dismisses-googles-amended-complaint-against-serpapi.md (November 2026 order, not confirmed against the docket)

Bing, TinEye, Yandex, eBay
- https://learn.microsoft.com/en-us/lifecycle/announcements/bing-search-api-retirement
- https://learn.microsoft.com/bing/search-apis (retired API list incl. Visual Search)
- https://blog.tineye.com/new-image-search-pricing/ (2015 prices)
- https://help.tineye.com/article/241-can-i-use-tineye-for-commercial-purposes-or-high-volume-searching
- https://aistudio.yandex.ru/docs/en/search-api/api-ref/ImageSearch/searchByImage
- https://developer.ebay.com/api-docs/buy/browse/resources/item_summary/methods/searchByImage (fetch returned 403; status from search snippets)

Text search
- https://api-dashboard.search.brave.com/documentation/pricing
- https://api-dashboard.search.brave.com/documentation/resources/terms-of-service
- https://kagi.com/api/pricing
- https://help.kagi.com/kagi/api/search.html

LLMs
- https://platform.claude.com/docs/en/about-claude/pricing
- https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool
- https://platform.claude.com/docs/en/manage-claude/api-and-data-retention
- https://aistudio.google.com/docs/pricing (Gemini prices, grounding price; page cut at 100,000 characters)
- https://aistudio.google.com/docs/terms (grounding usage requirements, unpaid services data use)
- https://ai.google.dev/gemini-api/docs/grounding/search-suggestions
- https://developers.openai.com/api/docs/pricing (web search 10 USD per 1,000 calls; no deeper check)

On-device
- https://developers.google.com/ml-kit/vision/image-labeling
- https://developers.google.com/ml-kit/genai/image-description/android
- https://developer.apple.com/documentation/visionkit/imageanalyzer/analysistypes/visuallookup
- https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting

Policy
- https://developer.apple.com/app-store/review/guidelines/ (5.1.1(i), 5.1.2(i))
- https://techcrunch.com/2025/11/13/apples-new-app-review-guidelines-clamp-down-on-apps-sharing-personal-data-with-third-party-ai
- https://support.google.com/googleplay/android-developer/answer/10787469 (Data safety)
