# Not-yet-owned view with filters

Labels: (none)
Add `ready` when: issues #2, #4, #6, #8, #11 are merged

## Goal

Add a view of all mugs ever made that the user does not own, with filters for "in shops now", "retired" and "seasonal or limited".

## Context

Files: `lib/ui/screens/not_owned_screen.dart`, `lib/logic/mug_filters.dart` (pure functions), tests. Reuse the list and tile from issue 4 (it takes the mugs to show as an input) and the name search. "Not yet owned" means the mug has no `owned` mark; a wishlist mug is still shown, with its wishlist chip. Reach it from the home screen (a tab, a segmented switch or an app bar action; pick the one with the fewest taps and say why in the PR).

Filters, as two small groups of chips that combine with AND: availability (All, In shops now, Retired) and edition (a toggle "Seasonal or limited"). Use the `inShops` and `isSeasonalOrLimited` getters from issue 2. The name search still works on top. The shown count ("37 mugs") comes from one `Strings` function.

Performance: filter in memory, on the already loaded list, without a rebuild of the whole screen state more than once per tap or key press.

## Acceptance criteria

- [ ] The view lists every catalog mug that is not marked owned, and nothing marked owned.
- [ ] Each filter works alone and in combination, tested on inline JSON with regular, seasonal and limited mugs, some retired and some not. A mug with no `retired` counts as in shops now.
- [ ] A mug that becomes owned disappears from the view at once; clearing the mark brings it back.
- [ ] Search and filters together give the right list; an empty result shows the short message from the strings file.
- [ ] Pure filter functions have unit tests. A widget test checks the chips. 500 generated mugs build only the visible tiles.
- [ ] All text comes from the strings file. `flutter analyze` and `flutter test` pass.

## Out of scope

Sorting, filtering by series or year, a "what to buy next" suggestion, prices.
