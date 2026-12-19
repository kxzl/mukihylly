import 'dart:io';
import 'dart:typed_data';

import '../logic/rgba_image.dart';
import '../logic/subject_segmenter.dart';
import 'photo_decode.dart';

/// A cut-out with no model, for development on an emulator that cannot
/// download the Google model: a photo that already has transparent pixels (a
/// catalog cut-out) is returned as it is; a photo on a near-white background
/// (a product shot) loses that background, flooded in from its edges; any
/// other photo gets an oval mask in the middle, standing in for a mug. Turn it on in a debug build with
/// `--dart-define=MATCHER=fake` (together with the fake matcher). Never part of
/// a release.
class FakeSubjectSegmenter implements SubjectSegmenter {
  const FakeSubjectSegmenter();

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> release() async {}

  @override
  Future<Cutout> cut(File photo) async {
    final ui = await decodeScaled(photo, maxSide: 768);
    final RgbaImage image;
    try {
      image = await toRgba(ui);
    } finally {
      ui.dispose();
    }
    final px = image.pixels;
    var transparent = false;
    for (var i = 3; i < px.length; i += 4) {
      if (px[i] < 250) {
        transparent = true;
        break;
      }
    }
    if (transparent) return Cutout(image);
    final w = image.width;
    final h = image.height;
    if (_floodWhite(px, w, h) > w * h ~/ 20) return Cutout(image);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final dx = (x - w / 2) / (w * 0.3);
        final dy = (y - h / 2) / (h * 0.3);
        if (dx * dx + dy * dy > 1) px[(y * w + x) * 4 + 3] = 0;
      }
    }
    return Cutout(image);
  }

  /// Makes the near-white pixels connected to the frame transparent and
  /// returns how many there were.
  static int _floodWhite(Uint8List px, int w, int h) {
    bool white(int i) =>
        px[i * 4] > 232 && px[i * 4 + 1] > 232 && px[i * 4 + 2] > 232;
    final seen = Uint8List(w * h);
    final stack = <int>[];
    void push(int x, int y) {
      final i = y * w + x;
      if (seen[i] == 0 && white(i)) {
        seen[i] = 1;
        stack.add(i);
      }
    }

    for (var x = 0; x < w; x++) {
      push(x, 0);
      push(x, h - 1);
    }
    for (var y = 0; y < h; y++) {
      push(0, y);
      push(w - 1, y);
    }
    var count = 0;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      px[i * 4 + 3] = 0;
      count++;
      final x = i % w;
      final y = i ~/ w;
      if (x > 0) push(x - 1, y);
      if (x < w - 1) push(x + 1, y);
      if (y > 0) push(x, y - 1);
      if (y < h - 1) push(x, y + 1);
    }
    return count;
  }
}
