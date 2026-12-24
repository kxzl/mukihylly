// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// The mug outline of the capture screen: a body with the handle on the right,
/// drawn as lines in the theme's cream. It sits in its own [RepaintBoundary],
/// so a live preview behind it never repaints it and it never repaints the
/// preview.
class MugOutline extends StatelessWidget {
  const MugOutline({super.key, required this.width, this.color});

  /// Width of the whole outline, handle included.
  final double width;

  /// Line colour. Null takes the cream of the theme.
  final Color? color;

  /// Height divided by width of the outline.
  static const double aspect = 0.92;

  @override
  Widget build(BuildContext context) {
    final palette = context.appColors;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(width, width * aspect),
        painter: MugOutlinePainter(
          color: color ?? palette.cream,
          strokeWidth: AppSizes.outlineStroke,
          // On a white table a light line needs a dark one round it.
          halo: context.pencil.clear ? palette.inkFixed : null,
        ),
      ),
    );
  }
}

/// Paints the mug outline into its whole [Size].
class MugOutlinePainter extends CustomPainter {
  const MugOutlinePainter({
    required this.color,
    required this.strokeWidth,
    this.halo,
  });

  /// A wider line under the line, or null for none.
  final Color? halo;

  final Color color;
  final double strokeWidth;

  /// The share of the width where the body ends and the handle starts.
  static const double _bodyRight = 0.74;

  /// The cup: a slightly tapering body with a rounded foot.
  static Path body(Size size) {
    final w = size.width;
    final h = size.height;
    final left = w * 0.02;
    final right = w * _bodyRight;
    final top = h * 0.04;
    final bottom = h * 0.96;
    final foot = w * 0.1;
    final taper = w * 0.03;
    return Path()
      ..moveTo(left, top)
      ..lineTo(right, top)
      ..lineTo(right - taper, bottom - foot)
      ..quadraticBezierTo(right - taper, bottom, right - taper - foot, bottom)
      ..lineTo(left + taper + foot, bottom)
      ..quadraticBezierTo(left + taper, bottom, left + taper, bottom - foot)
      ..close();
  }

  /// The handle: an outer and an inner D on the right of the body.
  static Path handle(Size size) {
    final w = size.width;
    final h = size.height;
    final x = w * _bodyRight;
    final reach = w * 0.98;
    return Path()
      ..moveTo(x, h * 0.2)
      ..cubicTo(reach, h * 0.14, reach, h * 0.72, x - w * 0.02, h * 0.7)
      ..moveTo(x - w * 0.005, h * 0.31)
      ..cubicTo(w * 0.9, h * 0.28, w * 0.9, h * 0.6, x - w * 0.015, h * 0.59);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (halo case final under?) {
      final wide = Paint.from(paint)
        ..color = under
        ..strokeWidth = strokeWidth * 2;
      canvas.drawPath(body(size), wide);
      canvas.drawPath(handle(size), wide);
    }
    canvas.drawPath(body(size), paint);
    canvas.drawPath(handle(size), paint);
  }

  @override
  bool shouldRepaint(MugOutlinePainter old) =>
      old.color != color || old.strokeWidth != strokeWidth || old.halo != halo;
}
