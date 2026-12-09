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
/// detail page the card flies into.
enum MugHeroSpot {
  /// While the card is away, a faint outline marks its place.
  list,

  /// While the card is in the air the spot is empty (Hero's own placeholder).
  /// The picture was built on the route's first frame, before the flight
  /// started, so its sharp image is decoding from then and is in the image
  /// cache by the time the card lands.
  page,
}

/// The picture of a mug that flies between the Shelf or Not yet owned and the
/// mug detail page, like a pop-up card lifted off the paper. See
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
            MugFlightRectTween(begin: begin, end: end),
        flightShuttleBuilder: buildMugFlightShuttle,
        placeholderBuilder: switch (spot) {
          MugHeroSpot.list => _outlinePlaceholder,
          MugHeroSpot.page => null,
        },
        child: child,
      ),
    );
  }

  static Widget _outlinePlaceholder(
    BuildContext context,
    Size size,
    Widget child,
  ) {
    return SizedBox.fromSize(size: size, child: const _MugGap());
  }
}

/// The faint outline left on the shelf while its card is in the air.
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

/// The path of a flying mug card. At flight time `t` (0 to 1, linear):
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
/// shows when the card lands.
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

/// The flying mug card: [child] laid out once at [fromSize] and drawn from one
/// snapshot, scaled to the flying rectangle, lifted by [MugLiftPose], over a
/// flat paper-edge sliver that grows while it is lifted. Transform and opacity
/// only; no shadow, no blur.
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
  /// The card is one picture for the whole flight: it changes scale on every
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
    final ThemeData theme = Theme.of(context);
    final Color edge =
        theme.extension<AppColors>()?.paperEdge ??
        theme.colorScheme.surfaceContainerHighest;
    final Size from = widget.fromSize;
    // A copy of a picture that is on a page already: screen readers skip it.
    return ExcludeSemantics(
      child: MotionPoseBox(
        animation: widget.animation,
        pose: const MugLiftPose(),
        child: CustomPaint(
          painter: _EdgeSliverPainter(
            animation: widget.animation,
            color: edge,
            fromWidth: from.width,
          ),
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
      ),
    );
  }
}

/// The flat paper edge under a lifted card: the card's rounded square in a
/// solid colour, offset down and right by `AppMotion.flightEdgePeak` times the
/// lift. Drawn behind the card, outside its snapshot. No blur.
class _EdgeSliverPainter extends CustomPainter {
  _EdgeSliverPainter({
    required this.animation,
    required this.color,
    required this.fromWidth,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  /// The card's width where it started: its corners scale with it.
  final double fromWidth;

  final Paint _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final double e = MugLiftPose.lift(animation.value);
    if (e == 0 || size.isEmpty) return;
    final double radius = fromWidth > 0
        ? AppRadii.m * size.width / fromWidth
        : AppRadii.m;
    final Offset shift = AppMotion.flightEdgePeak * e;
    _paint.color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(shift & size, Radius.circular(radius)),
      _paint,
    );
  }

  @override
  bool shouldRepaint(_EdgeSliverPainter old) =>
      old.color != color || old.fromWidth != fromWidth;
}

/// The transition of the mug detail route. The mug card flies from the Shelf
/// or Not yet owned into the page ([MugHero]); under it the page fades in over
/// the first `AppMotion.flightPageFade` of the flight, and once the route has
/// landed the facts pop up one after the other (the page's `PopUpScope`).
/// On pop the page fades out first and the card flies back to its place.
///
/// When `MediaQuery.disableAnimationsOf` is true there is no flight: the page
/// fades in over `AppMotion.fade` (150 ms) and out the same way.
///
/// The fading page is drawn from one snapshot while the route moves.
Widget buildMugFlightTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  return _MugPageFade(animation: animation, child: child);
}

class _MugPageFade extends StatefulWidget {
  const _MugPageFade({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_MugPageFade> createState() => _MugPageFadeState();
}

class _MugPageFadeState extends State<_MugPageFade> {
  CurvedAnimation? _fade;
  bool? _reduced;

  /// While the page fades it is drawn from one picture, so the fade is one
  /// texture at an alpha, not an offscreen pass over the live page and all
  /// its text on every frame (as `page_turn.dart` and `PopUp` do).
  final SnapshotController _snapshot = SnapshotController();
  Animation<double>? _watched;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(_MugPageFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) _reduced = null;
    _update();
  }

  /// The picture is taken one frame after the route starts to move: by then
  /// the hero of this page shows its placeholder, so the picture never holds
  /// a second copy of the flying card. At rest the page is live.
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
    if (_reduced == motion.reduced && _fade != null) return;
    _reduced = motion.reduced;
    _fade?.dispose();
    if (!identical(_watched, widget.animation)) {
      _watched?.removeStatusListener(_onStatus);
      _watched = widget.animation..addStatusListener(_onStatus);
      _onStatus(widget.animation.status);
    }
    // The route runs for the flight time either way (it reads its length
    // before it has a context). Going in, the fade is the first part of the
    // run; going out, it is the first part of the way back, so the shelf shows
    // before the card lands.
    final double forward;
    final double back;
    if (motion.reduced) {
      forward = _part(motion.fade, AppMotion.standard.mugFlight);
      back = _part(motion.fade, AppMotion.standard.mugFlightBack);
    } else {
      forward = AppMotion.flightPageFade;
      back = AppMotion.flightPageFade;
    }
    _fade = CurvedAnimation(
      parent: widget.animation,
      curve: Interval(0, forward),
      reverseCurve: Interval(1 - back, 1),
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
    return MotionPoseBox(
      animation: _fade!,
      pose: const FadePose(),
      child: SnapshotWidget(
        controller: _snapshot,
        mode: SnapshotMode.permissive,
        child: widget.child,
      ),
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
