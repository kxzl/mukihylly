# Mug detail screen

Labels: small
Add `ready` when: issues #1, #2, #4, #8, #11 are merged

## Goal

Tapping a mug opens a detail screen with its name, year, series and one image.

## Context

Files: `lib/ui/screens/mug_detail_screen.dart`, a test in `test/ui/`. Navigate with `Navigator.push` and a short fade or slide transition (under 300 ms, transform and opacity only). Show only the fields that exist: a missing year or series shows nothing, not a blank line, not "null". The image uses the frame widget from issue 9 when it exists; until then show a flat placeholder box of the same size.

## Acceptance criteria

- [ ] Tapping a tile on the catalog screen opens the detail screen for that mug and back returns to the list.
- [ ] A widget test shows a full mug and a mug with only `id` and `name`; the second shows no empty rows and no "null".
- [ ] The page transition is under 300 ms and uses transform or opacity only.
- [ ] All text comes from the strings file. `flutter analyze` and `flutter test` pass.

## Out of scope

Marks, value and duplicates (issue 15), the user's own photo (issue 23), opening the source URL, sharing, editing.
