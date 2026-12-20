// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'pencil_icon_data.dart';
import 'pencil_types.dart';

export 'pencil_types.dart' show PencilGlyph;

/// One layer ready to paint: a path built once, with its colour slot.
@immutable
class PencilLayer {
  const PencilLayer(this.hue, this.width, this.alpha, this.path);

  final PencilHue hue;
  final double width;
  final double alpha;

  /// On the 24 by 24 grid. Shared by every icon of the same glyph and detail.
  final Path path;
}

/// The cache of built paths. Each glyph and detail level is built the first
/// time it is drawn and then reused for every paint, size and colour.
abstract final class PencilPaths {
  static final Map<(PencilGlyph, bool), List<PencilLayer>> _cache = {};

  /// How many glyph drawings were built. For tests: it must not grow when an
  /// icon is painted again.
  @visibleForTesting
  static int buildCount = 0;

  /// The layers of [glyph], from back to front. The same list and the same
  /// [Path] objects come back on every call.
  static List<PencilLayer> layers(PencilGlyph glyph, {required bool rich}) {
    return _cache.putIfAbsent((glyph, rich), () {
      buildCount++;
      final drawing = pencilDrawings[glyph]!;
      final strokes = rich ? drawing.rich : drawing.small;
      return List<PencilLayer>.unmodifiable([
        for (final s in strokes)
          PencilLayer(s.hue, s.width, s.alpha, _path(s.ops)),
      ]);
    });
  }

  static Path _path(List<double> ops) {
    final path = Path();
    var i = 0;
    while (i < ops.length) {
      switch (ops[i++].toInt()) {
        case 0:
          path.moveTo(ops[i], ops[i + 1]);
          i += 2;
        case 1:
          path.lineTo(ops[i], ops[i + 1]);
          i += 2;
        case 2:
          path.quadraticBezierTo(ops[i], ops[i + 1], ops[i + 2], ops[i + 3]);
          i += 4;
        case 3:
          path.cubicTo(
            ops[i],
            ops[i + 1],
            ops[i + 2],
            ops[i + 3],
            ops[i + 4],
            ops[i + 5],
          );
          i += 6;
        case 4:
          path.close();
        default:
          throw StateError('Bad pencil path opcode ${ops[i - 1]}');
      }
    }
    return path;
  }
}

/// A hand-drawn coloured-pencil icon: a dark outline with bold hatch strokes,
/// painted from cached paths. No images, no filters, flat colour.
///
/// The outline is the theme ink and the hatch colours come from the Cottage
/// palette, so the icon follows light and dark. On paper that stays light in
/// both themes (stickers, notes) pass [ink] as `inkFixed`.
///
/// Below [richFrom] logical pixels it draws the bold small drawing, from
/// [richFrom] up the finer one with a second hue; [rich] forces either.
/// A [semanticLabel] makes it an image for screen readers; without one the
/// icon is decoration.
class PencilIcon extends StatelessWidget {
  const PencilIcon(
    this.glyph, {
    super.key,
    this.size = AppIconSizes.icon,
    this.semanticLabel,
    this.ink,
    this.rich,
    this.disabled = false,
  }) : assert(size > 0);

  final PencilGlyph glyph;

  /// Width and height in logical pixels.
  final double size;
  final String? semanticLabel;

  /// Outline colour. Defaults to the theme ink.
  final Color? ink;

  /// Force the rich (`true`) or the small (`false`) drawing.
  final bool? rich;

  /// Draws every stroke in the theme's disabled ink, whatever its hue.
  final bool disabled;

  /// From this size the rich drawing is used.
  static const double richFrom = 40;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final label = semanticLabel;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _PencilPainter(
          layers: PencilPaths.layers(glyph, rich: rich ?? size >= richFrom),
          ink: ink ?? colors.ink,
          cottage: colors.cottage,
          lavender: colors.lavender,
          lamp: colors.lamp,
          heart: colors.heart,
          cream: colors.cream,
          solid: disabled ? colors.inkDisabled : null,
        ),
      ),
    );
    if (label == null) return ExcludeSemantics(child: icon);
    return Semantics(label: label, image: true, child: icon);
  }
}

class _PencilPainter extends CustomPainter {
  const _PencilPainter({
    required this.layers,
    required this.ink,
    required this.cottage,
    required this.lavender,
    required this.lamp,
    required this.heart,
    required this.cream,
    this.solid,
  });

  /// The shared list from [PencilPaths]: compared by identity.
  final List<PencilLayer> layers;
  final Color ink;
  final Color cottage;
  final Color lavender;
  final Color lamp;
  final Color heart;
  final Color cream;

  /// When set, every stroke uses this colour instead of its hue.
  final Color? solid;

  /// The drawing grid.
  static const double _grid = 24;

  Color _color(PencilHue hue) =>
      solid ??
      switch (hue) {
        PencilHue.ink => ink,
        PencilHue.cottage => cottage,
        PencilHue.lavender => lavender,
        PencilHue.lamp => lamp,
        PencilHue.heart => heart,
        PencilHue.cream => cream,
      };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _grid, size.height / _grid);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final layer in layers) {
      final color = _color(layer.hue);
      paint
        ..color = layer.alpha == 1
            ? color
            : color.withValues(alpha: color.a * layer.alpha)
        ..strokeWidth = layer.width;
      canvas.drawPath(layer.path, paint);
    }
  }

  @override
  bool shouldRepaint(_PencilPainter old) =>
      !identical(old.layers, layers) ||
      old.ink != ink ||
      old.cottage != cottage ||
      old.lavender != lavender ||
      old.lamp != lamp ||
      old.heart != heart ||
      old.cream != cream ||
      old.solid != solid;
}
