# Mukihylly menu prototype

A clickable HTML scaffold of the main menu, so the owner can see the mug collection and settings screens before the
Flutter app exists. Plain HTML, CSS and JS. No build step, no npm, no CDN.

## Style

The prototype follows `docs/design/style-guide.md`, suggestion A (paper cut-outs), as the design board renders it: the
scene is a fixed diorama (tall sky and middle strips behind the pages, the front strip over the bottom edge), pages
scroll between them, and every piece of interface is a cream paper cut-out from `assets/ui/kit` (cards, planks, name
tags, tabs, chips, buttons, notes, the bottom navigation strip). Icons, doodles and mugs are the pencil SVGs in
`assets/ui`. Day uses the `diorama` block of `scenes.json` and the light kit, night uses `diorama_dark` and the `-dark`
kit files. Settings and its sub screens put the scene under a 40 percent paper wash. Button 1, Card 1, Nav 1, Title 1
and Line 2 are the defaults (the kit files are those pieces). Look and motion tokens are in the `:root` block of
`styles.css`.

What was not done, or looked wrong in practice:

- Nunito and Patrick Hand are named first in the font stacks. `styles.css` points at the git-ignored font files in
  `../design-board/fonts/` (like the board), so they show only where the owner has them. Otherwise the rounded system
  font and Kalam or a cursive fallback show.
- No paper grain: suggestion A on the board does not use `grain.png`.
- Header, tabs and search scroll away with the list (the board frames are static). Tabs are no longer sticky.
- The kit pieces have no CSS fallback. If a kit file fails to load, the piece shows with no paper behind it.
- Page change follows the guide: the old page folds flat toward the bottom (120 ms), then the new pieces pop up. The old
  page is inert, so input is never blocked.
- Pop-up timing: 220 ms per item with a 40 ms step only fits three items inside "300 ms after the fold". The step
  shrinks when more items are on screen (80 ms spread over all of them), so the last item always settles in time.
- The mug detail has the wishlist heart twice (top right, and beside the main button), as on the board. Both do the same.
- Mugs are the kit placeholder in cottage or lavender by series. Not yet owned mugs are the same drawing, paler.
- Settings notes stay light tints in dark mode, with fixed dark ink, as on the board.
- Lighter chrome (owner request): big paper pieces are 88 percent opaque (`--paper-a`), cards are smaller with wider
  gaps, list cards alternate left and right, the title tag is a small label, the search strip is short and the
  navigation is a short floating strip, so much more of the scene shows. The nav kit strip is stretched to 292 dp, so
  its torn edge is squeezed a little. The lists still cover the middle of the scene while a page is full of cards.
- The empty shelf and a few states (no search match, all owned) have no board frame; they use the same pieces.
- About is a plain note on the paper wash. The v1 pocket was dropped.

## Run it

From the repo root:

    python3 -m http.server 8000

Open `http://localhost:8000/prototype/menu/`. It must be served (not opened as a file), because it loads
`mock-catalog.json` and `../../assets/scenes/scenes.json` with `fetch`. On a desktop it shows a 390x844 phone frame.
On a narrow window it fills the screen.

## Files

- `index.html`: the shell.
- `styles.css`: every colour, radius, spacing and duration is a custom property in the one `:root` block. Light and dark
  values sit side by side with `light-dark()`, so there is no second palette block. This mirrors `app_theme.dart`.
  The kit file urls (light and night set) are custom properties too; `app.js` sets `data-mode` on the root.
- `app.js`: `STRINGS` at the top (mirrors `lib/strings.dart`), then config, state, screens and the hash router.
- `mock-catalog.json`: 40 invented mugs in SPEC section 6 schema 1, 5 invented series, years 1991 to 2026, a mix of
  editions, some retired, a few with no year or no `value_hint`. `assets/catalog/sample.json` is untouched.

## Real and stub

Real, and saved in `localStorage` (keys start with `mukihylly.proto.`):

- Collection (marks, value, extra copies, date added), in the SPEC section 6 collection JSON shape. Seeded on first
  load with 13 owned and 5 wishlist mugs.
- Scenery: one random free scene per page load (pencil by default, never the same as last time), a style set
  (pencil, ink, both) or one named scene. Scenes with `unlock` are never picked or listed.
- Theme (light, dark, system), Motion (system, reduced), Opens with (Shelf or Not yet owned), Sort (name, year,
  series), Currency (EUR, NOK, SEK, with fixed rough rates in `CONFIG.rates`).
- Search, the Not yet owned filters, the wishlist heart, the overview numbers (SPEC section 6 rules), the mug detail
  controls, "Reset prototype".

Local photos (Settings, Look): if `../design-board/local-mugs/manifest.json` loads, the menu shows those photos instead
of the drawn mugs, handed out in turn (photo i to catalog mug i mod the number of photos) on the shelf, Not yet owned
and the mug detail. The toggle is saved with the other settings and is on by default. Each photo is decoded once, its
white backdrop is made transparent, and it stands straight on the card over a pencil colour-test scribble (two or
three loose zig-zag strokes in the mug's own tint, no outline), seeded per mug id so it is stable between renders. The folder is git-ignored and never committed. With no manifest the setting is not shown and nothing changes.

Stub (shows a "Coming later" toast or a text-only screen): Check for new mugs, Export, Import, Pictures download,
tips on the Thanks screen, About text. Language only shows English; the other three are disabled. Mug pictures are
the kit's pencil placeholder mugs: there is no image pack. The scene pop-up layer motion and the splash image are
not built. Backup done, Catalog updated and failed texts from the guide's voice table are in `STRINGS.toast` but unused
until those features exist.

## Not decided

1. Not yet owned filters: the task asked for one chip row (All, In shops now, Retired, Seasonal, Limited). Issue 14
   says two groups combined with AND. The prototype uses two groups in one row: availability (pick one) and edition
   (Seasonal, Limited, both can be on). Which do we want?
2. Sort by year is newest first and mugs with no year go last. Sort by series puts mugs with no series last.
3. The value a user types: stored in EUR (the catalog currency) and shown in the chosen currency at the fixed rate.
   Should a typed value instead keep the currency it was typed in?
4. "N of M from the rough guide": M is the owned mugs, not the catalog. The issue text does not say.
5. Wishlist mugs are shown in Not yet owned (per issue 14). Marking a mug owned from there needs the detail
   screen; there is no quick "I own it" action in the list.
6. Where to put a quick way to mark owned on the shelf side (long press? a button on the detail screen only?).
7. Opening the Overview and Settings: now the bottom navigation strip (suggestion A). Was: app bar icons on round paper stickers with
   a white outline so they stay readable on any scene. Check this on the ink scenes and in dark mode.
8. The About text. SPEC section 4 says the real disclaimer names the rights holders. This prototype keeps the
   wording generic. The final text must follow `docs/research/support-reviews-disclosure.md`.
9. Dark mode: settled by the style guide. Dark mode shows the evening version of the scene (`diorama_dark`), not a dim.
10. Mugs with a mark but no `value_hint` and no typed value count as "no value". Should the detail screen nudge the
    user to type one?
11. Settings with two to three options use an inline segmented control in the row. Longer lists (scenes) open a
    sub-screen. Is that the right split?
