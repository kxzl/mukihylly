import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/personal_refs.dart';

void main() {
  final sha = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
  Float32List v(double x) => Float32List.fromList([x, -x, 0.5]);

  test('a file reads back as it was written', () {
    final refs = PersonalRefs.empty(
      sha,
      3,
    ).add('m-19', v(0.1)).add('ø-é', v(2));
    final back = PersonalRefs.parse(refs.encode(), sha8: sha, dims: 3)!;
    expect(back.entries.map((e) => e.$1), ['m-19', 'ø-é']);
    expect(back.entries[1].$2, v(2));
  });

  test('a mug keeps its 3 newest references', () {
    var refs = PersonalRefs.empty(sha, 3);
    for (var i = 1; i <= 5; i++) {
      refs = refs.add('a', v(i.toDouble())).add('b', v(-1));
    }
    final a = [
      for (final e in refs.entries)
        if (e.$1 == 'a') e.$2[0],
    ];
    expect(a, [3, 4, 5]);
    expect(refs.entries.where((e) => e.$1 == 'b').length, 3);
  });

  test('Undo drops exactly that reference', () {
    final refs = PersonalRefs.empty(sha, 3).add('a', v(1)).add('a', v(2));
    final left = refs.remove('a', v(1));
    expect(left.entries.single.$2, v(2));
    expect(identical(left.remove('b', v(2)), left), isTrue);
  });

  test('"No" drops only the reference nearest to that look', () {
    Float32List u(double x, double y) => Float32List.fromList([x, y, 0]);
    final refs = PersonalRefs.empty(
      sha,
      3,
    ).add('a', u(1, 0)).add('a', u(0, 1)).add('b', u(1, 0));
    final left = refs.removeNearest('a', u(0.9, 0.1));
    expect(left.entries.map((e) => (e.$1, e.$2[1])), [('a', 1.0), ('b', 0.0)]);
    expect(identical(left.removeNearest('c', u(1, 0)), left), isTrue);
  });

  test('references of another model, another size or a cut file are not '
      'read', () {
    final bytes = PersonalRefs.empty(sha, 3).add('a', v(1)).encode();
    final other = Uint8List.fromList([9, 2, 3, 4, 5, 6, 7, 8]);
    expect(PersonalRefs.parse(bytes, sha8: other, dims: 3), isNull);
    expect(PersonalRefs.parse(bytes, sha8: sha, dims: 4), isNull);
    expect(
      PersonalRefs.parse(
        bytes.sublist(0, bytes.length - 1),
        sha8: sha,
        dims: 3,
      ),
      isNull,
    );
    expect(PersonalRefs.parse(Uint8List(3), sha8: sha, dims: 3), isNull);
  });

  test('a vector of the wrong size is refused', () {
    expect(
      () => PersonalRefs.empty(sha, 3).add('a', Float32List(2)),
      throwsArgumentError,
    );
  });
}
