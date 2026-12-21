# replay: T1 of catalog M2.0 (2026-12-21)

Do reference vectors made on the phone from a raw shop photo match as well as the curated ones?
The scripts run on the maintainer's machine. The photos, the pack and the queries are not in the repo.

1. `prep.py`: one raw source photo per catalog mug, at most 1024 px a side (the size the app's segmenter uses).
   Cuts it out with Apple Vision (`VSEG`, standing in for ML Kit, which only runs on Android) and with MagicTouch
   (`SEG_POC` scripts and model).
2. `to_raw.py`: writes the photos and cut-outs as raw RGBA for the Dart step.
3. `MUKI_REPLAY_DIR=$REPLAY_WORK flutter test tool/replay/replay_bake_test.dart` (from the repo root): the app's
   own mask check, style C bake or print card, and the plain crop fallback.
4. `evalt1.py SEG ...`: the vectors (`recog.embedder` with the app's `model.tflite`, 4 copies per mug through
   `recog.augment`) and the three comparisons of the plan's T1: (a) cosine against the curated row, (b) swap,
   (c) steal. Writes `t1-report.json`.

Environment: `REPLAY_WORK` (scratch folder), `LOCAL_CATALOG` (catalog.json, mapping.json, `recognition/`),
`LOCAL_MUGS` (source photos), `QUERIES` (cross and synth query sets), `SEG_POC`, `VSEG`.
Result: `docs/reports/catalog-m2-0-spike.md`.
