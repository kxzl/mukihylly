# Keep the scene still when the Home tab switches

Labels: later
Add `ready` when: the owner asks. It needs the scene diorama (PR #89) merged.

## Goal

Switching between Shelf and Not yet owned should turn the page content, not the scene. The sky and the strips stay where they are while the list changes in front of them.

## Context

Read `docs/design/style-guide.md` (section 10, motion) and `lib/ui/routes.dart`. The diorama (PR #89) draws the scene of the session behind Home. Today each Home page is a route: `AppRoutes.switchHome` calls `pushReplacementNamed`, and `PageTurnRoute` turns the whole page. `HomeScreen` builds its own `SceneScrollHost`, so the scene sits inside the route and turns with it. On a tab switch the sky and the strips flip along with the list and reset their scroll slide, which looks like the whole world changed.

Found in the review of PR #89, left out on purpose to keep that PR small.

Files: `lib/ui/screens/home_screen.dart`, `lib/ui/scene/scene_scroll_host.dart`, `lib/ui/scene/scene_backdrop.dart`, `lib/app.dart` (or wherever the `Navigator` is built), `lib/ui/motion/page_turn.dart`.

Suggested approach: lift the backdrop above the `Navigator`, so it is built once for the app and stays under every route. Home and the other pages are see-through where the scene should show; pages that want plain paper (Settings, Overview, Mug detail) keep an opaque paper background. The scroll offset reaches the backdrop through a `ValueNotifier` that the Home list writes and that is reset when Home is not the top route. Another route is to keep one Home route and swap only its body with a page turn. Choose the one with the smaller change and say why in the PR.

## Acceptance criteria

- [ ] On a tab switch the sky and the strips do not move or flip; only the list content turns.
- [ ] Opening Settings, Overview or a mug and coming back leaves the scene as it was, in light and in dark.
- [ ] Pages without a scene (Settings, Overview, Mug detail, About, Thanks) still show opaque paper, and the mug flight still works.
- [ ] The scroll slide of the middle strips still works on Shelf and on Not yet owned, and Reduced motion keeps every layer still.
- [ ] A mark still rebuilds no scene picture (test); no `Opacity`, no `saveLayer`, no blur.
- [ ] `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

New scenes, changes to the scene art or to `scenes.json`, the pencil restyle of the list rows, a scene on other screens.
