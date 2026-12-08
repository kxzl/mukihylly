import 'package:flutter/animation.dart';

/// Motion values that `AppMotion` (`lib/theme/app_motion.dart`) does not have
/// yet. Everything else (durations, curves, the page turn angle, the pop-up
/// scale and tilt, the hop scale, the note flip angle, the stagger plan) is read
/// from `AppMotion`. Move these into `AppMotion` when it grows them, then
/// delete this file.
abstract final class MotionSpecs {
  /// How long a toast stays before it peels off.
  // TODO(design): The guide gives no hold time for a toast. The prototype
  // uses 1800 ms. Is that right, and should errors stay longer?
  static const Duration noteHold = Duration(milliseconds: 1800);

  /// Sticky note peel-off (prototype `note-out`): ease-in, up and to the side.
  static const Curve noteOutCurve = Curves.easeIn;

  /// Eye distance of the pop-up (prototype `pop-up`).
  static const double popUpPerspective = 600;

  /// Eye distance of the sticky note flip (prototype `note-in`).
  static const double notePerspective = 500;

  /// The peel-off moves this far right and up, and turns this many degrees.
  static const double notePeelDx = 48;
  static const double notePeelDy = -36;
  static const double notePeelDegrees = 14;
}
