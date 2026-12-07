# Mukihylly design board

One HTML page that puts four design suggestions side by side, plus element alternatives, so the owner can compare them. Plain HTML, CSS and JS. No build, no npm, no CDN.

## Run it

From the repo root, on any free port:

    python3 -m http.server 8790

Open `http://localhost:8790/prototype/design-board/`. It must be served (it fetches `assets/scenes/scenes.json` and `prototype/menu/mock-catalog.json`).

Controls at the top: scene switcher (all scenes in `scenes.json`, or "As suggested"), Light/Dark, "Show at 100%" (frames are scaled to fit four per row by default), and "Real mug photos (local only)".

Real mug photos: if `local-mugs/manifest.json` exists (a JSON list of `{"file": "<name>.webp|jpg|png", "name": "..."}`) the toggle is enabled and every mug cut-out uses those photos in turn instead of the drawn placeholder. Without the manifest it is disabled. Each photo is decoded once at 640 px, cropped to the mugs' common bounding box and kept at 480 px, then shown on a paper sheet with `mix-blend-mode: multiply` (the white melts into the card in light mode; in dark mode the cream sheet stays behind the photo, the card is night paper). B uses small cards in this mode. `local-mugs/.gitignore` ignores everything, so nothing in that folder is committed.

## What is on the board

Each suggestion shows four 390x844 frames: Shelf, Mug detail (pop-up spread), Settings (note pad), and the Shelf with the "On the shelf!" toast. Each frame is a real diorama: tall sky, middle strips, UI, the front strip over the bottom, navigation on top. Scenes come from the `diorama` block of `scenes.json` (and `diorama_dark` in dark mode, when present; otherwise `diorama`, with no wash). Settings has a 70 percent paper wash in the mode's paper colour.

- **A. Paper cut-outs**: exactly the style guide. Cut-out cards on pencil planks, name tags, paper strip nav. Default scene Meadow Day.
- **B. Shelf in the landscape**: planks stand in the scene, mugs without cards, only name tags and the title tag are paper (search and tabs become small tags). Default scene Sea Rocks. Settings reuses the note pad.
- **C. Open book**: cream page with a die-cut window (top 35 percent) showing the scene; the front strip pokes over the window edge; lists on paper. Default scene Snowy Pond.
- **D. Night ink**: A in dark mode, with the ink Starry Verandah scene. Always dark. Night cut-outs are the real `-dark` kit files.

Element alternatives (inline SVG, 1.4 px two-pass pencil, soft washes, light hatching at minus 20 degrees): primary button 1 to 3, card edge 1 to 3, bottom navigation 1 to 3, page title 1 to 3, and line weight (marker 2.2 px, pencil 1.4 px, fine pen 1.0 px).

## Files

- `index.html`, `board.css`, `board.js`: the board. Kit pieces are used with `border-image` so they stretch without distorting corners; if a kit file is missing the piece falls back to plain CSS paper, and a missing image hides itself.
- `fonts/`: Patrick Hand and Nunito TTF files, downloaded from the google/fonts repo. `fonts/.gitignore` ignores `*.ttf`, so they work locally and are never committed. Without them the stack falls back to Kalam / the system rounded font.
- `window.__missing()` in the browser console lists referenced asset files that return 404.

## Known limits

- Dark mode uses `diorama_dark` only when `scenes.json` has it; until then the day scene shows in dark frames.
- Dark frames use the `-dark` kit files written by `tools/pencil/kit.py` (no CSS filter). Notes, the toast and the badge stay light on purpose. Pencil icons are CSS masks painted in the text colour, so they need no night files either.
- The element alternatives panels are light-mode samples in both modes.
- The toast sits above the navigation and may cover the last row; that is what a toast does.
- Buttons on the board are not interactive inside the frames.
