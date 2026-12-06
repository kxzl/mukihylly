# Mukihylly menu prototype

A clickable HTML scaffold of the main menu, so the owner can see the mug collection and settings screens before the
Flutter app exists. Plain HTML, CSS and JS. No build step, no npm, no CDN.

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
drawn placeholders: there is no image pack. The scene pop-up layer motion and the splash image are not built.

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
7. Opening the Overview and Settings from app bar icons over the scene art: the icons sit on solid round buttons so
   they stay readable on any scene. Check this on the ink scenes and in dark mode.
8. The About text. SPEC section 4 says the real disclaimer names the rights holders. This prototype keeps the
   wording generic. The final text must follow `docs/research/support-reviews-disclosure.md`.
9. Dark mode: the scene art is bright in dark mode. Should dark mode dim or pick darker scenes only (for example
   Starry Verandah)?
10. Mugs with a mark but no `value_hint` and no typed value count as "no value". Should the detail screen nudge the
    user to type one?
11. Settings with two to three options use an inline segmented control in the row. Longer lists (scenes) open a
    sub-screen. Is that the right split?
