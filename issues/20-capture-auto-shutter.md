# Guided capture: auto shutter

Labels: (none)
Add `ready` when: issue #19 is merged

## Goal

On the capture screen, take the photo by itself when the mug is centred in the outline, the phone is steady and the picture is sharp.

## Context

Read `docs/research/recognition-and-capture.md`, section 3 (step 2). The manual shutter from issue 19 stays and always works.

Files: `lib/logic/shot_gate.dart` (pure functions on a small grey image), `lib/data/frame_analyzer.dart`, changes to the capture screen and `CameraGateway` (an image stream of small frames), tests. No new package: no sensors package and no ML Kit here.

Three checks on a downsized luma frame (for example 96 px wide), a few times a second, off the UI thread:

- **Sharp:** variance of the Laplacian above a threshold.
- **Steady:** mean absolute difference to the previous frame below a threshold, for a run of frames.
- **Centred:** the area inside the outline has clearly more edge detail or contrast than a band just outside it, and the detail is not cut by the frame edge. A cheap heuristic is enough. Tune the thresholds on a few real photos and say in the PR how you did. If the heuristic is not reliable, say so; the manual shutter is the way out.

When all three hold for about 0.8 s, the outline turns to the "ready" colour and the shot is taken (one shot only, then the screen returns as in issue 19). Any one failing resets the timer. Show a small hint of what is missing ("Hold still", "Move closer", "Too blurry"). Turn the analysis off when the screen is paused.

Performance: the stream frames are analysed one at a time and dropped if the analyser is busy. Never decode a full frame to RGBA on the UI thread.

## Acceptance criteria

- [ ] Unit tests with generated frames: a sharp frame passes and a blurred copy fails; two equal frames are steady and two shifted frames are not; a frame with a dark mug shape in the outline is centred and an empty or off-centre one is not.
- [ ] A widget test with a fake frame stream shows the shot is taken only after all three hold for the full time, and that one failing frame resets it.
- [ ] The manual shutter still works while auto shutter is on, and a manual shot cancels a pending auto shot (no double shot).
- [ ] Frames are dropped, not queued, when analysis is slower than the stream (test with a slow fake analyser).
- [ ] Hints come from the strings file. No new package. `flutter analyze` and `flutter test` pass.

## Out of scope

Object detection with ML Kit, accelerometer input, exposure and focus lock, a setting to turn auto shutter off.
