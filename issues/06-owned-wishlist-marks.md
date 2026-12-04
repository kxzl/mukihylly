# Owned and wishlist marks on each mug

Labels: (none)
Add `ready` when: issues #1, #2, #4, #5, #8, #11 are merged

## Goal

Let the user set a mug to owned, wishlist or none, and show the state on the list and the detail screen.

## Context

Files: `lib/models/mark.dart` (an enum `MugMark { owned, wishlist }`, none is `null`), `lib/models/collection_entry.dart` (an immutable `CollectionEntry` with one field for now, `mark`; issue 15 adds value, duplicates and date added), `lib/data/marks_store.dart` (an in-memory `ChangeNotifier` or `ValueNotifier<Map<String, CollectionEntry>>`; persistence comes in issue 7), the UI changes in the tile and detail screen, tests. On the detail screen: a segmented control or two toggle buttons (owned, wishlist) where tapping the active one clears it. On the list: a small flat icon or colour chip per state.

Performance: a change to one mug's mark must rebuild only that tile (use a `ValueListenable` per mug id or a `select`-style listener), not the whole list.

## Acceptance criteria

- [ ] A mug can be set to owned, to wishlist, or cleared. Owned and wishlist are exclusive.
- [ ] The state shows on the list tile and on the detail screen, and both stay in step.
- [ ] A widget test counts tile builds: changing one mark rebuilds one tile, not all of them.
- [ ] Unit tests cover the store: set, change, clear, and the listener fires once per change.
- [ ] Labels come from the strings file. `flutter analyze` and `flutter test` pass.

## Out of scope

Saving to disk (issue 7), counts, totals or statistics (issue 16), value, duplicates and date added (issue 15), filtering by mark.
