import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../theme/photo_canvas.dart';
import 'cutout_style.dart';
import 'mask_check.dart';
import 'normalize_photo.dart';
import 'rgba_image.dart';

// The style C bake in Dart: the paper cut-out of `tools/photos/cutout.py` made
// on the phone from the subject segmenter's mask. The look and the numbers are
// the same ([StyleC]); the random parts are not (Dart's generator and its own
// noise), so the geometry and the coverage match, the pixels do not. All of it
// is plain synchronous code on typed lists: run it in an isolate, never
// on the UI isolate.

/// The working canvas is this many times the output size, then averaged down
/// (the Python tool uses 3). 2 keeps the memory and the time of a phone small.
const int _ss = 2;
const int _w = StyleC.outSize * _ss;

/// The seed of the random parts, from the mug id: the same id gives the same
/// cut, so a re-bake of a photo looks the same. Same derivation as the Python
/// `seed_of(name + "C")`.
int styleCSeed(String name) {
  final hex = sha1.convert(utf8.encode('${name}C')).toString();
  return int.parse(hex.substring(0, 8), radix: 16);
}

/// Why a cutout mask is not baked into a paper cut-out.
enum CutoutVerdict {
  ok,

  /// The mug touches the frame: cut off by it, or a floor band reaches it.
  touchesBorder,
  tooSmall,
  tooLarge,

  /// The bounding box is much longer than wide: not a mug.
  tooThin,
}

/// The mask sanity rules of the Python baker (`check_mask`), on the solid
/// pixels of [cutout]. A mask that fails is never baked: the flow keeps the
/// print-card photo.
CutoutVerdict checkCutoutMask(RgbaImage cutout) {
  final w = cutout.width;
  final h = cutout.height;
  final px = cutout.pixels;
  bool solid(int x, int y) => px[(y * w + x) * 4 + 3] > MaskLimits.solid;

  var edge = 0;
  for (var x = 0; x < w; x++) {
    if (solid(x, 0)) edge++;
    if (solid(x, h - 1)) edge++;
  }
  for (var y = 0; y < h; y++) {
    if (solid(0, y)) edge++;
    if (solid(w - 1, y)) edge++;
  }
  if (edge / (2 * (w + h)) > StyleC.maxBorderTouchFrac) {
    return CutoutVerdict.touchesBorder;
  }
  var count = 0;
  var left = w, right = -1, top = h, bottom = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (!solid(x, y)) continue;
      count++;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      bottom = y;
    }
  }
  final area = count / (w * h);
  if (count == 0 || area < StyleC.minAreaFrac) return CutoutVerdict.tooSmall;
  if (area > StyleC.maxAreaFrac) return CutoutVerdict.tooLarge;
  final bw = right - left + 1;
  final bh = bottom - top + 1;
  if (max(bw, bh) / min(bw, bh) > StyleC.maxAspect) {
    return CutoutVerdict.tooThin;
  }
  return CutoutVerdict.ok;
}

/// The style C paper cut-out of [cutout] (a mug with a transparent
/// background): [StyleC.outSize] square, straight RGBA, transparent outside the
/// cut and its flat shadow. [seedName] (the mug id) seeds the random parts.
/// Throws [NormalizeFailed] if nothing in [cutout] is opaque. Synchronous: call
/// it from an isolate.
RgbaImage bakeStyleC(RgbaImage cutout, {required String seedName}) {
  final mug = prepareMug(
    _withoutLooseThings(cutout),
    longestSide: StyleC.mugSize * _ss,
  );
  final rng = Random(styleCSeed(seedName));
  const n = _w * _w;
  final mw = mug.width;
  final mh = mug.height;
  final mp = mug.pixels;
  // The mug stands on its foot, centred across the canvas.
  final ox = _w ~/ 2 - mw ~/ 2;
  final oy = _w - (StyleC.footGapPx * _ss).round() - mh;

  // Big temporaries live in helpers, so each is garbage as soon as it returns
  // (a phone has little memory; the peak counts, not only the live buffers).
  final base = _baseMask(mug, ox, oy);
  final d1 = _distanceTo(base); // distance to the mug, 0 inside
  final region = _cutRegion(d1, rng);
  final piece = _scissorCut(region, d1, rng);
  final pieceA = _blur(piece);
  // Pixels of the cutout kept: the mug's own piece and its soft edge.
  final near = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (d1[i] <= 2.0) near[i] = 1;
  }
  final (rimInnerA, lineInnerA) = _insideEdges(piece);

  final paper = _Paper(rng);
  final patchNoise = _Noise(rng, _w, 3.0 * _ss);
  final lineNoise = _Noise(rng, _w, 4.0 * _ss);

  const out = StyleC.outSize;
  final result = Uint8List(out * out * 4);
  final dx = (StyleC.shadowDx * _ss).round();
  final dy = (StyleC.shadowDy * _ss).round();
  final (pr, pg, pb) = StyleC.paper;
  final (rr, rg, rb) = StyleC.rimColour;
  final (lr, lg, lb) = StyleC.lineColour;
  final (sr, sg, sb) = StyleC.shadowColour;

  for (var oyp = 0; oyp < out; oyp++) {
    for (var oxp = 0; oxp < out; oxp++) {
      var sumA = 0.0, sumR = 0.0, sumG = 0.0, sumB = 0.0;
      for (var sy = 0; sy < _ss; sy++) {
        final y = oyp * _ss + sy;
        for (var sx = 0; sx < _ss; sx++) {
          final x = oxp * _ss + sx;
          final i = y * _w + x;
          final pa = pieceA[i];
          // The shadow is the cut piece moved right and down.
          final shx = x - dx;
          final shy = y - dy;
          final sa = (shx >= 0 && shy >= 0)
              ? pieceA[shy * _w + shx] * StyleC.shadowAlpha
              : 0.0;
          if (pa <= 0 && sa <= 0) continue;

          // The mug, straight colour and its alpha (zero outside the piece
          // that is the mug: loose specks of the cutout are dropped).
          var ma = 0.0, mr = 0.0, mg = 0.0, mb = 0.0;
          final mx = x - ox;
          final my = y - oy;
          if (mx >= 0 && my >= 0 && mx < mw && my < mh && near[i] == 1) {
            final k = (my * mw + mx) * 4;
            ma = mp[k + 3];
            if (ma > 0) {
              mr = mp[k] / ma * 255;
              mg = mp[k + 1] / ma * 255;
              mb = mp[k + 2] / ma * 255;
            }
          }
          var bodyA = 0.0, br = 0.0, bg = 0.0, bb = 0.0;
          if (pa > 0) {
            final tex = paper.at(x, y);
            final pw = pa * (1 - ma);
            bodyA = ma + pw;
            br = (mr * ma + (pr + tex) * pw) / bodyA;
            bg = (mg * ma + (pg + tex) * pw) / bodyA;
            bb = (mb * ma + (pb + tex) * pw) / bodyA;
            // Lighter fibre rim, patchy.
            final rim = (pa - rimInnerA[i]).clamp(0.0, 1.0);
            if (rim > 0) {
              final patch = patchNoise.at(x, y) > -0.2 ? 1.0 : 0.0;
              final r = rim * (StyleC.rimGap + (1 - StyleC.rimGap) * patch);
              br = br * (1 - r) + rr * r;
              bg = bg * (1 - r) + rg * r;
              bb = bb * (1 - r) + rb * r;
            }
            // Thin pencil edge line inside the cut.
            final line = (pa - lineInnerA[i]).clamp(0.0, 1.0);
            if (line > 0) {
              final l =
                  line *
                  (0.62 + 0.38 * (lineNoise.at(x, y) * 0.5 + 0.5)) *
                  StyleC.lineAlpha;
              br = br * (1 - l) + lr * l;
              bg = bg * (1 - l) + lg * l;
              bb = bb * (1 - l) + lb * l;
            }
          }
          final under = sa * (1 - bodyA);
          final outA = bodyA + under;
          sumA += outA;
          sumR += br * bodyA + sr * under;
          sumG += bg * bodyA + sg * under;
          sumB += bb * bodyA + sb * under;
        }
      }
      if (sumA <= 1e-4) continue;
      final o = (oyp * out + oxp) * 4;
      result[o] = _byte(sumR / sumA);
      result[o + 1] = _byte(sumG / sumA);
      result[o + 2] = _byte(sumB / sumA);
      result[o + 3] = _byte(sumA / (_ss * _ss) * 255);
    }
  }
  return RgbaImage(out, out, result);
}

/// [cutout] without what is not joined to its biggest piece (a spoon beside the
/// mug), so the box, the size and the place come from the mug alone. The Python
/// tool too keeps one piece before it takes the box.
RgbaImage _withoutLooseThings(RgbaImage cutout) {
  final n = cutout.width * cutout.height;
  final seen = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (cutout.pixels[i * 4 + 3] > PhotoCanvas.alphaThreshold) seen[i] = 1;
  }
  final mug = _largest(seen, cutout.width, cutout.height);
  final pixels = Uint8List.fromList(cutout.pixels);
  for (var i = 0; i < n; i++) {
    if (seen[i] != mug[i]) pixels[i * 4 + 3] = 0;
  }
  return RgbaImage(cutout.width, cutout.height, pixels);
}

int _byte(double v) => (v + 0.5).floor().clamp(0, 255);

// ------------------------------------------------------------------ the cut

/// The solid mask of the biggest piece of the mug placed on the working canvas.
/// A part of the cutout that is loose from the main piece (a handle that came
/// loose, a speck) is dropped here, as the Python tool keeps one label only
/// (`ndi.label`, the biggest): the cut goes round the main piece.
Uint8List _baseMask(PreparedMug mug, int ox, int oy) {
  final solid = Uint8List(_w * _w);
  final mp = mug.pixels;
  for (var y = 0; y < mug.height; y++) {
    for (var x = 0; x < mug.width; x++) {
      if (mp[(y * mug.width + x) * 4 + 3] > 0.5) {
        solid[(oy + y) * _w + ox + x] = 1;
      }
    }
  }
  return _largest(solid, _w, _w);
}

/// The anti-aliased insides of [piece] eroded by the rim width and by the line
/// width: what the rim and the pencil line are cut out of.
(Float32List, Float32List) _insideEdges(Uint8List piece) {
  const n = _w * _w;
  final de = _distanceTo(piece, toZero: true);
  final rimR = (StyleC.rimPx * _ss).floor();
  final lineR = (StyleC.linePx * _ss).floor();
  final inRim = Uint8List(n);
  final inLine = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (de[i] > rimR) inRim[i] = 1;
    if (de[i] > lineR) inLine[i] = 1;
  }
  return (_blur(inRim), _blur(inLine));
}

/// The region within the margin of the mug: the distance to the loose mug
/// (small dents closed) against a wobbling margin. Only its biggest piece.
Uint8List _cutRegion(Float32List d1, Random rng) {
  const n = _w * _w;
  // Scissors skip dents smaller than closePx: close the mug (dilate, erode).
  final closeR = (StyleC.closePx * _ss).floor();
  final dilated = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (d1[i] <= closeR) dilated[i] = 1;
  }
  final inside = _distanceTo(dilated, toZero: true);
  final loose = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (inside[i] > closeR) loose[i] = 1;
  }
  final dist = _distanceTo(loose);
  final wide = _Noise(rng, _w, 26.0 * _ss);
  final fine = _Noise(rng, _w, 9.0 * _ss);
  final reach = (StyleC.marginPx + StyleC.wobblePx) * _ss;
  final region = Uint8List(n);
  for (var y = 0; y < _w; y++) {
    for (var x = 0; x < _w; x++) {
      final i = y * _w + x;
      final d = dist[i];
      if (d > reach) continue;
      if (d <= 0) {
        region[i] = 1;
        continue;
      }
      final wob = (wide.at(x, y) * 0.8 + fine.at(x, y) * 0.4).clamp(-1.0, 1.0);
      if (d <= (StyleC.marginPx + StyleC.wobblePx * wob) * _ss) region[i] = 1;
    }
  }
  return _largest(region, _w, _w);
}

/// The hand cut round the region: its outline as a polygon with straight
/// scissor runs, shortcuts across corners and a rough edge, filled; the cut
/// never comes closer to the mug than keepRimPx. A boolean mask (0 or 1).
Uint8List _scissorCut(Uint8List region, Float32List d1, Random rng) {
  final contour = _traceOuter(region);
  var pts = _approxClosed(contour, StyleC.simplifyPx * _ss);
  for (var s = 0; s < StyleC.snips; s++) {
    final count = pts.length;
    if (count < 12) break;
    final i = rng.nextInt(count);
    var j = i;
    var acc = 0.0;
    while (acc < StyleC.snipLenPx * _ss && (j - i) < count ~/ 3) {
      final a = pts[j % count];
      final b = pts[(j + 1) % count];
      acc += sqrt(pow(b.$1 - a.$1, 2) + pow(b.$2 - a.$2, 2));
      j++;
    }
    if (j - i >= 3) {
      final dropped = <int>{for (var x = i + 1; x < j; x++) x % count};
      pts = [
        for (var x = 0; x < count; x++)
          if (!dropped.contains(x)) pts[x],
      ];
    }
  }
  final jitter = StyleC.vertexJitterPx * _ss;
  final moved = [
    for (final p in pts)
      (p.$1 + _gauss(rng) * jitter, p.$2 + _gauss(rng) * jitter),
  ];
  final fibre = StyleC.fibreJitterPx * _ss;
  final rough = <(double, double)>[];
  for (var k = 0; k < moved.length; k++) {
    final a = moved[k];
    final b = moved[(k + 1) % moved.length];
    final len = sqrt(pow(b.$1 - a.$1, 2) + pow(b.$2 - a.$2, 2));
    final steps = max(1, (len / (7 * _ss)).floor());
    for (var t = 0; t < steps; t++) {
      final f = t / steps;
      rough.add((
        a.$1 + (b.$1 - a.$1) * f + _gauss(rng) * fibre,
        a.$2 + (b.$2 - a.$2) * f + _gauss(rng) * fibre,
      ));
    }
  }
  final piece = Uint8List(_w * _w);
  _fillPolygon(piece, rough);
  final keepR = (StyleC.keepRimPx * _ss).floor();
  for (var i = 0; i < piece.length; i++) {
    if (d1[i] <= keepR) piece[i] = 1;
  }
  return piece;
}

/// Fills the polygon of [pts] into [mask] (1 inside), even-odd, on the
/// rounded vertices.
void _fillPolygon(Uint8List mask, List<(double, double)> pts) {
  final n = pts.length;
  if (n < 3) return;
  final xs = [for (final p in pts) p.$1.round()];
  final ys = [for (final p in pts) p.$2.round()];
  final rows = List<List<double>?>.filled(_w, null);
  for (var k = 0; k < n; k++) {
    final x0 = xs[k], y0 = ys[k];
    final x1 = xs[(k + 1) % n], y1 = ys[(k + 1) % n];
    if (y0 == y1) continue;
    final lo = min(y0, y1), hi = max(y0, y1);
    for (var y = max(0, lo); y < min(_w, hi); y++) {
      (rows[y] ??= []).add(x0 + (y - y0) * (x1 - x0) / (y1 - y0));
    }
  }
  for (var y = 0; y < _w; y++) {
    final row = rows[y];
    if (row == null) continue;
    row.sort();
    for (var k = 0; k + 1 < row.length; k += 2) {
      final from = max(0, row[k].ceil());
      final to = min(_w - 1, row[k + 1].floor());
      for (var x = from; x <= to; x++) {
        mask[y * _w + x] = 1;
      }
    }
  }
}

// ------------------------------------------------------------------ masks

/// The biggest 8-connected piece of [mask] (nonzero pixels) as a 0/1 mask.
Uint8List _largest(Uint8List mask, int w, int h) {
  final n = w * h;
  final label = Int32List(n);
  final stack = Int32List(n);
  var best = 0, bestSize = 0, next = 0;
  for (var start = 0; start < n; start++) {
    if (mask[start] == 0 || label[start] != 0) continue;
    next++;
    var size = 0, top = 0;
    stack[top++] = start;
    label[start] = next;
    while (top > 0) {
      final i = stack[--top];
      size++;
      final x = i % w;
      final y = i ~/ w;
      for (var yy = max(0, y - 1); yy <= min(h - 1, y + 1); yy++) {
        for (var xx = max(0, x - 1); xx <= min(w - 1, x + 1); xx++) {
          final j = yy * w + xx;
          if (mask[j] != 0 && label[j] == 0) {
            label[j] = next;
            stack[top++] = j;
          }
        }
      }
    }
    if (size > bestSize) {
      bestSize = size;
      best = next;
    }
  }
  final out = Uint8List(n);
  if (best == 0) return out;
  for (var i = 0; i < n; i++) {
    if (label[i] == best) out[i] = 1;
  }
  return out;
}

/// The straight distance, in working pixels, from every pixel to the nearest
/// pixel of [mask] that is set (or, with [toZero], the nearest that is not).
/// Exact Euclidean (Felzenszwalb and Huttenlocher), two passes.
Float32List _distanceTo(Uint8List mask, {bool toZero = false}) {
  const n = _w * _w;
  // Squared distances stay below 2 * _w^2 (exact in a float); "far" stands for
  // infinity. One 4 MB list holds the squares, then the distances, in place.
  const far = 1e12;
  final f = Float32List(n);
  for (var i = 0; i < n; i++) {
    f[i] = ((mask[i] != 0) != toZero) ? 0 : far;
  }
  final line = Float64List(_w);
  final outLine = Float64List(_w);
  final v = Int32List(_w);
  final z = Float64List(_w + 1);
  for (var x = 0; x < _w; x++) {
    for (var y = 0; y < _w; y++) {
      line[y] = f[y * _w + x];
    }
    _squaredLine(line, outLine, v, z);
    for (var y = 0; y < _w; y++) {
      f[y * _w + x] = outLine[y];
    }
  }
  for (var y = 0; y < _w; y++) {
    for (var x = 0; x < _w; x++) {
      line[x] = f[y * _w + x];
    }
    _squaredLine(line, outLine, v, z);
    for (var x = 0; x < _w; x++) {
      f[y * _w + x] = sqrt(outLine[x]);
    }
  }
  return f;
}

void _squaredLine(Float64List f, Float64List d, Int32List v, Float64List z) {
  const n = _w;
  var k = 0;
  v[0] = 0;
  z[0] = double.negativeInfinity;
  z[1] = double.infinity;
  for (var q = 1; q < n; q++) {
    double s;
    while (true) {
      final p = v[k];
      s = ((f[q] + q * q) - (f[p] + p * p)) / (2 * q - 2 * p);
      if (s <= z[k]) {
        k--;
      } else {
        break;
      }
    }
    k++;
    v[k] = q;
    z[k] = s;
    z[k + 1] = double.infinity;
  }
  k = 0;
  for (var q = 0; q < n; q++) {
    while (z[k + 1] < q) {
      k++;
    }
    final p = v[k];
    d[q] = (q - p) * (q - p) + f[p];
  }
}

/// [mask] (0/1) softened by a small Gaussian (sigma 0.7 working px): the
/// anti-aliased edge.
Float32List _blur(Uint8List mask) {
  const n = _w * _w;
  const radius = 2;
  final kernel = [
    for (var k = -radius; k <= radius; k++) exp(-(k * k) / (2 * 0.7 * 0.7)),
  ];
  final total = kernel.reduce((a, b) => a + b);
  for (var k = 0; k < kernel.length; k++) {
    kernel[k] /= total;
  }
  final across = Float32List(n);
  for (var y = 0; y < _w; y++) {
    for (var x = 0; x < _w; x++) {
      var sum = 0.0;
      for (var k = -radius; k <= radius; k++) {
        sum += kernel[k + radius] * mask[y * _w + (x + k).clamp(0, _w - 1)];
      }
      across[y * _w + x] = sum;
    }
  }
  final out = Float32List(n);
  for (var y = 0; y < _w; y++) {
    for (var x = 0; x < _w; x++) {
      var sum = 0.0;
      for (var k = -radius; k <= radius; k++) {
        sum += kernel[k + radius] * across[(y + k).clamp(0, _w - 1) * _w + x];
      }
      out[y * _w + x] = sum;
    }
  }
  return out;
}

// ------------------------------------------------------------------ outline

/// The outer outline of the 8-connected piece [mask] (0/1) as the pixels of
/// its boundary in order, found from the topmost-leftmost pixel (Moore
/// neighbour tracing).
List<(int, int)> _traceOuter(Uint8List mask) {
  const dxs = [-1, -1, 0, 1, 1, 1, 0, -1];
  const dys = [0, -1, -1, -1, 0, 1, 1, 1];
  var first = -1;
  for (var i = 0; i < mask.length; i++) {
    if (mask[i] != 0) {
      first = i;
      break;
    }
  }
  if (first < 0) return const [];
  bool at(int x, int y) =>
      x >= 0 && y >= 0 && x < _w && y < _w && mask[y * _w + x] != 0;
  final sx = first % _w, sy = first ~/ _w;
  final out = <(int, int)>[(sx, sy)];
  var bx = sx, by = sy;
  // The pixel west of the start is background: enter from there.
  var back = 0;
  int? firstMove;
  for (var guard = 0; guard < 8 * _w * _w; guard++) {
    int? found;
    for (var k = 1; k <= 8; k++) {
      final d = (back + k) % 8;
      if (at(bx + dxs[d], by + dys[d])) {
        found = d;
        break;
      }
    }
    if (found == null) break;
    // Leaving the start the way we first left it: the loop is closed.
    if (bx == sx && by == sy && firstMove != null && found == firstMove) break;
    firstMove ??= found;
    // The background pixel just before the hit, seen from the new pixel.
    final prev = (found + 7) % 8;
    final cx = bx + dxs[prev], cy = by + dys[prev];
    bx += dxs[found];
    by += dys[found];
    out.add((bx, by));
    for (var d = 0; d < 8; d++) {
      if (bx + dxs[d] == cx && by + dys[d] == cy) back = d;
    }
  }
  if (out.length > 1 && out.last == out.first) out.removeLast();
  return out;
}

/// The closed polyline [pts] reduced by Douglas and Peucker so no dropped
/// point lies further than [eps] from the result.
List<(double, double)> _approxClosed(List<(int, int)> pts, double eps) {
  final n = pts.length;
  if (n < 4) return [for (final p in pts) (p.$1.toDouble(), p.$2.toDouble())];
  double dist2(int a, int b) {
    final dx = (pts[a].$1 - pts[b].$1).toDouble();
    final dy = (pts[a].$2 - pts[b].$2).toDouble();
    return dx * dx + dy * dy;
  }

  var s = 0;
  for (var i = 1; i < n; i++) {
    if (dist2(0, i) > dist2(0, s)) s = i;
  }
  var t = 0;
  for (var i = 0; i < n; i++) {
    if (dist2(s, i) > dist2(s, t)) t = i;
  }
  final lo = min(s, t), hi = max(s, t);
  final arcA = [for (var i = lo; i <= hi; i++) pts[i]];
  final arcB = [
    for (var i = hi; i < n; i++) pts[i],
    for (var i = 0; i <= lo; i++) pts[i],
  ];
  final a = _approxOpen(arcA, eps);
  final b = _approxOpen(arcB, eps);
  return [
    for (final p in a) (p.$1.toDouble(), p.$2.toDouble()),
    for (var i = 1; i < b.length - 1; i++)
      (b[i].$1.toDouble(), b[i].$2.toDouble()),
  ];
}

List<(int, int)> _approxOpen(List<(int, int)> pts, double eps) {
  final n = pts.length;
  if (n < 3) return pts;
  final keep = List<bool>.filled(n, false);
  keep[0] = keep[n - 1] = true;
  final stack = <(int, int)>[(0, n - 1)];
  while (stack.isNotEmpty) {
    final (i, j) = stack.removeLast();
    if (j <= i + 1) continue;
    final (ax, ay) = pts[i];
    final (bx, by) = pts[j];
    final ex = (bx - ax).toDouble(), ey = (by - ay).toDouble();
    final len2 = ex * ex + ey * ey;
    var far = -1.0;
    var at = -1;
    for (var k = i + 1; k < j; k++) {
      final px = (pts[k].$1 - ax).toDouble(), py = (pts[k].$2 - ay).toDouble();
      final tt = len2 == 0 ? 0.0 : ((px * ex + py * ey) / len2).clamp(0.0, 1.0);
      final qx = px - ex * tt, qy = py - ey * tt;
      final d = sqrt(qx * qx + qy * qy);
      if (d > far) {
        far = d;
        at = k;
      }
    }
    if (far > eps && at >= 0) {
      keep[at] = true;
      stack.add((i, at));
      stack.add((at, j));
    }
  }
  return [
    for (var i = 0; i < n; i++)
      if (keep[i]) pts[i],
  ];
}

// ------------------------------------------------------------------ noise

/// A normal random number (mean 0, deviation 1).
double _gauss(Random rng) {
  final u = 1 - rng.nextDouble();
  return sqrt(-2 * log(u)) * cos(2 * pi * rng.nextDouble());
}

/// Smooth seeded noise over the working canvas: random values on a coarse grid
/// (spacing about 1.8 sigma), smoothly interpolated, scaled so the biggest
/// value is 1. Stands in for the Gaussian-blurred noise of the Python tool.
class _Noise {
  _Noise(Random rng, int size, double sigma)
    : _cell = max(2.0, sigma * 1.8),
      _count = (size / max(2.0, sigma * 1.8)).ceil() + 2 {
    _grid = Float32List(_count * _count);
    var peak = 1e-6;
    for (var i = 0; i < _grid.length; i++) {
      _grid[i] = _gauss(rng);
      peak = max(peak, _grid[i].abs());
    }
    for (var i = 0; i < _grid.length; i++) {
      _grid[i] /= peak;
    }
  }

  final double _cell;
  final int _count;
  late final Float32List _grid;

  double at(int x, int y) {
    final gx = x / _cell, gy = y / _cell;
    final ix = gx.floor(), iy = gy.floor();
    final fx = _smooth(gx - ix), fy = _smooth(gy - iy);
    double v(int a, int b) => _grid[b * _count + a];
    final top = v(ix, iy) * (1 - fx) + v(ix + 1, iy) * fx;
    final bottom = v(ix, iy + 1) * (1 - fx) + v(ix + 1, iy + 1) * fx;
    return top * (1 - fy) + bottom * fy;
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);
}

/// The paper: grain, a slow tone drift and faint fibre strokes, as an offset
/// added to the paper tone on every channel.
class _Paper {
  _Paper(Random rng) : _drift = _Noise(rng, _w, 30.0 * _ss) {
    for (var i = 0; i < _tile.length; i++) {
      _tile[i] = _gauss(rng) * 0.4 * StyleC.grain;
    }
    _shiftX = rng.nextInt(_tileSize);
    _shiftY = rng.nextInt(_tileSize);
    for (var f = 0; f < StyleC.fibres; f++) {
      final x = rng.nextInt(_w);
      final y = rng.nextInt(_w);
      final angle = rng.nextDouble() * pi;
      final length = (6 + rng.nextDouble() * 16) * _ss;
      _stroke(
        x,
        y,
        (x + length * cos(angle)).toInt(),
        (y + length * sin(angle)).toInt(),
      );
    }
  }

  static const int _tileSize = 128;
  final _Noise _drift;
  final Float32List _tile = Float32List(_tileSize * _tileSize);
  final Uint8List _fibre = Uint8List(_w * _w);
  late final int _shiftX;
  late final int _shiftY;

  /// A one pixel line (Bresenham) into the fibre map.
  void _stroke(int x0, int y0, int x1, int y1) {
    var x = x0, y = y0;
    final dx = (x1 - x0).abs(), dy = -(y1 - y0).abs();
    final sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    var err = dx + dy;
    while (true) {
      if (x >= 0 && y >= 0 && x < _w && y < _w) _fibre[y * _w + x] = 1;
      if (x == x1 && y == y1) break;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y += sy;
      }
    }
  }

  double at(int x, int y) {
    final g =
        _tile[((y + _shiftY) % _tileSize) * _tileSize +
            (x + _shiftX) % _tileSize];
    return g + _drift.at(x, y) * 1.6 - (_fibre[y * _w + x] == 1 ? 5.0 : 0.0);
  }
}
