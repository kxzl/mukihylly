import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../theme/photo_canvas.dart';
import 'png_encoder.dart';
import 'rgba_image.dart';

/// The picture cannot be turned into a normalized mug photo, for example
/// because nothing in it is opaque. The message is for logs, not for the user.
class NormalizeFailed implements Exception {
  const NormalizeFailed(this.message);

  final String message;

  @override
  String toString() => 'NormalizeFailed: $message';
}

/// The "use the photo as it is" path: [photo] centre-cropped to a square and
/// scaled to the canvas, with no cutout and no shadow. PNG bytes, in a
/// background isolate, so the UI thread never does the pixel work.
Future<Uint8List> squarePhoto(RgbaImage photo) =>
    Isolate.run(() => encodePng(squareToCanvas(photo)));

/// Crops [cutout] to the mug, scales it to fit the canvas inside the margins,
/// centres it, evens out exposure and colour cast, and draws the soft shadow
/// under it. The result is [PhotoCanvas.size] square with a transparent
/// background. Plain synchronous code: run it in an isolate, never in
/// `build`. Throws
/// [NormalizeFailed] if nothing in [cutout] is opaque.
RgbaImage normalizeToCanvas(RgbaImage cutout) {
  final mug = prepareMug(
    cutout,
    longestSide: PhotoCanvas.size - 2 * PhotoCanvas.margin,
  );
  return _compose(mug.pixels, mug.width, mug.height);
}

/// The mug of a cutout, cropped to its box, scaled so its longest side is
/// [longestSide] pixels, with small holes filled, the edge softened
/// and the colour and exposure corrected. Premultiplied float pixels (red,
/// green, blue, alpha, 0 to 1), as the canvas and the paper cut-out bake
/// ([bakeStyleC]) both need them. Throws [NormalizeFailed] if nothing in
/// [cutout] is opaque.
PreparedMug prepareMug(RgbaImage cutout, {required int longestSide}) {
  final box = _mugBox(cutout);
  if (box == null) {
    throw const NormalizeFailed('The picture has no mug in it.');
  }
  final cropW = box.right - box.left;
  final cropH = box.bottom - box.top;
  final scale = longestSide / max(cropW, cropH);
  final mugW = max(1, (cropW * scale).round());
  final mugH = max(1, (cropH * scale).round());

  // The crop is not kept in a variable: it is garbage as soon as it is scaled.
  final mug = _resample(
    _cropPremultiplied(cutout, box),
    cropW,
    cropH,
    mugW,
    mugH,
  );
  _fillSmallHoles(mug, mugW, mugH);
  _softenEdge(mug, mugW, mugH);
  _correctColour(mug);
  return PreparedMug(mug, mugW, mugH);
}

/// A mug ready to be placed: [pixels] are premultiplied floats, 4 per pixel,
/// [width] by [height].
class PreparedMug {
  const PreparedMug(this.pixels, this.width, this.height);

  final Float32List pixels;
  final int width;
  final int height;
}

/// [photo] centre-cropped to a square and scaled to [PhotoCanvas.size], fully
/// opaque. Synchronous: see [squarePhoto].
RgbaImage squareToCanvas(RgbaImage photo, {int size = PhotoCanvas.size}) {
  final side = min(photo.width, photo.height);
  final box = _Box(
    (photo.width - side) ~/ 2,
    (photo.height - side) ~/ 2,
    (photo.width - side) ~/ 2 + side,
    (photo.height - side) ~/ 2 + side,
  );
  final square = _cropPremultiplied(photo, box);
  // A camera photo is opaque. A picture from the gallery may be see-through:
  // it gets a white background.
  for (var i = 0; i < square.length; i += 4) {
    final under = 1 - square[i + 3];
    square[i] += under;
    square[i + 1] += under;
    square[i + 2] += under;
    square[i + 3] = 1;
  }
  final scaled = _resample(square, side, side, size, size);
  final out = Uint8List(size * size * 4);
  for (var i = 0; i < size * size; i++) {
    for (var c = 0; c < 3; c++) {
      out[i * 4 + c] = _byte(scaled[i * 4 + c]);
    }
    out[i * 4 + 3] = 255;
  }
  return RgbaImage(size, size, out);
}

/// [photo], all of it, scaled so its longer side is [longSide] and drawn in the
/// middle of an opaque square of [size] pixels in the colour [paper] (red,
/// green, blue, 0 to 255). Synchronous: run it in an isolate.
RgbaImage onPaper(
  RgbaImage photo, {
  required int size,
  required int longSide,
  required (int, int, int) paper,
}) {
  final scale = longSide / max(photo.width, photo.height);
  final w = max(1, (photo.width * scale).round());
  final h = max(1, (photo.height * scale).round());
  final scaled = _resample(
    _cropPremultiplied(photo, _Box(0, 0, photo.width, photo.height)),
    photo.width,
    photo.height,
    w,
    h,
  );
  final (r, g, b) = paper;
  final out = Uint8List(size * size * 4);
  for (var i = 0; i < out.length; i += 4) {
    out[i] = r;
    out[i + 1] = g;
    out[i + 2] = b;
    out[i + 3] = 255;
  }
  final left = (size - w) ~/ 2;
  final top = (size - h) ~/ 2;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final s = (y * w + x) * 4;
      final d = ((top + y) * size + left + x) * 4;
      final under = 1 - scaled[s + 3];
      for (var c = 0; c < 3; c++) {
        out[d + c] = _byte(scaled[s + c] + out[d + c] / 255 * under);
      }
    }
  }
  return RgbaImage(size, size, out);
}

class _Box {
  const _Box(this.left, this.top, this.right, this.bottom);

  final int left;
  final int top;

  /// Exclusive.
  final int right;

  /// Exclusive.
  final int bottom;
}

/// The bounding box of the pixels that are opaque enough, or null if none is.
_Box? _mugBox(RgbaImage image) {
  final w = image.width;
  final h = image.height;
  final p = image.pixels;
  var left = w, top = h, right = -1, bottom = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (p[(y * w + x) * 4 + 3] > PhotoCanvas.alphaThreshold) {
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        bottom = y;
      }
    }
  }
  if (right < 0) return null;
  return _Box(left, top, right + 1, bottom + 1);
}

/// The pixels of [box] as premultiplied floats (red, green, blue, alpha, 0 to
/// 1), so a transparent pixel's colour never bleeds into the mug when scaling.
Float32List _cropPremultiplied(RgbaImage image, _Box box) {
  final w = box.right - box.left;
  final h = box.bottom - box.top;
  final out = Float32List(w * h * 4);
  final p = image.pixels;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final s = ((box.top + y) * image.width + box.left + x) * 4;
      final d = (y * w + x) * 4;
      final a = p[s + 3] / 255;
      out[d] = p[s] / 255 * a;
      out[d + 1] = p[s + 1] / 255 * a;
      out[d + 2] = p[s + 2] / 255 * a;
      out[d + 3] = a;
    }
  }
  return out;
}

// Scaling.

/// For each output index, the first input index and the weights of the inputs
/// from there: a triangle filter as wide as the scale step, so shrinking
/// averages the pixels it covers (no jagged edges) and enlarging is bilinear.
class _Taps {
  _Taps(int srcLen, int dstLen) {
    final ratio = srcLen / dstLen;
    final spread = max(1.0, ratio);
    for (var i = 0; i < dstLen; i++) {
      final center = (i + 0.5) * ratio;
      final first = max(0, (center - spread).floor());
      final last = min(srcLen - 1, (center + spread).ceil());
      final weights = <double>[];
      var sum = 0.0;
      for (var s = first; s <= last; s++) {
        final w = max(0.0, 1 - ((s + 0.5 - center) / spread).abs());
        weights.add(w);
        sum += w;
      }
      starts.add(first);
      this.weights.add(
        Float32List.fromList([for (final w in weights) sum == 0 ? 0 : w / sum]),
      );
    }
  }

  final List<int> starts = [];
  final List<Float32List> weights = [];
}

Float32List _resample(Float32List src, int sw, int sh, int dw, int dh) {
  if (sw == dw && sh == dh) return Float32List.fromList(src);
  final across = _Taps(sw, dw);
  final wide = Float32List(dw * sh * 4);
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < dw; x++) {
      final first = across.starts[x];
      final weights = across.weights[x];
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      for (var k = 0; k < weights.length; k++) {
        final s = (y * sw + first + k) * 4;
        final w = weights[k];
        r += src[s] * w;
        g += src[s + 1] * w;
        b += src[s + 2] * w;
        a += src[s + 3] * w;
      }
      final d = (y * dw + x) * 4;
      wide[d] = r;
      wide[d + 1] = g;
      wide[d + 2] = b;
      wide[d + 3] = a;
    }
  }
  final down = _Taps(sh, dh);
  final out = Float32List(dw * dh * 4);
  for (var y = 0; y < dh; y++) {
    final first = down.starts[y];
    final weights = down.weights[y];
    for (var x = 0; x < dw; x++) {
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      for (var k = 0; k < weights.length; k++) {
        final s = ((first + k) * dw + x) * 4;
        final w = weights[k];
        r += wide[s] * w;
        g += wide[s + 1] * w;
        b += wide[s + 2] * w;
        a += wide[s + 3] * w;
      }
      final d = (y * dw + x) * 4;
      out[d] = r;
      out[d + 1] = g;
      out[d + 2] = b;
      out[d + 3] = a;
    }
  }
  return out;
}

// Mask clean-up.

/// Fills holes in the mug that are small (glare the cutout missed), with the
/// colour of their surroundings. A hole is a see-through area that does not
/// reach the edge of the picture; the gap in the handle is bigger than the
/// limit, so it stays open.
void _fillSmallHoles(Float32List px, int w, int h) {
  final limit = max(1, (PhotoCanvas.maxHoleShare * w * h).floor());
  // 0 unseen, 1 outside or kept, 2 mug.
  final state = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    if (px[i * 4 + 3] >= 0.5) state[i] = 2;
  }
  final stack = <int>[];
  void flood(int start, List<int> into) {
    stack.add(start);
    state[start] = 1;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      into.add(i);
      final x = i % w;
      final y = i ~/ w;
      void visit(int j) {
        if (state[j] == 0) {
          state[j] = 1;
          stack.add(j);
        }
      }

      if (x > 0) visit(i - 1);
      if (x < w - 1) visit(i + 1);
      if (y > 0) visit(i - w);
      if (y < h - 1) visit(i + w);
    }
  }

  // Everything see-through that touches the border is the background.
  final background = <int>[];
  for (var x = 0; x < w; x++) {
    if (state[x] == 0) flood(x, background);
    if (state[(h - 1) * w + x] == 0) flood((h - 1) * w + x, background);
  }
  for (var y = 0; y < h; y++) {
    if (state[y * w] == 0) flood(y * w, background);
    if (state[y * w + w - 1] == 0) flood(y * w + w - 1, background);
  }

  for (var i = 0; i < w * h; i++) {
    if (state[i] != 0) continue;
    final hole = <int>[];
    flood(i, hole);
    if (hole.length <= limit) _paintHole(px, w, h, hole, state);
  }
}

/// Paints [hole] opaque, working inward from its rim, each pixel taking the
/// mean colour of the mug pixels next to it.
void _paintHole(Float32List px, int w, int h, List<int> hole, Uint8List state) {
  for (final i in hole) {
    state[i] = 0; // 0 again: not painted yet.
  }
  var pending = hole;
  while (pending.isNotEmpty) {
    final painted = <int>[];
    final colours = <double>[];
    final left = <int>[];
    for (final i in pending) {
      final x = i % w;
      final y = i ~/ w;
      var r = 0.0, g = 0.0, b = 0.0, n = 0;
      void take(int j) {
        final a = px[j * 4 + 3];
        if (state[j] == 2) {
          r += px[j * 4] / a;
          g += px[j * 4 + 1] / a;
          b += px[j * 4 + 2] / a;
          n++;
        }
      }

      if (x > 0) take(i - 1);
      if (x < w - 1) take(i + 1);
      if (y > 0) take(i - w);
      if (y < h - 1) take(i + w);
      if (n == 0) {
        left.add(i);
      } else {
        painted.add(i);
        colours.addAll([r / n, g / n, b / n]);
      }
    }
    if (painted.isEmpty) break;
    for (var k = 0; k < painted.length; k++) {
      final i = painted[k];
      px[i * 4] = colours[k * 3];
      px[i * 4 + 1] = colours[k * 3 + 1];
      px[i * 4 + 2] = colours[k * 3 + 2];
      px[i * 4 + 3] = 1;
      state[i] = 2;
    }
    pending = left;
  }
}

/// Softens the outline of the mug a little: each alpha becomes a 3 by 3
/// weighted mean with its neighbours, but only on pixels that already had some
/// alpha, so the mask never grows into colours the cutout did not give.
void _softenEdge(Float32List px, int w, int h) {
  final alpha = Float32List(w * h);
  for (var i = 0; i < w * h; i++) {
    alpha[i] = px[i * 4 + 3];
  }
  double at(int x, int y) => alpha[y.clamp(0, h - 1) * w + x.clamp(0, w - 1)];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      final old = alpha[i];
      if (old <= 0 || old >= 1 && _insideMug(alpha, w, h, x, y)) continue;
      final blurred =
          (at(x - 1, y - 1) +
              at(x + 1, y - 1) +
              at(x - 1, y + 1) +
              at(x + 1, y + 1) +
              2 * (at(x, y - 1) + at(x, y + 1) + at(x - 1, y) + at(x + 1, y)) +
              4 * old) /
          16;
      final k = i * 4;
      final scale = blurred / old;
      px[k] *= scale;
      px[k + 1] *= scale;
      px[k + 2] *= scale;
      px[k + 3] = blurred;
    }
  }
}

bool _insideMug(Float32List alpha, int w, int h, int x, int y) {
  if (x == 0 || y == 0 || x == w - 1 || y == h - 1) return false;
  final i = y * w + x;
  return alpha[i - 1] >= 1 &&
      alpha[i + 1] >= 1 &&
      alpha[i - w] >= 1 &&
      alpha[i + w] >= 1 &&
      alpha[i - w - 1] >= 1 &&
      alpha[i - w + 1] >= 1 &&
      alpha[i + w - 1] >= 1 &&
      alpha[i + w + 1] >= 1;
}

// Colour.

double _luma(double r, double g, double b) => 0.299 * r + 0.587 * g + 0.114 * b;

/// Removes a small colour cast and lifts or lowers the exposure, from the
/// mid-tone pixels of the mug only (the brightest few percent, glare, and the
/// darkest are left out of the measurement). Every correction is clamped, so
/// a red mug stays red and a white mug stays white.
void _correctColour(Float32List px) {
  final count = px.length ~/ 4;
  // Brightness histogram of the solid pixels, to find the glare limit.
  final histogram = Int32List(256);
  var solid = 0;
  for (var i = 0; i < count; i++) {
    final a = px[i * 4 + 3];
    if (a < 0.9) continue;
    final l = _luma(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]) / a;
    histogram[(l.clamp(0.0, 1.0) * 255).round()]++;
    solid++;
  }
  if (solid == 0) return;
  double percentile(double share) {
    final goal = solid * share;
    var seen = 0;
    for (var v = 0; v < 256; v++) {
      seen += histogram[v];
      if (seen >= goal) return v / 255;
    }
    return 1;
  }

  final glareLimit = percentile(1 - PhotoCanvas.glareShare);
  final p95 = percentile(0.95);

  var r = 0.0, g = 0.0, b = 0.0;
  var n = 0;
  for (var i = 0; i < count; i++) {
    final a = px[i * 4 + 3];
    if (a < 0.9) continue;
    final cr = px[i * 4] / a;
    final cg = px[i * 4 + 1] / a;
    final cb = px[i * 4 + 2] / a;
    final l = _luma(cr, cg, cb);
    if (l < PhotoCanvas.shadowLuma || l > glareLimit) continue;
    r += cr;
    g += cg;
    b += cb;
    n++;
  }
  if (n == 0) return;
  r /= n;
  g /= n;
  b /= n;

  // Colour cast: pull each channel toward the mean brightness, a few percent.
  final mean = _luma(r, g, b);
  final shift = PhotoCanvas.maxWhiteBalanceShift;
  double balance(double channel) =>
      channel < 1e-3 ? 1 : (mean / channel).clamp(1 - shift, 1 + shift);
  final gr = balance(r);
  final gg = balance(g);
  final gb = balance(b);

  // Exposure: move the balanced mid-tone mean toward the target.
  final balanced = _luma(r * gr, g * gg, b * gb);
  var exposure = balanced < 1e-3
      ? 1.0
      : (PhotoCanvas.targetLuma / balanced).clamp(
          PhotoCanvas.minExposureGain,
          PhotoCanvas.maxExposureGain,
        );
  if (p95 >= PhotoCanvas.keepWhiteAbove && exposure < 1) exposure = 1;

  for (var i = 0; i < count; i++) {
    final a = px[i * 4 + 3];
    px[i * 4] = min(a, px[i * 4] * gr * exposure);
    px[i * 4 + 1] = min(a, px[i * 4 + 1] * gg * exposure);
    px[i * 4 + 2] = min(a, px[i * 4 + 2] * gb * exposure);
  }
}

// Canvas.

int _byte(double v) => (v * 255 + 0.5).floor().clamp(0, 255);

/// Puts the mug in the middle of the canvas over its soft shadow.
RgbaImage _compose(Float32List mug, int mugW, int mugH) {
  const size = PhotoCanvas.size;
  final left = (size - mugW) ~/ 2;
  final top = (size - mugH) ~/ 2;

  // The shadow is an ellipse under the mug: full strength near its middle,
  // fading smoothly to exactly nothing at its rim, so nothing outside it is
  // touched.
  final cx = left + mugW / 2;
  var rx = mugW * PhotoCanvas.shadowHalfWidth;
  rx = min(rx, min(cx, size - cx) - 1);
  var ry = min(
    mugW * PhotoCanvas.shadowHalfHeight,
    PhotoCanvas.shadowMaxHalfHeight,
  );
  final cy = top + mugH - ry * 0.3;
  ry = min(ry, size - 1 - cy);
  const shadowR = (PhotoCanvas.shadowColor >> 16 & 0xFF) / 255;
  const shadowG = (PhotoCanvas.shadowColor >> 8 & 0xFF) / 255;
  const shadowB = (PhotoCanvas.shadowColor & 0xFF) / 255;

  final out = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      var sa = 0.0;
      if (rx > 0 && ry > 0) {
        final dx = (x + 0.5 - cx) / rx;
        final dy = (y + 0.5 - cy) / ry;
        final d = sqrt(dx * dx + dy * dy);
        if (d < 1) {
          final t = ((1 - d) / (1 - PhotoCanvas.shadowCore)).clamp(0.0, 1.0);
          sa = PhotoCanvas.shadowOpacity * t * t * (3 - 2 * t);
        }
      }
      // The mug, premultiplied, over the shadow.
      var mr = 0.0, mg = 0.0, mb = 0.0, ma = 0.0;
      final mx = x - left;
      final my = y - top;
      if (mx >= 0 && my >= 0 && mx < mugW && my < mugH) {
        final k = (my * mugW + mx) * 4;
        mr = mug[k];
        mg = mug[k + 1];
        mb = mug[k + 2];
        ma = mug[k + 3];
      }
      final alpha = ma + sa * (1 - ma);
      if (alpha <= 0) continue;
      final under = sa * (1 - ma);
      final d = (y * size + x) * 4;
      out[d] = _byte((mr + shadowR * under) / alpha);
      out[d + 1] = _byte((mg + shadowG * under) / alpha);
      out[d + 2] = _byte((mb + shadowB * under) / alpha);
      out[d + 3] = _byte(alpha);
    }
  }
  return RgbaImage(size, size, out);
}
