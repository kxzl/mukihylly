import 'dart:math';
import 'dart:ui' show Rect, Size;

import 'camera_frame.dart';

/// Where the mug outline sits on the scan screen, and which part of a camera
/// frame lies under it. The screen draws the outline at [outlineRect] and the
/// live scan crops the frame to [outlineRegion], so the two always agree.
abstract final class OutlineGeometry {
  /// Share of the view's width the outline takes (handle included). The
  /// owner asked for a big outline at 1x (2026-12-19: no zoom; then "twice as
  /// big" than 0.55): the mug fills it at about 15 to 20 cm. The live crop
  /// follows it ([outlineRegion]) and is scaled to 640 px for the cut.
  static const double widthShare = 0.9;

  /// Height divided by width of the outline (`MugOutline.aspect`).
  static const double aspect = 0.92;

  /// Vertical place of the outline's centre, as an `Alignment.y`: -1 is the
  /// top, 1 the bottom.
  static const double alignY = -0.2;

  /// The most of the view's height the outline takes on a [_wide] view, where
  /// the width alone would put it off the screen or under the hint.
  static const double heightShare = 0.46;

  /// A view wider than this share of its height: no phone held upright.
  static const double _wide = 0.7;

  /// How much of its own size the crop grows round the outline, so a mug that
  /// is a little off still fits.
  static const double pad = 0.12;

  /// The outline in a view of [view] size.
  static Rect outlineRect(Size view) {
    final full = view.width * widthShare;
    final w = view.width > view.height * _wide
        ? min(full, view.height * heightShare / aspect)
        : full;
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
