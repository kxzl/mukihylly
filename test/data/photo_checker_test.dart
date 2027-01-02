import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_checker.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/logic/photo_checks.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

import '../helpers/drawn_photo.dart';

/// Answers every cut with [answer].
class _Segmenter extends NoSegmenter {
  _Segmenter(this.answer);

  final Future<Cutout> Function() answer;
  int cuts = 0;
  int releases = 0;

  @override
  Future<void> release() async => releases++;

  @override
  Future<Cutout> cut(File photo) {
    cuts++;
    return answer();
  }
}

/// [src] made [k] times as large, pixel by pixel.
RgbaImage _grown(RgbaImage src, int k) {
  final out = RgbaImage.blank(src.width * k, src.height * k);
  final from = src.pixels.buffer.asUint32List();
  final to = out.pixels.buffer.asUint32List();
  for (var y = 0; y < out.height; y++) {
    for (var x = 0; x < out.width; x++) {
      to[y * out.width + x] = from[(y ~/ k) * src.width + x ~/ k];
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File good;
  late File small;

  File write(String name, RgbaImage image) =>
      File('${dir.path}/$name')..writeAsBytesSync(encodePng(image));

  setUpAll(() {
    dir = Directory.systemTemp.createTempSync('photo_checker');
    // 1500 x 2000, the mug against the left edge.
    good = write('good.png', _grown(drawnPhoto(left: 0), 5));
    small = write('small.png', drawnPhoto());
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  test('a small photo blocks and is not cut', () async {
    final segmenter = _Segmenter(() async => Cutout(drawnCutout()));
    final report = await checkPhotoFile(small, segmenter: segmenter);
    expect(report.findings, [PhotoFinding.tooSmall]);
    expect(segmenter.cuts, 0);
  });

  test('a file is decoded, cut and checked', () async {
    final report = await checkPhotoFile(
      good,
      segmenter: _Segmenter(() async => Cutout(drawnCutout(left: 0))),
    );
    expect(report.findings, [
      PhotoFinding.backgroundBusy,
      PhotoFinding.mugCutOff,
    ]);
    expect(report.sharpness, isNotNull);
  });

  test('no segmenter, a failed one and a stuck one are skipped', () async {
    final failed = _Segmenter(() async => throw const CutoutFailed('no'));
    final stuck = _Segmenter(() => Completer<Cutout>().future);
    for (final segmenter in [null, const NoSegmenter(), failed, stuck]) {
      final report = await checkPhotoFile(
        good,
        segmenter: segmenter,
        cutLimit: const Duration(milliseconds: 50),
      );
      expect(report.mask, isNull);
      // The mug is in the edge band; only a cut can call it cut off.
      expect(report.findings, [PhotoFinding.backgroundBusy]);
    }
    expect(stuck.releases, 1);
    expect(failed.releases, 0);
  });

  // The blur limit was measured on a copy with a long side of workSide.
  test('the copy that is judged has the long side of the limit', () async {
    final big = write('long.png', _grown(drawnPhoto(), 5));
    final copy = await readScaled(big, maxSide: PhotoCheckLimits.workSide);
    expect((copy.width, copy.height), (768, 1024));
    final report = await checkPhotoFile(big);
    final direct = checkPhoto(width: 1500, height: 2000, picture: copy);
    expect(report.sharpness, direct.sharpness);
  });

  group('on Android', () {
    const channel = MethodChannel('no.slob.mukihylly/picture_decoder');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    var size = (1500, 2000);
    final picture = drawnPhoto();

    setUp(() {
      nativeDecoding = true;
      calls.clear();
      size = (1500, 2000);
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'size'
            ? {'width': size.$1, 'height': size.$2}
            : {
                'width': picture.width,
                'height': picture.height,
                'rgba': picture.pixels,
              };
      });
    });
    tearDown(() {
      nativeDecoding = false;
      messenger.setMockMethodCallHandler(channel, null);
    });

    // No picture in the file: the engine would throw.
    File heic() => File('${dir.path}/a.heic')..writeAsStringSync('heic');

    test('the phone reads the size and decodes the copy', () async {
      final file = heic();

      final report = await checkPhotoFile(file);

      expect([for (final c in calls) c.method], ['size', 'rgba']);
      expect(calls[0].arguments, {'path': file.path});
      expect(calls[1].arguments, {
        'path': file.path,
        'maxSide': PhotoCheckLimits.workSide,
      });
      final direct = checkPhoto(width: 1500, height: 2000, picture: picture);
      expect(report.findings, direct.findings);
      expect(report.sharpness, direct.sharpness);
    });

    test('a small photo is not decoded', () async {
      size = (3000, 1499);

      final report = await checkPhotoFile(heic());

      expect(report.findings, [PhotoFinding.tooSmall]);
      expect([for (final c in calls) c.method], ['size']);
    });
  });

  test('not an image throws', () {
    final file = File('${dir.path}/no.jpg')..writeAsStringSync('no');
    expect(checkPhotoFile(file), throwsA(anything));
  });

  test('time for a 12 MP photo', () async {
    final big = write('big.png', _grown(drawnPhoto(), 10));
    final watch = Stopwatch()..start();
    final report = await checkPhotoFile(big);
    // ignore: avoid_print
    print(
      'checkPhotoFile, 3000 x 4000 PNG, this PC, no cut-out: '
      '${watch.elapsedMilliseconds} ms',
    );
    expect(report.findings, isEmpty);
  });
}
