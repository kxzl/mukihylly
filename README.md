# Mukihylly

A free app for collectors of Arabia character mugs. Browse a catalog, mark each mug as owned or on the wishlist. No
mug limit, no account, everything stored on your phone. For Android and iPhone, built with Flutter. Fast, light and flat.

This is an unofficial fan app. It is not affiliated with, authorised by or endorsed by Moomin Characters, Arabia or
Fiskars. Moomin, Arabia and related names, characters and artwork belong to their owners. The app is free, has no ads and
makes no money. Mug pictures belong to their rights holders and are shown only to help collectors identify mugs. If you
hold rights to a picture and want it removed, open an issue and it goes.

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

Config at build time:

    flutter run --dart-define=CATALOG_URL=https://example.org/catalog.json

Every pull request must pass `flutter analyze`, `flutter test` and `flutter build apk --debug`.

## Contributing

Contributions are welcome: bug reports, catalog corrections, translations and code.

- Open an issue or a pull request on GitHub: <https://github.com/kxzl/mukihylly>.
- The maintainer keeps the source of truth on a private Forgejo server and syncs it to GitHub. Accepted pull requests are
  merged there and appear on GitHub with the next sync.
- Read `AGENTS.md` (rules for automated workers, and good rules for people too) and `docs/SPEC.md` first.

## Licence

The code is licensed under the GNU General Public License v3.0 (`LICENSE`). The licence covers the code only; mug
pictures, Moomin names and artwork belong to their owners and are not covered.
