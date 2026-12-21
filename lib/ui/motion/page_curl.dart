// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';

/// The flat colours of paper in motion: the back of a sheet (cut-out
/// paper), its faint hatch, its pencil edge and the flat ink of its shadow
/// at the theme's one shadow alpha (`BookTokens.shadowAlpha`).
@immutable
class PaperInk {
  const PaperInk({
    required this.back,
    required this.hatch,
    required this.edge,
    required this.ink,
    required this.shadow,
  });

  /// The paper's back: the palette's card colour (`#FBF8F1` by day).
  final Color back;

  /// The faint hatch on the back: the palette's paper edge colour.
  final Color hatch;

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
      hatch: colors?.paperEdge ?? theme.colorScheme.outlineVariant,
      edge: colors?.pencil ?? theme.colorScheme.outline,
      ink: ink,
      shadow: ink.withValues(alpha: BookTokens.shadowAlpha(dark: dark)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PaperInk &&
      other.back == back &&
      other.hatch == hatch &&
      other.edge == edge &&
      other.ink == ink &&
      other.shadow == shadow;

  @override
  int get hashCode => Object.hash(back, hatch, edge, ink, shadow);
}

/// Where a page is at curl progress `e` (0 flat, 1 gone): the part still
/// lying flat ([keep]) and the folded-back paper that shows over it
/// ([back]), both as polygons in the page's box. The fold line starts at the
/// bottom right corner (or bottom left when [mirrored]) and moves towards
/// the far top corner along `(1, CurlTokens.slope)`; the lifted part is
/// mirrored over it and shows at most `CurlTokens.roll` of the width.
class CurlGeometry {
  CurlGeometry(Size size, double e, {this.mirrored = false}) {
    final w = size.width, h = size.height;
    final dir = _dir(mirrored);
    final corner = Offset(mirrored ? 0 : w, h);
    final far = Offset(mirrored ? w : 0, 0);
    final roll = w * CurlTokens.roll;
    final reach = _dot(far - corner, dir);
    final m = corner + dir * (e.clamp(0.0, 1.0) * (reach + roll));
    double along(Offset p) => _dot(p - m, dir);
    final page = [Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)];
    keep = _cut(page, along);
    final flap = _cut(page, (p) => -along(p));
    Offset reflect(Offset p) => p - dir * (2 * along(p));
    back = _cut(
      _cut(flap.map(reflect).toList(), (p) => roll - along(p)),
      along,
    );
  }

  /// True when the curl starts at the bottom left corner (a change to a
  /// lower tab).
  final bool mirrored;

  /// The part of the page still lying flat; empty once it is all lifted.
  late final List<Offset> keep;

  /// The folded-back paper; empty at 0 and at 1.
  late final List<Offset> back;

  static Offset _dir(bool mirrored) {
    final d = Offset(mirrored ? 1 : -1, -CurlTokens.slope);
    return d / d.distance;
  }

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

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

/// Curls [child] away from its bottom corner as [animation] runs from 0 to
/// 1 (already eased): the page is clipped to its flat part, and the
/// folded-back paper is painted over it, cut-out paper with a faint hatch
/// and a pencil edge, casting a flat shadow on the page. One clip and a few
/// flat fills per frame: no layer that blends, no blur. While [active] is
/// false (or at 0) it is a plain child with no layer; at 1 nothing is drawn.
/// Touches pass to the child at its resting rect, never clipped.
class PageCurl extends SingleChildRenderObjectWidget {
  const PageCurl({
    super.key,
    required this.animation,
    required this.colors,
    this.active = true,
    this.mirrored = false,
    super.child,
  });

  final Animation<double> animation;
  final PaperInk colors;
  final bool active;

  /// Curl from the bottom left corner instead (see [CurlGeometry]).
  final bool mirrored;

  @override
  RenderPageCurl createRenderObject(BuildContext context) => RenderPageCurl(
    animation: animation,
    colors: colors,
    active: active,
    mirrored: mirrored,
  );

  @override
  void updateRenderObject(BuildContext context, RenderPageCurl renderObject) {
    renderObject
      ..animation = animation
      ..colors = colors
      ..active = active
      ..mirrored = mirrored;
  }
}

/// The render object behind [PageCurl].
class RenderPageCurl extends RenderProxyBox {
  RenderPageCurl({
    required this._animation,
    required this._colors,
    required this._active,
    required this._mirrored,
  });

  final LayerHandle<ClipPathLayer> _clip = LayerHandle<ClipPathLayer>();

  Animation<double> _animation;
  Animation<double> get animation => _animation;
  set animation(Animation<double> value) {
    if (identical(value, _animation)) return;
    if (attached) _animation.removeListener(_onTick);
    _animation = value;
    if (attached) _animation.addListener(_onTick);
    markNeedsPaint();
  }

  PaperInk _colors;
  PaperInk get colors => _colors;
  set colors(PaperInk value) {
    if (value == _colors) return;
    _colors = value;
    markNeedsPaint();
  }

  bool _active;
  bool get active => _active;
  set active(bool value) {
    if (value == _active) return;
    _active = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  bool _mirrored;
  bool get mirrored => _mirrored;
  set mirrored(bool value) {
    if (value == _mirrored) return;
    _mirrored = value;
    markNeedsPaint();
  }

  void _onTick() {
    if (_active) markNeedsPaint();
  }

  /// While it curls the box repaints alone: each tick redraws the clip and
  /// the paper's back, not the page under it.
  @override
  bool get isRepaintBoundary => child != null && _active;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_onTick);
  }

  @override
  void detach() {
    _animation.removeListener(_onTick);
    super.detach();
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    final e = _animation.value;
    if (!_active || e <= 0) {
      _clip.layer = null;
      context.paintChild(c, offset);
      return;
    }
    if (e >= 1) {
      _clip.layer = null;
      return;
    }
    final g = CurlGeometry(size, e, mirrored: _mirrored);
    final keep = Path()..addPolygon(g.keep, true);
    if (g.keep.length >= 3) {
      // A hard edge: the pencil edge of the paper's back covers the fold.
      _clip.layer = context.pushClipPath(
        needsCompositing,
        offset,
        Offset.zero & size,
        keep,
        (context, offset) => context.paintChild(c, offset),
        clipBehavior: Clip.hardEdge,
        oldLayer: _clip.layer,
      );
    } else {
      _clip.layer = null;
    }
    if (g.back.length < 3) return;
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    paintBack(canvas, size, g, keep, _colors);
    canvas.restore();
  }

  /// Paints the folded-back paper of [g] (and its shadow on [keep]).
  static void paintBack(
    Canvas canvas,
    Size size,
    CurlGeometry g,
    Path keep,
    PaperInk colors,
  ) {
    final back = Path()..addPolygon(g.back, true);
    final shift = CurlTokens.shadowOffset;
    canvas.save();
    canvas.clipPath(keep);
    canvas.drawPath(
      back.shift(Offset(g.mirrored ? -shift.dx : shift.dx, shift.dy)),
      Paint()..color = colors.shadow,
    );
    canvas.restore();
    canvas.drawPath(back, Paint()..color = colors.back);
    canvas.save();
    canvas.clipPath(back);
    // Only the strokes that cross the back's bounds.
    final b = back.getBounds();
    final slope = CurlTokens.hatchSlope;
    final hatch = Paint()
      ..color = colors.hatch
      ..strokeWidth = CurlTokens.hatchWidth;
    // A stroke at y0 on the left runs to y0 - slope * width on the right.
    final top = b.top, bottom = b.bottom + slope * size.width;
    for (
      var y = (top / CurlTokens.hatchGap).floorToDouble() * CurlTokens.hatchGap;
      y <= bottom;
      y += CurlTokens.hatchGap
    ) {
      final y0 = y - slope * b.left;
      canvas.drawLine(
        Offset(b.left, y0),
        Offset(b.right, y0 - slope * (b.right - b.left)),
        hatch,
      );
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

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      child?.hitTest(result, position: position) ?? false;
}
