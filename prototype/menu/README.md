# Mukihylly menu prototype

A clickable HTML scaffold of the main menu, so the owner can see the mug collection and settings screens before the
Flutter app exists. Plain HTML, CSS and JS. No build step, no npm, no CDN.

## Style

The prototype follows `docs/design/style-guide.md` (the pop-up book): paper surface, Cottage palette, sticker
outlines, pencil-line icons and doodles, the pencil shelf with paper name tags, sticky-note toasts, settings as a note
pad, and the motion table. Light (cream paper) is the default, dark is night paper. Look and motion tokens are in the
`:root` block of `styles.css`.

What was not done, or looked wrong in practice:

- Nunito is named first in the font stack but no font file is bundled (a binary, and no CDN). Until the maintainer
  adds it, the rounded system font shows. Weights 600, 700 and 800 are only exact once Nunito is there.
- No paper grain. The guide allows one small tile, but a tile needs an image or a gradient, and both are banned here.
- The plank hatching is the one CSS gradient (`repeating-linear-gradient` on the plank only), as agreed for the prototype.
- Page turn: the old page turns away (or the new one turns in when going back) over the other page, which is live at
  once. The old page is inert, so input is never blocked. There is no page edge or shadow, so the turn reads flat.
- Pop-up timing: 220 ms per item with a 40 ms step only fits three items inside "300 ms after the turn". The step
  shrinks when more items are on screen (80 ms spread over all of them), so the last item always settles in time.
- White outline on cream cards is faint on light paper (3 dp white on `#FBF8F1` over `#F6F1E7`). Cards read mostly by
  their slightly lighter fill. Check it on a real phone in sun.
- Contrast: ink on `lavender` (selected chips) is about 4.2:1 and ink on `heart` (selected Wishlist) about 4.4:1, under
  the 4.5:1 body rule. Both are 14 to 15 px bold labels. Cream on `cottage` is about 4.9:1. In dark mode the lifted
  cottage would drop cream text to about 3.9:1, so the button fill stays `#B8473A` in both themes.
- Settings notes stay light tints in dark mode, with fixed dark ink, so they glow on the night cover. The guide does
  not say what dark notes look like.
- The `plus`, `minus`, `star` and other icons are drawn by hand in `app.js`; `camera` is in the guide's list but the
  prototype has no screen that needs it. Extra icons the prototype needs (theme, motion, sort, currency, language,
  import, chevron, shuffle) are drawn in the same style.
- Several settings notes with three rows are taller than "near-square". Sticky notes are fixed width and stagger left
  and right instead.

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
  The only other palette change is the sticker outline width (3 px light, 2 px dark).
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

Stub (shows a "Coming later" toast or a text-only screen): Check for new mugs, Export, Import, Pictures download,
tips on the Thanks screen, About text. Language only shows English; the other three are disabled. Mug pictures are
drawn sticker mugs in series colours: there is no image pack. The scene pop-up layer motion and the splash image are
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
7. Opening the Overview and Settings from app bar icons over the scene art: the icons sit on round paper stickers with
   a white outline so they stay readable on any scene. Check this on the ink scenes and in dark mode.
8. The About text. SPEC section 4 says the real disclaimer names the rights holders. This prototype keeps the
   wording generic. The final text must follow `docs/research/support-reviews-disclosure.md`.
9. Dark mode: the scene art is bright in dark mode. Should dark mode dim or pick darker scenes only (for example
   Starry Verandah)?
10. Mugs with a mark but no `value_hint` and no typed value count as "no value". Should the detail screen nudge the
    user to type one?
11. Settings with two to three options use an inline segmented control in the row. Longer lists (scenes) open a
    sub-screen. Is that the right split?
