// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../book/book_gag.dart';
import '../book/book_page.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';
import 'page_curl.dart';

/// The paper slide as a route transition (owner decision 2026-12-21): the
/// new page slides in from the right over the old one in
/// `SlideMotion.slide` (240 ms), flat, with a hard flat shadow band and a
/// pencil line down its leading (left) edge. On pop the same slide runs
/// backwards. The page stays live: it is only moved, never scaled, so it
/// needs no snapshot. It takes taps at its resting rect from 0 ms.
///
/// The page under it drifts `SlideMotion.drift` of the width to the left
/// when [secondaryAnimation] runs ([PageTurnRoute] passes it only when the
/// route on top is a slide too, never under the mug flight).
///
/// When `MediaQuery.disableAnimationsOf` is true the page fades in over
/// `AppMotion.fade` (150 ms) instead and nothing moves. The route itself
/// still runs for 240 ms, because a route reads its length before it has a
/// context; the fade is the first 150 ms of it.
///
/// Fits the `transitionsBuilder` of a `PageRouteBuilder`, and is what
/// [PageTurnTransitionsBuilder] and [PageTurnRoute] call.
Widget buildPageTurnTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  return PaperSlideTransition(
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
  );
}

/// The paper slide of [buildPageTurnTransition]: [animation] slides the page
/// in, [secondaryAnimation] drifts it left under the next one.
class PaperSlideTransition extends StatefulWidget {
  const PaperSlideTransition({
    super.key,
    required this.animation,
    this.secondaryAnimation = kAlwaysDismissedAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<PaperSlideTransition> createState() => _PaperSlideTransitionState();
}

class _PaperSlideTransitionState extends State<PaperSlideTransition> {
  static const MotionPose _slide = SlidePose(1, 0);
  static const MotionPose _drift = SlidePose(0, -SlideMotion.drift);

  late CurvedAnimation _in;
  late CurvedAnimation _out;
  bool _reduced = false;
  Animation<double>? _watchedIn;
  Animation<double>? _watchedOut;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.of(context).reduced;
    if (_watchedIn == null || reduced != _reduced) {
      _reduced = reduced;
      _update();
    }
  }

  @override
  void didUpdateWidget(PaperSlideTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation) ||
        !identical(oldWidget.secondaryAnimation, widget.secondaryAnimation)) {
      _dispose();
      _update();
    }
  }

  void _update() {
    if (_watchedIn != null) _dispose();
    if (_reduced) {
      // Going in the fade is the first part of the run, going out it is the
      // last part, so it starts at once in both directions.
      final double part =
          AppMotion.reducedMotion.fade.inMicroseconds /
          SlideMotion.duration.inMicroseconds;
      _in = CurvedAnimation(
        parent: widget.animation,
        curve: Interval(0, part),
        reverseCurve: Interval(1 - part, 1),
      );
    } else {
      _in = CurvedAnimation(
        parent: widget.animation,
        curve: SlideMotion.curve,
        reverseCurve: SlideMotion.reverseCurve,
      );
    }
    _out = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: SlideMotion.curve,
      reverseCurve: SlideMotion.reverseCurve,
    );
    _watchedIn = widget.animation..addStatusListener(_onStatus);
    _watchedOut = widget.secondaryAnimation..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (mounted) setState(() {});
  }

  void _dispose() {
    _watchedIn?.removeStatusListener(_onStatus);
    _watchedOut?.removeStatusListener(_onStatus);
    _watchedIn = _watchedOut = null;
    _in.dispose();
    _out.dispose();
  }

  @override
  void dispose() {
    _dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool moving = widget.animation.status.isAnimating;
    final AnimationStatus out = widget.secondaryAnimation.status;
    final bool drifting =
        !_reduced && (out.isAnimating || out == AnimationStatus.completed);
    // One tree shape at rest and in motion: only the modes switch.
    return MotionPoseBox(
      animation: _out,
      pose: _drift,
      mode: drifting ? MotionPoseMode.play : MotionPoseMode.rest,
      hitAtRest: true,
      child: MotionPoseBox(
        animation: _in,
        pose: _reduced ? const FadePose() : _slide,
        mode: moving ? MotionPoseMode.play : MotionPoseMode.rest,
        hitAtRest: true,
        child: CustomPaint(
          foregroundPainter: moving && !_reduced
              ? SlideEdgePainter(PaperInk.of(context))
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}

/// The leading edge of a sliding page: a flat hard shadow band
/// (`SlideMotion.shadowBand`) on the page under it, just left of the edge,
/// and a pencil line down the edge. Painted once: it moves with the page.
class SlideEdgePainter extends CustomPainter {
  const SlideEdgePainter(this.colors);

  final PaperInk colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(
        -SlideMotion.shadowBand,
        0,
        SlideMotion.shadowBand,
        size.height,
      ),
      Paint()..color = colors.shadow,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, SlideMotion.edgeLine, size.height),
      Paint()..color = colors.edge,
    );
  }

  @override
  bool shouldRepaint(SlideEdgePainter oldDelegate) =>
      oldDelegate.colors != colors;
}

/// A [PageTransitionsBuilder] for the paper slide. Use it in
/// `PageTransitionsTheme(builders: {TargetPlatform.android: ...})` so every
/// `MaterialPageRoute` slides like a sheet of paper. (The page under it does
/// not drift: only [PageTurnRoute] knows what is pushed over it.)
class PageTurnTransitionsBuilder extends PageTransitionsBuilder {
  const PageTurnTransitionsBuilder();

  @override
  Duration get transitionDuration => SlideMotion.duration;

  @override
  Duration get reverseTransitionDuration => SlideMotion.duration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return PaperSlideTransition(animation: animation, child: child);
  }
}

/// A route that slides the page in like a sheet of paper.
/// `Navigator.push(context, PageTurnRoute(builder: ...))`. A tap on the new
/// page while it slides in jumps the slide to its end.
class PageTurnRoute<T> extends PageRouteBuilder<T>
    implements StandsUpWhileMoving {
  PageTurnRoute({
    required WidgetBuilder builder,
    super.settings,
    super.fullscreenDialog,
    super.maintainState,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: buildPageTurnTransition,
         transitionDuration: SlideMotion.duration,
         reverseTransitionDuration: SlideMotion.duration,
       );

  /// True while the route on top of this one slides too: only then does
  /// this page drift under it.
  bool _nextSlides = false;

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    _nextSlides = nextRoute is PageTurnRoute;
    super.didChangeNext(nextRoute);
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    _nextSlides = nextRoute is PageTurnRoute;
    super.didPopNext(nextRoute);
  }

  void _onPointerDown(PointerDownEvent event) {
    final AnimationController? c = controller;
    if (c != null && c.status == AnimationStatus.forward) c.value = 1;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return Listener(
      onPointerDown: _onPointerDown,
      child: PaperSlideTransition(
        animation: animation,
        secondaryAnimation: _nextSlides
            ? secondaryAnimation
            : kAlwaysDismissedAnimation,
        child: child,
      ),
    );
  }
}

/// The route of every pushed page except the mug (owner decision D3): the
/// new page slides in ([PageTurnRoute]) and its pieces stand up as it
/// comes (a `BookPage` starts its stand-up with this route's animation).
/// The page under it folds flat in the first half of the slide, driven by
/// its own route's `secondaryAnimation` (`BookPage` listens), and stands up
/// again on the way back. Each push counts as a page change for the gag
/// seed (`BookGag.turns`).
class BookTurnRoute<T> extends PageTurnRoute<T> {
  BookTurnRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
    super.maintainState,
  });

  @override
  TickerFuture didPush() {
    BookGag.turns++;
    return super.didPush();
  }
}
