
## icons

`python3 tools/pencil/icons.py` (standard library only) draws the 31 pencil icons from simple primitives on a 24x24
grid with the recipe in `docs/design/style-guide.md` section 3. It writes `assets/ui/icons/<name>.svg` and the contact
sheet `assets/ui/icons/index.html` (every icon at 24, 48 and 96 px on paper and night paper). Output is deterministic
(seed per icon name). Pass icon names to rewrite only those SVGs. Edit the `ICONS` table to change a shape.

## compose_scenes

`tools/pencil/compose_scenes.py` turns the header-sized scene layers into phone-tall diorama assets (style guide
section 2, "Scene assets"). Python 3 and Pillow only (no numpy). uv is not installed, so use a venv:

```
python3 -m venv /private/tmp/claude-501/s/541945733703/scratchpad/venv
/private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/pip install pillow
/private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/compose_scenes.py [--only <id>] [--seed N] [--preview-dir DIR]
```

- Inputs: `assets/scenes/scenes.json` and each scene's `layer-0..n.webp` (720x440; layer 0 opaque, the rest cut-outs).
- Outputs per scene, in `assets/scenes/<id>/`: `sky-tall.webp` (720x1560, opaque), `strip-<n>.webp` (layer n cropped to
  its visible box, alpha kept), and a `diorama` block in `scenes.json` (`sky`, `strips[]` with `file`, `anchor`, `y`, `x`,
  `w`, and `front`). `y` is the strip's bottom edge above the page bottom as a fraction of page height (negative means
  sunk below the page). Existing fields and images are never touched; the block is replaced on every run.
- Sky: layer 0 sits at the page bottom, ground included. Pencil scenes get hatching resynthesised from the longest
  cloud-free band of layer 0 (random row chunks, random horizontal roll, 180 degree turn) over the continued top colour, fading to a lighter, calmer sky with more bare paper toward the page top (storybook feel).
  Ink scenes get flat colour. Clouds and stars of layer 0 are cut out and scattered over the new area.
- Front layer (the last): if taller than 14 percent of the page it is shifted down (negative `y`) so only its top
  14 percent shows. A narrow layer cut off by its top edge (a post) is extended up to the full page height instead.
- Budgets: sky under 140 KB (WebP quality drops from 80 in steps of 5 until it fits), all strips of one scene under
  200 KB (quality 80, method 6; lowered the same way if needed).
- Previews: `<id>.png` and `<id>-ui.png` (390x844, grey placeholders for title tag, cards at 20 to 85 percent, nav strip)
  in `--preview-dir` (default `/private/tmp/claude-501/s/541945733703/scratchpad/scenes`). Output is deterministic per
  seed.

## kit

`python3 tools/pencil/kit.py` (standard library only) writes the UI kit to `assets/ui/kit/<name>.svg`, the night set to
`assets/ui/kit/<name>-dark.svg` (the `DARK` table: `Pencil(dark=True)` gives night cut-out `#2E3448`, cream line at 70
percent, second pass at 30 percent, accents lifted 10 percent), the doodles to
`assets/ui/doodles/<name>.svg` and the contact sheet `assets/ui/kit/index.html` (paper `#F6F1E7`, grain at 8 percent,
a mock card, button, chips and a tilted note, and the kit on night paper). Output is deterministic (one seed per
shape). Open the sheet with `python3 -m http.server` from the repo root, so `../grain.png` loads.

The recipe of style guide section 3 is the `Pencil` class: `stroke` (soft pencil line, width about 1.4, tapered
ends, two passes, wobble, corner overshoot, rare gaps), `loop` and `ring` (closed outlines that overshoot their start),
`calm_loop` (one outline, light second pass, a small overshoot at one corner), `hole`, `hole_ring` and `string` (a string
that ends exactly on a hole), `paper` (cut-out fill plus the 1 right, 2 down paper-edge sliver; `None` for none), `tint` (flat wash that may miss the outline,
clipped by it), `hatch` (strokes at -20 degrees, broken into 1 to 3 pieces, SVG `clipPath`) and `shade` (a lighter
second hatch at 40 degrees, bottom right only, so it crosses the first at about 60 degrees). Every shape is a function
`name(w, h, seed)` returning an SVG string (`card`, `button_primary`, `note_lamp`, `plank`, ...), so the Flutter
painter can follow the same steps at the size it needs; the files are reference renders. The tables `KIT` and
`DOODLES` list what is written. No fonts, filters, gradients, shadows or external refs in any SVG. Tilt of notes is
not baked in. Label text, the badge count and the search icon are drawn by Flutter on the empty patches.

## doodles

The 11 doodles (steam-curl, stars-burst, sleepy-mug, mountain, box, cup, globe, book, frame, flower, letter) come from
the same `kit.py`, on a 48x48 viewBox (stars-burst 64x64, sleepy-mug 64x60). They use a `Pencil` with `scale=0.6`
(finer wobble, shorter overshoots). Add one by writing a function and listing it in `DOODLES`.

## grain

`python3 tools/pencil/grain.py [out.png]` writes `assets/ui/grain.png`: a 256x256 seamless tile of pencil-paper grain
(speckle, short strokes near -20 degrees, thin curved fibres), one grey with an alpha pattern, for use over paper at 6
to 10 percent. Every stroke wraps at the tile edges, so it repeats without seams. The PNG is 4-bit indexed with a tRNS
alpha ramp, written with `zlib` and `struct` (about 27 KB). Deterministic (seed 7).

## evening_scenes

`tools/pencil/evening_scenes.py` gives every scene a second version for the other colour mode (style guide section 2).
Python 3 and Pillow only (no numpy), same venv as `compose_scenes`:

```
/private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/evening_scenes.py [--only <id>] [--preview-dir DIR]
```

- Run it after `compose_scenes.py` (it reads the `diorama` block and the strip files that script wrote). Day scenes
  get `sky-tall-dark.webp`, `strip-<n>-dark.webp` and a `diorama_dark` block. The night scene (`ink-starry-verandah`)
  keeps its current files as `diorama_dark` and gets `sky-tall-day.webp` and `strip-<n>-day.webp`, and `diorama` points at
  them. Sizes, `x`, `y`, `w`, `front` and alpha of every strip are copied, so a mode switch changes colour only.
  `compose_scenes.py` re-points the verandah `diorama` at the night files: run `evening_scenes.py` again after it.
- Evening sky, pencil scenes: gradient `#232838` to `#3A3F5C`, about 7000 fine pencil strokes (light blue-violet and dark,
  slightly rising, fewer near the page top), a little paper speckle, hand-drawn stars, a crescent or round moon with a
  soft halo (never in the top 20 percent), 3 clouds from the scene's own cloud sprites recoloured lavender-grey. Ink
  scenes: the same gradient as flat colour with ordered-dither transitions, flat dots and sparkles, a flat moon with a rim.
- Evening landscape (strips and layer-0 ground): per pixel HSV grade. A hue table warps greens to muted teal-green and
  everything else toward blue-violet, saturation and value go down along a tone curve, neutrals (snow, sand) go through
  a lavender ramp, and the pencil scenes get a 38 percent blue-violet gradient-map on top. Warm yellow areas (lit
  windows, lantern, kettle stripe) are found by colour and set to lamp yellow `#E8B04A` with a small halo. Where the
  moon stands over open water, short light dashes (moon glint) are drawn on the water pixels only.
- Day version of the night scene: pale blue to cream dithered sky, cloud sprites borrowed from `ink-meadow-day`,
  per strip hue and tone tables (water teal, hill and island green, deck and railing warm wood), lights set to pale cream.
- Per scene settings (moon, clouds, glint, grade parameters) are the `evening_cfg()` and `day_cfg()` tables at the top.
- Previews: `<id>.png` (day page left, dark page right, 390x844 each) and `all.png` (all pairs) in `--preview-dir`
  (default `/private/tmp/claude-501/s/541945733703/scratchpad/evening`). Budgets as for the day files: sky under 140 KB
  (quality is lowered until it fits), all strips of one scene under 200 KB. Output is deterministic (seeded per scene).

## popup_edges

`tools/pencil/popup_edges.py` gives every scene strip a die-cut edge and a flat shadow mask (pop-up book redesign; owner
decisions D4 and D5). Python 3 and Pillow only (no numpy), same venv as `compose_scenes`. Run it LAST: `compose_scenes`
and `evening_scenes` rebuild the strips and the `diorama` blocks without edges.

```
/private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/popup_edges.py [--only <id>] [--preview-dir DIR]
/private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/popup_edges.py --scene-dir <dir>/<id> [--scene-dir ...]
```

- Default input: every scene of `assets/scenes/scenes.json`. `--scene-dir` takes a folder that is not in the repo yet and
  has an `entry.json` (one `scenes.json` item); the json is rewritten in place and the folder name must be the id (the
  paths in the json are read from its parent). The new-scene folders in the handover `mockups/scenes/build/` use this.
- Per strip, both blocks (`diorama` day paper `#FBF8F1`, `diorama_dark` night paper `#2E3448`): alpha dilated by 6 px
  (about 3 dp at 720 wide), ring filled with cut-out paper, a 1.5 px line at the outer edge (ink `#2E2A3A`, night
  `#F1EAD8`, 55 percent). Pencil scenes wobble the ring by 0.6 px (seeded smooth noise), ink scenes stay clean.
- The bottom edge is straight (the strip stands on the crease). A side stays straight when the strip reaches that page
  edge (`x` = 0 or `x + w` = 1). Free sides and the top grow by 8 px, so the file is bigger; `x` and `w` are adjusted
  so scale and place do not change. `y` and the other fields stay.
- `shadow-<n>.webp` per strip number: the dilated alpha as one ink colour (`#2E2A3A`), half resolution, same box as the
  strip, shared by the day and the night strip (when their alpha differs, as in some new scenes, the night strip gets
  `shadow-<n>-dark.webp`). The app draws it at one fixed alpha and upscales it bilinear. A
  `"shadow": "<id>/shadow-<n>.webp"` entry follows `file` in every strip.
- Budgets: strips of one block under 200 KB (WebP quality 85, lowered in steps of 5 if needed), masks under 40 KB per
  scene. Output is deterministic (seed per scene id and strip number).
- Idempotent: a scene whose strips all have a `shadow` entry is skipped. To redo a scene, restore its strips and the
  json from git (or re-run `compose_scenes` / `evening_scenes`), then run the script again.
- New scene files must be listed in `pubspec.yaml` (`shadow-<n>.webp` too).
- Previews (`--preview-dir`, `--preview-only` to skip the work): `<id>-light.png`, `<id>-dark.png` (411x914, flat shadows
  at offset (3, 4) and alpha 0.12 / 0.22) and `<id>-zoom.png` (three strips at 4x, light left, dark right).
- Test: `python -m unittest discover -s tools/pencil -p 'test_*.py'` (synthetic scene in a temp folder: budgets,
  idempotence, determinism; and the committed `assets/scenes`).

## hand

`tools/pencil/hand/` draws the scenes in one hand (first: Snowy Yard). `engine.py` is the stroke engine (plain Python,
writes SVG), each scene is one module, `build.py` bakes the layers with headless Chrome and puts them in the app:

```
python tools/pencil/hand/build.py snowy_yard            # writes assets/scenes, scenes.json and pubspec.yaml
python tools/pencil/hand/build.py --out DIR snowy_yard  # only the pictures, to look at
```

Python 3 with Pillow, and Chrome (`CHROME=<path>`). Rules for a new scene:

- One stage, 411 units wide, `y` = 340 on the crease. Compose for the window: Shelf shows `y` > 11, the short pages
  `y` > 102, Settings `y` > 148, the mug page `y` > -126. The title sign covers `x` 125 to 285 down to about `y` 110 on the
  Shelf, the ribbon `x` > 363. Nothing important goes there.
- One big near thing cut by the page edge, one home off centre, one small thing to find, a quarter bare.
- One light: low from the left by day, one lamp you can point at in the evening (`lamp()`, flat steps of warm strokes).
- The same shapes day and evening: strokes that only one mode has go inside `with aside(n):`.
- These scenes do not go through `compose_scenes`, `evening_scenes` or `popup_edges`; `build.py` makes the rim and the
  shadow masks itself. `popup_edges` skips them.
