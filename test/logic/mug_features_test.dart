import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mug_features.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import '../helpers/recognition_fixtures.dart';

/// What Python makes of the same three invented cut-outs
/// (`tools/recognition/recog/make_parity.py`). The picture hash, the mask, the
/// histogram and the network input do not depend on the model.
List<Map<String, dynamic>> _expected() {
  final doc = jsonDecode(
    File('test/fixtures/recognition/parity.json').readAsStringSync(),
  );
  return [for (final f in doc['fixtures'] as List) f as Map<String, dynamic>];
}

List<double> _list(Object? v) => [
  for (final x in v as List) (x as num).toDouble(),
];

void main() {
  final expected = _expected();

  for (var k = 0; k < 3; k++) {
    group('fixture $k', () {
      final image = recognitionFixture(k);
      final want = expected[k];

      test('the Dart drawing is the Python drawing', () {
        expect(sha256.convert(image.pixels).toString(), want['sha256']);
      });

      test('mug mask has the same size as in Python', () {
        final mask = MugFeatures.mugMask(image);
        final n = mask.fold<int>(0, (a, b) => a + b);
        expect(n, want['mask_pixels']);
      });

      test('colour histogram matches Python', () {
        final rgb = MugFeatures.compositeWhite(image);
        final hist = MugFeatures.hsvHistogram(rgb, MugFeatures.mugMask(image));
        final w = _list(want['hist']);
        expect(hist.length, 192);
        var worst = 0.0;
        for (var i = 0; i < 192; i++) {
          worst = max(worst, (hist[i] - w[i]).abs());
        }
        expect(worst, lessThan(1e-5));
      });

      test('network input matches Python (area resize, mean, std)', () {
        final t = MugFeatures.tensor(MugFeatures.compositeWhite(image));
        expect(t.length, 3 * 224 * 224);
        final means = _list(want['tensor_mean']);
        for (var c = 0; c < 3; c++) {
          var sum = 0.0;
          for (var i = 0; i < 224 * 224; i++) {
            sum += t[c * 224 * 224 + i];
          }
          expect(sum / (224 * 224), closeTo(means[c], 2e-3));
        }
        final samples = _list(want['tensor_samples']);
        var mean = 0.0, worst = 0.0;
        for (var s = 0; s < samples.length; s++) {
          final d = (t[s * 997] - samples[s]).abs();
          mean += d / samples.length;
          worst = max(worst, d);
        }
        // One grey level is 0.078 in these units: a rounding flip at most.
        expect(mean, lessThan(0.005));
        expect(worst, lessThan(0.1));
      });
    });
  }

  group('MugFeatures', () {
    test('a picture that is not 512x512 is refused', () {
      expect(
        () => MugFeatures.compositeWhite(RgbaImage.blank(100, 100)),
        throwsA(isA<MatcherException>()),
      );
    });

    test('transparent pixels turn white, opaque ones keep their colour', () {
      final px = Uint8List(512 * 512 * 4);
      px.setRange(0, 4, [10, 20, 30, 255]);
      px.setRange(4, 8, [10, 20, 30, 0]);
      px.setRange(8, 12, [100, 100, 100, 128]);
      final rgb = MugFeatures.compositeWhite(RgbaImage(512, 512, px));
      expect(rgb.sublist(0, 3), [10, 20, 30]);
      expect(rgb.sublist(3, 6), [255, 255, 255]);
      expect(rgb.sublist(6, 9), [177, 177, 177]);
    });

    test('a flat picture stays flat after the area resize', () {
      final rgb = Uint8List(512 * 512 * 3)..fillRange(0, 512 * 512 * 3, 77);
      final small = MugFeatures.areaResize(rgb);
      expect(small.length, 224 * 224 * 3);
      expect(small.every((v) => v == 77), isTrue);
    });

    test('combine gives a vector of length 1 and 576 values', () {
      final cls = Float32List(384)..[3] = 2.0;
      final hist = Float32List(192)..[5] = 1.0;
      final v = MugFeatures.combine(cls, hist);
      expect(v.length, 576);
      expect(v.fold<double>(0, (a, b) => a + b * b), closeTo(1, 1e-5));
      expect(v[384 + 5] / v[3], closeTo(0.3 / 1.0, 1e-5));
    });

    test('a picture of only paper keeps the solid pixels as the mug', () {
      final px = Uint8List(512 * 512 * 4);
      for (var i = 0; i < 512 * 512; i++) {
        px.setRange(i * 4, i * 4 + 4, [233, 225, 207, 255]);
      }
      final mask = MugFeatures.mugMask(RgbaImage(512, 512, px));
      expect(mask.every((v) => v == 1), isTrue);
    });
  });
}
