# Catalog images from the pack, with the kill switch

Labels: (none)
Add `ready` when: issues #4, #5, #9, #13, #24 are merged

## Goal

Show the catalog pictures from the downloaded image pack in the list and on the detail screen, and hide them all at once when the manifest kill switch is on.

## Context

Read `docs/SPEC.md` (section 4, Catalog images; section 6, `image` and `images_enabled`). Risk in one sentence: the mug prints are third-party art, so a rights holder can ask for a takedown, and the kill switch lets the maintainer hide every image without an app update.

Files: `lib/data/pack_image_provider.dart` (an `ImageProvider` that reads one entry by name from the open pack, issue 17), `lib/data/catalog_images.dart` (decides the source for a mug), changes to the tile and detail screen where they pass an image to `MugImage` (issue 9), tests.

Order for one mug: the user's own photo, if the photo feature is there (issue 23); else the pack entry named by the mug's `image`, if the pack is downloaded and `images_enabled` is not false; else `null` (the placeholder). The kill switch hides catalog images only, never the user's own photos. The flag comes from the cached manifest (issue 13), so it holds with no network and after a restart. When the flag turns true again, images return with no new download.

Performance: open the pack once, keep the reader, read entries lazily. Thumbnails decode at display size through `MugImage`. The pack provider reads off the UI thread. No image is read for tiles that are not built.

## Acceptance criteria

- [ ] With a fake pack in a temp directory, a tile and the detail screen show the entry named by the mug's `image`; a mug with no `image` or a name not in the pack shows the placeholder.
- [ ] With `images_enabled: false` in the stored manifest, no catalog image is read from the pack (a counting reader proves it) and every mug shows the placeholder; own photos still show.
- [ ] With no pack downloaded, every mug shows the placeholder and nothing tries the network.
- [ ] A corrupt pack or a failed entry read shows the placeholder, not an error.
- [ ] A test builds 500 generated mugs and checks that pack reads happen only for the visible tiles. `flutter analyze` and `flutter test` pass.

## Out of scope

Downloading or removing the pack (issue 24), the settings row, building the pack, user photos (issue 23), zoom.
