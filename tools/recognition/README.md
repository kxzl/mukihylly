# recognition: model and vectors for quick scan

Offline tools (Python 3.12, [uv](https://docs.astral.sh/uv/)) behind `lib/logic/mug_matcher.dart`. They turn the image
pack into the two files the phone needs for "point the camera at a mug, get its catalog entry":

- `model.tflite`: DINOv2-small, input `(1, 3, 224, 224)` float32, output `(1, 384)` (the CLS token). Weight-only int8,
  about 25 MB.
- `catalog.vec`: 4 vectors of 576 numbers per catalog mug, the auto-add numbers T and M, and the twin pairs. Format:
  `docs/SPEC.md`, section 6, "Catalog vectors". About 2 MB as float32, 0.5 MB with `--dtype int8` (the shipped choice).

Neither file is committed or put in the APK. They are made from the image pack, whose pictures are not licensed, so
they stay on this machine (`out/` is git-ignored). Why these choices and the accuracy numbers:
`docs/research/recognition-and-capture.md`, "Spike result 2026-12-17".

## One command

From `tools/recognition`:

    uv sync                                              # once (downloads torch, about 2 GB)
    uv run python -m recog.build \
        --pack /path/to/images.pack --catalog /path/to/catalog.json --out out \
        --queries cross=DIR,JSON --queries synth=DIR,JSON

It exports the model (`facebook/dinov2-small` from Hugging Face, or a local folder with `--hf`), embeds the 212 pack
pictures x 4 copies with that very model file, finds the twin pairs, fits T and M on the query pictures, and writes
`out/model.tflite`, `out/catalog.vec` and `out/build-report.json` (twins, accuracy, T, M, `fitted_on`). About 6 minutes.
The vector file records the model's size and SHA-256 start, so the app only uses the model it was built with. The
export is kept as `out/model-<precision>.tflite`; delete it after changing `--hf`.

- `--pack`: the image pack (`MKHP`). Entries are style C (paper) cut-outs; the close cuts the app shows
  are refused. Use the lossless master pack
  (`tools/photos/cutout.py bake ... --master-pack`), not the lossy pack the app shows.
- `--catalog`: names the pack entries by catalog mug id. Without it the file stem is the id.
- `--queries NAME=DIR,JSON` (repeat): query cut-outs for the fit. `DIR` holds `<qid>.png` (512 px RGBA style C
  cut-outs) and `JSON` is `{"queries": {"<qid>": {"id": "<true mug id>"}}}`. Without any, T and M are the spike's
  numbers (0.864 and 0.048) and are not fitted for this model. Make the queries with
  `tools/photos/cutout.py bake --style paper` or `one --style paper` (the default style is the close cut, and T and M
  would be fitted on the wrong look) from other photos of the same mugs, from phone photos, or from synthetic variants
  (the spike's are described in the research doc). The owner's real photos go here too.
- `--dtype float32|float16|int8` (default `float32`): how `catalog.vec` stores the vectors. `int8` keeps one scale per
  row and is a quarter of the size; T and M are fitted on the rows as the app reads them back. Same top-1, top-5 and
  auto-adds as float32 on the 1174 query pictures of the spike (within 3 of 1173 auto-adds, 0 wrong).
- `--precision fp32|int8w` (default `int8w`), `--model FILE` to reuse a `.tflite`, `--twin-cutoff` (default 0.92).
- `--T`, `--M` set the numbers by hand.

Then put the files on the emulator (debug build of the app installed, emulator `muki` running):

    tools/recognition/push.sh tools/recognition/out
    adb logcat -d | grep 'recognition:'      # "recognition: installed dinov2-small-... " at start, "loaded" at first scan

## What the build decides

- **Twins.** Two mugs whose best cross cosine (any vector of one against any of the other) is above the cutoff cannot
  be told apart by picture: same print in 0.3 L and 0.4 L, two colours of one print, one source photo for two ids. They
  are stored in the vector file and are never auto-added; the app shows them in the top 5 to pick from.
- **T and M.** The most auto-adds with at most 1 % wrong (weighted: every mug counts the same, a mug's weight is split
  equally between its query sets so cross-source queries weigh as much as synthetic ones; closed-set queries 80 %,
  "the mug is not in the catalog" queries 20 %), within 1 % of the best rule the one with the fewest wrong, then the highest T and M.
  Re-fit whenever the model, the precision or the preprocessing changes: the numbers do not carry over. The hold-out
  numbers in the report test the fitting procedure (fit on half of the mugs, test on the other half), not the shipped
  T and M. **The synthetic queries are made from the reference photos themselves, so T and M are optimistic until
  they are fitted on real phone photos: the owner's real photos must refit them before the scan screen (PR B)
  merges.** Name that query set `real` (`--queries real=DIR,JSON`); `build-report.json` says `fitted_on_real_photos`,
  and the build prints a warning while it is false.
- **Precision.** `int8w` (weights int8, activations float) matches fp32 to cosine 0.9985 and gives the same vector on
  every runtime. Dynamic-range int8 was tried and dropped: Python's and the phone's LiteRT rounded the activations
  differently (cosine 0.98 between them on the same picture), so vectors made on the Mac would not match the phone's.

## Parity with the app

`recog/preprocess.py` and `lib/logic/mug_features.dart` do the same steps. `recog/fixtures.py` draws three invented
cut-outs (also drawn by `test/helpers/recognition_fixtures.dart`); `test/fixtures/recognition/parity.json` holds what
Python makes of them. Dart tests check the picture hash, the mask, the histogram and the network input always, and the
final vectors (cosine at least 0.99) when a model file is there (`MUKI_RECOGNITION_DIR=tools/recognition/out flutter test` from the repository root). Regenerate
the file after changing the preprocessing or the model:

    uv run python -m recog.make_parity --model out/model.tflite --model-id <id> --out ../../test/fixtures/recognition/parity.json

## Tests

    uv run pytest
