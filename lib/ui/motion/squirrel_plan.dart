import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// What the squirrel looks like at one moment of its visit.
@immutable
class SquirrelFrame {
  const SquirrelFrame({
    required this.opacity,
    required this.drop,
    required this.pose,
  });

  /// 1 solid, 0 gone.
  final double opacity;

  /// How far below its place it stands, in dp (0 at rest): it slides up into
  /// its place on the way in and down out of it on the way out.
  final double drop;

  /// The key frame of the picture: 0 nut held low, 1 nut at the mouth.
  final int pose;
}

/// The visit of the squirrel to a newly marked mug, once: it slides up by
/// the mug, nibbles its nut with a few bites, and slips away. Under reduced
/// motion it does not move: it stands still for two seconds and fades out
/// in 150 ms. A pure timeline in milliseconds, so a test can read any moment.
class SquirrelPlan {
  const SquirrelPlan({this.reduced = false});

  /// True for the version without motion.
  final bool reduced;

  /// Time to slide in.
  static const int slideIn = 250;

  /// Where the bites are: the nut goes up to the mouth, down, up, ...
  static const List<int> bites = [250, 450, 600, 750, 900];

  /// Where the bites end and the squirrel stands a moment.
  static const int biteEnd = 1500;

  /// Time to slip away.
  static const int slideOut = 250;

  /// How far the squirrel is below its place when out of sight, in dp.
  static const double dropDistance = 14;

  /// The still version stands this long.
  static const int stillHold = 2000;

  /// The fade of the still version, as the pets' dip.
  static const int stillFade = 150;

  /// The whole visit in milliseconds.
  int get total => reduced ? stillHold + stillFade : biteEnd + slideOut;

  /// The squirrel at [ms] into the visit.
  SquirrelFrame at(int ms) {
    if (reduced) {
      final fade = ((ms - stillHold) / stillFade).clamp(0.0, 1.0);
      return SquirrelFrame(opacity: 1 - fade, drop: 0, pose: 1);
    }
    if (ms < slideIn) {
      final t = Curves.easeOut.transform((ms / slideIn).clamp(0.0, 1.0));
      return SquirrelFrame(opacity: t, drop: dropDistance * (1 - t), pose: 0);
    }
    if (ms >= biteEnd) {
      final t = Curves.easeIn.transform(
        ((ms - biteEnd) / slideOut).clamp(0.0, 1.0),
      );
      return SquirrelFrame(opacity: 1 - t, drop: dropDistance * t, pose: 1);
    }
    var pose = 0;
    for (final (i, start) in bites.indexed) {
      if (ms >= start) pose = i.isEven ? 1 : 0;
    }
    return SquirrelFrame(opacity: 1, drop: 0, pose: pose);
  }
}
