# Spike: Android ML Kit text recognition on a real phone

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: needs-owner
Add `ready` when: the owner has a real Android phone and 15 to 20 mug bases ready. It needs no other issue.

## Goal

Find out in one day whether ML Kit Text Recognition (Latin, unbundled) reads the design name on mug bases well enough to ship single-base scan in v1. The output is numbers and a go or stop decision, not app code.

## Context

Done on 2026-12-07 with result go: `docs/research/android-ocr-spike.md`. Do not file this issue; the open points are listed there under "Not tested".

Read `docs/research/base-scan-ocr-spike.md` (Apple Vision on a Mac, 3 bases and a real 14-base photo) and `docs/research/ocr-launch-packaging.md`. Decided on 2026-12-07: single-base scan ships in v1, Android uses ML Kit unbundled. The only proof so far is Apple Vision. ML Kit is tuned for upright text and may do worse on script lettering and on rotated bases.

Experiment: a throwaway Android app or scratch branch, never merged, using `com.google.android.gms:play-services-mlkit-text-recognition` (unbundled) with the manifest meta-data `com.google.mlkit.vision.DEPENDENCIES` = `ocr`. Photograph 15 to 20 real bases with the phone. Include current designs, older mugs, glossy glare, a bad angle, one fresh install test in airplane mode, and the 14-base table photo (whole photo and per-base crops). Add a 3 x 3 composite test. For each base, run the boilerplate filter and the catalog snap (edit distance of 2 or less) from the Apple Vision spike, and note whether the right mug is in the top 3. Try 0, 90, 180 and 270 degree rotation of the crop and keep the best catalog match.

Also measure: the arm64 and universal release APK size with unbundled against without OCR, the time from tap to result on a mid-range phone, and what happens on a phone without Play services if the owner has one.

## Acceptance criteria

- [ ] A short report in `docs/research/` with: the list of bases, the share with the right name in the top 3 after snap for current-design bases, the share for older bases, the failure modes (m/n confusions, glare, rotation, small text), the APK size delta, the time per scan, and the behaviour in airplane mode right after install.
- [ ] A clear line: go (at least 80 % right in the top 3 for current-design bases) or stop. For stop, say whether the fallback is iPhone-only, a later release, or dropping the feature.
- [ ] If go, any change to the plan for issues 31 to 33 is written down in the report. The report contains no personal data and no photos.

## Out of scope

Building the feature, the iPhone check (Vision is already measured), bulk scan, a model bundled in the APK, any change to the app.
