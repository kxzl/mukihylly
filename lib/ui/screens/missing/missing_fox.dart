// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../book/book.dart';
import '../../motion/motion_pose.dart';
import '../../pencil/pencil.dart';
import '../../widgets/pet_critter.dart';
import '../shelf/home_gags.dart';

/// The fox of Not yet owned (owner decision, 2026-12-21): a gag that looks
/// over the bottom edge of the scene, at the right, clear of the search field
/// below the edge and of the sign and the ribbon above it. Its head stands on
/// the crease: the paper stops at the chin, so the foot of its box is cut off
/// and anything that comes up or goes down is clipped there ([BookPage.peek]).
/// A tap makes it smile and duck behind the edge until the page is shown again.
class MissingFox extends StatelessWidget {
  const MissingFox({super.key});

  /// The part of the fox's box under its chin that the edge hides, in dp.
  static const double chin = 4;

  @override
  Widget build(BuildContext context) {
    final box = PencilCritter.defaultSize(PencilCritterKind.fox);
    return SizedBox(
      width: box.width,
      height: box.height - chin,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: box.height,
          maxHeight: box.height,
          child: BookGag(
            spot: HomeGags.missingFox,
            interactive: true,
            pose: const RisePose(),
            child: PetCritter(
              PencilCritterKind.fox,
              label: Strings.petFoxLabel,
              size: box,
            ),
          ),
        ),
      ),
    );
  }
}
