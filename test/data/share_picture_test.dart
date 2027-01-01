import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/data/share_picture.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:share_plus/share_plus.dart';

const _red = [200, 30, 30, 255];

/// A [width] by [height] PNG: red all over, or, as a cut-out, red inside a
/// transparent margin of a quarter on each side.
Uint8List _photo({int width = 512, int height = 512, bool cutout = false}) {
  final image = RgbaImage.blank(width, height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final margin =
          cutout &&
          (x < width ~/ 4 ||
              x >= width * 3 ~/ 4 ||
              y < height ~/ 4 ||
              y >= height * 3 ~/ 4);
      if (!margin) {
        final i = (y * width + x) * 4;
        image.pixels.setRange(i, i + 4, _red);
      }
    }
  }
  return encodePng(image);
}

/// The size of [png] and a way to read one of its pixels.
Future<(int, int, List<int> Function(int, int))> _read(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final width = image.width;
  final height = image.height;
  image.dispose();
  codec.dispose();
  return (
    width,
    height,
    (int x, int y) => [
      for (var c = 0; c < 4; c++) data.getUint8((y * width + x) * 4 + c),
    ],
  );
}

/// The names of the chunks of a PNG.
List<String> _chunks(Uint8List png) {
  final data = ByteData.sublistView(png);
  final names = <String>[];
  for (var at = 8; at < png.length; at += 12 + data.getUint32(at)) {
    names.add(String.fromCharCodes(png, at + 4, at + 8));
  }
  return names;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final paper = [
    for (final c in [
      AppColors.light.paper.r,
      AppColors.light.paper.g,
      AppColors.light.paper.b,
      1.0,
    ])
      (c * 255).round(),
  ];

  late Directory cache;
  setUp(() => cache = Directory.systemTemp.createTempSync('share'));
  tearDown(() {
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  for (final (name, cutout, side) in [
    ('a square photo', false, 720),
    ('a cut-out', true, 640),
  ]) {
    test('$name: 800 px square on paper, not transparent, inside', () async {
      final png = await sharePicturePng(_photo(cutout: cutout), cutout: cutout);
      final (width, height, at) = await _read(png);
      expect((width, height), (800, 800));
      for (var y = 0; y < 800; y += 10) {
        for (var x = 0; x < 800; x += 10) {
          expect(at(x, y)[3], 255);
        }
      }
      final edge = (800 - side) ~/ 2;
      // The red part: all of the drawn square, or its middle half.
      final red = cutout ? edge + side ~/ 4 : edge;
      for (final (x, y) in [(0, 0), (799, 799), (400, red - 3)]) {
        expect(at(x, y), paper, reason: '($x, $y)');
      }
      expect(at(400, 400), _red);
      expect(at(400, red + 3), _red);
      expect(at(red + 3, 400), _red);
      expect(at(799 - red - 3, 400), _red);
    });
  }

  // No minimum size, unlike the copy that is sent to us.
  test('a very small photo is enlarged, not refused', () async {
    final png = await sharePicturePng(
      _photo(width: 8, height: 8),
      cutout: false,
    );
    final (width, height, at) = await _read(png);
    expect((width, height), (800, 800));
    expect(at(41, 41), _red);
    expect(at(38, 38), paper);
  });

  test('a photo larger than the picture is shrunk into it', () async {
    final png = await sharePicturePng(
      _photo(width: 1600, height: 1600, cutout: true),
      cutout: true,
    );
    final (_, _, at) = await _read(png);
    expect(at(400, 400), _red);
    expect(at(400, 237), paper);
    expect(at(400, 243), _red);
  });

  test('on Android the phone decodes, whatever the photo holds', () async {
    nativeDecoding = true;
    addTearDown(() => nativeDecoding = false);
    const channel = MethodChannel('no.slob.mukihylly/picture_decoder');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      // Blue, so that it cannot come from the file.
      return {
        'width': 2,
        'height': 2,
        'rgba': Uint8List.fromList([
          for (var i = 0; i < 4; i++) ...[0, 0, 255, 255],
        ]),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final photo = _photo();

    final png = await sharePicturePng(photo, cutout: false);

    expect(calls.single.method, 'rgba');
    expect((calls.single.arguments as Map)['bytes'], photo);
    final (_, _, at) = await _read(png);
    expect(at(400, 400), [0, 0, 255, 255]);
  });

  test('a photo that is not square keeps its shape', () async {
    final png = await sharePicturePng(
      _photo(width: 512, height: 256),
      cutout: false,
    );
    final (_, _, at) = await _read(png);
    expect(at(43, 400), _red);
    expect(at(400, 216), paper);
    expect(at(400, 224), _red);
  });

  test('the file holds pixels only', () async {
    final png = await sharePicturePng(_photo(), cutout: false);
    expect(
      _chunks(png).toSet().difference({'IHDR', 'IDAT', 'IEND', 'sRGB', 'sBIT'}),
      isEmpty,
    );
  });

  test('shares one neutral PNG from the cache, with no words', () async {
    ShareParams? sent;
    await shareMyPicture(
      _photo(),
      cutout: false,
      cache: cache,
      share: (params) async => sent = params,
    );
    final file = File('${cache.path}/share_picture/my-mug.png');
    expect(sent!.files!.single.path, file.path);
    expect(sent!.files!.single.mimeType, 'image/png');
    expect([
      sent!.text,
      sent!.subject,
      sent!.title,
      sent!.uri,
      sent!.fileNameOverrides,
    ], everyElement(isNull));
    // Still there after the sheet: the other app may read it yet.
    expect(file.existsSync(), isTrue);

    // The next share overwrites it, and a closed sheet is no error.
    await shareMyPicture(
      _photo(cutout: true),
      cutout: true,
      cache: cache,
      share: (_) async => const ShareResult('', ShareResultStatus.dismissed),
    );
    expect(file.parent.listSync(), hasLength(1));
  });

  test('not wanted once drawn: written, not shared', () async {
    var shared = false;
    var asked = false;
    await shareMyPicture(
      _photo(),
      cutout: false,
      cache: cache,
      wanted: () {
        // Asked after the picture is there.
        asked = File('${cache.path}/share_picture/my-mug.png').existsSync();
        return false;
      },
      share: (_) async => shared = true,
    );
    expect(asked, isTrue);
    expect(shared, isFalse);
  });

  test('share_plus\'s copy goes after a day, and only that file', () async {
    final copy = File('${cache.path}/share_plus/my-mug.png')
      ..createSync(recursive: true);
    final export = File('${cache.path}/share_plus/export.mkh')..createSync();
    final old = DateTime.now().subtract(const Duration(days: 2));
    export.setLastModifiedSync(old);

    copy.setLastModifiedSync(
      DateTime.now().subtract(const Duration(hours: 23)),
    );
    await sweepSharePicture(cache: cache);
    expect(copy.existsSync(), isTrue);

    copy.setLastModifiedSync(old);
    await sweepSharePicture(cache: cache);
    expect(copy.existsSync(), isFalse);
    expect(export.existsSync(), isTrue);
  });

  test('a file that cannot be written throws and shares nothing', () async {
    // A file where the folder should be, as good as a full phone.
    File('${cache.path}/share_picture').writeAsStringSync('in the way');
    var shared = false;
    await expectLater(
      shareMyPicture(
        _photo(),
        cutout: false,
        cache: cache,
        share: (_) async => shared = true,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(shared, isFalse);
  });

  test('bytes that are no picture throw', () async {
    await expectLater(
      sharePicturePng(Uint8List.fromList([1, 2, 3]), cutout: false),
      throwsException,
    );
  });

  test('the next start sweeps the file, and an empty cache is fine', () async {
    await sweepSharePicture(cache: cache);
    await shareMyPicture(
      _photo(),
      cutout: false,
      cache: cache,
      share: (_) async => null,
    );
    File('${cache.path}/other').writeAsStringSync('stays');
    await sweepSharePicture(cache: cache);
    expect(cache.listSync().single.path, '${cache.path}/other');
  });
}
