// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A print tipped into the page (plan "Printed or standing"): [child] is
/// cut square with a hard edge, framed by a thin pencil line, and held by
/// four paper corners at its corners, like a photo in an album. It is part
/// of the page, so it never stands up; the chosen plate beside it does.
class TippedPrint extends StatelessWidget {
  const TippedPrint({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    return CustomPaint(
      foregroundPainter: TippedCornersPainter(
        paper: colors.card,
        line: colors.pencil,
      ),
      // A hard-edged rectangle clip: no anti-aliased layer.
      child: ClipRect(child: child),
    );
  }
}

/// Draws the pencil frame and the four paper corners over a print.
class TippedCornersPainter extends CustomPainter {
  TippedCornersPainter({required this.paper, required this.line});

  final Color paper;
  final Color line;

  /// The legs of a corner triangle, in dp.
  static const double leg = 16;

  /// The four corner triangles in a box of [size], clockwise from top left.
  static List<Path> corners(Size size) {
    final w = size.width, h = size.height;
    return [
      Path()
        ..moveTo(0, 0)
        ..lineTo(leg, 0)
        ..lineTo(0, leg)
        ..close(),
      Path()
        ..moveTo(w, 0)
        ..lineTo(w - leg, 0)
        ..lineTo(w, leg)
        ..close(),
      Path()
        ..moveTo(w, h)
        ..lineTo(w - leg, h)
        ..lineTo(w, h - leg)
        ..close(),
      Path()
        ..moveTo(0, h)
        ..lineTo(leg, h)
        ..lineTo(0, h - leg)
        ..close(),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = PencilTokens.lineWidth
      ..color = line;
    canvas.drawRect(Offset.zero & size, stroke);
    final fill = Paint()..color = paper;
    for (final corner in corners(size)) {
      canvas.drawPath(corner, fill);
      canvas.drawPath(corner, stroke);
    }
  }

  @override
  bool shouldRepaint(TippedCornersPainter old) =>
      old.paper != paper || old.line != line;
}
