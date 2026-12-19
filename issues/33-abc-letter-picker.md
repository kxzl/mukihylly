# ABC Collection letter picker

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: (none)
Add `ready` when: issue #32 is merged

## Goal

When a scanned base says "ABC COLLECTION", let the user pick the letter, because the letter is a drawn glyph that text recognition cannot read.

## Context

Read `docs/research/ocr-launch-packaging.md` ("What the real-photo test changes") and `docs/SPEC.md` (section 4, Single-base scan, ABC Collection). In the real 14-base photo two mugs read "ABC COLLECTION" and no letter.

Files: `lib/logic/abc_detect.dart`, `lib/ui/widgets/letter_picker.dart`, a small change to `scan_result_screen.dart`, strings, tests. If the catalog has no ABC entries, the picker maps letters to catalog entries by a name pattern kept in one named constant (for example a name that ends with the letter). Ask the owner in the PR if the catalog's naming for these mugs is not clear.

Detection: after the boilerplate filter (issue 32), a line within 0.8 similarity of "ABC COLLECTION" triggers the picker. The result screen shows a grid of A to Z (a `SliverGrid` with a builder, big touch targets, theme colours). Tapping a letter filters the matches to that letter's entry or entries and shows them in the same list as issue 32. The picker can be closed to go back to the normal result.

## Acceptance criteria

- [ ] Unit test: "ABC COLLECTION" and a one-letter misread trigger detection; unrelated lines do not.
- [ ] Widget test with a fake recognizer: the picker shows 26 letters, tapping one shows the matching sample entry, and closing it returns to the normal result.
- [ ] With no matching catalog entry for a letter, the screen shows the search fallback, not an error.
- [ ] No new package. All text from the strings file. `flutter analyze` and `flutter test` pass.

## Out of scope

Recognizing the glyph by image, bulk scan (issue 34), any other collection with a drawn letter or symbol.
