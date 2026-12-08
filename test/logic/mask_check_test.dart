import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/rgba_image.dart';

const int side = 100;

/// A 100 by 100 cutout with the given solid rectangles (left, top, width,
/// height), everything else transparent.
RgbaImage mask(List<(int, int, int, int)> rects, {int alpha = 255}) {
  final image = RgbaImage.blank(side, side);
  for (final (l, t, w, h) in rects) {
    for (var y = t; y < t + h; y++) {
      for (var x = l; x < l + w; x++) {
        final i = (y * side + x) * 4;
        image.pixels.setRange(i, i + 4, [120, 90, 60, alpha]);
      }
    }
  }
  return image;
}

void main() {
  test('one solid blob of a believable size passes', () {
    expect(checkMask(mask([(25, 20, 50, 60)])), MaskVerdict.ok);
  });

  test('a mug with a handle that came loose still passes', () {
    expect(
      checkMask(mask([(20, 20, 45, 60), (68, 35, 8, 25)])),
      MaskVerdict.ok,
    );
  });

  test('an empty mask is refused as too small', () {
    expect(checkMask(RgbaImage.blank(side, side)), MaskVerdict.tooSmall);
  });

  test('a speck is refused as too small', () {
    expect(checkMask(mask([(40, 40, 10, 10)])), MaskVerdict.tooSmall);
  });

  test('a nearly full-frame mask is refused as too large', () {
    expect(checkMask(mask([(2, 2, 96, 96)])), MaskVerdict.tooLarge);
  });

  test('a scatter of pieces is refused', () {
    final pieces = [
      for (var i = 0; i < 4; i++)
        for (var j = 0; j < 4; j++) (i * 25 + 5, j * 25 + 5, 12, 12),
    ];

    expect(checkMask(mask(pieces)), MaskVerdict.scattered);
  });

  test('a mug and a second big piece (a hand) are refused', () {
    expect(
      checkMask(mask([(5, 20, 40, 50), (60, 20, 35, 50)])),
      MaskVerdict.scattered,
    );
  });

  test('faint alpha does not count as mug', () {
    expect(
      checkMask(mask([(25, 20, 50, 60)], alpha: 100)),
      MaskVerdict.tooSmall,
    );
  });

  test('pieces that touch at a corner are one piece', () {
    expect(
      checkMask(mask([(10, 10, 40, 40), (50, 50, 40, 40)])),
      MaskVerdict.ok,
    );
  });
}
