import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/app_theme.dart';
import 'pencil_cache.dart';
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

/// The one paper grain tile, made in code (no binary).
///
/// The tile is generated in an isolate, decoded once, and then tinted once
/// per (kind, colour, amount) into its own image: the draws use a plain
/// image shader, never a colour filter, so nothing renders offscreen per
/// frame. The tints of both themes are made when the tile arrives; a tint
/// the theme does not know (a custom mug colour) is made on first use.
///
/// Start it with [ensure] (the app does, after `runApp`). Until it is ready
/// the kit draws plain paper. [ready] turns true from an idle task, so the
/// one repaint it causes never lands inside a running animation.
abstract final class PencilGrain {
  static ui.Image? _mask;
  static Future<void>? _loading;
  static final Map<Object, (ui.Image, Paint)> _tints = {};

  /// The most tinted tiles kept (256 px each); least recently used out.
  static const int maxTints = 48;

  /// Turns true when the tile is ready. Kit painters repaint on it.
  static final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  /// Makes the tile (pixels in an isolate, one decode). Safe to call often.
  /// Never throws: on failure it logs, the kit keeps plain paper, and a
  /// later call tries again.
  static Future<void> ensure() {
    if (_failed) {
      _failed = false;
      _loading = null;
    }
    return _loading ??= _load();
  }

  static bool _failed = false;

  /// Makes the next load fail once (tests of the failure path).
  @visibleForTesting
  static bool debugFailNextLoad = false;

  static Future<void> _load() async {
    try {
      if (debugFailNextLoad) {
        debugFailNextLoad = false;
        throw StateError('debugFailNextLoad');
      }
      const size = PencilTokens.grainTileSize;
      final px = await compute(makeGrainPixels, (
        size: size,
        seed: PencilTokens.grainSeed,
      ));
      final buffer = await ui.ImmutableBuffer.fromUint8List(px);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: size,
        height: size,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      final codec = await descriptor.instantiateCodec();
      final frame = await codec.getNextFrame();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      _mask = frame.image;
      final done = Completer<void>();
      SchedulerBinding.instance.scheduleTask(() {
        for (final style in [PencilStyle.light, PencilStyle.dark]) {
          warm(style);
        }
        // Pictures recorded without grain are dead now: drop them.
        PencilPictureCache.clear();
        ready.value = true;
        done.complete();
      }, Priority.idle);
      await done.future;
    } catch (e, st) {
      debugPrint('PencilGrain: no grain tile ($e)\n$st');
      _failed = true;
    }
  }

  /// Makes the tints [style]'s pieces use, so no tint is made mid-scroll.
  static void warm(PencilStyle style) {
    if (_mask == null) return;
    final c = style.colors;
    _dust(c.ink, style.grainAlpha);
    _speck(c.card, style.knockCoverage);
    _speck(c.card, style.knockCoverage * PencilTokens.switchToothShare);
    _speck(c.plank, style.knockCoverage);
    for (final m in c.series) {
      _speck(style.toothOn(m), style.plateToothCoverage);
    }
  }

  /// Drops the tile and every tint (tests).
  @visibleForTesting
  static void reset() {
    _mask?.dispose();
    _mask = null;
    _loading = null;
    _failed = false;
    clearTints();
    ready.value = false;
  }

  /// Drops the tinted tiles (hot reload, tests). They are made again.
  static void clearTints() {
    for (final (image, _) in _tints.values) {
      image.dispose();
    }
    _tints.clear();
  }

  /// Number of tinted tiles held (tests).
  @visibleForTesting
  static int get tintCount => _tints.length;

  static final Float64List _scale = Matrix4.diagonal3Values(
    PencilTokens.grainDpPerPixel,
    PencilTokens.grainDpPerPixel,
    1,
  ).storage;

  /// A plain paint with the tile tinted by [matrix], made once per [key].
  static Paint _tinted(Object key, List<double> Function() matrix) {
    final hit = _tints.remove(key);
    if (hit != null) {
      _tints[key] = hit;
      return hit.$2;
    }
    const size = PencilTokens.grainTileSize;
    final mask = _mask!;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImage(
      mask,
      Offset.zero,
      Paint()..colorFilter = ColorFilter.matrix(matrix()),
    );
    final pic = rec.endRecording();
    final image = pic.toImageSync(size, size);
    pic.dispose();
    final paint = Paint()
      ..shader = ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        _scale,
        filterQuality: FilterQuality.low,
      );
    _tints[key] = (image, paint);
    while (_tints.length > maxTints) {
      _tints.remove(_tints.keys.first)!.$1.dispose();
    }
    return paint;
  }

  /// [tint] where the tile's rank is above 1 - [coverage], soft-edged.
  static Paint _speck(Color tint, double coverage) =>
      _tinted(('speck', tint, coverage), () {
        const s = 16.0;
        final bias = -s * (1 - coverage) * 255;
        return <double>[
          0, 0, 0, 0, tint.r * 255, //
          0, 0, 0, 0, tint.g * 255,
          0, 0, 0, 0, tint.b * 255,
          0, 0, 0, s * tint.a, bias * tint.a,
        ];
      });

  /// Dusty ink: [tint] at up to [alpha] (half of it on average).
  static Paint _dust(Color tint, double alpha) => _tinted(
    ('dust', tint, alpha),
    () => <double>[
      0, 0, 0, 0, tint.r * 255, //
      0, 0, 0, 0, tint.g * 255,
      0, 0, 0, 0, tint.b * 255,
      0, 0, 0, alpha, 0,
    ],
  );

  /// Faint ink grain over [rect] (paper or a card).
  static void drawGrain(Canvas canvas, Rect rect, Color ink, double alpha) {
    if (_mask == null) return;
    canvas.drawRect(rect, _dust(ink, alpha));
  }

  /// Ink grain inside [clip] (a hard-edged clip, no anti-aliasing).
  static void grainIn(Canvas canvas, Path clip, Color ink, double alpha) {
    if (_mask == null) return;
    canvas.save();
    canvas.clipPath(clip, doAntiAlias: false);
    canvas.drawRect(clip.getBounds(), _dust(ink, alpha));
    canvas.restore();
  }

  /// Tooth specks of [tint] inside [clip], on [coverage] of the area.
  static void toothIn(Canvas canvas, Path clip, Color tint, double coverage) {
    if (_mask == null) return;
    canvas.save();
    canvas.clipPath(clip, doAntiAlias: false);
    canvas.drawRect(clip.getBounds(), _speck(tint, coverage));
    canvas.restore();
  }
}
