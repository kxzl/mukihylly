# Image pack: download, verify, store, remove

Labels: (none)
Add `ready` when: issues #13, #17, #26 are merged

## Goal

Let the user download the catalog image pack on request, check it, keep it on the device, and remove it again.

## Context

Read `docs/SPEC.md` (sections 4, Catalog images; 6, Manifest and Pack file). The pack is one file with one WebP per mug, made by the maintainer from their own photos (outside this repo). It is not in the APK. It is large, so the app asks first.

Files: `lib/data/image_pack_repository.dart`, `lib/data/image_pack_state.dart`, the "Pictures" row in the settings screen (issue 26), tests. The pack entry comes from the manifest kept by issue 13 (`url`, `sha256`, `bytes`, `version`).

- Settings row "Pictures": states "Not downloaded (6.3 MB)", "Downloading 40%", "Downloaded", "Update available", "Switched off by the catalog" (when `images_enabled` is false: no download or update offered), and an error line. Buttons: Download or Update (asks first, showing the size), Cancel while downloading, Remove (asks first).
- Download to `<documents>/image_pack/pack.tmp` as a stream with a timeout per chunk, computing SHA-256 on the way. On a matching hash and a readable pack header (issue 17), rename to `pack.mkh` and write `pack.json` with the version. On any mismatch or error delete the temp file and keep the old pack. Resume is not needed.
- An update is offered when the manifest `images.version` is higher than the stored one. Nothing downloads without a tap.
- Remove deletes the folder.

## Acceptance criteria

- [ ] A fake client serving a pack with the right hash gives state "Downloaded" and a pack the reader (issue 17) opens.
- [ ] A wrong hash, a cut-off body, an HTTP error and a bad pack header all delete the temp file, keep any old pack and show an error; the app does not crash.
- [ ] Nothing downloads until the user confirms. Cancel stops the download and removes the temp file. Remove deletes the pack and the state goes back to "Not downloaded".
- [ ] A higher manifest `images.version` shows "Update available"; the same version does not. `images_enabled: false` shows the switched-off state and no buttons that download.
- [ ] Progress updates do not rebuild more than the one settings row (widget test). No test opens a socket. No new package beyond `crypto` (issue 13). `flutter analyze` and `flutter test` pass.

## Out of scope

Showing the images in the app (issue 25), building the pack, resume of half-done downloads, download over Wi-Fi only, per-series packs.
