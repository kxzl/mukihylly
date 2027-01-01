import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/mlkit_subject_segmenter.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

import '../helpers/fake_segmenter.dart';

/// On Android the phone decodes the pictures the app reads the pixels of
/// (`PictureDecoder.kt`), so the engine neither decodes a big HEIC at full size
/// nor reads a picture back from the graphics chip.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('no.slob.mukihylly/picture_decoder');
  final calls = <MethodCall>[];
  late Directory dir;

  setUp(() {
    calls.clear();
    nativeDecoding = true;
    dir = Directory.systemTemp.createTempSync('decode');
  });
  tearDown(() {
    nativeDecoding = false;
    messenger.setMockMethodCallHandler(channel, null);
    dir.deleteSync(recursive: true);
  });

  void answer(Object? Function(MethodCall call) by) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return by(call);
      });

  Map<String, Object> pixels(int w, int h, {int alpha = 255}) => {
    'rgba': Uint8List(w * h * 4)..fillRange(0, w * h * 4, alpha),
    'width': w,
    'height': h,
  };

  /// A picture that the engine of a test host cannot decode.
  File heic() => File('${dir.path}/photo.heic')..writeAsStringSync('heic');

  test('the photo as it is: the phone scales it while it decodes', () async {
    answer((_) => pixels(40, 30));
    final file = heic();
    final pipeline = PhotoPipeline(FakeSegmenter.unavailable());

    expect(await pipeline.useAsItIs(file), isNotEmpty);
    expect(await pipeline.squareCrop(file), isNotEmpty);

    expect([for (final c in calls) c.method], ['rgba', 'rgba']);
    expect(calls[0].arguments, {'path': file.path, 'maxSide': 1024});
    expect(calls[1].arguments, {'path': file.path, 'maxSide': 1600});
  });

  test('the cut-out: small PNG in, pixels out, both by the phone', () async {
    final cut = encodePng(RgbaImage.blank(8, 8));
    answer((c) => c.method == 'png' ? cut : pixels(8, 8));
    const plugin = MethodChannel('google_mlkit_subject_segmentation');
    messenger.setMockMethodCallHandler(
      plugin,
      (c) async => {'foregroundBitmap': cut, 'subjects': <Object>[]},
    );
    addTearDown(() => messenger.setMockMethodCallHandler(plugin, null));
    final file = heic();

    final out = await MlKitSubjectSegmenter(isAndroid: true).cut(file);

    expect(out.image.width, 8);
    expect([for (final c in calls) c.method], ['png', 'rgba']);
    expect(calls[0].arguments, {'path': file.path, 'maxSide': 1024});
  });

  test('the save check looks for see-through pixels by the phone', () async {
    final source = encodePng(RgbaImage.blank(8, 8));
    answer((_) => pixels(8, 8, alpha: 0));
    expect(await decodesAsImage(source, source), isTrue);
    expect(calls, hasLength(2));

    // The copy lost them.
    calls.clear();
    answer((_) => pixels(8, 8, alpha: calls.length == 1 ? 0 : 255));
    expect(await decodesAsImage(source, source), isFalse);
  });

  test(
    'a picture the phone cannot decode is not given to the engine',
    () async {
      final png = encodePng(RgbaImage.blank(8, 8));
      answer((_) => throw PlatformException(code: 'failed'));
      await expectLater(decodeToRgba(png), throwsFormatException);
      expect(await decodesAsImage(png, png), isFalse);
      await expectLater(
        MlKitSubjectSegmenter(isAndroid: true)
            .cut(File('${dir.path}/a.png')..writeAsBytesSync(png)),
        throwsA(isA<CutoutFailed>()),
      );
    },
  );

  test('an old phone (the answer is null) leaves it to the engine', () async {
    final png = encodePng(RgbaImage.blank(8, 6));
    answer((_) => null);
    final image = await decodeToRgba(png);
    expect((image.width, image.height), (8, 6));
    expect(await decodesAsImage(png, png), isTrue);
  });

  test('pictures are read back in two known places only', () {
    final readers = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('.toByteData('))
          f.path,
    ]..sort();
    expect(readers, [
      // Where there is no Android decoder.
      'lib/data/photo_decode.dart',
      // One at a time, when nothing is drawn.
      'lib/ui/widgets/picture_rings.dart',
    ]);
  });
}
