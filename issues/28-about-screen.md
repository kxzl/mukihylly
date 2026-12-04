# About screen

Labels: (none)
Add `ready` when: issues #8, #11, #26 are merged

## Goal

Add an About screen that says plainly what the app is: an unofficial, non-profit fan project built with AI coding agents, with links to the source and the licence.

## Context

Read `docs/SPEC.md` (section 4, About) and the draft text in `docs/research/support-reviews-disclosure.md` (section 3, "Suggested About screen text"). Files: `lib/ui/screens/about_screen.dart`, the About row in the settings screen (issue 26), `lib/config.dart` (`sourceUrl`, `licenceUrl` and `correctionsUrl` as constants, overridable with `--dart-define`; a link with an empty URL is hidden), strings, tests. Use `url_launcher` with `LaunchMode.externalApplication` for links (one new dependency; add the `https` `<queries>` entry to the Android manifest) and `package_info_plus` for the version (one new dependency, give a one-line reason for each in the PR). Inject the launcher behind a small function type so tests launch nothing.

Content, in this order, all in `Strings`: the title; the unofficial fan and non-profit paragraph; the disclaimer paragraph (not affiliated with, endorsed by or sponsored by Arabia, Fiskars, Moomin Characters or any other rights holder; trademarks belong to their owners; used only to describe the mugs collectors own); the AI note ("built and maintained with the help of AI coding tools, with a human owner who reviews and decides"); the privacy line ("Your collection and photos stay on your phone. There is no account and no tracking by this app."); the support line ("Support is optional and never unlocks features, only a small extra scene"); the source line; then the rows: version, source code, licence, "Report a wrong or missing mug" (the catalog correction template). Use the draft wording, tidied. If the catalog images come from a pack, add "Pictures are photos of real mugs taken by the maintainer."

**Rights-holder names:** the disclaimer is the one text outside catalog data that may name Arabia, Fiskars and Moomin Characters, because that is what a disclaimer must do (SPEC section 4, About). `AGENTS.md` allows real names in catalog data only, so keep these names in this one disclaimer string in `lib/strings.dart` and nowhere else in `lib/`, and say so in the PR. The app name, icon, class names, theme names and all other strings stay free of them.

"No tracking" must be true. Before it ships, check it against the dependencies in `pubspec.yaml` (the store billing and review APIs are the store's, not ours); say in the PR what you checked.

## Acceptance criteria

- [ ] The screen shows all the paragraphs above and the four rows; a widget test finds the disclaimer, the AI note and the privacy line from `Strings`.
- [ ] A link with a URL calls the fake launcher with that exact URL in external-browser mode; an empty URL hides its row. No test launches a real browser.
- [ ] The version row shows the version from the package (fake in the test).
- [ ] A test greps `lib/` and finds the rights-holder names in the one disclaimer string only, and no Moomin word in the app name, class names or other strings.
- [ ] The text matches the SPEC: unofficial, non-profit, AI-built, not affiliated. `flutter analyze` and `flutter test` pass; the Android manifest still builds (`flutter build apk --debug`).

## Out of scope

Choosing the licence (the link points at the repository's licence file), a privacy policy page, a "Rate the app" row, translations, the support screen (issue 10).
