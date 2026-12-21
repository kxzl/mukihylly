import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_theme.dart' show BookTokens;
import 'motion_specs.dart';

/// What a [MotionPoseBox] looks like at animation value `t`: an opacity and a
/// transform, nothing else. A pose never allocates: it writes into the matrix
/// it is given.
abstract class MotionPose {
  const MotionPose();

  /// Opacity from 0 to 1. At 0 the child is not painted.
  double opacityAt(double t);

  /// Writes the transform at `t` into [out], which is the identity on entry,
  /// for a child of the given size. Returns false when the transform is the
  /// identity, so the box can skip its transform layer.
  bool writeTransform(Matrix4 out, double t, Size size);
}

/// Adds a perspective with the eye at distance [distance] to [m], with the
/// vanishing point at the origin of the current matrix. In place, no
/// allocation.
///
/// This is Flutter's usual convention, `setEntry(3, 2, 1 / distance)`: a
/// positive z is away from the eye. The prototype is CSS, where positive z
/// comes towards the eye, so every X and Y rotation here has the opposite
/// sign of the CSS one and looks the same.
void applyPerspective(Matrix4 m, double distance) {
  final Float64List s = m.storage;
  final double p = 1 / distance;
  s[8] += p * s[12];
  s[9] += p * s[13];
  s[10] += p * s[14];
  s[11] += p * s[15];
}

const double _toRadians = 3.141592653589793 / 180;

/// A fade from 0 to 1 over the first [end] of the animation. This is the
/// reduced motion pose: with [end] below 1 it finishes early, so a route
/// that runs for 280 ms fades in 150 ms.
class FadePose extends MotionPose {
  const FadePose({this.end = 1});

  /// Fraction of the animation the fade takes, above 0 and at most 1.
  final double end;

  @override
  double opacityAt(double t) => (t / end).clamp(0.0, 1.0);

  @override
  bool writeTransform(Matrix4 out, double t, Size size) => false;
}

/// A fade in over `t` from 0 to 1, then a fade out over `t` from 1 to 2.
class FadeInOutPose extends MotionPose {
  const FadeInOutPose();

  @override
  double opacityAt(double t) => (t <= 1 ? t : 2 - t).clamp(0.0, 1.0);

  @override
  bool writeTransform(Matrix4 out, double t, Size size) => false;
}

/// The page turn: the page swings around its left edge, the spine, with
/// perspective on the Y axis. At 0 it is turned 100 degrees away, at 1 it lies
/// flat. Past 90 degrees the back of the page would show, so it is hidden.
class PageTurnPose extends MotionPose {
  const PageTurnPose({this.curve = Curves.easeInOut});

  /// Easing of the turn, `AppMotion.pageTurnCurve`.
  final Curve curve;

  static const double _quarter = 1.5707963267948966;

  /// The eye distance for a page [width] wide. A page that swings towards the
  /// eye reaches it when its width equals the distance, and the picture
  /// breaks. 1200 logical pixels is fine for phones; a wider page gets an eye
  /// that is 1.5 times its width away, so the turn never gets closer than a
  /// third of the way to the eye.
  static double perspectiveFor(double width) =>
      width * 1.5 > AppMotion.pageTurnPerspective
      ? width * 1.5
      : AppMotion.pageTurnPerspective;

  // The page swings towards the viewer, so in Flutter's z it is a positive
  // angle (the prototype's rotateY(-100deg) in CSS).
  double _angle(double t) =>
      AppMotion.pageTurnDegrees * _toRadians * (1 - curve.transform(t));

  @override
  double opacityAt(double t) => _angle(t) > _quarter ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t >= 1) return false;
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    out
      ..translateByDouble(cx, cy, 0, 1)
      ..applyPerspectiveOf(perspectiveFor(size.width))
      ..translateByDouble(-cx, 0, 0, 1)
      ..rotateY(_angle(t))
      ..translateByDouble(0, -cy, 0, 1);
    return true;
  }
}

/// Pop-up of one item: it rises from the bottom edge, scale from 0.9, leaning
/// back 4 degrees to upright, opacity 0 to 1, with an overshoot. [timing] maps
/// the shared animation to this item, so each item gets its own start.
class PopUpPose extends MotionPose {
  const PopUpPose(this.timing);

  /// Maps the shared animation value to this item's progress. It carries the
  /// item's delay and the overshoot curve.
  final Curve timing;

  @override
  double opacityAt(double t) => timing.transform(t).clamp(0.0, 1.0);

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    final double e = timing.transform(t);
    if (e == 1) return false;
    final double cx = size.width / 2;
    final double scale =
        AppMotion.popUpFromScale + (1 - AppMotion.popUpFromScale) * e;
    out
      ..translateByDouble(cx, size.height, 0, 1)
      ..applyPerspectiveOf(MotionSpecs.popUpPerspective)
      ..rotateX(-AppMotion.popUpFromDegrees * _toRadians * (1 - e))
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -size.height, 0, 1);
    return true;
  }
}

/// A sticky note, hanging from its top edge at a fixed tilt. Over `t` from 0 to
/// 1 it flips down around the top edge with a small overshoot. Over `t` from 1
/// to 2 it peels off, up and to the side, and fades.
class StickyNotePose extends MotionPose {
  const StickyNotePose({this.tilt = 0, this.inCurve = Curves.easeOut});

  /// Resting tilt in radians. Fixed per note, never random per frame.
  final double tilt;

  /// Easing of the flip down, `AppMotion.noteCurve`.
  final Curve inCurve;

  @override
  double opacityAt(double t) {
    if (t <= 1) return inCurve.transform(t).clamp(0.0, 1.0);
    return 1 - MotionSpecs.noteOutCurve.transform(t - 1);
  }

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t == 1 && tilt == 0) return false;
    final double cx = size.width / 2;
    out
      ..translateByDouble(cx, 0, 0, 1)
      ..rotateZ(tilt);
    if (t <= 1) {
      final double e = inCurve.transform(t);
      out
        ..applyPerspectiveOf(MotionSpecs.notePerspective)
        ..rotateX(AppMotion.noteFlipDegrees * _toRadians * (1 - e));
    } else {
      final double u = MotionSpecs.noteOutCurve.transform(t - 1);
      out
        ..translateByDouble(
          MotionSpecs.notePeelDx * u,
          MotionSpecs.notePeelDy * u,
          0,
          1,
        )
        ..rotateZ(MotionSpecs.notePeelDegrees * _toRadians * u);
    }
    out.translateByDouble(-cx, 0, 0, 1);
    return true;
  }
}

/// The mark hop: the sticker grows from 1 to 1.12 and back, standing on its
/// bottom edge. Each half has the hop curve (an overshoot), like the prototype.
class HopPose extends MotionPose {
  const HopPose({this.curve = Curves.easeOut});

  /// Easing of each half, `AppMotion.hopCurve`.
  final Curve curve;

  @override
  double opacityAt(double t) => 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t <= 0 || t >= 1) return false;
    const double rise = AppMotion.hopScale - 1;
    final double scale = t < 0.5
        ? 1 + rise * curve.transform(t * 2)
        : AppMotion.hopScale - rise * curve.transform(t * 2 - 1);
    final double cx = size.width / 2;
    out
      ..translateByDouble(cx, size.height, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -size.height, 0, 1);
    return true;
  }
}

/// The lift of a flying mug card: over the first part of the flight it grows a
/// little, rises and tips, as if picked up off the paper, and by
/// `AppMotion.flightLiftEnd` it lies flat again. [lift] is the shared envelope,
/// so the paper-edge sliver under the card can follow the same rise.
class MugLiftPose extends MotionPose {
  const MugLiftPose();

  /// How far the card is lifted at flight time [t]: 0 flat, 1 at the top.
  /// Up quickly (ease out), down slowly (ease in and out).
  static double lift(double t) {
    const double peak = AppMotion.flightLiftPeak;
    const double end = AppMotion.flightLiftEnd;
    if (t <= 0 || t >= end) return 0;
    if (t <= peak) return Curves.easeOut.transform(t / peak);
    return 1 - Curves.easeInOut.transform((t - peak) / (end - peak));
  }

  @override
  double opacityAt(double t) => 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    final double e = lift(t);
    if (e == 0) return false;
    final double scale = 1 + (AppMotion.flightLiftScale - 1) * e;
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    out
      ..translateByDouble(cx, cy - AppMotion.flightLiftRise * e, 0, 1)
      ..rotateZ(-AppMotion.flightLiftDegrees * _toRadians * e)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    return true;
  }
}

/// A pop-up piece standing up on its base hinge: at progress 0 it lies
/// tipped back `BookTokens.foldDegrees` (almost flat on the page), at 1 it
/// stands upright. [timing] maps the page's stand value to this piece (its
/// stagger slot and the overshoot curve). The [hinge] stays fixed: it is the
/// line the piece is glued on. Opacity is always 1, so the box never adds an
/// opacity layer.
class StandUpPose extends MotionPose {
  const StandUpPose({
    this.timing = Curves.linear,
    this.hinge = Alignment.bottomCenter,
  });

  /// Maps the page's stand value to this piece's progress.
  final Curve timing;

  /// The hinge line, as an alignment in the piece's box. Only its y matters
  /// for the fold; its x is the vanishing point of the perspective.
  final Alignment hinge;

  /// The tilt at progress [e], in radians: negative tips the top away from
  /// the eye (Flutter's z, see [applyPerspective]).
  static double angle(double e) =>
      -BookTokens.foldDegrees * _toRadians * (1 - e);

  @override
  double opacityAt(double t) => 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) =>
      write(out, timing.transform(t.clamp(0.0, 1.0)), size, hinge);

  /// Writes the pose at progress [e] (0 flat, 1 standing) into [out] for a
  /// piece of [size] on [hinge]. Returns false when it is the identity.
  static bool write(Matrix4 out, double e, Size size, Alignment hinge) {
    if (e == 1) return false;
    final Offset h = hinge.alongSize(size);
    out
      ..translateByDouble(h.dx, h.dy, 0, 1)
      ..applyPerspectiveOf(BookTokens.perspective)
      ..rotateX(angle(e))
      ..translateByDouble(-h.dx, -h.dy, 0, 1);
    return true;
  }
}

/// A critter popping in late (owner decision D8): it grows from its base
/// with a spring and one bounce. At 0 it is not drawn (scale 0 means no
/// paint, never an opacity layer); at 1 it stands at rest.
class GagPose extends MotionPose {
  const GagPose();

  static const Curve _spring = SpringCurve(ratio: 0.45, stiffness: 80);

  @override
  double opacityAt(double t) => t <= 0 ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t >= 1) return false;
    final double e = _spring.transform(t.clamp(0.0, 1.0));
    final double cx = size.width / 2;
    out
      ..translateByDouble(cx, size.height, 0, 1)
      ..scaleByDouble(e, e, 1, 1)
      ..translateByDouble(-cx, -size.height, 0, 1);
    return true;
  }
}

/// A critter rising from behind an edge (the fox on Not yet owned): it comes
/// up from a whole box below its place with a slow end, and the caller clips it
/// at the edge. At 0 it is not drawn; at 1 it stands at rest.
class RisePose extends MotionPose {
  const RisePose();

  @override
  double opacityAt(double t) => t <= 0 ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t >= 1) return false;
    final double e = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
    out.translateByDouble(0, (1 - e) * size.height, 0, 1);
    return true;
  }
}

/// The old page of a page change turning away on the spine (its left edge):
/// at 0 it lies flat, at 1 it has turned `AppMotion.pageTurnDegrees` towards
/// the eye and over. Past 90 degrees its back would show, so it is hidden
/// (opacity 0 means not painted, never a layer). [reverse] turns the new
/// page in from the left over the old one instead: flat at 1.
class LeafPose extends MotionPose {
  const LeafPose({this.curve = Curves.easeInOut, this.reverse = false});

  /// Easing of the turn, `AppMotion.pageTurnCurve`.
  final Curve curve;

  /// True for a backward change: the leaf comes in, from turned to flat.
  final bool reverse;

  /// The turn at [t], in radians.
  double angle(double t) {
    final double e = curve.transform(t.clamp(0.0, 1.0));
    return AppMotion.pageTurnDegrees * _toRadians * (reverse ? 1 - e : e);
  }

  @override
  double opacityAt(double t) => angle(t) > PageTurnPose._quarter ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    final double a = angle(t);
    if (a == 0) return false;
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    out
      ..translateByDouble(cx, cy, 0, 1)
      ..applyPerspectiveOf(PageTurnPose.perspectiveFor(size.width))
      ..translateByDouble(-cx, 0, 0, 1)
      ..rotateY(a)
      ..translateByDouble(0, -cy, 0, 1);
    return true;
  }
}

/// Method form of [applyPerspective], so poses can chain it with `..`.
extension on Matrix4 {
  void applyPerspectiveOf(double distance) => applyPerspective(this, distance);
}
