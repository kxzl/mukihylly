# Mukihylly

A free app for collectors of Arabia character mugs. Browse a catalog, mark each mug as owned or on the wishlist. No
mug limit, no account, everything stored on your phone. For Android and iPhone, built with Flutter. Fast, light and flat.

This is a fan project. It is not affiliated with or endorsed by Arabia or Moomin Characters. It uses no licensed Moomin
art and no Moomin names in the app itself.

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

Read `AGENTS.md` (rules for automated workers, and good rules for people too) and `docs/SPEC.md`.

## Licence

Not chosen yet. See `LICENSE`.
