import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/normalize_photo.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/theme/photo_canvas.dart';

import '../helpers/generated_mug.dart';

const int size = PhotoCanvas.size;

GeneratedMug wide() => GeneratedMug(
  canvasWidth: 1000,
  canvasHeight: 800,
  left: 100,
  top: 250,
  bodyWidth: 560,
  bodyHeight: 240,
);

GeneratedMug tall() => GeneratedMug(
  canvasWidth: 1000,
  canvasHeight: 800,
  left: 300,
  top: 50,
  bodyWidth: 200,
  bodyHeight: 600,
);

GeneratedMug offCentre() => GeneratedMug(
  canvasWidth: 1000,
  canvasHeight: 800,
  left: 640,
  top: 480,
  bodyWidth: 240,
  bodyHeight: 260,
);

void main() {
  group('canvas', () {
    for (final (name, mug) in [
      ('wide', wide()),
      ('tall', tall()),
      ('off-centre', offCentre()),
    ]) {
      test('a $name mug comes out centred with the same margins', () {
        final out = normalizeToCanvas(mug.build());

        expect(out.width, size);
        expect(out.height, size);
        final (l, t, r, b) = alphaBox(out, minAlpha: 128)!;
        // Centred within 1 px.
        expect(((l + r + 1) / 2 - size / 2).abs(), lessThanOrEqualTo(1));
        expect(((t + b + 1) / 2 - size / 2).abs(), lessThanOrEqualTo(1));
        // The side that limits the size sits on the margin.
        final limiting = <int>[l, t, size - 1 - r, size - 1 - b]..sort();
        expect(limiting.first, closeTo(PhotoCanvas.margin, 2));
        // Nothing is closer to the edge than the margin.
        expect(limiting.first, greaterThanOrEqualTo(PhotoCanvas.margin - 2));
      });
    }

    test('mugs of different sizes give the same canvas size', () {
      final sizes = {
        for (final m in [wide(), tall(), offCentre()])
          normalizeToCanvas(m.build()).pixels.length,
      };

      expect(sizes, {size * size * 4});
    });
  });

  group('exposure and colour', () {
    test('a dark and a bright copy of one mug end up equally bright', () {
      GeneratedMug copy(double light) => GeneratedMug(
        canvasWidth: 600,
        canvasHeight: 600,
        left: 100,
        top: 100,
        bodyWidth: 300,
        bodyHeight: 350,
        light: light,
      );

      final dark = normalizeToCanvas(copy(0.8).build());
      final bright = normalizeToCanvas(copy(1.25).build());

      expect((meanLuma(dark) - meanLuma(bright)).abs(), lessThan(0.05));
    });

    test('a strongly coloured mug keeps its hue', () {
      for (final color in [
        [0.8, 0.15, 0.15],
        [0.9, 0.5, 0.1],
        [0.15, 0.3, 0.75],
      ]) {
        final photo = GeneratedMug(
          canvasWidth: 600,
          canvasHeight: 600,
          left: 100,
          top: 100,
          bodyWidth: 300,
          bodyHeight: 350,
          color: color,
        ).build();

        final out = normalizeToCanvas(photo);

        final shift = (meanHue(out) - meanHue(photo)).abs();
        expect(shift, lessThan(6), reason: '$color');
      }
    });

    test('a white mug stays white and is not darkened', () {
      final photo = GeneratedMug(
        canvasWidth: 600,
        canvasHeight: 600,
        left: 100,
        top: 100,
        bodyWidth: 300,
        bodyHeight: 350,
        color: [0.97, 0.96, 0.94],
      ).build();

      final out = normalizeToCanvas(photo);

      expect(meanLuma(out), greaterThanOrEqualTo(meanLuma(photo) - 0.02));
      expect(meanLuma(out), greaterThan(0.75));
    });
  });

  group('transparency and shadow', () {
    test('the background is transparent and there is a soft shadow below', () {
      final out = normalizeToCanvas(tall().build());
      final (l, t, r, b) = alphaBox(out)!;
      final midX = (l + r) ~/ 2;

      expect(out.alphaAt(0, 0), 0);
      expect(out.alphaAt(size - 1, 0), 0);
      expect(out.alphaAt(0, size - 1), 0);
      expect(out.alphaAt(size - 1, size - 1), 0);
      // Above the mug and beside it: nothing at all.
      for (var y = 0; y < t; y++) {
        for (var x = 0; x < size; x++) {
          expect(out.alphaAt(x, y), 0, reason: 'x $x y $y');
        }
      }
      expect(out.alphaAt(l - 8, (t + b) ~/ 2), 0);
      // Just under the foot: a faint, partly see-through shadow.
      final under = out.alphaAt(midX, b + 2);
      expect(under, inInclusiveRange(15, 120));
      // It fades to nothing further down, before the edge of the canvas.
      expect(out.alphaAt(midX, size - 1), 0);
      expect(out.alphaAt(midX, b + 6), greaterThan(out.alphaAt(midX, b + 24)));
    });

    test('outside the mug there is only shadow: faint and below the foot', () {
      final out = normalizeToCanvas(wide().build());
      final (l, t, r, b) = alphaBox(out, minAlpha: 128)!;
      final limit = (PhotoCanvas.shadowOpacity * 255).ceil() + 1;

      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final inMug = x >= l - 1 && x <= r + 1 && y >= t - 1 && y <= b + 1;
          if (inMug) continue;
          final a = out.alphaAt(x, y);
          expect(a, lessThanOrEqualTo(limit), reason: 'x $x y $y');
          // The shadow never reaches above the middle of the mug's foot.
          if (a > 0) expect(y, greaterThan(b - 30), reason: 'x $x y $y');
        }
      }
    });

    test('a small hole in the body is filled, the handle gap stays open', () {
      final mug = GeneratedMug(
        canvasWidth: 600,
        canvasHeight: 600,
        left: 100,
        top: 100,
        bodyWidth: 300,
        bodyHeight: 350,
        holes: [(180, 200, 6)],
      );
      final photo = mug.build();
      expect(photo.alphaAt(183, 203), 0);

      final out = normalizeToCanvas(photo);

      // Map the hole and the gap into the canvas.
      final (l, t, r, b) = alphaBox(out)!;
      final (bl, bt, br, bb) = mug.box;
      final scale = (b - t + 1) / (bb - bt);
      int mapX(int x) => (l + (x - bl) * scale).round();
      int mapY(int y) => (t + (y - bt) * scale).round();
      expect(out.alphaAt(mapX(183), mapY(203)), greaterThanOrEqualTo(250));
      final (gx, gy) = mug.handleGap;
      expect(out.alphaAt(mapX(gx), mapY(gy)), 0);
      expect(br, greaterThan(0));
    });
  });

  group('bad input', () {
    test('an all-transparent picture is refused with a clear error', () {
      expect(
        () => normalizeToCanvas(RgbaImage.blank(50, 50)),
        throwsA(isA<NormalizeFailed>()),
      );
    });

    test('a picture with only faint alpha is refused too', () {
      final faint = RgbaImage.blank(10, 10);
      for (var i = 3; i < faint.pixels.length; i += 4) {
        faint.pixels[i] = PhotoCanvas.alphaThreshold;
      }

      expect(() => normalizeToCanvas(faint), throwsA(isA<NormalizeFailed>()));
    });

    test('a one-pixel mug does not crash', () {
      final dot = RgbaImage.blank(20, 20);
      final i = (10 * 20 + 10) * 4;
      dot.pixels.setRange(i, i + 4, [200, 50, 50, 255]);

      final out = normalizeToCanvas(dot);

      expect(out.width, size);
      expect(alphaBox(out), isNotNull);
    });
  });

  group('use the photo as it is', () {
    test('centre-crops to a square, scales to the canvas, no shadow', () async {
      // 800 by 600: 100 px red bands on the left and right, blue between.
      final photo = RgbaImage.blank(800, 600);
      for (var y = 0; y < 600; y++) {
        for (var x = 0; x < 800; x++) {
          final i = (y * 800 + x) * 4;
          final red = x < 100 || x >= 700;
          photo.pixels.setRange(i, i + 4, [
            red ? 255 : 0,
            0,
            red ? 0 : 255,
            255,
          ]);
        }
      }

      final out = squareToCanvas(photo);

      expect(out.width, size);
      expect(out.height, size);
      for (var i = 0; i < size * size; i++) {
        expect(out.pixels[i * 4 + 3], 255);
        // The crop starts at x = 100, so no red survives.
        expect(out.pixels[i * 4], lessThan(8));
      }
      final bytes = await squarePhoto(photo);
      expect(bytes.length, greaterThan(100));
    });
  });

  test('"as it is" puts a see-through picture on white', () {
    final picture = RgbaImage.blank(100, 100);
    for (var y = 30; y < 70; y++) {
      for (var x = 30; x < 70; x++) {
        picture.pixels.setRange(
          (y * 100 + x) * 4,
          (y * 100 + x) * 4 + 4,
          // The left half is half see-through.
          x < 50 ? const [200, 0, 0, 128] : const [200, 0, 0, 255],
        );
      }
    }
    final out = squareToCanvas(picture);
    List<int> at(double x, double y) {
      final i = ((y * size).floor() * size + (x * size).floor()) * 4;
      return out.pixels.sublist(i, i + 4);
    }

    expect(at(0.02, 0.02), [255, 255, 255, 255]);
    expect(at(0.6, 0.5), [200, 0, 0, 255]);
    expect(at(0.4, 0.5), [
      closeTo(227, 1),
      closeTo(127, 1),
      closeTo(127, 1),
      255,
    ]);
  });

  group('PNG', () {
    testWidgets('the encoder output decodes to the same pixels', (
      tester,
    ) async {
      final pixels = Uint8List(32 * 24 * 4);
      for (var y = 0; y < 24; y++) {
        for (var x = 0; x < 32; x++) {
          final i = (y * 32 + x) * 4;
          pixels[i] = x * 8;
          pixels[i + 1] = y * 10;
          pixels[i + 2] = (x * y) % 256;
          pixels[i + 3] = x < 4 ? 0 : 255 - y * 5;
          if (pixels[i + 3] == 0) pixels[i] = pixels[i + 1] = pixels[i + 2] = 0;
        }
      }
      final png = encodePng(RgbaImage(32, 24, pixels));

      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png);
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData();
        return (frame.image.width, frame.image.height, data!);
      });

      expect(decoded!.$1, 32);
      expect(decoded.$2, 24);
      // The engine may premultiply: compare opaque pixels only.
      for (var y = 0; y < 24; y++) {
        for (var x = 4; x < 32; x++) {
          final i = (y * 32 + x) * 4;
          if (pixels[i + 3] != 255) continue;
          expect(decoded.$3.getUint8(i), pixels[i]);
          expect(decoded.$3.getUint8(i + 1), pixels[i + 1]);
          expect(decoded.$3.getUint8(i + 2), pixels[i + 2]);
        }
      }
    });

    test('a normalized mug is well under 150 KB', () {
      final bytes = encodePng(normalizeToCanvas(wide().build()));

      expect(bytes.length, lessThan(150 * 1024));
    });
  });
}
