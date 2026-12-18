import 'dart:typed_data';

import 'package:mukihylly/logic/rgba_image.dart';

/// Three small invented cut-outs for the parity tests, the same pixels as
/// `fixture(k)` in `tools/recognition/recog/fixtures.py` (integer geometry
/// only). No catalog art.
RgbaImage recognitionFixture(int k) {
  final px = Uint8List(512 * 512 * 4);
  void put(int x, int y, int r, int g, int b, int a) {
    final i = (y * 512 + x) * 4;
    px[i] = r;
    px[i + 1] = g;
    px[i + 2] = b;
    px[i + 3] = a;
  }

  for (var y = 27; y < 477; y++) {
    for (var x = 35; x < 485; x++) {
      put(x, y, 46, 40, 56, 97);
    }
  }
  for (var y = 20; y < 470; y++) {
    for (var x = 30; x < 480; x++) {
      final edge = [
        x - 30,
        479 - x,
        y - 20,
        469 - y,
      ].reduce((a, b) => a < b ? a : b);
      final g = (x * 7 + y * 13) % 5 - 2;
      put(x, y, 233 + g, 225 + g, 207 + g, edge >= 2 ? 255 : 128);
    }
  }
  for (var y = 110; y < 420; y++) {
    for (var x = 140; x < 370; x++) {
      final (r, g, b) = _body(k, x, y);
      put(x, y, r, g, b, 255);
    }
  }
  for (var y = 160; y < 330; y++) {
    for (var x = 370; x < 430; x++) {
      final r2 = (x - 370) * (x - 370) + (y - 245) * (y - 245);
      if (55 * 55 >= r2 && r2 >= 32 * 32) {
        if (k != 1) {
          put(x, y, 200, 200, 205, 255);
        } else {
          put(x, y, 230, 80, 70, 255);
        }
      }
    }
  }
  return RgbaImage(512, 512, px);
}

(int, int, int) _body(int k, int x, int y) {
  if (k == 0) {
    return y >= 200 && y < 245 ? (240, 200, 40) : (30, 140, 150);
  }
  if (k == 1) {
    final dx = (x - 140) % 46 - 23;
    final dy = (y - 110) % 46 - 23;
    return dx * dx + dy * dy < 100 ? (245, 245, 240) : (200, 50, 50);
  }
  return (30 + (y - 110) ~/ 3, 90 + (x - 140) ~/ 4, 170 - (y - 110) ~/ 4);
}
