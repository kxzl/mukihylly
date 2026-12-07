# Settings screen

Labels: (none)
Add `ready` when: issues #1, #8, #11 are merged

## Goal

Add one small, cute settings screen that other features add their rows to.

## Context

Read `docs/SPEC.md` (section 4, Settings). Files: `lib/ui/screens/settings_screen.dart`, `lib/ui/widgets/settings_row.dart`, `lib/ui/settings_registry.dart`, tests. Reach it from an icon in the home app bar.

The screen is the note pad from `docs/design/style-guide.md` section 11: one pinned sticky note per group, in these groups: Look (Scenery, issue 12), Catalog, Backup (issues 18), Pictures (issue 24), Thanks (the support screen, issue 10), About (issue 28). Each row has a pencil-line icon from the style guide (a vector path, no image asset), a short friendly title and a one-line state. This issue builds the screen, the row widget and the registry (a list of row builders per group, so each feature issue adds its row without touching the others), and one row of its own: "Catalog", which shows how many mugs the catalog has and its `updated` date (read-only; issue 13 adds the refresh button). A group with no rows is not shown. Rows for features that are not merged yet do not exist. No row does work until tapped, and the screen does no I/O in `build`.

Keep it quick and light: no animation beyond the page transition from issue 5, no shadows, no images.

## Acceptance criteria

- [ ] The screen opens from the home app bar and goes back. It shows the Catalog row with the mug count and date from the loaded catalog (inline JSON in the test).
- [ ] A test registers a fake row in two groups and finds it; an empty group shows no header.
- [ ] Row text comes from the strings file; colours, radii and spacing come from the theme (the existing theme tests still pass).
- [ ] The screen opens in under one frame of build work on the test machine for 10 rows (say how you checked). `flutter analyze` and `flutter test` pass.

## Out of scope

The feature rows themselves (issues 10, 12, 13, 18, 24, 28), dark mode, language choice, accounts.
