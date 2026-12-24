import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import 'printed.dart';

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

/// The counts of the collection as a printed ruled table: the label on the
/// left, the number in the hand font on the right, a pencil rule above,
/// between and below the lines. Each line is a button of its own for a
/// screen reader.
class OverviewCounts extends StatelessWidget {
  const OverviewCounts({super.key, required this.lines});

  final List<CountLine> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PrintedRule(),
        for (final line in lines) ...[_Line(line: line), const PrintedRule()],
      ],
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
    final labelStyle = text.labelLarge!.copyWith(color: c.ink);
    final numberStyle = text.headlineSmall!.copyWith(color: c.ink);
    return PencilPressable(
      onTap: line.onTap,
      semanticLabel: printedLabel(line.label, line.number),
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.tap),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: LayoutBuilder(
            builder: (context, box) {
              final label = ExcludeSemantics(
                child: Text(
                  line.label,
                  style: labelStyle.copyWith(
                    decoration: focused ? TextDecoration.underline : null,
                  ),
                ),
              );
              // The number keeps the right edge; a long one shrinks to fit.
              final end = Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.s,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _numberWidth),
                    child: ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          line.number,
                          maxLines: 1,
                          style: numberStyle,
                        ),
                      ),
                    ),
                  ),
                  PencilIcon(
                    PencilGlyph.forward,
                    size: AppIconSizes.small,
                    ink: c.ink,
                  ),
                ],
              );
              final needs =
                  _width(context, line.label, labelStyle, word: true) +
                  _width(context, line.number, numberStyle) +
                  2 * AppSpacing.s +
                  AppIconSizes.small;
              // Very large text: the number goes under the words, so that no
              // word breaks.
              if (needs > box.maxWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: end,
                    ),
                  ],
                );
              }
              return Row(
                spacing: AppSpacing.s,
                children: [
                  Expanded(child: label),
                  end,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The width of [words] on one line, or of the longest [word] in it.
  static double _width(
    BuildContext context,
    String words,
    TextStyle style, {
    bool word = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = word
        ? painter.minIntrinsicWidth
        : math.min(_numberWidth, painter.width);
    painter.dispose();
    return width.ceilToDouble();
  }
}
