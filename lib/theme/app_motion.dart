import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Motion tokens (style guide section 9).
///
/// Motion never blocks input, and uses transform and opacity only. When the
/// system asks for less motion, everything becomes a 150 ms fade: read the
/// tokens with `context.appMotion` (or [AppMotion.of]) and they switch by
/// themselves when `MediaQuery.disableAnimations` is set (the app root sets it
/// from the motion setting, and under System also from iOS Reduce Motion).
@immutable
class AppMotion extends ThemeExtension<AppMotion> {
  const AppMotion({
    required this.reduced,
    required this.pageTurn,
    required this.pageTurnCurve,
    required this.popUp,
    required this.popStagger,
    required this.popSettle,
    required this.popCurve,
    required this.noteIn,
    required this.noteOut,
    required this.noteCurve,
    required this.hop,
    required this.hopCurve,
    required this.stars,
    required this.fade,
    required this.mugFlight,
    required this.mugFlightBack,
    required this.flightSettle,
    required this.press,
    required this.pressRelease,
    required this.pressReleaseCurve,
    required this.liftSettle,
    required this.liftSettleCurve,
  });

  /// True for the reduced-motion set.
  final bool reduced;

  /// A page turns around the spine (Y axis).
  final Duration pageTurn;
  final Curve pageTurnCurve;

  /// One item rises from the fold.
  final Duration popUp;

  /// Start gap between pop-up items (the most it can be, see [popUpDelay]).
  final Duration popStagger;

  /// All pop-up items are done within this long after the page turn.
  final Duration popSettle;
  final Curve popCurve;

  /// A sticky note flips down (in) and peels off (out).
  final Duration noteIn;
  final Duration noteOut;
  final Curve noteCurve;

  /// A marked sticker hops, the heart or tag pops.
  final Duration hop;
  final Curve hopCurve;

  /// Stars burst around the wishlist heart.
  final Duration stars;

  /// The plain fade used for reduced motion.
  final Duration fade;

  /// A mug card lifts off the shelf and flies into the detail page (push),
  /// and back onto the shelf (pop).
  final Duration mugFlight;
  final Duration mugFlightBack;

  /// How the flying card settles to its size: one small overshoot.
  final Curve flightSettle;

  /// A pencil cut-out lifts off the page under the finger ([press], ease out)
  /// and springs back on release ([pressRelease], one small overshoot). Both
  /// together stay under 300 ms. Reduced motion: no lift, the sliver jumps.
  final Duration press;
  final Duration pressRelease;
  final Curve pressReleaseCurve;

  /// The paper lift at the end of a scroll (`BookTokens.liftRise`) settles
  /// back flat this fast once the finger lets go. While the finger drags it
  /// follows at once. Reduced motion: no lift, the page stops hard.
  final Duration liftSettle;
  final Curve liftSettleCurve;

  /// Normal motion. The page turn is under 300 ms and the pop-up content
  /// settles within 300 ms after it.
  static const AppMotion standard = AppMotion(
    reduced: false,
    pageTurn: Duration(milliseconds: 280),
    pageTurnCurve: Curves.easeInOut,
    popUp: Duration(milliseconds: 220),
    popStagger: Duration(milliseconds: 40),
    popSettle: Duration(milliseconds: 300),
    popCurve: Cubic(0.22, 1.2, 0.36, 1),
    noteIn: Duration(milliseconds: 220),
    noteOut: Duration(milliseconds: 180),
    noteCurve: Cubic(0.22, 1.2, 0.36, 1),
    hop: Duration(milliseconds: 200),
    hopCurve: Cubic(0.22, 1.2, 0.36, 1),
    stars: Duration(milliseconds: 320),
    fade: Duration(milliseconds: 150),
    mugFlight: Duration(milliseconds: 280),
    mugFlightBack: Duration(milliseconds: 240),
    flightSettle: SpringCurve(ratio: 0.62, stiffness: 53),
    press: Duration(milliseconds: 90),
    pressRelease: Duration(milliseconds: 180),
    pressReleaseCurve: SpringCurve(ratio: 0.6, stiffness: 60),
    liftSettle: Duration(milliseconds: 200),
    liftSettleCurve: Curves.easeOut,
  );

  /// Reduced motion: every duration is the 150 ms fade, curves are linear,
  /// and nothing is staggered.
  static const AppMotion reducedMotion = AppMotion(
    reduced: true,
    pageTurn: Duration(milliseconds: 150),
    pageTurnCurve: Curves.linear,
    popUp: Duration(milliseconds: 150),
    popStagger: Duration.zero,
    popSettle: Duration(milliseconds: 150),
    popCurve: Curves.linear,
    noteIn: Duration(milliseconds: 150),
    noteOut: Duration(milliseconds: 150),
    noteCurve: Curves.linear,
    hop: Duration(milliseconds: 150),
    hopCurve: Curves.linear,
    stars: Duration(milliseconds: 150),
    fade: Duration(milliseconds: 150),
    mugFlight: Duration(milliseconds: 150),
    mugFlightBack: Duration(milliseconds: 150),
    flightSettle: Curves.linear,
    press: Duration.zero,
    pressRelease: Duration.zero,
    pressReleaseCurve: Curves.linear,
    liftSettle: Duration.zero,
    liftSettleCurve: Curves.linear,
  );

  /// How far a page turns, in degrees (the old page swings away over the
  /// next one).
  static const double pageTurnDegrees = 100;

  /// Perspective depth of the page turn, in logical pixels. As a matrix
  /// entry, use `setEntry(3, 2, 1 / pageTurnPerspective)`.
  static const double pageTurnPerspective = 1200;

  /// A pop-up item starts at this scale, on its bottom edge.
  static const double popUpFromScale = 0.9;

  /// A pop-up item starts tipped back by this many degrees.
  static const double popUpFromDegrees = 4;

  /// A marked sticker hops up to this scale and back.
  static const double hopScale = 1.12;

  /// A sticky note starts this many degrees folded up (X axis).
  static const double noteFlipDegrees = 85;

  /// The flying mug card grows to this scale while it lifts off, then back
  /// to 1 as it lands.
  static const double flightLiftScale = 1.06;

  /// The flying mug card rises this far (logical pixels) while it lifts off.
  static const double flightLiftRise = 4;

  /// The flying mug card tips this many degrees (anticlockwise) while lifted.
  static const double flightLiftDegrees = 3;

  /// Phases of a mug flight, as fractions of [mugFlight]: the lift peaks at
  /// [flightLiftPeak] and is gone by [flightLiftEnd]; the card travels from
  /// [flightTravelStart] to [flightTravelEnd]; its size settles from
  /// [flightTravelStart] to the end.
  static const double flightLiftPeak = 0.2;
  static const double flightLiftEnd = 0.75;
  static const double flightTravelStart = 0.12;
  static const double flightTravelEnd = 0.86;

  /// A pressed pencil cut-out rises this far (logical pixels) at the top of
  /// its lift (research: press-and-lift).
  static const double pressLift = 2;

  /// The flat paper-edge sliver of a pressed cut-out grows by this much at
  /// the top of the lift: a card's (1, 2) becomes (3, 5).
  static const Offset pressSliverGrow = Offset(2, 3);

  /// The motion values for [context]: the reduced set when
  /// `MediaQuery.disableAnimations` is set, else the theme's (or [standard]).
  static AppMotion of(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return reducedMotion;
    return Theme.of(context).extension<AppMotion>() ?? standard;
  }

  /// The gap between the starts of pop-up items when [count] are on screen.
  ///
  /// It is [popStagger] for a few items and shrinks for more, so the last item
  /// is done within [popSettle] of the page turn.
  Duration popUpStagger(int count) {
    if (count <= 1 || reduced) return Duration.zero;
    final room = popSettle - popUp;
    final fit = Duration(microseconds: room.inMicroseconds ~/ (count - 1));
    return fit < popStagger ? fit : popStagger;
  }

  /// When pop-up item [index] of [count] starts, counted from the end of the
  /// page turn.
  Duration popUpDelay(int index, int count) {
    return popUpStagger(count) * index;
  }

  /// When the last of [count] pop-up items is done, counted from the end of
  /// the page turn.
  Duration popUpTotal(int count) {
    if (count <= 0) return Duration.zero;
    return popUpDelay(count - 1, count) + popUp;
  }

  @override
  AppMotion copyWith({
    bool? reduced,
    Duration? pageTurn,
    Curve? pageTurnCurve,
    Duration? popUp,
    Duration? popStagger,
    Duration? popSettle,
    Curve? popCurve,
    Duration? noteIn,
    Duration? noteOut,
    Curve? noteCurve,
    Duration? hop,
    Curve? hopCurve,
    Duration? stars,
    Duration? fade,
    Duration? mugFlight,
    Duration? mugFlightBack,
    Curve? flightSettle,
    Duration? press,
    Duration? pressRelease,
    Curve? pressReleaseCurve,
    Duration? liftSettle,
    Curve? liftSettleCurve,
  }) {
    return AppMotion(
      reduced: reduced ?? this.reduced,
      pageTurn: pageTurn ?? this.pageTurn,
      pageTurnCurve: pageTurnCurve ?? this.pageTurnCurve,
      popUp: popUp ?? this.popUp,
      popStagger: popStagger ?? this.popStagger,
      popSettle: popSettle ?? this.popSettle,
      popCurve: popCurve ?? this.popCurve,
      noteIn: noteIn ?? this.noteIn,
      noteOut: noteOut ?? this.noteOut,
      noteCurve: noteCurve ?? this.noteCurve,
      hop: hop ?? this.hop,
      hopCurve: hopCurve ?? this.hopCurve,
      stars: stars ?? this.stars,
      fade: fade ?? this.fade,
      mugFlight: mugFlight ?? this.mugFlight,
      mugFlightBack: mugFlightBack ?? this.mugFlightBack,
      flightSettle: flightSettle ?? this.flightSettle,
      press: press ?? this.press,
      pressRelease: pressRelease ?? this.pressRelease,
      pressReleaseCurve: pressReleaseCurve ?? this.pressReleaseCurve,
      liftSettle: liftSettle ?? this.liftSettle,
      liftSettleCurve: liftSettleCurve ?? this.liftSettleCurve,
    );
  }

  /// Motion does not blend: the nearer set wins.
  @override
  AppMotion lerp(AppMotion? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

/// A spring from 0 to 1, released at rest, as a [Curve]: the closed form of
/// `SpringSimulation(SpringDescription.withDampingRatio(mass: 1, stiffness:
/// stiffness, ratio: ratio), 0, 1, 0)` with the curve's 0 to 1 as its time.
/// It lands exactly on 1: what is left of the swing at the end is taken out
/// evenly over the run, so the curve never jumps.
///
/// With a [ratio] near 0.6 the spring overshoots once by 6 to 10 percent and
/// settles; a lower ratio wobbles more.
class SpringCurve extends Curve {
  const SpringCurve({required this.ratio, required this.stiffness})
    : assert(ratio > 0 && ratio < 1),
      assert(stiffness > 0);

  /// Damping ratio, between 0 and 1 (under-damped).
  final double ratio;

  /// Stiffness for a mass of 1, with the whole curve as one unit of time.
  final double stiffness;

  double _spring(double t) {
    final double w = math.sqrt(stiffness);
    final double wd = w * math.sqrt(1 - ratio * ratio);
    final double decay = math.exp(-ratio * w * t);
    return 1 - decay * (math.cos(wd * t) + ratio * w / wd * math.sin(wd * t));
  }

  @override
  double transformInternal(double t) => _spring(t) + (1 - _spring(1)) * t;
}

/// The page change of the pop-up book (owner decision D3: about 580 ms in
/// today's rule, the turn under 300 ms and the pop-up settled within 300 ms
/// after). Each phase is a window from the tap, in milliseconds. Input is
/// never blocked: the new page takes taps from 0 ms, and a second tap jumps
/// the running change to its end. Reduced motion is one [reducedFade] of the
/// page, nothing else.
abstract final class BookMotion {
  /// The tapped index tab rises `BookTokens.tabSpring` with one overshoot.
  static const int tabSpringStart = 0, tabSpringEnd = 180;
  static const Curve tabSpringCurve = Cubic(0.22, 1.2, 0.36, 1);

  /// The old page's pieces fold flat, front first, each [foldStagger] after
  /// the one in front of it.
  static const int foldStart = 0, foldEnd = 140, foldStagger = 20;

  /// How long one piece takes to fold flat, at most.
  static const int foldPiece = 80;
  static const Curve foldCurve = Curves.easeIn;

  /// The old page (one snapshot) turns away on the spine, 0 to
  /// `AppMotion.pageTurnDegrees`, shaded by a flat ink rect over the turning
  /// leaf from 0 to [leafShade] and a line on its free edge.
  static const int leafStart = 100, leafEnd = 380;
  static const double leafShade = 0.22;

  /// The new page stands up: wall, strips, then floor pieces by row, back to
  /// front, each piece [standPiece] long; the step between starts shrinks so
  /// the last piece is done by [standEnd].
  static const int standStart = 300, standEnd = 560, standPiece = 200;

  /// The step between two pieces' starts when the room allows it.
  static const int standStagger = 40;

  /// One critter pops and hops once; steam curls once. At most one gag per
  /// change.
  static const int gagStart = 470, gagEnd = 580;

  /// The whole change.
  static const int total = 580;

  /// A page under a pushed page folds flat in this first part of the push's
  /// turn (the route's secondary animation).
  static const double coverFold = 0.5;

  /// The page change under reduced motion: a fade of the page.
  static const int reducedFade = 150;

  /// Home tries to build one more of its pages offstage this long after the
  /// last try; it builds only if then no frame is scheduled and nothing
  /// ticks, so a first visit turns smoothly.
  static const int warmIdle = 400;

  /// The whole change as a [Duration].
  static const Duration duration = Duration(milliseconds: total);

  /// The window from [start] to [end] ms as a part of the whole change.
  static Interval phase(int start, int end, {Curve curve = Curves.linear}) =>
      Interval(start / total, end / total, curve: curve);

  /// The start of stand-up piece [index] of [count], in ms from the start of
  /// the stand-up phase: [standStagger] apart, or closer when that would end
  /// after [standEnd].
  static double standDelay(int index, int count) {
    if (count <= 1) return 0;
    const room = standEnd - standStart - standPiece;
    final step = math.min(standStagger.toDouble(), room / (count - 1));
    return step * index;
  }

  /// The part of the stand-up phase (0 to 1) that piece [index] of [count]
  /// plays in, with the pop curve (one overshoot).
  static Interval standInterval(int index, int count) {
    const span = standEnd - standStart;
    final begin = standDelay(index, count) / span;
    final end = math.min(1.0, begin + standPiece / span);
    return Interval(begin, end, curve: AppMotion.standard.popCurve);
  }
}
