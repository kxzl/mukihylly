import 'package:flutter/animation.dart';

/// Motion values that `AppMotion` (`lib/theme/app_motion.dart`) does not have
/// yet. Everything else (durations, curves, the page turn angle, the pop-up
/// scale and tilt, the hop scale, the note flip angle, the stagger plan) is read
/// from `AppMotion`. Move these into `AppMotion` when it grows them, then
/// delete this file.
abstract final class MotionSpecs {
  /// How long an info toast stays before it peels off (owner decision,
  /// 2026-12-08).
  static const Duration noteHold = Duration(milliseconds: 4000);

  /// How long an error toast stays: longer, so the text can be read.
  static const Duration noteHoldError = Duration(milliseconds: 4000);

  /// How long a toast with an Undo button stays: long enough to notice it and
  /// reach for it.
  static const Duration noteHoldUndo = Duration(milliseconds: 10000);

  /// How long a slip with a rubber stamp stays: the stamp lands after the slip
  /// is up, so the slip keeps the time of an info toast after that.
  static const Duration noteHoldStamp = Duration(milliseconds: 4400);

  /// The stamp comes down onto the slip: scale from [stampScale] to 1, tilt
  /// from [stampTiltFrom] degrees.
  static const Duration stampThump = Duration(milliseconds: 180);
  static const double stampScale = 1.4;
  static const double stampTiltFrom = 8;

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
