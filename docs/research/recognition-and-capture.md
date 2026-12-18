# Recognition and capture: research notes

> Note 2026-12-18: base scanning was dropped by the owner (side scan only). This document is history; see `docs/SPEC.md` section 4.

> **Correction, 2026-12-07.** The verdict "Bottom stamp: do not build it" (recommendation 1 and section 1) was wrong for current mugs. Current bases print the design name, and on-device text recognition read it in a spike. A real photo of 14 bases gave a printed name on 9 of them. Older bases (crown stamp, era marks) and ABC Collection mugs still do not name the design in text. Single-base scan is now part of v1. See `base-scan-ocr-spike.md` and `ocr-launch-packaging.md` in this folder, `docs/SPEC.md` and issues 30 to 35. **Second update, 2026-12-07:** matching a photo against the user's own stored side photos is now v1 if issue 29 says go (issue 37). Matching the whole catalog by photo stays v2, because it needs licensed reference images. Where the text below says "v2" for recognition, read it that way. **Third update, 2026-12-07:** the size target is now the arm64 download size under 15 MB, not the 15 MB and 25 MB APK file ceilings quoted below (`docs/SPEC.md` section 3). The text below is unchanged history.

Date: 2026-12-03. Scope: can the app identify a mug from a photo, and can it make clean "stock" photos on the phone?
Facts with a link come from the sources at the bottom. Items marked ESTIMATE are my own reasoning, not measured. Check them with a small test before you build on them.

## Recommendation

1. **Bottom stamp: do not build it.** The bottom shows maker, era and sometimes a year. It does not name the design. Scanning it cannot identify a mug.
2. **Side-image recognition: feasible, but not for v1.** Use an image embedding model plus nearest-neighbour search over precomputed catalog vectors. Best fit: DINOv2-small (Apache 2.0) or a MobileNetV3 embedder, run with LiteRT. Show the top 5 matches and let the user pick. Ship the model and the vectors as a downloaded pack, not in the APK. Do not use MobileCLIP: its model licence is research-only.
3. **Guided capture: realistic for user photos, as a later feature.** Use ML Kit Subject Segmentation (Android, small app cost) plus plain Dart image code for the canvas, exposure and shadow. A "good enough, consistent" look is realistic. A studio look is not, because of glare and white-on-white mugs.
4. **Size and v1:** v1 ships no ML at all. Cost 0 MB. The spec's MUST "all catalog images look the same" should be done on the server side, in the catalog build (the separate scraper repo), with heavy tools that never touch the APK. On-device ML is a v1.1 to v2 item and can stay under about 1 MB of APK growth if the model is downloaded.

Suggested order: v1 (no ML) then v1.1 (user photo: pick or camera, optional cutout) then v2 (identify by photo, downloaded model pack).

## Spec context

The spec (docs/SPEC.md section 3) sets the size target: "arm64 split APK under 15 MB, universal release APK under 25 MB", as first targets to calibrate after the first release build. It also says "Few and small dependencies. A new package needs a reason in the pull request." Photos by users are only NICE ("a guess, not asked for"). The catalog needs "All catalog images look the same" (MUST), and the open question 1 says a pipeline is proposed. So the same-look pipeline matters more than recognition.

Catalog size: Mukify lists 194 numbered 0.3 L and 0.4 L mugs. Finmug lists more, because it also counts mini mugs, bowls and plates. The brief said 300+. Treat 200 to 500 as the design range. Mukify says that in the 1990s only 18 mugs appeared, and seasonal mugs come twice a year.

## 1. Bottom stamps

What the sources say:

- CyCookery documents one "Moomin series mark", used 1990 or later. It carries "the factory name with a character name, a copyright line and frequently the years the mug was in production". Country markings can sit on the same base (West Germany, GDR, USSR, Czechoslovakia, Hong Kong), each with a narrow date window. Its own verdict: the page does not say the base identifies a specific design. For design and range it sends you to the Arabia and Fiskars design archives. It also warns that reissues carry their own dates, and that its drawing is a diagram, not a photo.
- CyCookery's overview of Arabia marks: crowned A (about 1928 to 1949), then plain "ARABIA FINLAND" (about 1949 on). These "identify the maker and the approximate period", not the design.
- Mukify names two stamps on Moomin mugs: the crown stamp and the "Painting Moomintroll" stamp. Collectors value crown-stamped mugs more. The 90s mugs show a year of publication in the stamp. The crown stamp does not show the country: even Thai-made mugs from the early 2010s still had it. For mugs made 2005 to 2016, only the label shows "Made in Finland" or "Made in Thailand". Production began in Helsinki in 1990, moved to Thailand from 2005, and Finnish production ended in 2016.
- Finmug separates versions of the same print by production years in the title (for example "Green Comics (1990-1993)"), and lists the same design in several colours and in 0.3 L and 0.4 L sizes. A base would not tell those apart without the year.

What I could not find: clear photo guides of bases across eras. The Finmug "Condition classes, labels and bases" page returned 404, and moomin.com blocks automated fetching (403). Test with 10 to 20 real mugs before you finally drop this.

Conclusion: the bottom gives maker, an era window, and often a year or a character name. It does not give a unique design. Several designs share a character, a year and the same crown stamp. Later bases (2010s on) use the same crown mark for everything. Reading the small print on a curved glossy base with OCR would also be unreliable. **Scanning the bottom cannot identify a mug.** At most it could be a hint to narrow the era, and that is not worth the cost.

## 2. Side-image recognition

Task: given a phone photo of one mug, pick the design from a closed list of 200 to 500.

### Approaches compared

| Approach | Size | Fit for printed designs | Notes |
|---|---|---|---|
| Embeddings plus nearest neighbour (kNN) | model 2 to 85 MB, vectors under 1 MB | Good. No retraining when a design is added | Recommended |
| Fine-tuned classifier | 3 to 20 MB | Good on the day, then needs retraining and a new model for every new mug | Bad for "a few new each year, no app update" |
| Perceptual hash (pHash, dHash) | none | Poor | Breaks with angle, crop, light, perspective on a curved mug. Fine only for finding duplicate files |
| Google ML Kit | small | Not a fit | Object detection only has 5 coarse categories (home goods, fashion goods, food, plants, places). Image labelling gives generic labels. There is no ML Kit embedding API. ML Kit can host a custom LiteRT model, which makes it a wrapper around approach 1 |

### Embedding models

| Model | Size | Speed | Licence | Verdict |
|---|---|---|---|---|
| MediaPipe Image Embedder, MobileNetV3 Small | float32 | 3.94 ms CPU on Pixel 6 (Google table) | Apache 2.0 (MediaPipe) | Cheapest. Generic ImageNet features, so weaker for fine print detail |
| MediaPipe Image Embedder, MobileNetV3 Large | float32 | 9.75 ms CPU on Pixel 6 | as above | Good middle |
| DINOv2 ViT-S/14 (distilled) | 21 M parameters: about 84 MB fp32, 42 MB fp16, 21 MB int8 (ESTIMATE from parameter count) | ESTIMATE: 100 to 300 ms on a mid-range phone at 224 px, less with a GPU delegate | Apache 2.0, code and weights | Best accuracy for instance matching of the options with a clean licence. 79.0% ImageNet kNN |
| MobileCLIP-S0 | 11.4 M parameters, 1.5 ms (Apple table, device not named) | fast | **Research only. "does not include ... use in any commercial product or service"** | Do not use. The app is free, but "product development" is also excluded, and the risk is not worth it |
| EfficientNet-Lite0 | about 4.7 M parameters (my memory, not checked) | similar to MobileNetV3 Large | Apache 2.0 | Alternative to MobileNetV3 |

Exact model sizes for the MediaPipe models are not stated on the Google page. Measure when you pick.

I could not get retrieval benchmark numbers (instance matching of printed objects) from the DINOv2 paper through the fetch tool. So the accuracy line below is my judgment.

### Accuracy expectation (ESTIMATE)

- A studio-quality catalog image against a clean user photo of the same side, cutout applied: top-1 likely in the 70 to 90 % range, top-5 above 95 % for DINOv2-small. For MobileNetV3, lower by 10 to 20 points.
- Hard cases: the same print in two colours (Little My Dark Yellow vs Yellow, Love Pink vs Love Blue, from Finmug); 0.3 L vs 0.4 L; reissues. Add a colour histogram feature to the vector, and always show the top 5 with photos so the user confirms.
- Domain gap: catalog images come from shop photos, user images come from a kitchen table. Reduce it by running the same cutout on both, and by adding augmented copies (crop, brightness, colour jitter, perspective) of each catalog image when you build vectors.
- Do not promise "scan and done". Promise "here are the closest matches".

### One side shows only part of the print

A mug is a cylinder and the handle hides one part. Options:

1. **Two shots, front and back (left and right of the handle).** Simple. Matches how catalog pictures are usually shot (one main side). Recommended.
2. **A short rotation (3 to 4 frames, every 90 degrees).** Better coverage, more taps. Only worth it where the print wraps around.
3. In the catalog, keep 1 to 3 views per design when they exist. Match the user's shot against all views and take the best score per design (max over views).

For the same-look catalog images, the "front, handle on the right" view is the primary one. If only that view exists for a mug, a user photo of the back may not match. Say so in the UI: "Point the print towards the camera, handle to the right".

### Adding new designs without an app update

- Keep the model fixed: version it by a `model_id` string.
- Build vectors in the catalog pipeline (server side, same model, same preprocessing). Publish them next to the catalog JSON as a separate file, for example `vectors-<model_id>.bin`.
- Size: 500 designs x 3 views x 384 dims (DINOv2-S) as int8 is about 0.6 MB. As float32 it is about 2.3 MB. Both are small. Brute-force cosine search over 1,500 vectors takes well under 10 ms in Dart or native.
- The app downloads the vector file when the catalog version changes, and checks that the `model_id` matches the model on the device. A new model means a new model download and a new vector file together.
- Do not bundle the vectors in the APK. A bundled sample keeps tests offline.

### Flutter packages

| Package | Role | Facts |
|---|---|---|
| `flutter_litert` 4.3.0 (publisher google.dev) | Run TFLite or LiteRT models | Fork of tflite_flutter, bundled native libs, Android, iOS and more. The default adds the Android GPU accelerator: about 3.3 MB arm64 uncompressed. Switch it off with `flutterLitert.bundleGpuAccelerator=false`. Option `flutterLitert.runtime=playServices` leaves the runtime out of the APK |
| `tflite_flutter` 0.12.1 | Older route | Needs Android API 26. Page last updated about 13 months ago. Its docs say the helper library is deprecated. Prefer flutter_litert |
| `mediapipe_vision` 0.5.0 (google.dev) | ImageEmbedder with `cosineSimilarity`, models bundled or downloaded at run time | Very young (about 2.9k downloads). Easy start for a prototype. Check APK cost before adopting |
| `google_mlkit_*` (flutter-ml.dev, community, not Google) | ML Kit wrappers | Android and iOS only |

Which one: prototype with `mediapipe_vision` (fastest to a result), then decide if `flutter_litert` plus a DINOv2-small TFLite conversion is worth the extra work. If you use flutter_litert, use the Play services runtime to keep the APK small, and accept the dependency on Google Play services.

## 3. Guided "stock photo" capture

### Pipeline

1. **Camera and overlay.** The `camera` package (0.12.2, flutter.dev) gives a preview and an image stream. Draw a mug silhouette overlay (handle on the right) as a `CustomPaint`. Lock exposure and focus on the mug.
2. **Auto-shutter (optional).** A cheap gate: sharpness (variance of the Laplacian on a downsized luma frame), steadiness (accelerometer from `sensors_plus`, or frame-to-frame difference), and "object in the silhouette". For the last part, ML Kit Object Detection in stream mode (`google_mlkit_object_detection` 1.0.3, tracking IDs) can say whether something is centred. A plain "tap to shoot" button is always there as the fallback. Auto-shutter is nice, but it is the first thing to cut.
3. **Cutout.** ML Kit Subject Segmentation (`google_mlkit_subject_segmentation` 0.3.2). Facts from the docs: Android only, beta, "not subject to any SLA", API 24 and up, about 200 ms on a Pixel 7 Pro, returns a foreground mask and bitmap, still images only. It is unbundled: the model downloads through Google Play services and adds only about 200 KB to the app. Docs advise at least 512 x 512 input and to ask for a retake if the result is poor. First call is slower, so warm it with a dummy run. Add the manifest meta-data `com.google.mlkit.vision.DEPENDENCIES = subject_segment` so the model is fetched at install. Subjects that touch are merged into one, so keep the hand out of frame.
   - Selfie segmentation is for people. It is the wrong tool for a mug.
   - Alternatives: U2-Netp is 4.7 MB (Apache 2.0). It is a general salient-object model, and it works on a mug on a plain background. It needs a TFLite conversion and about 320 px input. Use it as the fallback for iOS later. U2-Net full is 176 MB: no. MODNet is a portrait matting model: wrong tool. BRIA RMBG-1.4 is 44 M parameters and its licence is non-commercial: no.
   - iOS later: Apple Vision `VNGenerateForegroundInstanceMaskRequest` (iOS 17 and up, from my knowledge, the live page did not load for me).
4. **Normalize** (in Dart, in an isolate, never in `build`):
   - Crop to the mask bounding box, scale the mug to fit a fixed canvas with fixed margins, centre it, pad to the app's frame size.
   - Exposure and white balance: scale each channel so the mean of the (non-glare) mug pixels or of a neutral reference moves to a target. Clamp the correction, so a red mug stays red. Do not push a full auto white balance on a coloured object.
   - Transparent PNG (or WebP) with a soft shadow drawn once as part of the saved image, not at run time. The spec forbids shadows and blur as UI animation, and says images must be the same frame. Baking the shadow into the image keeps the runtime cost zero.
   - Save at the display size times 2 or 3 (for example 512 px), not at camera size.

### Is a pleasing uniform result realistic?

Yes for "consistent and clean". A uniform canvas, size, margin and soft shadow gets 80 % of the stock look, and that part is easy and robust. No for "studio quality": colour accuracy, true white and even light need controlled lighting.

### Pitfalls

- **Glossy glare.** Glaze reflects windows and lamps. The segmenter may cut highlights out of the mask, or the embedding may latch onto the highlight. Fix: ask the user to shoot away from windows, use a mask hole-fill and a small morphological close, and never rely on one frame.
- **White mug on a white background.** The classic failure. Segmenters lose the edge. Fix: ask for a darker, matte backdrop (a dark cloth or the sheet in the app's guide), and check the mask area vs the silhouette area: if the mask is too small or too fragmented, ask for a retake. This is why a retake path is in the docs advice.
- **Handle and thin parts.** Fine edges (the handle gap) may fill in. Accept it or hole-fill.
- **Curved print and perspective.** The print is distorted near the edges. Shoot at eye level, fixed distance, the silhouette helps.
- **Beta API risk.** ML Kit Subject Segmentation is beta, with no SLA. Keep it behind an interface so U2-Netp can replace it.
- **Play services dependency.** Devices without Google Play services (some Huawei, custom ROMs) will not get the model. Show a graceful "not available" state.
- **iOS later.** `google_mlkit_subject_segmentation` is Android only, so iOS needs Vision or U2-Netp.
- **Rights.** Photos of the user's own mugs on their own phone are fine. Catalog images need a rights decision (open question 2), and not a technical one.

## 4. Size budget

- Spec ceiling: 15 MB arm64 split APK, 25 MB universal APK.
- **v1:** no ML packages. APK cost 0 MB. No `camera`, no `google_mlkit_*`, no LiteRT.
- **ML Kit Subject Segmentation (v1.1):** about 200 KB in the app, plus the model from Google Play services. Needs `compileSdk 36` and `minSdk 24` for the plugin. The shared ML Kit plugin layer may add some size: measure it with `flutter build apk --release --split-per-abi` before and after.
- **LiteRT for recognition (v2):** with flutter_litert default, GPU accelerator about 3.3 MB arm64 before compression, plus the runtime. With `runtime=playServices` the runtime is not in the APK. Measure both. The model itself (DINOv2-small int8 about 21 MB, or MobileNetV3 a few MB) is a **download after install**, not in the APK. Then the APK impact is about 0 to 4 MB, and the first scan needs a one-time model download. Ask the user before downloading, and keep it optional.
- Any large model in the APK is out of the question under these limits.
- Runtime memory: loading a 21 MB int8 DINOv2-small and one image is fine on a 4 GB phone. Run it in an isolate or native thread and unload it after use, to keep the main flow fast (spec section 3).

### Minimal pipeline for v1

1. Catalog images normalized **in the catalog build**, offline, on a computer: cutout with a strong model (any licence-clean one, even a big one), same canvas, same shadow, WebP. Output goes to the URL the app already reads. No app change needed. This meets "All catalog images look the same" without any ML in the app.
2. App keeps issue 9 (same-frame image widget) as it is.
3. Search by name (already MUST). For finding a mug fast, name search plus a series filter is enough.

### Later

- **v1.1, user photos:** gallery pick first (zero extra packages if you use the platform picker), then camera with overlay and manual shutter, then ML Kit cutout and Dart normalize. Auto-shutter last.
- **v2, identify by photo:** catalog build also writes vectors for the chosen model. App downloads the model pack and the vector file on demand. Two-shot capture, top 5 results, user confirms. Before building it, run a 1-day experiment: take 30 real mugs, 2 photos each, DINOv2-small and MobileNetV3 against catalog images, and measure top-1 and top-5. If top-5 is under about 90 %, stop.
- **Never:** bottom-stamp scanning, MobileCLIP, a model bundled in the APK.

## Spike result 2026-12-17

Quick scan (catalog matching, `docs/SPEC.md` section 4) was tested on a computer before any app code: no real phone
photos, no real segmenter, nothing left the machine. The scripts are not in the repository; `tools/recognition` redoes
the fit and the numbers below for the chosen model.

**Go, with DINOv2-small as the embedder.** The stop rule (cross-source top-5 under 90 % for every model) did not
trigger: cross-source top-5 was 100 % for every DINOv2 variant and for MobileNetV3.

What was tested:

- **References:** the 212 catalog cut-outs in the image pack (6 catalog ids have no picture and cannot be scanned), plus
  3 augmented copies each (warm, cool, rotate/blur/noise/JPEG).
- **Cross-source queries (113):** other photos of the same mug (106 from a fan site, 7 from older lists), cut out the
  same way. Different crops and renders, but still studio pictures on white, so this set is nearly saturated.
- **Synthetic queries (1060):** the 212 source photos x 5 recipes: partial side view, perspective with glare, white
  balance with blur and noise, a table background with a contact shadow, and all of these together ("hard").
- **Models:** DINOv2-small CLS token (22 M parameters, Apache 2.0) against MobileNetV3-Large; MobileCLIP not tested
  (research-only licence). A colour histogram of the mug pixels was added at weight 0.3.

| variant | cross-source top-1 / top-5 | synthetic top-1 / top-5 |
|---|---|---|
| DINOv2 CLS, 1 reference per mug | 100.0 / 100.0 | 96.0 / 98.9 |
| **DINOv2 CLS + colour 0.3, 4 vectors per mug** | **100.0 / 100.0** | **98.1 / 99.6** |
| MobileNetV3 + colour 0.3, 4 vectors per mug | 100.0 / 100.0 | 83.1 / 92.5 |
| MobileNetV3, 1 reference per mug | 99.1 / 100.0 | 71.5 / 83.2 |

Synthetic top-1 by recipe (chosen variant): side 97.6, perspective 99.5, white balance and blur 100, table 99.5, hard
93.9. Colour weight 1.0 is too much (50.6 % top-1 with one reference); 0.3 helps only with the augmented copies.

**Hard cases.** Same design in another size or colour cannot be told apart by picture, because the cut-out scales every
mug to one size: Home at Last 0.3 L and 0.4 L (cosine 0.97), Sea Breeze and Platinum (0.97), Dive and Dive with Seashells
(0.93), Peace 0.3 L and 0.4 L (0.93), Rose and Rose 0.4 L (0.93). Moominvalley Park Japan 2019 and 2023 use one source
photo (0.998). Such pairs are marked as twins in the vector file and are never auto-added; the app shows them in the top
5 with size and year. Partial side views are the weak spot (57 % auto-added, 17 % for "hard"), but top-5 stays at 98.6 %.

**On the phone, `tools/recognition` (the shipped build):** the model is exported to TFLite, the vectors are made with
that same file, and T and M are fitted again, because they move with the precision and the resize.

| model file | size | cross top-1 / top-5 | synthetic top-1 / top-5 | auto-added (cross, synthetic) | wrong auto-adds | not-in-catalog auto-added |
|---|---|---|---|---|---|---|
| fp32 TFLite | 88 MB | 99.1 / 100.0 | 97.5 / 99.6 | 109, 846 of 1060 | 0 | 33 of 1173 (2.8 %) |
| **weight-only int8 TFLite (chosen)** | **25 MB** | **99.1 / 100.0** | **97.2 / 99.6** | **109 of 113, 830 of 1060** | **0** | **27 of 1173 (2.3 %)** |

- **Chosen: weight-only int8, T 0.824, M 0.040, 6 twin pairs** (cutoff 0.92 on the best cross cosine). Top-1 is within
  0.4 points of fp32. The vector is 576 numbers: the 384-d CLS token plus the colour block.
- Dynamic-range int8 (also int8 activations, 24 MB) was dropped: Python's and the phone's LiteRT rounded the activations
  differently (cosine 0.98 between them on one picture), so vectors made on the Mac would not match the phone's.
  Weight-only int8 gives cosine 0.9985 to fp32 and 1.0000 between the Mac and the phone's runtime.
- Differences from the first spike numbers (98.1 % top-1): the mug mask for the colour block is now derived from the
  finished cut-out (the phone has no segmenter mask at match time; mask overlap 0.97 with the true mask), and twins are
  refused instead of counted as correct. The rule T 0.864 and M 0.048 of the first spike does not carry over.
- **How T and M are fitted:** each mug counts the same, and a mug's weight is split equally between its cross-source
  and its synthetic queries (113 cross-source queries weigh as much as 1060 synthetic ones; the synthetic ones are made
  from the reference photos themselves and are the easy set). Closed set 80 %, not-in-catalog queries 20 %. Fitting with
  90 % synthetic weight gave T 0.817 and M 0.040, so the weighting moved the rule very little on this data.
- Hold-out (fit on half of the mugs, test on the other half, both ways; it tests the fitting procedure, not the shipped
  T and M): on the cross-source queries alone 109 of 113 auto-added, 0 wrong; on the synthetic ones 843 of 1060, 0 wrong;
  34 of 1173 not-in-catalog queries auto-added wrongly (2.9 %). So a mug that is not in the catalog is still auto-added
  about 1 time in 35, which is why auto-add has an Undo chip.
- **Size and speed in the app:** arm64 split release APK +6.0 MB (24.5 MB to 30.5 MB, `flutter_litert` runtime
  `libLiteRt.so`, GPU accelerator left out). Model 25 MB and vectors 2 MB are downloaded or pushed, never in the APK.
  On the Android emulator (arm64, this Mac, release build, other jobs running on the Mac): median warm match
  350 ms over 10 pictures (the first run 575 ms; first match after start 1.3 s with the model load). Of that, the
  inference is about 330 to 400 ms and the Dart steps (decode, white composite, mask, resize, histogram, search) about
  15 ms. A phone will differ: measure on the owner's phone.

**Not tested, so not proven:** real phone photos, the on-device segmenter's mask (shadows, hands, tables), different
lighting on a real shelf. The owner's own photos (about 30 mugs x 2) decide go or no-go before the scan screen merges:
`uv run python -m recog.build --queries ...` (see `tools/recognition/README.md`) refits T and M on them and reports
top-1, top-5 and wrong auto-adds.

## Sources

Bottom stamps
- CyCookery, Arabia: Moomin series marks. https://cycookery.com/makers/arabia/marks/arabia-moomin
- CyCookery, Arabia marks and backstamps. https://cycookery.com/makers/arabia
- Mukify, All Moomin mugs (stamps, production countries, price notes). https://www.mukify.com/en/moomin-mugs
- Mukify, collector's catalogue 2026. https://blog.mukify.com/en/moomin-collectors-mug-catalogue/
- Finmug, Moomin mug list (variants, years). https://finmug.fi/en/pages/moomin-mug-list
- FinnStyle, collecting guide (nothing on stamps). https://finnstyle.com/pages/collecting-moomin-arabia-guide
- Moomin.com mug guide (403 to the fetch tool, not read). https://www.moomin.com/en/blog/moomin-mugs/

Recognition
- MobileCLIP repo (sizes, latency, code MIT, model terms). https://github.com/apple/ml-mobileclip
- MobileCLIP model licence (research purposes only). https://github.com/apple/ml-mobileclip/blob/main/LICENSE_MODELS
- MobileCLIP paper. https://arxiv.org/abs/2311.17049
- DINOv2 repo (ViT-S/14 21 M parameters, kNN 79.0 %, Apache 2.0). https://github.com/facebookresearch/dinov2
- MediaPipe Image Embedder (MobileNetV3 latency on Pixel 6, cosine similarity, Flutter). https://developers.google.com/edge/mediapipe/solutions/vision/image_embedder
- ML Kit Object Detection (5 coarse categories). https://developers.google.com/ml-kit/vision/object-detection
- flutter_litert. https://pub.dev/packages/flutter_litert
- tflite_flutter. https://pub.dev/packages/tflite_flutter
- mediapipe_vision. https://pub.dev/packages/mediapipe_vision

Capture
- ML Kit Subject Segmentation overview. https://developers.google.com/ml-kit/vision/subject-segmentation
- ML Kit Subject Segmentation on Android (Play services, 200 KB, minSdk 24, 512 px advice). https://developers.google.com/ml-kit/vision/subject-segmentation/android
- google_mlkit_subject_segmentation. https://pub.dev/packages/google_mlkit_subject_segmentation
- google_mlkit_object_detection. https://pub.dev/packages/google_mlkit_object_detection
- camera. https://pub.dev/packages/camera
- U-2-Net (U2NETP 4.7 MB, Apache 2.0). https://github.com/xuebinqin/U-2-Net
- BRIA RMBG-1.4 (non-commercial licence). https://huggingface.co/briaai/RMBG-1.4
- Apple Vision foreground mask request. https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest (live page did not load; availability from general knowledge)

Spec
- /home/roman/git/mukihylly-seed/docs/SPEC.md sections 2 and 3.
