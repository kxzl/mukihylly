# muki: the Mukihylly catalog tool

The catalog that is live today is not built by `muki`: its steps and scripts are in [`live/`](live/README.md).

Builds the CC0 mug catalog (JSON, text only) that the app loads from `catalog.mukihylly.app`.
The plan is `docs/design/photo-to-catalog.md`. This is **phase 1, facts only**: model, check, build, a publish
dry run and the app sample. Photos, the form and the real deploy come in later phases.

Python 3.12+, managed with [uv](https://docs.astral.sh/uv/). Dependencies: PyYAML, jsonschema, pytest. Nothing else.

## Run it

From `tools/catalog`:

    uv sync                              # once
    uv run python -I -m muki check
    uv run python -I -m muki build

`python3 -I -m muki ...` works too, as long as the python is the one in `.venv` (`source .venv/bin/activate`). A plain
system `python3` has no PyYAML and cannot import `muki`, because `-I` ignores the current folder.
`--root DIR` points the tool at another catalog folder.

## Add a mug in under 10 minutes (phase 1 part)

1. Scaffold the file. The id is suggested as `<series prefix>-<year>-<name>`:

       uv run python -I -m muki new "Lantern Valley" 1998 --series valley-days

   It writes `mugs/vd-1998-lantern-valley.yaml`. Want a shorter id? Pass `--id vd-1998-lantern`, or rename the file
   and the `id:` line now. An id is never changed or reused once it has been published.
2. Open the file and fill in what the box or the product page says: `edition`, `season`, `retired` (last year sold,
   `null` = still sold), `volume_dl`, `designer`, `aliases` (other-language names). Put where you checked into
   `source_note`. It is never shipped.
3. A size or colour variant is its own mug: its own file and id (`vd-1998-lantern-blue`).
4. `photo_credit` is only for a contributed photo: the name to show with it, or `""` for none (`muki/credit.py`).
   `value` is optional: `{low: 30, high: 50, currency: EUR, as_of: 2026-11}`, rough asking prices in 10 EUR steps.
5. `muki check`. Fix what it prints, one line per problem with the file name.
6. `muki build`, then `muki publish --dry-run` to see what would change on the live site.

Write the facts in your own words. Do not copy text from shops or collector sites. Catalog text is CC0.

## Commands

| Command | What it does |
|---|---|
| `check` | Schema plus cross-file rules. Exit 1 if anything fails. |
| `build` | Runs `check`, then writes `dist/`: `catalog.vN.json`, the previous catalog, `manifest.json`, `_headers`. |
| `build --sample [--out FILE]` | Writes the image-free app sample from `sample/` (invented names only) to `build/sample.json`. Copy it to the app's `assets/catalog/sample.json`. |
| `publish --dry-run` | Diffs `dist/` against `published/` (added, changed, merged, removed), lists files and bytes, prints the wrangler command. Deploys nothing. |
| `new NAME YEAR --series KEY [--id ID]` | Scaffolds `mugs/<id>.yaml`. |

`muki publish` without `--dry-run` is refused: there is no Cloudflare account yet.

## Rules that `check` enforces

- Every file in `mugs/` matches `schema/mug.schema.json`; the file name is the id; ids are `[a-z0-9]` words joined by hyphens.
- `1990 <= introduced <= next year`; `retired >= introduced`; value `low <= high`.
- `series` is a key in `series.yaml`.
- Each listed photo side has a processed image (`build/processed/<id>-<side>.webp`, made in phase 2). `sides: []` means no image.
- `draft_fields` is empty. No URLs in `name`, `aliases`, `designer`; no `http://` anywhere.
- No published id disappears. To merge a mug into another, keep its file and set `replaced_by: <live id>`. The build moves it
  out of `mugs` into the catalog's `replaced` map, so the app can move marks over.

## Layout

    series.yaml          series keys, display names, id prefixes (list order = display order)
    mugs/<id>.yaml       one file per mug, the source of truth (the 3 shipped here are invented examples)
    sample/              invented series and 12 invented mugs for `build --sample`; never real names
    schema/              catalog.schema.json (contract with the app), mug.schema.json (source files)
    published/           last live manifest.json and catalog.json; written by the real publish, later
    dist/ build/         output and cache, gitignored
    muki/ tests/         code and pytest

## Output notes

- Deterministic: sorted keys, no timestamps. `updated` is the newest `edited` date in the data (set `edited` whenever
  you change a file). `version` is the live version plus 1. Same input gives the same bytes.
- Catalog has `schema: 2`. Mirrors for schema 1 apps: `year` = `introduced`, `value_hint` = `value`, and `series` is
  the display name (`series_id` is the key).
- The manifest has `images: {enabled: false, index: null, total_bytes: 0, hidden: []}` and `embeddings: null`. The
  kill switch fields stay present from day one.
- `published/` holds the live `manifest.json` and `catalog.json`. The removed-id check and the dry-run diff read it.

## Tests

    uv run pytest

No network. Tests work on temporary copies of the examples.
