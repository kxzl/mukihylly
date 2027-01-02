import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/pack_file.dart';

/// A pack built by hand, so the reader is tested against the format and not
/// only against our own writer.
Uint8List rawPack({
  List<int> magic = const [0x4d, 0x4b, 0x48, 0x50],
  Object? header,
  int? headerLength,
  List<int> data = const [],
}) {
  final headerBytes = utf8.encode(jsonEncode(header ?? {'entries': []}));
  final prefix = ByteData(8);
  for (var i = 0; i < 4; i++) {
    prefix.setUint8(i, magic[i]);
  }
  prefix.setUint32(4, headerLength ?? headerBytes.length);
  return Uint8List.fromList([
    ...prefix.buffer.asUint8List(),
    ...headerBytes,
    ...data,
  ]);
}

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('pack_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  File fileWith(List<int> bytes, [String name = 'in.mkh']) =>
      File('${dir.path}/$name')..writeAsBytesSync(bytes);

  Future<PackReader> readRaw(Uint8List bytes) =>
      PackReader.open(fileWith(bytes));

  group('round trip', () {
    test(
      'names and bytes come back, with an empty entry and a slash',
      () async {
        final photo = File('${dir.path}/photo.png')
          ..writeAsBytesSync([9, 8, 7, 6]);
        final writer = PackWriter()
          ..addBytes('a.txt', utf8.encode('hello'))
          ..addBytes('empty', const [])
          ..addBytes('photos/vd-1998-lantern.png', [1, 2, 3])
          ..addFile('photos/from-file.png', photo);
        final out = File('${dir.path}/out.mkh');
        await writer.writeTo(out);

        final reader = await PackReader.open(out);
        expect(reader.names, [
          'a.txt',
          'empty',
          'photos/vd-1998-lantern.png',
          'photos/from-file.png',
        ]);
        expect(utf8.decode(await reader.readBytes('a.txt')), 'hello');
        expect(await reader.readBytes('empty'), isEmpty);
        expect(await reader.readBytes('photos/vd-1998-lantern.png'), [1, 2, 3]);
        expect(await reader.readBytes('photos/from-file.png'), [9, 8, 7, 6]);
        expect(reader.lengthOf('a.txt'), 5);
        expect(reader.contains('nope'), isFalse);
      },
    );

    test('the cutout flag survives, and is only written when true', () async {
      final writer = PackWriter()
        ..addBytes('cut.webp', [1, 2], cutout: true)
        ..addBytes('plain.webp', [3])
        ..addFile(
          'file.webp',
          File('${dir.path}/f.webp')..writeAsBytesSync([4]),
          cutout: true,
        );
      final out = File('${dir.path}/out.mkh');
      await writer.writeTo(out);

      final reader = await PackReader.open(out);
      expect(reader.isCutout('cut.webp'), isTrue);
      expect(reader.isCutout('plain.webp'), isFalse);
      expect(reader.isCutout('file.webp'), isTrue);
      expect(reader.isCutout('nope'), isFalse);
      expect([for (final e in reader.entries) e.cutout], [true, false, true]);
      final bytes = out.readAsBytesSync();
      final text = utf8.decode(bytes, allowMalformed: true);
      expect('"cutout":true'.allMatches(text), hasLength(2));
      expect(text.contains('"cutout":false'), isFalse);
    });

    test(
      'a pack with no cutout is the same bytes as before the flag',
      () async {
        final out = File('${dir.path}/out.mkh');
        await (PackWriter()..addBytes('a', [1])).writeTo(out);
        final bytes = out.readAsBytesSync();
        final length = ByteData.sublistView(bytes).getUint32(4);
        expect(
          utf8.decode(bytes.sublist(8, 8 + length)),
          '{"entries":[{"name":"a","offset":0,"length":1}]}',
        );
      },
    );

    test('foot is read as shares; a senseless one counts as missing', () async {
      final feet = <Object?>[
        [128, 256, 504],
        null,
        [256, 128, 504],
        [128, 256],
        [128, 256, 9000],
        ['a', 256, 504],
        true,
      ];
      final reader = await readRaw(
        rawPack(
          header: {
            'entries': [
              for (final (i, foot) in feet.indexed)
                {
                  'name': 'm$i',
                  'offset': i,
                  'length': 1,
                  'cutout': true,
                  'foot': foot,
                },
            ],
          },
          data: List.filled(feet.length, 1),
        ),
      );
      expect(reader.footOf('m0'), (left: 0.25, right: 0.5, row: 504 / 512));
      for (var i = 1; i < feet.length; i++) {
        expect(reader.footOf('m$i'), isNull, reason: '${feet[i]}');
        expect(reader.isCutout('m$i'), isTrue);
      }
      expect(reader.footOf('none'), isNull);
    });

    test('a hand-written header reads cutout true only for true', () async {
      final reader = await readRaw(
        rawPack(
          header: {
            'entries': [
              {'name': 'a', 'offset': 0, 'length': 1, 'cutout': true},
              {'name': 'b', 'offset': 1, 'length': 1, 'cutout': 'yes'},
              {'name': 'c', 'offset': 2, 'length': 1, 'cutout': 1},
              {'name': 'd', 'offset': 3, 'length': 1},
            ],
          },
          data: [1, 2, 3, 4],
        ),
      );
      expect(
        [for (final e in reader.entries) e.cutout],
        [true, false, false, false],
      );
    });

    test('an entry can be read as a stream', () async {
      final writer = PackWriter()
        ..addBytes('one', [1, 1])
        ..addBytes('two', [2, 2, 2]);
      final out = File('${dir.path}/out.mkh');
      await writer.writeTo(out);
      final reader = await PackReader.open(out);
      final got = [
        for (final chunk in await reader.openRead('two').toList()) ...chunk,
      ];
      expect(got, [2, 2, 2]);
      expect(await reader.openRead('one').toList(), [
        [1, 1],
      ]);
    });

    test('an empty pack is valid and leaves no .part file', () async {
      final out = File('${dir.path}/empty.mkh');
      await PackWriter().writeTo(out);
      expect((await PackReader.open(out)).names, isEmpty);
      expect(File('${out.path}.part').existsSync(), isFalse);
    });

    test('the header is the documented JSON and the data follows it', () async {
      final out = File('${dir.path}/out.mkh');
      await (PackWriter()
            ..addBytes('a', [1, 2])
            ..addBytes('b', [3]))
          .writeTo(out);
      final bytes = out.readAsBytesSync();
      expect(utf8.decode(bytes.sublist(0, 4)), 'MKHP');
      final headerLength = ByteData.sublistView(bytes).getUint32(4);
      final header = jsonDecode(
        utf8.decode(bytes.sublist(8, 8 + headerLength)),
      );
      expect(header, {
        'entries': [
          {'name': 'a', 'offset': 0, 'length': 2},
          {'name': 'b', 'offset': 2, 'length': 1},
        ],
      });
      expect(bytes.sublist(8 + headerLength), [1, 2, 3]);
    });
  });

  group('credit', () {
    Future<PackReader> read(Map<String, Object?> entry) async {
      final file = File('${dir.path}/by_hand.pack');
      await file.writeAsBytes(
        rawPack(
          header: {
            'entries': [entry],
          },
          data: [7, 8],
        ),
      );
      return PackReader.open(file);
    }

    test('is kept with its entry, also empty; none reads as null', () async {
      final writer = PackWriter()
        ..addBytes('a.webp', [1], cutout: true, credit: 'Åse "T" Person')
        ..addBytes('b.webp', [2], credit: '')
        ..addBytes('c.webp', [3]);
      final file = File('${dir.path}/credit.pack');
      await writer.writeTo(file);
      final pack = await PackReader.open(file);

      expect(pack.creditOf('a.webp'), 'Åse "T" Person');
      expect(pack.creditOf('b.webp'), '');
      expect(pack.creditOf('c.webp'), isNull);
      expect(pack.creditOf('gone.webp'), isNull);
    });

    // An app older than a key reads a newer pack only because unknown keys are
    // passed over; `credit` came to released apps that way.
    test('a key the reader does not know is passed over', () async {
      final pack = await read({
        'name': 'a.webp',
        'offset': 0,
        'length': 2,
        'later': 'x',
      });

      expect(await pack.readBytes('a.webp'), [7, 8]);
    });

    test('that is not text is no credit', () async {
      final pack = await read({
        'name': 'a.webp',
        'offset': 0,
        'length': 2,
        'credit': 7,
      });

      expect(pack.creditOf('a.webp'), isNull);
    });
  });

  group('writer refuses', () {
    for (final name in [
      '',
      '/abs',
      'a/../b',
      '..',
      r'a\b',
      'a//b',
      './a',
      'a/',
      'a\u0000b',
    ]) {
      test('the name ${jsonEncode(name)}', () {
        expect(
          () => PackWriter().addBytes(name, const []),
          throwsFormatException,
        );
      });
    }

    test('a repeated name', () {
      final writer = PackWriter()..addBytes('a', const []);
      expect(() => writer.addBytes('a', [1]), throwsFormatException);
    });

    test('a file that changes size while it is written', () async {
      final file = fileWith([1, 2, 3], 'grow.bin');
      final writer = PackWriter()..addFile('grow', file);
      final lengthBefore = file.lengthSync();
      expect(lengthBefore, 3);
      // Shrinks after the length is taken: simulate with a short stream.
      final out = File('${dir.path}/out.mkh');
      final shrink = _ShrinkingFile(file.path);
      final bad = PackWriter()..addFile('grow', shrink);
      await expectLater(bad.writeTo(out), throwsA(isA<FileSystemException>()));
      expect(out.existsSync(), isFalse);
      expect(File('${out.path}.part').existsSync(), isFalse);
      // A normal write still works.
      await writer.writeTo(out);
      expect(out.existsSync(), isTrue);
    });
  });

  group('reader gives a FormatException for', () {
    test('a bad magic', () {
      expectLater(
        readRaw(rawPack(magic: [0x50, 0x4b, 0x03, 0x04])),
        throwsFormatException,
      );
    });

    test('an empty file and a file cut inside the prefix', () async {
      await expectLater(readRaw(Uint8List(0)), throwsFormatException);
      await expectLater(
        readRaw(Uint8List.fromList([0x4d, 0x4b, 0x48, 0x50, 0, 0])),
        throwsFormatException,
      );
    });

    test('a file cut inside the header', () async {
      final full = rawPack(
        header: {
          'entries': [
            {'name': 'a', 'offset': 0, 'length': 0},
          ],
        },
      );
      await expectLater(readRaw(full.sublist(0, 14)), throwsFormatException);
    });

    test('a header length larger than the file', () async {
      await expectLater(
        readRaw(rawPack(headerLength: 5000)),
        throwsFormatException,
      );
      await expectLater(
        readRaw(rawPack(headerLength: 0xffffffff)),
        throwsFormatException,
      );
    });

    test('a header that is not JSON or has no entry list', () async {
      final prefix = ByteData(8)
        ..setUint8(0, 0x4d)
        ..setUint8(1, 0x4b)
        ..setUint8(2, 0x48)
        ..setUint8(3, 0x50)
        ..setUint32(4, 3);
      await expectLater(
        readRaw(Uint8List.fromList([...prefix.buffer.asUint8List(), 1, 2, 3])),
        throwsFormatException,
      );
      await expectLater(
        readRaw(rawPack(header: {'nope': 1})),
        throwsFormatException,
      );
      await expectLater(
        readRaw(rawPack(header: {'entries': 'x'})),
        throwsFormatException,
      );
      await expectLater(
        readRaw(
          rawPack(
            header: {
              'entries': [5],
            },
          ),
        ),
        throwsFormatException,
      );
    });

    for (final entry in [
      {'name': 'a', 'offset': 0, 'length': 4},
      {'name': 'a', 'offset': 3, 'length': 1},
      {'name': 'a', 'offset': 99, 'length': 0},
      {'name': 'a', 'offset': -1, 'length': 1},
      {'name': 'a', 'offset': 0, 'length': -1},
      {'name': 'a', 'offset': 9007199254740991, 'length': 9007199254740991},
      {'name': 'a', 'offset': 1.5, 'length': 1},
      {'name': 'a', 'offset': 0},
      {'name': 7, 'offset': 0, 'length': 1},
    ]) {
      test('an entry ${jsonEncode(entry)} outside the file', () {
        expectLater(
          readRaw(
            rawPack(
              header: {
                'entries': [entry],
              },
              data: [1, 2, 3],
            ),
          ),
          throwsFormatException,
        );
      });
    }

    for (final name in ['../x', '/x', r'a\b', '']) {
      test('a refused name ${jsonEncode(name)} in the header', () {
        expectLater(
          readRaw(
            rawPack(
              header: {
                'entries': [
                  {'name': name, 'offset': 0, 'length': 0},
                ],
              },
            ),
          ),
          throwsFormatException,
        );
      });
    }

    test('a repeated name in the header', () {
      expectLater(
        readRaw(
          rawPack(
            header: {
              'entries': [
                {'name': 'a', 'offset': 0, 'length': 0},
                {'name': 'a', 'offset': 0, 'length': 0},
              ],
            },
          ),
        ),
        throwsFormatException,
      );
    });

    test('an entry that does not exist', () async {
      final reader = await readRaw(rawPack());
      await expectLater(reader.readBytes('x'), throwsFormatException);
      await expectLater(reader.openRead('x').toList(), throwsFormatException);
    });

    test('a file cut short after it was opened', () async {
      final file = fileWith(
        rawPack(
          header: {
            'entries': [
              {'name': 'a', 'offset': 0, 'length': 4},
            ],
          },
          data: [1, 2, 3, 4],
        ),
      );
      final reader = await PackReader.open(file);
      file.writeAsBytesSync(
        file.readAsBytesSync().sublist(0, file.lengthSync() - 2),
      );
      await expectLater(reader.readBytes('a'), throwsFormatException);
      await expectLater(reader.openRead('a').toList(), throwsFormatException);
    });
  });

  test('reading one entry of a 20 MB pack does not read the others', () async {
    final big = Uint8List(10 * 1024 * 1024);
    final writer = PackWriter()
      ..addBytes('big-1', big)
      ..addBytes('small', [4, 5, 6])
      ..addBytes('big-2', big);
    final out = File('${dir.path}/big.mkh');
    await writer.writeTo(out);
    expect(out.lengthSync(), greaterThan(20 * 1024 * 1024));

    final reader = await PackReader.open(out);
    // Opening reads the header only.
    expect(reader.bytesRead, 0);
    expect(await reader.readBytes('small'), [4, 5, 6]);
    // bytesRead counts the bytes read from disk, so only the one entry.
    expect(reader.bytesRead, 3);
    await reader.openRead('small').drain<void>();
    expect(reader.bytesRead, 6);
  });
}

/// A file whose length says 3 but whose stream gives 2 bytes.
class _ShrinkingFile implements File {
  _ShrinkingFile(this.path);

  @override
  final String path;

  @override
  Future<int> length() async => 3;

  @override
  Stream<List<int>> openRead([int? start, int? end]) => Stream.value([1, 2]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
