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
