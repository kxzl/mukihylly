# App icon

Bold ink-outlined mug with a hand-lettered "m" on pencil-hatched lamp-yellow paper (owner pick D, 2026-12-20).
Original art only: no Moomin characters or marks.

Regenerate everything: `python3 tools/app-icon/build_icons.py` (macOS, Google Chrome and `sips`).

- `src/`: SVG sources on the 108 dp adaptive canvas. Key art sits inside the 66 dp safe circle.
  `background.svg`, `foreground.svg`, `monochrome.svg` (flat mug, "m" cut out, for Android 13 themed icons),
  `ios-1024.svg` (opaque square, the 72 dp visible window).
- Android: `mipmap-*/ic_launcher_{background,foreground,monochrome}.png` (108 dp at each density),
  `mipmap-anydpi-v26/ic_launcher{,_round}.xml`, legacy `ic_launcher.png` and `ic_launcher_round.png`.
- iOS: `AppIcon.appiconset/Icon-1024.png`, single size, no alpha.
- Play Store 512 px: the repo keeps none. Render `src/ios-1024.svg` at 512 if a listing needs it.
