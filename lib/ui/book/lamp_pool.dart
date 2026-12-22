import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// The evening's pool of lamplight on the paper of a dark page: a few flat
/// hand-cut shapes, one on the other (`LampTokens`). No gradient, no blur, no
/// layer. The paths are made once per page size and then only filled, so a
/// scroll costs three flat fills. It does not move: draw it in page
/// coordinates.
void paintLampPool(Canvas canvas, Size page) {
  final paths = lampPoolPaths(page);
  for (var i = 0; i < paths.length; i++) {
    canvas.drawPath(paths[i], Paint()..color = LampTokens.steps[i]);
  }
}

Size? _size;
List<Path> _paths = const [];

/// The pool's shapes on a page of [page], the widest first. Cached.
List<Path> lampPoolPaths(Size page) {
  if (page == _size) return _paths;
  _size = page;
  final centre = Offset(page.width / 2, page.height * LampTokens.centreY);
  return _paths = [
    for (var i = 0; i < LampTokens.steps.length; i++)
      _ring(
        centre,
        page.width * LampTokens.radiusX * LampTokens.scales[i],
        page.height * LampTokens.radiusY * LampTokens.scales[i],
        i,
      ),
  ];
}

/// An ellipse drawn by hand: two slow waves on the radius, a different pair
/// for each step so the edges do not run in step.
Path _ring(Offset c, double rx, double ry, int step) {
  const points = 72;
  return Path()..addPolygon([
    for (var i = 0; i < points; i++)
      () {
        final a = 2 * math.pi * i / points;
        final r =
            1 +
            LampTokens.wobble * math.sin(3 * a + step * 2.1) +
            LampTokens.wobble * 0.6 * math.sin(7 * a + step * 4.7);
        return c + Offset(math.cos(a) * rx * r, math.sin(a) * ry * r);
      }(),
  ], true);
}
