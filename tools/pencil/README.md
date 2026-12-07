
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

`python3 tools/pencil/kit.py` (standard library only) writes the UI kit to `assets/ui/kit/<name>.svg`, the doodles to
`assets/ui/doodles/<name>.svg` and the contact sheet `assets/ui/kit/index.html` (paper `#F6F1E7`, grain at 8 percent,
a mock card, button, chips and a tilted note, and the kit on night paper). Output is deterministic (one seed per
shape). Open the sheet with `python3 -m http.server` from the repo root, so `../grain.png` loads.

The recipe of style guide section 3 is the `Pencil` class: `stroke` (soft pencil line, width about 1.4, tapered
ends, two passes, wobble, corner overshoot, rare gaps), `loop` and `ring` (closed outlines that overshoot their start),
`paper` (cut-out fill plus the 1 right, 2 down paper-edge sliver), `tint` (flat wash that may miss the outline,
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
