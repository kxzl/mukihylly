# Collection fields: estimated value, duplicates, date added

Labels: (none)
Add `ready` when: issues #2, #5, #7, #11 are merged

## Goal

For every owned mug, let the user note an estimated value and a duplicates count, and record the date added automatically.

## Context

Read `docs/SPEC.md`, section 6 (Collection). Builds on `CollectionEntry` (issue 6) and the stored document (issue 7).

Files: changes to `lib/models/collection_entry.dart` (add `value` as a nullable number, `duplicates` as an int that is 0 by default, `added` as a date), `lib/data/marks_store.dart` and its persistence, the owned section of the detail screen, tests.

- `added` is set by the app when a mug gets a mark, and set again when the mark changes (wishlist to owned). It is never typed. Editing value or duplicates does not change it. Store it as an ISO date (`2026-12-03`), from an injectable clock.
- `value`: a number field on the detail screen, shown for owned mugs only. Empty means "use the catalog range". Show the catalog `value_hint` under the field as "Rough guide: 20 to 40 EUR" when it exists. Reject negative or non-numeric input.
- `duplicates`: a small stepper (minus, number, plus) on the detail screen, 0 to 99, for owned mugs only. A mug set back to wishlist or none keeps its value and duplicates in the stored entry, but the screen hides them.
- Show the date added on the detail screen as plain text.

Performance: changing one field rebuilds only that mug's detail widgets and tile. Writes go through the debounce from issue 7. Old stored data with only `mark` still loads: the missing fields read as empty, 0 and unknown date.

## Acceptance criteria

- [ ] Owned mug: value, duplicates and date added show and can be edited; none of them show for a wishlist mug or one with no mark.
- [ ] `added` is set on the first mark and on a mark change, not on edits of value or duplicates (fake clock).
- [ ] Values and duplicates survive a restart (test with the in-memory storage); a stored document with only `mark` loads without error; unknown fields are kept.
- [ ] Bad input (negative, text, more than 99 duplicates) is refused with a short message from the strings file and nothing is stored.
- [ ] The catalog range hint shows when `value_hint` exists and nothing shows when it does not.
- [ ] A widget test counts rebuilds: editing one mug's value does not rebuild other tiles. `flutter analyze` and `flutter test` pass.

## Out of scope

Totals and counts (issue 16), a currency setting (the hint's currency is shown as is), price history, backup (issue 18), the user's photo (issue 23).
