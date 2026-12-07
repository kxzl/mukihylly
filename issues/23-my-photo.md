# My photo of a mug: capture, save, show

Labels: (none)
Add `ready` when: issues #5, #7, #19, #21, #22 are merged

## Goal

On the detail screen of an owned mug, let the user take a guided photo of their own mug and see it on the detail screen and the list tile.

## Context

Read `docs/SPEC.md` (section 4, Camera v1; section 6, photos). Files: `lib/data/photo_store.dart`, changes to the detail screen and the tile, a small flow widget in `lib/ui/screens/`, tests.

Flow: an "Add my photo" button on the detail screen of an owned mug opens the capture screen (issues 19, 20), then runs the cutout (issue 21) and the normalized canvas (issue 22) with a short progress state, then shows a preview with "Keep" and "Retake". If the cutout is unavailable or refused by the mask check, show "Retake" and "Use the photo as it is"; the second one centre-crops the photo to a square, scales it to the canvas size and saves it with no cutout and no shadow. Keep saves the PNG as `<documents>/photos/<mug id>.png` (write to a temp file, then rename). A second photo replaces the first. "Remove my photo" deletes the file after a confirm.

Show: the user's photo, when it exists, replaces the catalog image on the detail screen and in the tile through the frame widget from issue 9. Removing it brings the catalog image or the placeholder back. Photos are files, not fields in the collection document (spec, section 6). The original camera file is deleted after saving. A mug set to wishlist or none keeps its photo file but the screen shows the catalog image.

Performance: tiles read a small cached thumbnail size through `ResizeImage`, as in issue 9. File work runs off the UI thread.

## Acceptance criteria

- [ ] With fake capture, segmenter and a temp directory: Keep writes `photos/<id>.png`; Retake writes nothing; the temp and camera files are gone afterwards.
- [ ] Segmenter unavailable and mask refused each lead to the retake or as-it-is choice; the as-it-is path saves a canvas-sized square picture.
- [ ] The detail screen and the tile show the photo when it exists and the catalog image or placeholder when not; removing the photo updates both. Only the changed mug's tile rebuilds.
- [ ] The photo button shows only on owned mugs. All text comes from the strings file.
- [ ] The photos folder is the one the backup (issue 18) reads. No network and no real camera in tests. `flutter analyze` and `flutter test` pass.

## Out of scope

Several photos per mug, a gallery picker, sharing a photo, recognition (issues 29 and 37), cloud upload of any kind.
