// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';
// The kit's pencil primitives, not exported by pencil.dart: this bar is built
// from them, so it needs no painter of its own in lib/ui/pencil.
import '../../pencil/pencil_geometry.dart';
import '../../pencil/pencil_line.dart';

typedef _T = PencilTokens;

/// A progress bar drawn in pencil: a scissor-cut paper track with a pencil
/// outline, and the filled part as an off-register wash of [color] hatched
/// the way the kit hatches a chip. Decorative: the count beside it is the
/// text a screen reader gets.
class PencilBar extends StatelessWidget {
  const PencilBar({
    super.key,
    required this.color,
    this.fraction = 1,
    this.height = 16,
    this.seed = 1,
  });

  /// A kit palette colour (`context.pencil.colors`), so the cached picture is
  /// not recorded again while the theme fades.
  final Color color;

  /// How much of the track is filled, 0 to 1.
  final double fraction;
  final double height;
  final int seed;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: CustomPaint(
        painter: SeriesBarPainter(
          context.pencil,
          color: color,
          fraction: fraction,
          seed: seed,
        ),
      ),
    ),
  );
}

/// The picture behind [PencilBar]. Cached by the kit: one picture per colour,
/// whole percent, seed, size bucket and theme.
class SeriesBarPainter extends PencilPiecePainter {
  SeriesBarPainter(
    super.style, {
    required this.color,
    required this.fraction,
    this.seed = 1,
  }) : percent = (fraction.clamp(0.0, 1.0) * 100).round();

  final Color color;
  final double fraction;
  final int seed;

  /// The fill in whole percent: the cache key, so 0.333 and 0.334 share.
  final int percent;

  @override
  Object get cacheKey => (style, color, percent, seed);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 3.5, size.height - 3.5);
    final r = rect.height / 2;
    final poly = scissorRect(rect, r, seed, jitter: 0.6);
    canvas.drawPath(polygonPath(poly), Paint()..color = c.card2);
    if (percent > 0) {
      // At least a round end, so one mug of fifty still shows.
      final w = (rect.width * percent / 100).clamp(rect.height, rect.width);
      final part = Rect.fromLTWH(
        rect.left,
        rect.top,
        w,
        rect.height,
      ).deflate(0.9);
      final shift = plateShift(seed);
      final plate = shiftPolygon(
        scissorRect(part, part.height / 2, seed + 3, jitter: 0.6),
        shift,
      );
      canvas.drawPath(
        polygonPath(plate),
        Paint()..color = color.withValues(alpha: style.chipWash),
      );
      pencilHatch(
        canvas,
        region: PencilRegion([plate]),
        color: PencilStyle.under(color),
        alpha: style.hatch(_T.hatchAlpha),
        spacing: 3.0,
        seed: seed + 11,
        inset: 1.2,
      );
    }
    outline(canvas, poly, seed: seed + 1, amp: _T.wobbleSmallMin);
    return null;
  }
}
