# Store graphics

Everything in the listing is our own art: the icon mug, the pencil scenes, the app itself with invented mug names and
drawn mugs (`test/helpers/stand_in_mug.dart`). **No mug photo and no Moomin art.** Look at every picture before you
upload it.

- `python3 tools/store-art/build.py` writes `docs/play/graphics/icon-512.png` (32-bit PNG) and
  `feature-1024x500.png` (PNG without alpha). Needs macOS with Google Chrome.
- `tools/store-art/screenshots.sh` writes eight phone screenshots in English and in Norwegian to
  `preview-shots/store/` (1080 x 1920 JPEG, not committed). The screens are listed in
  `test/ui/store_shots_test.dart`. Run it again after a change of the look, and before the upload.
