import 'dart:typed_data';

import 'cutout_style.dart';
import 'normalize_photo.dart';
import 'rgba_image.dart';

/// The picture the matcher looks at, made fast, for the live scan that tries
/// 2 to 3 frames a second. It has what the matcher's inputs depend on, in the
/// places the style C bake ([bakeStyleC]) puts them: the mug at the same size
/// and spot, a paper-coloured margin round it, the flat shadow down and to the
/// right. It leaves out what only a person sees at 224 px: the paper grain,
/// the wobbly scissor edge, the fibre rim and the pencil line, and it works on
/// a 512 px canvas, not 1024. `test/logic/match_render_test.dart` checks the
/// scores against the full bake. [StyleC.outSize] square, straight RGBA.
/// Throws [NormalizeFailed] if nothing in [cutout] is opaque. Synchronous: run
/// it from an isolate.
RgbaImage renderMatchInput(RgbaImage cutout) {
  const size = StyleC.outSize;
  final mug = prepareMug(cutout, longestSide: StyleC.mugSize);
  final mw = mug.width;
  final mh = mug.height;
  final mp = mug.pixels;
  final ox = size ~/ 2 - mw ~/ 2;
  final oy = size - StyleC.footGapPx.round() - mh;

  // The distance to the mug, in pixels, by a two-pass chamfer (3-4) transform.
  const inf = 1 << 20;
  final dist = Int32List(size * size);
  for (var i = 0; i < dist.length; i++) {
    dist[i] = inf;
  }
  for (var y = 0; y < mh; y++) {
    for (var x = 0; x < mw; x++) {
      if (mp[(y * mw + x) * 4 + 3] > 0.5) {
        final px = ox + x;
        final py = oy + y;
        if (px >= 0 && py >= 0 && px < size && py < size) {
          dist[py * size + px] = 0;
        }
      }
    }
  }
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final i = y * size + x;
      var d = dist[i];
      if (x > 0) d = _min(d, dist[i - 1] + 3);
      if (y > 0) {
        d = _min(d, dist[i - size] + 3);
        if (x > 0) d = _min(d, dist[i - size - 1] + 4);
        if (x < size - 1) d = _min(d, dist[i - size + 1] + 4);
      }
      dist[i] = d;
    }
  }
  for (var y = size - 1; y >= 0; y--) {
    for (var x = size - 1; x >= 0; x--) {
      final i = y * size + x;
      var d = dist[i];
      if (x < size - 1) d = _min(d, dist[i + 1] + 3);
      if (y < size - 1) {
        d = _min(d, dist[i + size] + 3);
        if (x < size - 1) d = _min(d, dist[i + size + 1] + 4);
        if (x > 0) d = _min(d, dist[i + size - 1] + 4);
      }
      dist[i] = d;
    }
  }

  final reach = (StyleC.marginPx * 3).round();
  final dx = StyleC.shadowDx.round();
  final dy = StyleC.shadowDy.round();
  final (pr, pg, pb) = StyleC.paper;
  final (sr, sg, sb) = StyleC.shadowColour;
  final out = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final i = y * size + x;
      final onPaper = dist[i] <= reach;
      final sx = x - dx;
      final sy = y - dy;
      final inShadow =
          sx >= 0 &&
          sy >= 0 &&
          sx < size &&
          sy < size &&
          dist[sy * size + sx] <= reach;
      if (!onPaper && !inShadow) continue;
      // The mug's premultiplied colour and alpha at this pixel.
      var ma = 0.0, mr = 0.0, mg = 0.0, mb = 0.0;
      final mx = x - ox;
      final my = y - oy;
      if (mx >= 0 && my >= 0 && mx < mw && my < mh) {
        final k = (my * mw + mx) * 4;
        mr = mp[k];
        mg = mp[k + 1];
        mb = mp[k + 2];
        ma = mp[k + 3];
      }
      double r, g, b, a;
      if (onPaper) {
        // The mug over the paper: premultiplied, paper fully opaque.
        r = mr * 255 + pr * (1 - ma);
        g = mg * 255 + pg * (1 - ma);
        b = mb * 255 + pb * (1 - ma);
        a = 1.0;
      } else {
        a = StyleC.shadowAlpha;
        r = sr.toDouble();
        g = sg.toDouble();
        b = sb.toDouble();
      }
      final o = i * 4;
      out[o] = (r + 0.5).floor().clamp(0, 255);
      out[o + 1] = (g + 0.5).floor().clamp(0, 255);
      out[o + 2] = (b + 0.5).floor().clamp(0, 255);
      out[o + 3] = (a * 255 + 0.5).floor().clamp(0, 255);
    }
  }
  return RgbaImage(size, size, out);
}

int _min(int a, int b) => a < b ? a : b;
