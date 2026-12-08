// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_motion.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';

/// The page turn as a route transition: the new page swings in around its
/// left edge (the spine) with perspective, in `AppMotion.pageTurn` (280 ms).
/// On pop the same turn runs backwards. The page below stays still.
///
/// When `MediaQuery.disableAnimationsOf` is true the page fades in over
/// `AppMotion.fade` (150 ms) instead. The route itself still runs for 280 ms,
/// because a route reads its length before it has a context; the fade is the
/// first 150 ms of it.
///
/// Fits the `transitionsBuilder` of a `PageRouteBuilder`, and is what
/// [PageTurnTransitionsBuilder] and [PageTurnRoute] call.
// TODO(design): The prototype turns the old page away on the way forward and
// the new page in on the way back. A route in Flutter draws the new page on
// top, so here the new page always turns in and pop turns it away. Is that
// close enough?
// TODO(design): The prototype page has no edge or shadow, so the turn reads
// flat. Should the turning page get an edge line (not a shadow)?
Widget buildPageTurnTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  return _PageTurnTransition(animation: animation, child: child);
}

/// Holds the pose between frames: the route rebuilds its transition on every
/// tick, and a pose is only made again when the motion tokens change.
class _PageTurnTransition extends StatefulWidget {
  const _PageTurnTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_PageTurnTransition> createState() => _PageTurnTransitionState();
}

class _PageTurnTransitionState extends State<_PageTurnTransition> {
  late MotionPose _pose;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppMotion motion = AppMotion.of(context);
    _pose = motion.reduced
        ? FadePose(
            end:
                motion.fade.inMicroseconds /
                AppMotion.standard.pageTurn.inMicroseconds,
          )
        : PageTurnPose(curve: motion.pageTurnCurve);
  }

  @override
  Widget build(BuildContext context) {
    return MotionPoseBox(
      animation: widget.animation,
      pose: _pose,
      child: widget.child,
    );
  }
}

/// A [PageTransitionsBuilder] for the page turn. Use it in
/// `PageTransitionsTheme(builders: {TargetPlatform.android: ...})` so every
/// `MaterialPageRoute` turns like a page.
class PageTurnTransitionsBuilder extends PageTransitionsBuilder {
  const PageTurnTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.standard.pageTurn;

  @override
  Duration get reverseTransitionDuration => AppMotion.standard.pageTurn;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildPageTurnTransition(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

/// A route that turns the page. `Navigator.push(context, PageTurnRoute(builder: ...))`.
class PageTurnRoute<T> extends PageRouteBuilder<T> {
  PageTurnRoute({
    required WidgetBuilder builder,
    super.settings,
    super.fullscreenDialog,
    super.maintainState,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: buildPageTurnTransition,
         transitionDuration: AppMotion.standard.pageTurn,
         reverseTransitionDuration: AppMotion.standard.pageTurn,
       );
}
