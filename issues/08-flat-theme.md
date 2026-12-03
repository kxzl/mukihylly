# Flat, playful theme

Labels: (none)
Add `ready` when: issue #1 is merged

## Goal

Add one theme file that holds every colour and font setting, flat and playful, and use it on all screens.

## Context

Files: `lib/theme/app_theme.dart`, changes to `lib/app.dart`, a test in `test/theme/`. Own style: a warm off-white background, a few saturated flat colours (for example a teal, a coral, a sunny yellow, a deep blue), rounded shapes, generous spacing. No shadows: `elevation: 0`, no `BoxShadow`, no gradients, no blur. System fonts only. Colours and sizes are named constants; widgets read the theme. No licensed Moomin art or names (`AGENTS.md`).

## Acceptance criteria

- [ ] One file, `lib/theme/app_theme.dart`, holds all colours, text sizes, spacing and radii. No widget outside it hard-codes a colour, font size or font name (a test greps `lib/` for `Color(0x` and `Colors.` outside the theme file).
- [ ] Buttons, cards and app bars use flat colours with no shadows: a test checks `elevation == 0` and no `boxShadow` in the theme data.
- [ ] Contrast of text on background is at least 4.5:1 for the main text colours (a unit test computes it).
- [ ] Performance: the theme adds no package, no font file, no image and no runtime font download. Nothing in it needs an animation or a shadow to look right.
- [ ] The existing screens use the theme. `flutter analyze` and `flutter test` pass.

## Out of scope

Dark mode, custom fonts, icons or illustrations, animations.
