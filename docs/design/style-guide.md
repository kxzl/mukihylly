# Mukihylly style guide: the pencil diorama

Version 2, decided by the owner on 2026-12-07, look A chosen the same day (see the decision below). Replaces
version 1 (the sticker pop-up book of the same day). This
guide is the reference for every screen, widget, asset and animation. The rules in `AGENTS.md` and section 3 of
`docs/SPEC.md` (speed) still apply; where this guide is more specific, follow this guide.

## Decision: suggestion A, paper cut-outs (owner, 2026-12-07)

The owner picked suggestion A from the design board (`prototype/design-board/`), with its default element versions.
This guide describes that one design. The other board suggestions and element versions are dropped.

What A means in practice:

- **Layout.** The scene fills the page. Cards and buttons are cream paper cut-outs on the UI plane. Mugs stand on
  pencil planks, three per plank, each on its own cut-out card, with a small name tag hanging below. The mug detail
  is one card holding the mug cut-out, then one card with the facts. No open-book window, no mugs without cards, no
  small search and tab tags.
- **Button.** A paper tag with a slot and a thumb notch (owner, 2026-12-23, look C "Paper"; it replaces the pill). See
  "Buttons and what they mean" below.
- **Card edge.** Card 1: scissor cut, a gentle wobble on a rounded rectangle, a pencil outline and a solid paper-edge
  sliver. Not torn paper, not photo corners. (One exception, owner 2026-12-19: the bottom bar strip has a torn top
  edge; see Bottom bar. Cards keep this rule.)
- **Navigation.** Nav 1: a short paper strip (about 290 dp) floating just above the bottom edge with a torn top edge, over the front layer, three pencil icons
  with labels. Not index tabs on the side, not floating medallions. Back in force since 2026-12-19 as the bottom bar
  (option B, torn strip with sticker discs), replacing the index tabs of D2.
- **Page title.** Title 1: a paper tag hanging from two strings at the top of the page. Not bare cut-out lettering,
  not a ribbon.
- **Line weight.** Line 2: pencil, 1.4 dp, two passes. Not marker (2.2 dp), not fine pen (1.0 dp).
- **Dark mode** is the same design with the evening scene and the night kit (the board's suggestion D was A at night,
  so it is not a separate look). Since 2026-12-21 the night is a warm evening: plum paper with a drawn pool of
  lamplight, not navy (section 4).

Lighter chrome (owner, 2026-12-07, "reveal more of the beautiful backgrounds"): the interface must not hide the scene.
Big paper pieces (cards, tiles, name tags, search, nav) are about 88 percent opaque, so a little of the scene shows
through, while text keeps its contrast on the paper. Small pieces (buttons, chips, tags, icon buttons, sticky notes)
stay solid. Cards are smaller, with wider gaps; list cards sit loosely, pushed left and right in turn; planks are
inset from the edges; the page title is a small hanging label (75 percent of the kit tag), the search strip is short
and the navigation is a short strip (about 290 dp) floating above the bottom edge, so the front layer shows beside
and under it.

The kit, icons and doodles in `assets/ui/` and the scenes in `assets/scenes/` already match these choices.

## Buttons and what they mean (owner, 2026-12-23)

One look has one meaning in the whole app. Paper with a flat shadow under it can be pulled; paper with none lies flat.
The code is `TagLook` in `lib/ui/pencil/pencil_painters.dart`.

| Meaning | Look | Widget |
|---|---|---|
| Main action | red tag, slot at the start, thumb notch at the end, shadow | `PencilButton` |
| Other action, every Undo and Close | the same tag in white | `PencilButton(primary: false)` |
| Off | flat paper, no line, no shadow | `onPressed: null` |
| Choice not taken | straight white tag, shadow | `PencilChip` |
| Choice taken | lavender, pressed into the page, check mark | `PencilChip(selected: true)`, `PencilRadioMark` |
| Opens a page | a row with an arrow | `NoteRow(onTap:)`, the rows of Overview |
| Information | words on the page, or a flat field with no line | `PrintedPanel`, `PencilTag(hanging: false)` |
| Important information | flat pink field | `PrintedPanel(tint: PencilTint.heart)` |
| Missing mug, empty place | dashed line, and nothing else is dashed | `MissingMug`, `GhostMug` |

**Red is safe.** In a question the red tag is the answer that loses nothing. The answer that deletes, removes, replaces
or cannot be undone is white. When neither answer loses anything, red is on the main action ("Yes, add"). The answer
that changes nothing always comes first. Back and a tap outside do the same as that answer. Build questions with
`showPencilConfirm(loses:)` or `pencilAnswers(loses:)`; `test/ui/questions_test.dart` lists them all.

Where another section says pill, pull-tab, printed chip or dashed chip, this section wins.

## Clear: high contrast and plain letters (owner, 2026-12-24)

A second look for people who find the pencil book hard to read: the same book, in black on white (or white on black).
Settings, Look, "Lines and letters": System, Normal, Clear. System is Clear when the phone asks for high contrast.
A page gets it from the theme (`AppTheme.clearLight`, `clearDark`), so a page that follows this guide needs no code of
its own. Where the drawing itself must differ, ask `context.pencil.clear`.

- **Contrast.** Words 7:1, edges of controls and signs 4.5:1. Take colours from `context.pencil.colors`; a new pair goes
  into `test/theme/clear_look_test.dart` and `colour_blind_test.dart`.
- **Paper.** White or black, with no print, grain, lamp pool or note tint. A tinted panel is a thick bar at its start.
- **Lines.** One firm line, 1.8 times as wide (`PencilStyle.lineScale`), no gaps. Write no thin or half-transparent line.
- **Letters.** Nunito only. Take titles from `sectionTitle`, `PencilSignTitle` or the text theme, never the hand font by name.
- **Chosen** is a filled tag with a check mark, not a tint.
- **Mugs.** `MugImage` draws an edge round every cut-out, so white china shows on white. A missing mug carries the word
  "Missing" (`MissingWord`) and the line at the top shows the same slip. On the small steps of Overview a missing mug is an
  empty dashed mug, the sign of the Missing tab.
- **On the camera** the light outline and the shutter have a dark line round them.
- **Kept:** the scene, washed 35 % towards the paper, the pets, the torn strip and the paper tags. The steam over the big
  mug is gone.

Look at a new page in Clear, light and dark, and run its tests once with `CLEAR_LOOK=1 flutter test <file>`: the phone of
the test then asks for high contrast. A test that looks for a drawing only Normal has (the steam, a colour of the cream
paper, a missing mug with its picture on Overview) fails there, and that is right; a text that is cut or needs scrolling is
a fault.

## Hybrid pencil kit (2026-12-09)

The owner chose the hybrid direction of the art director's page "Mukihylly art direction, 2026-12-09" (experiment
06): cut-paper bodies, a tapered two-pass pencil hand, printed-book details and one faint tooth tile, all drawn live
by cached Flutter painters. Where this section and sections 3 to 5 differ, this section wins. The code is
`lib/ui/pencil/`; every number below is a named constant in `lib/theme/app_theme.dart` (`PencilTokens` for both
themes, `PencilStyle` for what differs at night, `AppMotion.press*` for the press). Widgets read only the theme.

**Kit.** `PaperPage` (paper plus grain), `PencilCard`, `PencilButton` (primary and secondary), `PencilChip`,
`PencilTextField` (a real `TextField`), `PencilStickerButton`, `PencilTag` (name tag on a string),
`PencilBadge`, `PencilPlank`, `PencilMug` (placeholder cut-out) and `PencilSignTitle` (the page title on two
strings). The web preview shows them all in light and dark at `#/kit` (`tools/preview.sh <port> /kit`).

**Round 2 pieces** (art pass 2026-12-09, `#/kit2`):

- `PencilButton(glyph:)` and `PencilChip(glyph:)`: a pencil icon before the label; on a chosen chip the check
  mark takes its place.
- `PencilTag(hanging: false)`: a plain label with no string and no hole, for things that do not hang from anything.
  `PencilTag(maxLines: 2)`: a long name wraps at the one tag size and the tag grows; an ellipsis only after line two.
- `PencilNote` (a sticky note in a `PencilTint`: the light pastel by day, the dimmed note at night; tape, pencil line,
  sliver), `PencilNoteDialog`, `showPencilDialog` and `showPencilConfirm` (every confirmation is a note with kit
  buttons over a flat scrim). The sticky-note toast is a `PencilNote` too.
- `PencilCard(tint:)`: a card in a note tint (stat tiles). Ink text keeps full contrast on it.
- `PencilPhotoPlate`: a photo (or a scene thumbnail) cut by the scissor path with a hard-edged clip, on card paper with
  its own sliver; the pencil line over the cut hides the aliased edge. Inside a card, inset 8.
- `PencilRadioMark`: an empty paper disc, or selected the lavender wash disc with an ink tick. Never red.
- `PencilDoodle.steam`, `.stars` and `.sleepyMug`: cached pictures, at most 3 per screen (section 8).
- `PencilSectionTitle` and `PencilStyle.sectionTitle`: Patrick Hand 22 in ink, 24 above and 8 below, a header.
- `SubPage.slivers`: every page but Home is a `BookPage` with the dog-ear and the title sign (owner decision D6,
  2026-12-09). No wash lies over the scene. Without a scene session (widget tests) the wall is a flat panel.
- The sign title follows the system text size only up to 1.3. A long title is set smaller until it takes at most two
  lines and its widest word fits on one line (no break inside a word), but never smaller than the same title at text
  size 1.0, which itself stops at 20.
- `PencilNote` tilts only its paper, 0.3 to 0.6 degrees; text and buttons on it stand straight. The dialog note
  plays from a snapshot while it fades in or out, and moves up above the keyboard.

**Round 4 pieces** (art pass 2, 2026-12-09, `#/kit2`):

- `PencilSectionTitle(text, onScene: true)`: the title on a non-hanging paper tag, for a title over the scene
  (Overview, Scenery, Say thanks). It wraps within its parent at large text sizes.
- `PencilStarBurst(filled: on, child: heart)`: three lamp stars pop round a heart once when a tap fills it, in 260 ms
  (scale, rise and fade: transform and opacity only). Never on the first build, never when the heart fills from
  elsewhere (an undo or a sync right after a tap), never under reduced motion. The stars are drawn in the overlay,
  so a clipping card or row does not cut them. There are no static star doodles anywhere.
- Placeholder mug (`MugPicture`): colour by series, so a series reads as one family (a mug with no series by its
  id); pattern and shape by its place in its series (`MugPicture.patternOf`, `shapeOf`; owner decision P). Missing
  in effect on every screen: the shelf, Missing and Mug detail still pass the old colour step
  (`placeholderSlot`, `placeholderSlots`) until the R5-B follow-up removes it.
- `PencilDoodle.note(kind)`: the eight tiny note doodles of section 8.
- `SceneFront`: the front layer in front of the page body (section 2). No page draws it yet; Mug and Home turn it
  on in the R5-B follow-up.
- The scene behind a page arrives whole: the sky and the strips are decoded first and drawn in one frame
  (`SceneWhenReady`), and the start-up warms the scene Home opens on (`ScenePrecache.warmStart`). The splash is not
  held (`ScenePrecache.startHold` is zero, owner 2026-12-09): Home's first frame shows paper, and when the whole
  scene is ready it stands up as a pop-up page at that moment (the sky fades in, the strips rise from the fold back to
  front, with the pop-up stagger and curve, done within 300 ms). The fade is each picture's paint alpha
  (`Image.opacity`), never an opacity layer; only the strips' rise is a transform. After the stand-up the layers are
  plain pictures again. Under reduced motion it just appears. A scene that is already decoded (a pushed page, a theme
  or scenery swap) draws at once, at rest.

**Parameters** (dp, light / dark where they differ):

| What | Value |
|---|---|
| Ink line | ink at 85 % / 72 %. Width 1.4 (cards 1.5, plank 1.7, small rings 1.1), tapered to 25 % over the first 6 and last 10, pressure plus or minus 12 %, a point every 2.4 |
| Wobble | 2 octaves, main wavelength 60 to 95, amplitude 0.6 to 1.0 on frames, 0.4 to 0.6 on small pieces, seeded per element |
| Passes | 2 on pieces of 24 and up (second at 35 % / 22 %, offset 0.5, own seed, opposite direction), 1 below. Overshoot 1 to 2.5 at one corner. At most one gap of 1 to 2 per piece, only on lines of 120 and longer, never on the bottom 30 % where the sliver shows |
| Scissor edge | a vertex every 10 to 26 on straights, 6 to 10 on curves, pushed sideways up to 0.9 (0.6 on small pieces). Card radius 16 to 20 |
| Sliver | flat paper edge (`AppColors.paperEdge`): cards, fields, planks and mugs 1 right, 2 down; small pieces 0.5 right, 1 down / none. Under colour: the colour times 0.74 |
| Rim | big pieces (cards, fields) 88 % opaque around a solid core 9 in from the edge |
| Wash | primary button 45 % / 50 % cottage, chip 40 % / 45 % lavender, tag 60 % / 85 %, badge 75 % / 92 % |
| Hatch | minus 20 degrees, spacing 3.1, width 1.35, alpha 62 % (plus 10 points at night), 1 to 3 pieces, 12 % of ends short. Mugs: from 42 % of the light diagonal, cross at plus 40 degrees from 62 % at half alpha. Bands: button 7, chip and tag 4.5 |
| Plank grain | minus 1 degree, wavelength 130, amplitude 0.3, 2 layers, front band 10. At night the wood, edge and grain are about 25 % darker than by day, so the plank no longer outshines the mugs |
| Tooth | one 256 px tile made in code after start (isolate, never awaited before `runApp`), tinted once per colour into its own image and drawn with a plain image shader, never a colour filter. Ready from an idle task, so its one repaint never lands in an animation. A failure logs and keeps plain paper. 0.6 dp per tile pixel. Knock-out over hatch bands 8 % / 12 %. Mug plates 5 % / 6 % in a tint 35 % / 6 % toward the card, never bare paper (at night a darker speck reads as pitting on a yellow mug). Ink grain 6 % / 8 % at its peak |
| Off-register | plate offset (1.2, 0.9), jitter 0.3, never over 1.6. Mugs, coloured icons, tags, badge, washes. Never text |
| Rotation | cards 0.6 to 1.2 degrees (0.3 to 0.6 with text; a note tilts its paper only), tags 2 to 4, badge 2.5 to 3, buttons and fields 0, from the list-index hash |
| Highlight | one unfilled stroke 3.6 wide, 46 % of the mug height, on the lit side: paper by day, the mug colour 25 % lighter at night |
| Calm area | solid paper 8 beyond the text box at the sides and 6 above and below; button labels at least 8 inside the hatch band |
| Press | the piece rises 2 and its sliver grows by (2, 3) in 90 ms, springs back in 180 ms with one small overshoot. Reduced motion: nothing moves, the sliver jumps. Each pressable is its own repaint boundary. The one exception to "text-bearing motion plays from a snapshot" (`research-popup-animation.md`): a 2 dp translation only, under 300 ms, so the label moves live and its glyphs are not rasterised again. Any scale or rotation on text needs a `SnapshotWidget` |
| Cache | one picture per kind, shape, colour, size bucket (4 dp; tags 16 dp of width), seed and theme, never per mug id; at most 192, least recently used out. 500 mugs need about 53. Emptied on hot reload (debug) |
| Large text | pieces grow with the text: buttons, chips, tags and the field from a minimum height; the sign title wraps at word breaks. Never clipped |

**Do:**

- Build screens from the kit widgets and the theme; add a token before a number.
- Keep text as real `Text` on calm paper, Nunito below 20 dp, Patrick Hand from 20 dp.
- Give each list item its index, so cut, seed and tilt stay put on scroll.
- Measure contrast on the rendered pixels (`test/ui/pencil/contrast_test.dart`): body 4.5:1, hand lettering 3:1.
- Keep every tap target at 44 dp or more, with a label for icon-only pieces. A tappable `PencilCard` needs a
  `semanticLabel` (debug assert).
- Pass palette colours from `context.pencil.colors` (snapped to light or dark), not `context.appColors`, which
  blends through the theme fade and would record a picture per frame.
- Leave about 4 dp of room around a pressable: the focus ring draws up to 3.5 dp outside it, and a parent clip
  cuts it.

**Do not:**

- Full-strength speckle, white specks on colour plates, or a mottled page.
- Wavy or torn card edges. (The bottom bar's torn top edge is the only torn edge; it is not a card.)
- A cross-hatch mesh over a whole fill, or dense scribble.
- Hatching or specks behind a label; red titles or red decoration (red is for tapping).
- A button made of two shapes, gloss ellipses or highlight bars.
- Hand lettering under 20 dp; text baked into a picture (the sign title is real `Text`, a small tilt per word).
- A tappable child inside a tappable card: it merges into the card and a screen reader cannot reach it.
- `PencilStyle.copyWith` in a build method: the cache keys on the style instance.
- `Opacity`, `saveLayer`, `ShaderMask`, filters, blur, `BoxShadow` or anti-aliased clips. The kit has a test that
  fails on any of them (`test/ui/pencil/guard_test.dart`).
- Animations other than press-and-lift inside the kit; anything that repaints per frame at rest.

## 1. The idea

The app is a pop-up book drawn in coloured pencil (owner decisions D1 to D8, 2026-12-09,
`docs/design/2026-12-09-owner-decisions.md`). Each screen is the right-hand page of the open book. The session's scene
is a back wall that stands up on the page; hills, trees, shelves and mugs are die-cut pieces with a white paper edge
and a flat shadow, standing at different depths. Every UI element looks drawn by hand with pencil, in the same hand as
the scenes.

- **Printed or standing: the one rule.** Text is printed flat on the page and never stands up, so it never moves in
  3D. Printed: all text, list rows, section titles, rules, numbers, the search
  slip, fields. Standing: the back wall, scene strips, shelf steps, mugs, hearts, the title
  sign, doodles, critters, frame trees. Buttons and choices: see "Buttons and what they mean". State
  shows by shape and shadow, not by colour alone. The only text that moves: the title sign and a dialog flap, from a
  snapshot.
- **Die-cut pieces.** A standing piece is cut out along its outline with a 3 dp white paper margin
  (`BookTokens.dieCutMargin`) and a pencil line at the margin's outer edge (`DieCut`). Scene strips get the same
  edge baked in by script (D5).
- **Flat shadows.** A standing piece casts a flat, hard-edged shadow: its outline, offset (3, 4) per depth step,
  filled in ink at 12 % by day and 22 % at night (`BookTokens.shadowOffset`, `shadowAlpha`). Painted paths or baked
  masks; never blur, never `BoxShadow` (D4). The shadow folds with its piece: it shrinks onto the hinge and its
  offset goes to zero as the piece lies down, so a flat piece casts none.
- **Coloured pencil.** Lines are graphite, wobbly, with small overshoots at corners. Colour is hatched, like the scenes.
- **Whimsy in moments.** A sleepy cat, a dog or a bird pops in on about one page change in three (D8), and each answers a tap (see Pets in section 10). The spec's "few taps,
  no clutter" rule wins over decoration.

### Storybook feel (owner, 2026-12-07)

Lean toward classic mid-century Nordic storybook illustration, in our own hand:

- Fine lines, like a soft pencil or a dip pen, not a marker. Shade with light cross-hatching, not solid fill.
- Colour as soft, flat, slightly see-through washes in dusty pastels, with plenty of cream paper left bare.
- Round, soft, friendly shapes. Slight imperfection, never sloppy.
- Motifs from the archipelago and the countryside: sea, islands, birches, lanterns, verandahs, starry nights.
- Never: characters, creatures, buildings or motifs from any existing book series or franchise, nor copies of a
  known illustrator's drawings. The `AGENTS.md` rule on licensed art and names stands.

Book map:

| Screen | The page | Stands up | Printed |
|---|---|---|---|
| Home, Shelf | Tall wall (crease at 36 % of the height) | Wall, strips, V-fold steps, die-cut mugs, the newest mug's steam | "Camera" and "Find a mug" (pinned), mug names (16 dp) under each step |
| Missing | Low wall (21 %) | Mugs on small tabs, heart discs, the chosen filter | "Find a mug", "Show only...", names, meta, dotted rules |
| Overview | Short wall | Worth on a price tag, series as mini steps of mug pictures (76 dp) | Counts in hand lettering, a ruled table |
| Mug detail | The big spread (crease at 51 %) | Big mug, two frame trees (none when the scene is `open`), critter | The state as a sentence, verb buttons, How many, the worth slip, the note, facts |
| Settings and its pages, About, Say thanks, My photo | Low wall (21 %), endpaper print | A small doodle per contents line, chosen options | Lines and rows split by rules |
| Scenery | Low wall | The chosen scene's plate | Other plates as tipped-in prints with paper corners |
| Empty shelf | Tall wall | One step, a sleepy cat, the ghost mug and a sleepy dog | The heading, the add buttons and the pictures offer |
| Dialogs | A flap that unfolds down from a crease over a flat scrim | The flap (from a snapshot) | Question and buttons on the flap |
| Toasts | A paper slip that rises out of the page stack; 4 s, or 10 s with Undo (no time limit while a screen reader is on) | The slip, Undo as a small tab | The message |

## 2. The book page

The phone shows the right-hand page of the open book (D1). The spine is the left edge: a gutter of three flat ink bands
(4, 4 and 6 dp at 16, 9 and 4 %, no gradient; `BookGutter`). The page stack shows as three pencil lines at the right
edge and, under the bottom bar on Home, the bottom edge (`PageStackEdge`). Back to front (`BookPage`):

| Part | What | Code |
|---|---|---|
| 1 Page sheet | Flat paper with a print tile: `floor` (sparse dots and sprigs), `endpaper` (sprigs, berries) or `plain`, under 10 % ink | `BookPrint` |
| 2 Back wall | A panel inset 16 dp from the sides, hinged at the crease. Holds the scene sky, printed clouds, the title sign and (Home) the ribbon. No text on the wall but the sign | `SceneLayers.wall` |
| 3 Scene strips | Stand-ups in front of the wall, bases on the crease (far, mid), each with a die-cut edge and a flat shadow mask on the wall | `SceneLayers.strips`, `StandUp(depth: far, mid)` |
| 4 Floor sheet | The scrolling page area from the crease down: calm paper plus the print. All text lives here, printed | `BookPage.slivers` |
| 5 Floor pieces | Steps, die-cut mugs in a slot line, heart discs, chosen chips, doodles, critters, each on its base hinge with a flat floor shadow | `StandUp(depth: floor)` |
| 6 Front strip | The scene's front layer: fixed, never takes taps | `SceneFront` |
| 7 Book chrome | Bottom bar, a torn strip (Home), ribbon bookmark (Settings), dog-ear (Back on pushed pages) | `BookTabs`, `RibbonBookmark`, `DogEarBack` |
| 8 Overlays | Dialog flap, toast slip | |

Rules:

- **Crease height at rest**, as a share of the page height (`BookTokens.crease*`): Home Shelf 0.36, Overview 0.26,
  Missing 0.21, Mug detail 0.51, Settings and sub-pages 0.21. At text scale 1.6 and up every crease is the header band
  only (the header's height plus 8). On Shelf and Missing that starts at large text (`UiScale.isRoomy`: 1.3
  times, or under 340 dp wide), where the list also ends above the tabs.
- **Scroll.** The floor sheet scrolls with the list and slides up over the stage, so far layers are overtaken by near
  ones; its top stops at the header band. The wall moves at 0.25 of the scroll, the far strip at 0.45, the mid strips at
  0.65, all stopping at `SceneDiorama.maxScroll`. The strips lean back up to 25 degrees as the floor covers them
  (`BookTokens.leanDegrees`). Driven by the user's scroll and nothing else; off under Reduced motion. No tilt from sensors.
  The big mug of the Mug page rises more gently than the stage it stands on, 0.3 of the scroll
  (`BookTokens.parallaxMug`). A rise past the free room over it is taken from its height instead, so it never goes
  up behind the title sign. It does not lean.
- **The page pads its own floor.** A list on a `BookPage` adds no bottom padding: the page leaves the larger of the
  tabs' room (`BookTabs.insetOf`) and the front strip's room (`SceneFront.insetOf`), plus the keyboard. Lists use
  `SliverList.builder`.
- The front strip never covers text or a tap target when the list is at rest. Where it would reach above 20 % of the
  page height (`SceneDiorama.frontMaxReach`: tablets, landscape), the whole scene stays on the stage, with no front and
  no inset.
- One scene per session (issue 12); every page shows it. "Change each time" picks only from the season's scenes and the all-year ones (`SceneInfo.seasons`, `SceneInfo.window`, `lib/logic/scene_pick.dart`); a locked scene always wins. The 14 scenes of 2026-12-21 are drawn by `tools/pencil/scenes14/new_scenes.py` (day and night from one drawing). Light and dark each have their own version of every scene,
  never a dimmed copy (owner, 2026-12-07): the day version in light mode, the evening version in dark mode, same layers
  and positions.
- No wash over the scene on any page (D6): text is printed on calm floor paper, never on the scene. Contrast: printed
  text at least 4.5:1 on its paper with the print under it, checked on rendered pixels.
- Accessibility: tabs, ribbon, dog-ear, hearts and chips have 48 dp hit areas and labels; decorative pieces and
  critters are hidden from screen readers; reading order is title, Settings, page content, tabs. A moving piece takes
  taps at its resting place.
- Missing or broken scene: the wall is a flat panel of the scene fallback colour, no error.

### Wide pages: an unfolded phone, a tablet

- Printed text, lists and buttons stand in one column in the middle, at most 640 dp (`BookTokens.floorColumn`), so lines
  stay readable. Only shelves use the whole width (`BookPage.wideFloor`).
- From 600 dp (`BookTokens.wideFrom`) the stage leaves out the scene's front strip, which would hide the rest of it.
- Android 16 ignores a portrait request on large screens, so every page, the camera too, must work turned. Folding changes
  the size of a page that is open: never choose another widget tree by width around a list or a field, or what was typed
  is lost. The list goes to the same share of its new length.
- `test/ui/wide_screens_test.dart` holds these rules; `test/ui/wide_shots_test.dart` draws every page at every size.

### Scene assets

The existing layers are header-sized (720x440, layer 0 opaque, the rest transparent). The diorama reuses them:

- `sky-tall.webp`: layer 0 extended to a phone-tall page (720 wide, 1560 high) by continuing the sky upward. Composed
  by `tools/pencil/compose_scenes.py`, not drawn.
- `strip-<n>.webp`: layer n cropped to its visible box, so the app decodes only the pixels that exist.
- `scenes.json` gets a `diorama` block per scene: the sky file, and per strip its file, its anchor (`bottom`), its
  `y` offset from the page bottom as a fraction of page height, and which strip is the front layer.
- Decode budget: sky at half the screen's pixel size (it is soft), strips at screen width. Whole decoded scene under
  20 MB of RAM. Files: sky under 140 KB, all strips of one scene under 200 KB.
- Die-cut edge and shadow masks (owner instruction D5, 2026-12-09): `tools/pencil/popup_edges.py` dilates each strip's
  alpha by about 3 dp, fills the ring with cut-out paper, draws a pencil line at its outer edge (bottom edge left
  straight) and writes `shadow-<n>.webp`, the dilated alpha in one ink colour at half resolution. Each strip in
  `scenes.json` may name its `shadow` (same anchor and box); a missing one means no shadow. Masks stay under 40 KB per
  scene; the strip budget below still holds.
- Scenes in one hand (owner, 2026-12-21, "yes looks much better, redraw"): `tools/pencil/hand/` draws a whole scene from
  strokes, day and evening from one drawing. Its blocks say `"open": true`: the sky ends in loose strokes, so the app
  stands it up with the strips and draws no frame round it. All strips stand on the crease (`y` 0), only the nearest
  ones have a paper rim (day only, about 1.4 dp), and the evening has one light source. Older scenes keep their rims and
  frame.
- Composed art is a stopgap. The owner may replace the best scenes with drawn tall layers later; the `diorama` block
  stays the same.
- Each scene's entry has two blocks of the same shape: `diorama` (day) and `diorama_dark` (evening). Files of the
  evening version end in `-dark` (`sky-tall-dark.webp`, `strip-<n>-dark.webp`), made by
  `tools/pencil/evening_scenes.py`. The app decodes only the block for the current mode.

## 3. Pencil recipe

Every drawn element follows this recipe, so icons, frames and doodles look like one hand. The SVG files in
`assets/ui/` are the reference; in Flutter a `PencilPainter` builds the same paths once per size and seed and caches
them (a `Picture`), never per frame.

**Line (graphite):**

- Colour ink `#2E2A3A` at 85 percent. Round caps and joins.
- Width 1.4 dp on 24 dp icons and on frames (1.1 to 1.8 dp, thinner at line ends, like a pen lifted off).
- Wobble: a point every 12 to 20 dp, pushed sideways by up to 0.8 dp (icons) or 1.2 dp (frames). Seeded per element,
  so the same element always looks the same.
- Two passes: the second pass light, 30 to 45 percent (30 percent on tags, buttons and chips), offset 0.4 to 0.8 dp,
  with its own wobble.
- Corners: open lines overshoot by 1 to 3 dp and cross, like a quick sketch. A closed outline (tag, pill, card) is one
  calm line that overshoots by 1 to 2.5 dp at one corner only. Small gaps (1 to 2 dp) allowed on long lines.

**Fill (coloured pencil):**

- A flat wash of the colour at 20 to 30 percent under everything, allowed to miss the outline by 1 to 2 dp in places.
- Hatching on top: parallel strokes at minus 20 degrees (close to the scenes' near-horizontal strokes), 2.5 to 3.5 dp
  apart, 1.2 to 1.6 dp wide, colour at 55 to 75 percent, each stroke broken into 1 to 3 pieces of varying length.
- Hatching stays inside the outline but may stop 1 to 2 dp short of it, never spill over.
- Shade (the side away from the light, top left) gets a second, lighter hatch layer crossing the first at about
  60 degrees. Leave the lit side as wash only.
- No hatching behind text. Text sits on paper (section 4).
- **Colour test scribble** (behind a mug photo, where a photo replaces the drawn mug): not a hatched blob. Two or three
  loose zig-zag strokes, each one continuous, as if the pencil had been tried out on a scrap. About cup-sized and a
  little off centre, in the mug's own tint, no outline. Three pressures (light, medium, heavy), the ends light and
  ragged, light strokes broken like pencil skipping on grain. Seeded per mug, so it never changes between renders.

**Grain:** one small tile, 256x256, made by script (`tools/pencil/grain.py`), drawn over paper surfaces at 6 to 10
percent. It is a binary: the owner commits it. Without it, surfaces are plain paper.

## 4. Paper and colour

- Paper `#F6F1E7`, cut-out paper `#FBF8F1`, paper edge `#E2D8C3`. Evening paper `#2A2732` (plum), evening cut-out
  `#3B343B`, evening edge `#1D1A23`, cream text `#F3E7CF`, soft text `#CDBEAB`.
- **Lamp pool** (dark mode only, `LampTokens`, `lib/ui/book/lamp_pool.dart`): three flat hand-cut ovals on the paper,
  `#302B33`, `#383037`, `#41373A`, one inside the other, centred below the middle of the page. No gradient, no blur.
  They stay still while the page scrolls and are the same on every page. Every evening colour is measured against all
  three steps: text at least 4.5:1, icons and needed lines at least 3:1 (`test/theme/tokens_test.dart`).
- Text: ink `#2E2A3A` on paper, `#F3E7CF` on evening paper. Body contrast at least 4.5:1, measured on the paper, not
  on the art.

Cottage palette, taken from the pencil scenes:

| Name | Hex | Use |
|---|---|---|
| ink | `#2E2A3A` | text, pencil lines, icons |
| cottage | `#B8473A` | primary: owned, main buttons |
| spruce | `#3E6B4F` | success, "on the shelf" |
| lavender | `#8C88B5` | secondary, chips |
| lamp | `#E8B04A` | badges, stars, highlights |
| heart | `#D9707A` | wishlist |
| plank | `#A9774E` | shelf wood |

Evening accents: cottage `#D06556` (marks), main button fill rowan `#A64A40`, spruce `#8BA57D`, lavender `#A49ABB`,
lamp `#E8B45C`, heart `#DF8A85`. The plank stays `#8A6445`.

Night set (dark mode): every kit piece has a drawn night version (`<name>-dark.svg`), never a CSS filter or recolour
of the light one: evening cut-out `#3B343B` fill, line `#F3E7CF` at 72 percent, second pass at 30 percent, accents lifted
until they keep 3:1 on the lamp pool. Pieces that carry text keep their own contrast: the main button is a deeper cottage wash (50 percent)
with cream text.

Sticky note tints: lamp `#F7E3A8`, lavender `#DEDCEE`, spruce `#D5E4D6`, heart `#F5D4D6`. Keep red and green apart on
one element. In dark mode the settings notes are warm dimmed tints: `#5E4417`, `#484060`, `#3B503F`, `#61404A`.

## 5. Shapes

- **Cut-out card.** Cut-out paper fill, scissor-cut edge (gentle irregular curve, up to 1 dp off a rounded
  rectangle of radius 14 to 20 dp), pencil outline (section 3). Depth: a solid paper-edge sliver 2 dp below and
  1 dp right, in `paper edge`. A flat shape: no blur, no `BoxShadow`. On a book page cards give way to printed text
  (D6); the card stays for photos and the dialog flap.
- **Button.** A paper tag (see "Buttons and what they mean"). Main buttons: a soft cottage wash over cut-out paper,
  light hatching only in a band inside the outline, and the label straight on the calm wash. No inner label patch.
- **Icon button** (back, heart, plus, minus). A round paper cut-out, outline only, 44 dp hit area, one style for all.
- **Chip.** A straight tag (see "Buttons and what they mean").
- **Tag and page title.** Rounded paper tag, one calm outline, clean punched holes (a small ring). Each string ends
  exactly on a hole centre. The page title has two holes, 22 dp in from each side, and a string from each up to the
  page top. A name tag has one hole at the top centre. Tags, icon buttons and all small pieces of the night set have
  no paper-edge sliver (only cards and notes do).
- **Text field.** A paper strip with a pencil underline (not a box), the search icon at the start.
- **Bottom bar** (owner pick B, 2026-12-19; it supersedes the index tabs of D2, which are dropped). A short torn paper
  strip, at most 300 dp wide, floating 10 dp above the bottom edge over the page stack. The top edge is torn (a rough
  lighter fibre layer under it, no pencil line there); the sides and the bottom are scissor cut with a two-pass
  pencil line; flat paper-edge sliver, faint grain. Three slots: My mugs (lamp), Missing (heart), Overview
  (spruce), each a pencil icon over its label. The chosen item is a die-cut sticker disc in its tint, hatched in a
  ring at the edge, with a 3 dp paper margin, a pencil line and a flat shadow (3, 4), popping 18 dp above the strip;
  its icon rises into it with one overshoot when tapped (a transform only; reduced motion: it jumps). The others are
  bare icons with `inkSoft` labels. Each slot is at least 48 dp; a label wraps to two lines and the strip grows. Day
  and evening have their own set of colours. The strip is the only torn edge in the app; cards keep their scissor
  cut (`BookTabs`, `TornStripPainter`, `StickerDiscPainter`).
- **Ghost mug** (owner, 2026-12-21). There is no floating scan button: the shelf adds with its "Camera" and "Find a mug"
  buttons and with the ghost mug, and the header has no button on the left. Pages keep no extra room at their foot.
  The ghost mug (`GhostMug`) is the last spot of the shelf, after the last mug (a new step of its own when the
  last step is full): a faint dotted pencil outline of a mug with a plus on it, in the cell of a shelf mug, with
  "Add a mug" printed under it where a name goes. It reads as room for one more. A tap opens a note flap with two big
  buttons, "Show a mug to the camera" and "Find by name" (each an icon, a title of 19 dp and a line of 18 dp), and
  Cancel; the name opens Find a mug. The choice is the same whether the camera has what it needs or not; without it the
  camera's line says what it needs and how big. On the empty
  shelf it is the only mug, between the cat and the dog.
  Every way to find by name (this choice, the empty shelf, the camera's download page, the shelf's and Missing's
  "Find a mug") opens that one page, and Back returns to where the user was. Its "Add with the camera" also works
  before the download; asked from there, the download page's "Find by name" goes back to it.
  There are no first-run tips: the empty shelf explains itself with its heading and two worded buttons (owner: tips
  are a sign of a design that is not clear).
- **Ribbon bookmark.** Settings on Home: a lavender ribbon with a notched end hanging from the top edge, a 32 dp gear
  with the word "Settings" under it, at least 60 x 96 dp and wider for a longer word (`RibbonBookmark`).
- **Dog-ear.** Back on every pushed page: the top-left corner folded over, at least 80 x 64 dp, active to the very edge
  of the screen, a 32 dp arrow with the word "Back" (`DogEarBack`).
- **Words on pieces.** Tabs, ribbon and Back use 16 sp, grow to about 21 dp on screen, stay on one line and shrink
  rather than break (`cappedTextScaler`). Tab icons are 32 dp; the strip uses the page width (at most 480 dp).
- **Sticky note.** Near-square note in a tint, radius 2 dp, a strip of drawn tape or a pin on top, fixed tilt between
  minus 2 and 2 degrees per note. Hatching of its own tint along the edges only, so the middle stays clean for text.
- **Badge.** A small lamp-hatched circle with a pencil outline ("x2").
- **Navigation.** The bottom bar, the ribbon and the dog-ear are the only navigation. They replaced the sticker back
  and settings buttons: no side tabs, no floating medallions.
- **Divider.** A single wobbly pencil line, short of the edges.
- No gradients and no blur anywhere. Shadows only as flat, hard-edged shapes (painted paths or baked masks, one
  fixed ink alpha; D4), never blurred and never a `BoxShadow`. Depth comes from standing pieces, their flat shadows,
  paper edges and overlap.

## 6. Type

- Titles, the page tag and big numbers: a hand-lettered font. First choice Patrick Hand (SIL Open Font Licence);
  backup Kalam 700. Body, labels, mug names: Nunito 600, 700 and 800.
- Hand-lettered text at 20 dp and up only. Nothing smaller than 20 dp uses it.
- Bundled in `assets/fonts` (owner decision 2026-12-09): Patrick Hand and Nunito (variable, wght 400 to 800), both SIL OFL 1.1,
  cut to Latin glyphs. `tools/fonts/make_fonts.sh` rebuilds them. The theme sets the families; widgets never name a font.

## 7. Icons

Our own set of pencil icons (Set B3, `tools/icons/gen_icons.py`, which writes `lib/ui/icons/pencil_icon_data.dart`; never
edit that file by hand). No Material icons in the finished app.

- One ink outline carries the shape. Colour is a flat tint. Stripes (20 degrees) only in the mug and the full heart.
- Three sizes only, `AppIconSizes`: small 24 dp (beside text in a chip, button or row), medium 32 dp (an icon tapped by
  itself), large 48 dp (dialogs and pictures). The line lands at 1.6, 2.1 and 2.4 dp. Two drawings, switched at 40 dp.
- One meaning per picture: heart = wishlist; the dashed mug = not yet owned; the green disc with a tick = owned.
- Disabled: all strokes in `inkDisabled`, the tints at half of it.

The set: overview, settings, wishlistOutline, wishlistFilled, owned, back, forward, search, mug, missing, lock,
shuffle, plus, minus, close (camera screens), touch, camera.

## 8. Doodles

Small drawn touches only where they mean something:

- a steam curl over a mug that was just added,
- stars around the wishlist heart when a tap fills it, once (`PencilStarBurst`, under 300 ms; none under reduced
  motion), never as a static doodle,
- a sleepy mug on an empty shelf,
- a tiny doodle per settings note (mountain for Look, box for Backup, cup for Collection, globe for Language, book for
  Catalog, frame for Pictures, flower for Thanks, letter for About). `PencilDoodle.note(PencilDoodleKind.mountain)`
  and so on, `PencilTokens.noteDoodleSize` (30 dp): ink lines with one or two small paper plates, one cached picture
  each. They are labels, one per note, and do not count against the limit below.

At most three of the other doodles (steam, stars, sleepy mug) on one screen (`PencilTokens.doodlesPerScreen`).

No doodle borders, corners or dividers.

## 9. The shelf

- Each shelf row is a V-fold step: a pop-up piece standing on its base hinge, a top face of 12 dp and a front lip of
  11 dp, pencil wood with plank-coloured hatching, two nails, a flat shadow on the floor. Drawn by the painter.
- Three die-cut mugs stand on each step on a phone, each in a slot line: the mug cut out along its outline with a
  3 dp white margin (D7). A photo mug sits on a small white print with a 3 dp border until a cut-out mask exists.
- Catalog pictures are cut at the china itself (owner, 2026-12-21; this replaces the beige paper margin for them): no
  paper round the mug, the handle opening open, a thin graphite line, stronger on the shadow side, so white china shows
  on cream paper. Every mug body has the same height and stands on the same row. The app draws the small hatched shadow
  under the foot (`paintFootShadow`), the same one under a placeholder mug. At night the china is only a little
  dimmer and warmer (`BookTokens.chinaNightTint`). The user's own photos keep the paper margin.
- The mug name is printed under the step, two lines at most, an ellipsis after. No hanging name tags. Extra copies:
  the lamp badge. The newest mug's steam curls once.
- The placeholder mug is a pencil mug drawn in the series colour (owner decision P). Its look comes from its place in
  its series in name order (`MugPicture.seriesRank`): the pattern steps plain, band, dots, stripe, and after every four
  the shape steps on, so the first twelve mugs of a series all look different. Two mugs of one series side by side
  therefore differ in any subset and sort order, as long as the series has twelve mugs or fewer between them. A
  catalog update that adds a mug earlier in the name order moves the later ones on by one look. Nothing about a
  mug's look depends on its neighbours once the shelf and lists stop passing the old colour step (R5-B follow-up).
- Overview series rows: one picture per mug of the series on a plank, 76 dp (three to a row on a phone), the mug's own
  picture (the user's photo of an owned mug, else the pack picture, drawn like a shelf cut-out), greyed while the mug is
  not owned. A mug with no picture keeps the pencil mug (filled when owned, the outline when not).
- Empty shelf: one step, a sleepy cat and a sleepy dog curled on it (a tap wakes either) with the ghost mug between them, and above it the heading "Add your first mug" with the buttons "Show a mug to the camera" and "Find by name". The pictures offer stands under the buttons while the mugs are drawings; the same panel is at the top of Missing.
- The question about the pictures ("Mug pictures too?") is a note dialog: a red "Get the pictures, {size}" and a white "Not now", asked once (SPEC, "Getting downloads").

## 10. Motion

Motion never blocks input: the user can tap the moment a transition starts, and a moving piece takes taps at its
resting place. Transform and paint alpha only. Respect the system's reduced-motion setting: then a page change is a
150 ms fade of the page, with no fold, no rise, no lean and no parallax; critters are drawn still (a tap dips one in a 150 ms fade) and chosen options
still stand (shadow, no motion).

**Timing rule** (owner, 2026-12-21): a transition takes at most about 350 ms, stays calm, never blocks a tap and
never loops. Paper only moves flat or turns on an edge; shadows are flat ink at the one shadow alpha
(`BookTokens.shadowAlpha`, 18 % day, 26 % night), never blurred, never a blended layer.

| Transition | Where | Length | What |
|---|---|---|---|
| Page turn | Home tab change (`BookTurnSwitcher`, `PageCurl`) | 300 ms by a tap; by a finger as long as it likes, then about a third of a second | the page turns over the spine on the left. Forward, the page being left folds over from its loose corner; back, the earlier page comes back from the left and lies down. The back of the sheet is cut-out paper (`AppColors.card`) with the page's own print faint and mirrored (13 %), two flat bands at the bend, a pencil edge and flat shadows. No stripes |
| Paper slide | every pushed page but the mug (`BookTurnRoute`) | 240 ms | the new page slides in from the right over the old one, which drifts 22 % left; a 7 dp flat shadow band and a pencil line on the new page's leading edge; pop runs it backwards |
| Flipbook flick | special moments only: a scene picked on Scenery, a milestone stamp (`FlipbookFlick`) | 320 ms | the old page and two loose sheets (the new page faint on them at 30 and 40 %) turn on the spine 70 ms apart |
| Mug flight | mug detail (`MugFlightRoute`) | 280 ms in, 240 ms back | unchanged, see below |

**Page change** (`BookMotion`):

| Phase | Start to end (ms) | What | Curve |
|---|---|---|---|
| Tab spring | 0 to 180 | the tapped tab rises 8 dp, one overshoot | `Cubic(0.22, 1.2, 0.36, 1)` |
| Page turn | 0 to 300 | the page turns whole (it does not fold flat first) | ease in and out, sine |
| Stand up | 80 to 300 | forward only, under the turning page: wall, strips, then floor pieces by row, back to front, each 160 ms; the step between starts shrinks so all fit. Going back, and by a finger, the page comes in standing | pop curve, one overshoot |
| Gag | 200 to 300 | a critter pops and hops once, steam curls once; at most one per change | spring, one bounce |

- The shown page takes taps from 0 ms, at its resting place, also while it is still turning. A touch on a running
  turn stops the page under the finger. Lifted again, it was a tap: it does its work and the turn runs on. A tab tap
  starts the next change at once.
- The spine never lets go: of the two pages the earlier one is always the leaf that turns, forward and back.

**Turning by finger** (`PageDrag`, `PageDragRecognizer`; owner, 2026-12-21). An extra, never needed: the tabs do all
of it and stay as visible as ever. No hint, tip or text about it anywhere, and no page moves by itself to show it.

- The loose corner comes to the finger within 48 dp of travel and stays under it (the top corner when the finger
  starts in the top 36 % of the page). Going back, the fold moves as far as the finger. Stop, push back, flick or
  catch it at any time.
- It must not happen by accident, so scroll, tap and long press go first: a turn starts after 24 dp sideways (a
  scroll starts and a tap ends at 18), at least twice as far sideways as up or down, and not from a finger that
  rested 0.5 s or went up or down first. One finger. Never from the strips at the sides that belong to the
  phone's Back gesture, nor from the tabs.
- Let go, it turns when the finger went 28 % of the width (90 to 140 dp), or flicked (500 dp/s over at least 56 dp).
  Less, or moving back at the end, and it settles back on a critical spring, no bounce.
- The tabs show the new page the moment the finger lets go, not when the page lands. Then one light tick
  (`HapticFeedback.selectionClick`); a tab tap has none.
- Before the first and after the last page the corner gives a little (at most 9 % of a turn) and drops. No empty page.
- Paint: no page is built or laid out while it moves. The page below is live; the leaf is one picture of the screen,
  let go when it lands. While a finger holds it and something still moves (a pressed mug, a pet), it is drawn live.
- The bird that is out flying goes home when its page is turned away.
- Reduced motion: nothing follows the finger; the same swipe changes the page with the 150 ms fade.
- Screen readers get no swipe action: the tabs are the way.
- Only pieces on screen when the change starts move, at most 16 (`BookTokens.maxMovingPieces`); the rest stand at
  once, and pieces scrolled in later never animate.
- Pushed pages (`BookTurnRoute`): the paper slide. The new page is live (moved, never scaled, no snapshot) and
  stands up as it slides in, so the push ends with the slide. The old page folds flat in the first half of the slide
  (its route's secondary animation) and drifts left; under the mug flight it does not drift. Pop runs it backwards
  and the old page stands up again. A tap on the sliding page jumps the slide to its end.
- Flipbook flick (`FlipbookFlick`, `FlickMotion`): every routed screen can play it; it keeps one picture of the
  page just before the change. The new page is live under it from 0 ms and takes every tap; a tap jumps the flick to
  its end. The milestone flick plays once, when the "Owned" slip with the stamp shows.
- Reduced motion, all three: a 150 ms fade of the page (the flick: the old page fades out), nothing moves.
- Mug detail keeps the mug flight (`MugFlightRoute`): the mug lifts off, flies on an arc and lands, then the spread
  stands up around it. 280 ms in, 240 ms back.
- Gags (D8): one critter on about one change in three (`pencilHash(pageKey, turnCount) % 3 == 0`), at a spot the page
  names. Never on the first frame of a cold start.
- Text never moves in 3D. A moving kit piece draws from one raster while it moves: a `StandUp` whose piece the plan
  moves turns on the `PencilImageTier` above it, and the kit widgets in it (also behind a `PencilPressable`) draw from
  `PencilImageCache`, one image per look and size. A piece with text uses a snapshot. At rest, and for pieces past the
  cap, it draws its picture. The rasters are let go when the change ends, on memory pressure and on a platform
  brightness change.

| Other motion | What it does | Timing |
|---|---|---|
| Sticky note, dialog flap | unfolds down around its top edge (X axis); later folds away | 220 ms in, 180 ms out |
| Mark a mug | the piece hops (scale 1 to 1.12 to 1) and the heart pops | 200 ms |
| Press | the piece rises 2 dp and its sliver grows, springs back | 90 ms, 180 ms |
| Paper lift | at the end of a scroll the floor sheet, hinged at the spine, lifts its free edge up to 8 dp under the finger (flat shadow under the edge grows 4 dp), then settles (on iOS it follows the bounce; a page shorter than the screen does not scroll, so it does not lift); no stretch or glow; none under reduced motion | follows the finger, settles in 200 ms (`BookTokens.lift*`, `AppMotion.liftSettle`) |
| Sign swing (easter egg) | tap the title sign: it swings once about its strings (rotation only); five taps in a row (each within 2 s) squash it over to its back "Back soon, gone for coffee" for 2.5 s; reduced motion: no swing, a 150 ms fade | 290 ms swing, 220 ms turn |
| Rubber stamp (easter egg) | at 25, 50, 75, 100, 150, ... owned mugs the "Owned" slip gets a red stamp ("No. 50") that thumps down once the slip is up (scale 1.4 to 1, tilt 8 degrees to rest); once per milestone (`AppSettings.stampedMilestone`); reduced motion: stamp shown with the slip, no thump | 180 ms |
| Bookplate (easter egg) | pulled down at the top of the Shelf (64 dp; bouncing or clamping physics, neither is changed) a card slides out from under the title sign and back when the finger lets go; reduced motion: fades in, stays 1.5 s | 220 ms in, 180 ms out |
| Pet reaction | a tap on a critter (cat, bird, dog; `PetCritter`) plays its small move once, in key frames of a pose of the same cut-paper picture (`PetMove`, `CritterPainter.pose`): the cat opens an eye, flicks its tail and an ear; the bird tilts its head, leans to peck and hops; the sleeping dog twitches an ear and lifts its tail; the sitting dog wags and twitches an ear; the sitting cat hops 6 dp. The same move plays once when the page turn that popped the critter in (the gag) has finished. Never loops, no idle moves. Each critter is a labelled button of at least 48 dp ("Cat. Double tap to wake it."), clear of the title sign, the sky and the tabs. Reduced motion: no move on a page turn; a tap dips the critter in opacity and back | 700 to 900 ms, key frames 150 ms apart; 150 ms dip |
| Bird flyby (easter egg) | five taps on the perched bird on the Shelf, each within 2 s of the one before: it crouches, flies on one arc over the page (in the root overlay, with its own flat shadow) and lands on the handle of a mug of the shelf that is on screen (`FlybyTarget`), sits 3 s with a tilt of the head, and hops back. With no mug on screen it hops on the spot. Taps in the sky stay with the sparkle sky. Reduced motion: it fades out on the perch, fades in on the handle, sits, fades back (`FlybyPlan`) | 4.8 s in all; 150 ms fades, 3.6 s |
| Sticker peel (easter egg) | a tap on the tab that is already chosen wobbles its sticker disc about a corner (about 18 degrees, nothing else moves); five taps within 1.2 s each lift it off for 0.4 s and press it back; reduced motion: the disc dims for 150 ms | 220 ms wobble; 250 ms off, 200 ms back |
| Sparkle sky (easter egg) | a tap on the sky of the Shelf sends up a small paper star burst at the finger (one at a time); five taps within 6 s glide a star across the sky; never on the front strip; reduced motion: the star appears and fades in place, no glide | 260 ms burst; 290 ms glide |
| Sponsor name (easter egg) | a tap on a name on the Sponsors page sends up a small star burst from the name; reduced motion: fades in place | 260 ms |

## 11. Voice

Warm and cosy, short, no puns. Buttons stay plain verbs.

| Moment | Text |
|---|---|
| Empty shelf | Add your first mug |
| Marked owned | On the shelf! |
| Added to wishlist | Added to your wishlist. |
| Backup done | Tucked away safely. |
| Catalog updated | New mugs have arrived. |
| Something failed | That did not work. Your mugs are safe. |

## 12. Settings: the contents page

The inside cover. Text size and language are chip groups on the first page; every other group is one line with a small
doodle, its name, its state in words and a forward mark, and opens a short page of rows split by pencil rules. The
doodle gives its room away at large text. Text size has four steps: Compact (0.87 of Normal, so more fits; text is
never drawn under 0.85 of its base size), Normal (the default), Large (1.15) and Extra large (1.3). At Compact the
48 dp targets are drawn about 42 dp. Choices with 2 or 4 options are inline chips; longer lists (scenes) open
their own page.

## 13. Performance

- Drawn paths are built once per element size and seed, cached, and reused. Nothing is re-wobbled per frame.
- The scene is one fixed stack of at most 6 images. Lists scroll over the sky and middle layers without repainting
  them (`RepaintBoundary` around the scene and around the list).
- No `saveLayer`: washes are plain filled rectangles with alpha, cut-outs are solid shapes, hatching is plain strokes.
- Hatching for many items (500 mugs) comes from a few cached patterns per colour and size, not per item.

## 14. Assets and where they live

| Asset | Path | Made by |
|---|---|---|
| Icons (SVG) | `assets/ui/icons/<name>.svg` | `tools/pencil/icons.py` |
| UI kit (SVG): frames, buttons, chips, notes, tape, pin, plank, tag, badge, nav strip | `assets/ui/kit/<name>.svg` and the night set `<name>-dark.svg` | `tools/pencil/kit.py` |
| Doodles (SVG) | `assets/ui/doodles/<name>.svg` | `tools/pencil/kit.py` |
| Grain tile (WebP or PNG) | `assets/ui/grain.png` | `tools/pencil/grain.py`, committed by the owner |
| Tall sky and strips | `assets/scenes/<id>/` | `tools/pencil/compose_scenes.py`, committed by the owner |

The SVGs are the visual reference and the prototype's art. The Flutter app draws the same shapes with painters
following section 3; it does not ship an SVG renderer.

## 15. What this guide changes elsewhere

- `AGENTS.md` theme rules still say "sticker outlines" and "flat style": they become cut-out paper with pencil
  outlines and hatched fills (`AGENTS.md` now points here).
- `docs/SPEC.md` section 3: the timing rule in section 10 stands (page turn under 300 ms, pop-up settled within 300 ms after).
- Issue 8 (theme): tokens from sections 3 to 6.
- Issue 12 (scenery): add the `diorama` block, tall sky and strips; the header becomes the full-page scene.
- Issue 26 (settings): the note pad, pencil icons.
