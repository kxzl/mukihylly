# README pictures

The pictures in `docs/readme/` (the repo front page) are made from the invented sample catalog
(`assets/catalog/sample.json`) and the app's own pencil art. **No real mug picture and no Moomin art may be in
them.** The sample mugs have no pack pictures in the web preview, so they show the app's own pencil mugs.
Check every frame before you commit.

1. Stills: `tools/preview.sh PORT --no-build ...` (see `docs/preview.md`) with `EXTRA="scene=<id>"` and
   `OUT=preview-shots/rd-<name>`: `rd-shelf` (/shelf), `rd-missing` (/missing), `rd-overview` (/overview),
   `rd-mug` (/mug/vd-1991-lantern), `rd-settings` (/settings), `rd-dark` (/shelf, dark), `rd-lang-nb|sv|fi`
   (/missing with `LANGS`). Do not use `unlocked=1`: it shows the "new scenes" note.
2. Frames: `README_FRAMES=<dir> flutter test test/ui/readme_frames_test.dart` writes `tabs`, `heart` and `size`.
3. `PYTHON=<python with Pillow> tools/readme/build.sh <preview-shots dir> <frames dir>` frames the shots in a
   plain transparent phone (`phone.py`), makes the GIFs (ffmpeg, gifsicle) and shrinks the PNGs (pngquant, oxipng).
   Needs `brew install ffmpeg gifsicle pngquant oxipng`.

Keep the total under about 8 MB.
