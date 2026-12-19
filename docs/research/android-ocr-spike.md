# Android OCR spike: ML Kit unbundled on a real phone

> Note 2026-12-18: base scanning was dropped by the owner (side scan only). This document is history; see `docs/SPEC.md` section 4.

Date: 2026-12-07. Issue 30. Spike app: `prototype/spike-mlkit/` on branch `chore/spike-mlkit-ocr` (never merged).

## Verdict

**Go.** When the base has the design name printed in plain letters, ML Kit reads it on every base tested, and the catalog snap fixes the typos. Single-base scan ships in v1 on Android as planned. About 40 % of bases have no readable name, so the fast manual search and the ABC letter picker are needed from day one, not as extras.

## Setup

- Phone: Samsung Galaxy S26 Ultra (SM-S948B), Android 17. A flagship, so the times below are best case.
- Flutter 3.50.1, release build, R8 on. OCR through our own platform channel to Kotlin.
- Engine: `com.google.android.gms:play-services-mlkit-text-recognition:19.0.2` (unbundled, Latin), manifest meta-data `com.google.mlkit.vision.DEPENDENCIES` = `ocr`.
- The owner photographed 32 mug bases with the phone camera, one base per photo, upright.
- Catalog for the snap: the short test list from the Apple Vision spike, not the real catalog (the shop scrape is still on hold). Results are counted against the name printed on the base.

## Results

| Group | Bases | Result |
|---|---|---|
| Plain printed name, name in the test list | 12 | 12 right as top match |
| Plain printed name, name not in the test list | 7 | 7 read; 6 close enough to snap with a full catalog |
| No name text found | 13 | nothing to snap; needs search or picker |
| Total | 32 | |

- Read with typos and snapped right: "Snorkmaiaden", "Msabel", "Lutte My", "Snulein", "Friends Forevet".
- Read but not in the test list: The Hobgoblin, Moomintrol, Hemulen, Mymbles mother, The Constable, Mymbte, "The Hattilatteneu". The last one is 3 edits from "The Hattifatteners", past the limit of 2. A ratio-based snap would catch it.
- No name text (13):
  - 2 are ABC Collection bases: the letter is a drawing, not text (issue 33).
  - 2 are specials: Muumimuseo Tampere and a "SWEDEN 2026" base.
  - 9 show only the boilerplate, sometimes with a year (2017, 2018, 2019). The owner says most carry the name in curved script lettering (which also failed with Apple Vision) and at least one has no name at all.
- Current-design bases with a plain name: 19 of 19 read, 12 of 12 snapped where the name was in the list. This passes the 80 % top-3 bar.

## Speed and size

- Time from picked photo to result: 1.3 to 2.0 s for four OCR passes (0, 90, 180, 270 degrees), so about 0.35 to 0.5 s per pass. Camera time is not counted. Times rose during the session, probably from the phone warming up.
- Cold start: 129 to 141 ms, median 134 ms (`am start -W -S`, 5 runs).
- Release APK, arm64-v8a: 16,726,207 bytes with OCR and the keep rules, 16,035,740 without OCR. Universal: 46,535,754 with OCR (before the keep rules). OCR adds about 0.6 to 0.7 MB.
- The Flutter engine (`libflutter.so`, 11.3 MB) is stored uncompressed in the APK. Compressed, the arm64 app is about 7.3 MB, which is close to the Play download size.

## Problems found

1. **R8 strips ML Kit.** The first release build crashed at launch with a NullPointerException in `TextRecognition.getClient`. Fix: keep rules for `com.google.mlkit.**` and the `com.google.android.gms.internal.mlkit_*` packages in `proguard-rules.pro`. A debug build does not show this, so the real app must test a release build.
2. **Rotation did nothing.** All four passes returned the same lines on every scan. Either the spike's rotation code is wrong or ML Kit ignores it. All photos were upright, so it did not change the results. The real app should do one pass and only rotate if that pass finds no name.
3. **Size target.** `docs/SPEC.md` says arm64 split APK under 15 MB and universal under 25 MB. Flutter alone puts the arm64 APK at about 16 MB and the universal at about 46 MB. Decided 2026-12-07: the target is the download size, so it passes. `docs/SPEC.md` is updated.

## Not tested

- Fresh install in airplane mode (model download not ready).
- A phone without Play services.
- The 14-base table photo and the 3 x 3 composite.
- Glare and slanted shots were part of the 32 but not labelled, so their failure rate is not known separately.
- Older bases against current ones: not labelled either.

## Changes to the plan

- Issue 31: add the R8 keep rules, and test a release build start, not only `flutter build apk --debug`.
- Issue 32 already does one pass and rotates only when nothing usable comes back. Add a check that the rotated crop really is rotated (the spike's was not). Keep edit distance 2: a looser snap would catch "Hattilatteneu" but risks wrong matches, and the result screen lets the owner fix it.
- SPEC section 3: the size target now means download size (done).

## Stack check (Flutter), same phone

Done the same day to test the Flutter choice (`research-stack` recommendation: keep Flutter unless the spike fails).

- Cold start 134 ms median. Limit was 1.0 s.
- Download size about 7 MB for arm64. Limit 15 MB (download size, see `docs/SPEC.md`).
- Parallax screen with 5 layers: the owner saw it run smoothly. Frame times were not captured.
- Camera check, analysis in Kotlin, only a small event to Dart: CameraX 1.7.0 into a Flutter `Texture` (`SurfaceProducer`), no PlatformView. 30 analysed frames per second (the camera cap). Sharpness (Laplacian variance on the Y plane) and gyro steadiness take 4.8 ms median, 5.6 ms p95 per frame. Flutter during preview: build 0.5 ms average, raster 1.7 ms average, worst 12.9 ms at screen open. All under the 16 ms frame budget.
- Code: 194 lines of Kotlin and 107 lines of Dart. Inside the 200 to 400 lines per platform the research expected. APK +0.5 MB.
- Not done: the "ready" threshold (sharpness 50) is a guess, not tuned on bases. The camera surface can be lost when the app goes to the background.

Verdict: Flutter passes every limit set by the research. Keep Flutter.
