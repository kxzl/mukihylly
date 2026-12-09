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
    // The spring back dips under 0; the sliver never shrinks past rest
    // (a night small piece has none, and must not show one top-left).
    paintPiece(
      canvas,
      size,
      sliver:
          (sliverOffset ?? Offset.zero) +
          AppMotion.pressSliverGrow * math.max(0, t),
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

  /// The silhouette of the piece in a box of [size], the shape its flat
  /// cast shadow follows, or null for a piece that has none. It comes from
  /// the same cached drawing as the piece itself.
  Path? silhouetteAt(Size size) {
    final path = record(size).silhouette;
    if (path == null) return null;
    final b = bucketed(size);
    if (b == size) return path;
    return path.transform(
      Matrix4.diagonal3Values(
        size.width / b.width,
        size.height / b.height,
        1,
      ).storage,
    );
  }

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

/// The page: paper and a faint ink grain (no scene behind it). With [wash]
/// below 1 it is the flat paper wash over a scene: the paper at that alpha,
/// one rect, then the grain.
class PaperPainter extends PencilPiecePainter {
  PaperPainter(super.style, {this.wash = 1});

  final double wash;

  @override
  Object get cacheKey => (style, wash);

  /// Two draws: not worth a cached picture per page size (the keyboard
  /// changes the size every frame).
  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  Path? draw(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()..color = style.colors.paper.withValues(alpha: wash),
    );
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
    this.tint,
    super.press,
    super.lift,
  });

  final int seed;
  final double radius;
  final double rim;
  final bool focused;

  /// The paper of a tinted card (`noteFill` of the palette), or null for card
  /// paper.
  final Color? tint;

  @override
  Object get cacheKey => (style, seed, radius, rim, focused, tint);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 4, size.height - 5);
    final poly = scissorRect(rect, radius, seed);
    final fill = polygonPath(poly);
    final paper = tint ?? style.colors.card;
    canvas.drawPath(fill, Paint()..color = paper.withValues(alpha: rim));
    if (rim < 1) {
      final core = scissorRect(
        rect.deflate(_T.rimCore),
        math.max(4, radius - 7),
        seed + 4,
        jitter: _T.cutJitterSmall,
      );
      canvas.drawPath(polygonPath(core), Paint()..color = paper);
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
///
/// The pop-up book states (owner decisions D3 and D4): with [printed] the
/// piece is printed on the page, not cut out: a dashed pencil outline, no
/// fill, no sliver (an unselected chip, a secondary pull-tab). With
/// [standing] it is a tab standing up from the page: its sliver becomes the
/// flat cast shadow ([PencilPopUp.shadowOffset], one fixed ink alpha, never
/// blurred). With [pullTab] the shape is a tab with an arrow tip at its end
/// and the slot it comes out of at its start.
class PillPainter extends PencilPiecePainter {
  PillPainter(
    super.style, {
    this.accent,
    this.wash = 0,
    this.band = _T.buttonBand,
    this.seed = 1,
    this.focused = false,
    this.printed = false,
    this.standing = false,
    this.pullTab = false,
    super.press,
    super.lift,
  });

  final Color? accent;
  final double wash;
  final double band;
  final int seed;
  final bool focused;
  final bool printed;
  final bool standing;
  final bool pullTab;

  @override
  Object get cacheKey =>
      (style, accent, wash, band, seed, focused, printed, standing, pullTab);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => printed
      ? null
      : (standing ? PencilPopUp.shadowOffset : style.smallSliver);

  @override
  Color get sliverColor => standing ? style.shadowInk : super.sliverColor;

  /// The pull-tab outline: a rounded rectangle whose right end is an arrow
  /// tip ([PencilPopUp.arrowDepth] long), starting after the slot.
  static Path arrowTab(Rect r) {
    final depth = math.min(PencilPopUp.arrowDepth, r.width / 3);
    const round = 5.0;
    final tipY = r.center.dy;
    return Path()
      ..moveTo(r.left + round, r.top)
      ..lineTo(r.right - depth, r.top)
      ..lineTo(r.right, tipY)
      ..lineTo(r.right - depth, r.bottom)
      ..lineTo(r.left + round, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - round)
      ..lineTo(r.left, r.top + round)
      ..quadraticBezierTo(r.left, r.top, r.left + round, r.top)
      ..close();
  }

  @override
  Path? draw(Canvas canvas, Size size) {
    final slot = pullTab ? PencilPopUp.slotWidth : 0.0;
    final rect = Rect.fromLTWH(
      1.5 + slot,
      1.5,
      size.width - 3.5 - slot,
      size.height - 4,
    );
    final r = rect.height / 2;
    final base = pullTab ? densify(arrowTab(rect)) : null;
    // The cut of the piece [d] dp inside its edge.
    List<Offset> cut(double d, int s, double jitter) => pullTab
        ? scissorCut(
            d == 0 ? base! : offsetPolygon(base!, -d),
            s,
            jitter: jitter,
          )
        : scissorRect(rect.deflate(d), r - d, s, jitter: jitter);
    final poly = cut(0, seed, 0.8);
    final c = style.colors;
    if (pullTab) _slot(canvas, rect);
    if (printed) {
      _dashed(canvas, poly);
      if (focused) focusRing(canvas, poly, seed);
      return null;
    }
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = c.card);
    final a = accent;
    if (a != null) {
      final shift = plateShift(seed);
      final plate = cut(0.9, seed + 3, _T.cutJitter);
      canvas.drawPath(
        polygonPath(shiftPolygon(plate, shift)),
        Paint()..color = a.withValues(alpha: wash),
      );
      final ring = PencilRegion([
        cut(1.6, seed + 6, 0.6),
        cut(band, seed + 5, 1.2),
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

  /// The slot a pull-tab comes out of: a dark upright slit just before the
  /// tab, and a paler one beside it, where the paper sinks in.
  void _slot(Canvas canvas, Rect tab) {
    final c = style.colors;
    final y0 = tab.top + tab.height * 0.16, y1 = tab.bottom - tab.height * 0.16;
    handLine(
      canvas,
      Offset(tab.left - 4.5, y0),
      Offset(tab.left - 4.5, y1),
      c.ink,
      alpha: style.lineAlpha,
      width: 1.8,
      seed: seed + 21,
      bow: 0.3,
      amp: 0.2,
    );
    handLine(
      canvas,
      Offset(tab.left - 2.2, y0 + 2),
      Offset(tab.left - 2.2, y1 - 2),
      c.ink,
      alpha: style.lineAlpha * 0.35,
      width: 1.2,
      seed: seed + 22,
      bow: 0.2,
      amp: 0.15,
    );
  }

  /// The dashed pencil outline of a printed piece.
  void _dashed(Canvas canvas, List<Offset> poly) => paintDashes(
    canvas,
    poly,
    style.colors.ink,
    alpha: style.lineAlpha * 0.8,
    seed: seed + 40,
  );
}

/// A dashed pencil line along the closed polygon [poly]: dashes of
/// [PencilPopUp.dashLength] with gaps of [PencilPopUp.dashGap], each a short
/// tapered stroke, all in one path (printed pieces: the unselected chip, the
/// secondary pull-tab).
void paintDashes(
  Canvas canvas,
  List<Offset> poly,
  Color color, {
  required double alpha,
  double width = 1.3,
  int seed = 1,
}) {
  final rng = PencilRandom(seed);
  final path = Path();
  final dense = contourPolygons(polygonPath(poly), step: 1.2);
  if (dense.isEmpty) return;
  final pts = dense.first;
  final n = pts.length;
  final total = polylineLength(pts);
  final step = total / n;
  var at = rng.range(0, PencilPopUp.dashGap);
  while (at < total - PencilPopUp.dashLength) {
    final len = PencilPopUp.dashLength * rng.range(0.85, 1.1);
    final i0 = (at / step).floor(), i1 = ((at + len) / step).ceil();
    final line = [for (var i = i0; i <= i1; i++) pts[i % n]];
    if (line.length >= 2) {
      path.addPath(
        ribbon(
          line,
          width,
          seed: seed + i0,
          startTaper: 1.5,
          endTaper: 1.5,
          minF: 0.5,
          pressure: 0.05,
        ),
        Offset.zero,
      );
    }
    at += len + PencilPopUp.dashGap * rng.range(0.8, 1.2);
  }
  canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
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

/// A V-fold step (shelf piece of the pop-up book): a card folded in a V.
/// The top face (a band of [PencilPopUp.stepTop], drawn narrower at the back
/// by [PencilPopUp.stepInset]) leans away; the front lip
/// ([PencilPopUp.stepLip]) faces the reader, a shade darker; a crease line
/// between them, two drawn nails on the lip, the wood grain on the top face.
/// The bottom edge is straight: the step stands on its base hinge. No
/// sliver: its silhouette is the shape of its flat cast shadow.
class StepPainter extends PencilPiecePainter {
  StepPainter(super.style, {this.seed = 5});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    const top = PencilPopUp.stepTop, lip = PencilPopUp.stepLip;
    final left = 1.5, right = size.width - 1.5;
    final bottom = size.height - 1.5;
    final crease = bottom - lip;
    final back = crease - top;
    const inset = PencilPopUp.stepInset;
    final hex = [
      Offset(left + inset, back),
      Offset(right - inset, back),
      Offset(right, crease),
      Offset(right, bottom),
      Offset(left, bottom),
      Offset(left, crease),
    ];
    final poly = scissorCut(
      densify(polygonPath(hex)),
      seed,
      jitter: 0.8,
      straightMin: 22,
      straightMax: 60,
    );
    final whole = polygonPath(poly);
    canvas.drawPath(whole, Paint()..color = c.plankEdge);
    final face = Path.combine(
      PathOperation.intersect,
      whole,
      Path()..addRect(Rect.fromLTRB(left - 2, back - 2, right + 2, crease)),
    );
    canvas.drawPath(face, Paint()..color = c.plank);
    pencilHatch(
      canvas,
      region: PencilRegion([densify(face, step: 2)]),
      color: c.plankLine,
      alpha: style.hatch(0.32),
      angle: _T.plankGrainAngle,
      spacing: 3.2,
      width: 1.2,
      seed: seed + 1,
      waveAmp: _T.plankGrainAmp,
      maxPieces: 2,
      endShort: 0.3,
      inset: 1.5,
    );
    final lipPath = Path.combine(
      PathOperation.difference,
      whole,
      Path()..addRect(Rect.fromLTRB(left - 2, back - 2, right + 2, crease)),
    );
    pencilHatch(
      canvas,
      region: PencilRegion([densify(lipPath, step: 2)]),
      color: PencilStyle.under(c.plankEdge),
      alpha: style.hatch(0.35),
      angle: _T.plankGrainAngle,
      spacing: 3,
      width: 1.2,
      seed: seed + 3,
      waveAmp: _T.plankGrainAmp,
      maxPieces: 2,
      inset: 1.5,
    );
    PencilGrain.toothIn(canvas, whole, c.plank, style.knockCoverage);
    outline(
      canvas,
      poly,
      width: _T.plankLineWidth,
      seed: seed + 6,
      amp: _T.wobbleFrameMax * 0.9,
    );
    handLine(
      canvas,
      Offset(left + 2, crease),
      Offset(right - 2, crease),
      c.ink,
      alpha: style.lineAlpha * 0.7,
      width: 1.2,
      seed: seed + 8,
      bow: 0.5,
    );
    final nailY = crease + lip / 2;
    for (final nx in [left + 14, right - 14]) {
      final nail = blobPolygon(Offset(nx, nailY), 2.6, seed + nx.round(), 7);
      canvas.drawPath(
        polygonPath(nail),
        Paint()..color = PencilStyle.under(c.plankEdge),
      );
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
    return whole;
  }
}

/// A paper tag on one string (name tag, punched hole at the top centre) or
/// two (the sign board, holes 22 dp in from each side). Strings run from
/// the top of the box to the hole centres. With [accent] the tag carries a
/// wash and an edge hatch band. With [hanging] false it is a plain label:
/// no string and no hole, the paper from the top of the box.
class TagPainter extends PencilPiecePainter {
  TagPainter(
    super.style, {
    this.stringLength = _T.tagString,
    this.twoStrings = false,
    this.seed = 7,
    this.accent,
    this.radius = _T.tagRadius,
    this.hanging = true,
  });

  final double stringLength;
  final bool twoStrings;
  final int seed;
  final Color? accent;
  final double radius;
  final bool hanging;

  /// Hole centre below the top of the paper, and its radius.
  static const double holeY = 5.5, holeR = 2.8;

  /// Holes of the sign board: this far in from each side and down.
  static const double signHoleIn = 22, signHoleY = 11;

  /// Paper above the text: the hole and its calm area.
  static double textTop(bool twoStrings) => twoStrings ? 6 : 14.5;

  @override
  Object get cacheKey =>
      (style, stringLength, twoStrings, seed, accent, radius, hanging);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final top = hanging ? stringLength : 1.5;
    final rect = Rect.fromLTWH(
      1.5,
      top,
      size.width - 3.5,
      size.height - top - 3,
    );
    final holes = !hanging
        ? const <Offset>[]
        : twoStrings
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

/// The patterns cut from a second paper: none, one band round the body,
/// scattered dots, or two upright stripes. Neighbours on a plank differ by
/// pattern (owner decision P; `MugPicture.patternOf`).
enum PencilMugPattern { plain, band, dots, stripe }

/// A placeholder mug as cut coloured paper: handle and body plates with a
/// scissor edge and a sliver of the colour times 0.74, off register against
/// the ink line; hatch on the shade side only; one unfilled highlight on the
/// lit side; tinted tooth specks (never white chips); the mouth as a darker
/// plate. Keyed by shape, colour, pattern, size bucket and theme only.
///
/// With [dieCut] the mug is a pop-up piece (owner decision D7): cut out
/// along its outline with a white paper margin of
/// [PencilPopUp.dieCutMargin], a thin pencil line round the margin, and a
/// small tab at the foot with the slot line it stands in. The mug sits on
/// the foot of its box; the margin and the tab fit inside the box. Its
/// silhouette (the margin and the tab) is the shape the cast shadow follows.
class MugPainter extends PencilPiecePainter {
  MugPainter(
    super.style, {
    required this.shape,
    required this.color,
    this.pattern = PencilMugPattern.plain,
    required this.patternColor,
    this.dieCut = false,
  });

  /// True for the die-cut pop-up mug (margin, tab and slot).
  final bool dieCut;

  final PencilMugShape shape;
  final Color color;
  final PencilMugPattern pattern;
  final Color patternColor;

  @override
  Object get cacheKey => (style, shape, color, pattern, patternColor, dieCut);

  @override
  double get bucket => _T.sizeBucket;

  /// The box the mug itself is drawn in: the whole box, or for a die-cut mug
  /// the part above the tab, inside the margin.
  static Rect _artBox(Size size, bool dieCut) {
    if (!dieCut) return Offset.zero & size;
    const m = PencilPopUp.dieCutMargin;
    return Rect.fromLTRB(
      m,
      m,
      size.width - m,
      size.height - PencilPopUp.mugTab - m,
    );
  }

  @override
  Path? draw(Canvas canvas, Size size) {
    final (body0, handle0, rim0) = _geometry(shape);
    final bb = body0
        .getBounds()
        .expandToInclude(handle0.getBounds())
        .expandToInclude(rim0);
    final box = _artBox(size, dieCut);
    final k = math.min(
      (box.width - 6) / bb.width,
      (box.height - 6) / bb.height,
    );
    final m = Matrix4.identity()
      ..translateByDouble(
        box.center.dx - bb.center.dx * k,
        // A die-cut mug stands on the foot of its box.
        dieCut
            ? box.bottom - 1 - bb.bottom * k
            : box.center.dy - bb.center.dy * k,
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

    Path? cutOut;
    if (dieCut) {
      cutOut = _paintDieCut(canvas, size, bodyPoly, handlePoly, sd);
    }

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
    } else if (pattern == PencilMugPattern.stripe) {
      // Two upright strips of the second paper, cut by hand, a little apart
      // from the middle so the highlight stays on plain paper.
      for (final (i, fx) in const [0.46, 0.68].indexed) {
        final x0 = bounds.left + bounds.width * fx;
        final strip = scissorRect(
          Rect.fromLTRB(
            x0,
            bounds.top - 6,
            x0 + bounds.width * 0.11,
            bounds.bottom + 6,
          ),
          1.5,
          sd + 60 + i,
          jitter: 0.6,
        );
        canvas.drawPath(
          Path.combine(PathOperation.intersect, bodyPath, polygonPath(strip)),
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
    return cutOut;
  }

  /// The die-cut margin, its tab and the slot line (under the mug itself).
  /// Returns the silhouette of the whole piece.
  Path _paintDieCut(
    Canvas canvas,
    Size size,
    List<Offset> bodyPoly,
    List<Offset> handlePoly,
    int sd,
  ) {
    final c = style.colors;
    final body = polygonPath(bodyPoly);
    final bounds = body.getBounds();
    final tabW = math.max(14.0, bounds.width * PencilPopUp.mugTabShare);
    final tab = Rect.fromLTRB(
      bounds.center.dx - tabW / 2,
      bounds.bottom - 4,
      bounds.center.dx + tabW / 2,
      size.height - PencilPopUp.dieCutMargin - 1.5,
    );
    final whole = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, body, polygonPath(handlePoly)),
      Path()..addRect(tab),
    );
    final cut = dieCutPath(whole, PencilPopUp.dieCutMargin, sd + 90);
    canvas.drawPath(cut, Paint()..color = c.card);
    PencilGrain.grainIn(canvas, cut, c.ink, style.grainAlpha);
    for (final ring in contourPolygons(cut, step: 1.4)) {
      outline(
        canvas,
        ring,
        width: 1.2,
        seed: sd + 91,
        amp: 0.35,
        twoPasses: false,
        gaps: false,
        alpha: style.lineAlpha * 0.6,
      );
    }
    final slotY = size.height - 1.5;
    handLine(
      canvas,
      Offset(tab.center.dx - tabW * 0.95, slotY),
      Offset(tab.center.dx + tabW * 0.95, slotY),
      c.ink,
      alpha: style.lineAlpha,
      width: 1.6,
      seed: sd + 92,
      bow: 0.3,
      amp: 0.2,
    );
    return cut;
  }

  /// Where the body of a [shape] mug sits in a box of [size] (before the
  /// off-register shift): for drawings that go on a mug, like the sleepy
  /// face of `PencilDoodle.sleepyMug`.
  static Rect bodyBounds(PencilMugShape shape, Size size) {
    final (body0, handle0, rim0) = _geometry(shape);
    final bb = body0
        .getBounds()
        .expandToInclude(handle0.getBounds())
        .expandToInclude(rim0);
    final k = math.min(
      (size.width - 6) / bb.width,
      (size.height - 6) / bb.height,
    );
    final b = body0.getBounds();
    final o = Offset(
      size.width / 2 - bb.center.dx * k,
      size.height / 2 - bb.center.dy * k,
    );
    return Rect.fromLTRB(
      b.left * k + o.dx,
      b.top * k + o.dy,
      b.right * k + o.dx,
      b.bottom * k + o.dy,
    );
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

/// The small white print a photo of a mug sits on until it has a cut-out
/// mask (owner decision D7): white paper with a 3 dp border round the
/// picture, rounded 4, a tab at the foot and the slot line it stands in,
/// like the die-cut mug ([MugPainter.dieCut]). The picture is drawn by the
/// widget in [photoRect]. Its silhouette is the paper and the tab.
class MugPrintPainter extends PencilPiecePainter {
  MugPrintPainter(super.style, {this.seed = 4});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  double get bucket => _T.sizeBucket;

  /// The paper of the print in a box of [size]: everything above the tab.
  static Rect paperRect(Size size) => Rect.fromLTRB(
    1.5,
    1.5,
    size.width - 1.5,
    size.height - PencilPopUp.mugTab - 1.5,
  );

  /// Where the picture goes: the paper less its border.
  static Rect photoRect(Size size) =>
      paperRect(size).deflate(PencilPopUp.dieCutMargin);

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final paper = paperRect(size);
    final poly = scissorRect(paper, 4, seed, jitter: 0.5);
    final tabW = math.max(14.0, paper.width * 0.3);
    final tab = Rect.fromLTRB(
      paper.center.dx - tabW / 2,
      paper.bottom - 4,
      paper.center.dx + tabW / 2,
      size.height - 1.5,
    );
    final whole = Path.combine(
      PathOperation.union,
      polygonPath(poly),
      Path()..addRect(tab),
    );
    canvas.drawPath(whole, Paint()..color = c.card);
    PencilGrain.grainIn(canvas, whole, c.ink, style.grainAlpha);
    for (final ring in contourPolygons(whole, step: 1.4)) {
      outline(
        canvas,
        ring,
        width: 1.2,
        seed: seed + 1,
        amp: 0.35,
        twoPasses: false,
        gaps: false,
        alpha: style.lineAlpha * 0.6,
      );
    }
    handLine(
      canvas,
      Offset(tab.center.dx - tabW * 0.95, size.height - 1.5),
      Offset(tab.center.dx + tabW * 0.95, size.height - 1.5),
      c.ink,
      alpha: style.lineAlpha,
      width: 1.6,
      seed: seed + 2,
      bow: 0.3,
      amp: 0.2,
    );
    return whole;
  }
}

/// The text field: a paper strip (88 percent rim, solid core), a light
/// outline and a two-pass pencil underline instead of a box.
///
/// With [slip] it is the white paper slip of the pop-up book: solid white
/// paper threaded through two slot lines, one at each end
/// ([PencilPopUp.slipSlot] of room each), a small corner radius, the
/// underline kept for the keyboard focus.
class FieldPainter extends PencilPiecePainter {
  FieldPainter(
    super.style, {
    this.seed = 2,
    this.focused = false,
    this.slip = false,
  });

  final int seed;
  final bool focused;
  final bool slip;

  @override
  Object get cacheKey => (style, seed, focused, slip);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    const room = PencilPopUp.slipSlot;
    final rect = slip
        ? Rect.fromLTWH(
            1.5 + room,
            1.5,
            size.width - 4 - 2 * room,
            size.height - 5,
          )
        : Rect.fromLTWH(1.5, 1.5, size.width - 4, size.height - 5);
    final poly = scissorRect(
      rect,
      slip ? 3 : _T.fieldRadius,
      seed,
      jitter: 0.8,
    );
    final fill = polygonPath(poly);
    if (slip) {
      canvas.drawPath(fill, Paint()..color = c.card);
    } else {
      canvas.drawPath(fill, Paint()..color = c.card.withValues(alpha: _T.rim));
      final core = scissorRect(rect.deflate(6), 5, seed + 4, jitter: 0.5);
      canvas.drawPath(polygonPath(core), Paint()..color = c.card);
    }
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
    if (slip) {
      // Two slot lines, one before each end of the slip: a dark slit and a
      // paler one beside it where the paper sinks in.
      final y0 = rect.top + rect.height * 0.2,
          y1 = rect.bottom - rect.height * 0.2;
      for (final (i, x) in [rect.left - 3.5, rect.right + 3.5].indexed) {
        handLine(
          canvas,
          Offset(x, y0),
          Offset(x, y1),
          c.ink,
          alpha: style.lineAlpha,
          width: 1.8,
          seed: seed + 30 + i,
          bow: 0.3,
          amp: 0.2,
        );
        final side = i == 0 ? -2.2 : 2.2;
        handLine(
          canvas,
          Offset(x + side, y0 + 2),
          Offset(x + side, y1 - 2),
          c.ink,
          alpha: style.lineAlpha * 0.35,
          width: 1.2,
          seed: seed + 32 + i,
          bow: 0.2,
          amp: 0.15,
        );
      }
    }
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
/// cut sides and bottom, opaque card paper and a lighter line along the
/// sides and bottom only.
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
    // Opaque paper, rim and core: the list slides under the strip, and a
    // see-through rim showed the rows inside it (round 4).
    canvas.drawPath(fill, Paint()..color = c.card);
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
        style.knockCoverage * PencilTokens.switchToothShare,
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

/// A sticky note: a near-square scissor cut in a note tint ([paper]), the
/// faint grain, a pencil outline and, with [tape], a strip of see-through
/// tape across the top edge. The tape stands [PencilTokens.tapeAbove] above
/// the paper, inside the box.
class NotePainter extends PencilPiecePainter {
  NotePainter(
    super.style, {
    required this.paper,
    this.seed = 15,
    this.tape = true,
  });

  final Color paper;
  final int seed;
  final bool tape;

  /// Where the paper starts below the top of the box.
  static double paperTop(bool tape) => tape ? _T.tapeAbove : 1.5;

  @override
  Object get cacheKey => (style, paper, seed, tape);

  @override
  double get bucket => _T.sizeBucket;

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final top = paperTop(tape);
    final rect = Rect.fromLTWH(1.5, top, size.width - 4, size.height - top - 5);
    final poly = scissorRect(rect, _T.noteRadius, seed, jitter: 0.7);
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = paper);
    PencilGrain.grainIn(canvas, fill, style.colors.ink, style.grainAlpha);
    outline(
      canvas,
      poly,
      width: _T.frameLineWidth,
      seed: seed,
      amp: seededRange(seed, _T.wobbleFrameMin, _T.wobbleFrameMax),
    );
    if (tape) {
      final g = PencilRandom(seed + 70);
      final c = Offset(rect.center.dx + g.range(-6, 6), rect.top + 1);
      final a = g.range(-3.5, 3.5) * math.pi / 180;
      final dx = Offset(math.cos(a), math.sin(a)) * (_T.tapeWidth / 2);
      final dy = Offset(-math.sin(a), math.cos(a)) * (_T.tapeHeight / 2);
      // Straight long sides, torn short ends: a few points across each end.
      final strip = <Offset>[
        c - dx - dy,
        c + dx - dy,
        for (var i = 1; i < 4; i++)
          c + dx * (1 + g.signed() * 0.05) - dy + dy * (2 * i / 4),
        c + dx + dy,
        c - dx + dy,
        for (var i = 3; i > 0; i--)
          c - dx * (1 + g.signed() * 0.05) - dy + dy * (2 * i / 4),
      ];
      canvas.drawPath(
        polygonPath(strip),
        Paint()..color = style.colors.tape.withValues(alpha: _T.tapeAlpha),
      );
    }
    return fill;
  }
}

/// The scissor cut round a photo of [size], seeded by [seed]: shared by the
/// plate's paper, its clip and its outline, so all three line up. Kept for
/// the last 64 sizes.
List<Offset> photoPlatePoly(Size size, int seed) =>
    _photoPolys[(size, seed)] ??= () {
      if (_photoPolys.length >= 64) _photoPolys.clear();
      return scissorRect(
        Rect.fromLTWH(1, 1, size.width - 3, size.height - 4),
        math.min(_T.photoRadius, size.shortestSide / 4),
        seed,
        jitter: 0.8,
      );
    }();

final Map<(Size, int), List<Offset>> _photoPolys = {};

/// Under a photo plate: the flat sliver and the card paper the photo is laid
/// on (it shows round a picture that does not fill the plate). The photo is
/// clipped to the same cut by the widget, with a hard edge, and
/// [PhotoLinePainter] draws the pencil line over it.
class PhotoPlatePainter extends PencilPiecePainter {
  PhotoPlatePainter(super.style, {this.seed = 2});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  Offset? get sliverOffset => _T.sliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final fill = polygonPath(photoPlatePoly(size, seed));
    canvas.drawPath(fill, Paint()..color = style.colors.card);
    return fill;
  }
}

/// The pencil outline over a photo plate (one pass, no lift: the photo
/// edge under it is aliased and the line hides it).
class PhotoLinePainter extends PencilPiecePainter {
  PhotoLinePainter(super.style, {this.seed = 2});

  final int seed;

  @override
  Object get cacheKey => (style, seed);

  @override
  Path? draw(Canvas canvas, Size size) {
    outline(
      canvas,
      photoPlatePoly(size, seed),
      width: _T.lineWidth,
      seed: seed + 4,
      amp: _T.wobbleSmallMax,
      twoPasses: false,
      gaps: false,
    );
    return null;
  }
}

/// The radio mark (art pass, decision F): a paper disc with a pencil ring;
/// [selected] adds the selected-chip look, a lavender wash off register with
/// a hatched edge, and an ink tick.
class RadioMarkPainter extends PencilPiecePainter {
  RadioMarkPainter(super.style, {required this.selected, this.seed = 17});

  final bool selected;
  final int seed;

  @override
  Object get cacheKey => (style, selected, seed);

  @override
  Offset? get sliverOffset => style.smallSliver;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = Offset((size.width - 1) / 2, (size.height - 1.5) / 2);
    final r = size.shortestSide / 2 - 2;
    final poly = scissorOval(Rect.fromCircle(center: c, radius: r), seed);
    final fill = polygonPath(poly);
    canvas.drawPath(fill, Paint()..color = style.colors.card);
    if (selected) {
      final lav = style.colors.lavender;
      final shift = plateShift(seed);
      final plate = scissorOval(
        Rect.fromCircle(center: c, radius: r - 0.8),
        seed + 1,
        jitter: 0.5,
      );
      canvas.drawPath(
        polygonPath(shiftPolygon(plate, shift)),
        Paint()..color = lav.withValues(alpha: style.chipWash),
      );
      final ring = PencilRegion([
        scissorOval(Rect.fromCircle(center: c, radius: r - 1.4), seed + 2),
        scissorOval(Rect.fromCircle(center: c, radius: r - 4.2), seed + 3),
      ]).shifted(shift);
      pencilHatch(
        canvas,
        region: ring,
        color: PencilStyle.under(lav),
        alpha: style.hatch(0.5),
        spacing: 2.8,
        width: 1.2,
        seed: seed + 4,
      );
      PencilGrain.toothIn(
        canvas,
        ring.path,
        style.colors.card,
        style.knockCoverage,
      );
    } else {
      PencilGrain.grainIn(canvas, fill, style.colors.ink, style.grainAlpha);
    }
    outline(canvas, poly, seed: seed, amp: _T.wobbleSmallMin, twoPasses: false);
    if (selected) {
      final ink = style.colors.ink;
      final a = c + Offset(-r * 0.42, r * 0.02);
      final m = c + Offset(-r * 0.1, r * 0.36);
      final b = c + Offset(r * 0.46, -r * 0.38);
      handLine(
        canvas,
        a,
        m,
        ink,
        alpha: style.lineAlpha,
        width: 1.8,
        seed: seed + 5,
        bow: 0.3,
        amp: 0.2,
      );
      handLine(
        canvas,
        m,
        b,
        ink,
        alpha: style.lineAlpha,
        width: 1.8,
        seed: seed + 6,
        bow: -0.6,
        amp: 0.2,
      );
    }
    return fill;
  }
}

/// The doodles of the kit (style guide section 8): steam, stars and the
/// sleepy face, and the eight tiny note doodles, one per settings note
/// (`PencilDoodle.note`).
enum PencilDoodleKind {
  /// Two loose S curls of steam over a mug that was just added.
  steam,

  /// Three small lamp stars round a heart that has just filled.
  stars,

  /// The closed eyes and the "z z" of the sleepy mug on an empty shelf (the
  /// mug itself is a [MugPainter] under it).
  sleepyFace,

  /// A mountain with a snow cap and a sun: the Look note.
  mountain,

  /// A box with a lid: the Backup note.
  box,

  /// A cup on a saucer: the Collection note.
  cup,

  /// A globe with an equator and a meridian: the Language note.
  globe,

  /// An open book: the Catalog note.
  book,

  /// A picture frame on a nail: the Pictures note.
  frame,

  /// A five-petal flower on a stem: the Say thanks note.
  flower,

  /// A sealed letter: the About note.
  letter;

  /// The eight note doodles, in the order of the settings notes.
  static const List<PencilDoodleKind> notes = [
    mountain,
    box,
    cup,
    globe,
    book,
    frame,
    flower,
    letter,
  ];
}

/// A doodle in ink (steam, the sleepy face), in lamp paper (stars), or a
/// note doodle: ink lines with one or two small paper plates. One cached
/// picture per kind, size bucket and theme.
class DoodlePainter extends PencilPiecePainter {
  DoodlePainter(
    super.style, {
    required this.kind,
    this.seed = 23,
    this.mugShape = PencilMugShape.belly,
  });

  final PencilDoodleKind kind;
  final int seed;

  /// The mug the sleepy face goes on.
  final PencilMugShape mugShape;

  @override
  Object get cacheKey => (style, kind, seed, mugShape);

  @override
  double get bucket => _T.sizeBucket;

  /// Where the sleepy mug sits in a doodle of [size]: low on the left, so the
  /// "z z Z" has room above its handle.
  static Rect sleepyMugBox(Size size) => Rect.fromLTWH(
    0,
    size.height * 0.16,
    size.width * 0.8,
    size.height * 0.84,
  );

  /// A free curve along [pts] in ink, tapered at both ends.
  void _curve(
    Canvas canvas,
    List<Offset> pts,
    double width,
    int s,
    double alpha,
  ) => canvas.drawPath(
    ribbon(pts, width, seed: s, startTaper: 4, endTaper: 7, pressure: 0.1),
    Paint()..color = style.colors.ink.withValues(alpha: alpha),
  );

  /// A paper plate of [color] cut along [pts], off register, with a thin
  /// ink outline: the colour of a note doodle.
  void _plate(Canvas canvas, List<Offset> pts, Color color, int s) {
    canvas.drawPath(
      polygonPath(shiftPolygon(pts, plateShift(s))),
      Paint()..color = color.withValues(alpha: 0.92),
    );
    outline(
      canvas,
      pts,
      width: 1.2,
      seed: s + 1,
      amp: 0.2,
      twoPasses: false,
      gaps: false,
    );
  }

  /// A short ink line of a note doodle.
  void _ink(Canvas canvas, Offset a, Offset b, int s) => handLine(
    canvas,
    a,
    b,
    style.colors.ink,
    alpha: style.lineAlpha,
    width: 1.2,
    seed: s,
    bow: 0.2,
    amp: 0.15,
  );

  /// An ellipse round [c] as a polygon of [n] points.
  static List<Offset> _ring(Offset c, double rx, double ry, [int n = 18]) => [
    for (var i = 0; i < n; i++)
      Offset(
        c.dx + rx * math.cos(i / n * math.pi * 2),
        c.dy + ry * math.sin(i / n * math.pi * 2),
      ),
  ];

  /// The note doodle [kind] in a box of [size].
  void _note(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    final c = style.colors;
    final s = seed;
    switch (kind) {
      case PencilDoodleKind.mountain:
        _plate(canvas, _ring(p(0.8, 0.2), w * 0.11, h * 0.11), c.lamp, s);
        _plate(
          canvas,
          [
            p(0.04, 0.88),
            p(0.38, 0.24),
            p(0.56, 0.54),
            p(0.7, 0.38),
            p(0.96, 0.88),
          ],
          c.spruce,
          s + 4,
        );
        _plate(
          canvas,
          [p(0.38, 0.24), p(0.3, 0.4), p(0.38, 0.36), p(0.46, 0.4)],
          c.card,
          s + 8,
        );
      case PencilDoodleKind.box:
        _plate(
          canvas,
          [p(0.14, 0.42), p(0.86, 0.42), p(0.86, 0.88), p(0.14, 0.88)],
          c.lamp,
          s,
        );
        _plate(
          canvas,
          [p(0.08, 0.26), p(0.92, 0.26), p(0.92, 0.42), p(0.08, 0.42)],
          c.lamp,
          s + 4,
        );
        _ink(canvas, p(0.36, 0.6), p(0.64, 0.6), s + 8);
      case PencilDoodleKind.cup:
        _curve(
          canvas,
          [
            for (var i = 0; i <= 10; i++)
              p(
                0.66 + 0.2 * math.cos(-math.pi / 2 + i / 10 * math.pi),
                0.52 + 0.15 * math.sin(-math.pi / 2 + i / 10 * math.pi),
              ),
          ],
          1.4,
          s,
          style.lineAlpha,
        );
        _plate(
          canvas,
          [p(0.12, 0.3), p(0.72, 0.3), p(0.66, 0.8), p(0.18, 0.8)],
          c.cottage,
          s + 4,
        );
        _ink(canvas, p(0.04, 0.9), p(0.84, 0.9), s + 8);
      case PencilDoodleKind.globe:
        final centre = p(0.5, 0.5);
        _plate(canvas, _ring(centre, w * 0.4, h * 0.4, 24), c.spruce, s);
        _ink(canvas, p(0.12, 0.5), p(0.88, 0.5), s + 4);
        final meridian = _ring(centre, w * 0.16, h * 0.4, 16);
        _curve(
          canvas,
          [...meridian, meridian.first],
          1.1,
          s + 6,
          style.lineAlpha,
        );
      case PencilDoodleKind.book:
        _plate(
          canvas,
          [
            p(0.02, 0.3),
            p(0.5, 0.38),
            p(0.98, 0.3),
            p(0.98, 0.88),
            p(0.5, 0.94),
            p(0.02, 0.88),
          ],
          // Cottage, not lavender: the book stands on a lavender note.
          c.cottage,
          s,
        );
        _plate(
          canvas,
          [p(0.08, 0.22), p(0.48, 0.3), p(0.48, 0.86), p(0.08, 0.8)],
          c.card,
          s + 4,
        );
        _plate(
          canvas,
          [p(0.52, 0.3), p(0.92, 0.22), p(0.92, 0.8), p(0.52, 0.86)],
          c.card,
          s + 8,
        );
        for (final (i, y) in const [0.44, 0.58].indexed) {
          _ink(canvas, p(0.16, y), p(0.4, y + 0.04), s + 12 + i);
          _ink(canvas, p(0.6, y + 0.04), p(0.84, y), s + 14 + i);
        }
      case PencilDoodleKind.frame:
        _ink(canvas, p(0.3, 0.2), p(0.5, 0.06), s);
        _ink(canvas, p(0.5, 0.06), p(0.7, 0.2), s + 1);
        _plate(
          canvas,
          [p(0.1, 0.2), p(0.9, 0.2), p(0.9, 0.9), p(0.1, 0.9)],
          c.lamp,
          s + 4,
        );
        _plate(
          canvas,
          [p(0.24, 0.34), p(0.76, 0.34), p(0.76, 0.76), p(0.24, 0.76)],
          c.card,
          s + 8,
        );
        _ink(canvas, p(0.26, 0.7), p(0.44, 0.5), s + 12);
        _ink(canvas, p(0.44, 0.5), p(0.62, 0.7), s + 13);
      case PencilDoodleKind.flower:
        _curve(
          canvas,
          [
            for (var i = 0; i <= 10; i++)
              p(0.5 + math.sin(i / 10 * math.pi) * 0.05, 0.96 - 0.5 * i / 10),
          ],
          1.4,
          s,
          style.lineAlpha,
        );
        _plate(
          canvas,
          [p(0.52, 0.8), p(0.28, 0.66), p(0.52, 0.72)],
          c.spruce,
          s + 2,
        );
        for (var k = 0; k < 5; k++) {
          final a = -math.pi / 2 + k * math.pi * 2 / 5;
          _plate(
            canvas,
            _ring(
              p(0.5 + 0.18 * math.cos(a), 0.34 + 0.18 * math.sin(a)),
              w * 0.12,
              h * 0.12,
              10,
            ),
            c.heart,
            s + 4 + k,
          );
        }
        _plate(
          canvas,
          _ring(p(0.5, 0.34), w * 0.09, h * 0.09, 10),
          c.lamp,
          s + 10,
        );
      case PencilDoodleKind.letter:
        _plate(
          canvas,
          [p(0.06, 0.24), p(0.94, 0.24), p(0.94, 0.82), p(0.06, 0.82)],
          c.card,
          s,
        );
        _ink(canvas, p(0.07, 0.26), p(0.5, 0.56), s + 4);
        _ink(canvas, p(0.5, 0.56), p(0.93, 0.26), s + 5);
        _plate(
          canvas,
          _ring(p(0.5, 0.56), w * 0.08, h * 0.08, 10),
          c.heart,
          s + 8,
        );
      case PencilDoodleKind.steam:
      case PencilDoodleKind.stars:
      case PencilDoodleKind.sleepyFace:
        break;
    }
  }

  @override
  Path? draw(Canvas canvas, Size size) {
    switch (kind) {
      case PencilDoodleKind.mountain:
      case PencilDoodleKind.box:
      case PencilDoodleKind.cup:
      case PencilDoodleKind.globe:
      case PencilDoodleKind.book:
      case PencilDoodleKind.frame:
      case PencilDoodleKind.flower:
      case PencilDoodleKind.letter:
        _note(canvas, size);
      case PencilDoodleKind.steam:
        // From experiment 06's SteamPainter.
        for (var k = 0; k < 2; k++) {
          final x0 = size.width * (0.34 + 0.32 * k);
          final h = size.height * (k == 0 ? 0.95 : 0.78);
          _curve(
            canvas,
            [
              for (var i = 0; i <= 24; i++)
                Offset(
                  x0 +
                      math.sin(i / 24 * math.pi * 2 + k * 1.1) *
                          3.4 *
                          (0.5 + i / 48),
                  size.height - 1 - h * i / 24,
                ),
            ],
            1.5,
            seed + k * 3,
            style.lineAlpha * 0.9,
          );
        }
      case PencilDoodleKind.stars:
        final lamp = style.colors.lamp;
        final h = size.height;
        for (final (i, (fx, fy, fr)) in const [
          (0.18, 0.62, 0.26),
          (0.52, 0.30, 0.20),
          (0.84, 0.64, 0.16),
        ].indexed) {
          final centre = Offset(size.width * fx, h * fy);
          final pts = _star(centre, h * fr, 0.46);
          canvas.drawPath(
            polygonPath(shiftPolygon(pts, plateShift(seed + i))),
            Paint()..color = lamp.withValues(alpha: 0.92),
          );
          outline(
            canvas,
            pts,
            width: 1.2,
            seed: seed + 8 + i,
            twoPasses: false,
            gaps: false,
          );
        }
      case PencilDoodleKind.sleepyFace:
        final box = sleepyMugBox(size);
        final body = MugPainter.bodyBounds(
          mugShape,
          box.size,
        ).shift(box.topLeft);
        final eyeY = body.top + body.height * 0.5;
        final alpha = style.lineAlpha;
        for (final (i, fx) in const [0.32, 0.66].indexed) {
          final cx = body.left + body.width * fx;
          final w = body.width * 0.12;
          _curve(
            canvas,
            [
              for (var t = 0; t <= 8; t++)
                Offset(
                  cx - w + 2 * w * t / 8,
                  eyeY + math.sin(t / 8 * math.pi) * w * 0.55,
                ),
            ],
            1.5,
            seed + i,
            alpha,
          );
        }
        // A small round mouth, half asleep.
        final mouth = blobPolygon(
          Offset(body.left + body.width * 0.5, eyeY + body.height * 0.17),
          body.width * 0.045 + 1,
          seed + 5,
          7,
        );
        outline(
          canvas,
          mouth,
          width: 1.1,
          seed: seed + 6,
          amp: 0.15,
          twoPasses: false,
          gaps: false,
        );
        // "z z Z" rising to the upper right, drawn as zig-zags (no text).
        var x = box.right - 4;
        var y = box.top + box.height * 0.12;
        for (var k = 0; k < 3; k++) {
          final s = 5.0 + k * 2.5;
          if (x + s > size.width - 1 || y - s < 1) break;
          final pts = [
            Offset(x, y - s),
            Offset(x + s, y - s),
            Offset(x, y),
            Offset(x + s, y),
          ];
          for (var j = 0; j < 3; j++) {
            handLine(
              canvas,
              pts[j],
              pts[j + 1],
              style.colors.ink,
              alpha: alpha * 0.85,
              width: 1.2,
              seed: seed + 20 + k * 3 + j,
              bow: 0.2,
              amp: 0.15,
            );
          }
          x += s * 0.9;
          y -= s * 1.25;
        }
    }
    return null;
  }
}
