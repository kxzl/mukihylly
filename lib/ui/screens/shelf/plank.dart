// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A wooden shelf plank: a flat fill, hatch lines and a dark edge. Drawn, not
/// an image (style guide section 8). Fills the box it is given.
class Plank extends StatelessWidget {
  const Plank({super.key});

  /// How tall a plank is, in logical pixels.
  static const double height = 47;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return CustomPaint(
      painter: PlankPainter(
        fill: colors.plank,
        edge: colors.plankEdge,
        line: colors.plankLine,
      ),
    );
  }
}

/// Paints the plank. The hatch lines tilt 2 degrees, like pencil strokes.
class PlankPainter extends CustomPainter {
  const PlankPainter({
    required this.fill,
    required this.edge,
    required this.line,
  });

  final Color fill;
  final Color edge;
  final Color line;

  static const double _edgeWidth = 2;
  static const double _hatchWidth = 1.5;
  static const double _hatchStart = 9;
  static const double _hatchStep = 19;
  static const double _tilt = 0.035; // tan of 2 degrees

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);

    canvas.save();
    canvas.clipRRect(rrect);
    final hatch = Paint()
      ..color = line
      ..strokeWidth = _hatchWidth;
    final drop = size.width * _tilt;
    for (double y = _hatchStart; y < size.height; y += _hatchStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + drop), hatch);
    }
    canvas.restore();

    canvas.drawRRect(
      rrect.deflate(_edgeWidth / 2),
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = _edgeWidth,
    );
  }

  @override
  bool shouldRepaint(PlankPainter old) =>
      old.fill != fill || old.edge != edge || old.line != line;
}
