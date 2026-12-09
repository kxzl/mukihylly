import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';
import 'pencil_cache.dart';
import 'pencil_geometry.dart';
import 'pencil_grain.dart';
import 'pencil_line.dart';

typedef _T = PencilTokens;

/// A kit painter that can be pressed: while [press] runs from 0 to 1 its
/// sliver grows by `AppMotion.pressSliverGrow` and, unless [lift] is false
/// (reduced motion), the piece rises by `AppMotion.pressLift`. Only a
/// transform and one flat path change per frame: nothing is recorded.
abstract class PencilPiecePainter extends PencilPainter {
  PencilPiecePainter(this.style, {this.press, this.lift = true})
    : super(repaint: press);

  final PencilStyle style;

  /// 0 at rest, 1 fully lifted. Null for a piece that is never pressed.
  final Animation<double>? press;

  /// False under reduced motion: the sliver jumps, nothing moves.
  final bool lift;

  @override
  Color get sliverColor => style.edge;

  @override
  void paint(Canvas canvas, Size size) {
    final t = press?.value ?? 0;
    if (t == 0) {
      paintPiece(canvas, size, sliver: sliverOffset);
      return;
    }
    paintPiece(
      canvas,
      size,
      sliver: (sliverOffset ?? Offset.zero) + AppMotion.pressSliverGrow * t,
      lift: lift ? AppMotion.pressLift * t : 0,
    );
  }

  @override
  bool shouldRepaint(PencilPainter oldDelegate) =>
      super.shouldRepaint(oldDelegate) ||
      (oldDelegate as PencilPiecePainter).press != press ||
      oldDelegate.lift != lift;

  /// The ink outline in this theme.
  void outline(
    Canvas canvas,
    List<Offset> poly, {
    double width = _T.lineWidth,
    int seed = 1,
    double amp = _T.wobbleSmallMin,
    bool? twoPasses,
    double? alpha,
    bool gaps = true,
  }) => pencilOutline(
    canvas,
    poly,
    style.colors.ink,
    alpha: alpha ?? style.lineAlpha,
    secondAlpha: style.secondPassAlpha,
    width: width,
    seed: seed,
    amp: amp,
    twoPasses: twoPasses,
    gaps: gaps,
  );

  /// The keyboard focus mark: a lavender pencil loop just outside the piece.
  void focusRing(Canvas canvas, List<Offset> poly, int seed) => pencilOutline(
    canvas,
    _grow(poly, 3),
    style.colors.lavender,
    alpha: 1,
    secondAlpha: 0,
    width: 2,
    seed: seed + 300,
    amp: _T.wobbleSmallMin,
    twoPasses: false,
    gaps: false,
  );
}

/// [poly] pushed out from its centre by [d].
List<Offset> _grow(List<Offset> poly, double d) {
  final c = polygonPath(poly).getBounds().center;
  return [
    for (final p in poly)
      () {
        final v = p - c;
        final l = v.distance;
        return l == 0 ? p : p + v / l * d;
      }(),
  ];
}

/// The page: paper and a faint ink grain (no scene behind it).
class PaperPainter extends PencilPiecePainter {
  PaperPainter(super.style);

  @override
  Object get cacheKey => style;

  @override
  Path? draw(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = style.colors.paper);
    PencilGrain.drawGrain(canvas, r, style.colors.ink, style.grainAlpha);
    return null;
  }
}

/// A cut-out card: scissor-cut rounded rectangle, the 88 percent rim around
/// a solid core (text stays on full paper), ink grain and a two-pass outline.
class CardPainter extends PencilPiecePainter {
  CardPainter(
    super.style, {
    this.seed = 1,
    this.radius = _T.cardRadius,
    this.rim = _T.rim,
    this.focused = false,
    super.press,
    super.lift,
  });

  final int seed;
  final double radius;
  final double rim;
  final bool focused;

  @override
  Object get cacheKey => (style, seed, radius, rim, focused);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 4, size.height - 5);
    final poly = scissorRect(rect, radius, seed);
    final fill = polygonPath(poly);
    canvas.drawPath(
      fill,
      Paint()..color = style.colors.card.withValues(alpha: rim),
    );
    if (rim < 1) {
      final core = scissorRect(
        rect.deflate(_T.rimCore),
        math.max(4, radius - 7),
        seed + 4,
        jitter: _T.cutJitterSmall,
      );
      canvas.drawPath(polygonPath(core), Paint()..color = style.colors.card);
    }
    PencilGrain.grainIn(canvas, fill, style.colors.ink, style.grainAlpha);
    outline(
      canvas,
      poly,
      width: _T.frameLineWidth,
      seed: seed,
      amp: seededRange(seed, _T.wobbleFrameMin, _T.wobbleFrameMax),
    );
    if (focused) focusRing(canvas, poly, seed);
    return fill;
  }
}

/// A pill (button, chip): paper cut-out, an optional off-register wash of
/// [accent] with hatching in a band of [band] at the edge only, so the label
/// sits on a calm wash; a pencil outline. One shape, no inner patch.
class PillPainter extends PencilPiecePainter {
  PillPainter(
    super.style, {
    this.accent,
    this.wash = 0,
    this.band = _T.buttonBand,
    this.seed = 1,
    this.focused = false,
    super.press,
    super.lift,
  });

  final Color? accent;
  final double wash;
  final double band;
  final int seed;
  final bool focused;

  @override
  Object get cacheKey => (style, accent, wash, band, seed, focused);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 3.5, size.height - 4);
    final r = rect.height / 2;
    final poly = scissorRect(rect, r, seed, jitter: 0.8);
    final fill = polygonPath(poly);
    final c = style.colors;
    canvas.drawPath(fill, Paint()..color = c.card);
    final a = accent;
    if (a != null) {
      final shift = plateShift(seed);
      final plate = scissorRect(rect.deflate(0.9), r - 0.9, seed + 3);
      canvas.drawPath(
        polygonPath(shiftPolygon(plate, shift)),
        Paint()..color = a.withValues(alpha: wash),
      );
      final ring = PencilRegion([
        scissorRect(rect.deflate(1.6), r - 1.6, seed + 6, jitter: 0.6),
        scissorRect(rect.deflate(band), r - band, seed + 5, jitter: 1.2),
      ]).shifted(shift);
      pencilHatch(
        canvas,
        region: ring,
        color: a,
        alpha: style.hatch(_T.hatchAlpha),
        spacing: 3.0,
        seed: seed + 11,
      );
      PencilGrain.toothIn(canvas, ring.path, c.card, style.knockCoverage);
    } else {
      PencilGrain.grainIn(canvas, fill, c.ink, style.grainAlpha);
    }
    outline(canvas, poly, seed: seed, amp: 0.7);
    if (focused) focusRing(canvas, poly, seed);
    return fill;
  }
}

List<Offset> _star(Offset c, double r, double inner) => [
  for (var i = 0; i < 10; i++)
    c +
        Offset(
              math.cos(-math.pi / 2 + i * math.pi / 5),
              math.sin(-math.pi / 2 + i * math.pi / 5),
            ) *
            (i.isEven ? r : r * inner),
];

/// A round paper disc (sticker and icon buttons): outline only. With [star]
/// it carries the lamp star with its off-register plate (test sheet).
class DiscPainter extends PencilPiecePainter {
  DiscPainter(
    super.style, {
    this.star = false,
    this.seed = 3,
    this.focused = false,
    super.press,
    super.lift,
  });

  final bool star;
  final int seed;
  final bool focused;

  @override
  Object get cacheKey => (style, star, seed, focused);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = Offset((size.width - 1) / 2, (size.height - 1.5) / 2);
    final r = size.shortestSide / 2 - 2.5;
    final poly = scissorOval(Rect.fromCircle(center: c, radius: r), seed);
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = style.colors.card);
    PencilGrain.grainIn(canvas, fill, style.colors.ink, style.grainAlpha);
    outline(canvas, poly, seed: seed, amp: _T.wobbleSmallMin);
    if (star) {
      final pts = shiftPolygon(
        _star(c + const Offset(0, 1), r * 0.62, 0.46),
        plateShift(seed + 2),
      );
      final lamp = style.colors.lamp;
      canvas.drawPath(
        polygonPath(pts),
        Paint()..color = lamp.withValues(alpha: 0.92),
      );
      pencilHatch(
        canvas,
        region: PencilRegion([pts]),
        color: PencilStyle.under(lamp),
        alpha: style.hatch(0.5),
        spacing: 3.0,
        width: 1.2,
        seed: seed + 4,
        minShade: 0.45,
      );
      outline(
        canvas,
        _star(c + const Offset(0, 1), r * 0.62, 0.46),
        width: 1.2,
        seed: seed + 8,
        twoPasses: false,
      );
    }
    if (focused) focusRing(canvas, poly, seed);
    return fill;
  }
}

/// A wooden plank: flat wood, two long low-contrast grain layers, a darker
/// flat front band, two drawn nails and a firm outline. Its sliver is the
/// wood times 0.74.
class PlankPainter extends PencilPiecePainter {
  PlankPainter(super.style, {this.seed = 5});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Color get sliverColor => PencilStyle.under(style.colors.plank);

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 4, size.height - 5);
    final poly = scissorRect(
      rect,
      _T.plankRadius,
      seed,
      jitter: 0.8,
      straightMin: 22,
      straightMax: 60,
    );
    final face = polygonPath(poly);
    canvas.drawPath(face, Paint()..color = c.plank);
    final region = PencilRegion([poly]);
    pencilHatch(
      canvas,
      region: region,
      color: c.plankLine,
      alpha: style.hatch(0.32),
      angle: _T.plankGrainAngle,
      spacing: _T.plankGrainSpacing,
      width: 1.3,
      seed: seed + 1,
      waveAmp: _T.plankGrainAmp,
      maxPieces: 2,
      endShort: 0.3,
      inset: 2,
    );
    pencilHatch(
      canvas,
      region: region,
      color: c.plankEdge,
      alpha: style.hatch(0.3),
      angle: _T.plankGrainAngle - 0.4,
      spacing: 15,
      width: 1.2,
      seed: seed + 2,
      waveAmp: _T.plankGrainAmp,
      waveLen: _T.plankGrainWave + 15,
      maxPieces: 2,
      inset: 3,
    );
    PencilGrain.toothIn(canvas, face, c.plank, style.knockCoverage);
    final top = rect.bottom - _T.plankFront;
    final band = Path.combine(
      PathOperation.intersect,
      face,
      Path()..addRect(
        Rect.fromLTRB(rect.left - 2, top, rect.right + 2, rect.bottom + 4),
      ),
    );
    canvas.drawPath(band, Paint()..color = c.plankEdge);
    pencilHatch(
      canvas,
      region: PencilRegion([densify(band, step: 2)]),
      color: PencilStyle.under(c.plankEdge),
      alpha: style.hatch(0.35),
      angle: _T.plankGrainAngle,
      spacing: 3,
      width: 1.2,
      seed: seed + 3,
      waveAmp: _T.plankGrainAmp,
      waveLen: _T.plankGrainWave - 10,
      maxPieces: 2,
      inset: 2,
    );
    outline(
      canvas,
      poly,
      width: _T.plankLineWidth,
      seed: seed + 6,
      amp: _T.wobbleFrameMax * 0.9,
    );
    handLine(
      canvas,
      Offset(rect.left + 3, top),
      Offset(rect.right - 3, top),
      c.ink,
      alpha: style.lineAlpha * 0.7,
      width: 1.2,
      seed: seed + 8,
      bow: 0.5,
    );
    final nailY = rect.top + (rect.height - _T.plankFront) / 2 + 1;
    for (final nx in [rect.left + 16, rect.right - 16]) {
      final nail = blobPolygon(Offset(nx, nailY), 3, seed + nx.round(), 7);
      canvas.drawPath(polygonPath(nail), Paint()..color = c.plankEdge);
      outline(
        canvas,
        nail,
        width: _T.smallLineWidth,
        seed: seed + 33,
        amp: 0.2,
        twoPasses: false,
        gaps: false,
      );
    }
    return face;
  }
}

/// A paper tag on one string (name tag, punched hole at the top centre) or
/// two (the sign board, holes 22 dp in from each side). Strings run from
/// the top of the box to the hole centres. With [accent] the tag carries a
/// wash and an edge hatch band.
class TagPainter extends PencilPiecePainter {
  TagPainter(
    super.style, {
    this.stringLength = _T.tagString,
    this.twoStrings = false,
    this.seed = 7,
    this.accent,
    this.radius = _T.tagRadius,
  });

  final double stringLength;
  final bool twoStrings;
  final int seed;
  final Color? accent;
  final double radius;

  /// Hole centre below the top of the paper, and its radius.
  static const double holeY = 5.5, holeR = 2.8;

  /// Holes of the sign board: this far in from each side and down.
  static const double signHoleIn = 22, signHoleY = 11;

  /// Paper above the text: the hole and its calm area.
  static double textTop(bool twoStrings) => twoStrings ? 6 : 14.5;

  @override
  Object get cacheKey =>
      (style, stringLength, twoStrings, seed, accent, radius);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final rect = Rect.fromLTWH(
      1.5,
      stringLength,
      size.width - 3.5,
      size.height - stringLength - 3,
    );
    final holes = twoStrings
        ? [
            Offset(rect.left + signHoleIn, rect.top + signHoleY),
            Offset(rect.right - signHoleIn, rect.top + signHoleY),
          ]
        : [Offset(rect.center.dx, rect.top + holeY)];
    for (var i = 0; i < holes.length; i++) {
      handLine(
        canvas,
        Offset(holes[i].dx, 0),
        holes[i],
        c.ink,
        alpha: style.lineAlpha * 0.85,
        width: _T.stringWidth,
        seed: seed + i,
        bow: 0.7,
        amp: 0.3,
      );
    }
    final poly = scissorRect(rect, radius, seed, jitter: 0.7);
    final holePolys = [
      for (var i = 0; i < holes.length; i++)
        blobPolygon(holes[i], holeR, seed + 40 + i, 8),
    ];
    Path withHoles(List<Offset> outer) {
      final p = Path()..fillType = PathFillType.evenOdd;
      p.addPolygon(outer, true);
      for (final h in holePolys) {
        p.addPolygon(h, true);
      }
      return p;
    }

    final fill = withHoles(poly);
    canvas.drawPath(fill, Paint()..color = c.card);
    final a = accent;
    if (a != null) {
      final shift = plateShift(seed);
      final plate = scissorRect(
        rect.deflate(0.9),
        radius - 0.9,
        seed + 3,
        jitter: 0.7,
      );
      canvas.drawPath(
        withHoles(shiftPolygon(plate, shift)),
        Paint()..color = a.withValues(alpha: style.tagWash),
      );
      final ring = PencilRegion([
        scissorRect(rect.deflate(1.6), radius - 1.6, seed + 6, jitter: 0.5),
        scissorRect(
          rect.deflate(_T.tagBand),
          math.max(2, radius - _T.tagBand),
          seed + 5,
          jitter: 0.8,
        ),
      ]).shifted(shift);
      pencilHatch(
        canvas,
        region: ring,
        color: PencilStyle.under(a),
        alpha: style.hatch(0.55),
        spacing: 3.0,
        width: 1.25,
        seed: seed + 7,
      );
      PencilGrain.toothIn(canvas, ring.path, c.card, style.knockCoverage);
    } else {
      PencilGrain.grainIn(canvas, polygonPath(poly), c.ink, style.grainAlpha);
    }
    outline(canvas, poly, seed: seed, amp: _T.wobbleSmallMin);
    for (var i = 0; i < holes.length; i++) {
      outline(
        canvas,
        holePolys[i],
        width: _T.smallLineWidth,
        seed: seed + 41 + i,
        amp: 0.15,
        twoPasses: false,
        gaps: false,
      );
    }
    return fill;
  }
}

/// The "x2" badge: a lamp paper disc, lamp hatch at the edge, outline.
class BadgePainter extends PencilPiecePainter {
  BadgePainter(super.style, {this.seed = 12});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = Offset((size.width - 1) / 2, (size.height - 1.5) / 2);
    final r = size.shortestSide / 2 - 2;
    final lamp = style.colors.lamp;
    final poly = scissorOval(
      Rect.fromCircle(center: c, radius: r),
      seed,
      jitter: 0.5,
    );
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = style.colors.card);
    final shift = plateShift(seed);
    final plate = scissorOval(
      Rect.fromCircle(center: c, radius: r - 0.8),
      seed + 3,
      jitter: 0.5,
    );
    canvas.drawPath(
      polygonPath(shiftPolygon(plate, shift)),
      Paint()..color = lamp.withValues(alpha: style.badgeWash),
    );
    final ring = PencilRegion([
      scissorOval(
        Rect.fromCircle(center: c, radius: r - 1.4),
        seed + 6,
        jitter: 0.4,
      ),
      scissorOval(Rect.fromCircle(center: c, radius: r - 4.6), seed + 5),
    ]).shifted(shift);
    pencilHatch(
      canvas,
      region: ring,
      color: PencilStyle.under(lamp),
      alpha: style.hatch(0.6),
      spacing: 2.8,
      width: 1.25,
      seed: seed + 7,
    );
    PencilGrain.toothIn(
      canvas,
      ring.path,
      style.colors.card,
      style.knockCoverage,
    );
    outline(canvas, poly, seed: seed, amp: 0.4);
    return fill;
  }
}

/// The three placeholder mug shapes.
enum PencilMugShape { straight, belly, taper }

/// The patterns cut from a second paper.
enum PencilMugPattern { plain, band, dots }

/// A placeholder mug as cut coloured paper: handle and body plates with a
/// scissor edge and a sliver of the colour times 0.74, off register against
/// the ink line; hatch on the shade side only; one unfilled highlight on the
/// lit side; tinted tooth specks (never white chips); the mouth as a darker
/// plate. Keyed by shape, colour, pattern, size bucket and theme only.
class MugPainter extends PencilPiecePainter {
  MugPainter(
    super.style, {
    required this.shape,
    required this.color,
    this.pattern = PencilMugPattern.plain,
    required this.patternColor,
  });

  final PencilMugShape shape;
  final Color color;
  final PencilMugPattern pattern;
  final Color patternColor;

  @override
  Object get cacheKey => (style, shape, color, pattern, patternColor);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Path? draw(Canvas canvas, Size size) {
    final (body0, handle0, rim0) = _geometry(shape);
    final bb = body0
        .getBounds()
        .expandToInclude(handle0.getBounds())
        .expandToInclude(rim0);
    final k = math.min(
      (size.width - 6) / bb.width,
      (size.height - 6) / bb.height,
    );
    final m = Matrix4.identity()
      ..translateByDouble(
        size.width / 2 - bb.center.dx * k,
        size.height / 2 - bb.center.dy * k,
        0,
        1,
      )
      ..scaleByDouble(k, k, 1, 1);
    final bodyU = Path.combine(
      PathOperation.union,
      body0,
      Path()..addOval(rim0),
    ).transform(m.storage);
    final sd = color.toARGB32() % 997 + shape.index * 101 + pattern.index * 7;
    final bodyPoly = scissorCut(
      densify(bodyU),
      sd + 2,
      jitter: _T.cutJitterSmall,
    );
    final handlePoly = scissorCut(
      densify(handle0.transform(m.storage)),
      sd + 1,
      jitter: 0.5,
    );
    final shift = plateShift(sd);
    final under = PencilStyle.under(color);
    final tooth = style.toothOn(color);

    final handlePlate = polygonPath(shiftPolygon(handlePoly, shift));
    paintSliver(canvas, handlePlate, _T.sliver, under);
    canvas.drawPath(handlePlate, Paint()..color = color);
    PencilGrain.toothIn(canvas, handlePlate, tooth, style.plateToothCoverage);
    outline(
      canvas,
      handlePoly,
      width: 1.3,
      seed: sd + 11,
      amp: 0.45,
      twoPasses: false,
    );

    final bodyShift = shiftPolygon(bodyPoly, shift);
    final bodyPath = polygonPath(bodyShift);
    paintSliver(canvas, bodyPath, _T.sliver, under);
    canvas.drawPath(bodyPath, Paint()..color = color);
    final bounds = bodyPath.getBounds();

    if (pattern == PencilMugPattern.band) {
      final y0 = bounds.top + bounds.height * 0.40,
          y1 = y0 + bounds.height * 0.16;
      final strip = scissorRect(
        Rect.fromLTRB(bounds.left - 6, y0, bounds.right + 6, y1),
        1.5,
        sd + 20,
        jitter: 0.6,
      );
      final inside = Path.combine(
        PathOperation.intersect,
        bodyPath,
        polygonPath(strip),
      );
      canvas.drawPath(inside, Paint()..color = patternColor);
      for (final (i, y) in [(21, y0), (22, y1)]) {
        handLine(
          canvas,
          Offset(bounds.left + 1, y),
          Offset(bounds.right - 1, y),
          style.colors.ink,
          alpha: style.lineAlpha * 0.5,
          width: 1.0,
          seed: sd + i,
          bow: 0.4,
          amp: 0.3,
        );
      }
    } else if (pattern == PencilMugPattern.dots) {
      final g = PencilRandom(sd + 30);
      final placed = <Offset>[];
      for (var tries = 0; placed.length < 8 && tries < 80; tries++) {
        final p = Offset(
          g.range(bounds.left + 8, bounds.right - 8),
          g.range(bounds.top + bounds.height * 0.3, bounds.bottom - 10),
        );
        const r = 6.0;
        if (![
          p,
          p + const Offset(r, 0),
          p - const Offset(r, 0),
          p + const Offset(0, r),
          p - const Offset(0, r),
        ].every(bodyPath.contains)) {
          continue;
        }
        if (placed.any((q) => (q - p).distance < 15)) continue;
        placed.add(p);
      }
      for (var i = 0; i < placed.length; i++) {
        canvas.drawPath(
          polygonPath(
            blobPolygon(placed[i], g.range(2.8, 3.6), sd + 40 + i, 7),
          ),
          Paint()..color = patternColor,
        );
      }
    }

    final region = PencilRegion([bodyShift]);
    pencilHatch(
      canvas,
      region: region,
      color: under,
      alpha: style.hatch(_T.hatchAlpha),
      seed: sd + 3,
      minShade: _T.hatchShadeFrom,
      shadeBox: bounds,
    );
    pencilHatch(
      canvas,
      region: region,
      color: under,
      alpha: style.hatch(_T.hatchAlpha) / 2,
      angle: _T.crossAngle,
      spacing: 3.4,
      width: 1.2,
      seed: sd + 4,
      minShade: _T.crossShadeFrom,
      shadeBox: bounds,
    );
    PencilGrain.toothIn(canvas, bodyPath, tooth, style.plateToothCoverage);

    final hx =
        bounds.left +
        bounds.width * (shape == PencilMugShape.belly ? 0.2 : 0.17);
    final hy0 = bounds.top + bounds.height * 0.3;
    final hh = bounds.height * _T.highlightHeight;
    canvas.drawPath(
      ribbon(
        [
          for (var i = 0; i <= 12; i++)
            Offset(
              hx + math.sin(i / 12 * math.pi) * -1.2 + i * 0.05,
              hy0 + hh * i / 12,
            ),
        ],
        _T.highlightWidth,
        seed: sd + 5,
        endTaper: 9,
        minF: 0.35,
        pressure: 0.08,
      ),
      Paint()..color = style.highlightOn(color),
    );

    outline(canvas, bodyPoly, seed: sd + 12, amp: 0.55);
    final rs = m.storage;
    final rim = Rect.fromLTRB(
      rim0.left * rs[0] + rs[12],
      rim0.top * rs[5] + rs[13],
      rim0.right * rs[0] + rs[12],
      rim0.bottom * rs[5] + rs[13],
    );
    final mouth = scissorOval(rim.deflate(2.6), sd + 50, jitter: 0.4);
    canvas.drawPath(
      polygonPath(shiftPolygon(mouth, shift)),
      Paint()..color = under,
    );
    outline(
      canvas,
      mouth,
      width: _T.smallLineWidth,
      seed: sd + 51,
      amp: 0.25,
      twoPasses: false,
      gaps: false,
    );
    return null;
  }

  static (Path, Path, Rect) _geometry(PencilMugShape shape) => switch (shape) {
    PencilMugShape.straight => (
      Path()
        ..moveTo(20, 25)
        ..lineTo(64, 25)
        ..lineTo(62, 80)
        ..quadraticBezierTo(61, 90, 52, 90)
        ..lineTo(32, 90)
        ..quadraticBezierTo(23, 90, 22, 80)
        ..close(),
      Path()
        ..moveTo(63, 34)
        ..cubicTo(92, 28, 92, 76, 61, 72)
        ..lineTo(61, 63)
        ..cubicTo(77, 66, 77, 43, 63, 44)
        ..close(),
      const Rect.fromLTRB(20, 19, 64, 31),
    ),
    PencilMugShape.belly => (
      Path()
        ..moveTo(21, 27)
        ..cubicTo(9, 36, 7, 66, 19, 82)
        ..quadraticBezierTo(25, 90, 35, 90)
        ..lineTo(47, 90)
        ..quadraticBezierTo(57, 90, 63, 82)
        ..cubicTo(75, 66, 73, 36, 61, 27)
        ..close(),
      Path()
        ..moveTo(71, 42)
        ..cubicTo(97, 38, 96, 78, 66, 74)
        ..lineTo(65, 65)
        ..cubicTo(81, 68, 82, 50, 70, 52)
        ..close(),
      const Rect.fromLTRB(21, 21, 61, 33),
    ),
    PencilMugShape.taper => (
      Path()
        ..moveTo(14, 27)
        ..lineTo(68, 27)
        ..lineTo(58, 86)
        ..quadraticBezierTo(57, 91, 51, 91)
        ..lineTo(31, 91)
        ..quadraticBezierTo(25, 91, 24, 86)
        ..close(),
      Path()
        ..moveTo(66, 37)
        ..cubicTo(96, 31, 94, 78, 59, 69)
        ..lineTo(60, 61)
        ..cubicTo(77, 65, 80, 43, 65, 45)
        ..close(),
      const Rect.fromLTRB(14, 21, 68, 33),
    ),
  };
}

/// The text field: a paper strip (88 percent rim, solid core), a light
/// outline and a two-pass pencil underline instead of a box.
class FieldPainter extends PencilPiecePainter {
  FieldPainter(super.style, {this.seed = 2, this.focused = false});

  final int seed;
  final bool focused;

  @override
  Object get cacheKey => (style, seed, focused);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 4, size.height - 5);
    final poly = scissorRect(rect, _T.fieldRadius, seed, jitter: 0.8);
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = c.card.withValues(alpha: _T.rim));
    final core = scissorRect(rect.deflate(6), 5, seed + 4, jitter: 0.5);
    canvas.drawPath(polygonPath(core), Paint()..color = c.card);
    PencilGrain.grainIn(canvas, fill, c.ink, style.grainAlpha);
    outline(
      canvas,
      poly,
      width: 1.2,
      seed: seed,
      amp: _T.wobbleFrameMin,
      twoPasses: false,
      alpha: style.lineAlpha * 0.55,
    );
    handLine(
      canvas,
      Offset(rect.left + 8, rect.bottom - 5),
      Offset(rect.right - 8, rect.bottom - 5),
      focused ? c.lavender : c.ink,
      alpha: focused ? 1 : style.lineAlpha,
      secondAlpha: style.secondPassAlpha,
      width: focused ? 2 : 1.5,
      seed: seed + 9,
      bow: 1.2,
      amp: 0.5,
    );
    return fill;
  }
}

/// The nav strip: a torn top edge (the only torn edge in the kit), scissor
/// cut sides and bottom, a lighter paper than a card and a lighter line
/// along the sides and bottom only.
class NavStripPainter extends PencilPiecePainter {
  NavStripPainter(super.style, {this.seed = 4});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final rect = Rect.fromLTWH(1.5, 3, size.width - 4, size.height - 6.5);
    final g = PencilRandom(seed);
    final nz = [
      for (final (i, cell) in [(1, 38.0), (2, 13.0), (3, 5.0), (4, 2.2)])
        PencilNoise(seed + i, math.max(3, (rect.width / cell).round())),
    ];
    const amps = [2.6, 1.6, 1.0, 0.7];
    final poly = <Offset>[
      for (var x = 0.0; x <= rect.width; x += 2.2)
        Offset(
          rect.left + x,
          rect.top +
              [
                for (var i = 0; i < 4; i++)
                  nz[i].at(x / rect.width * nz[i].cells) * amps[i],
              ].reduce((a, b) => a + b),
        ),
    ];
    final bottom = rect.bottom;
    poly.addAll([
      Offset(rect.right + g.range(-0.5, 0.5), rect.top + rect.height * 0.5),
      Offset(rect.right - 1, bottom - 6),
      Offset(rect.right - 5, bottom - 1.2),
    ]);
    for (var x = rect.right - 12; x > rect.left + 12; x -= g.range(14, 26)) {
      poly.add(Offset(x, bottom + g.range(-0.6, 0.6)));
    }
    poly.addAll([
      Offset(rect.left + 5, bottom - 1.2),
      Offset(rect.left + 1, bottom - 6),
      Offset(rect.left + g.range(-0.5, 0.5), rect.top + rect.height * 0.5),
    ]);
    final fill = polygonPath(poly);
    canvas.drawPath(
      fill,
      Paint()..color = c.card.withValues(alpha: style.navRim),
    );
    final core = scissorRect(
      Rect.fromLTRB(
        rect.left + 8,
        rect.top + 8,
        rect.right - 8,
        rect.bottom - 6,
      ),
      6,
      seed + 6,
      jitter: 0.5,
    );
    canvas.drawPath(polygonPath(core), Paint()..color = c.card);
    PencilGrain.grainIn(canvas, fill, c.ink, style.grainAlpha);
    final side = <Offset>[
      Offset(rect.left + 1, rect.top + 4),
      Offset(rect.left, rect.bottom - 6),
      Offset(rect.left + 5, bottom - 1),
      Offset(rect.right - 5, bottom - 1),
      Offset(rect.right, rect.bottom - 6),
      Offset(rect.right - 1, rect.top + 4),
    ];
    final pts = <Offset>[];
    for (var i = 0; i < side.length - 1; i++) {
      final a = side[i], b = side[i + 1];
      final n = math.max(2, ((b - a).distance / _T.resample).ceil());
      for (var k = 0; k < n; k++) {
        pts.add(Offset.lerp(a, b, k / n)!);
      }
    }
    pts.add(side.last);
    final wob = PencilNoise(seed + 9, math.max(3, pts.length ~/ 12));
    canvas.drawPath(
      ribbon(
        [
          for (var i = 0; i < pts.length; i++)
            pts[i] + Offset(wob.at(i / 12) * 0.4, wob.at(i / 12 + 3) * 0.4),
        ],
        1.2,
        seed: seed,
        startTaper: 8,
      ),
      Paint()..color = c.ink.withValues(alpha: style.navLineAlpha),
    );
    return fill;
  }
}

/// The selected nav item: a lavender wash disc, off register, hatched ring.
class NavMarkPainter extends PencilPiecePainter {
  NavMarkPainter(super.style, {this.seed = 8});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  Path? draw(Canvas canvas, Size size) {
    final lav = style.colors.lavender;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 1;
    final shift = plateShift(seed);
    final poly = scissorOval(
      Rect.fromCircle(center: c, radius: r),
      seed,
      jitter: 0.5,
    );
    canvas.drawPath(
      polygonPath(shiftPolygon(poly, shift)),
      Paint()..color = lav.withValues(alpha: style.chipWash),
    );
    pencilHatch(
      canvas,
      region: PencilRegion([
        poly,
        scissorOval(
          Rect.fromCircle(center: c, radius: r - 5),
          seed + 1,
          jitter: 0.5,
        ),
      ]).shifted(shift),
      color: PencilStyle.under(lav),
      alpha: style.hatch(0.5),
      spacing: 3.0,
      width: 1.2,
      seed: seed + 2,
    );
    return null;
  }
}

/// The switch track: a paper pill, hatched in [accent] when [on].
class SwitchTrackPainter extends PencilPiecePainter {
  SwitchTrackPainter(
    super.style, {
    required this.on,
    required this.accent,
    this.seed = 4,
    this.focused = false,
    super.press,
    super.lift,
  });

  final bool on;
  final Color accent;
  final int seed;
  final bool focused;

  @override
  Object get cacheKey => (style, on, accent, seed, focused);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1.5, 2.5, size.width - 3.5, size.height - 5.5);
    final poly = scissorRect(rect, rect.height / 2, seed, jitter: 0.6);
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = style.colors.card);
    if (on) {
      final wash = shiftPolygon(
        scissorRect(
          rect.deflate(0.9),
          rect.height / 2 - 0.9,
          seed + 3,
          jitter: 0.6,
        ),
        plateShift(seed),
      );
      final washPath = polygonPath(wash);
      canvas.drawPath(
        washPath,
        Paint()..color = accent.withValues(alpha: style.switchWash),
      );
      pencilHatch(
        canvas,
        region: PencilRegion([wash]),
        color: PencilStyle.under(accent),
        alpha: style.hatch(0.55),
        spacing: 3.0,
        width: 1.3,
        seed: seed + 2,
        inset: 1.2,
      );
      PencilGrain.toothIn(
        canvas,
        washPath,
        style.colors.card,
        style.knockCoverage * 0.7,
      );
    }
    outline(canvas, poly, seed: seed + 1, amp: _T.wobbleSmallMin);
    if (focused) focusRing(canvas, poly, seed);
    return fill;
  }
}

/// The switch thumb: a paper disc with a small sliver of its own.
class ThumbPainter extends PencilPiecePainter {
  ThumbPainter(super.style, {required this.accent, this.seed = 6});

  final Color accent;
  final int seed;

  @override
  Object get cacheKey => (style, accent, seed);

  @override
  Offset? get sliverOffset => const Offset(0.5, 1);

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = Offset((size.width - 0.5) / 2, (size.height - 1) / 2);
    final r = size.shortestSide / 2 - 2;
    final poly = scissorOval(
      Rect.fromCircle(center: c, radius: r),
      seed,
      jitter: 0.4,
    );
    final fill = polygonPath(poly);
    final base = style.isDark ? style.colors.cream : style.colors.card;
    canvas.drawPath(fill, Paint()..color = Color.lerp(base, accent, 0.15)!);
    outline(
      canvas,
      poly,
      seed: seed + 1,
      amp: 0.3,
      twoPasses: false,
      gaps: false,
    );
    return fill;
  }
}

/// Hand lettering: Patrick Hand laid out once per string, each glyph with a
/// small seeded tilt and rise when [jitter] is on (28 dp and up). Recorded
/// into the cache like any piece.
class HandLetteringPainter extends PencilPainter {
  HandLetteringPainter(
    this.text,
    this.style,
    this.scaler, {
    required this.jitter,
  });

  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final bool jitter;

  @override
  Object get cacheKey => (text, style, scaler, jitter, debugPencilHideText);

  @override
  Color get sliverColor => style.color!;

  /// The size of [text] in [style].
  static Size measure(String text, TextStyle style, TextScaler scaler) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final size = Size(tp.width + 2, tp.height);
    tp.dispose();
    return size;
  }

  @override
  Path? draw(Canvas canvas, Size size) {
    if (debugPencilHideText) return null;
    final r = PencilRandom(text.hashCode);
    var x = 1.0;
    final tilt = PencilTokens.glyphTilt * math.pi / 180;
    for (final rune in text.runes) {
      final tp = TextPainter(
        text: TextSpan(text: String.fromCharCode(rune), style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      canvas.save();
      canvas.translate(
        x + tp.width / 2,
        size.height / 2 + (jitter ? r.signed() * PencilTokens.glyphRise : 0),
      );
      canvas.rotate(jitter ? r.signed() * tilt : 0);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
      x += tp.width;
      tp.dispose();
    }
    return null;
  }
}

/// The pencil tick before a selected chip's label: two strokes, one pass.
class TickPainter extends PencilPiecePainter {
  TickPainter(super.style);

  @override
  Object get cacheKey => style;

  @override
  Path? draw(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ink = style.colors.ink;
    handLine(
      canvas,
      Offset(w * 0.12, h * 0.55),
      Offset(w * 0.4, h * 0.82),
      ink,
      alpha: style.lineAlpha,
      width: 1.6,
      seed: 61,
      bow: 0.3,
      amp: 0.2,
    );
    handLine(
      canvas,
      Offset(w * 0.4, h * 0.82),
      Offset(w * 0.9, h * 0.18),
      ink,
      alpha: style.lineAlpha,
      width: 1.6,
      seed: 62,
      bow: -0.6,
      amp: 0.2,
    );
    return null;
  }
}
