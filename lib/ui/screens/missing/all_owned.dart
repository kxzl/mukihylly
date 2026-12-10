import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';

/// The easter egg of Not yet owned when the user owns every mug: a tower of
/// stacked cut-paper mugs under stars, then a congratulation and one of the
/// quotes in [Strings.allOwnedQuotes], picked at random once when the panel
/// appears. The tower stands up; the text is printed flat on the page.
///
/// [random] makes the pick repeatable in a test.
class AllOwnedPanel extends StatefulWidget {
  const AllOwnedPanel({super.key, this.random});

  final math.Random? random;

  @override
  State<AllOwnedPanel> createState() => _AllOwnedPanelState();
}

class _AllOwnedPanelState extends State<AllOwnedPanel> {
  /// Each mug of the tower is this wide and tall.
  static const double _mug = 72;

  late final String _quote =
      Strings.allOwnedQuotes[(widget.random ?? math.Random()).nextInt(
        Strings.allOwnedQuotes.length,
      )];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;
    final pencil = context.pencil.colors;
    Widget mug(Color color, PencilMugShape shape, PencilMugPattern pattern) =>
        SizedBox.square(
          dimension: _mug,
          child: PencilMug(color: color, shape: shape, pattern: pattern),
        );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.m,
        children: [
          StandUp(
            depth: BookDepth.floor,
            child: ExcludeSemantics(
              child: SizedBox(
                key: const ValueKey('all-owned-art'),
                width: 2 * _mug,
                height: 2 * _mug * 0.85,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  clipBehavior: Clip.none,
                  children: [
                    // The tower: two mugs side by side, one on top of them.
                    Positioned(
                      left: 0,
                      bottom: 0,
                      child: mug(
                        pencil.lamp,
                        PencilMugShape.belly,
                        PencilMugPattern.band,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: mug(
                        pencil.spruce,
                        PencilMugShape.straight,
                        PencilMugPattern.dots,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      child: mug(
                        pencil.lavender,
                        PencilMugShape.taper,
                        PencilMugPattern.stripe,
                      ),
                    ),
                    Positioned(
                      top: -PencilTokens.starsSize.height / 2,
                      right: 0,
                      child: const PencilDoodle.stars(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Text(
            Strings.allOwnedTitle,
            style: text.titleLarge,
            textAlign: TextAlign.center,
          ),
          Text(
            _quote,
            key: const ValueKey('all-owned-quote'),
            style: text.bodyLarge,
            textAlign: TextAlign.center,
          ),
          Text(
            Strings.allOwned,
            style: text.bodySmall?.copyWith(color: colors.inkSoft),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
