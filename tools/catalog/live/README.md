# Building the live catalog

The catalog that `tools/publish` puts on the public host is built in one local folder (`SRC` below). The folder and the
source photos are **not in git**: the pictures are not ours to share. Back them up; these scripts cannot make them.

    SRC/catalog.json        the mugs, hand-kept (ids, names, years, prices)
    SRC/mapping.json        meta.stage: which photo each mug id is cut from, {"<id>": "<source>/<file>"}
    SRC/denylist.json       written by `publish.py takedown`; keep it
    SRC/recognition/        model.tflite and catalog.vec for quick scan

## Order of the steps

Run from the repository root. `PHOTOS` is the folder with the source photos, `STAGE` any empty folder.

1. Edit `SRC/catalog.json` and `meta.stage` in `SRC/mapping.json` when a mug or photo is new or changed.
2. Names in other languages, only after adding mugs or changing translations (rewrites the file in place):

       python3 -I tools/catalog/i18n/apply_i18n.py SRC/catalog.json SRC/catalog.json

3. Links named after the mug ids:

       python3 -I tools/catalog/live/make_stage.py SRC PHOTOS STAGE

4. Bake the pictures (`tools/photos/README.md`), from `tools/photos`:

       uv run python -I cutout.py bake STAGE OUT --pack SRC/images.pack --master-pack SRC/images-master.pack

   It exits 1 when it left a photo out. Fix that before step 5.
5. Catalog `image` fields and `manifest.json`:

       python3 -I tools/catalog/live/finish.py SRC

6. Quick-scan vectors from the master pack (`tools/recognition/README.md`), then copy `out/model.tflite` and
   `out/catalog.vec` to `SRC/recognition/`. From `tools/recognition`:

       uv run python -m recog.build --pack SRC/images-master.pack --catalog SRC/catalog.json --out out

7. Optional: exchange rates, sponsors list, scene pack (`tools/publish/README.md`).
8. `publish.py publish --src SRC --dry-run`, then without `--dry-run` (`tools/publish/README.md`).

The first `catalog.json` and `mapping.json` were put together once from collector lists by scripts that need data which
no longer exists. Those are not here: the two files are now the source of truth and are edited by hand.

Tests: `cd tools/catalog && uv run pytest`.
