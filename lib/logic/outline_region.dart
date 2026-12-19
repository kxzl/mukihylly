import 'dart:math';
import 'dart:ui' show Rect, Size;

import 'camera_frame.dart';

/// Where the mug outline sits on the scan screen, and which part of a camera
/// frame lies under it. The screen draws the outline at [outlineRect] and the
/// live scan crops the frame to [outlineRegion], so the two always agree.
abstract final class OutlineGeometry {
  /// Share of the view's width the outline takes (handle included). Large, so
  /// the mug fills most of the frame: more pixels for the cut-out and the
  /// match (the owner's ask of 2026-12-19; was 0.72). The scan screen zooms
  /// the camera in ([ScanCamera.zoom]) so the phone can stay far enough away
  /// to focus.
  static const double widthShare = 0.9;

  /// Height divided by width of the outline (`MugOutline.aspect`).
  static const double aspect = 0.92;

  /// Vertical place of the outline's centre, as an `Alignment.y`: -1 is the
  /// top, 1 the bottom.
  static const double alignY = -0.2;

  /// How much of its own size the crop grows round the outline, so a mug that
  /// is a little off still fits.
  static const double pad = 0.12;

  /// The outline in a view of [view] size.
  static Rect outlineRect(Size view) {
    final w = view.width * widthShare;
    final h = w * aspect;
    return Rect.fromLTWH(
      (view.width - w) / 2,
      (view.height - h) * (1 + alignY) / 2,
      w,
      h,
    );
  }

  /// The part of a frame with the width-to-height ratio [frameAspect] that lies
  /// under the outline of a view of [view] size, when the frame fills the view
  /// cropped, not stretched (as the preview does), grown by [pad].
  static FrameRegion outlineRegion(Size view, double frameAspect) {
    final r = outlineRect(view);
    // The frame is `frameAspect * s` wide and `s` high on screen.
    final s = max(view.width / frameAspect, view.height);
    final frameW = frameAspect * s;
    final ox = (view.width - frameW) / 2;
    final oy = (view.height - s) / 2;
    return FrameRegion(
      ((r.left - ox) / frameW).clamp(0.0, 1.0),
      ((r.top - oy) / s).clamp(0.0, 1.0),
      ((r.right - ox) / frameW).clamp(0.0, 1.0),
      ((r.bottom - oy) / s).clamp(0.0, 1.0),
    ).padded(pad);
  }
}

/// The camera settings of the quick scan.
abstract final class ScanCamera {
  /// The zoom the scan asks for (kept within what the camera allows). With the
  /// large outline ([OutlineGeometry.widthShare]) and no zoom, a mug fills the
  /// outline only at about 15 cm, closer than a phone's main camera focuses;
  /// the frames came out soft. At 2x the phone stays about 30 cm away. The
  /// stream (1080p) is a crop of a much larger sensor picture, so 2x costs no
  /// pixels; phones switch to a tele lens (which focuses only far away) at 3x
  /// or more, so 2x stays on the main camera.
  static const double zoom = 2.0;
}
