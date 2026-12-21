# Catalog M2.0 spike: on-device reference vectors (T1) and Worker reach

Plan: `docs/plans/catalog-m2.html`, milestone M2.0. Date: 2026-12-21.

## Conclusion

- **Normal mugs (198): go.** Vectors the phone makes from a raw shop photo match as well as the curated ones on
  real cross-source photos (top-1 99.1 %, the same as curated) and lose 0.6 to 0.75 points on the synthetic set when
  30 mugs at once are swapped. The plan's bar (top-1 within 2 points, steal at most 0.5 point) is met.
  Condition: a segmenter as good as Apple Vision (our ML Kit stand-in), and **no grey-world colour correction** for
  shop packshots (it tints white handles; turning it off lifts synthetic top-1 for official mugs from 98.0 to 99.3).
- **Mini mugs (19): no-go for auto-add.** Synthetic top-1 55 to 63 % one mug at a time, top-5 about 90 %. The ribbon
  stays in the device cut-out, while the curated pictures have it removed by hand. Minis stay ask-only (top 5 and
  the confirm card), as the plan already says, until hand masks reach R2.
- **MagicTouch: no-go for this path as it is.** Top-1 on real cross photos drops to 91 % and a few cut-outs are
  wrong but pass the mask check (cosine to curated as low as 0.39). If MagicTouch replaces ML Kit, the auto path
  needs a stronger quality gate first.
- **Worker reach and CPU: not run.** `wrangler whoami` shows no login. Owner step P1 (`npx wrangler login`) first.

## How T1 was run

One raw source photo per catalog mug (217; the photo the curated pack was baked from), white background, at most
1024 px a side. Steps, all with the app's own code or files:

1. Cut-out: Apple Vision (stands in for ML Kit, which runs only on Android), MagicTouch (centre prompt), or none.
2. The app's Dart code (`tool/replay/replay_bake_test.dart`): `checkMask`, then `bakeOrNormalize` (style C cut-out
   or print card); a refused mask falls back to the plain crop (`squareToCanvas`).
3. Vectors: `recog.embedder` with the app's `model.tflite` (Dart parity is tested at cosine 0.99), 4 per mug via
   `recog.augment`, as the curated build does.
4. Queries: cross 113 (other real photos of the same mugs) and synth 868 (4 camera recipes per mug, made from the
   curated pictures). Baseline: the live curated `catalog.vec`.

Scripts: `tools/recognition/replay/`. Mugs: official 74 (incl. 5 retail photos), older 124, mini 19.

## Numbers

Baseline (curated): cross top-1 99.1 %, synth 99.5 %, top-5 100 %.

One new mug at a time (its curated rows replaced by device rows), top-1 % / top-1 counting twins % / top-5 %:

| Set | Curated | Plain crop | Vision | Vision, no colour fix | MagicTouch |
|---|---|---|---|---|---|
| official, cross (23) | 100 / 100 / 100 | 95.7 / 95.7 / 100 | 100 / 100 / 100 | 100 / 100 / 100 | 91.3 / 95.7 / 91.3 |
| official, synth (296) | 100 / 100 / 100 | 88.2 / 90.9 / 98.3 | 98.0 / 99.3 / 100 | 99.3 / 100 / 100 | 89.2 / 92.9 / 91.6 |
| older, cross (90) | 98.9 / 100 / 100 | 96.7 / 100 / 100 | 98.9 / 100 / 100 | 98.9 / 100 / 100 | 91.1 / 94.4 / 94.4 |
| older, synth (496) | 99.2 / 100 / 100 | 88.7 / 95.2 / 99.8 | 96.4 / 99.6 / 100 | 97.0 / 100 / 100 | 87.5 / 93.8 / 92.1 |
| mini, synth (76) | 100 / 100 / 100 | 48.7 / 64.5 / 88.2 | 55.3 / 71.1 / 89.5 | 63.2 / 72.4 / 90.8 | 60.5 / 75.0 / 85.5 |

The plan's tests, 20 random draws:

| | Plain crop | Vision | Vision, no colour fix | MagicTouch |
|---|---|---|---|---|
| (a) cosine to curated, median (normal / mini) | 0.91 / 0.87 | 0.95 / 0.88 | 0.97 / 0.88 | 0.94 / 0.89, min 0.39 |
| (b) swap 30, top-1 change cross / synth (points) | -0.3 / -1.8 | 0.0 / -0.75 | 0.0 / -0.63 | -1.2 / -1.8 |
| (b) swap 30, top-5 change cross / synth | 0.0 / -0.2 | 0.0 / -0.14 | 0.0 / -0.12 | -0.9 / -1.2 |
| (c) steal 30, points lost (twins excluded) | 0.0 | 0.03 | 0.03 | 0.03 |
| mask check pass | n/a | 217 / 217 | 217 / 217 | 212 / 217 |
| false twins on the phone (0.92 and up, not a known twin) | 0 | 0 | 0 | 0 |

The small top-5 loss in (b) for Vision comes from the minis; normal mugs keep top-5 at 100 %.

Times on the Mac (not the phone): Vision cut 49 ms median, MagicTouch 171 ms, Dart bake about 0.9 s per mug in a
debug test run.

## Limits

- Apple Vision is a stand-in. ML Kit on the phone is T2 (owner's phone, after M2.2).
- The synthetic queries are made from the curated pictures, so they favour curated vectors. The cross set is the
  honest one but has no minis and only 23 official mugs.
- No real phone scans in the set (the earlier in-the-wild set is no longer on disk).

## What changes in the plan

1. A3: the packshot entry skips the grey-world colour correction (`_correctColour`); a camera photo keeps it.
2. A4: minis made on the phone stay ask-only even after the auto-add switch for device mugs; T1's bar is met only
   for normal mugs.
3. If MagicTouch replaces ML Kit: add a gate before device refs are trusted (for example, the cosine between the
   cut-out picture and the plain crop, or the mask area against the packshot's non-white area).
