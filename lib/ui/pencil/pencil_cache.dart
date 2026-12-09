import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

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

  /// Paints the sliver at [sliver] (or none) and the piece raised by [lift].
  void paintPiece(Canvas canvas, Size size, {Offset? sliver, double lift = 0}) {
    if (size.isEmpty) return;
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

  @override
  void paint(Canvas canvas, Size size) =>
      paintPiece(canvas, size, sliver: sliverOffset);

  @override
  bool shouldRepaint(PencilPainter oldDelegate) =>
      oldDelegate.runtimeType != runtimeType ||
      oldDelegate.cacheKey != cacheKey;
}

/// Drops every cached picture and grain tint, so edited painters and tokens
/// show after a hot reload. Kit states call it from `reassemble` (debug
/// only); it is cheap to call more than once.
void pencilReassemble() {
  PencilPictureCache.clear();
  PencilGrain.clearTints();
}
