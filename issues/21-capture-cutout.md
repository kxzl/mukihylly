# Guided capture: cutout

Labels: (none)
Add `ready` when: issue #1 is merged

## Goal

Cut the mug out of a photo on the device and return the mug as a picture with a transparent background and a mask quality check.

## Context

Read `docs/research/recognition-and-capture.md`, section 3 (step 3 and pitfalls). Everything stays on the device.

Files: `lib/logic/subject_segmenter.dart` (an interface), `lib/data/mlkit_subject_segmenter.dart` (Android), `lib/logic/mask_check.dart`, android manifest entry, tests. Interface: `Future<Cutout> cut(File photo)`, where `Cutout` holds the foreground picture with alpha and the mask size, or throws `SegmenterUnavailable` (no Play services, model not downloaded, platform without an implementation) or `CutoutFailed`. Callers never touch the ML Kit types, so an iPhone implementation (Apple Vision, or a small U2-Netp model) can plug in later without a change to callers.

Android implementation: `google_mlkit_subject_segmentation` (community package, Android only; one new dependency, name the beta and no-SLA risk in the PR). Add the manifest meta-data `com.google.mlkit.vision.DEPENDENCIES` = `subject_segment` so the model downloads at install. Warm it with a dummy run when the capture screen opens, not at app start. Run the work off the UI thread. Downscale a huge photo to about 1024 px on the long side before cutting.

Mask check: refuse a result when the mask is tiny, very large, or split into many pieces (a white mug on white, a hand in frame). The caller then asks for a retake or offers "use the photo as it is" (issue 23).

## Acceptance criteria

- [ ] `mask_check` unit tests on generated masks: a good single blob passes; a tiny one, a nearly full-frame one and a scattered one are refused.
- [ ] A fake segmenter proves the callers handle `SegmenterUnavailable` and `CutoutFailed` without a crash.
- [ ] The Android implementation sits behind the interface; no file outside `lib/data/mlkit_subject_segmenter.dart` imports the plugin (a test greps `lib/`).
- [ ] The manifest has the dependency meta-data. The PR states the APK size change from `flutter build apk --release --split-per-abi` before and after (or says it could not measure).
- [ ] No cutout code runs before the capture screen opens. `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

The iPhone implementation, a U2-Netp fallback, the normalized canvas (issue 22), the capture screen (issues 19 and 20), saving the result (issue 23).
