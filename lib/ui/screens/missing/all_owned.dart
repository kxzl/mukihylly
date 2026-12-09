import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';

/// The easter egg of Not yet owned when the user owns every mug: a cut-paper
/// mug under three doodle stars, a congratulation and one of the quotes in
/// [Strings.allOwnedQuotes], picked at random once when the panel appears.
///
/// [random] makes the pick repeatable in a test.
class AllOwnedPanel extends StatefulWidget {
  const AllOwnedPanel({super.key, this.random});

  final math.Random? random;

  @override
  State<AllOwnedPanel> createState() => _AllOwnedPanelState();
}

class _AllOwnedPanelState extends State<AllOwnedPanel> {
  /// The mug is this wide and tall.
  static const double _art = 112;

  late final String _quote =
      Strings.allOwnedQuotes[(widget.random ?? math.Random()).nextInt(
        Strings.allOwnedQuotes.length,
      )];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;
    final pencil = context.pencil.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: PencilCard(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.m,
            children: [
              PopUp(
                child: ExcludeSemantics(
                  child: SizedBox(
                    key: const ValueKey('all-owned-art'),
                    width: _art,
                    height: _art + PencilTokens.starsSize.height,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        // The stars float above the mug's mouth, clear of
                        // the text under it.
                        const Align(
                          alignment: Alignment.topCenter,
                          child: PencilDoodle.stars(),
                        ),
                        SizedBox.square(
                          dimension: _art,
                          child: PencilMug(
                            color: pencil.lamp,
                            shape: PencilMugShape.belly,
                            pattern: PencilMugPattern.band,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PopUp(
                child: Text(
                  Strings.allOwnedTitle,
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              PopUp(
                child: Text(
                  _quote,
                  key: const ValueKey('all-owned-quote'),
                  style: text.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              PopUp(
                child: Text(
                  Strings.allOwned,
                  style: text.bodySmall?.copyWith(color: colors.inkSoft),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
