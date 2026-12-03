# Scenery themes: one scene per app session, or locked to one

Labels: blocked
Add `ready` when: issue #26 is merged, and the maintainer has added the first scene images under `assets/scenes/` (art from concept round 3)

## Goal

The app header and splash show a pop-up scenery picture. There are several scenes (for example Sea Rocks, Meadow Day, Snowy Pond, Starry Verandah, Spruce Wood). By default the app picks a scene when it starts and keeps it until the app is restarted. In settings, the user can lock the app to one scene instead.

## Context

Read `docs/SPEC.md` and `AGENTS.md`. The owner chose this in concept round 3 (2026-12-03): keep most designs and let them take turns. The default style is coloured pencil; ink-print scenes are a second set.

You cannot add binary files. The maintainer adds the pictures as pre-rendered WebP files:

- `assets/scenes/<scene-id>/header.webp` (360x220 dp at 2x)
- `assets/scenes/<scene-id>/splash.webp` (360x740 dp at 2x)
- optional layer files `assets/scenes/<scene-id>/layer-<n>.webp` for the pop-up motion

A `assets/scenes/scenes.json` lists the scene ids, titles and the style set (`pencil` or `ink`). An entry may also have `"unlock": "tip"` (offered only to supporters, issue 10) or `"unlock": "treat"` (offered once the everyone-treat has unlocked, issue 27). An entry with no `unlock` is free from the start. Until an unlock rule is merged, a scene with an `unlock` value is never picked and never listed. Scene ids and titles are our own words, with no Moomin names. Write the code so a missing scene folder falls back to a plain flat colour header, and add a test fixture with one tiny scene.

Motion: when a scene first shows, its layers rise like a pop-up book: about 520 ms per layer, 70 ms apart, back to front, a soft overshoot (Cubic(0.22, 1.2, 0.36, 1)) and a 1 to 2 degree tilt that settles. Transform and opacity only. With the system's reduced-motion setting, use a 150 ms fade instead.

Performance: decode only the chosen scene, never all of them. Pick the scene before the first frame from a cheap source (no disk read before `runApp`); the picture may fade in after the first frame. Keep each header under 120 KB and each splash under 320 KB; the whole scene set under 3 MB.

## Acceptance criteria

- [ ] On each cold start the app picks one scene and shows it in the header for the whole session. A new scene appears only after a restart (not on resume from background).
- [ ] The pick avoids showing the same scene twice in a row when there are at least 2 scenes.
- [ ] The settings screen (issue 26) gets a "Scenery" row: "Change each time I open the app" (default) or one named scene. The choice is saved with the other local data.
- [ ] The Scenery row can limit the rotation to one style set (pencil, ink, both). Default: pencil.
- [ ] Pop-up motion as described, with the reduced-motion fade. A widget test checks that reduced motion skips the rise.
- [ ] A scene with an `unlock` value is neither picked at random nor shown as a choice. A test with a fixture scene proves it.
- [ ] A missing or broken scene falls back to the flat colour header without an error.
- [ ] `flutter analyze` clean, `flutter test` passes, `flutter build apk --debug` succeeds.

## Out of scope

Drawing the art (done outside the repo). Unlocking by tip or by use (issues 10 and 27). Downloading scenes from the network. Seasonal or time-of-day selection (a later idea).
