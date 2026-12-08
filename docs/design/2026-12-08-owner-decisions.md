# Owner decisions on the 2026-12-08 emulator pass

Answers to the bugs and the 30 design questions in
`docs/reports/2026-12-08-emulator-pass.html`. Numbers match that report.

## Bugs

| Bug | Decision |
|---|---|
| 1 Owned to Wishlist loses data | Keep extra copies, value and date added stored while the mug is on the wishlist. Switching back to Owned restores them. No dialog. |
| 2 Dark chip contrast | Selected chips use dark ink text on lavender in both themes (about 4.2 to 1). See also Q26. |
| 3 Overview "about EUR 0" | Show a dash or "no value yet" when no owned mug has a value. See Q14. |
| 4 Toast covers title | Move the toast to the bottom. See Q28. |
| 5 Empty filter result says "search" | Say the filters caused it when the search box is empty. No owner input needed. |
| 6 Filter chip row | Two rows. See Q7. |
| 7 Shelf name tags | Center one-line names vertically; stop the tag overlapping the mug foot. No owner input needed. |

## Design questions

| Q | Decision |
|---|---|
| 1 Quick "I own it" | Long press menu on Shelf and list rows, plus small hint elements that show an item can be long pressed. |
| 2 Sort | Keep Name, Year (newest first), Series. |
| 3 Pictures | Deferred until the picture pack lands. |
| 4 Scene art and stickers | Deferred until the scene art is drawn. |
| 5 Icon set | An agent draws pencil-line icons. Gather cozy colour-pencil drawings from image search as mood reference (Moomin style is fine as reference only; the result must be original, no Moomin art or names in the product). Prototype several options; owner picks. |
| 6 Empty shelf | Approved wording. Sleepy-mug doodle comes with the art pass. |
| 7 Filter chips | Two rows: availability (pick one) and edition (multi). The groups combine with AND, as in issue 14. |
| 8 Wishlist | Add a Wishlist filter chip on Not yet owned. No separate screen. |
| 9 All mugs owned | An easter egg screen with a funny congratulations quote for collecting everything. |
| 10 Value nudge | Leave it quiet. |
| 11 Currency | Store each typed value in the currency it was typed in. Convert only for totals, at fixed rough rates. |
| 12 Notes and photos | Per-mug notes now. Photos later. Camera work aims to save the user metadata typing. |
| 13 Card outline | Deferred: check on a real phone in sun. |
| 14 "N of M" | M stays the owned mugs. Dash when no value (bug 3). |
| 15 Series tap | Tapping a series bar filters the Shelf by that series, with a clear-filter control. |
| 16 Wishlist on Overview | A separate Wishlist tile. Not yet owned tile stays as is. |
| 17 Settings controls | Joined segmented control instead of pills. Motion row: System, Full, Reduced. |
| 18 Pin or tape | Deferred until drawn. |
| 19 Languages | Keep the disabled Norsk, Suomi, Svenska options for now; review before alpha/beta. Start translating key menu items now. Fix the double "Language" heading. |
| 20 Dark Settings notes | Dimmed pastel notes in dark mode. |
| 21 Scenery | Add thumbnails, grey out the style options when a scene is fixed, and build the random pick. |
| 22 Locked scenes | Show greyed with a hint that a tip unlocks them. |
| 23 Tips | Small, Medium, Large. Each tip unlocks one scene the user chooses. Prices still to set (draft idea: about 15, 35, 70 NOK). |
| 24 About text | An agent drafts it from `docs/research/support-reviews-disclosure.md`; owner approves. |
| 25 Scenes in dark mode | Dim every scene in dark mode. |
| 26 Chip contrast | Dark ink text on lavender (bug 2). |
| 27 Error colour | Cottage red, checked for contrast in both themes. |
| 28 Toasts | Bottom of the screen. Info 1.8 s, errors about 4 s. |
| 29 Page turn | Keep the current motion; add a thin edge line (no shadow). |
| 30 Reduced-motion mark | Keep the sticker visible; fade only the tag. |

## Still open

- Q3, Q4, Q13, Q18: wait for art or a real-phone check.
- Tip prices (Q23).
- Performance: the first frame of Not yet owned (46.9 ms) and the reduced-motion Settings first frame (16 to 18 ms) were not discussed.
