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

  /// The flat paper-edge sliver under a lifted card (the paper-edge colour):
  /// offset down and right at the top of the lift, a little more than the
  /// style guide's resting sliver of a card (1 right, 2 down). The mug picture
  /// lies flat on the page at rest and has none.
  static const Offset flightEdgePeak = Offset(3, 4);

  /// A pressed pencil cut-out rises this far (logical pixels) at the top of
  /// its lift (research: press-and-lift).
  static const double pressLift = 2;

  /// The flat paper-edge sliver of a pressed cut-out grows by this much at
  /// the top of the lift: a card's (1, 2) becomes (3, 5).
  static const Offset pressSliverGrow = Offset(2, 3);

  /// The detail page fades in over this first part of the flight, and out
  /// over the same part of the way back.
  static const double flightPageFade = 0.45;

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
