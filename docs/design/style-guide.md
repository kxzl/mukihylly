# Mukihylly style guide

Decided by the owner on 2026-12-07. This guide is the reference for every screen, widget and animation. The theme
rules in `AGENTS.md` and section 3 of `docs/SPEC.md` (speed) still apply; where this guide is more specific, follow
this guide.

## 1. The idea: a pop-up book

The app is a pop-up picture book about a mug shelf, in our own coloured-pencil Nordic style.

- **Pages.** Main screens are pages of the book. Moving between them is turning a page. The content of a page pops
  up from the fold, like paper layers in a pop-up book, the same motion as the scene rise in issue 12.
- **Sticky notes.** Things that are not part of the story are sticky notes stuck on the book: toasts, confirmations,
  reminders and settings. They flip down from their top edge and peel off.
- **Whimsy in moments, not everywhere.** The spec's "few taps, no clutter" rule wins over decoration.

Book map:

| Kind | Screens and elements |
|---|---|
| Page | Shelf, Not yet owned, Overview |
| Pop-up spread | Mug detail (opens like a spread with the mug standing up in the middle) |
| Sticky note | Toasts, confirmations, reminders, the rating prompt (issue 27) |
| Note pad on the inside cover | Settings: each group is one pinned note |
| Note tucked in the back | About |

## 2. Surface: paper

- Light: cream paper `#F6F1E7`, cards on lighter paper `#FBF8F1`. A very faint grain is allowed only as one small
  repeating tile, never as a full-screen image.
- Dark: night paper `#232838`, cards `#2E3448`, cream text `#F1EAD8`. Ink scenes suit night best; pencil scenes stay
  allowed.
- Text: ink `#2E2A3A` on light, `#F1EAD8` on dark. Body contrast at least 4.5:1.

## 3. Colour: Cottage palette

Taken from the pencil scenes, so the UI and the art read as one book.

| Name | Hex | Use |
|---|---|---|
| ink | `#2E2A3A` | text, pencil lines, icons |
| paper | `#F6F1E7` | surface |
| cottage | `#B8473A` | primary: owned, main buttons |
| spruce | `#3E6B4F` | success, "on the shelf" |
| lavender | `#8C88B5` | secondary, chips, sky |
| lamp | `#E8B04A` | badges, stars, highlights |
| heart | `#D9707A` | wishlist |
| plank | `#A9774E` | shelf wood |

Sticky notes use soft paper tints: lamp `#F7E3A8`, lavender `#DEDCEE`, spruce `#D5E4D6`, heart `#F5D4D6`.
Keep red and green apart on one element so it never looks like Christmas. In dark mode, lift accents about 10 percent.

## 4. Shape: stickers on paper

- Pop-up things (mugs, cards, buttons, the overview numbers) are stickers: a coloured fill with a thick white
  outline (3 dp light, 2 dp cream on dark), like the white cut-out edges around objects in the scene art.
- Corners rounded, radius 16 to 22 dp for cards, full pill for buttons and chips.
- Sticky notes are near-square, radius 4 dp, with a pin or a strip of tape on top, set at a small tilt (between -2
  and 2 degrees, fixed per note, not random per frame).
- No shadows, no gradients, no blur. Depth comes from the white outline and from overlap, never from shadow.

## 5. Type

- One rounded font, bundled: Nunito (SIL Open Font Licence), weights 600, 700 and 800. The maintainer adds the font
  files by hand (a binary, see `AGENTS.md`). Until then the system font is the fallback.
- Titles 800, labels and numbers 700, body 600. Big numbers on the overview are large (40 dp and up).
- No handwriting font.

## 6. Icons

Our own small set of pencil-line icons, about 15, as vector paths: rounded caps, stroke about 2 dp, slightly uneven
like a pencil. No Material icons in the finished app. List to draw: shelf, overview, settings, search, heart,
heart-filled, star, back, plus, minus, camera, scenery, backup, picture, thanks, about, catalog.

## 7. Doodles

Small drawn touches only where they mean something:

- a steam curl over a mug that was just added,
- stars around the wishlist heart when it fills,
- a sleepy mug on an empty shelf,
- a tiny doodle per settings note (mountain for Look, box for Backup).

No doodle borders, corners or dividers.

## 8. The shelf

- Mugs stand as stickers on pencil wooden planks (`plank` colour with a hatched line texture drawn by a painter, not
  an image). Three mugs per plank on a phone.
- The mug name sits on a small paper tag under the mug. Extra copies show as a lamp-coloured "x2" sticker.
- Empty shelf: the sleepy mug doodle and a warm line of text.

## 9. Motion

Motion never blocks input: the user can tap the moment a page starts to turn. Transform and opacity only.
Respect the system's reduced-motion setting: then everything is a 150 ms fade.

| Motion | What it does | Timing |
|---|---|---|
| Page turn | the page rotates around the spine with perspective (Y axis) | 280 ms, ease-in-out |
| Pop-up | page content rises from the fold: scale from 0.9 on the bottom edge, from 4 degrees back to 0, opacity 0 to 1, overshoot `Cubic(0.22, 1.2, 0.36, 1)` | 220 ms per item, 40 ms stagger, all items done within 300 ms after the turn |
| Sticky note | flips down around its top edge (X axis), settles at its tilt, later peels off up and to the side | 220 ms in, 180 ms out |
| Mark a mug | the sticker hops (scale 1 to 1.12 to 1) and the heart or tag pops | 200 ms |
| Scene rise | as issue 12 | as issue 12 |

Timing rule (changes the old 300 ms rule): a screen is usable at once, the page turn takes under 300 ms, and its
pop-up content settles within 300 ms after that. Lists of many items pop up only the items on screen at first
show, never while scrolling.

## 10. Voice

Warm and cosy, short, no puns (they get old and do not translate). Buttons stay plain verbs.

| Moment | Text |
|---|---|
| Empty shelf | Your shelf is waiting for its first mug. |
| Marked owned | On the shelf! |
| Added to wishlist | Added to your wishlist. |
| Backup done | Tucked away safely. |
| Catalog updated | New mugs have arrived. |
| Something failed | That did not work. Your mugs are safe. |

## 11. Settings: the note pad

Settings is the inside cover of the book with one pinned sticky note per group, in the soft note tints. Each note has
a title, a tiny doodle, and its rows as lines on the note. Choices with 2 or 3 options are inline pills; longer lists
(scenes) open their own note.

## 12. What this guide changes elsewhere

- `docs/SPEC.md` section 3 and `AGENTS.md` performance rules: the 300 ms rule becomes the timing rule in section 9.
- Issue 8 (flat theme): build the tokens from sections 2 to 5.
- Issue 12 (scenery): unchanged, its rise is the model for the pop-up.
- Issue 26 (settings): sticky-note groups and pencil icons instead of flat cards and Material icons.
