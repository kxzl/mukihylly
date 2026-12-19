# Text recognition interface: Dart API, Android ML Kit and iPhone Vision channels

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: (none)
Add `ready` when: issues #1, #11 are merged (the spike in issue #30 is done and said go)

## Goal

Add one small Dart interface that reads text lines with boxes from an image file, with an Android implementation (ML Kit, unbundled) and an iPhone implementation (Apple Vision), through our own small platform channel.

## Context

Read `docs/SPEC.md` (section 4, Single-base scan, Packaging and Privacy) and `docs/research/ocr-launch-packaging.md`, section 2. Same pattern as the cutout in issue 21: callers never touch the engine types.

Files: `lib/logic/text_recognizer.dart` (interface), `lib/data/channel_text_recognizer.dart` (the `MethodChannel` client), `android/app/src/main/kotlin/.../TextRecognizerPlugin.kt`, `ios/Runner/TextRecognizerPlugin.swift` (only if an `ios/` folder exists by then; otherwise a short note in the PR), manifest entry, tests.

Interface: `Future<List<OcrLine>> recognize(File image)`, where `OcrLine` holds `text` and a box in normalized coordinates (left, top, width, height, 0 to 1). It throws `TextRecognizerUnavailable` (no Play services, model not downloaded yet, platform without an implementation) or `TextRecognitionFailed`. No confidence value is exposed: Vision confidence is coarse and wrong text gets 1.0, so callers must not rank by it.

Android: depend on `com.google.android.gms:play-services-mlkit-text-recognition` (unbundled, Latin). Do NOT use the `google_mlkit_text_recognition` plugin: it hard-codes the bundled model (about +11.6 MB on arm64) and is not allowed by `docs/SPEC.md` section 3. Add the meta-data `com.google.mlkit.vision.DEPENDENCIES` with the value `ocr`; if the cutout (issue 21) already set it to `subject_segment`, make it `subject_segment,ocr`. About 50 lines of Kotlin. Run off the UI thread. R8 strips ML Kit classes it loads by reflection, and a release build then crashes in `TextRecognition.getClient` (seen in the spike, `docs/research/android-ocr-spike.md`): add keep rules for `com.google.mlkit.**` and `com.google.android.gms.internal.mlkit_*` to `android/app/proguard-rules.pro`. While the model is still downloading the call throws `TextRecognizerUnavailable`.

iPhone: Apple Vision `VNRecognizeTextRequest`, accurate level, language correction on, about 60 lines of Swift. Map the Vision boxes to the same normalized box (Vision's origin is bottom-left; the Dart side gets top-left). No third-party SDK.

Keep the input at full resolution. Do not downscale below about 1500 px across the base: downscaling was the only thing that made names worse in the spike.

Nothing of this runs at app start. Create the recognizer when the scan screen opens.

## Acceptance criteria

- [ ] The interface and `OcrLine` have unit tests with a fake recognizer (boxes in range, empty result is an empty list, both exceptions are handled by a sample caller without a crash).
- [ ] The channel client has a test with a mocked `MethodChannel`: a normal reply, an unavailable reply and a failure reply map to lines and to the two exceptions.
- [ ] No file outside `lib/data/channel_text_recognizer.dart` references the channel name (a test greps `lib/`). `google_mlkit_text_recognition` is not in `pubspec.yaml`.
- [ ] The manifest has the `ocr` dependency meta-data. The PR states the arm64 and universal APK size change from `flutter build apk --release --split-per-abi` (the spike measured about +0.7 MB on the arm64 APK), or says it could not measure.
- [ ] `flutter analyze`, `flutter test` and `flutter build apk --debug` pass. `flutter build apk --release` passes, and the PR says whether the release build was started on a phone or emulator, since the R8 crash only shows there.

## Out of scope

The scan screen, crop, boilerplate filter and catalog snap (issue 32), bulk scan (issue 34), a model bundled in the APK, any plugin from pub.dev for the engine.
