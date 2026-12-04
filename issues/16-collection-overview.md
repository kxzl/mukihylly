# Collection overview: total value and counts

Labels: (none)
Add `ready` when: issues #4, #15 are merged

## Goal

Show one small overview screen with the total estimated value and the counts of the collection.

## Context

Read `docs/SPEC.md`, section 6 (Collection, total estimated value). Files: `lib/logic/collection_summary.dart` (a pure function from the catalog and the collection entries to a summary), `lib/ui/screens/overview_screen.dart`, tests. Reach it from an icon in the home app bar.

The summary has: owned mugs, copies in total (owned plus duplicates), wishlist mugs, mugs not yet owned, total mugs in the catalog, and the total estimated value. The value per copy is the user's `value`, or else the middle of the catalog `value_hint`, or else nothing. Total = sum of value per copy times (1 + duplicates), over owned mugs. The screen says "about" with the total, shows how many mugs used the catalog range ("12 of 40 from the rough guide") and how many have no value at all. Entries for ids that are not in the catalog count as owned or wishlist but add no catalog value. One currency: the one in the catalog hints (EUR in v1); if hints in the catalog disagree on currency, ignore the hints that differ and say so in a code comment.

Keep it flat and playful: big numbers, short labels, theme colours, no charts.

Performance: compute the summary once per change in the collection, off the build method; 500 mugs must not cause a visible delay.

## Acceptance criteria

- [ ] Unit tests on inline data: no entries; owned mugs with user values; owned mugs falling back to the hint; a mug with neither; duplicates multiplying the value; wishlist mugs adding no value; an entry for an unknown id.
- [ ] The screen shows all six numbers and the "from the rough guide" and "no value" counts. Changing a mark or a value updates it.
- [ ] A test with 500 generated mugs finishes the summary in well under one frame budget on the test machine (say how you measured).
- [ ] All text, including number and plural formats, comes from the strings file. `flutter analyze` and `flutter test` pass.

## Out of scope

Charts, value over time, a currency setting, sharing the summary, sorting the collection.
