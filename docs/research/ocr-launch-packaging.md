# OCR at launch: ship with or without? (Mukihylly)

> Note 2026-12-18: base scanning was dropped by the owner (side scan only). This document is history; see `docs/SPEC.md` section 4.

Date: 2026-12-07. Read-only research.

**Owner decision, 2026-12-07 (supersedes conclusion 1 and the recommendation below):** v1 ships WITH single-base scan. Bulk scan and flip-card side-photo capture come in v1.1 or later. The packaging in conclusion 3 stands: Android ML Kit unbundled, iPhone Apple Vision, one Dart interface, own platform channel. The one-day Android spike comes first. See `docs/SPEC.md` and issues 30 to 35.

**Correction, 2026-12-07 (later).** The Android spike is done and said go (`android-ocr-spike.md`). OCR added about 0.7 MB to the arm64 APK, not 0.1 MB, and a release build needs R8 keep rules. About 40 % of bases (13 of 32) gave no readable name. The size target is now the arm64 download size under 15 MB, so the APK ceilings below no longer apply (`docs/SPEC.md` section 3).

## Conclusion

1. **Ship v1 WITHOUT OCR. Add single-base scan in v1.1, bulk scan after that.** OCR reads a design name on about 6 of 10 real mugs. The rest needs a manual pick anyway. That is a shortcut, not a reason to delay the launch.
2. **Size is not the blocker if you choose the right packaging.** Android bundled ML Kit costs about +11.6 MB in the arm64 APK file (about +5.8 MB download). Android unbundled (Play services) costs about +0.1 MB. iOS ML Kit is about 38 MB (Google's number). Apple Vision on iOS costs 0 MB.
3. **Packaging when you build it:** Android unbundled ML Kit (model fetched at install through Play services), iPhone Apple Vision, both behind one small Dart interface that returns lines with boxes. Use a small own platform channel, not the `google_mlkit_text_recognition` plugin. That plugin ships the BUNDLED Android model and pulls a 100+ MB (zipped) third-party SwiftPM mirror on iOS.
4. **Not proven:** ML Kit on a real Android phone. The spike used Apple Vision only. Android is the first platform, so a one-day ML Kit spike on 15 to 20 real bases decides the go.
5. **Prepare now at no cost:** keep the capture screen returning a file, add a `TextRecognizer` interface later, and keep room for the `ocr` manifest meta-data.

## What the real-photo test changes

New fact from the coordinator: one 4000x3000 phone photo of 14 bases on a table.

| Result | Count of 14 |
|---|---|
| Design name printed on the base | 9 (64 %) |
| Name read, whole photo | 7 of 9 (2 of those needed catalog snap) |
| Name read, each base cropped first | 8 of 9 ("Snorkmaiden" rescued) |
| Not read even cropped | 1 ("Moomin Valley", big curved display lettering) |
| ABC Collection mugs: "ABC COLLECTION" read, but the letter is a drawn glyph | 2 |
| No design name on the base (only "by ARABIA", a year, or "MOOMIN ARABIA FINLAND") | 3 |

By my count 8 of 14 mugs (57 %) end in a right name after crop and snap. Another 1 of 14 is a near miss. About 4 of 14 can never be solved by text. Plan for 55 to 65 %.

What this means for the design:

- Bulk scan needs base detection and a per-base crop. Whole-photo OCR alone loses names.
- A fast manual fallback is part of the feature, not an extra. Per unresolved base: a search box prefilled with the partial text, plus the side photo shown for reference.
- ABC mugs need a "pick the letter" list. Shared names (Misabel, Friends Forever) need a pick list with thumbnails (see the spike report).
- The best case in the spike (clean current bases, Apple Vision) is still the best case. Older mugs, glare and bad angles are untested.

## 1. Android: bundled vs unbundled

Facts from Google's text recognition v2 Android page and the Maven artifacts (I downloaded the AARs and read the files).

| | Bundled | Unbundled (Play services) |
|---|---|---|
| Artifact | `com.google.mlkit:text-recognition:16.0.1` | `com.google.android.gms:play-services-mlkit-text-recognition:19.0.2` |
| Google's size claim | about 4 MB per script per architecture | about 260 KB per script and architecture |
| My measurement, arm64 | native lib `libmlkit_google_ocr_pipeline.so` 11.06 MB raw, 4.41 MB deflated, plus 1.38 MB AAR with the models | 78 KB AAR |
| armeabi-v7a | 6.78 MB raw, 3.51 MB deflated | same 78 KB |
| x86_64 | 11.63 MB raw, 4.47 MB deflated | same |
| Works offline after install | yes, at once | only after the model is downloaded |
| First use | immediate | "Until the download is completed, inference requests will fail" |
| Model updates | with the app | automatic through Play services |
| minSdk | 23 (page), plugin says 21 | same |

Effect on the SPEC budget (my arithmetic, not a build):

- Release APKs on minSdk 23 and up store native libs uncompressed by default (AGP default, from my knowledge, not checked in this session). So the arm64 split APK file grows by about 11.6 MB with bundled. That alone nearly uses the 15 MB target. Play download size grows by about 5.8 MB.
- Universal APK with arm64, armv7 and x86_64 grows by about 29.5 MB raw. That breaks the 25 MB ceiling by itself.
- Unbundled: +0.1 MB. Both ceilings stay intact.
- The `.so` in 16.0.1 is 16 KB page aligned (checked the ELF headers: `LOAD align 0x4000`). No Play 16 KB blocker seen.
- The bundled artifact has not been updated since Aug 2024 (16.0.1). The unbundled one had 19.0.2 on 2026-10-26.

Unbundled first use and offline:

- Add the manifest meta-data `com.google.mlkit.vision.DEPENDENCIES` with value `ocr`. The model is then fetched after the Play Store install. Without it, the model downloads at first use. Docs also offer an explicit download through the ModuleInstallClient API.
- Offline-first fit: fine for almost everyone, because the install downloads it. The gap is a user who installs and scans in the first minutes with no network, or an install-time download that fails. The UI must show "text scan not ready yet, type or search" and never crash.
- The app already plans the same pattern for the cutout (issue 21: ML Kit Subject Segmentation, unbundled, `subject_segment` meta-data). One meta-data value becomes `subject_segment,ocr`. So the Play services dependency is already accepted on Android.

Devices without Play services (Huawei, de-Googled phones):

- Unbundled does not work there. Google's installation-paths page says unbundled models are "downloaded and managed via Google Play Services". It does not describe the no-GMS case.
- Whether the bundled model runs without Play services: UNVERIFIED. Google does not say. Bundled is statically linked, so it likely works, but I found no source and the AAR's POM still depends on `play-services-base`. Test on a non-GMS device before promising it.
- Cutout (issue 21) already fails the same way. The plan already says "show a graceful not available state". OCR gets the same state, and manual search stays.

Can the Flutter plugin be switched to unbundled? The plugin `google_mlkit_text_recognition` 1.0.3 hard-codes `implementation("com.google.mlkit:text-recognition:16.0.1")` (read from its GitHub `android/build.gradle`). The compile-only lines are for the other scripts. Swapping it with a Gradle exclude is plausible, because the unbundled AAR holds the same `TextRecognizerOptions` class, but UNVERIFIED (no Flutter or Android SDK on this machine, no build run). The package `text_sight` says Android is unbundled by default, which shows the unbundled path works from Flutter.

## 2. iOS: ML Kit vs Apple Vision

ML Kit on iOS:

- Google's iOS page: "about 38 MB per script SDK" app size, 64-bit only. Actual App Store thinned download size: UNVERIFIED (I could not build an IPA; Xcode is not installed here).
- The Flutter plugin 1.0.3 moved to Swift Package Manager through a third-party mirror, `d-date/google-mlkit-swiftpm` 9.0.3. Its release zips: `MLKitTextRecognitionCommon` 52 MB, `MLKitVisionKit` 41 MB, `MLKitCommon` 4.2 MB, `LatinOCRResources.bundle` 0.6 MB (zips contain simulator slices too). You must add `LatinOCRResources.bundle` to Copy Bundle Resources by hand and set linker flags `-ObjC` and `-all_load`. iOS 15 or newer, Latin only, Flutter 3.44 or newer for the latest plugin (check the project's Flutter version when the shell is built).
- It is a community plugin (publisher flutter-ml.dev, 413 likes, about 420k downloads), not a Google one. The native binaries come from a one-person mirror repo (157 stars, last push 2026-11-24).

Apple Vision `VNRecognizeTextRequest`:

- Built into iOS since 13 (my knowledge; the Apple page did not render). 0 MB added. Accurate level, language correction on or off, `customWords` (you can feed catalog names as custom words), on-device.
- It is what the spike used: 3 of 3 on phone photos, 9 of 9 on a 3000 px composite of nine bases, tolerant of rotation. Vision's confidence is coarse and useless for ranking.
- Flutter plugins that wrap it (all small): `text_sight` 1.0.1 (iOS 15, Vision on iOS, ML Kit unbundled on Android, boxes, SwiftPM only, unverified uploader, 1.82k downloads, 10 likes), `flutter_native_ocr` 0.1.0 (plain text only, no boxes, 18 months old), `vision_text_recognition` 1.0.2 (boxes, 18 months old, unverified uploader), `apple_vision_recognize_text` (iOS and macOS only). None is a safe long-term dependency for the "few and small dependencies" rule. Bulk scan needs boxes, which rules out `flutter_native_ocr`.
- Recommended: a small platform channel of your own. Interface `Future<List<OcrLine>> recognize(File image)`, each line with text and a normalized box. About 60 lines of Swift for Vision, about 50 lines of Kotlin for ML Kit. Everything after that (crop to base, boilerplate filter, snap to catalog, pick list) is plain Dart and shared. This is my estimate. It also matches the SPEC rule that platform code sits behind a small interface.

Two engines vs one:

| | Two engines (ML Kit Android, Vision iOS) | One engine (ML Kit on both) |
|---|---|---|
| PRO | iOS adds 0 MB. No Google SDK on iPhone. No third-party SwiftPM mirror. Vision handles rotation, which matters for upside-down mugs. | One behaviour to tune and test. One plugin, no own native code. |
| CON | Two native files to maintain. Results differ between platforms, so a catalog snap and a pick list are needed (they are needed anyway). Needs an Android spike plus an iOS check. | iOS adds about 38 MB by Google's number. Plugin forces bundled on Android (+11.6 MB) unless you patch Gradle. Third-party binary mirror. Probably weaker on rotated script text. |

The spike already says ML Kit may do worse than Vision on rotated and script text, and that ML Kit is tuned for upright text. This is a real risk for "photo of upside-down mugs", because bases on a table sit at any angle. Run base detection first, then rotate each crop (0, 90, 180, 270) and keep the best catalog match. That works with both engines.

## 3. Store review, privacy label, data safety

- Images are processed on device on both platforms. Nothing in the docs says a photo is uploaded.
- ML Kit does send diagnostics. From Google's data disclosure pages: "device information" (manufacturer, model, OS), "application information" (package name, version), performance and API data (latency, image format and resolution, error codes), used for "diagnostics and usage analytics", encrypted in transit, "does not transfer this data to third-parties". The page lists a per-installation identifier, and for "thin features" also a device identifier. I read "thin" as the Play services path, but the page does not define it, so UNVERIFIED. No opt-out is described on either the Android or the iOS page. The Android page does not list text recognition by name, so the exact set for this API is UNVERIFIED.
- The developer fills in the Play Data safety form and the App Store privacy label on their own and is "solely responsible" (Google's words). Plan to declare diagnostics and identifiers if ML Kit is in the app. I could not confirm Apple's rules for third-party SDK privacy manifests in this session: UNVERIFIED.
- Effect on this project: the app already adds ML Kit on Android in v1 for the cutout (issue 21), so on Android OCR adds little disclosure. On iPhone, Vision for OCR keeps the privacy label clean (no third-party SDK). That fits the privacy line in the SPEC and is a plus against the two competitors below, who declare email, user IDs and usage data.
- Play services dependency: declared by the unbundled artifact. Nothing in the docs makes it a store-review issue. Add a plain "needs Google Play services" line to the store text for the scan feature only if the owner wants it.
- Nothing new for review otherwise: camera permission is already needed for capture.

## 4. Product view (short)

- Closest apps: Mukify (free, about 400 items, tracks collection and value, wishlist, last update 1.9 on 2023-02-02, Moomin.com names it as a popular collector tool) and Moomugs (free for 25 mugs, Plus $2.99, tracks stamps, notes, friends). Both listings describe manual adding. Neither mentions camera, barcode or text recognition. The listing text is the developers' own claim.
- Generic collector apps (CLZ) scan barcodes. Mugs here have no barcode on the base, so the analogue is the printed name. I found no source for how Discogs or Collectr scan (UNVERIFIED).
- Is it a differentiator? Yes for onboarding. The slowest moment of a collector app is the first import of 50 to 150 mugs. Bulk scan attacks that. But it only helps current mugs, and a collection with many retired mugs gets less: the 14-base photo had 3 bases with no name and 2 with a glyph. The share of older bases without a name in real collections is UNKNOWN. That number decides the value.
- Risk is moderate. Wrong reads cost a tap, but a feature that works 6 times in 10 and fails for retired mugs can look broken in a first review if it is the headline.
- Effort estimate (mine, for an agent-built project, not measured):
  - **Single scan (v1.1):** interface plus Kotlin and Swift channels, circle overlay reuse from issue 19, base-name extractor and boilerplate filter, snap to catalog, pick list for shared names, confirm screen, tests, Android spike on 15 to 20 bases. About 4 to 5 issues, about 3 to 5 working days.
  - **Bulk scan (after v1.1):** base detection and per-base crop (circle or box clustering), per-base rotate retry, review grid with accept or fix per base, ABC letter pick, no-name fallback, then the flip-card flow for side photos. About 5 to 7 issues, about 1 to 2 weeks, and a bigger test matrix (lighting, angle, 4 to 9 mugs). The risk is in base detection, which no spike has tested.

## 5. Recommendation

**Ship v1 without OCR.** Reasons:

- The v1 list is already 29 issues with capture, cutout, billing, backup and an image pack. OCR adds a native pair, a spike and a review UI on top.
- Android ML Kit is untested. The only proof is Apple Vision on a Mac, and Android is the first platform.
- Coverage is 55 to 65 %, so a manual path has to be excellent anyway. The v1 search-as-you-type already is that path.
- No change to launch privacy or size posture.

PRO of waiting: smaller launch, no unproven feature in the first review, the spike can use real v1 users' photos if you ask for them (only if opt-in).
CON of waiting: the first-import pain stays in v1, and the competitors are manual-only, so a scan feature at launch would have been a visible edge.

**If you decide to ship OCR at launch anyway:** ship single scan only, Android unbundled plus iPhone Vision, labelled "works for current mugs", and bulk scan in v1.1. Do not ship bulk scan in v1.

**Packaging per platform (when built):**

| Platform | Choice | Size | PRO | CON |
|---|---|---|---|---|
| Android | ML Kit unbundled, meta-data `subject_segment,ocr`, own channel | about +0.1 MB | Keeps both APK ceilings. Same pattern as the cutout. | Needs Play services and a one-time model download. Does not work on Huawei or de-Googled phones (manual search stays). |
| Android alt | ML Kit bundled | about +11.6 MB arm64 APK, +5.8 MB download | Works offline at once, may work without Play services (UNVERIFIED) | Breaks the 15 MB and 25 MB targets by itself. Not recommended. |
| iPhone | Apple Vision through own channel | 0 MB | No SDK, no telemetry, rotation tolerant | Native Swift to maintain. Results differ from Android. |
| iPhone alt | `google_mlkit_text_recognition` | about 38 MB (Google) | One plugin on both platforms | Big, third-party SwiftPM mirror, manual bundle step, telemetry label. Not recommended. |

**Order of work before any build:**

1. One-day Android ML Kit spike (unbundled, real phone): 15 to 20 bases, include older mugs, glare, bad angles, and the 14-base table photo. Bar from the spike report: right name in the top 3 after snap for at least 80 % of current-design bases. Add a 3x3 composite test, because ML Kit's own guidance is at least 16x16 px per character (iOS page, same engine) and may handle rotation worse.
2. Measure the real arm64 and universal APK delta with a scratch Flutter build, bundled and unbundled. Not done here: no Flutter SDK on this machine.
3. Test unbundled with airplane mode right after a fresh install, and on a device without Play services.
4. Update `docs/SPEC.md` line 86 and `docs/research/recognition-and-capture.md`: "bottom-stamp scanning is rejected" is wrong for current bases that print the design name. It stays true for older bases and for ABC-type mugs where the design is a drawn glyph.

## What I could not verify (UNVERIFIED)

- Any real build size (no Flutter, Android SDK or Xcode here). Android numbers come from reading the Maven AARs. iOS numbers are Google's claim.
- Whether the Flutter plugin can be switched to unbundled with a Gradle exclude.
- ML Kit accuracy on these bases (the spike used Vision only).
- Whether bundled ML Kit runs without Play services.
- Exact telemetry for text recognition, and whether "thin" means the Play services path.
- Apple's third-party SDK privacy manifest rules and the real iOS thinned size.
- How other collector apps (Discogs, Collectr) scan. The share of mugs in real collections with no printed design name.
- Search tools: searxng-search was unreachable (the default URL only works inside the cluster, no config file) and kagi-search is not configured on this machine, so I used primary pages through fetch plus the built-in WebSearch for discovery.

## Sources

- ML Kit text recognition v2 on Android: https://developers.google.com/ml-kit/vision/text-recognition/v2/android
- ML Kit text recognition v2 on iOS: https://developers.google.com/ml-kit/vision/text-recognition/v2/ios
- ML Kit installation paths: https://developers.google.com/ml-kit/tips/installation-paths
- ML Kit Android data disclosure: https://developers.google.com/ml-kit/android-data-disclosure
- ML Kit iOS data disclosure: https://developers.google.com/ml-kit/ios-data-disclosure
- Maven, bundled artifact: https://maven.google.com/com/google/mlkit/text-recognition/16.0.1/text-recognition-16.0.1.aar
- Maven, bundled native lib: https://maven.google.com/com/google/mlkit/text-recognition-bundled-common/17.0.0/text-recognition-bundled-common-17.0.0.aar
- Maven, unbundled artifact: https://maven.google.com/com/google/android/gms/play-services-mlkit-text-recognition/19.0.1/play-services-mlkit-text-recognition-19.0.1.aar
- google_mlkit_text_recognition on pub.dev: https://pub.dev/packages/google_mlkit_text_recognition and changelog https://pub.dev/packages/google_mlkit_text_recognition/changelog
- Plugin source (Android gradle, README): https://github.com/flutter-ml/google_ml_kit_flutter/tree/develop/packages/google_mlkit_text_recognition
- iOS SwiftPM mirror and release assets: https://github.com/d-date/google-mlkit-swiftpm/releases/tag/9.0.3
- text_sight: https://pub.dev/packages/text_sight
- flutter_native_ocr: https://pub.dev/packages/flutter_native_ocr
- vision_text_recognition: https://pub.dev/packages/vision_text_recognition
- Apple, VNRecognizeTextRequest (page did not render; facts from my knowledge): https://developer.apple.com/documentation/vision/vnrecognizetextrequest
- Mukify on the App Store: https://apps.apple.com/us/app/id1608787906
- Moomugs on the App Store: https://apps.apple.com/us/app/moomugs/id1582006435
- Moomin.com mug FAQ naming Mukify (cited via search, page returned 403 to the fetch tool): https://moomin.com/en/blog/moomin-mug-faqs
- Repo docs read: `docs/SPEC.md`, `docs/research/recognition-and-capture.md`, `issues/19` to `23`, `issues/29`
- Spike report: `docs/research/base-scan-ocr-spike.md`
