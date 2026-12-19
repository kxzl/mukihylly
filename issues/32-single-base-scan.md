# Single-base scan: photograph a base, read the name, confirm

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: (none)
Add `ready` when: issues #3, #4, #5, #7, #8, #11, #15, #19, #31 are merged

## Goal

Let the user photograph the base of one mug and get the catalog name prefilled, which the user confirms or edits.

## Context

Read `docs/SPEC.md` (section 4, Single-base scan), `docs/research/base-scan-ocr-spike.md` (the extractor, the failure modes and "What the capture UI should do") and `docs/research/ocr-launch-packaging.md`. This is a shortcut for adding a mug, not a replacement for search. A mug that cannot be read must reach manual search in one tap.

Files: `lib/ui/screens/scan_base_screen.dart`, `lib/ui/widgets/base_circle.dart` (a `CustomPaint` circle guide, theme colours, no image), `lib/ui/screens/scan_result_screen.dart`, `lib/logic/base_text.dart` (boilerplate filter and name extractor), `lib/logic/catalog_snap.dart`, `lib/logic/crop_to_circle.dart`, tests. Reuse the `CameraGateway` from issue 19. No new package.

Flow:

1. An "Add by scanning a base" entry on the catalog screen opens the scan screen: camera preview, a circle with the hint "Fit the base in the circle, name upright", a shutter and a close button. Permission and camera errors behave as in issue 19.
2. Crop the photo to the circle's square at full resolution (isolate, not on the UI thread). Never downscale below about 1500 px across the base.
3. Run the recognizer from issue 31 on the crop. If no usable line comes back, try the crop rotated by 90, 180 and 270 degrees once in the background before showing a failure. Keep the candidate with the best catalog distance.
4. Boilerplate filter: drop a line if its key (casefold, letters and digits only) is within 0.8 similarity of a boilerplate string, or contains one of 6 or more characters. The list is in the spike report (maker line, copyright line, "by" line, country, "dishwasher safe", "microwave safe", "oven to table"). Drop lines with fewer than 3 letters. Prefer mixed-case lines as the name: script names are mixed case and all-caps leftovers are mostly noise. Use an all-caps line only as a low-trust fallback.
5. Catalog snap: find the catalog names within an edit distance of 2 of the candidate (case-insensitive, "&" equals "and", punctuation and spaces ignored). Never rank by OCR confidence. Never auto-accept: always show the result screen.
6. Result screen: an editable name field prefilled with the candidate (or the snapped name), and the matches below it, reusing the list widget from issue 4. Tapping a match opens its detail screen (issue 5), where the owned mark is. Editing the field searches the catalog as in issue 4. Several entries with the same name show as a short list with thumbnail, year and series. If a year line (for example "2025") was read, rank entries from that year first. If only one entry matches, show it first with "Is this it?".
7. Fallback: if nothing is within distance 2, or nothing was read, show the raw text (if any) in the field and the normal search results. If the recognizer throws `TextRecognizerUnavailable`, show "Text scan is not ready, search by name" and the search field. None of these paths crashes.
8. Owned check: when the result screen shows a catalog entry (one match, or the entry the user taps), say whether it is in the collection: "You have this, 2 copies" (copies are 1 plus `duplicates`, SPEC section 6) or "Not in your collection yet". Only an `owned` mark counts. Read the collection store from issues 6, 7 and 15. Never write to it from the scan.
9. Rotate and retry taps on the result screen. The base photo is deleted after the scan and is not saved. The recognized text is not stored.

Tests use the invented names in `assets/catalog/sample.json` and a fake recognizer and fake camera. No real mug names in tests or strings.

## Acceptance criteria

- [ ] `base_text` unit tests: boilerplate lines (including a glued "byXYZ" form) are dropped; a mixed-case line wins over all-caps noise; a short line is dropped; an all-caps line is used only when no mixed-case line exists.
- [ ] `catalog_snap` unit tests: a name with one letter wrong (m read as n) snaps to the right entry; a missing space around "&" snaps; distance 3 does not snap; two entries with the same name both come back, year-ranked when a year is given.
- [ ] Widget tests with the fake recognizer: a good read prefills the field and shows matches; an empty read shows the search fallback; `TextRecognizerUnavailable` shows the not-ready message and search; the user can edit the field and the list updates.
- [ ] A test checks that the crop is square, from the circle area, and keeps full resolution. The rotation retry runs only when the first pass has no usable line, and a test checks that the rotated crop really is rotated (in the spike the rotation changed nothing).
- [ ] Owned check tests with a fake collection: an owned mug with `duplicates` 1 shows "You have this, 2 copies"; an owned mug with none shows "You have this, 1 copy"; a mug with no mark or a wishlist mark shows "Not in your collection yet"; the scan writes nothing to the collection.
- [ ] The camera and recognizer are created only when the scan screen opens, and the camera is disposed on close and on pause. No network, no real camera in tests. All text comes from the strings file.
- [ ] The scan screen says "works for current mugs" in a short note (strings file). `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

The ABC letter picker (issue 33), bulk scan (issue 34), the side photo (issue 35), saving the base photo, recognizing a design by image (issues 29 and 37), a gallery picker.
