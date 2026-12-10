// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A group of the page, printed flat (owner decisions D1 and D6, plan
/// "Printed or standing"): a calm [tint] of note paper with a dashed pencil
/// outline, no tape, no tilt, no sliver. It is part of the print, so it
/// never moves; what stands up on it (a doodle, the chosen chip) is its own
/// piece. The text on it reads in `noteInk`.
class PrintedPanel extends StatelessWidget {
  const PrintedPanel({
    super.key,
    required this.tint,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.m),
  });

  final PencilTint tint;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return CustomPaint(
      painter: PrintedPanelPainter(fill: c.noteFill(tint), line: c.pencil),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Fills the panel with its tint and draws the dashed outline in one path.
class PrintedPanelPainter extends CustomPainter {
  PrintedPanelPainter({required this.fill, required this.line});

  final Color fill;
  final Color line;

  /// Corner radius, dash and gap of the outline, in dp.
  static const double radius = 8, dash = 5, gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(PencilTokens.smallLineWidth),
      const Radius.circular(radius),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    final dashes = Path();
    for (final metric in (Path()..addRRect(box)).computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + gap) {
        dashes.addPath(metric.extractPath(at, at + dash), Offset.zero);
      }
    }
    canvas.drawPath(
      dashes,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.smallLineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(PrintedPanelPainter old) =>
      old.fill != fill || old.line != line;
}

/// A thin printed rule between rows: a flat 1 dp line in the soft ink, with
/// [space] above and below. No layer.
class PrintedRule extends StatelessWidget {
  const PrintedRule({
    super.key,
    this.onNote = false,
    this.space = AppSpacing.s,
  });

  /// True on a tinted panel (note ink), false on the page.
  final bool onNote;
  final double space;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space),
      child: ExcludeSemantics(
        child: ColoredBox(
          color: (onNote ? c.noteInkSoft : c.inkSoft).withValues(alpha: .45),
          child: const SizedBox(height: 1, width: double.infinity),
        ),
      ),
    );
  }
}
