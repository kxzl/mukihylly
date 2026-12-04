# Mukihylly catalog tool (`muki`): plan

Status: draft plan, 2026-12-03. Time and speed numbers are estimates; measure them in the pilot.

## Workflow

1. **Light box, once (1 h).** Matte mid-grey sweep, not white: white mugs vanish on white, and grey gives a neutral
   white balance reference. Two lamps at 45 degrees through baking paper or bounced off foam board. Tape marks for mug,
   lamps and phone stand. Shoot with the phone (better sensor, and it matches what v2 users shoot). Open Camera with
   exposure, white balance and focus locked; fire with the volume key or a 2 s timer.
2. **Pilot of 10 mugs** (white, dark, very glossy). Tune the pipeline before shooting the rest.
3. **Shoot each mug twice:** side A handle right, side B handle left. No renaming on the phone. The DCIM folder syncs
   to `~/mukihylly-photos/inbox/` with Syncthing (adb pull as fallback). Mugs without photos skip this. For borrowed
   mugs, the kit packs into one bag.
4. `muki ingest`: pairs inbox photos in time order (A, B, A, B) into `raw/pending-0001/{a,b}.jpg`. A gap over 3 min or
   an odd count is flagged.
5. `muki process`: cutout, normalize, export. Cached by (raw sha256, settings hash, model), so reruns redo only changes.
6. `muki serve`: local form with the photo pair next to the fields. Type name and year, id is suggested, Save writes
   `mugs/<id>.yaml` and renames the raw folder. The overview page is the contact sheet with QA warnings.
7. `muki check`, `muki build` (writes `dist/`), `muki publish --dry-run` (diff against live), `muki publish` (wrangler).

## Where it lives

Owner decision (2026-12-03): `tools/catalog/` in the app repo on Forgejo for now. Split it into its own repo
(`mukihylly-catalog`) when the app goes public, because the data is CC0, the app licence is still open, and the release
cycles differ. Only code, YAML and schema live in git; photos and build output stay out (AGENTS.md bans binaries).

The contract between the repos is `schema/catalog.schema.json` plus the `schema` number. `muki build --sample` writes a
small image-free sample for the app's `assets/catalog/`.

```
tools/catalog/      pyproject.toml uv.lock README.md
  muki/cli.py       argparse subcommands, `python3 -I -m muki ...`
  muki/ingest.py    inbox -> raw/<id|pending-n>/{a,b}.jpg, pairing, EXIF rotate
  muki/process.py   mask, normalize, canvas, shadow, WebP sizes, QA flags, embed view
  muki/sheet.py     contact sheet PNG + HTML grid (A|B per mug, warnings in red)
  muki/form/        server.py (stdlib http.server) + index.html (plain JS, no build step)
  muki/model.py     load/save YAML, dataclasses, id rules
  muki/check.py     schema + cross-file rules
  muki/build.py     catalog, image index, manifest, _headers; deterministic output
  muki/publish.py   diff vs live, wrangler deploy, write published/manifest.json
  muki/draft.py     optional llama.cpp vision drafts (phase 5)
  schema/           catalog.schema.json, mug.schema.json
  mugs/<id>.yaml    one file per mug, the source of truth; series.yaml (names, order)
  overrides/masks/<id>-<side>.png   hand-fixed masks, used if present
  published/manifest.json           last live manifest (version bump, id checks)
  tests/            pytest; synthetic images drawn in code (grey sweep + coloured cylinder)
~/mukihylly-photos/{inbox,raw}      outside git, backed up
build/ (cache) and dist/ (output) are gitignored
```

## Processing steps

Fixed constants at the top of the file, as in `~/Documents/mug-shelf-concepts/export_webp.py`.
- EXIF transpose, downscale to 2048 px.
- Mask with rembg. Keep the largest part. Fill only small holes (glare); the handle gap stays open.
- White balance and exposure: per-channel gains that move the grey sweep to the target grey, clamped to plus or minus
  25 %, so a red mug stays red.
- Glare: fix it optically first (big diffused light, optional cross-polarizing film and clip-on CPL, about 25 EUR). In
  software only soften clipped hotspots a little; never paint them out.
- Crop to the mask box, scale the body height to a fixed share of the canvas, centre, fixed bottom margin, baked-in soft
  elliptical contact shadow.
- Transparent WebP, method 6, quality loop to a byte cap. Reuse `encode()` and `premul_resize()` from export_webp.py.
- QA flags: mask touches the frame edge, mask area out of range, more than one part, gain clamped, A/B size mismatch.
- Also write an unshipped `embed/<id>-<side>.png` (square, 448 px, plain grey, no shadow) as the v2 recognition input.

## Data schema sketch

`mugs/<id>.yaml` (source):
```yaml
id: vd-1998-lantern        # [a-z0-9-], stable, never reused; replaced_by if merged
name: Lantern Valley
aliases: []                # other-language names for search
introduced: 1998
retired: 2001              # null = still sold
designer: null
series: valley-days        # key into series.yaml
edition: regular           # regular|seasonal|limited|special|exclusive
season: null               # spring|summer|autumn|winter|null
volume_dl: 3
value: {low: 30, high: 50, currency: EUR, as_of: 2026-11}   # optional, 10 EUR steps
photo: {sides: [a, b], credit: own}   # own|borrowed; sides: [] means no image
source_note: own mug and box          # never shipped
draft_fields: []                      # filled by the vision model, not yet confirmed
```

`catalog.vN.json` (CC0, text only): `schema, version, updated` and a `mugs` list of shipped fields. No image refs, so
the kill switch never touches the catalog. During the move it also writes `year` = `introduced` for schema 1 apps.

`images.vN.json`: `{base:"img/", sizes:{t:192,d:640}, mugs:{"<id>":{"a":{"t":[file,sha256,bytes],"d":[...]},"b":{...}}}}`.
File names carry the content hash (`vd-1998-lantern-a-d.3f9c2e1b.webp`).

`manifest.json` (short cache):
```json
{"schema":2,"version":42,"updated":"2026-12-03","min_app":"1.0.0",
 "catalog":{"url":"catalog.v42.json","sha256":"...","bytes":61234},
 "images":{"enabled":true,"index":{"url":"images.v42.json","sha256":"...","bytes":9120},
           "total_bytes":14200000,"hidden":[]},
 "embeddings":null}
```

Kill switch:
- `images.enabled:false`: the app deletes cached images and shows placeholders. `hidden:[ids]` does it per mug.
- `muki publish --kill-images` sets the flag and leaves the image files out of the deploy.
- Works only if the app checks the manifest on every launch.

Budget estimate: thumbnail 192 px about 8 KB, detail 640 px about 30 KB. For 200 mugs about 1.6 MB thumbnails (side A)
plus 12 MB detail (A and B), about 14 MB. Per-file serving, not a zip: a new mug adds 3 files. About 600 files, well under
the Pages limit of 20,000. The app fetches all thumbnails when the user opts in to images, detail images on demand.

## Validation (`muki check`, also run by build)

- Schema and unique ids.
- No published id disappears unless `replaced_by` points to a live id.
- 1990 <= introduced <= next year; retired >= introduced; value low <= high.
- Series key exists; each listed side has a processed image; `draft_fields` is empty; no http URL in text fields.

## Build and publish

- Deterministic build: sorted keys, no timestamps (`updated` = newest edit date in the data). Version = live + 1.
- `dist/`: manifest, current and previous `catalog.vN.json` and `images.vN.json` (no 404s mid-update), `img/`,
  `_headers` (manifest `max-age=300`, everything else `immutable`).
- Dry run: `muki publish --dry-run` lists added, changed and removed mugs, file count and bytes. `muki serve --dist`
  serves the build for a debug app with `--dart-define=CATALOG_URL=http://<pc>:8000/manifest.json`.
- Publish: `npx wrangler pages deploy dist --project-name mukihylly-catalog`. Pages git integration does not support
  Forgejo, so it is a direct upload that replaces the whole site.
- App side (separate app issue): after the first frame, fetch the manifest with `If-None-Match`; on a new version
  download the catalog, check SHA-256, swap the cache; images follow the image index by hash difference.

## Dependencies and licences

Python 3.12 with uv. Pillow (MIT-CMU), numpy (BSD-3), opencv-python-headless (Apache-2.0), PyYAML (MIT), jsonschema
(MIT), pytest (MIT). Background removal with rembg (MIT) and onnxruntime (MIT):
- **birefnet-general** (MIT): best edges and handle gaps, about 10 to 30 s per image on CPU. Default; 400 images run
  unattended in 1 to 3 h.
- **isnet-general-use** (Apache-2.0): about 2 to 4 s. Fast fallback.
- **u2net** (Apache-2.0): about 1 s, softer edges, drafts only.
- Not BRIA RMBG 1.4 or 2.0: non-commercial licence.

Other: wrangler via npx, Open Camera (GPL-3, phone), Syncthing (MPL-2.0), llama.cpp (MIT) with a Qwen2.5-VL build whose
licence is Apache-2.0 (check the exact size), DINOv2-small (Apache-2.0) for v2 vectors.

## Vision drafts (optional, last)

`muki draft <id>` sends side A to the local llama.cpp server. It asks only what the photo shows: main colours, the scene
in a few words, a suggested series from `series.yaml`. Never names, years, designers or values: the model cannot know
them and could repeat collector-site text. Drafted fields go in `draft_fields`, highlighted in the form until confirmed.
About 30 to 60 s per image on CPU, so an overnight batch.

## App guided capture as the maintainer tool

The app can reuse the same outline overlay, and later get a hidden maintainer mode that shoots A and B and shares them
to the PC. It cannot replace the desktop pipeline: ML Kit cutout is weaker than BiRefNet, and raw photos must stay on
the desktop for reruns and v2. Revisit after the user camera screen ships.

## Time estimate (hands-on)

- Setup and pilot: 2 to 3 h.
- Shooting: about 1 min per mug, 3.5 to 4 h for 200 over a few sessions, plus travel for borrowed mugs.
- Processing: unattended. Contact sheet review about 30 min, retakes for about 10 % about 45 min.
- Facts: 3 to 4 min per mug checked against a primary source (box, product page): 10 to 13 h.
- **Total about 18 to 22 h**, mostly fact entry. Images can lag behind facts.
- **New mug, under 10 min:** setup from tape marks 3 min, shoot 1 min, ingest and process 1 to 2 min, form 2 min,
  check, build and publish 1 min.

## Build order

1. **Facts only (about 1 day):** model, schema, check, build of catalog and manifest, publish, `--sample`. A real
   catalog goes live with no images. Tests: id rules, years, determinism, the removed-id check.
2. **Images offline (about 2 days):** ingest, process, contact sheet. Pilot on 10 mugs. Tests with a synthetic
   cylinder on grey: centring, scale, gain clamp, QA flags.
3. **Form (about 1 day):** `muki serve` with photo pairs, id suggestion, inline errors.
4. **Image pack and kill switch (about 1 day, plus one app issue):** image index, hashed names, `_headers`,
   `--kill-images`.
5. **Later:** embedding export (v2), vision drafts.

## Decided

- Image pack of own photos with a kill switch: the owner accepted the takedown risk (2026-12-03).

- Tool lives in `tools/catalog/` of the app repo until the app goes public (2026-12-03).
- Every size and colour variant is its own catalog entry with its own id (2026-12-03).
- Photos: grey sweep, transparent output, all mugs scaled to the same height (2026-12-03).
- Processed photos are all rights reserved (catalog text stays CC0) (2026-12-03).
- Raw photos live in a Garage S3 bucket on the home cluster, deployed for this and for the planned CNPG backups
  (ADR-0013). The tool reads and writes raws through the S3 API (2026-12-03).
- The About disclaimer may name Moomin Characters, Arabia and Fiskars to state non-affiliation (2026-12-03).

## Open questions

1. Schema 2 fields (introduced and retired instead of year, edition, value) for SPEC section 6.
