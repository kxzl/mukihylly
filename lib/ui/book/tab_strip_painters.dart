import 'dart:math' as math;
import 'dart:ui';

import '../../theme/app_theme.dart';
import '../pencil/pencil_geometry.dart';
import '../pencil/pencil_grain.dart';
import '../pencil/pencil_line.dart';
import '../pencil/pencil_painters.dart';

/// The bottom bar's paper strip (owner pick B, 2026-12-19): the top edge is
/// torn (a rough fibre layer under it, no pencil line), the sides and the
/// bottom are scissor cut with a pencil line. A flat paper-edge sliver, a
/// faint grain, no blur. The strip fills the box under [topInset]; the room
/// above it is for the sticker disc that pops out.
///
/// One cached picture per (theme, seed, top inset, size bucket): a tap or a
/// tab change records nothing new.
class TornStripPainter extends PencilPiecePainter {
  TornStripPainter(super.style, {this.seed = 8, this.topInset = 0});

  final int seed;

  /// Room kept free above the strip, in dp.
  final double topInset;

  @override
  Object get cacheKey => (style, seed, topInset);

  @override
  double get bucket => PencilTokens.sizeBucket;

  @override
  Offset? get sliverOffset => PencilTokens.sliver;

  /// The corner cut of the scissored bottom corners.
  static const double bevel = 6;

  /// How far the fibre layer shows above the torn edge, in dp.
  static const double fibreMin = 1.2, fibreMax = 3;

  /// Room the torn edge keeps above the strip's nominal top (jitter plus
  /// fibre).
  static const double tearRoom = 3.5;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    if (style.clear.isPlain) {
      final poly = cutRect(
        Rect.fromLTRB(
          2,
          topInset + tearRoom,
          size.width - 3.5,
          size.height - 3.5,
        ),
        10,
        seed,
      );
      canvas.drawPath(polygonPath(poly), Paint()..color = c.card);
      outline(canvas, poly);
      return polygonPath(poly);
    }
    final l = 2.0, r = size.width - 3.5;
    final top = topInset + tearRoom;
    final bot = size.height - 3.5;
    final rng = PencilRandom(seed);

    // The torn top, right to left: a step of 5 to 9 dp, a little up and
    // down, now and then a bite.
    final tear = <Offset>[Offset(r, top)];
    var x = r;
    while (x > l + 6) {
      x = math.max(l, x - rng.range(5, 9));
      final bite = rng.chance(0.12) ? rng.range(2, 3.5) : 0.0;
      tear.add(Offset(x, top + rng.range(-2.4, 2.4) + bite));
    }
    tear.add(Offset(l, top));

    // The cut sides and bottom, left top to right top, a vertex now and then
    // pushed a little aside like a scissor stroke.
    final cut = <Offset>[Offset(l, top + 4)];
    void run(Offset a, Offset b) {
      final n = math.max(1, ((b - a).distance / rng.range(22, 34)).round());
      for (var i = 1; i < n; i++) {
        final p = Offset.lerp(a, b, i / n)!;
        final d = b - a;
        final k = rng.range(-0.5, 0.5);
        cut.add(
          Offset(p.dx - d.dy / d.distance * k, p.dy + d.dx / d.distance * k),
        );
      }
      cut.add(b);
    }

    run(cut.first, Offset(l, bot - bevel));
    run(cut.last, Offset(l + bevel, bot));
    run(cut.last, Offset(r - bevel, bot));
    run(cut.last, Offset(r, bot - bevel));
    run(cut.last, Offset(r, top + 4));

    final body = polygonPath([...tear, ...cut]);

    // The fibre layer: the same tear, a little higher, lighter paper.
    final fibre = <Offset>[
      for (final p in tear)
        Offset(
          p.dx + rng.range(-0.5, 0.5),
          p.dy - rng.range(fibreMin, fibreMax),
        ),
    ];
    final fibrePaper = style.tearFibre;
    canvas.drawPath(
      polygonPath([...fibre, ...cut]),
      Paint()..color = fibrePaper,
    );
    canvas.drawPath(body, Paint()..color = c.card);
    PencilGrain.grainIn(canvas, body, c.ink, style.grainAlpha);

    // Pencil only on the cut edges.
    _line(canvas, cut, c.ink, seed + 3);
    // White paper on a white page: the torn edge needs its line too.
    if (style.clear.on) _line(canvas, tear, c.ink, seed + 5);
    return body;
  }

  void _line(Canvas canvas, List<Offset> verts, Color color, int s) {
    final dense = <Offset>[];
    for (var i = 0; i + 1 < verts.length; i++) {
      final a = verts[i], b = verts[i + 1];
      final n = math.max(1, ((b - a).distance / PencilTokens.resample).ceil());
      for (var k = 0; k < n; k++) {
        dense.add(Offset.lerp(a, b, k / n)!);
      }
    }
    dense.add(verts.last);
    List<Offset> wobbled(List<Offset> pts, int seed, double amp) {
      final cells = math.max(
        3,
        (polylineLength(pts, closed: false) / 60).round(),
      );
      final noise = PencilNoise(seed, cells);
      return [
        for (var i = 0; i < pts.length; i++)
          () {
            final a = pts[math.max(0, i - 1)],
                b = pts[math.min(pts.length - 1, i + 1)];
            final d = b - a;
            final dist = d.distance == 0 ? 1.0 : d.distance;
            final k = amp * noise.at(i / (pts.length - 1) * cells);
            return Offset(
              pts[i].dx - d.dy / dist * k,
              pts[i].dy + d.dx / dist * k,
            );
          }(),
      ];
    }

    canvas.drawPath(
      ribbon(
        wobbled(dense, s, 0.7),
        PencilTokens.frameLineWidth * style.lineScale,
        seed: s,
        minF: style.clear.on ? .8 : PencilTokens.taperMin,
      ),
      Paint()..color = color.withValues(alpha: style.lineAlpha),
    );
    canvas.drawPath(
      ribbon(
        wobbled(dense.reversed.toList(), s + 91, 0.55),
        PencilTokens.frameLineWidth * PencilTokens.secondPassWidth,
        seed: s + 3,
        startTaper: PencilTokens.taperStart + 2,
        endTaper: PencilTokens.taperEnd + 2,
      ),
      Paint()..color = color.withValues(alpha: style.secondPassAlpha),
    );
  }
}

/// The selected tab's die-cut sticker disc: a tinted paper disc hatched in
/// a ring at its edge, a paper margin of `BookTokens.dieCutMargin` with a
/// pencil line at its outer edge, and a flat cast shadow (no blur). Square
/// box; the disc fills it with 2 dp to spare.
class StickerDiscPainter extends PencilPiecePainter {
  StickerDiscPainter(super.style, {required this.tint, this.seed = 70});

  final PencilTint tint;
  final int seed;

  /// The disc's cast shadow offset.
  static const Offset shadow = Offset(3, 4);

  /// Width of the hatched ring at the edge of the tint.
  static const double band = 6;

  @override
  Object get cacheKey => (style, tint, seed);

  @override
  double get bucket => PencilTokens.sizeBucket;

  @override
  Offset? get sliverOffset => shadow;

  @override
  Color get sliverColor => style.shadowInk;

  Color get _accent => switch (tint) {
    PencilTint.lamp => style.colors.lamp,
    PencilTint.heart => style.colors.heart,
    PencilTint.spruce => style.colors.spruce,
    PencilTint.lavender => style.colors.lavender,
  };

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final centre = Offset((size.width - 1) / 2, (size.height - 1) / 2);
    final outerR = size.shortestSide / 2 - 2;
    final innerR = outerR - BookTokens.dieCutMargin;
    final outer = cutOval(
      Rect.fromCircle(center: centre, radius: outerR),
      seed,
    );
    final inner = cutOval(
      Rect.fromCircle(center: centre, radius: innerR),
      seed + 1,
    );
    final fill = polygonPath(outer);
    canvas.drawPath(
      fill,
      Paint()..color = style.isDark ? Color.lerp(c.card, c.ink, 0.18)! : c.card,
    );
    canvas.drawPath(
      polygonPath(inner),
      Paint()..color = style.clear.isPlain ? c.ink : c.noteFill(tint),
    );
    pencilHatch(
      canvas,
      region: PencilRegion([
        inner,
        cutOval(
          Rect.fromCircle(center: centre, radius: innerR - band),
          seed + 2,
        ),
      ]),
      color: PencilStyle.under(_accent),
      alpha: style.hatch(0.5),
      spacing: 3.0,
      width: 1.3,
      seed: seed + 4,
      minShade: 0.2,
    );
    outline(canvas, outer, seed: seed + 5, amp: PencilTokens.wobbleSmallMin);
    return fill;
  }
}
