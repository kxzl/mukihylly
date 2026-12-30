# AGENTS.md: rules for automated workers on this repo

You are working on Mukihylly, a small Flutter app for Android and iPhone. Read `docs/SPEC.md` first. Do the issue you were given and
nothing else. Small, focused pull requests.

## Before you open a pull request

Run both after your last rebase, and fix what fails. Never delete, skip or weaken a test to make it pass.
Before the pull request, also run `flutter build apk --debug`, and put the test count and the build result in the pull request text.

    flutter analyze
    flutter test

If you touch `android/` (manifest, `res/xml`, Gradle), also run `flutter build apk --release`: it runs Android lint, which debug builds and CI skip.

CI also runs `flutter build apk --debug`. If you add a dependency or touch `android/`, make sure it still builds.
Your environment may not reach pub.dev: if `flutter pub get` fails for lack of network, say so in the pull request
text, and do not hand-edit `pubspec.lock`.

**If you are the moneypenny worker** (no network, no Android SDK): skip every `flutter build` step above and run only the test
files for your change, plus `test/a11y`, `test/ui/long_labels_test.dart` and `test/ui/ui_scale_test.dart`, which open every
screen; CI runs them all. Say in your final answer that no APK was built. An issue that needs a new package, an
APK build, a real phone or a change under `tools/` is not for you: change nothing and say so. GitHub's `check.yml` builds the APK
and runs the Python tests when main is pushed there, except those in `tools/recognition`.

## Hard rules

- **No licensed Moomin art and no Moomin names in the app.** No Moomin characters, no Moomin words in the app name,
  strings, asset names, icon, theme names or class names. The look is our own flat, playful style. The spec may say
  who the app is for; the app itself may not use their art or names. **One carve-out, decided by the owner on
  2026-12-03:** catalog data may use the real mug names (mug names in catalog entries, ids and image file names in the
  catalog and image pack, and the display of those names in the app). The app name, icon, store title, UI chrome
  (strings, labels, screens), theme and scene names, class names and test fixtures stay free of Moomin names. Tests use
  the invented names in `assets/catalog/sample.json`. **Second carve-out, decided by the owner on 2026-12-08:** the
  rights disclaimer on the About screen (`Strings.aboutRights`) may name the rights holder "Moomin Characters Oy",
  say that Moomin is its trademark, and name Arabia/Fiskars as not affiliated. No other UI text may. **Third
  carve-out, decided by the owner on 2026-12-19:** the downloaded catalog image pack may contain real mug pictures
  (which show Moomin art); the owner accepts the takedown risk. Pictures are removed at once on request (SPEC,
  "Removing a picture"). Bundled assets and UI chrome stay free of Moomin art.
- **No network in tests.** Inject a fake `http.Client` (`MockClient`) or a fake data source. Tests read the bundled
  `assets/catalog/sample.json` or inline JSON. A test that opens a socket is a bug.
- **No secrets, keys, tokens or personal data** in the repo. The catalog URL is a config value.
- Do not edit `AGENTS.md`, `LICENSE`, `.github/`, `.forgejo/` or `ci/`, unless the issue names the file.
- Do not add binary files (images, fonts, jars). If an issue needs an image, use a vector drawable, a `CustomPainter`
  or an inline SVG-like path, or say in the pull request that an image is needed.
  Maintainer-approved binaries live under `assets/scenes`, `assets/ui` and `assets/fonts` (the two fonts, see Theme
  rules); agents add new ones only on owner instruction.
  **Owner instruction of 2026-12-09 (decision D5):** agents may regenerate the scene strips with a die-cut paper edge
  and add shadow masks under `assets/scenes`, by script (`tools/pencil/popup_edges.py`), within the scene budgets.
- Do not choose a licence.

## Performance rules (the app must be very fast, responsive and light)

These come from section 3 of `docs/SPEC.md`. A pull request that breaks one of them is rejected.

- No heavy packages. Prefer the Flutter SDK and `dart:` libraries. A new dependency needs a one-line reason in the
  pull request, must be small and well maintained, and must not pull in a large tree (no Firebase, no ORMs, no
  animation frameworks, no `google_fonts` at runtime).
- Long lists use `ListView.builder`, `SliverList` or `SliverGrid` with a builder. Never build 500 children eagerly
  (`ListView(children: [...])` or `Column` with `map`).
- Images shown as thumbnails set `cacheWidth` or `cacheHeight` (or use `ResizeImage`) to the size they are drawn at,
  times the device pixel ratio. Never decode a full-size image for a small box.
- Use `const` constructors and `const` widgets wherever possible. Keep `build` methods cheap. Split big widgets so a
  change rebuilds only a small part. Do not rebuild the whole list when one mark changes.
- Parse the catalog JSON off the UI thread with `compute` (or `Isolate.run`). Do no file, network or heavy loop work
  in `build`, `initState` (synchronously), or gesture callbacks.
- Animations only in response to a user action, timed per `docs/design/style-guide.md` section 10 (never blocking input;
  page turn under 300 ms, its pop-up settles within 300 ms after), on transform and opacity only (`FadeTransition`,
  `SlideTransition`, `ScaleTransition`, `AnimatedOpacity`). No layout animations, no blur (`BackdropFilter`), no
  blurred shadows, no looping animations, no `Opacity` widget around a large subtree that changes every frame.
- Avoid `saveLayer` triggers: `Opacity` on big subtrees, `ClipRRect` with `antiAlias` on scrolling content,
  `ShaderMask`. Use flat colours and solid borders.
- Search filters in memory and must stay responsive with 500 mugs. Do not rebuild or re-sort on every frame.
- Measure when in doubt: describe in the pull request how you checked (profile build, performance overlay, or a
  test that counts builds).

## Flutter and Dart conventions

- Dart 3, null safety, `flutter_lints` (the default `analysis_options.yaml`). `flutter analyze` must report no issues.
- Layout: `lib/main.dart` (start-up only), `lib/app.dart`, `lib/config.dart`, `lib/models/`, `lib/logic/` (pure functions),
  `lib/data/` (catalog loading, cache, storage), `lib/ui/` (screens in `lib/ui/screens/`, shared widgets in `lib/ui/widgets/`), `lib/theme/`,
  `lib/l10n/` or `lib/strings.dart` (see below). Tests mirror `lib/` under `test/`.
- State: the simplest thing that works (`ValueNotifier`, `ChangeNotifier` with `ListenableBuilder`, or `InheritedNotifier`).
  No state-management package unless an issue asks for one.
- Storage of marks: the lightest option that survives restarts (`shared_preferences`, or a small JSON file). No
  database package.
- HTTP: `package:http`. Always set a timeout. Handle failure with a result type or an exception caught at the edge:
  a bad or missing catalog shows an error message, never a crash.
- Models are immutable, have `fromJson` / `toJson`, and ignore unknown JSON fields. A missing optional field is
  `null`, and the UI shows nothing for it (no blank line, no "null").
- Every screen and widget gets at least one widget or unit test. Keep tests fast and independent.
- Public classes and functions that are not obvious get a one-line doc comment. No commented-out code.

## Theme rules

- One theme file, `lib/theme/app_theme.dart`, holds every colour, font size, spacing and radius as named constants or
  `ThemeData`. Widgets read the theme (`Theme.of(context)`); they do not hard-code colours, sizes or font names.
- Follow `docs/design/style-guide.md` (pop-up book, paper, sticker outlines, Cottage palette, pencil-line icons).
- Flat style: solid fills, no gradients, no blur, `elevation: 0`. Rounded corners are fine. Playful through colour,
  shape and spacing.
- Shadows: flat hard-edged shadow shapes are allowed (painted paths or baked masks, one fixed ink alpha, owner decision
  D4 of 2026-12-09). Never blur, never `BoxShadow`.
- Fonts: Patrick Hand and Nunito (OFL) are bundled in `assets/fonts` by owner decision 2026-12-09; no other font files.

## Easy to use first

Older people are the first users. These rules hold for every screen.

1. Everything works with a single tap on something visible. Swipe, drag and press-and-hold are extras, never the only way.
2. Every icon that does something has a word beside or under it, as Back, Settings and the tabs do. Plus and minus next to a number are the exception.
3. A button says what it does, with a verb ("I have this mug"). A state is a sentence ("You have this mug"), never a button.
4. Nothing the user made is lost without a visible Undo that waits at least 10 s, or until they leave the page.
5. No dead ends: an empty, failed or "not found" page says why and has a button that helps.
6. If something is missing (what the camera needs, pictures, a permission), say so where it is needed and offer it there.
7. New text is 16 or more. Targets are 56 dp for main actions and 48 dp for the rest, 8 dp apart. Contrast is 4.5:1 for text and 3:1 for lines you must see.
8. Colour, position or movement never carries a meaning alone. Add a word or a tick.
9. The main content is on the first screen at 360 dp and Extra large, in all four languages. No slip or note may cover it or a button.
10. Decoration never looks like a control, and controls always look alike. Use plain words: no "export", "import", "data" or book terms.

Word list (use these names, and their translations, everywhere): **My mugs** (the mugs you own), **Missing** (the mugs you do not
have), **Overview**, **Find a mug** (the search over all mugs), **the camera** (never "scanner" or "scanning"), **a copy** (a saved
backup, not "export"; on a mug, one more of the same).

## Strings rules

- All user-visible text lives in `lib/strings.dart`. No string literals in widgets, except non-user-facing keys and
  test text.
- Add each text as `static String get name => _t('name', 'English text');`, with the key equal to the getter name.
  Never use `static const` for a text. A getter is not `const`, so a widget that reads one cannot be `const` either.
- Translations live in `lib/l10n/strings_nb.dart`, `strings_fi.dart` and `strings_sv.dart`, keyed by the same name.
  A missing key shows English. Run `dart run tools/l10n_strings.dart --check` before a pull request.
- No sentence built from pieces: plural and number formats go through a function, not string concatenation.

## What a good pull request looks like

- Title: the issue title. Body: what changed, how you tested it, and any performance check.
- Only the files the issue needs. No reformatting of untouched files. No unrelated refactors.
- The acceptance criteria of the issue, all met, each backed by a test where a test is possible.
