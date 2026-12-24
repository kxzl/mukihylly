// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// The solid green tick of "You have it": a paper tick on a green disc. The
/// sentence beside it says the same, so a screen reader skips it.
class YesTick extends StatelessWidget {
  const YesTick({super.key, required this.size});

  /// The width and height of the disc.
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: YesPainter(
            context.pencil.clear.isPlain ? c.ink : c.spruce,
            c.paper,
          ),
        ),
      ),
    );
  }
}

/// Paints [tick] on a [disc] filling the box.
class YesPainter extends CustomPainter {
  YesPainter(this.disc, this.tick);

  final Color disc;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawCircle(size.center(Offset.zero), w / 2, Paint()..color = disc);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.25, h * 0.52)
        ..lineTo(w * 0.43, h * 0.69)
        ..lineTo(w * 0.75, h * 0.34),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.13
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = tick,
    );
  }

  @override
  bool shouldRepaint(YesPainter old) => old.disc != disc || old.tick != tick;
}
