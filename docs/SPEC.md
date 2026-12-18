# Mukihylly: product spec (draft 3)

## 1. Summary

A free app for collectors of Arabia character mugs (the Finnish maker, popular in Norway). Users browse a catalog of
all mugs ever made, mark each one as owned or on the wishlist, note what it is worth and how many copies they have,
and take a clean photo of their own mug. To add a mug fast, the user can photograph its base and let the app read the design name on the device. The user can also point the camera at a mug and ask whether they already own it, matched against their own photos on the device. The app has no mug limit and no account. It is built with Flutter for Android and iPhone from one code base, with a simple, playful, flat look of its own. It must be very fast, responsive and light.

All user data and photos stay on the device. The user can export a backup file and import it again. The catalog (names,
years, series, edition, a rough value range) is a JSON file the maintainer writes by hand and hosts as static files.
The app ships a snapshot of it and refreshes it in the background. Catalog pictures are an optional image pack the user
downloads, not part of the APK. There is no tip or donation in v1 (section 4, Support).

The app is fan-made and unofficial. It uses no licensed Moomin art and no Moomin names in its own name, icon, store
title, interface or theme names. The one exception is the catalog, which uses the real mug names.

## 2. Requirements

MUST means it is in the first version. NICE means optional or later.

| Mark | Requirement |
|---|---|
| MUST | Track mugs: browse a catalog, search by name |
| MUST | Totally free, no mug limit, no account. No functionality is ever locked |
| MUST | Owned and wishlist marks on every mug, shown on the list and the detail screen |
| MUST | "Not yet owned" view: all mugs ever made, with filters (in shops now, retired, seasonal or limited) |
| MUST | Per mug in the collection: estimated value, duplicates count, date added. Overview with total estimated value and counts |
| MUST | Catalog with name, year, series, edition and a rough value range per mug |
| MUST | New mugs reach the app without an app update (catalog manifest and hash, bundled snapshot, background refresh) |
| MUST | All user data and photos stored on the device only. Backup export and import through the share sheet |
| MUST | Guided capture: the user photographs their own mug with an outline overlay, auto shutter, on-device cutout and a normalized canvas |
| MUST | Single-base scan: the user photographs a mug base, the app reads the design name on the device (OCR), matches it to the catalog, prefills the name, and the user confirms or edits. Names that are not printed or not readable fall back to fast manual search (section 4, issues 30 to 33) |
| MUST | Owned check: when a base scan matches a catalog entry, the result says whether the mug is in the collection and how many copies (issue 32) |
| MUST | "Is this mine?": the user photographs a mug side (or a base with no readable name) and the app says whether it matches a mug they own, using an image embedding of their own side photos, on the device only. Starts only if the spike says go (section 4, issues 29 and 37) |
| MUST | Catalog images as a separate, optional image pack (maintainer's own photos), with a remote kill switch |
| MUST | Simple, flat, playful design in the app's own style |
| MUST | **Fast, responsive, lightweight** (section 3) |
| MUST | Faster, simpler UX than the existing apps: few taps, no clutter |
| MUST | All catalog images look the same: same frame, same size, same background |
| LATER | Support: 2 or 3 one-time tip products that unlock one small cosmetic. Not in v1 (owner, 2026-12-18, section 4) |
| MUST | Settings screen and About screen (unofficial fan project, non-profit, built with AI coding agents) |
| MUST | English UI, all text in one place so more languages can be added |
| MUST | Every choice works on Android and on iPhone, so iOS can follow from the same code |
| NICE | Norwegian, Finnish and Swedish UI |
| SHOULD | Identify with Google Lens: when a scan finds no name, one tap hands the photo to Google Lens; the user brings the name back by paste. Nothing is sent before the tap (issue 36) |
| NICE | Bulk scan: many bases in one photo, with a review grid (v1.1 or later, issue 34) |
| NICE | Flip-card capture: the side photo taken in the same flow as the base scan (v1.1 or later, issue 35) |
| NICE | Identify any catalog mug from a photo (v2): needs licensed reference images, so it stays out of v1 (section 4) |

## 3. Fast, responsive, lightweight (MUST)

Performance is a feature. Design and animation must never cost speed. Targets, measured on a mid-range Android phone
(for example a 2022 device with 4 GB RAM) in a profile or release build, not in debug:

- Cold start to the first usable frame: under 1.5 s.
- Scrolling the catalog list with 500 mugs: 60 fps, no dropped frames you can see; frame build and raster time under
  16 ms in the Flutter performance overlay.
- Search results update on every key press with no visible lag at 500 mugs.
- Release size: the download size for an arm64 phone under 15 MB, measured with
  `bundletool get-size total --apks=<apks> --device-spec=<arm64 spec>` on the release app bundle. The APK file is
  larger because native libraries are stored uncompressed (the Flutter engine alone is about 11 MB), so the file size
  is not the target. Record the arm64 split APK and the universal APK sizes in each release as information. Decided
  2026-12-07 after the Android spike (`docs/research/android-ocr-spike.md`): arm64 APK 16.7 MB, download about 7 MB.
- Animations only in response to a user action, and built on transform and opacity only. A screen is usable at once:
  a page turn takes under 300 ms and its pop-up content settles within 300 ms after that; other motions stay under
  300 ms (timing table in `docs/design/style-guide.md`, section 10). No
  animated layout, no blur, no shadows, no looping animations, no animated gradients.
- Thumbnails are decoded at the size they are shown (`cacheWidth` / `cacheHeight`), never at full source size.
- Catalog JSON is parsed off the UI thread (`compute` or an isolate).
- Few and small dependencies. A new package needs a reason in the pull request.
- Camera, cutout, text recognition, image matching, billing and review code run only when the user opens that feature. Nothing of it runs at start.
- The image pack and every ML model stay out of the APK. A large download (image pack, model) needs the user's go-ahead. The small catalog refresh is automatic. Android text recognition uses the unbundled ML Kit model (about +0.7 MB on the arm64 APK, measured). The bundled model (about +11.6 MB on the arm64 APK, about +5.8 MB download) is not allowed.

## 4. Decisions

Made by the owner on 2026-12-03 unless noted.

- **Platforms:** Android and iPhone from one Flutter code base (owner, 2026-12-07). Android is built first and iPhone follows from the same code. Every choice below must work on both. Android-only code (the cutout
  plugin, text recognition, Play Billing details) sits behind a small interface so an iOS version can plug in. The repository has no
  `ios/` folder yet.
- **Stack:** Flutter (Dart). Plain Flutter widgets and the SDK where possible.
- **Name:** "Mukihylly" (Finnish for "mug shelf"). Final. No trademarked word in the name.
- **Accounts and sync:** none. No login, no server of our own, no cloud sync.
- **Storage:** all user data and photos on the device only. The collection is one versioned JSON document and the
  photos are files in the app's documents folder. The user can export a backup file and import it again through the
  share sheet. The app also relies on Android Auto Backup (iOS device backup later). The catalog cache and the image
  pack are left out of the system backup because they can be downloaded again. So are the image vectors and the
  matching model: the vectors are rebuilt from the photos (section 6).
- **Camera v1: guided capture only.** The user photographs their own mug. An outline overlay (handle on the right)
  guides the shot. The shutter fires by itself when the mug is centred, the phone is steady and the frame is sharp.
  A manual shutter is always there. The cutout runs on the device (ML Kit Subject Segmentation on Android, iOS later).
  The result is placed on a normalized canvas with a soft shadow baked into the image. Photos never leave the device.
- **Single-base scan is in v1** (owner, 2026-12-07). The user photographs the base of a mug in a circle guide. The app
  crops to the circle, reads the text on the device, drops the maker's boilerplate lines, matches the rest to the
  catalog (edit distance of 2 or less), and prefills the name field. The user confirms or edits. The scan never saves
  a result on its own, and OCR confidence is not used to rank matches (the catalog distance is). Several catalog
  entries with the same printed name show a short pick list with thumbnails, year and series. The feature is labelled
  "works for current mugs".
  - **Fallbacks:** about 4 of 14 bases in the real test photo print no design name. In the Android spike 13 of 32 bases (about 40 %) gave no readable name, mostly curved script, and some reads fail. These go to
    fast manual search, prefilled with any partial text. Manual search stays the main path and works at once without
    the scan. If the text engine is not available (no Play services, model not downloaded yet), the app says so and
    shows manual search. It never crashes.
  - **ABC Collection:** the base prints "ABC COLLECTION" and the letter is a drawn glyph, not text. When the app reads
    "ABC COLLECTION" it shows an A to Z letter picker.
  - **Packaging:** Android uses ML Kit Text Recognition, unbundled (model delivered by Google Play services, about
    +0.7 MB on the arm64 APK, measured, same pattern as the cutout). R8 strips ML Kit classes, so the app needs keep
    rules for `com.google.mlkit.**` and `com.google.android.gms.internal.mlkit_*`, and a release build must be started
    on a phone to test it (issue 31). iPhone uses Apple Vision `VNRecognizeTextRequest` (0 MB, no third-party
    SDK). Both sit behind one small Dart interface that returns text lines with boxes, through our own small platform
    channel. The `google_mlkit_text_recognition` plugin is not used: it hard-codes the bundled Android model (about
    +11.6 MB arm64) and pulls a large third-party iOS mirror.
  - **Privacy:** photos and recognized text stay on the device on both platforms. ML Kit sends diagnostics to Google
    (device and app information, performance data) and has no opt-out, so the Play Data safety form must declare it.
    On iPhone, Vision sends nothing. This is on top of the ML Kit cutout that the app already uses on Android.
  - **Gate, passed 2026-12-07:** the Android ML Kit spike on a real phone (issue 30) said go. 19 of 19 current-design
    bases with a plain name were read, and 12 of 12 snapped right where the name was in the test list. See
    `docs/research/android-ocr-spike.md`. Not tested: airplane mode after a fresh install, phones without Play services.
  - **Owned check:** when the scan matches a catalog entry, the result screen says "You have this, 2 copies" or "Not in
    your collection yet". It reads the collection data (section 6: mark and duplicates; copies are 1 plus
    duplicates). Only an `owned` mark counts. It never writes anything.
  - **Later (v1.1 or later):** bulk scan of many bases in one photo with a review grid (issue 34), and flip-card
    capture of the side photo in the same flow (issue 35).
- **"Is this mine?" is in v1** (owner, 2026-12-07), if the spike says go. The user points the camera at a mug side, or
  at a base with no readable name, and the app says whether it matches a mug they already own. The reference images
  are the user's own side photos (issue 23), never shop or catalog images. That avoids the copyright problem that
  parked catalog matching: shop terms forbid downloading their images.
  - **How:** an image embedding per stored side photo (DINOv2-small or MobileNetV3; not MobileCLIP, its licence is
    research-only) and nearest-neighbour search over the owned mugs, hundreds at most. It runs on the phone only. The
    model is downloaded after install with the user's go-ahead and is never in the APK. Photos and vectors never
    leave the device. The camera entry reuses the guided capture (issues 19 to 22).
  - **Vectors:** one per side photo, computed when the photo is saved and again when the model version changes. They
    are stored with the collection data, not the catalog (section 6).
  - **Risk and threshold:** a false "you already own this" is worse than a miss. The answer needs a similarity
    threshold. Below it the app says "no match in your collection" and offers manual search and the Google Lens
    button (issue 36). The same print in two colours or two sizes is the hard case.
  - **Gate:** a spike on the owner's own mugs and phone comes first (issue 29). Go means top-1 right on at least 90 %
    of owned mugs and at most 1 false "owned" for 20 not-owned mugs at the chosen threshold.
  - **Base scan stays as it is.** Base scans are still deleted after use. Bases with no name look alike, so the side
    print carries the matching. Only the side photo is stored.
  - **Not in v1:** matching the whole catalog by photo (v2). It would need licensed reference images. Scanning the
    base cannot identify designs whose base prints no name (older mugs, crown stamps, ABC Collection glyphs): the
    earlier verdict "bottom-stamp scanning is rejected" was wrong for current mugs (correction in
    `docs/research/recognition-and-capture.md`).
- **Quick scan** (owner, 2026-12-17; started in pull requests `feat/scan-matcher` and the scan screen). The user points the camera at
  one mug at a time and the app adds it to the collection with its catalog data (name, year, series, price).
  - **Matches against the catalog.** This replaces "never match the catalog" for this feature. The reference images are
    the image pack's cut-outs, which are local only (the scraped pictures are not licensed), so quick scan works in
    local builds until licensed reference images exist. The code takes its references from a vector file, so
    licensed images later mean new vectors, not new code (section 6, Catalog vectors).
  - **One mug at a time** first. A shelf photo with many mugs is a later, separate project.
  - **Auto-add with undo, else the top 5.** When the match is very sure (best score at or above T, a clear lead of at
    least M over the second, and the mug has no twin) the mug is added at once with an Undo chip. Otherwise the app
    shows the 5 closest catalog mugs to pick from. Twins are mugs that look too alike to tell apart by picture (the
    same print in 0.3 L and 0.4 L, or two colours of one print, or the very same photo): they are never auto-added.
  - **On the phone.** DINOv2-small as a TFLite model (flutter_litert, GPU accelerator off), downloaded or pushed
    after install, never in the APK; the vector file lives next to it. No MobileCLIP (research-only licence).
    Numbers and the gate are in `docs/research/recognition-and-capture.md`, "Spike result 2026-12-17". The spike used
    synthetic and cross-source photos; the owner's real photos still decide before the scan screen merges.
- **Support: no tip in v1** (owner, 2026-12-18). The first Google Play release has no in-app purchase, so the
  developer stays a non-trader on Google Play and their address and phone number stay private (from 1 March 2027
  Google shows them for personal accounts that declare trader status, and in-app purchases count as a trader sign).
  The tip products, the cosmetic they unlock and the 14-day or 10-mug unlock below stay as the design for later; they
  are not part of the v1 release. No grant applications for now, and no permission request to Moomin Characters
  before the app goes public (also owner, 2026-12-18).
- **Catalog data:** JSON, not Parquet. The maintainer writes it by hand from facts, in own words, and publishes it as
  CC0. Corrections come in through a Forgejo issue template in the catalog repository. The catalog is built by the `muki` tool in
  `tools/catalog/` (plan in `docs/design/photo-to-catalog.md`).
- **Catalog hosting and refresh:** static files on Cloudflare Pages (Cloudflare R2 is the fallback), under a URL the
  maintainer controls. A small `manifest.json` carries the version, a SHA-256 per file and the image switch. The app
  ships a bundled snapshot of the catalog, shows the newest valid copy at once and refreshes in the background after
  the first frame. The catalog URL stays configurable.
- **Mug names in the catalog:** the catalog uses the real mug names. This is data that identifies products. The
  Moomin-names rule in `AGENTS.md` is carved out for catalog data only (mug names in catalog entries, ids, image
  file names in the pack, and their display). The app name, icon, store title, interface text and theme names stay
  free of Moomin names. One more place names the rights holders: the About disclaimer (see below).
- **Catalog images:** a full picture catalog as a separate image pack the user can download and remove. It is not in
  the APK. It uses only the maintainer's own photos of real mugs, never pictures copied from shops or collector sites.
  The manifest has a remote kill switch flag that hides all catalog images. Risk: the mug prints are third-party art,
  so a rights holder can still demand a takedown, and the kill switch lets the maintainer hide every image at once
  without an app update.
- **Not yet owned:** a view of all mugs ever made that the user does not own, with filters (in shops now, retired,
  seasonal or limited).
- **Collection fields:** per mug, an estimated value (typed by the user, with the maintainer's rough range from the
  catalog as the fallback), a duplicates count and a date added (automatic). The overview shows the total estimated
  value and the counts. Values are rough guides, not valuations.
- **Support (design for later, not in v1, see "Support: no tip in v1" above):** 2 or 3 non-consumable tip products through Play Billing (StoreKit later), using Flutter
  `in_app_purchase`. All of them unlock the same one small cosmetic, for example a scenery theme. No functionality is
  ever locked. A second cosmetic unlocks for everyone after 14 days of use or 10 owned mugs, together with a gentle
  store-rating prompt (the stores' In-App Review API). No reward is tied to reviewing, because store policy forbids
  it. There is no external donation link in v1.
- **Settings:** one small, cute screen: scenery, catalog refresh, backup export and import, image pack download and
  remove, about.
- **About:** an unofficial fan and passion project, not affiliated with Arabia, Fiskars or Moomin Characters,
  non-profit, built and maintained with AI coding agents, with links to the source repository and the licence. The text
  follows the draft in `docs/research/support-reviews-disclosure.md`. This disclaimer names the rights holders because
  that is its purpose. It is the one text outside the catalog that may do so.
- **Source code:** the app is open source. The licence is not chosen yet.
- **Design style:** the app's own style: coloured-pencil Nordic scenery (default) and an ink-print set, from concept round 3. The interface is a pop-up book: pages turn, content pops up, and things outside the story are
  sticky notes (`docs/design/style-guide.md`, decided 2026-12-07). One scene per app session, or locked to one in settings (issue 12). No licensed Moomin art, no Moomin names.
- **Data model:** see section 6. Collection data (marks, value, duplicates, date added) is stored separately from the
  catalog, keyed by mug id.

## 5. Open questions

1. **Same look for catalog images:** the maintainer's photos need the same cutout, canvas and shadow as the in-app
   capture (issue 22). The tool that makes the image pack is `muki` in `tools/catalog/`; its image phases are not built yet. Until the
   pack exists, the app frames whatever image it gets (issue 9).
2. **Mug data fields:** beyond the fields in section 6: volume, EAN, designer, market (country-only releases),
   Finnish, Swedish and Norwegian names for search, and `replaced_by` for merged ids. Not decided.
3. **Currency:** v1 shows values in the currency of the catalog's `value_hint` (EUR). A user-chosen currency is not
   decided.
4. **Store listing:** wording only. Keep the maker and Moomin names out of the title, short description, icon and
   keywords, and say it is a fan app. Whether the long description may name Arabia once, factually, is the owner's
   call.
5. **Play Console and tax setup:** only needed when the tip comes back after v1: the tip products, the payments
   profile, tax details and the EU trader status. Not needed for v1 (no tip, non-trader).
6. **Release target and timeline:** not decided.
7. **Licence of the code:** not chosen.
8. **Image pack size and host:** one file about 6 MB for 200 mugs is expected. Cloudflare Pages allows files up to
   25 MiB. Past that, the pack moves to R2. Measure after the first pack is built.

## 6. Data model

Catalog file (`assets/catalog/sample.json` is the reference for the first four fields):

```json
{
  "schema": 1,
  "version": 1,
  "updated": "2026-12-02",
  "mugs": [
    {
      "id": "vd-1998-lantern",
      "name": "Lantern Valley",
      "year": 1998,
      "retired": 2001,
      "edition": "seasonal",
      "series": "Valley Days",
      "image": "vd-1998-lantern.webp",
      "source_url": "https://example.org/mugs/vd-1998-lantern",
      "value_hint": { "low": 20, "high": 40, "currency": "EUR" }
    }
  ]
}
```

- `id`: stable string, unique, never reused, lowercase letters, digits and hyphens only. Collection data and photo
  file names are keyed by it.
- `name`: required. All other fields are optional; a missing field shows nothing in the UI.
- `year`: the year the mug came out. `retired`: the year it was last sold. No `retired` means it is in shops now.
  The maintainer fills `retired` for every retired mug.
- `edition`: `regular` (the default when missing), `seasonal` or `limited`.
- `value_hint`: the maintainer's rough range per mug, rounded, from public asking prices a few times a year. `low` and
  `high` are numbers, `currency` is an ISO code. It is a rough guide, not a valuation. The app never fetches prices
  from a marketplace.
- `image`: a file name inside the image pack. The app never loads an image from a URL. A mug with no `image`, a
  missing file, a failed load, no image pack or the kill switch on shows the placeholder, never an error. The app
  never trusts the size of the source image. The sample file has names only and ships no images.
- `schema` is the format number. A missing `schema` reads as 1. The app reads 1 and 2. Schema 2 (written by
  `tools/catalog`) only adds optional fields (`introduced`, `series_id`, a top-level `series` list and `replaced`
  map) and keeps `year` filled, so a schema 1 reader works on it. Any other `schema` is an error shown to the user,
  not a crash.
- `version` is the data version. It goes up by one on every publish, so the app never rejects a catalog for its
  `version`; it only compares it with the cached one.
- Unknown fields are ignored.

Manifest (`manifest.json`, next to the catalog on the host):

```json
{
  "schema": 1,
  "version": 42,
  "updated": "2026-12-02",
  "images_enabled": true,
  "files": {
    "catalog": { "url": "catalog.v42.json", "sha256": "..." },
    "images": { "url": "images.v7.pack", "sha256": "...", "bytes": 6300000, "version": 7 }
  }
}
```

- Only `manifest.json` has a short cache time. The other files have versioned names and a long one.
- The app checks `manifest.json` with `If-None-Match`. On a new `catalog` it downloads the file, checks the SHA-256,
  parses it, and only then replaces its cache. Any failure keeps the old copy.
- `images_enabled: false` is the kill switch. The app then shows no catalog images. A missing flag means `true`.
  The app keeps the last flag it saw, so the switch also holds offline.
- An unknown `schema` is an error shown to the user, not a crash.

Pack file (used by the image pack and by the backup file): one plain file with a 4-byte magic, a 4-byte header
length, a JSON header (`{"entries":[{"name":"...","offset":0,"length":0}]}`), then the bytes of all entries. The
image pack holds one WebP per mug, named by the catalog `image` field, all on the same canvas. An entry may carry
`"cutout": true` (missing means false): the picture is a baked paper cut-out (512 px WebP with alpha, its own paper
margin, pencil edge and flat shadow, made by `tools/photos/cutout.py`), which the app draws bare, with no print card,
in the footprint of a pencil mug. A photo of the user's own carries the same flag as `photoCutout` in its collection
entry. The camera flow bakes it on the phone (`lib/logic/cutout_bake.dart`, same look as the Python tool, numbers in
`lib/logic/cutout_style.dart`, seeded from the mug id) from the segmenter mask, as a 512 px PNG, in its own isolate,
one bake at a time. When the segmenter fails, times out or its mask is refused, the picture is the print-card photo
and the flag is not set. The backup holds `collection.json` and `photos/<mug id>.png`. See issue 17.

Catalog vectors (quick scan, `catalog.vec`; written by `tools/recognition`, read by `lib/data/vector_file.dart`). The
catalog photos are turned into vectors once, on a computer, so the phone only embeds the scan. One file next to the
model, `<documents>/recognition/model.tflite` and `<documents>/recognition/catalog.vec`, both left out of backups
and out of the APK. Little endian:

| field | type | meaning |
|---|---|---|
| magic | 4 bytes | `MKVC` |
| version | u16 | 2 |
| model id | u16 length, then UTF-8 | names the model and the preprocessing (`dinov2-small-cls224-hsv03-int8w-v1`) |
| model bytes | u32 | the exact size of the model file that made the vectors |
| model sha256 | 8 bytes | the first 8 bytes of that file's SHA-256 |
| dims | u16 | 576 |
| dtype | u8 | 0 = float32 (the only one the app reads), 1 = float16 (reserved) |
| count | u32 | number of vectors |
| id count | u32 | number of mugs |
| T | f32 | auto-add score threshold, finite, above 0 and at most 1 |
| M | f32 | auto-add margin, finite, 0 to 1 |
| ids | id count x (u16 length, UTF-8) | catalog mug ids |
| owner | count x u16 | for each vector, the index into ids (a mug has 4 vectors: the cut-out and 3 augmented copies) |
| twin count | u32 | |
| twins | twin count x (u16, u16) | id indexes of two mugs that must never be auto-added |
| padding | zeros | up to the next multiple of 8 from the file start |
| vectors | count x dims x dtype | each row has length 1 |

The app checks the file before it trusts it: the model has the size named in the header (at start-up) and the SHA-256
start (when the model loads), the file is as long as its header says (checked before anything is allocated), T and
M are in range (a NaN or negative T would auto-add every scan), and `dims` is 576. A file that fails is treated as
not installed. The model loads at the first match and is unloaded after 60 seconds with no match.

A vector is 576 floats: the 384-d CLS token of DINOv2-small (L2-normalised) and a 192-bin HSV histogram of the mug
pixels (12 x 4 x 4, square root, L2-normalised, weight 0.3), the whole thing L2-normalised again. The score of a
mug is its best dot product. Preprocessing is fixed (512 px RGBA cut-out over white, area resize to 224, ImageNet
mean and std) and lives in `tools/recognition/recog/preprocess.py` and `lib/logic/mug_features.dart`, which must stay
equal; a parity test compares them. The mug mask for the histogram is derived from the finished cut-out (solid,
not paper coloured, away from the edge). Rule: auto-add when the best score is at least T, leads the second by at
least M, and the best mug is in no twin pair.

Collection (local, one JSON document, `collection.json` in a backup):

```json
{
  "version": 1,
  "entries": {
    "vd-1998-lantern": { "mark": "owned", "value": 35, "duplicates": 1, "added": "2026-12-03" }
  }
}
```

- `mark`: `owned` or `wishlist`. No entry means no mark.
- `value`: what the user thinks the mug is worth, a number, optional. Per copy. Empty means "use the catalog range".
- `duplicates`: how many extra copies beyond the first, a whole number, 0 by default. Only for owned mugs.
- `added`: an ISO date, set by the app when the mug gets its mark (and again when the mark changes). Never typed.
- `photoCutout`: `true` when the own photo is a baked paper cut-out (drawn bare, no print card). Belongs to one photo file: a new
  photo or none drops it. Missing means false.
- Entries for an id that is not in the catalog are kept, because the catalog may change. Unknown fields are kept.
- Total estimated value: the sum over owned mugs of the value per copy times (1 + duplicates). The value per copy is
  the user's `value`, or else the middle of the catalog `value_hint`, or else nothing (the mug adds 0 and is counted
  as "no value"). The screen says "about" and shows how many mugs used the catalog range.
- User photos are files, not fields: `<documents>/photos/<mug id>.png`. Image pack: `<documents>/image_pack/`.
  Catalog cache: `<documents>/catalog/`.
- Image vectors for "Is this mine?" (issue 37): one file per model version, `<documents>/vectors/<model id>.bin`, with
  one vector per side photo, keyed by mug id. They are not in `collection.json` and not in the catalog. They can be
  rebuilt from the photos, so they need no backup of their own: the backup file and the system backup leave them
  out, like the catalog cache. A missing file, or a file from another model version, is rebuilt from the photos. The
  downloaded model lives in `<documents>/models/` and is also left out of backups.

## 7. Work items

Each item is a small issue (see `issues/`, with the order and dependencies in `issues/README.md`). Items that wait
for the maintainer say so.

1. Flutter Android app shell.
2. Mug data model with JSON read and write.
3. Load the catalog from a URL with a local cache.
4. Catalog list screen with name search.
5. Mug detail screen.
6. Owned and wishlist marks on each mug.
7. Save marks on the device.
8. Flat, playful theme.
9. Same-frame image widget.
10. Support: tip products that unlock a cosmetic. Not in v1 (owner, 2026-12-18). Waits for issue 12 and a scene to unlock.
11. English text in one place.
12. Scenery themes. Waits for the scene images.
13. Catalog manifest, SHA-256 check and background refresh.
14. Not-yet-owned view with filters.
15. Collection fields: estimated value, duplicates, date added.
16. Collection overview: total value and counts.
17. Pack file format.
18. Backup export and import.
19. Guided capture: camera, outline overlay, manual shutter.
20. Guided capture: auto shutter.
21. Guided capture: cutout.
22. Guided capture: normalized canvas with soft shadow.
23. My photo of a mug.
24. Image pack: download, verify, remove.
25. Catalog images from the pack, with the kill switch.
26. Settings screen.
27. Everyone's treat and the store-rating prompt. Waits for issue 12 and a scene to unlock.
28. About screen.
29. Spike: match a new side photo against the owner's own stored side photos by image embeddings (gate for 37). Needs the owner's mugs and phone.
30. Spike: Android ML Kit text recognition on a real phone (gate for 31 to 33). Done 2026-12-07, go.
31. Text recognition interface: Dart API, Android unbundled ML Kit and iPhone Vision channels.
32. Single-base scan flow: circle guide, crop, OCR, boilerplate filter, catalog snap, editable confirm, owned check, fallback search.
33. ABC Collection letter picker.
34. Bulk scan with a review grid. Later.
35. Flip-card side-photo capture, reusing issues 19 to 23. Later.
36. Identify with Google Lens: photo handoff when no name is read.
37. "Is this mine?": match a camera photo against the user's own side photos on the device. Waits for issue 29 to say go.

Not in the app code: the catalog build (`tools/catalog/`, which may move to its own repository), the Forgejo correction
template and the Play Console setup.
