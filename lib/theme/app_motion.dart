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
    );
  }

  /// Motion does not blend: the nearer set wins.
  @override
  AppMotion lerp(AppMotion? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}
