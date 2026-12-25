# muki-photos: the mug picture baker

Turns real mug photos (white or transparent background) into the pictures of the image pack. Two looks:

- **Close cut** (`--style close`, the default; what the pack shows since 2026-12-21): the china itself. See "Close cut".
- **Paper cut-out** (`--style paper`, style C; the user's own photos and the recognition masters), described next.

Style C: the mug cut free, a loose scissor cut round it with a paper-toned margin, a lighter fibre rim, a thin pencil edge line
and a flat hard-edged shadow. One 512 px WebP with alpha per photo. The app draws it bare (no white print card) in the
footprint of a pencil mug.

Python 3.12+, [uv](https://docs.astral.sh/uv/). Dependencies: numpy, scipy, Pillow, opencv-python-headless (offline
tool, never part of the app). Also the `cwebp` command (libwebp, `brew install webp`): the pack pictures are encoded
with its `-sharp_yuv`, which Pillow cannot set. Without `cwebp` the tool still runs, with Pillow and the same quality
numbers, and the pictures come out about 0.8 ssimulacra2 points worse. No images live in git: official photos are third-party copyright and stay on the machine.

## Run it

From `tools/photos`:

    uv sync                                              # once
    uv run python -I cutout.py bake SRC_DIR OUT_DIR      # every photo of SRC_DIR -> OUT_DIR/<name>.webp
    uv run python -I cutout.py bake SRC_DIR OUT_DIR --pack OUT.pack --jobs 6   # 6 photos at a time
    uv run python -I cutout.py bake SRC_DIR OUT_DIR --pack OUT.pack --master-pack MASTER.pack   # plus lossless masters
    uv run python -I cutout.py one SRC OUT.webp --name vd-1998-lantern
    uv run pytest

- `bake` also writes `OUT_DIR/index.json`: `{"entries":[{"name":"x.webp","length":N,"cutout":true}]}`, the same entry
  shape as a pack header. With `--pack` it writes the pack file itself (`MKHP`, header length, JSON header, bytes,
  `docs/SPEC.md` section 6) with every entry flagged `"cutout": true`.
- A photo is read by content, not by extension (some `.jpg` files are PNG). A photo with real alpha uses it and skips
  background removal. Otherwise the near-white background joined to the border is removed (`--thresh N` changes the
  brightness limit, default 250). The photo is stood upright by its EXIF orientation first.
- A cut that cannot be a whole mug is refused and left out with a message, because a wrong picture is worse than none:
  the mask touches the photo border (more than `max_border_touch_frac`, a cropped mug or a floor band), covers under
  3 % or over 90 % of the photo, or is longer than 4:1. Two photos with the same name (stem, case ignored) would give
  a pack the app refuses whole, so the second is left out. One bad photo, of any kind, never stops the run: the rest
  are baked, `index.json` and the pack are still written, and the exit status is 1 when anything was left out. Files
  that are not `.jpg`, `.png` or `.webp` are named and ignored.
- The seed of the cut is the file name (for `one`, `--name`), so the same photo always gives the same paper. Name the
  files after the pack entry (`<mug id>.webp` in a real pack).
- `--master-pack MASTER.pack` also writes the lossless 512 px masters (`OUT_DIR/master/<name>.webp`, about 140 KiB each)
  and a second pack with the same names and order. Build `tools/recognition` vectors from the master pack: the lossy
  pack the app shows is not the right input (no second generation of loss in the reference vectors).
- About 8 s per photo; 15 to 35 KiB per WebP (4.8 MB for 212 mugs; q88 with lossless alpha was 6.4 MB).

## Close cut

`bake_close`, numbers in the class `CloseCut` (`CLOSE`). The cut follows the china; the outline moves in 0.7 px and the
colours next to it are taken from further in, so nothing of the old background is left. The handle opening is transparent.
Every mug body is 384 px high (a wide bowl is limited by 496 px of width) and stands on row 504, so mugs are the same
size and stand on one line. A graphite line lies just inside the outline, strong on the shadow side and faint on the lit
side. No shadow is baked: the pack entry carries `"foot": [left, right, row]` and the app draws the shadow there.

`--master-pack` always writes the **paper** look, whatever `--style` says. The phone turns a scan into the paper look
before it compares, so `catalog.vec` must come from paper masters. `tools/recognition` refuses a pack with `foot`. A new
look of the pack alone needs no new vectors: publish it with the `catalog.vec` that is live.

Its `close` object may also hold `thresh` (the background limit for this photo's close cut). `"normalise": false` there switches the white balance off for both cuts (cream or hand painted glaze).

## Mug only

A pack picture shows the mug and nothing else, with the same framing for every source. After the background is
removed:

- `isolate_mug` keeps the body and the handle. The body is the convex hull of the silhouette opened with a disk
  (`core_open_frac` of the inscribed radius; thin parts such as the handle or a hanging ribbon vanish in it), the handle
  is the silhouette within one handle thickness of the handle opening on the handle side. Anything else joined to the
  silhouette (a ribbon end, a stand, a spoon) is dropped. Runs on the mask scaled to at most 1200 px.
- `normalise_colour` moves the white glaze (bright, nearly grey mug pixels) towards `glaze_target` with clipped gains
  (`gain_limits` for brightness, `wb_limit` per channel), so shop photos sit together; the print keeps its colours.
- Photos larger than 2400 px are scaled down when read (`MAX_SOURCE`).
- Hand edits: `masks/<pack name>.json`, applied by `apply_edits` when the file exists. Keys: `handle: "mirror"`
  (rebuild the handle from its upper half, `mirror_handle`; for the mini mugs, whose ribbon is threaded through the
  handle), `side: "left"`, `ring` (numbers the mirror cannot measure, or `rel`: shares of the body height of the mini
  mould), `paint` / `erase` / `keep` / `hole` polygons in photo px, and `size` ([w, h] of the photo they were drawn on;
  another photo under that name is refused, so stale edits never land on a new picture). The edits are text, the
  photos stay off git. In mirror mode the body sides are straight lines and the body is mirror symmetric, and wide
  textured patches on the handle (satin) are painted over from the glaze round them.

Isolation and normalisation are pack-only: the Dart bake of the user's own photo does neither, and `ref_metrics.py`
leaves them off so the shared look is compared like for like.

## The style: one table

All numbers of the look are the fields of `StyleC` in `cutout.py` (`STYLE`). The Dart port that bakes the user's own
photos on the phone (`lib/logic/cutout_bake.dart`) reads the same table as the constants of `lib/logic/cutout_style.dart`;
change a number there and in the Dart constants together (`test/logic/cutout_style_test.dart` fails when they differ). Lengths are in
512 px output units.

| Field | Value | What |
|---|---|---|
| `white_thresh` | 250 | darkest channel at least this and joined to the border = background |
| `hole_white`, `hole_min_frac` | 254, 0.0005 | enclosed pure white at least this large (share of the photo) = handle opening, shown as paper |
| `matte_erode_px`, `matte_blur_sigma` | 3, 0.9 | shrink the mask (source px) and soften it, drops the white fringe |
| `mug_size` | 436 | longest side of the mug on the canvas |
| `foot_gap_px` | 35 | foot of the mug above the canvas bottom (it stands on its foot like a pencil mug) |
| `margin_px`, `wobble_px` | 25, 6.5 | paper margin round the mug, and how far it wanders |
| `simplify_px`, `vertex_jitter_px` | 5.5, 1.3 | the cut is a polygon with straight runs, every vertex shifted a little |
| `snips`, `snip_len_px` | 6, 80 | straight shortcuts across corners |
| `fibre_jitter_px` | 0.7 | fine roughness of the edge |
| `close_px`, `keep_rim_px` | 7, 3 | scissors skip dents smaller than this; the cut never comes closer to the mug than this |
| `paper`, `grain`, `fibres` | (233, 225, 207), 3.4, 40 | paper tone, grain strength, faint fibre strokes |
| `rim_px`, `rim_colour`, `rim_gap` | 3.2, (248, 244, 233), 0.55 | lighter torn-fibre rim at the cut edge, patchy |
| `line_px`, `line_colour`, `line_alpha` | 1.3, (92, 90, 98), 0.6 | pencil edge line inside the cut |
| `shadow_dx`, `shadow_dy`, `shadow_colour`, `shadow_alpha` | 5, 7, (46, 40, 56), 0.38 | flat shadow, never blurred |
| `webp_quality`, `webp_alpha_quality`, `webp_sharp_yuv` | 80, 60, on | lossy colour, lossy alpha, sharper colour conversion (owner decision 2026-12-19, "Balanced"; was 88 and lossless alpha) |

The random parts (cut wobble, grain, rim patches) come from numpy's generator seeded by the name. They are not
portable to Dart: the Dart port matches the look and the geometry, not the pixels, and has its own seeded noise (same
seed rule: sha1 of the mug id plus `C`). It also works on a 2x supersampled canvas (this tool uses 3x) to keep a phone's
memory and time small, and corrects the exposure of a camera photo like the print-card path does.

Time and memory of the Dart bake, measured on a Mac with an AOT build (`dart compile exe`) and a 1024 px mask: about
0.22 s for the bake and 0.08 s for the PNG; peak resident memory about 36 MB above the idle process (52 MB against 16 MB),
23 MB after the bake. Not measured on a phone, where it will take a few times longer. It runs in its own isolate, never
more than one at a time, and is killed when the photo screen closes.

`ref_metrics.py` bakes one synthetic mug and prints coverage and box metrics; `test/fixtures/cutout_ref_metrics.json`
holds them for the Dart test, which compares the Dart bake of the same mug within a tolerance. After a change to the look,
regenerate: `uv run python -I ref_metrics.py --write ../../test/fixtures/cutout_ref_metrics.json` (a Python test fails
when the file is stale).

## What the app reads

The pack entry flag `cutout` (see `docs/SPEC.md` section 6). In the app, `MugImage(cutout: true)` draws the picture
bare in the footprint of a pencil mug. Not owned mugs (wishlist included) are drawn greyed out; in the night theme
the picture is also multiplied by `BookTokens.cutoutNightTint` so the pale paper does not glow. The web preview loads a
baked folder with `?pack=local` (`docs/preview.md`).

## Checking a contributed photo

`check_contribution.py` is the first gate for photos that collectors send in (`docs/contributing/photos.md`). It
changes nothing and uploads nothing. It reuses `cutout.py` (`load_rgb_mask`, `check_mask`, `isolate_mug`, `bake`) and
`tools/recognition/recog` (`Embedder`, `preprocess`, `vectors`).

    uv run --python 3.12 --extra check python -I check_contribution.py PHOTO MUG_ID \
        --recognition-dir DIR     # folder with catalog.vec and model.tflite, default $MUKI_RECOGNITION_DIR
    uv run --python 3.12 --extra check python -I check_contribution.py PHOTO MUG_ID --json --seen seen.txt

It prints PASS, FAIL, SKIP or INFO per check and a result. Exit code 0 pass, 1 fail, 2 unreadable photo, 3 nothing
failed but a check was skipped (no recognition folder). `uv run --extra check` brings `ai-edge-litert`, which only has
wheels up to Python 3.14: the folder pins 3.12 (`.python-version`).

| Check | Rule | Number |
|---|---|---|
| resolution | short side after the camera rotation tag | at least 1500 px (`--min-side`) |
| background | a plane is fitted to a 4 % band along the edge; share of band pixels within 28 of it; light and nearly colourless | 90 % plain, darkest channel at least 150, channel spread at most 40 |
| mug only | background flattened to white, then `load_rgb_mask`; one mug piece (no second piece over 10 % of it); `isolate_mug` drops at most 10 % | see the constants at the top of the script |
| similarity | `bake` under the name `contrib-<id>`, 576-d vector, best cosine to the vectors of that id; another mug (not a twin) matching better fails | at least 0.85 (`--min-similarity`) |
| duplicate | SHA-256 and 64-bit dHash; `--seen FILE` lines `sha256-or-dhash label` | Hamming distance 6 or less |

The similarity number is provisional. 18 collector scans against the shop picture of the same mug scored 0.914 to
0.995 (median 0.980); 54 random other mugs scored at most 0.819. Those are clean scans: hand-held phone photos will
score lower, so refit the number on the first real contributions. A person still has to look for watermarks, text,
retouching and who took the photo.

    uv run --python 3.12 --extra check --group dev python -I -m pytest
