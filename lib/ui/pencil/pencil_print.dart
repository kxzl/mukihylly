import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'pencil_geometry.dart';
import 'pencil_line.dart';

/// The prints on the page sheet of the pop-up book: a faint repeating
/// pattern in ink, like the print of a book page.
enum PencilPrintKind {
  /// The floor sheet: sparse dots and a few sprigs, under 10 percent ink.
  floor,

  /// The endpaper of Settings and the sub-pages: sprigs and berries.
  endpaper,
}

/// The print tiles, made in code (no binary): each kind is drawn once per
/// theme into a small image and tiled with a plain image shader, so a print
/// costs one rectangle draw per frame and nothing offscreen.
///
/// A tile is [tile] dp square at [pixelsPerDp] pixels per dp. The first draw
/// of a kind and theme makes its tile (a few small paths, one `toImageSync`);
/// [warm] makes both themes ahead of time, after start-up.
abstract final class PencilPrint {
  /// Size of one tile in dp, and its pixels per dp.
  static const double tile = 160, pixelsPerDp = 2;

  /// Ink alpha of the marks of a print by day and at night. Never above
  /// 10 percent: text on the page keeps its full contrast.
  static const double inkAlphaDay = 0.085, inkAlphaNight = 0.07;

  static final Map<(PencilPrintKind, bool), (ui.Image, Paint)> _tiles = {};

  /// Makes the tiles of both kinds in the theme of [style].
  static void warm(PencilStyle style) {
    for (final kind in PencilPrintKind.values) {
      paintOf(kind, style);
    }
  }

  /// Number of tiles held (tests).
  static int get tileCount => _tiles.length;

  /// Drops every tile (hot reload, tests); they are made again on use.
  static void clear() {
    for (final (image, _) in _tiles.values) {
      image.dispose();
    }
    _tiles.clear();
  }

  /// The paint that tiles [kind] in the theme of [style].
  static Paint paintOf(PencilPrintKind kind, PencilStyle style) =>
      (_tiles[(kind, style.isDark)] ??= _make(kind, style)).$2;

  /// Paints [kind] over [rect]; the pattern is anchored at the origin of the
  /// canvas, so a print on a scrolling sheet moves with the sheet.
  static void paint(
    Canvas canvas,
    Rect rect,
    PencilPrintKind kind,
    PencilStyle style,
  ) => canvas.drawRect(rect, paintOf(kind, style));

  static (ui.Image, Paint) _make(PencilPrintKind kind, PencilStyle style) {
    const px = pixelsPerDp;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(px);
    _draw(canvas, kind, style);
    final pic = rec.endRecording();
    final size = (tile * px).round();
    final image = pic.toImageSync(size, size);
    pic.dispose();
    final paint = Paint()
      ..shader = ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.diagonal3Values(1 / px, 1 / px, 1).storage,
        filterQuality: FilterQuality.low,
      );
    return (image, paint);
  }

  static void _draw(Canvas canvas, PencilPrintKind kind, PencilStyle style) {
    final alpha = style.isDark ? inkAlphaNight : inkAlphaDay;
    final ink = style.colors.ink.withValues(alpha: alpha);
    // `src` replaces the pixel: marks that overlap do not add up to more
    // than the one ink alpha.
    final paint = Paint()
      ..color = ink
      ..blendMode = BlendMode.src;
    final rng = PencilRandom(kind.index * 17 + 5);
    // Marks keep this far from the edge of the tile, so none is cut by it.
    const edge = 16.0;
    final spots = <Offset>[];
    Offset spot(double apart) {
      for (var tries = 0; tries < 60; tries++) {
        final p = Offset(
          rng.range(edge, tile - edge),
          rng.range(edge, tile - edge),
        );
        if (spots.every((q) => (q - p).distance >= apart)) {
          spots.add(p);
          return p;
        }
      }
      return Offset(rng.range(edge, tile - edge), rng.range(edge, tile - edge));
    }

    void dot(Offset c, double r) => canvas.drawPath(
      polygonPath(blobPolygon(c, r, rng.next() > 0.5 ? 3 : 4, 7)),
      paint,
    );

    // A sprig: a curved stem with pairs of small leaf ticks, and with
    // [berries] a small bunch of dots at its tip.
    void sprig(
      Offset base,
      double angle,
      double length, {
      bool berries = false,
    }) {
      final dir = Offset(math.cos(angle), math.sin(angle));
      final nrm = Offset(-dir.dy, dir.dx);
      final bend = rng.range(-0.18, 0.18) * length;
      Offset along(double t) =>
          base + dir * (length * t) + nrm * (bend * math.sin(t * math.pi));
      canvas.drawPath(
        ribbon(
          [for (var i = 0; i <= 8; i++) along(i / 8)],
          1.1,
          seed: (rng.next() * 100000).floor(),
          startTaper: 2,
          endTaper: 4,
          minF: 0.5,
          pressure: 0.05,
        ),
        paint,
      );
      for (var k = 1; k <= 3; k++) {
        final t = 0.25 + k * 0.2;
        final p = along(t);
        for (final side in const [-1.0, 1.0]) {
          final leaf =
              (dir * 0.8 + nrm * side * 0.7) * (length * 0.2 - k * 0.6);
          canvas.drawPath(
            ribbon(
              [p, p + leaf * 0.5, p + leaf],
              0.9,
              seed: (rng.next() * 100000).floor(),
              startTaper: 1,
              endTaper: 3,
              minF: 0.4,
              pressure: 0,
            ),
            paint,
          );
        }
      }
      if (berries) {
        final tip = along(1);
        for (final off in [
          Offset.zero,
          nrm * 3.4 + dir * -2,
          nrm * -3.4 + dir * -2,
        ]) {
          dot(tip + off, 1.7);
        }
      }
    }

    switch (kind) {
      case PencilPrintKind.floor:
        for (var i = 0; i < 6; i++) {
          dot(spot(30), rng.range(1.1, 1.6));
        }
        for (var i = 0; i < 3; i++) {
          sprig(spot(44), rng.range(-2.2, -0.9), rng.range(13, 17));
        }
      case PencilPrintKind.endpaper:
        for (var i = 0; i < 4; i++) {
          sprig(
            spot(36),
            rng.range(-2.4, -0.7),
            rng.range(15, 20),
            berries: i.isOdd,
          );
        }
        for (var i = 0; i < 5; i++) {
          dot(spot(24), rng.range(1.0, 1.4));
        }
    }
  }
}

/// Paints a print over the whole box (see [PencilPrint]).
class PencilPrintPainter extends CustomPainter {
  const PencilPrintPainter(this.style, this.kind);

  final PencilStyle style;
  final PencilPrintKind kind;

  @override
  void paint(Canvas canvas, Size size) =>
      PencilPrint.paint(canvas, Offset.zero & size, kind, style);

  @override
  bool shouldRepaint(PencilPrintPainter old) =>
      old.style != style || old.kind != kind;
}

/// A page sheet with a print of [kind] behind [child] (the floor sheet, the
/// endpaper). It paints only the print: put the paper under it.
class PencilPrintSheet extends StatelessWidget {
  const PencilPrintSheet({super.key, required this.kind, this.child});

  final PencilPrintKind kind;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PencilPrintPainter(context.pencil, kind),
    child: child,
  );
}
