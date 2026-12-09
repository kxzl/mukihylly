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
- **Button.** Button 1: one pill, a soft cottage wash over cut-out paper, light hatching only in a band at the edge,
  the label straight on the wash. Not the underline button, not the stamp.
- **Card edge.** Card 1: scissor cut, a gentle wobble on a rounded rectangle, a pencil outline and a solid paper-edge
  sliver. Not torn paper, not photo corners.
- **Navigation.** Nav 1: a short paper strip (about 290 dp) floating just above the bottom edge with a torn top edge, over the front layer, three pencil icons
  with labels. Not index tabs on the side, not floating medallions.
- **Page title.** Title 1: a paper tag hanging from two strings at the top of the page. Not bare cut-out lettering,
  not a ribbon.
- **Line weight.** Line 2: pencil, 1.4 dp, two passes. Not marker (2.2 dp), not fine pen (1.0 dp).
- **Dark mode** is the same design with the evening scene and the night kit (the board's suggestion D was A at night,
  so it is not a separate look).

Lighter chrome (owner, 2026-12-07, "reveal more of the beautiful backgrounds"): the interface must not hide the scene.
Big paper pieces (cards, tiles, name tags, search, nav) are about 88 percent opaque, so a little of the scene shows
through, while text keeps its contrast on the paper. Small pieces (buttons, chips, tags, icon buttons, sticky notes)
stay solid. Cards are smaller, with wider gaps; list cards sit loosely, pushed left and right in turn; planks are
inset from the edges; the page title is a small hanging label (75 percent of the kit tag), the search strip is short
and the navigation is a short strip (about 290 dp) floating above the bottom edge, so the front layer shows beside
and under it.

The kit, icons and doodles in `assets/ui/` and the scenes in `assets/scenes/` already match these choices.

## Hybrid pencil kit (2026-12-09)

The owner chose the hybrid direction of the art director's page "Mukihylly art direction, 2026-12-09" (experiment
06): cut-paper bodies, a tapered two-pass pencil hand, printed-book details and one faint tooth tile, all drawn live
by cached Flutter painters. Where this section and sections 3 to 5 differ, this section wins. The code is
`lib/ui/pencil/`; every number below is a named constant in `lib/theme/app_theme.dart` (`PencilTokens` for both
themes, `PencilStyle` for what differs at night, `AppMotion.press*` for the press). Widgets read only the theme.

**Kit.** `PaperPage` (paper plus grain), `PencilCard`, `PencilButton` (primary and secondary), `PencilChip`,
`PencilSwitch`, `PencilTextField` (a real `TextField`), `PencilStickerButton`, `PencilTag` (name tag on a string),
`PencilBadge`, `PencilPlank`, `PencilMug` (placeholder cut-out), `PencilSignTitle` (the page title on two strings) and
`PencilNavStrip`. The web preview shows them all in light and dark at `#/kit` (`tools/preview.sh <port> /kit`).

**Round 2 pieces** (art pass 2026-12-09, `#/kit2`):

- `PencilButton(glyph:)` and `PencilChip(glyph:)`: a pencil icon before the label; on a chip it takes the tick's place
  in both states (the wishlist heart: outline off, filled on).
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
- `SubPage(backdrop:)`: the session's scene behind every sub-page. `scene` (Mug, Overview) shows the full diorama;
  `washedScene` (the default: Settings, Scenery, Say thanks, About, My photo) lays a flat paper wash at 45 % plus the
  grain over it; `paper` is plain paper. Without a scene session (widget tests) it is plain paper. The scene of a
  sub-page stands still where Home's scene stood when the page opened (`SceneSession.scroll`), so a fade or a page
  turn shows each strip in one place and nothing jumps when the page lands or leaves.
- The sign title follows the system text size only up to 1.3. A long title is set smaller until it takes at most two
  lines and its widest word fits on one line (no break inside a word), but never smaller than the same title at text
  size 1.0, which itself stops at 20.
- `PencilNote` tilts only its paper, 0.3 to 0.6 degrees; text and buttons on it stand straight. The dialog note
  plays from a snapshot while it fades in or out, and moves up above the keyboard.

**Round 4 pieces** (art pass 2, 2026-12-09, `#/kit2`):

- `PencilSectionTitle(text, onScene: true)`: the title on a non-hanging paper tag, for a title over the scene or the
  washed scene (Overview, Scenery, Say thanks). It wraps within its parent at large text sizes.
- `PencilStarBurst(filled: on, child: heart)`: three lamp stars pop round a heart once when a tap fills it, in 260 ms
  (scale, rise and fade: transform and opacity only). Never on the first build, never when the heart fills from
  elsewhere (an undo or a sync right after a tap), never under reduced motion. The stars are drawn in the overlay,
  so a clipping card or row does not cut them. There are no static star doodles anywhere.
- `SceneThumb(sceneId:, style:)`: the scene's own art (sky and strips, the evening art at night) as a tiny diorama in
  the photo plate, each picture decoded at plate size. Flat colours only while the scene list loads.
- Placeholder mug (`MugPicture`): colour by series, so a series reads as one family (a mug with no series by its
  id); pattern and shape by its place in its series (`MugPicture.patternOf`, `shapeOf`; owner decision P). Not yet
  in effect on every screen: the shelf, Not yet owned and Mug detail still pass the old colour step
  (`placeholderSlot`, `placeholderSlots`) until the R5-B follow-up removes it.
- `PencilChip(selectedTint:)`: the selected wash, lavender by default; spruce on a lavender note.
- `PencilDoodle.note(kind)`: the eight tiny note doodles of section 8.
- `SceneFront`: the front layer in front of the page body (section 2). No page draws it yet; Mug and Home turn it
  on in the R5-B follow-up.
- The nav strip is opaque paper, rim and core: the list slides under it and nothing shows through.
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
| Rim | big pieces (cards, fields, nav) 88 % opaque around a solid core 9 in from the edge; the nav strip fully opaque with a lighter line (60 % / 55 %, one pass) |
| Wash | primary button 45 % / 50 % cottage, chip 40 % / 45 % lavender, tag 60 % / 85 %, badge 75 % / 92 %, switch 50 % / 70 % |
| Hatch | minus 20 degrees, spacing 3.1, width 1.35, alpha 62 % (plus 10 points at night), 1 to 3 pieces, 12 % of ends short. Mugs: from 42 % of the light diagonal, cross at plus 40 degrees from 62 % at half alpha. Bands: button 7, chip and tag 4.5 |
| Plank grain | minus 1 degree, wavelength 130, amplitude 0.3, 2 layers, front band 10. At night the wood, edge and grain are about 25 % darker than by day, so the plank no longer outshines the mugs |
| Tooth | one 256 px tile made in code after start (isolate, never awaited before `runApp`), tinted once per colour into its own image and drawn with a plain image shader, never a colour filter. Ready from an idle task, so its one repaint never lands in an animation. A failure logs and keeps plain paper. 0.6 dp per tile pixel. Knock-out over hatch bands 8 % / 12 %. Mug plates 5 % / 6 % in a tint 35 % / 6 % toward the card, never bare paper (at night a darker speck reads as pitting on a yellow mug). Ink grain 6 % / 8 % at its peak |
| Off-register | plate offset (1.2, 0.9), jitter 0.3, never over 1.6. Mugs, coloured icons, tags, badge, washes. Never text |
| Rotation | cards 0.6 to 1.2 degrees (0.3 to 0.6 with text; a note tilts its paper only), tags 2 to 4, badge 2.5 to 3, buttons and fields 0, from the list-index hash |
| Highlight | one unfilled stroke 3.6 wide, 46 % of the mug height, on the lit side: paper by day, the mug colour 25 % lighter at night |
| Calm area | solid paper 8 beyond the text box at the sides and 6 above and below; button labels at least 8 inside the hatch band |
| Press | the piece rises 2 and its sliver grows by (2, 3) in 90 ms, springs back in 180 ms with one small overshoot. Reduced motion: nothing moves, the sliver jumps. Each pressable is its own repaint boundary. The one exception to "text-bearing motion plays from a snapshot" (`research-popup-animation.md`): a 2 dp translation only, under 300 ms, so the label moves live and its glyphs are not rasterised again. Any scale or rotation on text needs a `SnapshotWidget` |
| Cache | one picture per kind, shape, colour, size bucket (4 dp; tags 16 dp of width), seed and theme, never per mug id; at most 192, least recently used out. 500 mugs need about 53. Emptied on hot reload (debug) |
| Large text | pieces grow with the text: buttons, chips, tags and the field from a minimum height; the nav strip up to 1.4 times as wide, then a label shrinks to fit; the sign title wraps at word breaks. Never clipped |

**Do:**

- Build screens from the kit widgets and the theme; add a token before a number.
- Keep text as real `Text` on calm paper, Nunito below 20 dp, Patrick Hand from 20 dp.
- Give each list item its index, so cut, seed and tilt stay put on scroll.
- Measure contrast on the rendered pixels (`test/ui/pencil/contrast_test.dart`): body 4.5:1, hand lettering 3:1.
- Keep every tap target at 44 dp or more, with a label for icon-only pieces. A tappable `PencilCard` needs a
  `semanticLabel` (debug assert); `PencilSwitch` always takes one.
- Pass palette colours from `context.pencil.colors` (snapped to light or dark), not `context.appColors`, which
  blends through the theme fade and would record a picture per frame.
- Leave about 4 dp of room around a pressable: the focus ring draws up to 3.5 dp outside it, and a parent clip
  cuts it.

**Do not:**

- Full-strength speckle, white specks on colour plates, or a mottled page.
- Wavy or torn card edges; torn is for the nav strip's top edge only.
- A cross-hatch mesh over a whole fill, or dense scribble.
- Hatching or specks behind a label; red titles or red decoration (red is for tapping).
- A button made of two shapes, gloss ellipses or highlight bars.
- Hand lettering under 20 dp; text baked into a picture (the sign title is real `Text`, a small tilt per word).
- A tappable child inside a tappable card: it merges into the card and a screen reader cannot reach it.
- `PencilStyle.copyWith` in a build method: the cache keys on the style instance.
- `Opacity`, `saveLayer`, `ShaderMask`, filters, blur, `BoxShadow` or anti-aliased clips. The kit has a test that
  fails on any of them (`test/ui/pencil/guard_test.dart`).
- Animations other than press-and-lift and the switch thumb inside the kit; anything that repaints per frame at rest.

## 1. The idea

The app is a pop-up picture book drawn in coloured pencil. Each page is a small diorama: the session's scene stands
behind and in front of the interface, and the interface itself is cut-out paper standing in that scene. Every UI
element looks drawn by hand with pencil, in the same hand as the scenes.

- **Scene as stage.** The scene fills the whole page. Its layers stand at different depths, and the UI sits between
  them: sky behind, hills and trees in the middle, the paper UI in front of those, a foreground layer (grass, rocks,
  snow) in front of the bottom edge of the UI.
- **Paper cut-outs.** Cards, buttons, chips, tags, the shelf and the navigation are pieces of cream paper with a
  scissor-cut edge and a pencil outline. Text always sits on paper, never straight on the art.
- **Coloured pencil.** Lines are graphite, wobbly, with small overshoots at corners. Colour is hatched, like the scenes.
- **Sticky notes** stay for things outside the story: toasts, confirmations, reminders, settings groups.
- **Whimsy in moments.** The spec's "few taps, no clutter" rule wins over decoration.

### Storybook feel (owner, 2026-12-07)

Lean toward classic mid-century Nordic storybook illustration, in our own hand:

- Fine lines, like a soft pencil or a dip pen, not a marker. Shade with light cross-hatching, not solid fill.
- Colour as soft, flat, slightly see-through washes in dusty pastels, with plenty of cream paper left bare.
- Round, soft, friendly shapes. Slight imperfection, never sloppy.
- Motifs from the archipelago and the countryside: sea, islands, birches, lanterns, verandahs, starry nights.
- Never: characters, creatures, buildings or motifs from any existing book series or franchise, nor copies of a
  known illustrator's drawings. The `AGENTS.md` rule on licensed art and names stands.

Book map:

| Kind | Screens and elements |
|---|---|
| Diorama page | Shelf, Not yet owned, Overview |
| Pop-up spread | Mug detail: the mug cut-out stands up in the middle of the scene |
| Sticky note | Toasts, confirmations, reminders, the rating prompt (issue 27) |
| Note pad on the inside cover | Settings: each group is one pinned note, over a paper wash of the scene |
| Note tucked in the back | About |

## 2. The diorama page

Back to front:

| Depth | What | Source |
|---|---|---|
| D0 | Sky, full page, opaque | the scene's tall sky (`sky-tall.webp`) |
| D1 to Dn-1 | Middle layers (hills, trees, house), anchored to the lower half | the scene's cropped layer strips |
| UI | Paper cut-outs: title tag, search, tabs, shelf, cards | drawn (section 5) |
| Front | The scene's last layer (grass, rocks), across the bottom 10 to 14 percent of the page | a layer strip |
| Top | Navigation strip and sticky notes, over the front layer | drawn |

Rules:

- Lists scroll on the UI plane, between the middle layers and the front layer. The scene layers move with scroll
  parallax, driven by the user's scroll and by nothing else: each layer shifts a little less than the one in front of it.
  Off under Reduced motion. No tilt (no gyroscope or accelerometer effect). Decided 2026-12-09.
- The front layer never covers text or a tap target when the list is scrolled to rest. It overlaps only margins and
  the bottom of the last card. It never takes taps (it is not hit-testable).
- How a page builds it (owner decision Q, 2026-12-09): one `Stack` that fills the page with
  `SceneBackdrop(layers: SceneLayers.back)` (sky and middle strips), then the body inside a `SceneFrontInset`, then
  `SceneFront` (the front strip and any after it), then the nav strip. The page owns one `SceneFrontExtent` and
  gives it to both. `SubPage(backdrop: SubPageBackdrop.scene, front: true)` does all of this; Home will use
  `SceneScrollHost(layers: SceneLayers.back)` and place the rest itself. Until the R5-B follow-up no page asks for the
  front, so every page still draws the whole scene behind it. The front is the same picture as before (no extra
  decode), on its own `RepaintBoundary`, under `IgnorePointer`, with no opacity or filter layer; it stands up with the
  back layers and does not slide. Its height follows the page width (a strip keeps its aspect). Where it would reach
  above 20 percent of the page height (`SceneDiorama.frontMaxReach`: tablets, landscape), it is decided at build time
  from the decoded strip sizes that the whole scene stays behind the page, with no front and no inset. Where it
  fits, its reach is measured after layout: a list under it adds `SceneFront.insetOf(context)` (or
  `pageBottomInset(context)` on Home, the larger of that and the nav strip's room) to its bottom padding. Washed
  pages keep the whole scene under the wash, with no front.
- One scene per session (issue 12). All pages of the session use it. The page title hangs from the top as a paper tag
  on a string.
- Light and dark each have their own version of every scene, never a dimmed copy (owner, 2026-12-07). Light mode
  shows the day version, dark mode the evening version: the same place at dusk or night, recoloured into the night
  palette (night sky of `#232838` to `#3A3F5C` with stars and a moon, landscape shifted to cool blue-violet, lit
  windows and lanterns in lamp yellow), with the same layers and positions, so a mode switch changes colour, not
  layout. A scene drawn at night (like the starry verandah) gets a day version the same way. No wash over the scene in
  either mode.
- Settings, Scenery, Say thanks, About and My photo: the scene under a flat paper wash at 45 percent (cream in light
  mode, night paper in dark mode; `PencilTokens.sceneWash`), so the notes read as the inside cover. This is the one
  wash allowed. Mug and Overview show the full scene; their text sits on cards, notes and tags.
- No text straight on a washed or full scene: titles go on a non-hanging tag (`PencilSectionTitle(onScene: true)`)
  or into their card. Contrast floors (`test/ui/pencil/round4_test.dart`): text on its card at least 4.5:1; by day
  the card's pencil outline at least 3:1 against the washed sky everywhere, and the card fill at least 1.25:1 against
  the washed upper sky (the art pass reference pixel; over pale clouds the outline alone separates the card); at
  night the cream outline at least 3:1 against the washed sky, and the moon at least 3:1 against the washed sky
  around it, so it reads as a moon, not a stain.
- Missing or broken scene: plain paper with the grain tile, no error.

### Scene assets

The existing layers are header-sized (720x440, layer 0 opaque, the rest transparent). The diorama reuses them:

- `sky-tall.webp`: layer 0 extended to a phone-tall page (720 wide, 1560 high) by continuing the sky upward. Composed
  by `tools/pencil/compose_scenes.py`, not drawn.
- `strip-<n>.webp`: layer n cropped to its visible box, so the app decodes only the pixels that exist.
- `scenes.json` gets a `diorama` block per scene: the sky file, and per strip its file, its anchor (`bottom`), its
  `y` offset from the page bottom as a fraction of page height, and which strip is the front layer.
- Decode budget: sky at half the screen's pixel size (it is soft), strips at screen width. Whole decoded scene under
  20 MB of RAM. Files: sky under 140 KB, all strips of one scene under 200 KB.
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

- Paper `#F6F1E7`, cut-out paper `#FBF8F1`, paper edge `#E2D8C3`. Night paper `#232838`, night cut-out `#2E3448`,
  night edge `#1B1F2B`, cream text `#F1EAD8`.
- Text: ink `#2E2A3A` on paper, `#F1EAD8` on night paper. Body contrast at least 4.5:1, measured on the paper, not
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

Night set (dark mode): every kit piece has a drawn night version (`<name>-dark.svg`), never a CSS filter or recolour
of the light one: night cut-out `#2E3448` fill, line `#F1EAD8` at 70 percent, second pass at 30 percent, accents lifted
about 10 percent. Pieces that carry text keep their own contrast: the main button is a deeper cottage wash (50 percent)
with cream text.

Sticky note tints: lamp `#F7E3A8`, lavender `#DEDCEE`, spruce `#D5E4D6`, heart `#F5D4D6`. Keep red and green apart on
one element. In dark mode, lift accents about 10 percent, except text-carrying fills (section 5, buttons).

## 5. Shapes

- **Cut-out card.** Cut-out paper fill, scissor-cut edge (gentle irregular curve, up to 1 dp off a rounded
  rectangle of radius 14 to 20 dp), pencil outline (section 3). Depth: a solid paper-edge sliver 2 dp below and
  1 dp right, in `paper edge`. A flat shape, not a shadow: no blur, no `BoxShadow`.
- **Button.** A pill cut-out, always ONE shape. Main buttons: a soft cottage wash (32 percent over cut-out paper),
  light hatching only in a band of 6 to 10 dp inside the outline, and the label straight on the calm wash (ink,
  8.3:1; in dark mode cream on the deeper wash, 7.0:1). No inner label patch. Secondary buttons: paper pill with
  pencil outline only.
- **Icon button** (back, heart, plus, minus). A round paper cut-out, outline only, 44 dp hit area, one style for all.
- **Chip.** Small pill cut-out. Selected: a soft wash in its colour, hatched at the edge only (2.5 to 4.5 dp), a pencil
  tick before the label, no label patch. Unselected: paper only.
- **Tag and page title.** Rounded paper tag, one calm outline, clean punched holes (a small ring). Each string ends
  exactly on a hole centre. The page title has two holes, 22 dp in from each side, and a string from each up to the
  page top. A name tag has one hole at the top centre. Tags, icon buttons and all small pieces of the night set have
  no paper-edge sliver (only cards and notes do).
- **Text field.** A paper strip with a pencil underline (not a box), the search icon at the start.
- **Tabs.** Paper tabs like book index tabs on the top edge of the list sheet. The active tab is taller and hatched
  lavender at the top edge only.
- **Sticky note.** Near-square note in a tint, radius 2 dp, a strip of drawn tape or a pin on top, fixed tilt between
  minus 2 and 2 degrees per note. Hatching of its own tint along the edges only, so the middle stays clean for text.
- **Badge.** A small lamp-hatched circle with a pencil outline ("x2").
- **Navigation.** A paper strip along the bottom with a torn top edge, over the front layer, pencil icons with labels.
  The only navigation: no side tabs, no floating medallions.
- **Divider.** A single wobbly pencil line, short of the edges.
- No shadows, no gradients, no blur anywhere. Depth comes from layering, paper edges and overlap.

## 6. Type

- Titles, the page tag and big numbers: a hand-lettered font. First choice Patrick Hand (SIL Open Font Licence);
  backup Kalam 700. Body, labels, mug names: Nunito 600, 700 and 800.
- Hand-lettered text at 20 dp and up only. Nothing smaller than 20 dp uses it.
- Bundled in `assets/fonts` (owner decision 2026-12-09): Patrick Hand and Nunito (variable, wght 400 to 800), both SIL OFL 1.1,
  cut to Latin glyphs. `tools/fonts/make_fonts.sh` rebuilds them. The theme sets the families; widgets never name a font.

## 7. Icons

Our own set of pencil icons, drawn with the recipe in section 3 (24 dp grid, about 2 dp lines, two passes, small
overshoots). Coloured icons (heart-filled, star) use the fill recipe. No Material icons in the finished app.

List: shelf, overview, settings, search, heart, heart-filled, star, star-filled, back, close, plus, minus, check,
camera, scenery, backup, export, import, picture, thanks, about, catalog, theme, motion, sort, currency, language,
chevron, shuffle, filter, trash.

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

- Planks are pencil wood: plank-coloured hatching along the grain, a darker pencil line at the front edge, two drawn
  nails. Drawn by the painter, not an image. They stand in the scene; the scene shows between planks.
- Mugs stand on the planks as cut-outs: the mug (picture or placeholder) on cut-out paper with a scissor edge and a
  pencil outline, three per plank on a phone.
- The mug name hangs below on a small paper tag with a pencil string. Extra copies: the lamp badge.
- The placeholder mug is a pencil mug drawn in the series colour (owner decision P). Its look comes from its place in
  its series in name order (`MugPicture.seriesRank`): the pattern steps plain, band, dots, stripe, and after every four
  the shape steps on, so the first twelve mugs of a series all look different. Two mugs of one series side by side
  therefore differ in any subset and sort order, as long as the series has twelve mugs or fewer between them. A
  catalog update that adds a mug earlier in the name order moves the later ones on by one look. Nothing about a
  mug's look depends on its neighbours once the shelf and lists stop passing the old colour step (R5-B follow-up).
- Empty shelf: one plank, the sleepy mug doodle and a line of text on a paper tag.

## 10. Motion

Motion never blocks input: the user can tap the moment a transition starts. Transform and opacity only. Respect the
system's reduced-motion setting: then every motion is a 150 ms fade.

| Motion | What it does | Timing |
|---|---|---|
| Scene rise | once per session at first show, as issue 12 (layers rise back to front) | as issue 12 |
| Page change | the scene stays; the new page swings in around its left edge (the spine) with perspective, a thin pencil edge line on the free edge while it turns, no shadow; pop runs it backwards; the page below stays still (what `lib/ui/motion/page_turn.dart` does; Q29) | 280 ms (`AppMotion.pageTurn`); the pop-up items then settle within 300 ms |
| Mug route | the mug cut-out is a Hero: it lifts off the shelf (a little bigger, tipped, a flat paper-edge sliver grows under it), flies on an arc into the detail page and settles with one small spring overshoot, while the page fades in under it; then the facts pop up. It flies back on pop, and a faint outline marks its spot meanwhile. Only the mug route does this; every other route keeps the page turn (Q29 amended 2026-12-09). What `lib/ui/motion/mug_flight.dart` does | 280 ms in, 240 ms back (`AppMotion.mugFlight`, `mugFlightBack`) |
| Pop-up | a cut-out rises from its bottom edge: scale from 0.9, from 4 degrees back to 0, opacity 0 to 1, overshoot `Cubic(0.22, 1.2, 0.36, 1)` | 220 ms per item, stagger shrinks so all items settle within 300 ms |
| Sticky note | flips down around its top edge (X axis), settles at its tilt, later peels off up and to the side | 220 ms in, 180 ms out |
| Mark a mug | the cut-out hops (scale 1 to 1.12 to 1) and the heart or tag pops | 200 ms |

The page turn is kept (owner, Q29, 2026-12-08), as built in the motion kit: the new page turns in and pop turns it
away, instead of folding the old page's cut-outs flat first. The scene does not turn with the page, so no layer
is redrawn per frame; the page is drawn from one snapshot while it moves. Only items on screen at first show pop up, never while scrolling.

## 11. Voice

Warm and cosy, short, no puns. Buttons stay plain verbs.

| Moment | Text |
|---|---|
| Empty shelf | Your shelf is waiting for its first mug. |
| Marked owned | On the shelf! |
| Added to wishlist | Added to your wishlist. |
| Backup done | Tucked away safely. |
| Catalog updated | New mugs have arrived. |
| Something failed | That did not work. Your mugs are safe. |

## 12. Settings: the note pad

The inside cover: the scene under a paper wash, one pinned sticky note per group in the note tints. Each note has a
hand-lettered title, a tiny doodle, and its rows as pencil-ruled lines. Choices with 2 or 3 options are inline pill
chips; longer lists (scenes) open their own note. On a lavender note a selected chip takes the spruce wash
(`PencilChip(selectedTint:)`), so the state shows by more than the tick; lamp is too light for cream text at night.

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
- Issue 26 (settings): the note pad over the paper wash, pencil icons.
