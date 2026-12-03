# Guided capture: camera, outline overlay, manual shutter

Labels: (none)
Add `ready` when: issues #1, #8, #11 are merged

## Goal

Add a capture screen that shows the camera with a mug outline (handle on the right) and takes a photo when the user taps the shutter.

## Context

Read `docs/SPEC.md` (section 4, Camera v1) and `docs/research/recognition-and-capture.md`, section 3. This is the first of four capture issues: this one (camera, overlay, manual shutter), 20 (auto shutter), 21 (cutout), 22 (normalized canvas). Issue 23 connects them to a mug.

Files: `lib/ui/screens/capture_screen.dart`, `lib/ui/widgets/mug_outline.dart` (a `CustomPaint`, theme colours, no image asset), `lib/data/camera_gateway.dart`, tests. Use the `camera` package (flutter.dev, works on Android and iPhone; one new dependency, give the reason in the PR). Wrap it in a small `CameraGateway` interface (open, preview widget, take picture, dispose) so tests use a fake.

The screen: full-screen preview, the outline in the centre with a short hint under it ("Point the print at the camera, handle to the right"), a round shutter button, a close button. The screen returns the photo file path to its caller (`Navigator.pop`). Ask for the camera permission on first open, with a short reason; if refused or no camera, show one plain message and a close button, never a crash. Lock to portrait. Release the camera when the screen closes or the app goes to the background.

Performance: nothing from this feature runs at app start; the camera opens only on this screen. The preview does not rebuild the widget tree on every frame; the outline is a separate `RepaintBoundary`. Android: `minSdk 24` as in the shell.

## Acceptance criteria

- [ ] The screen shows the preview and the outline; the shutter takes a picture through the gateway and returns its path (fake gateway test).
- [ ] Permission refused, no camera and a camera error each show a message from the strings file and a way out; none crashes (fake gateway tests).
- [ ] The camera is disposed on close and on pause (test with the fake gateway).
- [ ] The outline is drawn with the theme, with the handle on the right; a golden-free test checks it paints without error at two sizes.
- [ ] `camera` is the only new package. The permission entries are in the Android manifest. `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

Auto shutter (issue 20), cutout (issue 21), normalized canvas (issue 22), saving the photo for a mug (issue 23), a gallery picker, front camera, flash controls, landscape.
