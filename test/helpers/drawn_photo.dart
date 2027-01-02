import 'dart:math';

import 'package:mukihylly/logic/rgba_image.dart';

const black = [20, 20, 20];

const _w = 300;
const _h = 400;

void _fill(RgbaImage image, Rectangle<int> at, List<int> rgb) {
  for (var y = max(0, at.top); y < min(image.height, at.bottom); y++) {
    for (var x = max(0, at.left); x < min(image.width, at.right); x++) {
      final p = (y * image.width + x) * 4;
      image.pixels.setRange(p, p + 4, [...rgb, 255]);
    }
  }
}

// A body and a handle, the two with an opening between them.
List<Rectangle<int>> _mug(int left) => [
  Rectangle(left, 120, 150, 170),
  Rectangle(left + 150, 150, 50, 20),
  Rectangle(left + 180, 150, 20, 100),
  Rectangle(left + 150, 230, 50, 20),
];

/// A drawn photo of a mug with a striped print on [paper], 300 x 400. All
/// edges are crisp. [left] 0 puts the mug against the edge.
RgbaImage drawnPhoto({
  List<int> paper = const [232, 232, 228],
  List<int> mug = const [200, 40, 40],
  List<int>? stripes,
  int left = 50,
}) {
  final image = RgbaImage.blank(_w, _h);
  _fill(image, const Rectangle(0, 0, _w, _h), paper);
  for (final part in _mug(left)) {
    _fill(image, part, mug);
  }
  // A print in the mug's colour turned over, so a white mug has one too.
  final print = stripes ?? [for (final c in mug) c > 210 ? c : 255 - c];
  for (var x = left + 30; x < left + 120; x += 24) {
    _fill(image, Rectangle(x, 160, 12, 90), print);
  }
  return image;
}

/// The cut-out that goes with [drawnPhoto], and a [second] thing beside it.
RgbaImage drawnCutout({int left = 50, Rectangle<int>? second}) {
  final image = RgbaImage.blank(_w, _h);
  for (final part in [..._mug(left), ?second]) {
    _fill(image, part, black);
  }
  return image;
}

/// [src] with every pixel the mean of [radius] pixels to each side.
RgbaImage boxBlur(RgbaImage src, int radius, {bool vertical = true}) {
  RgbaImage pass(RgbaImage from, int dx, int dy) {
    final out = RgbaImage.blank(from.width, from.height);
    for (var y = 0; y < from.height; y++) {
      for (var x = 0; x < from.width; x++) {
        for (var c = 0; c < 4; c++) {
          var sum = 0;
          for (var k = -radius; k <= radius; k++) {
            final xx = (x + k * dx).clamp(0, from.width - 1);
            final yy = (y + k * dy).clamp(0, from.height - 1);
            sum += from.pixels[(yy * from.width + xx) * 4 + c];
          }
          out.pixels[(y * from.width + x) * 4 + c] = sum ~/ (2 * radius + 1);
        }
      }
    }
    return out;
  }

  final across = pass(src, 1, 0);
  return vertical ? pass(across, 0, 1) : across;
}

/// [src] with sensor noise of the given [sigma], the same on the three
/// colours, the same every run.
RgbaImage withNoise(RgbaImage src, [double sigma = 2]) {
  final random = Random(1);
  final out = RgbaImage.blank(src.width, src.height);
  for (var p = 0; p < src.pixels.length; p += 4) {
    final noise =
        sigma *
        sqrt(-2 * log(1 - random.nextDouble())) *
        cos(2 * pi * random.nextDouble());
    for (var c = 0; c < 3; c++) {
      out.pixels[p + c] = (src.pixels[p + c] + noise).round().clamp(0, 255);
    }
    out.pixels[p + 3] = src.pixels[p + 3];
  }
  return out;
}
