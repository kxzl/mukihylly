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

/// The same file with dtype 1 (float16) and dtype 2 (int8, one scale per
/// row), also written by the Python tool and checked in `test_vectors.py`.
const _goldenF16 =
    '4d4b56430200010074d2040000010203040506070802000104000000030000000000003f0000803e0100610100620100630000010002000200010000000000010000000000000000003c00000000003c00bc0000000000b8';
const _goldenInt8 =
    '4d4b56430200010074d2040000010203040506070802000204000000030000000000003f0000803e01006101006201006300000100020002000100000000000100000000000000000402013c0402013c0402013c0402813b7f00007f81000081';

Uint8List _bytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

// Where fields sit in the golden file: magic 4, version 2, id length 2, "t" 1,
// model bytes 4, sha 8, then dims 2, dtype 1, count 4, id count 4, T 4, M 4.
const _countAt = 24;
const _idCountAt = 28;
const _dtypeAt = 23;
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

  test('reads float16 and int8 files written by the Python tool', () {
    for (final golden in [_goldenF16, _goldenInt8]) {
      final f = VectorFile.parse(_bytes(golden));
      expect(f.ids, ['a', 'b', 'c']);
      expect(f.owner, [0, 1, 2, 2]);
      expect(f.twins, [('a', 'b')]);
      expect(f.threshold, 0.5);
      const want = [1.0, 0.0, 0.0, 1.0, -1.0, 0.0, 0.0, -0.5];
      for (var i = 0; i < want.length; i++) {
        expect(f.vectors[i], closeTo(want[i], 1e-6));
      }
    }
  });

  test('the header says the dtype and the size it needs', () {
    final h16 = VectorFile.parseHeader(_bytes(_goldenF16).sublist(0, 40));
    expect(h16.dtype, VectorFile.dtypeFloat16);
    expect(h16.minFileBytes, 4 * (2 + 2 * 2) + 3 * 2 + 4);
    final h8 = VectorFile.parseHeader(_bytes(_goldenInt8).sublist(0, 40));
    expect(h8.dtype, VectorFile.dtypeInt8);
    // each row: u16 owner, 2 int8 values, a float32 scale
    expect(h8.minFileBytes, 4 * (2 + 2 * 1 + 4) + 3 * 2 + 4);
  });

  test('an int8 or float16 file cut anywhere is refused', () {
    for (final golden in [_goldenF16, _goldenInt8]) {
      final all = _bytes(golden);
      for (var n = 0; n < all.length; n++) {
        expect(
          () => VectorFile.parse(all.sublist(0, n)),
          throwsA(isA<MatcherException>()),
          reason: 'cut at $n of ${all.length}',
        );
      }
    }
  });

  test('a dtype the app does not know is refused', () {
    for (final t in [3, 255]) {
      final f = _patched((_, b) => b[_dtypeAt] = t);
      expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
      expect(() => VectorFile.parseHeader(f), throwsA(isA<MatcherException>()));
    }
  });

  test('a huge count in an int8 file is refused before allocating', () {
    final f = _bytes(_goldenInt8);
    ByteData.sublistView(f).setUint32(_countAt, 0xFFFFFFFF, Endian.little);
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
  });

  test('an int8 scale that is not a number is refused', () {
    // The scales start after the padding: the float32 file has its vectors at
    // the same offset (the golden's rows start at 8 * k).
    final f = _bytes(_goldenInt8);
    final at = f.length - 4 * 4 - 8; // 8 int8 values, 4 scales before them
    ByteData.sublistView(f).setFloat32(at, double.nan, Endian.little);
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
  });

  test('an int8 scale below zero is refused', () {
    final f = _bytes(_goldenInt8);
    final at = f.length - 4 * 4 - 8;
    ByteData.sublistView(f).setFloat32(at, -0.5, Endian.little);
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
    // Zero is what the writer gives an all-zero row: it stays valid.
    ByteData.sublistView(f).setFloat32(at, 0, Endian.little);
    expect(VectorFile.parse(f).vectors.take(2), [0, 0]);
  });

  group('float16 values', () {
    // The first of the 8 values (2 bytes each) at the end of the file.
    Uint8List withFirst(int half) {
      final f = _bytes(_goldenF16);
      ByteData.sublistView(f).setUint16(f.length - 16, half, Endian.little);
      return f;
    }

    test('subnormal, smallest and largest finite numbers are read exactly', () {
      for (final (half, want) in [
        (0x0001, 5.960464477539063e-8), // 2^-24, the smallest subnormal
        (0x03FF, 1023 * 5.960464477539063e-8), // the largest subnormal
        (0x0400, 6.103515625e-5), // 2^-14, the smallest normal
        (0x7BFF, 65504.0), // the largest finite
        (0x8001, -5.960464477539063e-8),
        (0x8000, 0.0), // negative zero
      ]) {
        final f = VectorFile.parse(withFirst(half));
        expect(f.vectors[0], want, reason: 'half 0x${half.toRadixString(16)}');
      }
    });

    test('infinity and not-a-number are refused', () {
      for (final half in [0x7C00, 0xFC00, 0x7C01, 0x7E00, 0xFFFF]) {
        expect(
          () => VectorFile.parse(withFirst(half)),
          throwsA(isA<MatcherException>()),
          reason: 'half 0x${half.toRadixString(16)}',
        );
      }
    });
  });

  test('a float32 value that is not a number is refused', () {
    final f = _bytes(_golden);
    ByteData.sublistView(f)
        .setFloat32(f.length - 32, double.nan, Endian.little);
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
    ByteData.sublistView(f)
        .setFloat32(f.length - 32, double.infinity, Endian.little);
    expect(() => VectorFile.parse(f), throwsA(isA<MatcherException>()));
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
