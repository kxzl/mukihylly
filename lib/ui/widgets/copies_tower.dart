import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// A little pyramid of paper mugs next to the extra copies of a mug: it shows
/// from [minCopies] extra copies (3 is two mugs under one) and grows with the
/// number, up to [maxMugs] (10 is four, three, two and one). At [catAt] the
/// cat sits on top. Display only: nothing is saved, nothing moves, and it says
/// nothing to a screen reader (the stepper already says the number).
class CopiesTower extends StatelessWidget {
  const CopiesTower({super.key, required this.copies});

  /// The extra copies of the mug.
  final int copies;

  /// The fewest extra copies that build a tower.
  static const int minCopies = 3;

  /// The most mugs drawn, so the layout never grows past it.
  static const int maxMugs = 10;

  /// The number of extra copies at which the cat sits on top.
  static const int catAt = 10;

  /// How many mugs stand in each row, bottom row first, for [copies] extra
  /// copies: a pyramid filled from the bottom, at most [maxMugs] mugs.
  static List<int> rowsFor(int copies) {
    final n = math.min(copies, maxMugs);
    if (n < minCopies) return const [];
    final base = ((math.sqrt(8 * n + 1) - 1) / 2).ceil();
    final rows = <int>[];
    var left = n;
    for (var width = base; left > 0 && width > 0; width--) {
      final used = math.min(width, left);
      rows.add(used);
      left -= used;
    }
    return rows;
  }

  /// The size of one paper mug, in dp.
  static const double mug = AppIconSizes.small;

  @override
  Widget build(BuildContext context) {
    final rows = rowsFor(copies);
    if (rows.isEmpty) return const SizedBox.shrink();
    final ink = context.pencil.colors.ink;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (copies >= catAt)
                const PencilCritter(
                  PencilCritterKind.catSitting,
                  size: Size(30, 40),
                ),
              for (final count in rows.reversed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < count; i++)
                      PencilIcon(PencilGlyph.mug, size: mug, ink: ink),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
