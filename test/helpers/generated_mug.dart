import 'dart:math';
import 'dart:typed_data';

import 'package:mukihylly/logic/rgba_image.dart';

/// A mug drawn in code: a cylinder with shading across it and a ring handle on
/// the right, on a transparent background. [color] is red, green and blue as
/// 0 to 1; [light] multiplies it (a darker or brighter photo of the same mug).
/// [holes] are square holes (left, top, size) cut into the body, in picture
/// coordinates. The handle gap is open (transparent).
class GeneratedMug {
  GeneratedMug({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.left,
    required this.top,
    required this.bodyWidth,
    required this.bodyHeight,
    this.color = const [0.55, 0.45, 0.4],
    this.light = 1.0,
    this.holes = const [],
  });

  final int canvasWidth;
  final int canvasHeight;
  final int left;
  final int top;
  final int bodyWidth;
  final int bodyHeight;
  final List<double> color;
  final double light;
  final List<(int, int, int)> holes;

  /// The ring handle is a quarter of the body width wide.
  int get handleWidth => bodyWidth ~/ 4;

  /// Left, top, right (exclusive) and bottom (exclusive) of the whole mug.
  (int, int, int, int) get box =>
      (left, top, left + bodyWidth + handleWidth, top + bodyHeight);

  /// The middle of the gap inside the handle.
  (int, int) get handleGap =>
      (left + bodyWidth + handleWidth ~/ 3, top + bodyHeight ~/ 2);

  RgbaImage build() {
    final out = Uint8List(canvasWidth * canvasHeight * 4);
    void put(int x, int y, double shade) {
      if (x < 0 || y < 0 || x >= canvasWidth || y >= canvasHeight) return;
      final i = (y * canvasWidth + x) * 4;
      for (var c = 0; c < 3; c++) {
        out[i + c] = (color[c] * light * shade * 255).clamp(0, 255).round();
      }
      out[i + 3] = 255;
    }

    for (var y = 0; y < bodyHeight; y++) {
      for (var x = 0; x < bodyWidth; x++) {
        // Lighter in the middle, darker at the sides.
        final shade = 0.8 + 0.2 * cos((x / bodyWidth - 0.5) * pi);
        put(left + x, top + y, shade);
      }
    }
    // The handle: a ring of an outer and an inner ellipse, open to the body.
    final cx = left + bodyWidth.toDouble();
    final cy = top + bodyHeight / 2;
    final rx = handleWidth.toDouble();
    final ry = bodyHeight * 0.35;
    for (var y = (cy - ry).floor(); y <= (cy + ry).ceil(); y++) {
      for (var x = cx.floor(); x <= (cx + rx).ceil(); x++) {
        final dx = (x - cx) / rx;
        final dy = (y - cy) / ry;
        final d = sqrt(dx * dx + dy * dy);
        if (d <= 1 && d >= 0.45) put(x, y, 0.85);
      }
    }
    for (final (hx, hy, size) in holes) {
      for (var y = hy; y < hy + size; y++) {
        for (var x = hx; x < hx + size; x++) {
          final i = (y * canvasWidth + x) * 4;
          out[i] = out[i + 1] = out[i + 2] = out[i + 3] = 0;
        }
      }
    }
    return RgbaImage(canvasWidth, canvasHeight, out);
  }
}

/// The box of pixels with alpha at least [minAlpha]: left, top, right and
/// bottom (inclusive), or null if there are none.
(int, int, int, int)? alphaBox(RgbaImage image, {int minAlpha = 250}) {
  var left = image.width, top = image.height, right = -1, bottom = -1;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      if (image.alphaAt(x, y) >= minAlpha) {
        left = min(left, x);
        right = max(right, x);
        top = min(top, y);
        bottom = max(bottom, y);
      }
    }
  }
  return right < 0 ? null : (left, top, right, bottom);
}

/// Mean brightness (0 to 1) of the pixels that are solid.
double meanLuma(RgbaImage image) {
  var sum = 0.0;
  var n = 0;
  for (var i = 0; i < image.width * image.height; i++) {
    if (image.pixels[i * 4 + 3] < 250) continue;
    sum +=
        (0.299 * image.pixels[i * 4] +
            0.587 * image.pixels[i * 4 + 1] +
            0.114 * image.pixels[i * 4 + 2]) /
        255;
    n++;
  }
  return sum / n;
}

/// The hue in degrees (0 to 360) of the mean colour of the solid pixels.
double meanHue(RgbaImage image) {
  var r = 0.0, g = 0.0, b = 0.0;
  var n = 0;
  for (var i = 0; i < image.width * image.height; i++) {
    if (image.pixels[i * 4 + 3] < 250) continue;
    r += image.pixels[i * 4];
    g += image.pixels[i * 4 + 1];
    b += image.pixels[i * 4 + 2];
    n++;
  }
  r /= n;
  g /= n;
  b /= n;
  final hi = max(r, max(g, b));
  final lo = min(r, min(g, b));
  if (hi == lo) return 0;
  final d = hi - lo;
  final h = hi == r
      ? ((g - b) / d) % 6
      : hi == g
      ? (b - r) / d + 2
      : (r - g) / d + 4;
  return (h * 60) % 360;
}
