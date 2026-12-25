import 'dart:ui' show lerpDouble;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';

/// The Hero tag of the picture of the mug with [mugId]. Each route shows a
/// mug's picture at most once, so the tag is unique on a route.
@immutable
class MugFlightTag {
  const MugFlightTag(this.mugId);

  final String mugId;

  @override
  bool operator ==(Object other) =>
      other is MugFlightTag && other.mugId == mugId;

  @override
  int get hashCode => Object.hash(MugFlightTag, mugId);

  @override
  String toString() => 'MugFlightTag($mugId)';
}

/// Where a [MugHero] sits: in a list (the Shelf, Not yet owned), or on the
/// detail page the mug flies into.
enum MugHeroSpot {
  /// While the mug is away, a faint outline marks its place.
  list,

  /// While the mug is in the air the spot is empty (Hero's own placeholder).
  /// The picture was built on the route's first frame, before the flight
  /// started, so its sharp image is decoding from then and is in the image
  /// cache by the time the mug lands.
  page,
}

/// The picture of a mug that flies between the Shelf or Not yet owned and the
/// mug detail page, like a die-cut piece lifted off the paper. See
/// [MugFlightRoute].
///
/// With `MediaQuery.disableAnimationsOf` true the hero is off: there is no
/// flight, the page simply fades. A switch of that setting builds a fresh
/// [Hero], so a spot left as a placeholder by an earlier flight (a flight out
/// under full motion, then a pop under reduced motion, which does not fly
/// back and so never ends it) shows its picture again.
class MugHero extends StatelessWidget {
  const MugHero({
    super.key,
    required this.mugId,
    required this.spot,
    required this.child,
  });

  final String mugId;
  final MugHeroSpot spot;

  /// The mug picture. It holds no text.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool reduced = AppMotion.of(context).reduced;
    return HeroMode(
      enabled: !reduced,
      child: Hero(
        key: ValueKey<bool>(reduced),
        tag: MugFlightTag(mugId),
        // The flight times itself (lift, travel, settle) from the plain route
        // value; see MugFlightRectTween and MugLiftPose.
        curve: Curves.linear,
        reverseCurve: Curves.linear,
        createRectTween: (Rect? begin, Rect? end) =>
            MugFlightRectTween(begin: begin, end: _landing(context, end)),
        flightShuttleBuilder: buildMugFlightShuttle,
        placeholderBuilder: switch (spot) {
          MugHeroSpot.list => _outlinePlaceholder,
          MugHeroSpot.page => null,
        },
        child: child,
      ),
    );
  }

  /// Where a flight onto the page lands: [end] with the size the spot has
  /// now. Flutter measures [end] on the page's first frame, before a tall
  /// title sign has made the mug smaller. Only the page reads its own box: a
  /// pop interrupted by a new push reuses the shelf hero's closure.
  Rect? _landing(BuildContext context, Rect? end) {
    if (spot != MugHeroSpot.page || end == null || !context.mounted) return end;
    final RenderObject? box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return end;
    return end.topLeft & box.size;
  }

  static Widget _outlinePlaceholder(
    BuildContext context,
    Size size,
    Widget child,
  ) {
    return SizedBox.fromSize(size: size, child: const _MugGap());
  }
}

/// The faint outline left on the shelf while its mug is in the air.
class _MugGap extends StatelessWidget {
  const _MugGap();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color =
        theme.extension<AppColors>()?.line ?? theme.colorScheme.outlineVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.m)),
        border: Border.all(color: color, width: AppSizes.pageEdgeLine / 2),
      ),
    );
  }
}

/// The path of a flying mug. At flight time `t` (0 to 1, linear):
/// it waits on the paper while it lifts, travels on an arc from
/// `AppMotion.flightTravelStart` to `AppMotion.flightTravelEnd` (fast out,
/// slow in), and grows or shrinks to its new size with the settle spring, so
/// it lands a touch too big and settles.
class MugFlightRectTween extends RectTween {
  MugFlightRectTween({super.begin, super.end});

  static const Curve _travel = Interval(
    AppMotion.flightTravelStart,
    AppMotion.flightTravelEnd,
    curve: Curves.fastOutSlowIn,
  );

  static final Curve _settle = Interval(
    AppMotion.flightTravelStart,
    1,
    curve: AppMotion.standard.flightSettle,
  );

  MaterialPointArcTween? _arc;

  @override
  Rect? lerp(double t) {
    final Rect? a = begin;
    final Rect? b = end;
    if (a == null || b == null) return super.lerp(t);
    final MaterialPointArcTween arc = _arc ??= MaterialPointArcTween(
      begin: a.center,
      end: b.center,
    );
    final double p = _travel.transform(t);
    final double s = _settle.transform(t);
    return Rect.fromCenter(
      center: arc.lerp(p),
      width: lerpDouble(a.width, b.width, s)!,
      height: lerpDouble(a.height, b.height, s)!,
    );
  }
}

/// Builds what flies: the picture of the hero the flight starts from (on push
/// the small shelf picture, whose image is already decoded), scaled to the
/// flying rectangle. No new image is decoded for the flight; the sharp one
/// shows when the mug lands.
Widget buildMugFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final Hero from = fromHeroContext.widget as Hero;
  final RenderObject? box = fromHeroContext.findRenderObject();
  final Size size = box is RenderBox && box.hasSize ? box.size : Size.zero;
  // The route value runs 1 to 0 on the way back; the flight always reads 0
  // at take-off and 1 at landing.
  return MugFlightShuttle(
    animation: flightDirection == HeroFlightDirection.push
        ? animation
        : ReverseAnimation(animation),
    fromSize: size,
    child: from.child,
  );
}

/// The flying mug: [child] (the die-cut mug picture) laid out once at
/// [fromSize] and drawn from one snapshot, scaled to the flying rectangle,
/// lifted by [MugLiftPose]. Only the mug flies: no card, no paper behind it.
/// Transform only; no shadow, no blur.
class MugFlightShuttle extends StatefulWidget {
  const MugFlightShuttle({
    super.key,
    required this.animation,
    required this.fromSize,
    required this.child,
  });

  /// Flight time, 0 at take-off and 1 at landing.
  final Animation<double> animation;

  /// The size [child] had where the flight started.
  final Size fromSize;
  final Widget child;

  @override
  State<MugFlightShuttle> createState() => _MugFlightShuttleState();
}

class _MugFlightShuttleState extends State<MugFlightShuttle> {
  /// The mug is one picture for the whole flight: it changes scale on every
  /// frame, and Impeller would draw it again at each new size otherwise.
  final SnapshotController _snapshot = SnapshotController(
    allowSnapshotting: true,
  );

  @override
  void dispose() {
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size from = widget.fromSize;
    // A copy of a picture that is on a page already: screen readers skip it.
    return ExcludeSemantics(
      child: MotionPoseBox(
        animation: widget.animation,
        pose: const MugLiftPose(),
        child: from.isEmpty
            ? const SizedBox.expand()
            : FittedBox(
                child: SizedBox.fromSize(
                  size: from,
                  child: SnapshotWidget(
                    controller: _snapshot,
                    mode: SnapshotMode.permissive,
                    child: widget.child,
                  ),
                ),
              ),
      ),
    );
  }
}

/// The transition of the mug detail route. The mug flies from the Shelf or
/// Not yet owned into the page ([MugHero]) while the detail page turns in on
/// the spine under it, lying flat ([PageTurnPose]); once the route has
/// landed the spread stands up around the mug (`BookPage`). The page under
/// it folds flat on its route's secondary animation (`BookPage`). Paper
/// never cross-fades: the page is either drawn or not. On pop the page
/// turns away while the mug flies back.
///
/// When `MediaQuery.disableAnimationsOf` is true there is no flight: the page
/// fades in over `AppMotion.fade` (150 ms) and out the same way.
///
/// The turning (or fading) page is drawn from one snapshot while the route
/// moves.
Widget buildMugFlightTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  return _MugPageTurn(animation: animation, child: child);
}

class _MugPageTurn extends StatefulWidget {
  const _MugPageTurn({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_MugPageTurn> createState() => _MugPageTurnState();
}

class _MugPageTurnState extends State<_MugPageTurn> {
  /// The reduced-motion fade, or null for the turn.
  CurvedAnimation? _fade;
  MotionPose _pose = const FadePose();
  bool? _reduced;
  Curve? _curve;

  /// While the page moves it is drawn from one picture, so the turn is one
  /// texture in perspective, not the live page and all its text drawn again
  /// at a new size on every frame.
  final SnapshotController _snapshot = SnapshotController();
  Animation<double>? _watched;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(_MugPageTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) _reduced = null;
    _update();
  }

  /// The picture is taken one frame after the route starts to move: by then
  /// the hero of this page shows its placeholder, so the picture never holds
  /// a second copy of the flying mug. At rest the page is live.
  void _onStatus(AnimationStatus status) {
    if (!status.isAnimating) {
      _snapshot.allowSnapshotting = false;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _snapshot.allowSnapshotting = widget.animation.status.isAnimating;
    });
  }

  void _update() {
    final AppMotion motion = AppMotion.of(context);
    if (_reduced == motion.reduced && _curve == motion.pageTurnCurve) return;
    _reduced = motion.reduced;
    _curve = motion.pageTurnCurve;
    _fade?.dispose();
    _fade = null;
    if (!identical(_watched, widget.animation)) {
      _watched?.removeStatusListener(_onStatus);
      _watched = widget.animation..addStatusListener(_onStatus);
      _onStatus(widget.animation.status);
    }
    if (!motion.reduced) {
      _pose = PageTurnPose(curve: motion.pageTurnCurve);
      return;
    }
    // The route runs for the flight time either way (it reads its length
    // before it has a context). Going in, the fade is the first part of the
    // run; going out, it is the first part of the way back.
    _pose = const FadePose();
    _fade = CurvedAnimation(
      parent: widget.animation,
      curve: Interval(0, _part(motion.fade, AppMotion.standard.mugFlight)),
      reverseCurve: Interval(
        1 - _part(motion.fade, AppMotion.standard.mugFlightBack),
        1,
      ),
    );
  }

  static double _part(Duration part, Duration whole) =>
      (part.inMicroseconds / whole.inMicroseconds).clamp(0.0, 1.0);

  @override
  void dispose() {
    _watched?.removeStatusListener(_onStatus);
    _fade?.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double> animation = _fade ?? widget.animation;
    return MotionPoseBox(
      animation: animation,
      pose: _pose,
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          SnapshotWidget(
            controller: _snapshot,
            mode: SnapshotMode.permissive,
            child: widget.child,
          ),
          if (_fade == null)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: AppSizes.pageEdgeLine,
              child: IgnorePointer(child: _TurnEdge(animation: animation)),
            ),
        ],
      ),
    );
  }
}

/// The free (right) edge of the turning page: a thin pencil line while the
/// route moves, as on every page turn. Only the line rebuilds per frame.
class _TurnEdge extends StatelessWidget {
  const _TurnEdge({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color =
        theme.extension<AppColors>()?.pencil ?? theme.colorScheme.outline;
    return ListenableBuilder(
      listenable: animation,
      builder: (BuildContext context, Widget? _) => animation.status.isAnimating
          ? ColoredBox(color: color)
          : const SizedBox.shrink(),
    );
  }
}

/// The route of the mug detail page: see [buildMugFlightTransition].
/// `AppRoutes.pageRoute` picks it for the mug route only; every other route
/// turns the page.
class MugFlightRoute<T> extends PageRouteBuilder<T> {
  MugFlightRoute({
    required WidgetBuilder builder,
    super.settings,
    super.maintainState,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: buildMugFlightTransition,
         transitionDuration: AppMotion.standard.mugFlight,
         reverseTransitionDuration: AppMotion.standard.mugFlightBack,
       );
}
