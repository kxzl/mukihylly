import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'pencil_grain.dart';
import 'pencil_line.dart';

/// One recorded drawing and the silhouette its paper-edge sliver follows.
class PencilRecord {
  PencilRecord(this.picture, this.silhouette);

  final ui.Picture picture;

  /// The outline of the piece in the recorded size, or null when the piece
  /// draws its own sliver (mugs) or has none.
  final Path? silhouette;
}

/// The kit's picture cache: least recently used first out, at most [maxSize]
/// entries. Keys hold what changes a drawing (kind, shape, colour, size
/// bucket, seed, theme), never a mug id, so 500 mugs share a few dozen
/// pictures. An evicted picture is disposed; a layer that still replays it
/// holds its own reference to the recording.
abstract final class PencilPictureCache {
  static final Map<Object, PencilRecord> _m = {};

  /// The most entries kept.
  static int maxSize = PencilTokens.cacheSize;

  /// Counters for tests and the perf notes.
  static int hits = 0, misses = 0;

  static const int _maxSamples = 200;

  /// Recording time in microseconds per painter kind (debug and profile,
  /// the first 200 per kind).
  static final Map<String, List<int>> recordMicros = {};

  /// The record for [key], drawn by [draw] on a miss.
  static PencilRecord get(
    Object key,
    String kind,
    Path? Function(Canvas) draw,
  ) {
    final hit = _m.remove(key);
    if (hit != null) {
      hits++;
      _m[key] = hit;
      return hit;
    }
    misses++;
    final sw = Stopwatch()..start();
    final rec = ui.PictureRecorder();
    final silhouette = draw(Canvas(rec));
    final entry = PencilRecord(rec.endRecording(), silhouette);
    if (!kReleaseMode) {
      final list = recordMicros[kind] ??= [];
      if (list.length < _maxSamples) list.add(sw.elapsedMicroseconds);
    }
    _m[key] = entry;
    while (_m.length > maxSize) {
      final oldest = _m.keys.first;
      _m.remove(oldest)!.picture.dispose();
    }
    return entry;
  }

  /// Number of pictures held.
  static int get length => _m.length;

  /// Empties the cache and the counters (tests).
  static void clear() {
    for (final e in _m.values) {
      e.picture.dispose();
    }
    _m.clear();
    hits = 0;
    misses = 0;
    recordMicros.clear();
  }
}

/// The image tier of the picture cache: a kit piece that moves in 3D (a
/// `StandUp` while it stands up or folds) draws one raster image instead
/// of its recorded picture, because Impeller keeps no raster cache and
/// would draw every hatch stroke again on each frame at the new scale.
/// Rendered once per key (kind, size bucket, pixel ratio, theme: never a
/// mug id) with `toImageSync`, least recently used first out, at most
/// [maxBytes] (`BookTokens.imageCacheBytes`). At rest a piece draws its
/// picture again, sharp at any scale.
abstract final class PencilImageCache {
  static final Map<Object, ui.Image> _m = {};
  static int _bytes = 0;

  /// The byte cap.
  static int maxBytes = BookTokens.imageCacheBytes;

  /// Counters for tests and the perf notes.
  static int hits = 0, misses = 0;

  /// Bytes held now (4 per pixel).
  static int get bytes => _bytes;

  /// Number of images held.
  static int get length => _m.length;

  /// The image of [picture] (recorded at logical [size]) at pixel ratio
  /// [dpr], for [key]. [picture] is only called on a miss.
  static ui.Image get(
    Object key,
    Size size,
    double dpr,
    ui.Picture Function() picture,
  ) {
    final full = (key, size, dpr);
    final hit = _m.remove(full);
    if (hit != null) {
      hits++;
      _m[full] = hit;
      return hit;
    }
    misses++;
    final w = math.max(1, (size.width * dpr).ceil());
    final h = math.max(1, (size.height * dpr).ceil());
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..scale(dpr)
      ..drawPicture(picture());
    final scaled = rec.endRecording();
    final image = scaled.toImageSync(w, h);
    scaled.dispose();
    _m[full] = image;
    _bytes += w * h * 4;
    while (_bytes > maxBytes && _m.length > 1) {
      final oldest = _m.keys.first;
      final gone = _m.remove(oldest)!;
      _bytes -= gone.width * gone.height * 4;
      gone.dispose();
    }
    return image;
  }

  /// Empties the cache and the counters (tests, hot reload).
  static void clear() {
    for (final image in _m.values) {
      image.dispose();
    }
    _m.clear();
    _bytes = 0;
    hits = 0;
    misses = 0;
  }
}

/// Base of every kit painter: draws once per (kind, [cacheKey], size
/// bucket, grain ready) into a cached picture and replays it. Repaints by
/// itself when the grain tile arrives.
///
/// The paper-edge sliver is not in the picture: it is one flat path drawn
/// before it, at [sliverOffset], so a pressed piece can grow its sliver and
/// lift without recording anything new.
abstract class PencilPainter extends CustomPainter {
  PencilPainter({Listenable? repaint})
    : super(
        repaint: repaint == null
            ? PencilGrain.ready
            : Listenable.merge([PencilGrain.ready, repaint]),
      );

  /// Everything that changes the drawing except the size.
  Object get cacheKey;

  /// Sizes are rounded to a multiple of this, so near sizes share a picture.
  double get bucket => 1;

  /// The sliver offset at rest, or null for none.
  Offset? get sliverOffset => null;

  /// The sliver colour.
  Color get sliverColor;

  /// Draws the piece at [size] and returns its silhouette (for the sliver),
  /// or null.
  Path? draw(Canvas canvas, Size size);

  /// The size this painter records at for a box of [s].
  Size bucketed(Size s) => bucket <= 1
      ? s
      : Size(
          math.max(bucket, (s.width / bucket).round() * bucket),
          math.max(bucket, (s.height / bucket).round() * bucket),
        );

  /// The cached record for a box of [size].
  PencilRecord record(Size size) {
    final b = bucketed(size);
    return PencilPictureCache.get(
      (runtimeType, cacheKey, b, PencilGrain.ready.value),
      '$runtimeType',
      (c) => draw(c, b),
    );
  }

  /// The pixel ratio of the image tier while a [PencilImageTier] paints a
  /// moving piece, else null.
  static double? _tierDpr;

  /// Paints the sliver at [sliver] (or none) and the piece raised by [lift].
  /// Inside a moving [PencilImageTier] it draws from the image tier.
  void paintPiece(Canvas canvas, Size size, {Offset? sliver, double lift = 0}) {
    if (size.isEmpty) return;
    final dpr = _tierDpr;
    if (dpr != null) {
      paintImage(canvas, size, dpr, sliver: sliver, lift: lift);
      return;
    }
    final b = bucketed(size);
    final rec = record(size);
    final scaled = b != size;
    canvas.save();
    if (scaled) canvas.scale(size.width / b.width, size.height / b.height);
    final s = rec.silhouette;
    if (s != null && sliver != null) {
      paintSliver(canvas, s, sliver, sliverColor);
    }
    if (lift != 0) canvas.translate(0, -lift);
    canvas.drawPicture(rec.picture);
    canvas.restore();
  }

  /// Paints the piece from the image tier ([PencilImageCache]) at pixel
  /// ratio [dpr], with its sliver as a flat path: for a piece that moves in
  /// 3D. The image is shared by every piece with the same key and size.
  void paintImage(
    Canvas canvas,
    Size size,
    double dpr, {
    Offset? sliver,
    double lift = 0,
  }) {
    if (size.isEmpty) return;
    final b = bucketed(size);
    final rec = record(size);
    canvas.save();
    if (b != size) canvas.scale(size.width / b.width, size.height / b.height);
    final s = rec.silhouette;
    if (s != null && sliver != null) {
      paintSliver(canvas, s, sliver, sliverColor);
    }
    final image = PencilImageCache.get(
      (runtimeType, cacheKey, PencilGrain.ready.value),
      b,
      dpr,
      () => rec.picture,
    );
    if (lift != 0) canvas.translate(0, -lift);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & b,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) =>
      paintPiece(canvas, size, sliver: sliverOffset);

  @override
  bool shouldRepaint(PencilPainter oldDelegate) =>
      oldDelegate.runtimeType != runtimeType ||
      oldDelegate.cacheKey != cacheKey;
}

/// Kit painters under it draw from the image tier ([PencilImageCache]) at
/// [dpr] while [moving]: a `StandUp` puts one around its piece, on, while
/// the piece stands up or folds. Only painting under this box (up to the
/// next repaint boundary) is affected; at rest nothing changes.
class PencilImageTier extends SingleChildRenderObjectWidget {
  const PencilImageTier({
    super.key,
    required this.moving,
    required this.dpr,
    super.child,
  });

  final bool moving;
  final double dpr;

  @override
  RenderPencilImageTier createRenderObject(BuildContext context) =>
      RenderPencilImageTier(moving: moving, dpr: dpr);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderPencilImageTier renderObject,
  ) => renderObject
    ..moving = moving
    ..dpr = dpr;
}

/// The render object of [PencilImageTier].
class RenderPencilImageTier extends RenderProxyBox {
  RenderPencilImageTier({required this._moving, required this._dpr});

  bool _moving;
  set moving(bool value) {
    if (value == _moving) return;
    _moving = value;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double value) {
    if (value == _dpr) return;
    _dpr = value;
    if (_moving) markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_moving) return super.paint(context, offset);
    final outer = PencilPainter._tierDpr;
    PencilPainter._tierDpr = _dpr;
    try {
      super.paint(context, offset);
    } finally {
      PencilPainter._tierDpr = outer;
    }
  }
}

/// Drops every cached picture and grain tint, so edited painters and tokens
/// show after a hot reload. Kit states call it from `reassemble` (debug
/// only); it is cheap to call more than once.
void pencilReassemble() {
  PencilPictureCache.clear();
  PencilImageCache.clear();
  PencilGrain.clearTints();
}
