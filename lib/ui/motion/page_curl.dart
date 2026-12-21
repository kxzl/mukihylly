import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';

/// The flat colours of paper in motion: the back of a sheet (cut-out
/// paper), its pencil edge and the flat ink of its shadow
/// at the theme's one shadow alpha (`BookTokens.shadowAlpha`).
@immutable
class PaperInk {
  const PaperInk({
    required this.back,
    required this.edge,
    required this.ink,
    required this.shadow,
  });

  /// The paper's back: the palette's card colour (`#FBF8F1` by day).
  final Color back;

  /// The pencil line on a moving paper edge: the palette's pencil colour.
  final Color edge;

  /// The fixed ink a turning sheet darkens with: the palette's fixed ink.
  final Color ink;

  /// The flat shadow: [ink] at `BookTokens.shadowAlpha`.
  final Color shadow;

  /// The colours of the theme above [context]. A plain `ThemeData` (no
  /// Cottage palette) falls back to its colour scheme.
  static PaperInk of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.extension<AppColors>();
    final ink = colors?.inkFixed ?? theme.colorScheme.onSurface;
    return PaperInk(
      back: colors?.card ?? theme.colorScheme.surface,
      edge: colors?.pencil ?? theme.colorScheme.outline,
      ink: ink,
      shadow: ink.withValues(alpha: BookTokens.shadowAlpha(dark: dark)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PaperInk &&
      other.back == back &&
      other.edge == edge &&
      other.ink == ink &&
      other.shadow == shadow;

  @override
  int get hashCode => Object.hash(back, edge, ink, shadow);
}

/// How the hand holds the turning page: which loose corner it has and how far
/// it lifts it.
@immutable
class CurlGrip {
  const CurlGrip({this.lift = CurlTokens.lift, this.top = false});

  /// How high the held corner arches on its way over, in logical pixels.
  final double lift;

  /// True when the top corner is held, else the bottom one.
  final bool top;

  @override
  bool operator ==(Object other) =>
      other is CurlGrip && other.lift == lift && other.top == top;

  @override
  int get hashCode => Object.hash(lift, top);
}

/// A page turned by [t]: 0 lies flat, 1 is turned away over the spine on the
/// left. The held corner goes from the loose edge (`x = width`) to
/// `x = -width`, on a low arch; the paper folds on the line half way between
/// the corner's place on the page and where the hand has it. The paper never
/// stretches, so it never leaves the spine.
class CurlGeometry {
  CurlGeometry(Size size, double t, [CurlGrip grip = const CurlGrip()]) {
    final w = size.width, h = size.height;
    final cx = w - 2 * w * t.clamp(0.0, 1.0);
    final lift = math.min(
      math.min(grip.lift * math.sin(math.pi * t), CurlTokens.maxLift),
      // Within the sheet's own width of the spine.
      0.9 * math.sqrt(math.max(0, w * w - cx * cx)),
    );
    final corner = Offset(w, grip.top ? 0 : h);
    held = Offset(cx, grip.top ? lift : h - lift);
    final way = corner - held;
    normal = way.distance == 0 ? const Offset(1, 0) : way / way.distance;
    middle = Offset.lerp(corner, held, 0.5)!;
    final page = [Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)];
    keep = _cut(page, (p) => -_along(p));
    lifted = _cut(page, _along);
    back = [for (final p in lifted) p - normal * (2 * _along(p))];
  }

  /// Where the held corner is now.
  late final Offset held;

  /// A point on the fold line, and the direction from it to the lifted side.
  late final Offset middle;
  late final Offset normal;

  /// The part of the page still lying flat; empty once it is all lifted.
  late final List<Offset> keep;

  /// The part that was lifted: here the page below shows.
  late final List<Offset> lifted;

  /// The lifted part folded over the flat one: the paper's back.
  late final List<Offset> back;

  /// Maps the page onto its folded-over back (a mirror in the fold line).
  Matrix4 get mirror {
    final n = normal;
    final k = 2 * (middle.dx * n.dx + middle.dy * n.dy);
    return Matrix4.identity()
      ..setEntry(0, 0, 1 - 2 * n.dx * n.dx)
      ..setEntry(0, 1, -2 * n.dx * n.dy)
      ..setEntry(1, 0, -2 * n.dx * n.dy)
      ..setEntry(1, 1, 1 - 2 * n.dy * n.dy)
      ..setEntry(0, 3, k * n.dx)
      ..setEntry(1, 3, k * n.dy);
  }

  double _along(Offset p) =>
      (p.dx - middle.dx) * normal.dx + (p.dy - middle.dy) * normal.dy;

  /// The part of [poly] where [f] is at least 0 (Sutherland-Hodgman, one
  /// edge).
  static List<Offset> _cut(List<Offset> poly, double Function(Offset) f) {
    final out = <Offset>[];
    for (var i = 0; i < poly.length; i++) {
      final p = poly[i], q = poly[(i + 1) % poly.length];
      final fp = f(p), fq = f(q);
      if (fp >= 0) out.add(p);
      if ((fp >= 0) != (fq >= 0)) out.add(Offset.lerp(p, q, fp / (fp - fq))!);
    }
    return out;
  }
}

/// Turns [child] over the spine as [turn] runs from 0 (flat) to 1 (gone), by
/// a finger or by a clock. While [active] is false it is a plain child.
///
/// One clip and a few flat fills per frame: no layer that blends, no blur,
/// and nothing is built or laid out. While [picture] allows it the page is
/// drawn from one picture, which also shows through its back, faint and
/// mirrored; else the live page is drawn under the clip and its back is plain
/// paper. Touches pass to the child at its resting place, never clipped.
class PageCurl extends StatefulWidget {
  const PageCurl({
    super.key,
    required this.turn,
    required this.grip,
    required this.picture,
    required this.colors,
    this.active = true,
    this.last = false,
    required this.child,
  });

  final Animation<double> turn;
  final ValueListenable<CurlGrip> grip;
  final SnapshotController picture;
  final PaperInk colors;
  final bool active;

  /// True when no page lies below: plain paper shows under the corner.
  final bool last;

  final Widget child;

  @override
  State<PageCurl> createState() => _PageCurlState();
}

class _PageCurlState extends State<PageCurl> {
  late final CurlPainter _painter = CurlPainter(widget);

  @override
  void didUpdateWidget(PageCurl oldWidget) {
    super.didUpdateWidget(oldWidget);
    _painter.curl = widget;
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: widget.picture,
    mode: SnapshotMode.permissive,
    autoresize: true,
    painter: _painter,
    child: widget.child,
  );
}

/// Paints a [PageCurl], from the live page or from its picture.
class CurlPainter extends SnapshotPainter {
  CurlPainter(this._curl) {
    _listen();
  }

  final LayerHandle<ClipPathLayer> _clip = LayerHandle<ClipPathLayer>();

  PageCurl _curl;
  set curl(PageCurl value) {
    final old = _curl;
    _unlisten();
    _curl = value;
    _listen();
    if (old.active != value.active ||
        old.last != value.last ||
        old.colors != value.colors ||
        !identical(old.turn, value.turn) ||
        !identical(old.grip, value.grip)) {
      notifyListeners();
    }
  }

  void _listen() {
    if (!_curl.active) return;
    _curl.turn.addListener(notifyListeners);
    _curl.grip.addListener(notifyListeners);
  }

  void _unlisten() {
    _curl.turn.removeListener(notifyListeners);
    _curl.grip.removeListener(notifyListeners);
  }

  @override
  void dispose() {
    _unlisten();
    _clip.layer = null;
    super.dispose();
  }

  @override
  bool shouldRepaint(CurlPainter oldPainter) => true;

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    final t = _curl.turn.value;
    if (!_curl.active || t <= 0) {
      _clip.layer = null;
      painter(context, offset);
      return;
    }
    if (t >= 1) {
      _clip.layer = null;
      return;
    }
    final g = CurlGeometry(size, t, _curl.grip.value);
    // A hard edge: the pencil edge of the paper's back covers the fold.
    _clip.layer = context.pushClipPath(
      true,
      offset,
      Offset.zero & size,
      Path()..addPolygon(g.keep, true),
      painter,
      clipBehavior: Clip.hardEdge,
      oldLayer: _clip.layer,
    );
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    paintPaper(canvas, size, g, t, _curl.colors, last: _curl.last);
    canvas.restore();
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    _clip.layer = null;
    final t = _curl.turn.value;
    if (t >= 1) return;
    final canvas = context.canvas;
    final from = Offset.zero & sourceSize, to = Offset.zero & size;
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    if (t <= 0) {
      canvas.drawImageRect(image, from, to, paint);
    } else {
      final g = CurlGeometry(size, t, _curl.grip.value);
      canvas.save();
      canvas.clipPath(Path()..addPolygon(g.keep, true), doAntiAlias: false);
      canvas.drawImageRect(image, from, to, paint);
      canvas.restore();
      paintPaper(
        canvas,
        size,
        g,
        t,
        _curl.colors,
        last: _curl.last,
        print: (canvas) => canvas
          ..transform(g.mirror.storage)
          ..drawImageRect(
            image,
            from,
            to,
            // Only the alpha counts for a picture.
            paint
              ..color = _curl.colors.ink.withValues(
                alpha: CurlTokens.showThrough,
              ),
          ),
      );
    }
    canvas.restore();
  }

  /// Paints what a turn adds to the flat part: the shadows, the paper's back
  /// with its faint [print], the bend and the pencil edge.
  static void paintPaper(
    Canvas canvas,
    Size size,
    CurlGeometry g,
    double t,
    PaperInk colors, {
    bool last = false,
    void Function(Canvas canvas)? print,
  }) {
    if (g.lifted.length < 3) return;
    final shadow = Paint()..color = colors.shadow;
    final angle = math.atan2(g.normal.dy, g.normal.dx);
    // A band along the fold line, from [from] to [to] on the lifted side.
    void band(double from, double to, Paint paint) {
      final long = size.longestSide * 2;
      canvas.save();
      canvas.translate(g.middle.dx, g.middle.dy);
      canvas.rotate(angle);
      canvas.drawRect(Rect.fromLTRB(from, -long, to, long), paint);
      canvas.restore();
    }

    // The sheet's shadow on the page below.
    canvas.save();
    canvas.clipPath(Path()..addPolygon(g.lifted, true), doAntiAlias: false);
    if (last) canvas.drawRect(Offset.zero & size, Paint()..color = colors.back);
    band(
      0,
      CurlTokens.shadowBand + CurlTokens.shadowRise * math.sin(math.pi * t),
      shadow,
    );
    canvas.restore();

    // The back's shadow on the part still lying flat.
    final back = Path()..addPolygon(g.back, true);
    canvas.save();
    canvas.clipPath(Path()..addPolygon(g.keep, true), doAntiAlias: false);
    canvas.drawPath(back.shift(CurlTokens.shadowOffset), shadow);
    canvas.restore();

    canvas.drawPath(back, Paint()..color = colors.back);
    canvas.save();
    canvas.clipPath(back, doAntiAlias: false);
    if (print != null) {
      canvas.save();
      print(canvas);
      canvas.restore();
    }
    final bend = Paint()
      ..color = colors.ink.withValues(alpha: CurlTokens.bendAlpha);
    for (final width in CurlTokens.bend) {
      band(-width, 0, bend);
    }
    canvas.restore();
    canvas.drawPath(
      back,
      Paint()
        ..color = colors.edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = CurlTokens.edgeWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }
}
