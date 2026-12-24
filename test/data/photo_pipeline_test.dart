import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/mug_features.dart';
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

/// A mug that runs over the frame: the cut-out rules refuse it.
RgbaImage _touching() => GeneratedMug(
  canvasWidth: 400,
  canvasHeight: 400,
  left: 0,
  top: 20,
  bodyWidth: 300,
  bodyHeight: 330,
).build();

final File anyPhoto = File('/nonexistent/photo.jpg');

void main() {
  group('makeStandard', () {
    test('a good cutout becomes a PNG', () async {
      final segmenter = FakeSegmenter(cutout: goodCutout());

      final result = await PhotoPipeline(segmenter)
          .makeStandard(anyPhoto, seedName: 'alpha');

      expect(result, isA<PhotoReady>());
      expect((result as PhotoReady).png.sublist(1, 4), [0x50, 0x4E, 0x47]);
      expect(segmenter.cuts, 1);
    });

    test('an unavailable segmenter is a result, not a crash', () async {
      final result = await PhotoPipeline(FakeSegmenter.unavailable())
          .makeStandard(anyPhoto, seedName: 'alpha');

      expect(result, isA<PhotoUnavailable>());
    });

    test('a failed cutout is a result, not a crash', () async {
      final result = await PhotoPipeline(FakeSegmenter.failing())
          .makeStandard(anyPhoto, seedName: 'alpha');

      expect(result, isA<PhotoFailed>());
    });

    test('any other error from the segmenter is a failed cutout', () async {
      final result = await PhotoPipeline(
        FakeSegmenter(error: StateError('plugin broke')),
      ).makeStandard(anyPhoto, seedName: 'alpha');

      expect(result, isA<PhotoFailed>());
    });

    test('a refused mask is reported with its verdict', () async {
      final empty = RgbaImage.blank(100, 100);

      final result = await PhotoPipeline(FakeSegmenter(cutout: empty))
          .makeStandard(anyPhoto, seedName: 'alpha');

      expect(result, isA<PhotoRefused>());
      expect((result as PhotoRefused).verdict, MaskVerdict.tooSmall);
    });
  });

  group('the style C cut-out', () {
    /// Width and height from the PNG header.
    (int, int) pngSize(List<int> png) {
      final d = ByteData.sublistView(Uint8List.fromList(png.sublist(16, 24)));
      return (d.getUint32(0), d.getUint32(4));
    }

    test('bakeCutout bakes a cut-out that is already made', () async {
      final result = await PhotoPipeline(FakeSegmenter.unavailable())
          .bakeCutout(goodCutout(), seedName: 'scan-1');

      result as PhotoReady;
      expect(result.cutout, isTrue);
      expect(pngSize(result.png), (512, 512));
    });

    test('bakeCutout refuses a mask that is not one mug', () async {
      final result = await PhotoPipeline(FakeSegmenter.unavailable())
          .bakeCutout(RgbaImage.blank(64, 64), seedName: 'scan-1');

      expect(result, isA<PhotoRefused>());
    });

    test('a good cutout is baked into the 512 px paper cut-out', () async {
      final result = await PhotoPipeline(FakeSegmenter(cutout: goodCutout()))
          .makeStandard(anyPhoto, seedName: 'alpha');

      result as PhotoReady;
      expect(result.cutout, isTrue);
      expect(pngSize(result.png), (512, 512));
    });

    test(
      'the same mug id gives the same picture, another id another',
      () async {
        Future<List<int>> bake(String id) async {
          final r = await PhotoPipeline(FakeSegmenter(cutout: goodCutout()))
              .makeStandard(anyPhoto, seedName: id);
          return (r as PhotoReady).png;
        }

        expect(await bake('alpha'), await bake('alpha'));
        expect(await bake('alpha'), isNot(await bake('beta')));
      },
    );

    test(
      'a mask that touches the frame keeps the print card, no flag',
      () async {
        final cut = GeneratedMug(
          canvasWidth: 400,
          canvasHeight: 400,
          left: 0,
          top: 20,
          bodyWidth: 300,
          bodyHeight: 330,
        ).build();

        final result = await PhotoPipeline(FakeSegmenter(cutout: cut))
            .makeStandard(anyPhoto, seedName: 'alpha');

        result as PhotoReady;
        expect(result.cutout, isFalse);
        expect(pngSize(result.png), (PhotoCanvas.size, PhotoCanvas.size));
      },
    );

    test('a thin bar keeps the print card too', () {
      final bar = RgbaImage.blank(400, 400);
      for (var y = 180; y < 220; y++) {
        for (var x = 20; x < 380; x++) {
          bar.pixels.setRange((y * 400 + x) * 4, (y * 400 + x) * 4 + 4, const [
            90,
            90,
            90,
            255,
          ]);
        }
      }

      final picture = bakeOrNormalize(bar, 'x');

      expect(picture.cutout, isFalse);
      expect(pngSize(picture.png), (PhotoCanvas.size, PhotoCanvas.size));
    });

    test('a bake that throws keeps the print card and says why', () {
      final picture = bakeOrNormalize(
        goodCutout(),
        'alpha',
        bake: (_, _) => throw StateError('boom'),
      );

      expect(picture.cutout, isFalse);
      expect(picture.why, 'bake failed: Bad state: boom');
      expect(pngSize(picture.png), (PhotoCanvas.size, PhotoCanvas.size));
    });

    test('a refused cut-out mask says which rule', () {
      expect(bakeOrNormalize(_touching(), 'alpha').why, 'mask: touchesBorder');
      expect(bakeOrNormalize(goodCutout(), 'alpha').why, isNull);
    });

    test('the readout says why a picture is a print card', () async {
      final d = CaptureDiagnostics();

      await PhotoPipeline(
        FakeSegmenter(cutout: _touching()),
        diagnostics: d,
      ).makeStandard(anyPhoto, seedName: 'alpha');

      expect(d.values['picture'], 'print card (mask: touchesBorder)');
    });

    test('bakes run one at a time', () async {
      final pipeline = PhotoPipeline(FakeSegmenter(cutout: goodCutout()));

      final results = await Future.wait([
        for (final id in ['a', 'b', 'c'])
          pipeline.makeStandard(anyPhoto, seedName: id),
      ]);

      expect(results.every((r) => r is PhotoReady && r.cutout), isTrue);
      expect(PhotoPipeline.peakConcurrentBakes, 1);
    });

    test('cancelling before the bake starts gives no picture', () async {
      final d = CaptureDiagnostics();
      final pipeline = PhotoPipeline(
        FakeSegmenter(cutout: goodCutout()),
        diagnostics: d,
      );

      final future = pipeline.makeStandard(anyPhoto, seedName: 'alpha');
      pipeline.cancelBake();

      expect(await future, isA<PhotoFailed>());
      expect(d.values['cutout'], 'cancelled');
      // The next photo is baked as usual.
      final next = await pipeline.makeStandard(anyPhoto, seedName: 'alpha');
      expect(next, isA<PhotoReady>());
    });

    test('cancelling a running bake kills it', () async {
      final pipeline = PhotoPipeline(FakeSegmenter(cutout: goodCutout()));

      final future = pipeline.makeStandard(anyPhoto, seedName: 'alpha');
      // Let the isolate start (a bake takes far longer than this).
      await Future<void>.delayed(const Duration(milliseconds: 50));
      pipeline.cancelBake();

      expect(await future, isA<PhotoFailed>());
      final next = await pipeline.makeStandard(anyPhoto, seedName: 'alpha');
      expect(next, isA<PhotoReady>());
    });

    test(
      'a refused mask, a failed or missing segmenter are no cut-out',
      () async {
        for (final segmenter in [
          FakeSegmenter(cutout: RgbaImage.blank(100, 100)),
          FakeSegmenter.failing(),
          FakeSegmenter.unavailable(),
        ]) {
          final result = await PhotoPipeline(segmenter)
              .makeStandard(anyPhoto, seedName: 'alpha');
          expect(result, isNot(isA<PhotoReady>()));
        }
      },
    );

    test('the picture kind is recorded in the diagnostics', () async {
      final d = CaptureDiagnostics();
      await PhotoPipeline(
        FakeSegmenter(cutout: goodCutout()),
        diagnostics: d,
      ).makeStandard(anyPhoto, seedName: 'alpha');
      expect(d.values['picture'], 'style C cut-out');
    });
  });

  group('a cutout that never ends', () {
    test('times out into "too slow" and frees the native segmenter', () async {
      final segmenter = _HangingSegmenter();

      final result = await PhotoPipeline(
        segmenter,
        cutTimeout: const Duration(milliseconds: 30),
      ).makeStandard(anyPhoto, seedName: 'alpha');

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
        ).makeStandard(photo, seedName: 'alpha');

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
      ).makeStandard(anyPhoto, seedName: 'alpha');

      expect(d.values['cutout'], 'unavailable: fake');
      expect(d.values['photo'], startsWith('unreadable'));
    });

    test('a failed cutout and a refused mask are recorded', () async {
      final failed = CaptureDiagnostics();
      await PhotoPipeline(
        FakeSegmenter.failing(),
        diagnostics: failed,
      ).makeStandard(anyPhoto, seedName: 'alpha');
      expect(failed.values['cutout'], 'failed: fake');

      final refused = CaptureDiagnostics();
      await PhotoPipeline(
        FakeSegmenter(cutout: RgbaImage.blank(100, 100)),
        diagnostics: refused,
      ).makeStandard(anyPhoto, seedName: 'alpha');
      expect(refused.values['cutout'], 'mask refused: tooSmall');
    });

    test('a timeout is recorded', () async {
      final d = CaptureDiagnostics();

      await PhotoPipeline(
        _HangingSegmenter(),
        cutTimeout: const Duration(milliseconds: 30),
        diagnostics: d,
      ).makeStandard(anyPhoto, seedName: 'alpha');

      expect(d.values['cutout'], startsWith('timed out'));
    });
  });

  group('squareCrop', () {
    // Upright, 300 by 600: red on top, green in the middle, blue below.
    Future<RgbaImage> crop({FrameRegion Function(double)? region}) async {
      final photo = RgbaImage.blank(300, 600);
      for (var y = 0; y < 600; y++) {
        for (var x = 0; x < 300; x++) {
          final i = (y * 300 + x) * 4;
          photo.pixels[i + y ~/ 200] = 255;
          photo.pixels[i + 3] = 255;
        }
      }
      final dir = Directory.systemTemp.createTempSync('square');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/a.png')
        ..writeAsBytesSync(encodePng(photo));
      return decodeToRgba(
        await PhotoPipeline(FakeSegmenter.unavailable())
            .squareCrop(file, region: region),
      );
    }

    testWidgets('the middle of a gallery photo, opaque, as the matcher '
        'takes it', (tester) async {
      final out = (await tester.runAsync(crop))!;
      expect((out.width, out.height), (MugFeatures.size, MugFeatures.size));
      final middle = (256 * 512 + 256) * 4;
      expect(out.pixels.sublist(middle, middle + 4), [0, 255, 0, 255]);
      expect(out.pixels[3], 255);
    });

    testWidgets('a shot: the square round the outline', (tester) async {
      double? asked;
      final out = (await tester.runAsync(
        () => crop(
          region: (aspect) {
            asked = aspect;
            return const FrameRegion(0.2, 0, 0.8, 0.3);
          },
        ),
      ))!;
      expect(asked, 0.5);
      final middle = (256 * 512 + 256) * 4;
      expect(out.pixels.sublist(middle, middle + 4), [255, 0, 0, 255]);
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
