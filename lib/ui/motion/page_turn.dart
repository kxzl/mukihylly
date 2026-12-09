// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../book/book_gag.dart';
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
///
/// While the page turns, its free edge (the right one) has a thin solid line in
/// the pencil colour, so the turn reads as a sheet of paper. It is a line only:
/// no shadow, no blur. It is gone once the page lies flat, and with reduced
/// motion there is no line.
// TODO(design): The prototype turns the old page away on the way forward and
// the new page in on the way back. A route in Flutter draws the new page on
// top, so here the new page always turns in and pop turns it away. The owner
// found this close enough (Q29, 2026-12-08).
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
  late Animation<double> _animation;
  CurvedAnimation? _fade;

  /// While the page turns, it is drawn from one picture taken when it first
  /// shows. Impeller keeps no raster cache, so a page that turns in perspective
  /// would draw all its glyphs again at a new size on every frame.
  final SnapshotController _snapshot = SnapshotController();
  Animation<double>? _watched;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(_PageTurnTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) _update();
  }

  void _update() {
    final AppMotion motion = AppMotion.of(context);
    _fade?.dispose();
    _fade = null;
    _watched?.removeStatusListener(_onTurnStatus);
    _watched = widget.animation..addStatusListener(_onTurnStatus);
    _onTurnStatus(widget.animation.status);
    if (motion.reduced) {
      // The route runs for the page turn time, the fade for `fade`. Going in
      // the fade is the first part of the run, going out it is the last part,
      // so it starts at once in both directions.
      final double part =
          motion.fade.inMicroseconds /
          AppMotion.standard.pageTurn.inMicroseconds;
      _fade = CurvedAnimation(
        parent: widget.animation,
        curve: Interval(0, part),
        reverseCurve: Interval(1 - part, 1),
      );
      _animation = _fade!;
      _pose = const FadePose();
    } else {
      _animation = widget.animation;
      _pose = PageTurnPose(curve: motion.pageTurnCurve);
    }
  }

  /// The picture is used only while the page is turning, and only for the
  /// turn: a fade has no scale, so the page stays live.
  void _onTurnStatus(AnimationStatus status) {
    _snapshot.allowSnapshotting =
        _fade == null &&
        (status == AnimationStatus.forward ||
            status == AnimationStatus.reverse);
  }

  @override
  void dispose() {
    _watched?.removeStatusListener(_onTurnStatus);
    _fade?.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MotionPoseBox(
      animation: _animation,
      pose: _pose,
      child: _fade != null
          ? widget.child
          : _EdgeLine(
              animation: _animation,
              child: SnapshotWidget(
                controller: _snapshot,
                mode: SnapshotMode.permissive,
                child: widget.child,
              ),
            ),
    );
  }
}

/// Draws [child] with a thin line down its right edge while [animation] runs.
/// Only the line rebuilds when the animation ticks; [child] is passed through,
/// so the turn never rebuilds the page.
class _EdgeLine extends StatelessWidget {
  const _EdgeLine({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // A plain ThemeData (no Cottage palette) falls back to its outline colour.
    final Color color =
        theme.extension<AppColors>()?.pencil ?? theme.colorScheme.outline;
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        child,
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: AppSizes.pageEdgeLine,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: animation,
              builder: (BuildContext context, Widget? _) {
                final AnimationStatus status = animation.status;
                final bool turning =
                    status == AnimationStatus.forward ||
                    status == AnimationStatus.reverse;
                return turning
                    ? ColoredBox(color: color)
                    : const SizedBox.shrink();
              },
            ),
          ),
        ),
      ],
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

/// The route of every pushed book page except the mug (owner decision D3):
/// the new page turns in on the spine, then its pieces stand up (the page
/// waits for this route's animation, see `BookPage`). Each push counts as a
/// page change for the gag seed (`BookGag.turns`).
///
/// A1 turns like [PageTurnRoute]; A2 also folds the old page flat on
/// `secondaryAnimation`. It replaces [PageTurnRoute] once every page is a
/// book page.
class BookTurnRoute<T> extends PageRouteBuilder<T> {
  BookTurnRoute({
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

  @override
  TickerFuture didPush() {
    BookGag.turns++;
    return super.didPush();
  }
}
