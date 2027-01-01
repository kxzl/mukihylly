import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/mlkit_subject_segmenter.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

void main() {
  test('only the ML Kit file imports the plugin', () {
    final importers = [
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            entity.readAsStringSync().contains('google_mlkit'))
          entity.path,
    ];

    expect(importers, ['lib/data/mlkit_subject_segmenter.dart']);
  });

  test('a phone that is not Android says unavailable, without the plugin', () {
    final segmenter = MlKitSubjectSegmenter(isAndroid: false);

    expect(
      segmenter.cut(File('/nonexistent/photo.jpg')),
      throwsA(isA<SegmenterUnavailable>()),
    );
  });

  test('warming up never throws, even without the plugin', () async {
    await MlKitSubjectSegmenter(isAndroid: false).warmUp();
    // On a test host the plugin is missing: the warm-up swallows that.
    await MlKitSubjectSegmenter(isAndroid: true).warmUp();
  });

  group('the live channel warm-up', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <String>[];
    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MlKitSubjectSegmenter.channel, (c) async {
            calls.add(c.method);
            return null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MlKitSubjectSegmenter.channel, null),
    );

    test('box-crop scan: the channel segmenter is not loaded', () async {
      await MlKitSubjectSegmenter(isAndroid: true, liveChannel: false).warmUp();
      expect(calls, isEmpty);
    });

    test('live cut-out scan: the channel segmenter is loaded', () async {
      await MlKitSubjectSegmenter(isAndroid: true, liveChannel: true).warmUp();
      expect(calls, ['mask']);
    });
  });

  test('releasing is safe before any use and twice', () async {
    final segmenter = MlKitSubjectSegmenter(isAndroid: true);

    await segmenter.release();
    await segmenter.warmUp();
    await segmenter.release();
    await segmenter.release();
  });

  test('a warm-up that ends after the screen left makes no client '
      '(review L4)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const plugin = MethodChannel('google_mlkit_subject_segmentation');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(plugin, (c) async {
      calls.add(c.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(plugin, null));
    final segmenter = MlKitSubjectSegmenter(isAndroid: true);
    await segmenter.warmUp();
    expect(calls, hasLength(1), reason: 'the channel name is right');
    await segmenter.release();
    calls.clear();

    final warming = segmenter.warmUp();
    await segmenter.release();
    await warming;
    expect(calls, isEmpty);
  });

  for (final type in ['png', 'bmp']) {
    test('a $type cut that is overtaken by leaving makes no client', () async {
      const plugin = MethodChannel('google_mlkit_subject_segmentation');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(plugin, (c) async {
        calls.add(c.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(plugin, null));
      final dir = Directory.systemTemp.createTempSync('cut');
      addTearDown(() => dir.deleteSync(recursive: true));
      final bmpHead = ByteData(26)
        ..setUint8(0, 0x42)
        ..setUint8(1, 0x4D)
        ..setInt32(18, 8, Endian.little)
        ..setInt32(22, 8, Endian.little);
      final file = File('${dir.path}/photo.$type')
        ..writeAsBytesSync(
          type == 'png'
              ? encodePng(RgbaImage.blank(8, 8))
              : bmpHead.buffer.asUint8List(),
        );
      final segmenter = MlKitSubjectSegmenter(isAndroid: true);

      final cutting = expectLater(
        segmenter.cut(file),
        throwsA(isA<CutoutFailed>()),
      );
      await segmenter.release();
      await cutting;
      expect(calls, isEmpty);
    });
  }

  test('an unreadable photo is a failed cutout', () {
    final segmenter = MlKitSubjectSegmenter(isAndroid: true);

    expect(
      segmenter.cut(File('/nonexistent/photo.jpg')),
      throwsA(isA<CutoutFailed>()),
    );
  });

  group('plugin errors', () {
    test('a native cut that timed out is a failed cut, so the loop goes '
        'on', () {
      // MainActivity.kt replies this after CUT_TIMEOUT_S.
      expect(
        mapSegmenterError(
          PlatformException(
            code: 'segmenter',
            message: 'TimeoutException: no cut in 3 s',
          ),
        ),
        isA<CutoutFailed>(),
      );
    });

    test('a missing plugin means unavailable', () {
      expect(
        mapSegmenterError(MissingPluginException()),
        isA<SegmenterUnavailable>(),
      );
    });

    test('a model that is not downloaded means unavailable', () {
      final error = PlatformException(
        code: 'Subject segmentation failure!',
        message:
            'Waiting for the subject segmentation module to be downloaded.',
      );

      expect(mapSegmenterError(error), isA<SegmenterUnavailable>());
    });

    test('any other platform error means this photo failed', () {
      final error = PlatformException(code: 'Subject segmentation failure!');

      expect(mapSegmenterError(error), isA<CutoutFailed>());
      expect(mapSegmenterError(StateError('x')), isA<CutoutFailed>());
    });
  });

  group('the live channel (RGBA in, mask out)', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(
      () => messenger.setMockMethodCallHandler(
        MlKitSubjectSegmenter.channel,
        null,
      ),
    );

    RgbaImage picture() {
      final img = RgbaImage.blank(2, 2);
      for (var i = 0; i < img.pixels.length; i++) {
        img.pixels[i] = i % 4 == 3 ? 255 : 100 + i;
      }
      return img;
    }

    test('the mask becomes the alpha; no file, no PNG', () async {
      MethodCall? seen;
      messenger.setMockMethodCallHandler(MlKitSubjectSegmenter.channel, (
        call,
      ) async {
        seen = call;
        return {
          'mask': Uint8List.fromList([0, 128, 255, 10]),
          'modelMs': 5,
          'totalMs': 7,
        };
      });
      final cut = await MlKitSubjectSegmenter(isAndroid: true)
          .cutPixels(picture());
      expect(seen!.method, 'mask');
      expect((seen!.arguments as Map)['width'], 2);
      final px = cut.image.pixels;
      expect(px.sublist(0, 4), [0, 0, 0, 0], reason: 'transparent black');
      expect(px.sublist(4, 8), [104, 105, 106, 128]);
      expect(px[11], 255);
      expect(px[15], 10);
    });

    test('no mask is "no subject"', () async {
      messenger.setMockMethodCallHandler(
        MlKitSubjectSegmenter.channel,
        (call) async => null,
      );
      await expectLater(
        MlKitSubjectSegmenter(isAndroid: true).cutPixels(picture()),
        throwsA(isA<CutoutFailed>()),
      );
    });

    test('a model still downloading is unavailable', () async {
      messenger.setMockMethodCallHandler(
        MlKitSubjectSegmenter.channel,
        (call) async => throw PlatformException(
          code: 'segmenter',
          message: 'MlKitException: Waiting for the module to be downloaded',
        ),
      );
      await expectLater(
        MlKitSubjectSegmenter(isAndroid: true).cutPixels(picture()),
        throwsA(isA<SegmenterUnavailable>()),
      );
    });

    test('a mask of the wrong size is a failed cutout', () {
      expect(
        () => applyMask(picture(), Uint8List(3)),
        throwsA(isA<CutoutFailed>()),
      );
    });

    test('not Android: unavailable', () async {
      await expectLater(
        MlKitSubjectSegmenter(isAndroid: false).cutPixels(picture()),
        throwsA(isA<SegmenterUnavailable>()),
      );
    });
  });
}
