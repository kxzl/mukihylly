// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../logic/shelf_whimsy.dart';
import '../../pencil/pencil.dart';
import '../../pencil/pencil_painters.dart' show StepPainter;

/// The dressing of the season on a step (snow, anemones or fallen leaves),
/// lying on the step's top face. Put it in the same `Stack` as the step,
/// after it and before the mugs, so the mugs stand over it, and never reach
/// over the front lip. It is still, takes no tap and is not for a screen
/// reader.
class ShelfDress extends StatelessWidget {
  const ShelfDress({super.key, required this.season, this.seed = 57});

  final ShelfSeason season;

  /// The cut of the drift, the leaves or the flowers: a step's own.
  final int seed;

  /// How far the crease between a step's top face and its front lip is above
  /// the bottom of the step's box.
  static const double crease = 1.5 + StepPainter.lip;

  /// How far in from each end of the step the dressing starts.
  static const double inset = 5;

  /// The piece that dresses a step for [season].
  static WhimsyKind kindOf(ShelfSeason season) => switch (season) {
    ShelfSeason.snow => WhimsyKind.snow,
    ShelfSeason.anemones => WhimsyKind.spring,
    ShelfSeason.leaves => WhimsyKind.leaves,
  };

  /// A dressing on a step whose box starts [stepBottom] above the bottom of
  /// the [Stack] and is [stepWidth] wide at [left]: where [ShelfRow] and the
  /// plant's step put it.
  static Positioned onStep({
    required ShelfSeason season,
    required double left,
    required double right,
    required double stepBottom,
    int seed = 57,
  }) => Positioned(
    left: left + inset,
    right: right + inset,
    // The snow and the leaves end on the crease; the flowers' roots stand
    // up the face (the box has 4 dp under them).
    bottom: stepBottom + crease + (season == ShelfSeason.anemones ? 2 : -1.5),
    child: ShelfDress(season: season, seed: seed),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        PencilStepDress(kindOf(season), width: box.maxWidth, seed: seed),
  );
}
