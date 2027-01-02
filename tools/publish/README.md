# publish: put the local catalog on the public host

One script, `publish.py`, Python 3.12, standard library only (boto3 only to talk to R2). It takes the built local catalog
folder (`catalog.json`, `images.pack`, `manifest.json`, `recognition/catalog.vec`, `recognition/model.tflite`), bumps the
version, uploads content-named objects first, reads each back, writes `manifest.json` last, then keeps the last 10
releases. How that folder is built: `tools/catalog/live/README.md`. The app adopts a catalog only when its version is higher than the one it shows, so a rollback republishes old
bytes as the next version.

## Host and secrets

Public read-only R2 bucket `mukihylly-catalog-public`. The write token lives in `~/.config/mukihylly-r2/`
(files `account_id`, `access_key_id`, `secret_access_key`; or the environment variables `MUKI_R2_ACCOUNT_ID`,
`MUKI_R2_ACCESS_KEY_ID`, `MUKI_R2_SECRET_ACCESS_KEY`). Nothing is printed and nothing goes in the repository. The public
address is `--public-url` or `MUKI_PUBLIC_URL`: when set, every read-back goes through it anonymously, the way the app reads.
`--store dir:PATH` publishes into a folder instead (staging, tests).

## Live host

Bucket `mukihylly-catalog-public` on Cloudflare R2, public at `https://pub-994b1d3903304ab98c3edb280b77effa.r2.dev`
(r2.dev: rate-limited, fine for the start; move to a custom domain on Cloudflare before many users). First publish:
version 9004 on 2026-12-20. Release and test builds of the app pass

    --dart-define=CATALOG_URL=https://pub-994b1d3903304ab98c3edb280b77effa.r2.dev/manifest.json

## Commands

Run from `tools/publish`. `uv run --extra r2` brings boto3; with `--store dir:` plain `python3 -I` is enough.

    export MUKI_PUBLIC_URL=https://pub-994b1d3903304ab98c3edb280b77effa.r2.dev
    SRC=$HOME/.claude/handovers/mukihylly-7acf8d0d/local-catalog
    uv run --extra r2 python -I publish.py publish --src $SRC --dry-run   # lists what goes up, writes nothing
    uv run --extra r2 python -I publish.py publish --src $SRC
    uv run --extra r2 python -I publish.py status                         # live version, kept releases, denylist
    uv run --extra r2 python -I publish.py rollback --dry-run             # newest older release, other content, not rolled back
    uv run --extra r2 python -I publish.py rollback [--to 9004]           # as version live+1
    uv run --extra r2 python -I publish.py takedown m-12 --src $SRC --reason "notice 2026-12-20" --dry-run
    uv run --extra r2 python -I publish.py takedown m-12 --src $SRC --reason "notice 2026-12-20"
    uv run --extra r2 python -I publish.py images off                     # kill switch, same version; `on` to undo

What `publish` refuses: a folder whose `manifest.json` hashes do not match `catalog.json` and `images.pack` (a rebake is
mid-way), files changed in the last 60 s (`--min-age`), a catalog image missing from the pack or a pack entry no mug
uses, vectors made with another model than `recognition/model.tflite`, vector ids the catalog does not have, a
denylisted picture (local or host denylist; matched by mug id, file name or the picture's bytes), and an empty catalog
or one that lacks a live mug. The last two print what would go and need `--allow-removals`. Unchanged content
publishes nothing (`--force` overrides).

A `photo_credit` is checked too: it needs a mug with an `image`, and it must fit the picture. Compared with the live
release, `publish` stops when a name is new or changed while the picture's bytes are the same, and when the name is the
same while the bytes are not (also when the live release cannot be read). Look at the picture in `images.pack`, then
pass `--credit-ok MUG` (once per mug) or fix `SRC/catalog.json`. Taking a name away (`""` or no field) needs no flag.

`--dry-run` on `publish`, `rollback`, `takedown` and `images` writes nothing; it lists every upload and every `DELETE`.

`rollback` remembers what it undid (`rolled_back` in the release record): a second `rollback` goes further back or
stops, it never returns to a rolled-back release or to one that never went live. `--to N` still picks any kept release
that went live. A version number is never used twice: the next one is above every version seen on the host, also a
failed publish.

After a `rollback` that failed or was interrupted, run `status` first: if the version already went up, running it
again goes back one release further. "version N IS live, only the clean-up failed" means just that.

`rollback` does not bring back a name: a `photo_credit` of the older release that differs from the live one becomes
`""` (the app says "a collector"), all of them when the live catalog cannot be read.

Run one command at a time. A run stops if the manifest changed after it planned (`images off` meanwhile is kept off),
but that is a check, not a lock.

## First real dry run: check

1. `status`: `releases/vN.json` exists for the live version N, and no record is above N.
2. Was N itself a rollback made by an older version of this script? Its record lists nothing as rolled back, so the
   first `rollback` could return to the bad release. Use `--to`.
3. `publish --dry-run`: `N -> M`, M above every version on the host and in the local catalog. More than one step up
   means leftovers.
4. Every `DELETE` line: none may name a file from the `status` list. With under 10 records and an empty denylist, only
   orphans should be listed.
5. `scenes.*`, `sponsors.*`, `model.*` say `have` if unchanged; `images_enabled` is what you expect; the denylist count
   matches.
6. No other publish, takedown or `images` command is running.
7. The real run: set `MUKI_PUBLIC_URL` (or `--public-url`). Without it the read-back goes to the bucket, not to the
   address phones use.

`takedown MUG` takes the picture out of the **live release**, not out of your folder's build: nothing else in `SRC`
goes live. In order it:

1. records the mug in `SRC/denylist.json` and in `denylist.json` on the host (from here on no publish and no rollback
   can bring the picture back),
2. publishes the live catalog, pack and vectors minus that picture as a new version,
3. deletes every image pack on the host that holds it, and the release records that point at one. That is normally
   every older release, so **there is no rollback after a takedown**,
4. drops it from `catalog.json` and `images.pack` in `SRC` and fixes their hashes in `manifest.json`.

If it fails or is interrupted, run the same command again. A mug merged into this one (`replaced` in the catalog) is
taken down with it. `--reason` stays in `SRC/denylist.json`; the public copy leaves it out. With `--no-publish` only `SRC` is changed; the next
`publish` removes the old packs too. Left for the maintainer: purge the CDN cache for the deleted URLs (custom domain),
delete the source photo and master (the command warns about other `*.pack` files in `SRC` that still hold the picture),
answer the notice. The vector file is kept (embeddings, not the picture).

## A withdrawn name

A name taken back is gone from the live release at once, but the older releases kept for `rollback` (up to 10) still
hold it on the public host. Deleting those is a choice, not automatic: it is usually every older release, so **there is
no rollback afterwards** (until the next publishes).

1. Set `"photo_credit": ""` for the mug in `SRC/catalog.json`, run `publish`.
2. Wait a day (phones may hold the replaced manifest that long), with `SRC` unchanged.
3. `uv run --extra r2 python -I publish.py --keep 1 publish --src $SRC --dry-run`: says "nothing changed" and lists
   each `DELETE`. Anything else means `SRC` differs from the live release: sort that out first.
4. The same without `--dry-run`.
5. `status` must list only the live version. A record above it (a failed publish) stays and may hold the name: delete
   that file and its objects by hand in the bucket.
6. Purge the CDN cache for the deleted URLs (custom domain). Take the name out of the repository README
   (`tools/catalog/live/photographers.py`).

## Exchange rates (before a publish)

`rates.py` writes the ECB euro reference rates into `catalog.json` as an optional `eur_rates` object, so phones convert
NOK and SEK at a current rate. No new file, no manifest change, no new network path for the app: the rates travel inside
the catalog. The app uses them when present and sane (positive, within 50 percent of its built-in NOK 11.6 and SEK 11.2),
otherwise the built-in fixed rates. Standard library only; it never publishes.

    python3 -I rates.py $SRC/catalog.json --dry-run    # fetch, check, print; writes nothing
    python3 -I rates.py $SRC/catalog.json              # writes eur_rates, fixes the catalog sha256 in $SRC/manifest.json
    uv run --extra r2 python -I publish.py publish --src $SRC --min-age 0   # the file just changed, so skip the 60 s guard

Result in the catalog: `"eur_rates": {"NOK": 11.4837, "SEK": 11.0512, "updated": "2026-12-19"}`. It fetches
`https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml` (public, free; the ECB updates it on working days around
16:00 CET). It stops and writes nothing if a rate is missing or outside the sane band. `--xml FILE` reads a saved copy.
Rates are part of the catalog content, so a new rate makes the next publish a real change. The step is optional: without it the
app uses its built-in rates. A rebuild of `catalog.json` may drop `eur_rates`, so run the step after the last rebuild.

## Objects on the host

    sponsors.<sha12>.json      the "Thank you, sponsors" list, optional (see below)
    manifest.json              only mutable file that phones read (cache 60 s)
    catalog.vN.json            version N inside
    images.<sha12>.pack  catalog.<sha12>.vec  model.<sha12>.tflite     immutable, cache one year
    scenes.<sha12>.pack        the free scene pack, optional (see below), immutable
    releases/vN.json           manifest of release N plus pack entry names and content hashes
    denylist.json              mug ids that never get a picture again

## Sponsors list

`SRC/sponsors.json` (made by `tools/sponsors/fetch_sponsors.py --out $SRC/sponsors.json`) is published as the
`sponsors` entry of the manifest, an immutable `sponsors.<sha12>.json` with a sha256 and size, uploaded and read back
like the other objects. A bad file (not schema 1, a sponsor without a name, over 200 kB) stops the publish before
anything is written. A publish with no `sponsors.json` in `SRC` keeps the live list. A changed list alone is a content
change, so it publishes a new version (phones fetch the unchanged catalog again under the new version number).
`rollback` does not roll the list back: it carries the live one.

## Scene pack

Extra scenes that are not bundled in the app ship as one free pack. Their sources live in `tools/scenes/pack-src`
(listed as `packScenes` in `lib/ui/screens/settings/scenes.dart`; `tools/pencil/scenes14/install.py --pack` puts a new
one there). `tools/scenes/build_pack.py` builds the pack from scene folders laid out like `assets/scenes` (a `scenes.json` plus one folder per scene) into `SRC/scenes.pack`, and
`publish` uploads it as the `scenes` entry of the manifest: `scenes.<sha12>.pack` with sha256, size and a `version`
that goes up only when the bytes change (the app offers an update on a higher version). Run from the repository root:

    python3 -I tools/scenes/build_pack.py --assets tools/scenes/pack-src --all --out $SRC
    cd tools/publish && uv run --extra r2 python -I publish.py publish --src $SRC --dry-run

A bad pack (no `scenes-pack.json` index, a scene without a title, style or both blocks, a file the index names that the
pack lacks or that lies outside `<scene id>/`, an entry no scene names, over 60 MB) stops the publish before anything is
written, and the read-back checks it again. A publish with no `scenes.pack` in `SRC` keeps the live pack; `rollback`
carries the live one and a pack-only difference does not count as other content. Old app versions ignore the key.

## Tests

    cd tools/publish && uv run --no-project --with pytest python -I -m pytest

## Checks on the facts

`publish` (also `--dry-run`) stops, with the whole list, on:

- a mug from 2024 or later whose Finnish name is missing or only `translated` (`tools/catalog/i18n/fi.json`);
- a 0.3 or 0.4 L mug in "Other cups";
- a 0.3 L mug whose picture source is a mini file (`mapping.json` `meta.stage`, `meta.stage_url`);
- an open question on a visible field: a fact in `facts.json` not marked `certain`, or one listed in `checks.json`.

`checks.json` lifts them one by one, with the reason written down: `fi_name_accepted`, `other_cups_allowed`, or
`"accepted": "reason"` on an open question. `takedown` and `rollback` are not stopped. The mug `notes` are removed
from the uploaded catalog and stay in the local file.
