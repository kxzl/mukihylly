# Building the live catalog

The catalog that `tools/publish` puts on the public host is built in one local folder (`SRC` below). The folder and the
source photos are **not in git**. Back them up; these scripts cannot make them.

    SRC/catalog.json        the mugs, hand-kept (ids, names, years, prices)
    SRC/mapping.json        meta.stage: which photo each mug id is cut from, {"<id>": "<source>/<file>"}
    SRC/denylist.json       written by `publish.py takedown`; keep it
    SRC/recognition/        model.tflite and catalog.vec for quick scan

## Order of the steps

Run from the repository root. `PHOTOS` is the folder with the source photos, `STAGE` any empty folder.

1. Edit `SRC/catalog.json` and `meta.stage` in `SRC/mapping.json` when a mug or photo is new or changed.
2. Checked corrections to years, series, sizes, names and search words (`facts.json`, with a source for each; rewrites the file in
   place, and stops if a value is neither the old nor the new one). Run step 3 after it.

       python3 -I tools/catalog/live/apply_facts.py SRC/catalog.json --dry-run
       python3 -I tools/catalog/live/apply_facts.py SRC/catalog.json

3. Names in other languages, after step 2, after adding mugs or changing translations (rewrites the file in place):

       python3 -I tools/catalog/i18n/apply_i18n.py SRC/catalog.json SRC/catalog.json

4. Links named after the mug ids:

       python3 -I tools/catalog/live/make_stage.py SRC PHOTOS STAGE

5. Bake the pictures (`tools/photos/README.md`), from `tools/photos`:

       uv run python -I cutout.py bake STAGE OUT --pack SRC/images.pack --master-pack SRC/images-master.pack

   It exits 1 when it left a photo out. Fix that before step 6.
6. Catalog `image` fields and `manifest.json`:

       python3 -I tools/catalog/live/finish.py SRC

7. Quick-scan vectors from the master pack (`tools/recognition/README.md`), then copy `out/model.tflite` and
   `out/catalog.vec` to `SRC/recognition/`. From `tools/recognition`:

       uv run python -m recog.build --pack SRC/images-master.pack --catalog SRC/catalog.json --out out

8. Optional: exchange rates, sponsors list, scene pack (`tools/publish/README.md`).
9. A contributed photo (CC BY 4.0) needs the photographer's name: add `"photo_credit": "Name"` to the mug in
   `SRC/catalog.json`, or `"photo_credit": ""` when they gave none (the app says "a collector"). At most 60 characters,
   plain text with a letter or digit, no links; step 10 refuses anything else. Bake their photo first (steps 4 to 6): step 10 writes the name
   into the entry of whatever picture `images.pack` has for that mug. When the picture is no longer theirs, take the
   field out and bake the new one. Step 10 stops on a name that does not seem to fit its picture and says what to do
   (`--credit-ok MUG`). A withdrawn name: `tools/publish/README.md`. A changed name is a new pack, and phones show "a collector" until they get it. Then
   write the list in the README, and commit it:

       python3 -I tools/catalog/live/photographers.py SRC/catalog.json README.md

10. `publish.py publish --src SRC --dry-run`, then without `--dry-run` (`tools/publish/README.md`).

`catalog.json` and `mapping.json` are the source of truth and are edited by hand. The one-off scripts that first made
them are not here.

Tests: `cd tools/catalog && uv run pytest`.
