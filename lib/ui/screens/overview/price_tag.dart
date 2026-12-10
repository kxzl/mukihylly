// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../book/book.dart';

/// The price tag that stands beside the worth on the Overview: a blank paper
/// tag with a punched hole and two pencil lines, cut out with a paper margin
/// and standing on its bottom edge. It carries no text (text never stands
/// up): the worth is printed on the page next to it. Hidden from screen
/// readers.
class OverviewPriceTag extends StatelessWidget {
  const OverviewPriceTag({super.key});

  /// The punched hole sits this far down the tag, as a share of its height.
  static const double holeAt = 0.16;

  /// The tag's outline in a box of [size]: a pentagon with the top corners
  /// cut off.
  static Path shape(Size size) {
    final w = size.width, h = size.height;
    return Path()
      ..moveTo(w * 0.28, 0)
      ..lineTo(w * 0.72, 0)
      ..lineTo(w, h * 0.22)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..lineTo(0, h * 0.22)
      ..close();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.fromSize(
          size: DetailBookTokens.priceTag,
          child: DieCut(
            silhouette: shape,
            child: CustomPaint(
              painter: _PriceTagPainter(
                fill: c.noteFill(PencilTint.lamp),
                paper: c.card,
                line: c.pencil,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PriceTagPainter extends CustomPainter {
  _PriceTagPainter({
    required this.fill,
    required this.paper,
    required this.line,
  });

  final Color fill;
  final Color paper;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = OverviewPriceTag.shape(size);
    canvas.drawPath(body, Paint()..color = fill);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = PencilTokens.lineWidth
      ..color = line;
    canvas.drawPath(body, ink);
    final hole = Offset(w / 2, h * OverviewPriceTag.holeAt);
    canvas.drawCircle(hole, 4, Paint()..color = paper);
    canvas.drawCircle(hole, 4, ink);
    for (final y in [0.52, 0.68, 0.84]) {
      canvas.drawLine(Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), ink);
    }
  }

  @override
  bool shouldRepaint(_PriceTagPainter old) =>
      old.fill != fill || old.paper != paper || old.line != line;
}
