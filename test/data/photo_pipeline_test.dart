import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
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

  group('a cutout that never ends', () {
    test('times out into "too slow" and frees the native segmenter', () async {
      final segmenter = _HangingSegmenter();

      final result = await PhotoPipeline(
        segmenter,
        cutTimeout: const Duration(milliseconds: 30),
      ).makeStandard(anyPhoto);

      expect(result, isA<PhotoTimedOut>());
      expect(segmenter.cuts, 1);
      expect(segmenter.releases, 1);
    });
  });

  group('diagnostics', () {
    test(
      'a good cutout records the photo, the cutout and the timings',
      () async {
        final d = CaptureDiagnostics();
        final dir = Directory.systemTemp.createTempSync('diag');
        addTearDown(() => dir.deleteSync(recursive: true));
        final photo = File('${dir.path}/shot.png')
          ..writeAsBytesSync(encodePng(RgbaImage.blank(30, 20)));

        await PhotoPipeline(
          FakeSegmenter(cutout: goodCutout()),
          diagnostics: d,
        ).makeStandard(photo);

        expect(d.values['photo'], startsWith('30x20, '));
        expect(d.values['cutout'], 'ok 400x400');
        expect(d.values['cutout time'], endsWith(' ms'));
        expect(d.values['pipeline time'], endsWith(' ms'));
      },
    );

    test('an unavailable segmenter records its reason', () async {
      final d = CaptureDiagnostics();

      await PhotoPipeline(
        FakeSegmenter.unavailable(),
        diagnostics: d,
      ).makeStandard(anyPhoto);

      expect(d.values['cutout'], 'unavailable: fake');
      expect(d.values['photo'], startsWith('unreadable'));
    });

    test('a failed cutout and a refused mask are recorded', () async {
      final failed = CaptureDiagnostics();
      await PhotoPipeline(
        FakeSegmenter.failing(),
        diagnostics: failed,
      ).makeStandard(anyPhoto);
      expect(failed.values['cutout'], 'failed: fake');

      final refused = CaptureDiagnostics();
      await PhotoPipeline(
        FakeSegmenter(cutout: RgbaImage.blank(100, 100)),
        diagnostics: refused,
      ).makeStandard(anyPhoto);
      expect(refused.values['cutout'], 'mask refused: tooSmall');
    });

    test('a timeout is recorded', () async {
      final d = CaptureDiagnostics();

      await PhotoPipeline(
        _HangingSegmenter(),
        cutTimeout: const Duration(milliseconds: 30),
        diagnostics: d,
      ).makeStandard(anyPhoto);

      expect(d.values['cutout'], startsWith('timed out'));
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

/// A segmenter whose cutout never answers (a model download that stalls).
class _HangingSegmenter implements SubjectSegmenter {
  int cuts = 0;
  int releases = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<Cutout> cut(File photo) {
    cuts++;
    return Completer<Cutout>().future;
  }

  @override
  Future<void> release() async => releases++;
}
