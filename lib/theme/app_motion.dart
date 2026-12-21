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

  /// A page turns around the spine (Y axis): the mug detail page under the
  /// mug flight. Other pushed pages slide (`SlideMotion`).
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

/// The page change of the pop-up book (owner decision D3, retimed by the
/// owner on 2026-12-21: a transition takes at most about 350 ms, calm). The
/// page turns over the spine in 300 ms ([PageDrag] is the same turn by hand).
/// Each phase is a window from the tap, in milliseconds. Input is never
/// blocked: the new page takes taps from 0 ms, and a touch takes over the
/// running turn. Reduced motion is one [reducedFade] of the page, nothing
/// else.
abstract final class BookMotion {
  /// The tapped index tab rises `BookTokens.tabSpring` with one overshoot.
  static const int tabSpringStart = 0, tabSpringEnd = 180;
  static const Curve tabSpringCurve = Cubic(0.22, 1.2, 0.36, 1);

  /// A page under a pushed page folds its pieces flat, front first, each
  /// [foldStagger] after the one in front of it ([coverFold] of the push).
  /// The span [foldStart] .. [foldEnd] is the scale the stagger is laid out
  /// on. A tab change does not fold the old page: it turns whole.
  static const int foldStart = 0, foldEnd = 140, foldStagger = 20;

  /// How long one piece takes to fold flat, at most.
  static const int foldPiece = 80;
  static const Curve foldCurve = Curves.easeIn;

  /// The page turns over the spine (`PageCurl`, [CurlTokens]). The curve is
  /// gentle, so the paper is seen on its way and does not flash past.
  static const int curlEnd = 300;
  static const Curve curlCurve = Curves.easeInOutSine;

  /// Going forward, the new page stands up under the turning one: wall,
  /// strips, then floor pieces by row, back to front, each piece [standPiece]
  /// long; the step between starts shrinks so the last piece is done by
  /// [standEnd].
  static const int standStart = 80, standEnd = 300, standPiece = 160;

  /// The step between two pieces' starts when the room allows it.
  static const int standStagger = 30;

  /// One critter pops and hops once; steam curls once. At most one gag per
  /// change.
  static const int gagStart = 200, gagEnd = 300;

  /// The whole change.
  static const int total = 300;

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

/// The page turn of Home (`PageCurl`): how the lifted sheet is drawn. Lengths
/// in logical pixels.
abstract final class CurlTokens {
  /// How high the corner arches when no finger holds it, and the most a
  /// finger can lift it.
  static const double lift = 130, maxLift = 230;

  /// The page's print shows through its back this strongly.
  static const double showThrough = 0.13;

  /// The sheet's flat shadow on the page below: a band along the fold, wider
  /// by [shadowRise] when the sheet stands highest.
  static const double shadowBand = 10, shadowRise = 14;

  /// The flat shadow of the folded-over back falls this far on the page.
  static const Offset shadowOffset = Offset(-6, 7);

  /// The bend: two flat bands of ink on the back, along the fold.
  static const List<double> bend = [26, 10];
  static const double bendAlpha = 0.07;

  /// The pencil edge round the folded-over paper.
  static const double edgeWidth = 1.4;
}

/// Turning Home's pages with a finger (`PageDragRecognizer`,
/// `BookTurnSwitcher`). It is an extra beside the tabs, so every number here
/// leans to the side of not turning. Lengths in logical pixels.
abstract final class PageDrag {
  /// A drag starts after this much sideways travel. More than the 18 at which
  /// a scroll starts and a tap is called off, so both always go first.
  static const double slop = 24;

  /// ... that is at least this many times the travel up or down (within about
  /// 27 degrees of level): a slanted scroll never turns a page.
  static const double level = 2;

  /// A finger that rested this long before it moved is resting, not turning.
  static const Duration rest = Duration(milliseconds: 500);

  /// A finger that stopped a turning page and stays this long holds the page,
  /// and no longer presses what lies under it.
  static const Duration hold = Duration(milliseconds: 300);

  /// Let go, the page turns when the finger went this share of the width
  /// (between [minTravel] and [maxTravel]); else it settles back.
  static const double travel = 0.28;
  static const double minTravel = 90, maxTravel = 140;

  /// A flick turns the page sooner: at least this fast (per second), and at
  /// least this far.
  static const double flick = 500, flickTravel = 56;

  /// Moving back this fast (per second) at the end calls the turn off.
  static const double changedMind = 200;

  /// The corner comes to the finger within this much travel.
  static const double reach = 48;

  /// A finger that starts above this share of the height holds the top corner.
  static const double topShare = 0.36;

  /// The page never turns all the way under a finger.
  static const double most = 0.98;

  /// How far the corner gives at the end of the book: after the last page,
  /// and before the first (the spine holds that side, so less).
  static const double giveAfter = 0.09, giveBefore = 0.045;
  static const double giveLift = 200;

  /// The page falls to its side on a critical spring: no bounce, at rest in
  /// about a third of a second.
  static const SpringDescription spring = SpringDescription(
    mass: 1,
    stiffness: 500,
    damping: 44.72,
  );

  /// Whether a finger that went [travelled] in the direction of the turn, on
  /// a page of [width], and leaves with [speed] in that direction turns it.
  static bool turns({
    required double travelled,
    required double speed,
    required double width,
  }) {
    if (speed <= -changedMind) return false;
    if (speed >= flick && travelled >= flickTravel) return true;
    return travelled >= (width * travel).clamp(minTravel, maxTravel);
  }
}

/// A pushed page slides in over the old one like a sheet of paper (owner
/// decision 2026-12-21): from the right, while the old page drifts a little
/// to the left; a flat hard shadow band and a pencil line run down the new
/// page's leading edge. Pop runs it backwards. Not the mug detail, which
/// keeps the mug flight.
abstract final class SlideMotion {
  /// The slide, both ways.
  static const int slide = 240;
  static const Duration duration = Duration(milliseconds: slide);

  /// In: fast, then settling. Out (pop): the same curve played backwards in
  /// time, so the page leaves fast at once.
  static const Curve curve = Curves.easeOutCubic;
  static final Curve reverseCurve = Curves.easeOutCubic.flipped;

  /// The old page drifts this share of the page width to the left.
  static const double drift = 0.22;

  /// The flat shadow band left of the new page's leading edge, in dp.
  static const double shadowBand = 7;

  /// The pencil line on the leading edge, in dp.
  static const double edgeLine = 1.4;
}

/// The flipbook flick (owner decision 2026-12-21), for special moments only:
/// a scene picked on the Scenery page, a milestone stamp. The old page and
/// two loose sheets turn on the spine [stagger] ms apart, like riffling a
/// flipbook with the thumb, then the page lies open. Never loops.
abstract final class FlickMotion {
  /// The whole flick.
  static const int total = 320;

  /// The start gap between the old page and each loose sheet.
  static const int stagger = 70;

  /// The loose sheets under the old page.
  static const int sheets = 2;

  /// How long one sheet takes to turn edge-on: the last one ends at [total].
  static const int sheet = total - sheets * stagger;

  static const Curve curve = Curves.easeIn;

  /// The new page shows faintly on the loose sheets, front sheet first.
  static const List<double> sheetAlpha = [0.3, 0.4];

  /// A turning sheet darkens under a flat ink rect up to this alpha.
  static const double shade = 0.22;

  /// Eye distance of the turn, in dp.
  static const double perspective = 900;

  /// Pencil lines ruled on a plain loose sheet (before the new page's
  /// picture is ready): gap and alpha.
  static const double ruleGap = 28, ruleAlpha = 0.35;

  /// The whole flick as a [Duration].
  static const Duration duration = Duration(milliseconds: total);

  /// Under reduced motion: the old page fades out, nothing moves.
  static const Duration reducedFade = Duration(milliseconds: 150);
}
