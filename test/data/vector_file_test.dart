import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/mug_matcher.dart';

/// Written by `tools/recognition/recog/vectors.py` (the same bytes are checked
/// in `tools/recognition/tests/test_vectors.py`): version 2, model id "t",
/// model 1234 bytes with SHA-256 start 01..08, 2 dims, mugs a, b, c, vectors
/// of a, b, c, c, T 0.5, M 0.25, twins (a, b).
const _golden =
    '4d4b56430200010074d2040000010203040506070802000004000000030000000000003f0000803e01006101006201006300000100020002000100000000000100000000000000000000803f00000000000000000000803f000080bf0000000000000000000000bf';

Uint8List _bytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

// Where fields sit in the golden file: magic 4, version 2, id length 2, "t" 1,
// model bytes 4, sha 8, then dims 2, dtype 1, count 4, id count 4, T 4, M 4.
const _countAt = 24;
const _idCountAt = 28;
const _tAt = 32;
const _mAt = 36;
const _idsAt = 40;

Uint8List _patched(void Function(ByteData d, Uint8List b) change) {
  final b = _bytes(_golden);
  change(ByteData.sublistView(b), b);
  return b;
}

void main() {
  test('reads a file written by the Python tool', () {
    final f = VectorFile.parse(_bytes(_golden));
    expect(f.modelId, 't');
    expect(f.dims, 2);
    expect(f.ids, ['a', 'b', 'c']);
    expect(f.owner, [0, 1, 2, 2]);
    expect(f.vectors, [1, 0, 0, 1, -1, 0, 0, -0.5]);
    expect(f.threshold, 0.5);
    expect(f.margin, 0.25);
    expect(f.twins, [('a', 'b')]);
    expect(f.count, 4);
    expect(f.modelBytes, 1234);
    expect(f.modelSha8, [1, 2, 3, 4, 5, 6, 7, 8]);
  });

  test('the header alone gives the model id and the numbers', () {
    final h = VectorFile.parseHeader(_bytes(_golden).sublist(0, 40));
    expect(h.modelId, 't');
    expect(h.count, 4);
    expect(h.idCount, 3);
    expect(h.dims, 2);
    expect(h.threshold, 0.5);
    expect(h.modelBytes, 1234);
    expect(h.minFileBytes, 4 * (2 + 2 * 4) + 3 * 2 + 4);
  });

  test('a wrong magic, a cut file and a wrong version are refused', () {
    final bad = _bytes(_golden)..[0] = 0;
    expect(() => VectorFile.parse(bad), throwsA(isA<MatcherException>()));
    final cut = _bytes(_golden).sublist(0, _golden.length ~/ 2 - 8);
    expect(() => VectorFile.parse(cut), throwsA(isA<MatcherException>()));
    final v2 = _bytes(_golden)..[4] = 3;
    expect(() => VectorFile.parse(v2), throwsA(isA<MatcherException>()));
  });

  test('a mug index outside the id list is refused', () {
    final bad = _bytes(_golden);
    // The first owner entry sits after the three ids of 3 bytes each.
    const ownerAt = _idsAt + 9;
    bad[ownerAt] = 9;
    expect(() => VectorFile.parse(bad), throwsA(isA<MatcherException>()));
  });

  test('numbers that would let every scan through are refused', () {
    for (final t in [double.nan, 0.0, -1.0, 1.5, double.infinity]) {
      final f = _patched((d, _) => d.setFloat32(_tAt, t, Endian.little));
      expect(
        () => VectorFile.parse(f),
        throwsA(isA<MatcherException>()),
        reason: 'T $t',
      );
    }
    for (final m in [double.nan, -0.1, 2.0]) {
      final f = _patched((d, _) => d.setFloat32(_mAt, m, Endian.little));
      expect(
        () => VectorFile.parse(f),
        throwsA(isA<MatcherException>()),
        reason: 'M $m',
      );
    }
  });

  test('a huge count is refused before anything is allocated', () {
    final f = _patched(
      (d, _) => d.setUint32(_countAt, 0xFFFFFFFF, Endian.little),
    );
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
    final g = _patched(
      (d, _) => d.setUint32(_idCountAt, 0xFFFFFFFF, Endian.little),
    );
    expect(() => VectorFile.parse(g), throwsA(isA<MatcherException>()));
  });

  test('no mugs and no vectors are refused', () {
    final f = _patched((d, _) => d.setUint32(_idCountAt, 0, Endian.little));
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
    final g = _patched((d, _) => d.setUint32(_countAt, 0, Endian.little));
    expect(() => VectorFile.parse(g), throwsA(isA<MatcherException>()));
  });

  test(
    'text that is not UTF-8 is a MatcherException, not a FormatException',
    () {
      final id = _patched((_, b) => b[_idsAt + 2] = 0xFF); // the byte of "a"
      expect(() => VectorFile.parse(id), throwsA(isA<MatcherException>()));
      final model = _patched((_, b) => b[8] = 0xFF); // the byte of "t"
      expect(
        () => VectorFile.parseHeader(model),
        throwsA(isA<MatcherException>()),
      );
    },
  );

  test('a twin that names an unknown mug is refused', () {
    // The twin count sits after the owners: ids end at _idsAt + 9, then 4 owners of 2 bytes.
    final f = _patched(
      (d, _) => d.setUint16(_idsAt + 9 + 8 + 4, 9, Endian.little),
    );
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
  });

  test(
    'a model id longer than the bytes given is cut short, even in a view',
    () {
      final big = Uint8List(200)
        ..setRange(0, 40, _bytes(_golden).sublist(0, 40));
      big[6] = 0xFF; // id length 255
      final view = Uint8List.sublistView(big, 0, 40);
      expect(
        () => VectorFile.parseHeader(view),
        throwsA(isA<MatcherException>()),
      );
    },
  );
}
