import 'dart:math';
import 'dart:typed_data';

import 'mug_matcher.dart';
import 'rgba_image.dart';

/// Turns a 512x512 style C cut-out into the inputs and the match vector of the
/// recogniser. Every step is the same as `tools/recognition/recog/preprocess.py`
/// (which also tells why); the two must stay equal, the parity test checks it.
/// Plain synchronous code on typed lists: run it in an isolate.
abstract final class MugFeatures {
  static const int size = 512;
  static const int net = 224;
  static const int clsDims = 384;
  static const int histBins = 192;
  static const int dims = clsDims + histBins;
  static const double histWeight = 0.3;

  // The mug mask, derived from the finished cut-out.
  static const int _alphaSolid = 230;
  static const int _erode = 7;
  static const int _paperTol = 6;
  static const List<int> _paper = [233, 225, 207]; // StyleC.paper
  static const int _minMugPx = 50;

  static const List<double> _mean = [0.485, 0.456, 0.406];
  static const List<double> _std = [0.229, 0.224, 0.225];

  /// RGB bytes (`size * size * 3`) of [cutout] over flat white.
  static Uint8List compositeWhite(RgbaImage cutout) {
    _checkSize(cutout);
    final src = cutout.pixels;
    final out = Uint8List(size * size * 3);
    for (var i = 0, j = 0, k = 0; i < size * size; i++, j += 4, k += 3) {
      final a = src[j + 3];
      final w = 255 * (255 - a) + 127;
      out[k] = (src[j] * a + w) ~/ 255;
      out[k + 1] = (src[j + 1] * a + w) ~/ 255;
      out[k + 2] = (src[j + 2] * a + w) ~/ 255;
    }
    return out;
  }

  /// The network input: [rgb] area-resized to 224x224, scaled and normalised,
  /// planes in the order red, green, blue (`3 * 224 * 224` floats).
  static Float32List tensor(Uint8List rgb) {
    final small = areaResize(rgb);
    final plane = net * net;
    final out = Float32List(3 * plane);
    for (var i = 0; i < plane; i++) {
      for (var c = 0; c < 3; c++) {
        out[c * plane + i] = (small[i * 3 + c] / 255 - _mean[c]) / _std[c];
      }
    }
    return out;
  }

  static final ({List<int> first, List<Float64List> weights}) _taps =
      _buildTaps();

  static ({List<int> first, List<Float64List> weights}) _buildTaps() {
    const scale = size / net;
    final first = <int>[];
    final weights = <Float64List>[];
    for (var i = 0; i < net; i++) {
      final start = i * scale;
      final end = start + scale;
      final j0 = start.floor();
      final j1 = min(size, end.ceil());
      final w = Float64List(j1 - j0);
      for (var j = j0; j < j1; j++) {
        w[j - j0] = (min(end, j + 1.0) - max(start, j.toDouble())) / scale;
      }
      first.add(j0);
      weights.add(w);
    }
    return (first: first, weights: weights);
  }

  /// 512x512 RGB to 224x224 RGB by area average (exact box filter with
  /// fractional edges, like OpenCV INTER_AREA), rounded to whole numbers.
  static Uint8List areaResize(Uint8List rgb) {
    // Horizontal pass: size rows, net columns, 3 channels, in doubles.
    final mid = Float64List(size * net * 3);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < net; x++) {
        final j0 = _taps.first[x];
        final w = _taps.weights[x];
        var r = 0.0, g = 0.0, b = 0.0;
        for (var t = 0; t < w.length; t++) {
          final p = (y * size + j0 + t) * 3;
          r += rgb[p] * w[t];
          g += rgb[p + 1] * w[t];
          b += rgb[p + 2] * w[t];
        }
        final o = (y * net + x) * 3;
        mid[o] = r;
        mid[o + 1] = g;
        mid[o + 2] = b;
      }
    }
    final out = Uint8List(net * net * 3);
    for (var y = 0; y < net; y++) {
      final i0 = _taps.first[y];
      final w = _taps.weights[y];
      for (var x = 0; x < net; x++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var t = 0; t < w.length; t++) {
          final p = ((i0 + t) * net + x) * 3;
          r += mid[p] * w[t];
          g += mid[p + 1] * w[t];
          b += mid[p + 2] * w[t];
        }
        final o = (y * net + x) * 3;
        out[o] = (r + 0.5).floor().clamp(0, 255);
        out[o + 1] = (g + 0.5).floor().clamp(0, 255);
        out[o + 2] = (b + 0.5).floor().clamp(0, 255);
      }
    }
    return out;
  }

  /// The mug pixels of a finished cut-out: solid, inside a 7x7 box of solid
  /// pixels (drops the soft edge, the rim and the pencil line), and not the
  /// paper colour. One byte per pixel, 1 for mug. A picture that is nearly all
  /// paper coloured falls back to every solid pixel.
  static Uint8List mugMask(RgbaImage cutout) {
    _checkSize(cutout);
    final px = cutout.pixels;
    final solid = Uint8List(size * size);
    for (var i = 0; i < size * size; i++) {
      if (px[i * 4 + 3] >= _alphaSolid) solid[i] = 1;
    }
    final inner = _boxErode(solid);
    final mask = Uint8List(size * size);
    var count = 0;
    for (var i = 0; i < size * size; i++) {
      if (inner[i] == 0) continue;
      final j = i * 4;
      if (max(
            (px[j] - _paper[0]).abs(),
            max((px[j + 1] - _paper[1]).abs(), (px[j + 2] - _paper[2]).abs()),
          ) >
          _paperTol) {
        mask[i] = 1;
        count++;
      }
    }
    return count < _minMugPx ? solid : mask;
  }

  /// A pixel stays 1 only when its whole 7x7 box is 1. Outside the picture
  /// counts as 0.
  static Uint8List _boxErode(Uint8List m) {
    const r = _erode ~/ 2;
    final rows = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      var run = 0;
      for (var x = 0; x < size; x++) {
        run = m[y * size + x] == 1 ? run + 1 : 0;
        // The window [x - 2r, x] is full: its centre x - r stays.
        if (run >= _erode) rows[y * size + x - r] = 1;
      }
    }
    final out = Uint8List(size * size);
    for (var x = 0; x < size; x++) {
      var run = 0;
      for (var y = 0; y < size; y++) {
        run = rows[y * size + x] == 1 ? run + 1 : 0;
        if (run >= _erode) out[(y - r) * size + x] = 1;
      }
    }
    return out;
  }

  /// The 192-bin colour histogram of the masked pixels of [rgb]: hue 12 x
  /// saturation 4 x value 4, square root of the shares, length 1.
  static Float32List hsvHistogram(Uint8List rgb, Uint8List mask) {
    final counts = Float64List(histBins);
    var total = 0;
    for (var i = 0; i < size * size; i++) {
      if (mask[i] == 0) continue;
      final r = rgb[i * 3].toDouble();
      final g = rgb[i * 3 + 1].toDouble();
      final b = rgb[i * 3 + 2].toDouble();
      final v = max(r, max(g, b));
      final d = v - min(r, min(g, b));
      var h = 0.0;
      if (d != 0) {
        if (v == r) {
          h = 60.0 * (g - b) / d;
        } else if (v == g) {
          h = 120.0 + 60.0 * (b - r) / d;
        } else {
          h = 240.0 + 60.0 * (r - g) / d;
        }
      }
      if (h < 0) h += 360.0;
      final s = v == 0 ? 0.0 : d / v;
      final hb = (h / 30.0).floor() % 12;
      final sb = min((s * 4).floor(), 3);
      final vb = v.toInt() ~/ 64;
      counts[(hb * 4 + sb) * 4 + vb] += 1;
      total++;
    }
    final out = Float64List(histBins);
    var norm = 0.0;
    for (var i = 0; i < histBins; i++) {
      out[i] = sqrt(counts[i] / max(total, 1));
      norm += out[i] * out[i];
    }
    norm = sqrt(norm) + 1e-9;
    final result = Float32List(histBins);
    for (var i = 0; i < histBins; i++) {
      result[i] = out[i] / norm;
    }
    return result;
  }

  /// The match vector: the network's 384 values (length 1), then the colour
  /// histogram times 0.3, the whole of length 1.
  static Float32List combine(Float32List cls, Float32List hist) {
    if (cls.length != clsDims) {
      throw MatcherException(
        'The model gave ${cls.length} values, not $clsDims.',
      );
    }
    final out = Float32List(dims);
    var cn = 0.0;
    for (final x in cls) {
      cn += x * x;
    }
    cn = sqrt(cn) + 1e-12;
    var norm = 0.0;
    for (var i = 0; i < clsDims; i++) {
      out[i] = cls[i] / cn;
    }
    for (var i = 0; i < histBins; i++) {
      out[clsDims + i] = histWeight * hist[i];
    }
    for (final x in out) {
      norm += x * x;
    }
    norm = sqrt(norm) + 1e-12;
    for (var i = 0; i < dims; i++) {
      out[i] = out[i] / norm;
    }
    return out;
  }

  static void _checkSize(RgbaImage image) {
    if (image.width != size || image.height != size) {
      throw MatcherException(
        'The cut-out is ${image.width}x${image.height}, not ${size}x$size.',
      );
    }
  }
}
