import 'dart:typed_data';

import 'rgba_image.dart';

/// What the mask check says about a cutout.
enum MaskVerdict {
  /// One solid mug of a believable size.
  ok,

  /// Nothing, or a speck: the cutout found no mug (a white mug on white).
  tooSmall,

  /// Nearly the whole frame: the cutout took the background too.
  tooLarge,

  /// Split into many pieces: a hand in frame, a mug lost in clutter.
  scattered,
}

/// Limits of the mask check, as shares of the picture.
abstract final class MaskLimits {
  /// Alpha (0 to 255) above which a pixel is mug.
  static const int solid = 128;

  /// A mask smaller than this share of the picture is refused. A guided photo
  /// has the mug in the outline, which fills far more than this.
  static const double smallest = 0.04;

  /// A mask larger than this share of the picture is refused.
  static const double largest = 0.88;

  /// The biggest piece must hold at least this share of all mask pixels. A
  /// handle that came loose is a small piece; a hand is a big second one.
  static const double mainPiece = 0.8;
}

/// Judges the alpha of [cutout]: is it one solid mug, or should the user
/// retake the photo? Pure and synchronous; the caller runs it off the UI
/// thread together with the cutout work.
MaskVerdict checkMask(RgbaImage cutout) {
  final w = cutout.width;
  final h = cutout.height;
  final px = cutout.pixels;
  final solid = Uint8List(w * h);
  var count = 0;
  for (var i = 0; i < w * h; i++) {
    if (px[i * 4 + 3] > MaskLimits.solid) {
      solid[i] = 1;
      count++;
    }
  }
  final share = count / (w * h);
  if (count == 0 || share < MaskLimits.smallest) return MaskVerdict.tooSmall;
  if (share > MaskLimits.largest) return MaskVerdict.tooLarge;

  // The biggest connected piece (pieces touch at corners too).
  var biggest = 0;
  final stack = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (solid[start] != 1) continue;
    var size = 0;
    stack.add(start);
    solid[start] = 2;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      size++;
      final x = i % w;
      final y = i ~/ w;
      for (var dy = -1; dy <= 1; dy++) {
        final ny = y + dy;
        if (ny < 0 || ny >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx;
          if (nx < 0 || nx >= w) continue;
          final j = ny * w + nx;
          if (solid[j] == 1) {
            solid[j] = 2;
            stack.add(j);
          }
        }
      }
    }
    if (size > biggest) biggest = size;
  }
  return biggest / count < MaskLimits.mainPiece
      ? MaskVerdict.scattered
      : MaskVerdict.ok;
}
