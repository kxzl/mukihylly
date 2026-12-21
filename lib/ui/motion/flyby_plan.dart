import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../pencil/pencil_critters.dart';

/// What the flying bird looks like at one moment of the flyby.
@immutable
class FlybyPose {
  const FlybyPose({
    required this.topLeft,
    required this.angle,
    required this.kind,
    required this.pose,
    required this.opacity,
  });

  /// Where the bird's box is, in global coordinates.
  final Offset topLeft;

  /// Tilt in radians.
  final double angle;
  final PencilCritterKind kind;
  final int pose;

  /// 1 for solid; under reduced motion the bird fades instead of flying.
  final double opacity;
}

/// The flyby easter egg of the bird (five taps): it crouches, flies over the
/// page on one arc, lands on a mug handle, sits a while, tilts its head, and
/// hops back to its perch. Under reduced motion it does not fly: it fades out,
/// fades in on the handle, sits, and fades back. A pure timeline of
/// milliseconds, so a test can read any moment.
class FlybyPlan {
  const FlybyPlan({
    required this.from,
    required this.to,
    this.reduced = false,
    this.onSpot = false,
  });

  /// The perch (top left of the bird's box), global.
  final Offset from;

  /// The landing place (top left of the bird's box), global.
  final Offset to;

  /// True for the fade version.
  final bool reduced;

  /// True when there is no mug to land on: the bird hops on the spot.
  final bool onSpot;

  static const int crouch = 150;
  static const int flightEnd = 950;
  static const int landEnd = 1100;
  static const int tiltStart = 1500;
  static const int tiltEnd = 2300;
  static const int sitEnd = 4000;
  static const int returnEnd = 4800;

  /// Reduced motion: the fade length.
  static const int fade = 150;

  /// The whole egg in milliseconds.
  int get total => reduced ? 3600 : returnEnd;

  Offset _arc(Offset a, Offset b, double u) {
    final lift = onSpot ? 34.0 : math.max(70.0, (b - a).distance * 0.3);
    final mid = Offset.lerp(a, b, 0.5)! - Offset(0, lift * 2);
    final k = Curves.easeInOut.transform(u);
    final p = Offset.lerp(a, mid, k)!;
    final q = Offset.lerp(mid, b, k)!;
    return Offset.lerp(p, q, k)!;
  }

  /// The bird at [ms] into the egg.
  FlybyPose at(int ms) {
    final t = ms.clamp(0, total);
    final sitting = t >= tiltStart && t < tiltEnd;
    var kind = PencilCritterKind.bird;
    var pose = sitting ? 1 : 0;
    if (reduced) {
      // Fade out on the perch, fade in on the handle, sit, fade back.
      var opacity = 1.0;
      var place = from;
      if (t < fade) {
        opacity = 1 - t / fade;
      } else if (t < 2 * fade) {
        place = to;
        opacity = (t - fade) / fade;
      } else if (t < 3300) {
        place = to;
      } else if (t < 3300 + fade) {
        place = to;
        opacity = 1 - (t - 3300) / fade;
      } else {
        opacity = (t - 3300 - fade) / fade;
      }
      return FlybyPose(
        topLeft: place,
        angle: 0,
        kind: kind,
        pose: t >= 600 && t < 1400 && place == to ? 1 : 0,
        opacity: opacity.clamp(0.0, 1.0),
      );
    }
    if (t < crouch) {
      return FlybyPose(
        topLeft: from,
        angle: 0,
        kind: kind,
        pose: 3,
        opacity: 1,
      );
    }
    if (t < flightEnd) {
      final u = (t - crouch) / (flightEnd - crouch);
      return FlybyPose(
        topLeft: _arc(from, to, u),
        angle: -0.25 + 0.5 * u,
        kind: PencilCritterKind.birdHop,
        pose: 0,
        opacity: 1,
      );
    }
    if (t < sitEnd) {
      if (t < landEnd) pose = 0;
      return FlybyPose(
        topLeft: to,
        angle: 0,
        kind: kind,
        pose: pose,
        opacity: 1,
      );
    }
    final u = (t - sitEnd) / (returnEnd - sitEnd);
    kind = u < 1 ? PencilCritterKind.birdHop : PencilCritterKind.bird;
    return FlybyPose(
      topLeft: _arc(to, from, u),
      angle: -0.25 + 0.5 * u,
      kind: kind,
      pose: 0,
      opacity: 1,
    );
  }
}
