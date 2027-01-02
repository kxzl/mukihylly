import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/photo_checks.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import '../helpers/drawn_photo.dart';

PhotoReport check(RgbaImage picture, {RgbaImage? cutout}) =>
    checkPhoto(width: 3000, height: 4000, picture: picture, cutout: cutout);

List<PhotoFinding> findings(RgbaImage picture, {RgbaImage? cutout}) =>
    check(picture, cutout: cutout).findings;

void main() {
  test('a good photo has no finding', () {
    final report = check(drawnPhoto(), cutout: drawnCutout());
    expect(report.findings, isEmpty);
    expect(report.blocked, isFalse);
    expect(report.sharpness, greaterThan(0.8));
    expect(report.mask, MaskVerdict.ok);
    expect(report.background!.ok, isTrue);
  });

  test('black, white and patterned mugs on white paper are all fine', () {
    for (final mug in const [
      [25, 25, 28],
      [250, 250, 250],
      [40, 90, 180],
    ]) {
      expect(findings(drawnPhoto(mug: mug)), isEmpty, reason: '$mug');
    }
  });

  test('a short side under the limit blocks, and nothing else is said', () {
    PhotoReport at(int w, int h) => checkPhoto(
      width: w,
      height: h,
      picture: drawnPhoto(paper: black),
    );
    expect(at(4000, 1499).findings, [PhotoFinding.tooSmall]);
    expect(at(1499, 4000).blocked, isTrue);
    expect(at(1500, 1500).findings, isNot(contains(PhotoFinding.tooSmall)));
  });

  test('only a small photo blocks', () {
    expect(PhotoFinding.values.where((f) => f.blocks), [PhotoFinding.tooSmall]);
  });

  test('a blurred photo is blurred, a slightly soft one is not', () {
    final soft = check(boxBlur(drawnPhoto(), 1));
    expect(soft.findings, isEmpty, reason: '${soft.sharpness}');
    final blurred = check(boxBlur(drawnPhoto(), 3));
    expect(blurred.findings, [PhotoFinding.blurred]);
  });

  group('with sensor noise', () {
    const white = [250, 250, 250];
    const blue = [40, 60, 120];
    for (final sigma in const [1.0, 2.5]) {
      test('of $sigma, sharp white mugs are not called blurred', () {
        final striped = drawnPhoto(mug: white, stripes: blue);
        final plain = drawnPhoto(mug: white);
        // Wood grain: soft bands of a few levels.
        final wood = drawnPhoto(paper: const [190, 160, 120], mug: white);
        for (var p = 0; p < wood.pixels.length; p += 4) {
          if (wood.pixels[p] != 190) continue;
          final grain = (p ~/ 4 % wood.width) ~/ 7 % 3 * 6;
          for (var c = 0; c < 3; c++) {
            wood.pixels[p + c] -= grain;
          }
        }
        for (final picture in [striped, plain, wood]) {
          expect(
            findings(withNoise(picture, sigma)),
            isNot(contains(PhotoFinding.blurred)),
            reason: '${check(withNoise(picture, sigma)).sharpness}',
          );
        }
      });
    }

    test('a blur of sigma 3 is still caught', () {
      // A box of radius 5 has a sigma of 3.2.
      final picture = drawnPhoto(mug: white, stripes: blue);
      expect(findings(withNoise(boxBlur(picture, 5))), [PhotoFinding.blurred]);
    });
  });

  test('a camera moved sideways is caught', () {
    expect(findings(boxBlur(drawnPhoto(), 8, vertical: false)), [
      PhotoFinding.blurred,
    ]);
  });

  test('a picture with no clear edge is not called blurred', () {
    final report = check(boxBlur(drawnPhoto(mug: const [220, 220, 220]), 3));
    expect(report.sharpness, isNull);
    expect(report.findings, isEmpty);
  });

  test('the sharpness is the mug\'s, not the background\'s', () {
    // A crisp spoon beside a blurred mug.
    final picture = boxBlur(drawnPhoto(), 4);
    for (var y = 20; y < 380; y++) {
      for (var x = 20; x < 26; x++) {
        picture.pixels.setRange(
          (y * picture.width + x) * 4,
          (y * picture.width + x) * 4 + 3,
          black,
        );
      }
    }
    expect(check(picture, cutout: drawnCutout()).findings, [
      PhotoFinding.blurred,
    ]);
  });

  test('a black mug on a black cloth is told about both', () {
    final report = check(
      drawnPhoto(paper: const [35, 35, 38], mug: const [80, 78, 75]),
    );
    expect(report.findings, [
      PhotoFinding.tooDark,
      PhotoFinding.backgroundDark,
    ]);
  });

  test('transparent pixels count as white', () {
    final picture = drawnPhoto(paper: const [0, 0, 0]);
    for (var p = 0; p < picture.pixels.length; p += 4) {
      if (picture.pixels[p] == 0) picture.pixels[p + 3] = 0;
    }
    final report = check(picture);
    expect(report.findings, isEmpty);
    expect(report.background!.red, closeTo(255, 0.5));
  });

  test('a black table under a white mug is a dark background, not a dark '
      'photo', () {
    final picture = drawnPhoto(paper: black, mug: const [240, 240, 240]);
    expect(findings(picture), [PhotoFinding.backgroundDark]);
  });

  test('a coloured cloth', () {
    expect(findings(drawnPhoto(paper: const [150, 220, 160])), [
      PhotoFinding.backgroundColoured,
    ]);
  });

  test('a striped cloth', () {
    final picture = drawnPhoto();
    for (var y = 0; y < picture.height; y++) {
      for (var x = 0; x < picture.width; x++) {
        if (x ~/ 10 % 3 == 0 && (x < 60 || x >= 240)) {
          picture.pixels.fillRange(
            (y * picture.width + x) * 4,
            (y * picture.width + x) * 4 + 3,
            140,
          );
        }
      }
    }
    expect(findings(picture), [PhotoFinding.backgroundBusy]);
  });

  test('a mug cut off by the frame does not hide the busy edge', () {
    final cut = drawnCutout(left: 0);
    expect(borderShare(cut), greaterThan(PhotoCheckLimits.maxBorderShare));
    expect(findings(drawnPhoto(left: 0), cutout: cut), [
      PhotoFinding.backgroundBusy,
      PhotoFinding.mugCutOff,
    ]);
  });

  test('a second mug', () {
    final report = check(
      drawnPhoto(),
      cutout: drawnCutout(second: const Rectangle(20, 20, 80, 90)),
    );
    expect(report.findings, [PhotoFinding.severalThings]);
    expect(report.mask, MaskVerdict.scattered);
  });

  test('a cut-out of nothing or of everything says nothing', () {
    for (final cut in [
      RgbaImage.blank(300, 400),
      drawnCutout(left: 0, second: const Rectangle(0, 0, 300, 400)),
    ]) {
      expect(findings(drawnPhoto(), cutout: cut), isEmpty);
    }
  });

  test('without a cut-out the whole-mug checks are left out', () {
    final report = check(drawnPhoto(left: 0));
    expect(report.mask, isNull);
    expect(report.findings, isNot(contains(PhotoFinding.mugCutOff)));
  });

  group('the background verdict of the desktop tool', () {
    final data = jsonDecode(
      File('test/fixtures/photo_background.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final w = data['width'] as int;
    final h = data['height'] as int;
    for (final fx in (data['fixtures'] as List).cast<Map<String, dynamic>>()) {
      test(fx['name'] as String, () {
        final picture = RgbaImage.blank(w, h);
        void fill(int x0, int y0, int rw, int rh, List<int> rgb) {
          for (var y = y0; y < min(h, y0 + rh); y++) {
            for (var x = x0; x < min(w, x0 + rw); x++) {
              picture.pixels.setRange((y * w + x) * 4, (y * w + x) * 4 + 4, [
                ...rgb,
                255,
              ]);
            }
          }
        }

        fill(0, 0, w, h, (fx['background'] as List).cast<int>());
        for (final r in fx['rects'] as List) {
          final v = (r as List).cast<int>();
          fill(v[0], v[1], v[2], v[3], v.sublist(4));
        }
        final ramp = fx['ramp'] as int;
        for (var i = 0; i < picture.pixels.length; i += 4) {
          final fall = ramp * (i ~/ 4 % w) ~/ (w - 1);
          for (var c = 0; c < 3; c++) {
            picture.pixels[i + c] = max(0, picture.pixels[i + c] - fall);
          }
        }

        final fit = fitBackground(picture);
        final want = fx['expect'] as Map<String, dynamic>;
        expect(fit.plainShare, closeTo(want['share'] as num, 0.005));
        expect(fit.busy, want['busy']);
        expect(fit.dark, want['dark']);
        expect(fit.coloured, want['coloured']);
      });
    }
  });
}
