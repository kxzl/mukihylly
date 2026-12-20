# publish: put the local catalog on the public host

One script, `publish.py`, Python 3.12, standard library only (boto3 only to talk to R2). It takes the built local catalog
folder (`catalog.json`, `images.pack`, `manifest.json`, `recognition/catalog.vec`, `recognition/model.tflite`), bumps the
version, uploads content-named objects first, reads each back, writes `manifest.json` last, then keeps the last 10
releases. The app adopts a catalog only when its version is higher than the one it shows, so a rollback republishes old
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
    uv run --extra r2 python -I publish.py rollback --dry-run             # to the newest older release with other content
    uv run --extra r2 python -I publish.py rollback [--to 9004]           # as version live+1
    uv run --extra r2 python -I publish.py takedown m-12 --src $SRC --reason "notice 2026-12-20"
    uv run --extra r2 python -I publish.py images off                     # kill switch, same version; `on` to undo

What `publish` refuses: a folder whose `manifest.json` hashes do not match `catalog.json` and `images.pack` (a rebake is
mid-way), files changed in the last 60 s (`--min-age`), a catalog image missing from the pack or a pack entry no mug
uses, vectors made with another model than `recognition/model.tflite`, vector ids the catalog does not have, and a
denylisted mug that still has a picture. Unchanged content publishes nothing (`--force` overrides).

`takedown MUG` drops the mug's `image` from `catalog.json` and the picture from `images.pack` (both rewritten in `SRC`),
records the mug in `SRC/denylist.json` (also uploaded as `denylist.json`; later publishes and rollbacks refuse to bring a
picture back), publishes a new release, deletes every older pack object that still holds the picture and the release
records that point at them (so they cannot be rolled back to). Left for the maintainer: purge the CDN cache for the
deleted URLs (custom domain), delete the source photo and master (the command warns about other `*.pack` files in `SRC`
that still hold the name), answer the notice. The vector file is kept (embeddings, not the picture).

## Objects on the host

    sponsors.<sha12>.json      the "Thank you, sponsors" list, optional (see below)
    manifest.json              only mutable file that phones read (cache 60 s)
    catalog.vN.json            version N inside
    images.<sha12>.pack  catalog.<sha12>.vec  model.<sha12>.tflite     immutable, cache one year
    releases/vN.json           manifest of release N plus pack entry names and content hashes
    denylist.json              mug ids that never get a picture again

## Sponsors list

`SRC/sponsors.json` (made by `tools/sponsors/fetch_sponsors.py --out $SRC/sponsors.json`) is published as the
`sponsors` entry of the manifest, an immutable `sponsors.<sha12>.json` with a sha256 and size, uploaded and read back
like the other objects. A bad file (not schema 1, a sponsor without a name, over 200 kB) stops the publish before
anything is written. A publish with no `sponsors.json` in `SRC` keeps the live list. A changed list alone is a content
change, so it publishes a new version (phones fetch the unchanged catalog again under the new version number).
`rollback` does not roll the list back: it carries the live one.

## Tests

    cd tools/publish && uv run --no-project --with pytest python -I -m pytest
