import 'dart:math' as math;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// The app's scroll behavior: Material's, but with no overscroll indicator.
/// Android's stretch (and the older glow) is gone; a [BookPage] shows the
/// paper lift ([PaperLift]) instead, and other scrollables simply stop at
/// their end. The physics stay the platform's own: clamping on Android,
/// bouncing on iOS (where [PaperLift] follows the bounce).
class PaperLiftScrollBehavior extends MaterialScrollBehavior {
  const PaperLiftScrollBehavior();

  /// Pretends to run on this platform, for the web preview (`?platform=`):
  /// a browser on a desktop would scroll with iOS physics. Only
  /// `lib/main_preview.dart` sets it; the app never does.
  static TargetPlatform? platformOverride;

  @override
  TargetPlatform getPlatform(BuildContext context) =>
      platformOverride ?? super.getPlatform(context);

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// The paper lift: how far the floor sheet's free edge is lifted, from -1 to
/// 1, as a [ValueListenable]. 0 is flat. Positive at the leading end (the top),
/// negative at the trailing end (the bottom): it has the sign of the way the
/// page was pushed, so a viewer reads it as the page following the finger.
///
/// Feed it the page's scroll notifications ([handle]). On iOS, whose bouncing
/// physics send no overscroll notification, the lift follows the bounce
/// itself (how far the position is out of range). On Android's clamping
/// physics, while a finger drags past the end the lift follows it (`BookTokens.liftDrag` dp of drag for
/// the full lift). A fling that hits the end gives a small kick by its speed.
/// When the finger lets go, or the kick is given, the lift settles back to
/// flat in `AppMotion.liftSettle`. Under reduced motion there is no lift.
///
/// It only changes [value]: the listeners (the sheet painter, [PaperLiftSkew])
/// repaint, nothing rebuilds the page.
class PaperLift extends ValueNotifier<double> {
  PaperLift(TickerProvider vsync)
    : _settle = AnimationController(vsync: vsync),
      super(0) {
    _settle.addListener(_tick);
  }

  final AnimationController _settle;
  Curve _curve = Curves.linear;
  double _from = 0;

  /// The finger's drag past the end so far, in dp, with the sign of the
  /// overscroll (negative at the top).
  double _pull = 0;

  /// The skew of the floor for a lift of [lift], as a matrix: hinged at the
  /// left edge (the spine, the gutter being a few dp wide), the right edge moves `BookTokens.liftRise * lift` dp down
  /// (up when negative). Text stays flat in its plane.
  static Matrix4 skewOf(double lift, double width) {
    final m = Matrix4.identity();
    if (width > 0) m.setEntry(1, 0, lift * BookTokens.liftRise / width);
    return m;
  }

  /// Handles a scroll notification of the page's own scroll view. Returns
  /// false: the notification goes on to the ancestors.
  bool handle(ScrollNotification n, AppMotion motion) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (motion.reduced) {
      if (value != 0) _reset();
      return false;
    }
    final out = _outOfRange(n.metrics);
    if (out != 0) {
      // Bouncing physics (iOS): the position itself is past the end, in a
      // drag and in the spring back. The lift follows it and needs no settle.
      if (n is ScrollUpdateNotification) {
        _settle.stop();
        _pull = out.clamp(-BookTokens.liftDrag, BookTokens.liftDrag);
        value = -_pull / BookTokens.liftDrag;
      }
    } else if (n is ScrollStartNotification) {
      _settle.stop();
      _pull = -value * BookTokens.liftDrag;
    } else if (n is OverscrollNotification) {
      if (n.dragDetails != null) {
        _pull = (_pull + n.overscroll).clamp(
          -BookTokens.liftDrag,
          BookTokens.liftDrag,
        );
        value = -_pull / BookTokens.liftDrag;
      } else if (n.overscroll != 0) {
        _kick(n, motion);
      }
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      // The finger turns back from the end: the lift follows it down.
      final delta = n.scrollDelta ?? 0;
      if (_pull > 0 && delta < 0) {
        _pull = math.max(0, _pull + delta);
        value = -_pull / BookTokens.liftDrag;
      } else if (_pull < 0 && delta > 0) {
        _pull = math.min(0, _pull + delta);
        value = -_pull / BookTokens.liftDrag;
      }
    } else if (n is ScrollEndNotification) {
      _pull = 0;
      _release(motion);
    }
    return false;
  }

  /// How far [m] is past its nearest end, with the sign of an overscroll
  /// (negative at the top), or 0 within range.
  static double _outOfRange(ScrollMetrics m) {
    if (m.pixels < m.minScrollExtent) return m.pixels - m.minScrollExtent;
    if (m.pixels > m.maxScrollExtent) return m.pixels - m.maxScrollExtent;
    return 0;
  }

  /// A fling hit the end: lift by its speed, then settle.
  void _kick(OverscrollNotification n, AppMotion motion) {
    final share = math.min(
      BookTokens.liftFlingMax,
      n.velocity.abs() / BookTokens.liftFlingVelocity,
    );
    // A drag that lifted the page more than that goes on settling.
    if (share > value.abs()) {
      _settle.stop();
      value = -n.overscroll.sign * share;
    }
    _release(motion);
  }

  void _release(AppMotion motion) {
    if (value == 0 || _settle.isAnimating) return;
    _from = value;
    _curve = motion.liftSettleCurve;
    _settle.duration = motion.liftSettle;
    _settle.forward(from: 0);
  }

  void _tick() => value = _from * (1 - _curve.transform(_settle.value));

  void _reset() {
    _settle.stop();
    _pull = 0;
    value = 0;
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }
}

/// Skews [child], [width] dp wide, by the [lift] (see [PaperLift.skewOf]).
/// Only the transform changes with the lift; [child] is not rebuilt.
class PaperLiftSkew extends StatelessWidget {
  const PaperLiftSkew({
    super.key,
    required this.lift,
    required this.width,
    required this.child,
  });

  final ValueListenable<double> lift;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: lift,
    child: child,
    builder: (context, value, child) =>
        Transform(transform: PaperLift.skewOf(value, width), child: child),
  );
}
