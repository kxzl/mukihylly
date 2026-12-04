# Guided capture: normalized canvas with soft shadow

Labels: (none)
Add `ready` when: issue #1 is merged

## Goal

Turn a cutout into one standard picture: the mug scaled to fit a fixed canvas with fixed margins, centred, evenly lit, with a soft shadow baked in.

## Context

Read `docs/research/recognition-and-capture.md`, section 3 (step 4). Pure Dart, no plugin, so it works on Android and iPhone and is easy to test.

Files: `lib/logic/normalize_photo.dart`, `lib/theme/photo_canvas.dart` (the canvas size, margins and shadow settings as named constants; the same numbers are given to the maintainer for the image pack, so the user photos and catalog images match), tests. Input: RGBA pixels with alpha (from issue 21, or generated in tests). Output: PNG bytes with a transparent background.

Steps, in an isolate (`compute` or `Isolate.run`), never in `build`:

1. Crop to the bounding box of the mask (alpha above a threshold). Fill small holes in the alpha and smooth the edge a little.
2. Scale the mug to fit the canvas inside the margins and centre it. Canvas 384 x 384 px (a named constant).
3. Exposure and white balance: scale each channel so the mean of the mug's mid-tone pixels moves toward a target, with the correction clamped so a red mug stays red and a white mug stays white. Ignore the brightest pixels (glare) in the mean.
4. Draw one soft elliptical shadow under the mug into the picture (a few blurred layers made once here, not at run time). The app never draws a shadow at run time.
5. Encode as PNG with `dart:ui`; no package. Target under 150 KB per picture. If real photos exceed it, say so in the PR and propose an option.

## Acceptance criteria

- [ ] Generated mugs of different sizes and positions (a wide one, a tall one, one off-centre) come out on the same canvas size with the same margins; the bounding box is centred within 1 px.
- [ ] A dark and a bright copy of the same generated mug come out with mean brightness within a small tolerance, and a strongly coloured mug keeps its hue (unit test on mean hue).
- [ ] The output has a transparent background and a soft shadow below the mug (alpha test on a few pixels); the pixels outside the shadow and mug stay fully transparent.
- [ ] An empty or all-transparent input throws a clear error, not a crash.
- [ ] The work runs off the UI thread (test or code comment shows where). No new package. `flutter analyze` and `flutter test` pass.

## Out of scope

The cutout itself (issue 21), the camera (issues 19 and 20), a studio look or colour accuracy, saving the file for a mug (issue 23), WebP output.
