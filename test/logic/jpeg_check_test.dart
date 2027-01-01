import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/jpeg_check.dart';

import '../helpers/test_jpeg.dart';

const _frameEnd = [0xff, 0xd9];
final _scan = segment(0xda, [1, 1, 0, 0, 63, 0]);

/// The markers of a file of [middle] between the JFIF header and a scan.
bool _ok(List<int> middle, {List<int> after = const [0, ..._frameEnd]}) =>
    checkJpegMarkers(
      Uint8List.fromList([0xff, 0xd8, ...app0, ...middle, ..._scan, ...after]),
    ).fault ==
    null;

bool _passes(Uint8List file) => checkCleanJpeg(file).fault == null;

void main() {
  final frame = sof(2000, 1500);

  // The cases of `tools/relay/test/photo.test.ts`: the two checks agree.
  group('as the relay', () {
    final bad = <String, Uint8List>{
      'a PNG': Uint8List(100000)
        ..setAll(0, [0x89, ...ascii('PNG'), 13, 10, 26, 10]),
      'EXIF': jpeg(extra: segment(0xe1, [...ascii('Exif\x00\x00'), 1, 2])),
      'XMP': jpeg(
        extra: segment(0xe1, ascii('http://ns.adobe.com/xap/1.0/\x00<x/>')),
      ),
      'a comment': jpeg(extra: segment(0xfe, ascii('home'))),
      'APP13': jpeg(extra: segment(0xed, ascii('Photoshop 3.0\x00'))),
      '1499 px': jpeg(width: 2000, height: 1499),
      '4097 px': jpeg(width: 4097, height: 2000),
    };
    for (final MapEntry(:key, :value) in bad.entries) {
      test('refuses $key', () => expect(_passes(value), isFalse));
    }

    final good = <String, Uint8List>{
      'baseline': jpeg(),
      'progressive': jpeg(frame: 0xc2),
      'a colour profile': jpeg(extra: icc),
      '1500 by 4096': jpeg(width: 1500, height: 4096),
      '4096 by 1500': jpeg(width: 4096, height: 1500),
    };
    for (final MapEntry(:key, :value) in good.entries) {
      test('accepts $key', () => expect(_passes(value), isTrue));
    }

    test('walks only what is well formed', () {
      expect(_ok(frame), isTrue);
      expect(_ok([0xff, 0xff, ...frame]), isTrue); // fill bytes
      expect(_ok([]), isFalse); // no size
      expect(_ok([...frame, ...frame]), isFalse);
      expect(_ok(sof(2000, 1500, 0xc1)), isFalse);
      expect(_ok(sof(2000, 1500, 0xc0, 12)), isFalse);
      expect(_ok([...frame, ...segment(0xe2, ascii('MPF\x00....'))]), isFalse);
      expect(_ok([...frame, ...segment(0xee, ascii('Adobe'))]), isFalse);
      expect(_ok([...frame, 0xff, 0xdb, 0, 0]), isFalse); // length under 2
      expect(_ok([...frame, 0xff, 0xdb, 0xff, 0xff]), isFalse); // too long
      expect(_ok([...frame, 0, 0]), isFalse); // not a marker
      expect(_ok([...frame, 0xff, 0xd9]), isFalse);
      for (final cut in [0, 1, 2, 5, 25]) {
        expect(
          checkJpegMarkers(jpeg().sublist(0, cut)).fault,
          isNotNull,
          reason: '$cut',
        );
      }
    });

    test('takes APP0 only as a plain JFIF header', () {
      bool withApp0(List<int> data) =>
          _passes(jpeg(extra: segment(0xe0, data)));
      const fields = [1, 1, 0, 0, 1, 0, 1, 0, 0];
      expect(withApp0([...ascii('JFIF\x00'), ...fields]), isTrue);
      expect(withApp0([...ascii('Exif\x00'), ...fields]), isFalse);
      expect(withApp0([...ascii('JFXX\x00'), ...fields]), isFalse);
      expect(
        withApp0([...ascii('JFIF\x00'), ...fields.take(7), 1, 1, 9, 9, 9]),
        isFalse, // a thumbnail
      );
      expect(
        withApp0([...ascii('JFIF\x00'), ...fields, ...ascii('home')]),
        isFalse,
      );
      expect(withApp0(ascii('JFIF\x00')), isFalse);
    });

    test('wants the first scan within the first 64 KB', () {
      final big = segment(0xe2, [
        ...ascii('ICC_PROFILE\x00'),
        ...List.filled(40000, 0),
      ]);
      expect(_passes(jpeg(extra: big)), isTrue);
      expect(_passes(jpeg(extra: [...big, ...big])), isFalse);
    });

    test('has the same limits', () {
      expect(photoMinBytes, 100000);
      expect(photoMaxBytes, 8000000);
      expect(photoMinShortSide, 1500);
      expect(photoMaxLongSide, 4096);
      expect(photoHeadBytes, 65536);
      expect(_passes(jpeg(size: 99999)), isFalse);
      expect(_passes(jpeg(size: 100000)), isTrue);
      expect(_passes(jpeg(size: 8000000)), isTrue);
      expect(_passes(jpeg(size: 8000001)), isFalse);
    });
  });

  // Past the first scan, where the relay does not look.
  group('to the end of the file', () {
    test('allows stuffed bytes, restarts, fills and further scans', () {
      expect(
        _ok(
          frame,
          after: [
            1, 0xff, 0, 2, 0xff, 0xd0, 3, 0xff, 0xd7, //
            ...dht, ..._scan, 4, 0xff, 0xff, 0xd9,
          ],
        ),
        isTrue,
      );
    });

    final hidden = <String, List<int>>{
      'EXIF': segment(0xe1, ascii('Exif\x00\x00')),
      'XMP': segment(0xe1, ascii('http://ns.adobe.com/xap/1.0/\x00')),
      'MPF': segment(0xe2, ascii('MPF\x00....')),
      'a colour profile': icc,
      'a comment': segment(0xfe, ascii('home')),
      'a frame': sof(2000, 1500),
    };
    for (final MapEntry(:key, :value) in hidden.entries) {
      test('refuses $key after the first scan', () {
        expect(_ok(frame, after: [1, ...value, ..._frameEnd]), isFalse);
      });
    }

    test('refuses anything after the end marker', () {
      expect(_ok(frame, after: [1, ..._frameEnd, 0]), isFalse);
      // A second picture (a gain map, a thumbnail) and a motion video.
      expect(_passes(Uint8List.fromList([...jpeg(), ...jpeg()])), isFalse);
      expect(
        _passes(Uint8List.fromList([...jpeg(), ...ascii('....ftypmp42')])),
        isFalse,
      );
      // A video that itself ends like a JPEG.
      expect(
        _passes(
          Uint8List.fromList([...jpeg(), ...ascii('ftyp'), ..._frameEnd]),
        ),
        isFalse,
      );
    });

    test('refuses a cut file', () {
      expect(_ok(frame, after: [1, 2, 3]), isFalse);
      expect(_ok(frame, after: [1, 0xff]), isFalse);
      expect(_ok(frame, after: [1, 0xff, 0xff]), isFalse);
      expect(_ok(frame, after: [1, 0xff, 0xc4, 0]), isFalse);
      expect(_ok(frame, after: [1, 0xff, 0xc4, 0, 9, 1]), isFalse);
      final whole = jpeg();
      expect(_passes(whole.sublist(0, whole.length - 1)), isFalse);
    });
  });

  test('gives the size of the frame, and none for a refused file', () {
    final good = checkCleanJpeg(jpeg(width: 3000, height: 2000));
    expect((good.width, good.height), (3000, 2000));
    final bad = checkCleanJpeg(jpeg(extra: segment(0xfe, ascii('x'))));
    expect((bad.width, bad.height), (0, 0));
    expect(bad.fault, 'segment 0xfe');
  });
}
