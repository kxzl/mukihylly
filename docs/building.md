# Release builds and app size

The first steps (Flutter, tests, a debug build) are in the [README](../README.md#build-and-test).

## Size

Release size: the target is the arm64 download size under 15 MB, measured with `bundletool` on `flutter build appbundle`
(`docs/SPEC.md`, section 3). `flutter build apk --release --split-per-abi` gives the APK sizes, for information. Start a
release build on a phone before you trust it: R8 can break ML Kit.

## Release build for Google Play

`tools/release/make_upload_key.sh` creates the upload key outside the repository and writes `android/key.properties`
(gitignored). `tools/release/build_aab.sh [versionName versionCode]` builds the signed bundle with the release
defines. Without `android/key.properties` the release build is signed with the debug key, so contributors can still
build; Google Play rejects such a bundle. The steps for the closed test are in `docs/play/closed-testing.md`; the store
texts and form answers are in `docs/play/`. A new version goes out with one command: `docs/release.md`.
