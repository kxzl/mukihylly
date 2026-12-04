# Create the Flutter Android app shell

Labels: ready
Add `ready` when: now

## Goal

Add a Flutter app that builds for Android and shows an empty home screen with the app name ("Mukihylly").

## Context

Read `docs/SPEC.md` and `AGENTS.md`. The repo has no Flutter project yet. Target Flutter 3.50.1 (the CI image). Android only for now: no `ios/`, `web/` or desktop folders. iPhone follows later from the same code, so keep the Dart code platform neutral (`docs/SPEC.md`, section 4).

Files: `pubspec.yaml` (name `mukihylly`, SDK constraint for Dart 3, `flutter_lints` as the only dev dependency, an `assets/catalog/` asset entry), `analysis_options.yaml` (include `package:flutter_lints/flutter.yaml`), `lib/main.dart`, `lib/app.dart`, `test/app_test.dart`, and `android/` as `flutter create --platforms android` writes it for Flutter 3.50.1 (Gradle Kotlin DSL, AGP 9.3.1, Gradle 9.5.0, compileSdk 36, minSdk 24).

You cannot add binary files. So: leave out `gradle-wrapper.jar` (Flutter injects it on the first build), leave out `pubspec.lock`, and use a vector drawable `android/app/src/main/res/drawable/ic_launcher.xml` for the launcher icon (`android:icon="@drawable/ic_launcher"`) instead of PNG mipmaps. A plain flat shape is enough.

Performance: `main()` does nothing but `runApp`. No work before the first frame. No packages beyond `flutter_lints`.

## Acceptance criteria

- [ ] `flutter analyze` reports no issues.
- [ ] `flutter test` passes, with a widget test that pumps the app and finds the title text "Mukihylly" and no error.
- [ ] `flutter build apk --debug` succeeds.
- [ ] The home screen is empty apart from an app bar with the placeholder name. The name is one constant, easy to change.
- [ ] The app starts straight into the home screen with no splash delay and no work before `runApp`.
- [ ] The Android application id is a placeholder that the maintainer can change (`dev.example.mukihylly`). The README text in the PR says so.

## Out of scope

Theme, strings file, catalog, data model, navigation. The app name may change later.
