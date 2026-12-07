# Mukihylly design board

One HTML page that puts four design suggestions side by side, plus element alternatives, so the owner can compare them. Plain HTML, CSS and JS. No build, no npm, no CDN.

## Run it

From the repo root, on any free port:

    python3 -m http.server 8790

Open `http://localhost:8790/prototype/design-board/`. It must be served (it fetches `assets/scenes/scenes.json` and `prototype/menu/mock-catalog.json`).

Controls at the top: scene switcher (all scenes in `scenes.json`, or "As suggested"), Light/Dark, and "Show at 100%" (frames are scaled to fit four per row by default).

## What is on the board

Each suggestion shows four 390x844 frames: Shelf, Mug detail (pop-up spread), Settings (note pad), and the Shelf with the "On the shelf!" toast. Each frame is a real diorama: tall sky, middle strips, UI, the front strip over the bottom, navigation on top. Scenes come from the `diorama` block of `scenes.json` (and `diorama_dark` in dark mode, when present; otherwise `diorama`, with no wash). Settings has a 70 percent paper wash in the mode's paper colour.

- **A. Paper cut-outs**: exactly the style guide. Cut-out cards on pencil planks, name tags, paper strip nav. Default scene Meadow Day.
- **B. Shelf in the landscape**: planks stand in the scene, mugs without cards, only name tags and the title tag are paper (search and tabs become small tags). Default scene Sea Rocks. Settings reuses the note pad.
- **C. Open book**: cream page with a die-cut window (top 35 percent) showing the scene; the front strip pokes over the window edge; lists on paper. Default scene Snowy Pond.
- **D. Night ink**: A in dark mode, with the ink Starry Verandah scene. Always dark. Night cut-outs are the kit SVGs colour-flipped with CSS (the real app would need night art).

Element alternatives (inline SVG, 1.4 px two-pass pencil, soft washes, light hatching at minus 20 degrees): primary button 1 to 3, card edge 1 to 3, bottom navigation 1 to 3, page title 1 to 3, and line weight (marker 2.2 px, pencil 1.4 px, fine pen 1.0 px).

## Files

- `index.html`, `board.css`, `board.js`: the board. Kit pieces are used with `border-image` so they stretch without distorting corners; if a kit file is missing the piece falls back to plain CSS paper, and a missing image hides itself.
- `fonts/`: Patrick Hand and Nunito TTF files, downloaded from the google/fonts repo. `fonts/.gitignore` ignores `*.ttf`, so they work locally and are never committed. Without them the stack falls back to Kalam / the system rounded font.
- `window.__missing()` in the browser console lists referenced asset files that return 404.

## Known limits

- Dark mode uses `diorama_dark` only when `scenes.json` has it; until then the day scene shows in dark frames.
- Kit pieces are light paper; in dark frames they are flipped with a CSS filter, which is only an approximation of real night art.
- Buttons on the board are not interactive inside the frames.
