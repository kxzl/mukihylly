// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/mug.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';
import '../../widgets/mug_picture.dart';

/// Home's seams to the kit pieces package B2 builds in parallel. Each wraps
/// today's widget; when B2 is merged only the body of the seam changes (a
/// follow-up), not the screens.

/// The V-fold step a row of mugs stands on. Today a [PencilPlank]; B2:
/// `PencilPlank(step: true)`.
class ShelfStep extends StatelessWidget {
  const ShelfStep({super.key});

  @override
  Widget build(BuildContext context) => const PencilPlank();
}

/// A mug as a die-cut piece, [size] wide and tall. Today a [MugPicture]
/// with the cut-paper placeholder; B2: `MugPicture(dieCut: true)`.
class DieCutMug extends StatelessWidget {
  const DieCutMug({super.key, required this.mug, required this.size});

  final Mug mug;
  final double size;

  @override
  Widget build(BuildContext context) =>
      MugPicture(mug: mug, size: size, pencilPlaceholder: true);
}

/// The critters of the gag spots. B2 builds `PencilCritter`; until then the
/// bird and the sitting cat have no drawing (the gag shows nothing) and the
/// sleeping cat is the sleepy mug doodle.
enum ShelfCritterKind { catSleeping, catSitting, bird }

class ShelfCritter extends StatelessWidget {
  const ShelfCritter(this.kind, {super.key});

  final ShelfCritterKind kind;

  @override
  Widget build(BuildContext context) => switch (kind) {
    ShelfCritterKind.catSleeping => const PencilDoodle.sleepyMug(),
    ShelfCritterKind.catSitting ||
    ShelfCritterKind.bird => const SizedBox.shrink(),
  };
}

/// The places on Home where a critter may land ([BookGag], owner decision
/// D8): the right end of the first shelf step (bird), the left foot of the
/// shelf (cat) and the first rim on Not yet owned (bird).
abstract final class HomeGags {
  static const shelfBird = BookGagSpot('shelf-bird');
  static const shelfCat = BookGagSpot('shelf-cat');
  static const missingRim = BookGagSpot('missing-rim');
}
