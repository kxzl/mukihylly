import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/theme/photo_canvas.dart';

import '../helpers/fake_segmenter.dart';
import '../helpers/generated_mug.dart';

RgbaImage goodCutout() => GeneratedMug(
  canvasWidth: 400,
  canvasHeight: 400,
  left: 60,
  top: 50,
  bodyWidth: 200,
  bodyHeight: 260,
).build();

final File anyPhoto = File('/nonexistent/photo.jpg');

void main() {
  group('makeStandard', () {
    test('a good cutout becomes the normalized PNG', () async {
      final segmenter = FakeSegmenter(cutout: goodCutout());

      final result = await PhotoPipeline(segmenter).makeStandard(anyPhoto);

      expect(result, isA<PhotoReady>());
      expect((result as PhotoReady).png.sublist(1, 4), [0x50, 0x4E, 0x47]);
      expect(segmenter.cuts, 1);
    });

    test('an unavailable segmenter is a result, not a crash', () async {
      final result = await PhotoPipeline(FakeSegmenter.unavailable())
          .makeStandard(anyPhoto);

      expect(result, isA<PhotoUnavailable>());
    });

    test('a failed cutout is a result, not a crash', () async {
      final result = await PhotoPipeline(FakeSegmenter.failing())
          .makeStandard(anyPhoto);

      expect(result, isA<PhotoFailed>());
    });

    test('any other error from the segmenter is a failed cutout', () async {
      final result = await PhotoPipeline(
        FakeSegmenter(error: StateError('plugin broke')),
      ).makeStandard(anyPhoto);

      expect(result, isA<PhotoFailed>());
    });

    test('a refused mask is reported with its verdict', () async {
      final empty = RgbaImage.blank(100, 100);

      final result = await PhotoPipeline(FakeSegmenter(cutout: empty))
          .makeStandard(anyPhoto);

      expect(result, isA<PhotoRefused>());
      expect((result as PhotoRefused).verdict, MaskVerdict.tooSmall);
    });
  });

  group('useAsItIs', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('pipeline'));
    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('gives a canvas-sized opaque square', (tester) async {
      // A 300 by 200 opaque photo, written as a PNG file.
      final photo = RgbaImage.blank(300, 200);
      for (var i = 0; i < photo.pixels.length; i += 4) {
        photo.pixels.setRange(i, i + 4, const [30, 120, 200, 255]);
      }
      final file = File('${dir.path}/shot.png')
        ..writeAsBytesSync(encodePng(photo));

      final png = await tester.runAsync(
        () => PhotoPipeline(FakeSegmenter.unavailable()).useAsItIs(file),
      );

      expect(png, isNotNull);
      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png!);
        final image = (await codec.getNextFrame()).image;
        return (image.width, image.height);
      });
      expect(decoded!.$1, PhotoCanvas.size);
      expect(decoded.$2, PhotoCanvas.size);
    });

    testWidgets('a file that is not an image throws', (tester) async {
      final file = File('${dir.path}/bad.jpg')..writeAsStringSync('nope');

      final outcome = await tester.runAsync(() async {
        try {
          await PhotoPipeline(FakeSegmenter.unavailable()).useAsItIs(file);
          return null;
        } catch (e) {
          return e;
        }
      });

      expect(outcome, isNotNull);
    });
  });
}
