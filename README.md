# Mukihylly

A free app for collectors of Arabia character mugs. Browse a catalog, mark each mug as owned or on the wishlist. No
mug limit, no account, everything stored on your phone. For Android and iPhone, built with Flutter. Fast, light and flat.

This is an unofficial fan app. It is not affiliated with or endorsed by Moomin Characters Oy or Arabia/Fiskars. Moomin
is a trademark of Moomin Characters Oy. The app uses no Moomin logo and no Moomin name in its own name, icon or
interface. Mug pictures belong to their owners; if you own a picture and want it removed, open an issue at
https://github.com/kxzl/mukihylly/issues. The app has no ads, no purchases and no paid features.

## Status

Early. See `docs/SPEC.md` for what the app should do, and the open issues for what is next.

## Stack

- Flutter 3.50.1 (Dart 3.14), Android and iPhone from one code base (Android is built first)
- Catalog: a JSON file loaded from a configurable URL and cached on the device; a bundled sample in
  `assets/catalog/sample.json`
- Few dependencies on purpose: the app must start in under 1.5 s and stay small (`docs/SPEC.md`, section 3)

## Build and test

You need the Flutter SDK (3.50.1). For Android builds: the Android SDK with a JDK 17 or newer. For iPhone builds: a Mac
with Xcode.

    flutter pub get
    flutter analyze
    flutter test
    flutter run                     # a connected device or an emulator
    flutter build apk --debug

Release size: the target is the arm64 download size under 15 MB, measured with `bundletool` on `flutter build appbundle`
(`docs/SPEC.md`, section 3). `flutter build apk --release --split-per-abi` gives the APK sizes, for information. Start a
release build on a phone before you trust it: R8 can break ML Kit.

The Android application id `dev.example.mukihylly` is a placeholder. Change `applicationId` and `namespace` in
`android/app/build.gradle.kts` before a release; if `namespace` changes, move `MainActivity.kt` to the matching package.

### Release build for Google Play

`tools/release/make_upload_key.sh` creates the upload key outside the repository and writes `android/key.properties`
(gitignored). `tools/release/build_aab.sh [versionName versionCode]` builds the signed bundle with the release
defines. Without `android/key.properties` the release build is signed with the debug key, so contributors can still
build; Google Play rejects such a bundle. The steps for the closed test are in `docs/play/closed-testing.md`; the store
texts and form answers are in `docs/play/`.

Config at build time:

    flutter run --dart-define=CATALOG_URL=https://example.org/catalog.json

Every pull request must pass `flutter analyze`, `flutter test` and `flutter build apk --debug`.

## Removing a picture

On a complaint, the maintainer drops the mug's `image` entry from the catalog and publishes a new catalog (new
`version`, new SHA-256 in `manifest.json`). Phones fetch it on their daily check or from Settings, and the mug then
shows its no-picture state. Then the pack is rebuilt without the file. For a quick stop of all pictures, set
`images_enabled: false` in `manifest.json`. The steps are in `docs/SPEC.md`, section 4, "Removing a picture".

## Contributing

Contributions are welcome: bug reports, catalog corrections, translations and code.

- Open an issue or a pull request on GitHub: <https://github.com/kxzl/mukihylly>.
- The maintainer keeps the source of truth on a private Forgejo server and syncs it to GitHub. Accepted pull requests are
  merged there and appear on GitHub with the next sync.
- Read `AGENTS.md` (rules for automated workers, and good rules for people too) and `docs/SPEC.md` first.

## Privacy

No account, no ads, no analytics. The app sends nothing about you or your collection. Read the full policy (including
what Google's ML Kit component does) in [`docs/privacy.md`](docs/privacy.md).

## Support

The app is free and has no ads or purchases. If you want to help cover the store fees, you can support the project through GitHub Sponsors (the Sponsor button on this repo). Donations are entirely optional and never unlock anything in the app.

## Thank you, sponsors

<!-- sponsors:start -->
Mukihylly is free. Sponsors cover the store fees and the hosting. Thank you!

No sponsors yet. You could be the first.

[Become a sponsor](https://github.com/sponsors/kxzl). Sponsoring unlocks nothing in the app.
<!-- sponsors:end -->

## Licence

The code is licensed under the GNU General Public License v3.0 (`LICENSE`). The licence covers the code only; mug
pictures, Moomin names and artwork belong to their owners and are not covered.
