# Same-frame image widget

Labels: (none)
Add `ready` when: issues #1, #8 are merged

## Goal

Add a widget that shows every mug image in the same box, same size, centred on the same background colour, whatever the source size.

## Context

Files: `lib/ui/widgets/mug_image.dart`, tests in `test/ui/widgets/`. API: `MugImage(image: ImageProvider?, size: double)`. The caller supplies the provider: a file from the image pack or from the user's photos (issues 23 and 25), or an asset. The widget never loads from a URL, because catalog images come only from the image pack. `null`, a failed load or a missing file shows a flat placeholder in the same box. Fit: `BoxFit.contain`, centred, on one background colour from the theme, with the same corner radius. Decode at display size: pass `cacheWidth` or `cacheHeight` equal to `size` times the device pixel ratio.

Use the widget in the catalog tile as a thumbnail and on the detail screen when those screens exist.

## Acceptance criteria

- [ ] Images of different sizes and aspect ratios (tests use generated in-memory images) render in a box of exactly the same size.
- [ ] A `null` image and an error builder show the placeholder in the same box.
- [ ] Performance: the underlying `Image` gets `cacheWidth` or `cacheHeight` set from `size` and the pixel ratio (a test inspects the `ResizeImage` provider; wrap the given provider in `ResizeImage`), and `gaplessPlayback` is on so scrolling does not flash.
- [ ] No new package. No network in tests (use `MemoryImage`).
- [ ] `flutter analyze` and `flutter test` pass.

## Out of scope

An image pipeline (cut-out, canvas, angle; issues 21 and 22), the image pack (issues 24 and 25), image caching to disk, zoom, user photos (issue 23).
