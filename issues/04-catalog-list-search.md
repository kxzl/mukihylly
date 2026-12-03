# Catalog list screen with name search

Labels: (none)
Add `ready` when: issues #1, #2, #3, #8, #11 are merged

## Goal

Show the catalog as a scrolling list with a search box that filters by name.

## Context

Files: `lib/ui/screens/catalog_screen.dart`, `lib/ui/widgets/mug_tile.dart`, tests in `test/ui/`. The list shows name, and year and series when present. Use `ListView.builder` (or a sliver builder) with a fixed `itemExtent` or `prototypeItem`. The search box filters in memory by name, case-insensitive, and updates on every key press. Use theme and strings from issues 8 and 11, and the catalog from issue 3. Make the list widget take the mugs to show as an input, so the not-yet-owned view (issue 14) can reuse it with a filtered list. An empty result shows a short message from the strings file.

## Acceptance criteria

- [ ] Typing in the search box filters the list; clearing it shows all mugs.
- [ ] A widget test with the 12 sample mugs checks filtering and the empty-result message.
- [ ] Performance: a test builds a list of 500 generated mugs and checks that only the visible tiles are built (builder count is far below 500), and search over 500 mugs does not rebuild the whole screen state more than once per key press.
- [ ] The list uses a builder and `itemExtent` or `prototypeItem`; there is no `ListView(children: [...])` over mugs.
- [ ] Tile widgets use `const` where possible and have a stable `ValueKey(mug.id)`.
- [ ] Thumbnails are not part of this issue. `flutter analyze` and `flutter test` pass.

## Out of scope

Mug detail screen, marks, images, sorting, filters other than name (issue 14 adds the not-yet-owned view and its filters).
