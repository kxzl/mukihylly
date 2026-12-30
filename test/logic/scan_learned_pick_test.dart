import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/mug_index.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/scan_decider.dart';

/// The app is sure of A, the user picks B, the phone learns the look, and B
/// stays in the outline: with the real [MugIndex] and [ScanDecider].
void main() {
  // A and B at right angles.
  final index = MugIndex(
    VectorFile(
      modelId: 'test',
      dims: 3,
      ids: ['a', 'b'],
      owner: Uint16List.fromList([0, 1]),
      vectors: Float32List.fromList([1, 0, 0, 0, 1, 0]),
      threshold: 0.9,
      margin: 0.1,
      twins: const [],
    ),
  );

  Float32List vector(List<double> v) => Float32List.fromList(v);

  for (final a in [0.82, 0.85, 0.90]) {
    for (final match in [0.88, 0.90, 0.92, 0.94, 0.96, 0.98]) {
      test('A at $a, the next look at $match of B\'s new reference', () {
        final rest = math.sqrt(1 - a * a);
        // The look that was picked, and one that is [a] like A too and
        // [match] like the first.
        final first = vector([a, rest, 0]);
        final turn = (match - a * a) / (1 - a * a);
        final next = vector([
          a,
          rest * turn,
          rest * math.sqrt(1 - turn * turn),
        ]);
        final d = ScanDecider(
          personalAskScore: ScanDecider.personalAskScoreCutout,
          personalAskMargin: ScanDecider.personalAskMarginCutout,
          stripScore: ScanDecider.stripScoreCutout,
        );
        expect(d.matched(0, index.search(first)).sureId, 'a');
        d.dealtWith('b', taught: true, read: 'a');
        final own = index.personalSet([('b', first)]);
        MatchResult look(Float32List v) => index.search(v, personal: own);

        var t = 400;
        void held() {
          final r = d.matched(t += 400, look(next));
          expect(r.strip, isEmpty, reason: 'at $t');
          expect(r.pill, ScanPill.done, reason: 'at $t');
        }

        for (var i = 0; i < 10; i++) {
          held();
        }
        // One missed look changes nothing.
        d.empty(t += 400);
        for (var i = 0; i < 5; i++) {
          held();
        }
        // The real A after a short gap.
        d
          ..empty(t += 400)
          ..empty(t += 400);
        expect(d.matched(t += 400, look(vector([1, 0, 0]))).sureId, 'a');
      });
    }
  }
}
