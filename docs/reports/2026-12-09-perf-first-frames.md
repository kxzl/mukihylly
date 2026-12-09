# First frames: measurement and fixes (2026-12-09)

Follow-up to the Performance section of `2026-12-08-emulator-pass.html`. That pass found a slow first frame of Not yet owned with 12 rows (46.9 ms total, raster 28.5 ms, 26 of 286 frames late) and of Settings with reduced motion (16-18 ms). Much of the UI has changed since, so everything was measured again on current main before any change.

## Method

Same as the 2026-12-08 pass.

- Profile APK (`flutter build apk --profile`), emulator `muki` (headless, Android), host GPU through gfxstream.
- `Flutter.Frame` extension events over the Dart VM service websocket: build, raster and total time per frame.
- Taps through `adb`, 8 repeats per scenario, one emulator session per APK, only while holding the emulator lock.
- Phases: A full motion with 12 mugs owned, B full motion with 0 owned (12 rows in Not yet owned), C reduced motion with 12 owned, D cold first visit after launch (app restarted before every repeat).
- "Before" is the APK built from origin/main 74ada88. "After" is this branch on the same main. Both were measured one after the other on a quiet host (load average about 1).
- For root causes: `getVMTimeline` for a single run per screen, then per-frame spans on the raster thread (`SurfaceFrame::Encode`, `CreateGlyphAtlas`, `Canvas::saveLayer`, `RenderPassGLES`, shader `Compile`). Event counts are far less sensitive to host load than milliseconds.

The first runs of the baseline were taken while the host was loaded by other agents (load 20-70) and showed 2-5 times worse numbers, with a 237 ms outlier. They were thrown away. The tables below are from the quiet-host pair only.

## Root causes

The emulator uses Impeller. Impeller has no raster cache: a `RepaintBoundary` records the child once but the engine replays and re-rasterizes the recorded picture on every frame. That turned out to matter more than anything specific to the pencil icons.

1. **Scaled and turned text is rasterized again on every frame.** A pop-up item scales and turns in perspective for 300 ms. Each frame has a new text scale, so Impeller draws all glyphs of the row again and grows the glyph atlas (`CreateGlyphAtlas`, `AppendToExistingAtlas`, `UpdateAtlasBitmap`). On the first visit of Not yet owned with 12 rows this cost 6 to 33 ms of raster time per frame for the first 8 frames: `SurfaceFrame::Encode` summed to 166-206 ms over the animation, of which glyph atlas work was 120-125 ms. The same happened to the page turn: pushing Settings with full motion spent 9.6 ms in `Encode` on 9 of 18 frames (119 ms in total, 102 ms of it glyph atlas), because the whole page turns in perspective.
2. **First use of a text style fills the glyph atlas on the raster thread.** The first time a screen draws a style, all glyphs of it are rasterized in that frame. Settings with reduced motion spent 8 to 10 ms in `CreateGlyphAtlas` in its first frame.
3. **Offscreen layers.** Each pop-up item with opacity and the reduced-motion page fade make a `saveLayer` render pass: 76-100 `saveLayer` events during the Not yet owned entrance. These are small, they are not the main cost, and they are not changed.

Looked at and ruled out:

- Shader compilation. No `Compile` events in the first frames of the screens.
- The pencil icons (CustomPainter with many hatch subpaths). Their small variants have 1-7 strokes and 16-277 path numbers. Tessellation showed up as noise in the timelines, not as a cause.
- Eager building. Build times are 0.1-0.3 ms at p50 and the max build is 8-13 ms, once, on the first frame (class loading and layout of the first screen).
- Image decode. There is no image pack on the emulator, so the catalog images (`CatalogMugImage`) were not measured. See caveats.

## Fixes

1. **`PopUp` and the page turn play from one snapshot** (`lib/ui/motion/pop_up.dart`, `lib/ui/motion/page_turn.dart`). The child is wrapped in a `SnapshotWidget` (`SnapshotMode.permissive`, the same mechanism as Flutter's own zoom page transition). The picture is taken on the first visible frame and the motion then only moves and scales one texture: no text layout, no glyph rasterization, no path tessellation per frame. The snapshot is allowed only while the item or page plays. At rest the child is live and sharp, exactly as before. The reduced-motion fade of a pop-up item is drawn from a snapshot too, so its opacity layer holds one texture instead of the whole row. The reduced-motion page fade keeps the live page (no scale, nothing to re-rasterize).
2. **`GlyphWarmUp`** (`lib/ui/glyph_warm_up.dart`, wired in `lib/app.dart`). At the first moment after launch when no frame is scheduled, it draws one line per theme text style (Latin, Nordic letters, digits) once, at 1/255 alpha (`AppColors.faint`), ignoring pointers and hidden from semantics, then removes itself. This fills the glyph atlas before the user opens a screen. It is a one-off and changes no layout.
3. **Guard tests** (see below).

No behaviour or look changes: layout, colours, timing, curves and the end state are the same.

## Results

Before and after, same scenarios, same method, 8 repeats each. "Frames over 16.7 ms" counts frames where build or raster alone exceeded the 60 Hz budget.

Headline:

- Not yet owned, first visit (cold): frames over 16.7 ms 48 to 0, raster p90 16.9 to 1.1 ms, raster max 21.4 to 2.6 ms, total max 27.3 to 12.3 ms.
- Not yet owned, tab switch: 11 to 0, raster max 23.1 to 2.3 ms, total max 37.9 to 10.2 ms.
- Settings, reduced motion, cold: 9 to 0 late frames, total max 17.8 to 13.6 ms.
- Shelf with 12 mugs, tab switch: 3 to 0 late frames, raster max 21.1 to 2.2 ms.
- Mug detail, cold: 5 to 0 late frames, raster p90 12.1 to 1.5 ms.
- Not a regression but not a gain: push Settings with full motion (3 to 4 late frames, one 18 ms first frame, see below), and one 16.8 ms frame in pop Mug detail (3 repeats hit it, 0 before).

#### Full motion, 12 mugs on the Shelf

| Scenario | Run | Frames | Build p50 / p90 / max (ms) | Raster p50 / p90 / max (ms) | Total max (ms) | Frames over 16.7 ms |
|---|---|---|---|---|---|---|
| push Settings | before | 144 | 0.3 / 0.9 / 7.5 | 2.2 / 4.5 / 19.2 | 19.6 | 3 |
|  | after | 144 | 0.2 / 0.8 / 6.8 | 1.5 / 6.2 / 18.2 | 20.8 | 4 |
| pop Settings | before | 144 | 0.3 / 0.7 / 2.4 | 2.1 / 3.8 / 5.4 | 7.3 | 0 |
|  | after | 144 | 0.2 / 0.5 / 0.8 | 1.4 / 1.8 / 4.7 | 6.9 | 0 |
| push Mug detail | before | 288 | 0.2 / 0.5 / 4.2 | 1.7 / 3.4 / 14.9 | 15.8 | 0 |
|  | after | 288 | 0.1 / 0.4 / 3.8 | 1.3 / 1.8 / 3.0 | 6.4 | 0 |
| pop Mug detail | before | 144 | 0.3 / 0.6 / 1.4 | 2.4 / 3.6 / 6.3 | 8.4 | 0 |
|  | after | 144 | 0.2 / 0.5 / 5.3 | 1.5 / 2.3 / 16.8 | 19.9 | 3 |
| push Overview | before | 296 | 0.3 / 0.6 / 3.5 | 2.0 / 4.9 / 13.4 | 14.1 | 0 |
|  | after | 296 | 0.2 / 0.4 / 2.6 | 1.0 / 1.6 / 2.2 | 4.6 | 0 |
| pop Overview | before | 144 | 0.2 / 0.6 / 1.4 | 1.9 / 3.7 / 5.3 | 6.7 | 0 |
|  | after | 144 | 0.1 / 0.4 / 0.5 | 1.3 / 1.6 / 2.0 | 4.3 | 0 |
| Shelf pop-up, 12 mugs (tab switch) | before | 288 | 0.3 / 0.7 / 3.3 | 1.7 / 7.4 / 21.1 | 21.5 | 3 |
|  | after | 288 | 0.2 / 0.4 / 2.0 | 1.0 / 1.3 / 2.2 | 4.3 | 0 |

#### Full motion, 0 owned (12 rows in Not yet owned)

| Scenario | Run | Frames | Build p50 / p90 / max (ms) | Raster p50 / p90 / max (ms) | Total max (ms) | Frames over 16.7 ms |
|---|---|---|---|---|---|---|
| Not yet owned list shown (tab switch) | before | 295 | 0.3 / 0.6 / 12.7 | 1.6 / 9.0 / 23.1 | 37.9 | 11 |
|  | after | 296 | 0.2 / 0.5 / 8.7 | 0.9 / 1.1 / 2.3 | 10.2 | 0 |
| Not yet owned scroll (fling x4) | before | 617 | 0.1 / 0.3 / 1.3 | 1.5 / 2.0 / 7.3 | 8.7 | 0 |
|  | after | 620 | 0.1 / 0.3 / 1.0 | 1.4 / 1.9 / 4.4 | 4.9 | 0 |

#### Reduced motion, 12 mugs on the Shelf

| Scenario | Run | Frames | Build p50 / p90 / max (ms) | Raster p50 / p90 / max (ms) | Total max (ms) | Frames over 16.7 ms |
|---|---|---|---|---|---|---|
| push Settings | before | 144 | 0.1 / 0.5 / 6.4 | 1.6 / 2.1 / 14.1 | 16.1 | 0 |
|  | after | 144 | 0.1 / 0.5 / 5.3 | 1.6 / 2.0 / 11.6 | 12.5 | 0 |
| push Mug detail | before | 144 | 0.1 / 0.5 / 4.3 | 1.6 / 2.3 / 12.1 | 13.2 | 0 |
|  | after | 144 | 0.1 / 0.6 / 3.8 | 1.5 / 2.0 / 3.1 | 11.5 | 0 |
| push Overview | before | 144 | 0.1 / 0.4 / 3.1 | 1.7 / 2.5 / 9.2 | 10.2 | 0 |
|  | after | 144 | 0.1 / 0.7 / 2.4 | 1.5 / 1.9 / 3.3 | 11.2 | 0 |
| Shelf pop-up, 12 mugs (tab switch) | before | 152 | 0.3 / 0.6 / 1.9 | 1.8 / 2.7 / 9.2 | 10.2 | 0 |
|  | after | 152 | 0.3 / 0.9 / 1.9 | 1.4 / 1.9 / 3.9 | 10.5 | 0 |

#### Cold: first visit after app launch

| Scenario | Run | Frames | Build p50 / p90 / max (ms) | Raster p50 / p90 / max (ms) | Total max (ms) | Frames over 16.7 ms |
|---|---|---|---|---|---|---|
| cold: first Not yet owned (0 owned, hint shown) | before | 296 | 0.2 / 0.6 / 13.0 | 5.8 / 16.9 / 21.4 | 27.3 | 48 |
|  | after | 296 | 0.2 / 0.5 / 10.7 | 0.9 / 1.1 / 2.6 | 12.3 | 0 |
| cold: first Settings (full motion) | before | 144 | 0.2 / 1.2 / 7.6 | 8.8 / 12.4 / 15.9 | 16.3 | 0 |
|  | after | 144 | 0.1 / 0.8 / 6.1 | 1.3 / 1.6 / 2.6 | 12.5 | 0 |
| cold: first Settings (reduced motion) | before | 144 | 0.1 / 1.2 / 7.4 | 1.8 / 16.5 / 16.8 | 17.8 | 9 |
|  | after | 144 | 0.1 / 0.7 / 6.1 | 1.7 / 2.0 / 12.4 | 13.6 | 0 |
| cold: first Mug detail (full motion) | before | 288 | 0.2 / 0.4 / 7.4 | 1.7 / 12.1 / 17.6 | 18.4 | 5 |
|  | after | 288 | 0.1 / 0.4 / 4.6 | 1.1 / 1.5 / 2.3 | 7.0 | 0 |

### Timeline counts (one run per screen, raster thread)

These are the most load-independent numbers. `Encode` is `SurfaceFrame::Encode` per frame over the first 3 seconds after the tap.

| Screen | Run | Frames | Encode sum (ms) | Encode max (ms) | Frames with Encode over 8 ms | Glyph atlas time (ms) |
|---|---|---|---|---|---|---|
| Not yet owned, 12 rows | before | 33 | 165.6 | 21.8 | 8 | 120.3 |
| | after | 37 | 13.6 | 1.8 | 0 | 9.6 |
| Settings, full motion (page turn) | before | 18 | 119.0 | 14.1 | 9 | 102.3 |
| | after | 18 | 16.1 | 1.4 | 0 | 8.3 |
| Settings, reduced motion (fade) | before | 18 | 27.3 | 12.1 | 1 | 8.7 |
| | after | 18 | 47.7 | 22.5 | 1 | 13.1 |

## What did not improve, and why

- **Settings with reduced motion** has no scale on the page (the page fade keeps the live page), and its one slow frame is the first full-page fade (a `saveLayer` of the whole page plus first-use text). The table shows 9 late frames dropping to 0 in the cold run, but the single-run timeline shows no clear change in that one frame (8.7 vs 13.1 ms of glyph atlas, within the spread of repeated runs). Treat that as unproven. The 17.8 ms of the 2026-12-08 pass is now 13.6 ms total with raster at 12.4 ms max, under the budget.
- **Push Settings with full motion** still has one late first frame (18 ms raster). This frame builds the page, takes the snapshot (`toImageSync` of the whole page) and fills the atlas for the first time. It is one frame per push, and a snapshot of a full-screen page is not free.
- **Warm-up cost.** The warm-up frame itself is heavy on this emulator (60 to 210 ms in `Encode`, glyph atlas) and happens once, about half a second after the app goes idle. If a user taps in exactly that window the tap waits for it. It runs only when no frame is scheduled, and it is not repeated. I could not isolate its benefit from the snapshot fix on a quiet host, because the intermediate measurements (snapshot only, then snapshot and warm-up) were both taken under load. Under that load the cold Mug detail went from 66 of 138 late frames to 6 of 14, which suggests the warm-up helps screens whose text styles the first screen does not use. Keep it, and drop it if a real phone shows the idle frame as a problem.

## Tests that guard the fixes

- `test/ui/motion/pop_up_test.dart` (group `snapshots`): a playing item is drawn from a snapshot and a resting one live, only the items that play take a snapshot, and the reduced-motion fade snapshots too.
- `test/ui/motion/page_turn_test.dart` (group `snapshot`): snapshot on while the page turns in and out, off when flat, absent in the fade.
- `test/ui/glyph_warm_up_test.dart`: nothing on the first frame, one idle frame of faint text, removed after it, no second round, ignores pointers and semantics, waits while something animates, changes no layout.
- `test/ui/perf/first_frame_test.dart`: on Shelf with 12 mugs, Not yet owned with 12 rows, Settings, Mug detail and Overview there is no `Opacity`, `ShaderMask`, `BackdropFilter`, `ImageFiltered`, `ColorFiltered` or anti-aliased `ClipRRect`; and at rest (full and reduced motion) at most one pose box is a repaint boundary and no `SnapshotWidget` is still snapshotting.

## Caveats

- The emulator renders through Impeller GLES on the host GPU. Real phones mostly use Impeller Vulkan. The glyph atlas and re-rasterization behaviour is common to both backends, but the absolute milliseconds (and GL program compile costs) are an emulator artifact. Re-check on a real device before drawing conclusions about absolute times.
- No image pack on the emulator: image decode of `CatalogMugImage` pictures in Not yet owned rows, on the Shelf and in Mug detail was not measured.
- The snapshot is taken once, on the first visible frame, and is not refreshed while the item plays (at most 300 ms). If the row changes during the animation (for example a mark toggled in the first 300 ms), the change shows when the motion ends. Bilinear sampling of the texture can look very slightly soft during the motion, and it is sharp again at rest.
- One scenario per phase is a single timeline run. Millisecond values from the emulator vary between runs; the 8-repeat tables carry p50/p90/max, the timelines carry counts.
