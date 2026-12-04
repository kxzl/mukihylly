# English text in one place

Labels: small
Add `ready` when: issue #1 is merged

## Goal

Move every user-visible text into one strings file. No text is hard-coded in widgets.

## Context

Files: `lib/strings.dart` (a class `Strings` with `static const` strings and small functions for texts with numbers), changes in every widget that shows text, a test in `test/strings_test.dart`. English only. No sentence built from pieces; a count ("12 mugs") goes through one function. No localisation package yet: a later issue can swap the class for generated localisations.

## Acceptance criteria

- [ ] Every user-visible string in `lib/` is read from `Strings`. A test scans `lib/` (excluding `lib/strings.dart`) for string literals passed to `Text(` and fails on any.
- [ ] The app name placeholder lives in `Strings` too.
- [ ] Existing widget tests still pass and now refer to `Strings` instead of literals.
- [ ] No new package; no runtime cost: all strings are `const`. `flutter analyze` and `flutter test` pass.

## Out of scope

Translations, plural rules for other languages, a localisation package.
