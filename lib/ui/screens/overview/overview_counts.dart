// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// One line of [OverviewCounts]: a label, a number and where a tap goes.
class CountLine {
  const CountLine({
    required this.label,
    required this.number,
    required this.onTap,
  });

  final String label;
  final String number;
  final VoidCallback onTap;
}

/// The counts of the collection on one paper card, as ruled lines: the label
/// on the left, the number in the hand font on the right, a thin pencil rule
/// between the lines. Each line is a button of its own for a screen reader.
class OverviewCounts extends StatelessWidget {
  const OverviewCounts({super.key, required this.lines});

  final List<CountLine> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return PencilCard(
      index: 1,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0)
              // A flat 1 dp rule in the soft ink: no shadow, no layer.
              ColoredBox(
                color: c.inkSoft.withValues(alpha: .45),
                child: const SizedBox(height: 1),
              ),
            _Line(line: lines[i]),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line});

  /// The most room the number takes before it shrinks.
  static const double _numberWidth = 120;

  final CountLine line;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final text = Theme.of(context).textTheme;
    return PencilPressable(
      onTap: line.onTap,
      semanticLabel: '${line.label}, ${line.number}',
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.tap),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            spacing: AppSpacing.s,
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    line.label,
                    style: text.labelLarge!.copyWith(
                      color: c.ink,
                      decoration: focused ? TextDecoration.underline : null,
                    ),
                  ),
                ),
              ),
              // The number keeps the right edge; a long one shrinks to fit.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _numberWidth),
                child: ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      line.number,
                      maxLines: 1,
                      style: text.displayMedium!.copyWith(
                        color: c.ink,
                        fontSize: AppTextSizes.headline + 6,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
