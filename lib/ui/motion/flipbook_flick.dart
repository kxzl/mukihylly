import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'page_curl.dart';

/// The flipbook flick (`FlickMotion`), for special moments only: the old
/// page and two loose sheets turn on the spine (the left edge) 70 ms apart,
/// like riffling a flipbook with the thumb, and the new page lies open under
/// them. Wrap a page in it once (`AppRoutes.pageRoute` does); call [play]
/// from inside the page.
///
/// The new page is live from 0 ms and takes every tap at its resting rect:
/// the riffle is painted over it and takes none. A tap during the flick
/// jumps it to its end. The old page is one picture of the page taken just
/// before the change; the loose sheets are cut-out paper with the new page
/// faint on them (`FlickMotion.sheetAlpha`), or ruled pencil lines while the
/// new page's picture is not ready yet. Reduced motion: the old page fades
/// out over 150 ms, nothing moves. Never loops.
class FlipbookFlick extends StatefulWidget {
  const FlipbookFlick({super.key, required this.child});

  final Widget child;

  /// Plays the flick on the page around [context]: on the next frame the
  /// page as it is now is kept as the old page, then [change] runs (the
  /// change the flick shows) and the flick starts. Without a [FlipbookFlick]
  /// above [context], [change] runs at once and nothing moves.
  static void play(BuildContext context, {VoidCallback? change}) {
    final state = context.findAncestorStateOfType<_FlipbookFlickState>();
    if (state == null) {
      change?.call();
      return;
    }
    state._play(change);
  }

  @override
  State<FlipbookFlick> createState() => _FlipbookFlickState();
}

class _FlipbookFlickState extends State<FlipbookFlick>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flick = AnimationController(
    vsync: this,
    duration: FlickMotion.duration,
  )..addStatusListener(_onStatus);
  final GlobalKey _page = GlobalKey();
  ui.Image? _old;
  ui.Image? _new;
  bool _reduced = false;

  /// Counts plays, so a capture waiting for its frame knows when a newer
  /// play took its place.
  int _plays = 0;

  void _play(VoidCallback? change) {
    // A flick during a flick: the running one lands first.
    if (_flick.isAnimating) _flick.value = 1;
    final play = ++_plays;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || play != _plays) {
          change?.call();
          return;
        }
        final old = _capture();
        change?.call();
        if (old == null) return;
        _reduced = AppMotion.of(context).reduced;
        setState(() => _setOld(old));
        _flick.duration = _reduced
            ? FlickMotion.reducedFade
            : FlickMotion.duration;
        _flick.forward(from: 0);
        // The loose sheets show the new page once it has been painted.
        if (!_reduced) {
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (!mounted || play != _plays || !_flick.isAnimating) return;
            final fresh = _capture();
            if (fresh != null) setState(() => _setNew(fresh));
          });
        }
      })
      ..ensureVisualUpdate();
  }

  /// The page as last painted, or null when it cannot be read now (not laid
  /// out, or marked for paint again).
  ui.Image? _capture() {
    final box = _page.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.attached || !box.hasSize) {
      return null;
    }
    if (box.size.isEmpty) return null;
    var dirty = false;
    assert(() {
      dirty = box.debugNeedsPaint;
      return true;
    }());
    if (dirty) return null;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return box.toImageSync(pixelRatio: math.min(dpr, 2));
  }

  void _setOld(ui.Image? image) {
    _old?.dispose();
    _old = image;
  }

  void _setNew(ui.Image? image) {
    _new?.dispose();
    _new = image;
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!mounted) return;
    setState(() {
      _setOld(null);
      _setNew(null);
    });
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_flick.isAnimating) _flick.value = 1;
  }

  @override
  void dispose() {
    _flick.dispose();
    _setOld(null);
    _setNew(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return Listener(
      onPointerDown: _onPointerDown,
      child: CustomPaint(
        foregroundPainter: old == null
            ? null
            : FlickPainter(
                animation: _flick,
                old: old,
                fresh: _new,
                reduced: _reduced,
                colors: PaperInk.of(context),
              ),
        child: RepaintBoundary(key: _page, child: widget.child),
      ),
    );
  }
}

/// Paints the flick at [animation] over the page: the old page's picture
/// and the loose sheets, back to front, each turning on the left edge with
/// perspective and darkening under a flat ink rect. A few draw calls per
/// sheet; no layer that blends, no blur. Reduced: the old picture at the
/// paint alpha of the fade.
class FlickPainter extends CustomPainter {
  FlickPainter({
    required this.animation,
    required this.old,
    required this.fresh,
    required this.reduced,
    required this.colors,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final ui.Image old;

  /// The new page's picture, or null until it is ready.
  final ui.Image? fresh;
  final bool reduced;
  final PaperInk colors;

  /// The turn of sheet [i] (0 the old page, then the loose sheets) at flick
  /// time [ms], 0 flat to 1 edge-on.
  static double turnOf(int i, double ms) {
    final p = (ms - i * FlickMotion.stagger) / FlickMotion.sheet;
    return FlickMotion.curve.transform(p.clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    paintAt(canvas, size, animation.value);
  }

  /// Paints the flick at progress [t] (0 to 1 of the whole flick).
  void paintAt(Canvas canvas, Size size, double t) {
    if (t >= 1) return;
    final page = Offset.zero & size;
    final src = Rect.fromLTWH(
      0,
      0,
      old.width.toDouble(),
      old.height.toDouble(),
    );
    final picture = Paint()..filterQuality = FilterQuality.low;
    if (reduced) {
      canvas.drawImageRect(
        old,
        src,
        page,
        // Only the alpha of an image's paint counts.
        picture..color = colors.ink.withValues(alpha: 1 - t),
      );
      return;
    }
    final ms = t * FlickMotion.total;
    final edge = Paint()
      ..color = colors.edge
      ..strokeWidth = SlideMotion.edgeLine;
    // Back to front: the last loose sheet lies under the others.
    for (var i = FlickMotion.sheets; i >= 0; i--) {
      final p = turnOf(i, ms);
      if (p >= 1) continue;
      canvas.save();
      if (p > 0) {
        final m = Matrix4.identity()
          ..translateByDouble(0, size.height / 2, 0, 1)
          ..setEntry(3, 2, 1 / FlickMotion.perspective)
          ..rotateY(-p * math.pi / 2)
          ..translateByDouble(0, -size.height / 2, 0, 1);
        canvas.transform(m.storage);
      }
      if (i == 0) {
        canvas.drawImageRect(old, src, page, picture);
      } else {
        canvas.drawRect(page, Paint()..color = colors.back);
        final f = fresh;
        if (f != null) {
          canvas.drawImageRect(
            f,
            Rect.fromLTWH(0, 0, f.width.toDouble(), f.height.toDouble()),
            page,
            Paint()
              ..filterQuality = FilterQuality.low
              ..color = colors.ink.withValues(
                alpha: FlickMotion.sheetAlpha[i - 1],
              ),
          );
        } else {
          final rule = Paint()
            ..color = colors.edge.withValues(alpha: FlickMotion.ruleAlpha)
            ..strokeWidth = 1;
          for (
            var y = FlickMotion.ruleGap;
            y < size.height;
            y += FlickMotion.ruleGap
          ) {
            canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
          }
        }
      }
      if (p > 0) {
        canvas.drawRect(
          page,
          Paint()..color = colors.ink.withValues(alpha: FlickMotion.shade * p),
        );
      }
      canvas.drawLine(
        Offset(size.width, 0),
        Offset(size.width, size.height),
        edge,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(FlickPainter oldDelegate) =>
      !identical(oldDelegate.old, old) ||
      !identical(oldDelegate.fresh, fresh) ||
      oldDelegate.reduced != reduced ||
      oldDelegate.colors != colors;
}
