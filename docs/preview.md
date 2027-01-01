# Web preview for design work

A fast way to see the real screens in a browser and take screenshots. It runs the real `MukihyllyApp` with the
bundled sample catalog and an in-memory collection (`lib/main_preview.dart`, `lib/preview/`). It is a design check:
text and fonts are close to Android but not pixel exact. The final check is still the Android emulator.

## Use

1. `tools/preview.sh 8796` builds (about 30 s), serves on that port, and writes a PNG for every route in light and
   dark to `preview-shots/` (git-ignored). Use your own port.
2. Read the PNGs with the Read tool. Phone size is 411x914 at 2x.
3. After a change: `tools/preview.sh 8796 /missing /settings` rebuilds and shoots only those routes.
   `--no-build` skips the build, `--keep` leaves the server running at `http://127.0.0.1:8796/phone.html#/shelf`.

The script stops with a non-zero exit status if the port is already taken, the server does not start, or a shot fails
(a file name is printed only for a shot that worked).

Environment variables: `THEMES="light dark"`, `LANGS="en nb"`, `OWNED=none|some|all`,
`EXTRA="scene=<scene id>&unlocked=1"`, `WIDTH=360`, `HEIGHT=800`, `OUT=<folder>`.

## Choose what to show

The route is the hash, the rest are query parameters:
`http://127.0.0.1:8796/phone.html?theme=dark&lang=nb&owned=all#/mug/vd-1991-lantern`.
Parameters: `theme` (light, dark), `lang` (en, nb, fi, sv), `owned` (none, some, all), `scene`, `unlocked=1`,
`size` (compact, normal, large, extraLarge), `text` (the phone's font scale; `size=extraLarge&text=2` is the largest), `clear` (normal, clear: "Lines and letters"), `motion` (reduced is the default, so a shot never catches a half-played animation).

## The scene in shots

`tools/preview.sh` shoots in Chrome virtual time, where the scene's stand-up never plays, so a shot taken the
way the app starts would be bare paper. `lib/main_preview.dart` therefore warms the scene
(`ScenePrecache.warmStart`) and holds the first frame until it has decoded (`ScenePrecache.holdFirstFrame`, at
most 5 s): shots show the scene at rest. Only the preview does this. The app's own start-up (`lib/main.dart`)
still draws paper first and stands the scene up. To see that start-up, capture in real time, not with this script.

## Real mug pictures (local pack)

`?pack=local` gives the sample mugs the pictures of a folder baked by `tools/photos/cutout.py bake` (see
`tools/photos/README.md`): copy the folder to `build/web/localpack/` (it holds `index.json` and the WebP files) and open
`phone.html?pack=local#/shelf`. The pictures are dealt to the mugs in catalog order, every fifth mug stays a pencil
mug for comparison. The folder is never committed.

## Limits

- Not wired: camera, "my photo" (so the button is missing and its screens cannot be opened), photo storage, the
  store, the image pack (mug pictures show the placeholder), backup and share, and the network.
- Changes made in the page live in memory only and are lost on reload.
- A route that is not in `lib/ui/routes.dart` opens the shelf.
- `main_preview.dart` calls `registerFontLicenses()` too, so the licence page from About lists the bundled fonts.
- The preview is a separate `-t` target. `lib/main.dart` does not import it, so it is never in the app.
- `web/index.html` exists only so `flutter build web` works. The app itself is not a web app.
