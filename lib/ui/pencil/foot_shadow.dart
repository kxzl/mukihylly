import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';
import 'pencil_geometry.dart';
import 'pencil_line.dart';

/// The small shadow of a mug that stands on wood or on the page: a flat shape
/// under the foot from [left] to [right], drawn out to the right (the light
/// comes from the upper left), slanted pencil strokes in it and a dark line
/// where the foot touches at [y]. Flat ink, no blur. Paint it before the mug.
void paintFootShadow(
  Canvas canvas,
  PencilStyle style, {
  required double left,
  required double right,
  required double y,
}) {
  final w = right - left;
  if (w <= 0 || style.clear.isPlain) return;
  final reach = w * 0.2;
  final h = (w * 0.085).clamp(2.5, 11.0);
  final shape = Path()
    ..moveTo(left + w * 0.02, y - h * 0.5)
    ..lineTo(right + reach * 0.5, y - h * 0.5)
    ..lineTo(right + reach, y + h * 0.15)
    ..lineTo(right + reach * 0.55, y + h * 0.75)
    ..lineTo(right - w * 0.1, y + h)
    ..lineTo(left + w * 0.14, y + h * 0.8)
    ..close();
  canvas.drawPath(shape, Paint()..color = style.shadowInk);
  final ink = style.colors.inkFixed;
  final gap = math.max(2.4, w * 0.045);
  final stroke = Paint()
    ..color = ink.withValues(alpha: 0.34)
    ..strokeWidth = (w * 0.014).clamp(0.8, 2.0)
    ..strokeCap = StrokeCap.round;
  var i = 0;
  for (var x = left + w * 0.12; x < right + reach * 0.75; x += gap, i++) {
    // Uneven ends, so the strokes read as drawn.
    final end = h * (0.62 + 0.12 * (i * 7 % 3));
    canvas.drawLine(
      Offset(x + h * 0.7, y - h * 0.3),
      Offset(x, y + math.min(end, h * 0.86)),
      stroke,
    );
  }
  handLine(
    canvas,
    Offset(left + w * 0.05, y),
    Offset(right + w * 0.03, y),
    ink,
    alpha: 0.62,
    width: (w * 0.024).clamp(1.2, 3.0),
    seed: 92,
    bow: 0.1,
    amp: 0.12,
  );
}
