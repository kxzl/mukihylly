# iOS gaps (2026-12-19)

Status: groundwork done in `feat/ios-groundwork`. The `ios/` folder exists, the app builds for the simulator (see the
PR for what was checked), and every Android-only piece is stubbed behind its interface. This file lists what is still
missing for a real iPhone build, in the order to do it.

Placeholders: bundle id `dev.example.mukihylly` (same as Android's application id). A real id is needed before any
signing for a device, TestFlight or the App Store. No Apple Developer account yet.

Target: iPhone only (`TARGETED_DEVICE_FAMILY = 1`), minimum iOS 15.0. 15.0 is the highest minimum any plugin sets
(`flutter_litert`, `file_selector_ios`, the ML Kit stubs). Vision foreground masks need iOS 17, so that code is gated
by an availability check and older phones get "use the photo as it is".

## Inventory

| Piece | Where | iOS status | Gap and effort |
|---|---|---|---|
| `camera` 0.12 | `lib/data/camera_gateway.dart` | Works as is (AVFoundation). `NSCameraUsageDescription` added in en, nb, fi, sv. No microphone: `enableAudio: false`. | Simulator has no camera: `availableCameras()` is empty and the gateway throws `noCamera`, which the capture screen shows. Real phone test needed (XS). |
| Live frames for quick scan | `feat/scan-screen`, `frameOf()` | Already handles the iPhone layout (2 planes, interleaved chroma). | Check the rotation value on a real phone (S). |
| `crypto`, `http` | data layer | Pure Dart. Works. | None. |
| `path_provider` | many | Works (`path_provider_foundation`). Documents folder is where everything lives. | iCloud backup scope, see below. |
| `file_selector` | `backup_platform.dart`, `photo_picker.dart` | Works (document picker, photo picker). Backup import has no type group, so any file is allowed. | None. |
| `share_plus` | `backup_platform.dart` | Works. iPad would need a share origin rectangle. | None for iPhone only. If iPad is ever added: pass `sharePositionOrigin` (XS). |
| `url_launcher` | About screen | Works for https links. | None. |
| `in_app_review` | `review_gateway.dart` | Works (StoreKit prompt). Already enabled for iOS. | None. Apple shows the prompt at most 3 times a year and never in a debug build. |
| `in_app_purchase` (+ `_storekit`) | `store_purchase_gateway.dart`, `purchase_gateway.dart` | Linked, but `AppConfig.tipsEnabled` is false, so `UnavailablePurchaseGateway` is used and StoreKit is never touched. Code already has iOS branches. | Billing stays off. If tips come back: App Store rules (3.1.1) require In-App Purchase for tips, product ids in App Store Connect, paid apps agreement (M). |
| `in_app_purchase_android` | pubspec | Android only, pub resolves it, iOS ignores it. | None. |
| `flutter_litert` (TFLite / LiteRT) | `tflite_mug_matcher.dart` | Plugin supports iOS (min 15.0). `pod install` downloads about 85 MB of frameworks (SHA-256 checked) and links them into the app, so the IPA grows a lot. | Test the matcher on a real phone; measure IPA size (S). Delivery of `model.tflite` and `catalog.vec` into `<documents>/recognition/`: Android pushes them with adb, iOS has no such path. Needs an in-app download behind the existing "large download needs go-ahead" rule (M). |
| `google_mlkit_subject_segmentation` | `mlkit_subject_segmenter.dart` | The iOS side of the package is an empty stub (`FlutterMethodNotImplemented`). `main.dart` already uses `NoSegmenter` off Android, so cut-out says "unavailable" and the photo is kept as it is. | Apple Vision implementation, see order below (M). |
| Kotlin channel `dev.example.mukihylly/photo_encoder` | `MainActivity.kt`, `photo_encoder.dart` | Not registered on iOS. `main.dart` passes no encoder off Android, so photos stay PNG (about 215 KB, not 20 KB). Backups hold `.webp` or `.png`, so Android and iPhone backups restore on each other. | iOS has no WebP encoder in ImageIO (it decodes, never encodes). Options: keep PNG (0 effort, 10x disk), or a Swift channel with libwebp from Swift Package Manager (about 0.5 MB, M). Decide when the first real iPhone photo set exists. |
| New Kotlin ML Kit channel (camera agent, `feat/scan-screen`) | not on main yet | Branch `feat/scan-screen` at 481d730 has no new MethodChannel: live frames go to the existing `google_mlkit_subject_segmentation` plugin as BMP. | Same fix as the cut-out: one `SubjectSegmenter` for iOS covers it (live frames need BGRA or JPEG in, mask out, with the Vision request on a background queue). Re-check when scan-screen merges. |
| Play Billing manifest edits, Play Services model download meta-data | `AndroidManifest.xml` | Android only. | None. |
| Android Auto Backup rules | `backup_rules.xml`, `data_extraction_rules.xml` | No iOS equivalent file. | See iCloud notes. |
| Page transitions, scroll physics | `paper_lift.dart` | `PaperLiftScrollBehavior` already follows iOS bounce. | Look at it on a phone (XS). |
| `SystemChrome.setPreferredOrientations` | capture screen | Works. | None. |
| App icon | `ios/Runner/Assets.xcassets/AppIcon.appiconset` | No image: `AGENTS.md` forbids binaries and the Flutter template icons were removed. Contents.json is the single 1024 px slot. | Owner adds a 1024 px PNG (no alpha) from the Android icon art. Needed for TestFlight and the store, not for the simulator (XS, owner). |
| Launch screen | `LaunchScreen.storyboard` | White, no image (same as Android's). | Paper colour to match first frame, if wanted (XS). |

## iCloud and device backup

iOS has no `backup_rules.xml`. By default the whole Documents folder goes to iCloud Backup and to an encrypted
Finder/iTunes backup. Today that includes `catalog/`, `image_pack/`, `recognition/` (model 25 MB, vectors 2 MB) and
`vectors/`, which SPEC section 4 says must stay out of backups.

- User data (`user_data.json`, `photos/`) in Documents being backed up is what we want: it is the iPhone side of
  "relies on Auto Backup". Restoring to a new iPhone from an iCloud or Finder backup brings it back with no action.
- Fix for the rest: set `NSURLIsExcludedFromBackupKey` on those four folders at start-up (a 20-line Swift channel, or
  move the catalog cache to the Caches folder). Effort S. Until then the backup is bigger than it should be, nothing
  breaks.
- This is Apple's device backup, not an app feature. If the user turns iCloud Backup off, only the exported backup
  file protects them. The app copy must keep saying that (no account, no server, keep your own backups).
- Do not add iCloud Drive or CloudKit sync: SPEC says no accounts and no cloud sync.

## Recommended order

1. Land groundwork (this PR): folder, strings, stubs, simulator run. Done when merged.
2. **Cut-out with Apple Vision** (M, about a day plus phone testing). A Swift `FlutterPlugin` in `ios/Runner` with
   `VNGenerateForegroundInstanceMaskRequest` (iOS 17+), input a file path, output RGBA PNG bytes with the mask as
   alpha, run on a background queue, scaled to 1024 px like the Android path. New Dart class
   `VisionSubjectSegmenter implements SubjectSegmenter` in `lib/data/`, chosen in `main.dart` for iOS. On iOS 15/16 or
   a failed request it throws `SegmenterUnavailable`. Works in the simulator on a still photo (CPU), so most of it can
   be built with no iPhone. The camera and the speed only show on a real phone.
3. **Exclude downloadable folders from backup** (S).
4. **Model delivery on iOS** (M): in-app download of `model.tflite` and `catalog.vec` with the go-ahead dialog. Without
   it quick scan cannot run on an iPhone. Depends on where the files are hosted (decision for the owner).
5. **Photo storage format** (0 or M): stay on PNG, or add libwebp. Decide after step 2 with real photos.
6. **Real iPhone pass** (S): camera open, shutter, quick scan speed, memory with TFLite, share sheet, document picker,
   dark mode, Dynamic Type at the largest size.
7. **Identity and release** (owner): real bundle id, Apple Developer account, App Store Connect record, privacy
   answers ("Data not collected"), age rating, screenshots, icon.

Billing stays off in all of this.

## Facts checked in plugin sources (pub cache)

- `google_mlkit_subject_segmentation` 0.3.2 `ios/.../GoogleMlKitSubjectSegmentationPlugin.swift`: every call returns
  `FlutterMethodNotImplemented`.
- `flutter_litert` 4.5.0 `ios/flutter_litert.podspec`: `s.platform = :ios, '15.0'`, downloads TFLite and LiteRT
  xcframeworks from GitHub releases at `pod install`, checks SHA-256.
- Minimum iOS in the other Swift Package manifests: `file_selector_ios` 15.0, `share_plus` 13.0,
  `url_launcher_ios` 13.0, `in_app_review` 12.0.
