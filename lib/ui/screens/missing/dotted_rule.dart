// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A dotted rule printed on the page between two rows: round dots in pencil
/// at `HomeBookTokens.ruleAlpha`, one flat fill each, no layer. Decoration:
/// hidden from a screen reader.
class DottedRule extends StatelessWidget {
  const DottedRule({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(double.infinity, HomeBookTokens.ruleDot),
      painter: DottedRulePainter(
        context.pencil.colors.pencil,
        strong: context.pencil.clear.on,
      ),
    ),
  );
}

/// Paints the dots of a [DottedRule] along the middle of its box.
class DottedRulePainter extends CustomPainter {
  DottedRulePainter(this.color, {this.strong = false});

  final bool strong;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: strong ? 1 : HomeBookTokens.ruleAlpha);
    const dot = HomeBookTokens.ruleDot;
    const step = dot + HomeBookTokens.ruleGap;
    for (var x = dot / 2; x < size.width; x += step) {
      canvas.drawCircle(Offset(x, size.height / 2), dot / 2, paint);
    }
  }

  @override
  bool shouldRepaint(DottedRulePainter old) =>
      old.color != color || old.strong != strong;
}
