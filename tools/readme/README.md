# README pictures

One command makes every picture in `docs/readme/` (the repo front page) again, from the app in this checkout:

    tools/readme/build.sh

It takes about five minutes. It needs macOS and `brew install uv pngquant oxipng`. `FLUTTER=<path>` names another flutter,
and `RAW=<empty folder>` keeps the raw pictures, to look at one frame by frame. The old pictures are replaced only when
everything worked. At the end the script checks that every picture is named in `README.md` and every named picture is there.

**No real mug picture and no Moomin art may be in a picture.** The mugs, their names and their prints are invented and
drawn in `test/helpers/readme_mugs.dart`. Look at every picture before you commit.

How it works:

1. `test/ui/readme_frames_test.dart` runs the real app on a 360 x 780 phone and writes stills and frames. Without
   `README_FRAMES` it does nothing, so the normal test run skips it. To change what a picture shows, change this file.
2. `pictures.py` puts a plain phone round each picture (transparent outside, for GitHub's light and dark pages) and
   writes WebP, still or animated. GitHub shows both in the page.

The movements play at 60 % of the app's own speed, so the eye can follow. The round mark is the finger. The scenes in
`scenes.webp` are real pictures of the app, but the slow change between them is made by `pictures.py`: in the app the
scene changes when you open it, or when you pick one in Settings.

Limits: about 2 MB for one moving picture and 8 MB for all. A moving picture over 5 seconds gets a still for people who
asked their computer for less motion (`<picture>` with `prefers-reduced-motion`, see `README.md`).
