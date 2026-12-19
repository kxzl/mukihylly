# Testing on a real iPhone: owner notes (no action now)

Two ways to get the app onto an iPhone. Prices and limits are Apple's, checked 2026-12-19 from memory of their
documentation: confirm on developer.apple.com before paying.

## A. Free signing on a borrowed or own iPhone

- Cost: 0. Needs the Mac with Xcode, a cable (wireless works after the first cable pairing), an Apple ID.
- One-time on the iPhone: Settings, Privacy & Security, Developer Mode on, restart. The phone must have a passcode.
- In Xcode: Runner target, Signing & Capabilities, Team = your Apple ID ("Personal Team"). Change the bundle id from
  `dev.example.mukihylly` to something unique, for example `no.<yourname>.mukihylly`, or Xcode cannot register it.
- Run `flutter run -d <iphone>` or press Run. The first launch asks the phone to trust the developer under Settings,
  General, VPN & Device Management.
- Limits: the signature lasts 7 days, then the app will not open until you run it from the Mac again. Most 3 free
  apps per device. No TestFlight, no sharing with other people's phones. The app data stays on the phone and is kept
  when you re-run (not when you delete the app).
- Good for: you with a phone in hand for an afternoon (camera, speed, cut-out). Borrowing a phone for one session works.

## B. TestFlight (needs the Apple Developer Program, 99 USD per year)

- Needs: the paid program, a real bundle id, an App Store Connect record, an icon (1024 px), an archive uploaded from
  Xcode (`flutter build ipa`, then upload with Xcode Organizer or Transporter).
- Internal testers (up to 100 people you add as App Store Connect users): no review, a build is ready after about
  10 minutes of processing.
- External testers (up to 10,000, by email or a public link): the first build of a version goes through a short beta
  review (often under a day).
- Testers install the free TestFlight app and tap the invite: no cable, no Developer Mode, no weekly re-signing. A
  build expires after 90 days.
- Good for: friends and collectors trying the app on their own iPhones, and for the real App Store later.

## What you need to decide

- For "does it work on an iPhone" and tuning: option A and one borrowed iPhone is enough, and the simulator covers
  screens, strings and the cut-out on a still photo (the simulator has no camera).
- For anyone else to try it: option B. Nothing needs buying until then.
- The app still needs an icon image from you (`docs/plans/ios-gaps.md`, App icon row) before B.

## Simulator build 2026-12-19

Built from `origin/main` a5cd428 with Xcode 27.3, iPhone 17 simulator, iOS 27.3. No code changes were needed.

- `flutter build ios --simulator --debug`: OK, 64 s warm (first run also resolves Swift packages for ML Kit and runs
  `pod install`). `Runner.app` is 213 MB in debug. Installs and launches; no crash, no red screen.
- `flutter analyze`: no issues. `flutter test`: 2197 passed, 4 skipped.
- Driven with `xcrun simctl launch <udid> dev.example.mukihylly --route=/missing` (the route name goes straight to
  `AppRoutes.onGenerateInitialRoutes`). `simctl` has no tap command, so only screens with a route can be shot this way.

Works: Home with the shelf empty state and scene art, Not yet owned list (bundled sample catalog, 12 mugs), Overview,
Settings, Scenery, About, mug detail with the pop-up card. Fonts, grain, bookmark ribbon and the bottom tab bar draw as on
Android. The status bar sits over the scene art with no scrim; check it on a phone.

Gaps seen in the simulator, each also in `ios-gaps.md`:

1. Quick scan entry is hidden on iOS. The camera sticker in the home app bar needs `CaptureScope` and
   `RecognitionScope` (`lib/ui/screens/home_screen.dart:165`), and `RecognitionScope` only exists when `model.tflite`
   and `catalog.vec` are on the phone. Nothing delivers them on iOS (`lib/data/tflite_mug_matcher.dart:56` reads
   `<documents>/recognition/`). So the scan screen could not be shot at all.
2. Cut-out is `NoSegmenter` off Android (`lib/main.dart:204`) and photos stay PNG (`lib/main.dart:164`). Still true.
3. Nothing sets `NSURLIsExcludedFromBackupKey` (no Swift in `ios/Runner` besides the template), so catalog, image pack
   and recognition files would go to iCloud backup.
4. `Library/Caches/google-sdks-events` exists in the app container: the ML Kit packages pull in GoogleDataTransport.
   Check what it sends before answering "Data not collected" in App Store Connect, and add the privacy manifest answers.
5. Camera capture (`lib/ui/screens/capture_screen.dart`) was not reached: no camera in the simulator and no route to it.
6. Xcode writes `ios/Runner.xcworkspace/xcshareddata/swiftpm/` and
   `ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/` (Package.resolved) on build. Not committed here:
   decide whether to track them for repeatable builds.
