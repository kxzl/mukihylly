import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';
import 'pencil_geometry.dart';

/// Pixels of the grain tile (experiment 02's paper height field): five
/// octaves of smoothed noise plus short fibres, rank-normalised to an even
/// spread, so a coverage of 10 percent is the top 10 percent of the field.
/// The value is stored as the alpha of white. Pure: run it in an isolate.
Uint8List makeGrainPixels(({int size, int seed}) a) {
  final size = a.size;
  final rng = PencilRandom(a.seed);
  final n = size * size;
  Float32List noise() {
    final f = Float32List(n);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final v = rng.next() + rng.next() + rng.next() + rng.next() - 2;
      f[i] = v;
      sum += v * v;
    }
    final sd = math.sqrt(sum / n);
    for (var i = 0; i < n; i++) {
      f[i] /= sd;
    }
    return f;
  }

  Float32List smooth(Float32List src, double sigma) {
    final r = math.max(1, (sigma * 2.6).ceil());
    final k = Float32List(2 * r + 1);
    var ks = 0.0;
    for (var i = -r; i <= r; i++) {
      k[i + r] = math.exp(-(i * i) / (2 * sigma * sigma));
      ks += k[i + r];
    }
    for (var i = 0; i < k.length; i++) {
      k[i] /= ks;
    }
    final tmp = Float32List(n), out = Float32List(n);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var acc = 0.0;
        for (var i = -r; i <= r; i++) {
          acc += src[y * size + ((x + i) % size + size) % size] * k[i + r];
        }
        tmp[y * size + x] = acc;
      }
    }
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var acc = 0.0;
        for (var i = -r; i <= r; i++) {
          acc += tmp[((y + i) % size + size) % size * size + x] * k[i + r];
        }
        out[y * size + x] = acc;
      }
    }
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += out[i] * out[i];
    }
    final sd = math.sqrt(sum / n);
    for (var i = 0; i < n; i++) {
      out[i] /= sd;
    }
    return out;
  }

  // Weak coarse octaves and fibres: 02's full weights read as marbled paper.
  final h = Float32List(n);
  const weights = [1.0, 1.0, 0.3, 0.06, 0.02];
  const sigmas = [0.7, 1.3, 2.4, 6.0, 16.0];
  for (var o = 0; o < weights.length; o++) {
    final b = smooth(noise(), sigmas[o]);
    for (var i = 0; i < n; i++) {
      h[i] += weights[o] * b[i];
    }
  }
  final fib = Float32List(n);
  for (var f = 0; f < n ~/ 2600 * 2; f++) {
    var x = rng.next() * size, y = rng.next() * size;
    var ang = rng.range(0, math.pi);
    final len = rng.range(10, 38);
    final bend = rng.signed() * 0.5 / 6;
    final val = (rng.chance(0.5) ? -1.0 : 1.0) * rng.range(0.4, 1.0);
    for (var i = 0; i < len; i++) {
      final ix = x.floor() % size, iy = y.floor() % size;
      fib[iy * size + ix] += val;
      x += math.cos(ang);
      y += math.sin(ang);
      ang += bend;
    }
  }
  final fb = smooth(fib, 0.8);
  for (var i = 0; i < n; i++) {
    h[i] += 0.3 * fb[i];
  }
  final order = List<int>.generate(n, (i) => i)
    ..sort((p, q) => h[p].compareTo(h[q]));
  final px = Uint8List(n * 4);
  for (var r = 0; r < n; r++) {
    final a8 = (r * 255 / (n - 1)).round();
    final o = order[r] * 4;
    px[o] = a8;
    px[o + 1] = a8;
    px[o + 2] = a8;
    px[o + 3] = a8;
  }
  return px;
}

/// The one paper grain tile, made in code (no binary) and drawn through a
/// paint-level colour filter on an image shader: no layer, no saveLayer.
///
/// Start it once with [ensure] (the app does at start-up, off the UI thread).
/// Until it is ready the kit draws plain paper; [ready] tells the painters to
/// repaint when it arrives.
abstract final class PencilGrain {
  static ui.Image? _tile;
  static Future<void>? _loading;
  static ui.ImageShader? _shader;
  static final Map<Object, Paint> _paints = {};

  /// Turns true when the tile is ready. Kit painters repaint on it.
  static final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  /// Makes the tile (pixels in an isolate, one decode). Safe to call often.
  static Future<void> ensure() => _loading ??= _load();

  static Future<void> _load() async {
    final px = await compute(makeGrainPixels, (
      size: PencilTokens.grainTileSize,
      seed: PencilTokens.grainSeed,
    ));
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      px,
      PencilTokens.grainTileSize,
      PencilTokens.grainTileSize,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    _tile = await done.future;
    ready.value = true;
  }

  /// Drops the tile (tests).
  @visibleForTesting
  static void reset() {
    _tile = null;
    _loading = null;
    _shader = null;
    _paints.clear();
    ready.value = false;
  }

  static ui.ImageShader get _sh => _shader ??= ui.ImageShader(
    _tile!,
    TileMode.repeated,
    TileMode.repeated,
    Matrix4.diagonal3Values(
      PencilTokens.grainDpPerPixel,
      PencilTokens.grainDpPerPixel,
      1,
    ).storage,
    filterQuality: FilterQuality.low,
  );

  /// Shows [tint] where the tile's rank is above 1 - [coverage], with soft
  /// speck edges.
  static Paint _speckPaint(Color tint, double coverage) =>
      _paints.putIfAbsent(('speck', tint, coverage), () {
        const s = 16.0;
        final bias = -s * (1 - coverage) * 255;
        return Paint()
          ..shader = _sh
          ..colorFilter = ColorFilter.matrix(<double>[
            0, 0, 0, 0, tint.r * 255, //
            0, 0, 0, 0, tint.g * 255,
            0, 0, 0, 0, tint.b * 255,
            0, 0, 0, s * tint.a, bias * tint.a,
          ]);
      });

  /// Dusty ink: [tint] at up to [alpha] (half of it on average).
  static Paint _dustPaint(Color tint, double alpha) =>
      _paints.putIfAbsent(('dust', tint, alpha), () {
        return Paint()
          ..shader = _sh
          ..colorFilter = ColorFilter.matrix(<double>[
            0, 0, 0, 0, tint.r * 255, //
            0, 0, 0, 0, tint.g * 255,
            0, 0, 0, 0, tint.b * 255,
            0, 0, 0, alpha, 0,
          ]);
      });

  /// Faint ink grain over [rect] (paper or a card).
  static void drawGrain(Canvas canvas, Rect rect, Color ink, double alpha) {
    if (_tile == null) return;
    canvas.drawRect(rect, _dustPaint(ink, alpha));
  }

  /// Ink grain inside [clip] (a hard-edged clip, no anti-aliasing).
  static void grainIn(Canvas canvas, Path clip, Color ink, double alpha) {
    if (_tile == null) return;
    canvas.save();
    canvas.clipPath(clip, doAntiAlias: false);
    canvas.drawRect(clip.getBounds(), _dustPaint(ink, alpha));
    canvas.restore();
  }

  /// Tooth specks of [tint] inside [clip], on [coverage] of the area.
  static void toothIn(Canvas canvas, Path clip, Color tint, double coverage) {
    if (_tile == null) return;
    canvas.save();
    canvas.clipPath(clip, doAntiAlias: false);
    canvas.drawRect(clip.getBounds(), _speckPaint(tint, coverage));
    canvas.restore();
  }
}
