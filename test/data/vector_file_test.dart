import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/mug_matcher.dart';

/// Written by `tools/recognition/recog/vectors.py` (the same bytes are checked
/// in `tools/recognition/tests/test_vectors.py`): model id "t", 2 dims, mugs
/// a, b, c, vectors of a, b, c, c, T 0.5, M 0.25, twins (a, b).
const _golden =
    '4d4b5643010001007402000004000000030000000000003f0000803e010061010062010063000001000200020001000000000001000000000000803f00000000000000000000803f000080bf0000000000000000000000bf';

Uint8List _bytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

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
  });

  test('the header alone gives the model id and the numbers', () {
    final h = VectorFile.parseHeader(_bytes(_golden).sublist(0, 40));
    expect(h.modelId, 't');
    expect(h.count, 4);
    expect(h.idCount, 3);
    expect(h.dims, 2);
    expect(h.threshold, 0.5);
  });

  test('a wrong magic, a cut file and a wrong version are refused', () {
    final bad = _bytes(_golden)..[0] = 0;
    expect(() => VectorFile.parse(bad), throwsA(isA<MatcherException>()));
    final cut = _bytes(_golden).sublist(0, _golden.length ~/ 2 - 8);
    expect(() => VectorFile.parse(cut), throwsA(isA<MatcherException>()));
    final v2 = _bytes(_golden)..[4] = 2;
    expect(() => VectorFile.parse(v2), throwsA(isA<MatcherException>()));
  });

  test('a mug index outside the id list is refused', () {
    final bad = _bytes(_golden);
    // The first owner entry sits after the ids: magic 4, version 2, id len 2,
    // "t" 1, dims 2, dtype 1, count 4, id count 4, T 4, M 4, ids 3 x 3.
    const ownerAt = 4 + 2 + 2 + 1 + 2 + 1 + 4 + 4 + 4 + 4 + 9;
    bad[ownerAt] = 9;
    expect(() => VectorFile.parse(bad), throwsA(isA<MatcherException>()));
  });
}
