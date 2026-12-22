import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/mug_index.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/scan_decider.dart';

/// A file of 2-d vectors: one row per (mug id, x, y).
VectorFile _file(
  List<(String, double, double)> rows, {
  double t = 0.9,
  double m = 0.1,
  List<(String, String)> twins = const [],
}) {
  final ids = <String>[];
  for (final r in rows) {
    if (!ids.contains(r.$1)) ids.add(r.$1);
  }
  final vec = Float32List(rows.length * 2);
  final owner = Uint16List(rows.length);
  for (var i = 0; i < rows.length; i++) {
    vec[i * 2] = rows[i].$2;
    vec[i * 2 + 1] = rows[i].$3;
    owner[i] = ids.indexOf(rows[i].$1);
  }
  return VectorFile(
    modelId: 'test',
    dims: 2,
    ids: ids,
    owner: owner,
    vectors: vec,
    threshold: t,
    margin: m,
    twins: twins,
  );
}

void main() {
  group('MugIndex.search', () {
    final rows = [
      ('a', 1.0, 0.0),
      ('b', 0.0, 1.0),
      ('c', -1.0, 0.0),
      ('c', 0.0, -1.0), // second copy of c
    ];

    test('ranks by best copy, best first, at most five', () {
      final index = MugIndex(_file(rows));
      final r = index.search(Float32List.fromList([0.0, -1.0]));
      expect(r.top.map((c) => c.mugId), ['c', 'a', 'b']);
      expect(r.top.first.score, closeTo(1.0, 1e-6));
      expect(r.top.length, lessThanOrEqualTo(MugIndex.topCount));
    });

    test('keeps at most 5 candidates', () {
      final many = [for (var i = 0; i < 9; i++) ('m$i', 1.0 - i * 0.01, 0.0)];
      final r = MugIndex(_file(many)).search(Float32List.fromList([1, 0]));
      expect(r.top.length, 5);
      expect(r.top.first.mugId, 'm0');
    });

    test('a query of the wrong length is refused', () {
      expect(
        () => MugIndex(_file(rows)).search(Float32List(3)),
        throwsA(isA<MatcherException>()),
      );
    });
  });

  group('MugIndex.decide (the auto-add rule)', () {
    MugIndex index({List<(String, String)> twins = const []}) => MugIndex(
      _file(
        [('a', 1.0, 0.0), ('b', 0.0, 1.0)],
        t: 0.864,
        m: 0.048,
        twins: twins,
      ),
    );
    List<MatchCandidate> top(double s1, double s2) => [
      MatchCandidate('a', s1),
      MatchCandidate('b', s2),
    ];

    test('sure and clear: auto-add, no reason', () {
      final r = index().decide(top(0.95, 0.80));
      expect(r.autoAdd, isTrue);
      expect(r.why, isNull);
    });

    test('exactly at both limits still adds', () {
      final r = index().decide(top(0.864, 0.864 - 0.048));
      expect(r.autoAdd, isTrue);
    });

    test('best score below T: no auto-add, says why', () {
      final r = index().decide(top(0.86, 0.50));
      expect(r.autoAdd, isFalse);
      expect(r.why, 'score 0.860 < 0.864');
    });

    test('lead below M: no auto-add, says why', () {
      final r = index().decide(top(0.95, 0.93));
      expect(r.autoAdd, isFalse);
      expect(r.why, 'margin 0.020 < 0.048');
    });

    test('a twin is never auto-added, even when sure and clear', () {
      final r = index(twins: [('a', 'z')]).decide(top(0.99, 0.10));
      expect(r.autoAdd, isFalse);
      expect(r.why, 'twin of z');
    });

    test('a twin pair blocks from either side', () {
      final i = index(twins: [('x', 'a')]);
      expect(i.twinOf('a'), 'x');
      expect(i.decide(top(0.99, 0.10)).autoAdd, isFalse);
    });

    test('a NaN score or a NaN limit never adds (fail closed)', () {
      expect(index().decide(top(double.nan, 0.1)).autoAdd, isFalse);
      expect(index().decide(top(0.99, double.nan)).autoAdd, isFalse);
      final nanT = MugIndex(_file([('a', 1.0, 0.0)], t: double.nan, m: 0.05));
      expect(nanT.decide(top(0.5, 0.1)).autoAdd, isFalse);
      final nanM = MugIndex(_file([('a', 1.0, 0.0)], t: 0.8, m: double.nan));
      expect(nanM.decide(top(0.99, 0.1)).autoAdd, isFalse);
    });

    test(
      'a twin in second place does not block (only the best mug counts)',
      () {
        final i = index(twins: [('b', 'z')]);
        expect(i.decide(top(0.99, 0.10)).autoAdd, isTrue);
      },
    );

    test('a single candidate leads by its whole score', () {
      final r = index().decide([const MatchCandidate('a', 0.9)]);
      expect(r.autoAdd, isTrue);
    });

    test('no candidates: nothing to add', () {
      final r = index().decide(const []);
      expect(r.autoAdd, isFalse);
      expect(r.top, isEmpty);
    });

    test('search applies the rule to the real ranking', () {
      final i = MugIndex(
        _file(
          [('a', 1.0, 0.0), ('b', 0.0, 1.0)],
          t: 0.9,
          m: 0.5,
          twins: const [],
        ),
      );
      expect(i.search(Float32List.fromList([1, 0])).autoAdd, isTrue);
      // Halfway between a and b: both 0.707, no lead.
      final half = Float32List.fromList([0.7071068, 0.7071068]);
      expect(i.search(half).autoAdd, isFalse);
    });
  });

  group('the user\'s own references', () {
    // m-19 and m-116 are twins in the catalog; x is "looks like m-19".
    VectorFile twins() => _file(
      [('m-19', 1.0, 0.0), ('m-116', 0.96, 0.28), ('other', 0.0, 1.0)],
      t: 0.85,
      m: 0.05,
      twins: [('m-19', 'm-116')],
    );
    Float32List v(double x, double y) => Float32List.fromList([x, y]);

    test('a reference lifts only its own mug, and says so', () {
      final index = MugIndex(twins());
      final query = v(0.6, 0.8);
      final plain = index.search(query);
      final lifted = index.search(
        query,
        personal: index.personalSet([('other', v(0.6, 0.8))]),
      );
      expect(lifted.top.first.mugId, 'other');
      expect(lifted.top.first.score, closeTo(1.0, 1e-6));
      expect(lifted.top.first.personal, isTrue);
      for (final c in lifted.top.skip(1)) {
        final before = plain.top.firstWhere((p) => p.mugId == c.mugId);
        expect(c.score, before.score, reason: c.mugId);
        expect(c.personal, isFalse);
      }
    });

    test('a look lifted by a reference never adds by itself', () {
      // The catalog alone gives "other" 0.8, under T: the reference's 1.0 does
      // not count for an add.
      final index = MugIndex(twins());
      final r = index.search(
        v(0.6, 0.8),
        personal: index.personalSet([('other', v(0.6, 0.8))]),
      );
      expect(r.top.first.personal, isTrue);
      expect(r.top.first.score, closeTo(1.0, 1e-6));
      expect(r.autoAdd, isFalse);
      expect(r.why, startsWith('own reference'));
    });

    test('a reference that scores under the catalog changes nothing', () {
      final index = MugIndex(twins());
      final r = index.search(
        v(1.0, 0.0),
        personal: index.personalSet([('m-19', v(0.0, 1.0))]),
      );
      expect(r.top.first.mugId, 'm-19');
      expect(r.top.first.personal, isFalse);
    });

    test('a twin look with a reference of the other twin: the right twin '
        'stays on top', () {
      // The user taught m-19; the camera sees m-116. The m-19 reference
      // scores high, but not over m-116's own catalog score.
      final index = MugIndex(twins());
      final query = v(0.96, 0.28);
      final r = index.search(
        query,
        personal: index.personalSet([('m-19', v(0.98, 0.2))]),
      );
      expect(r.top.first.mugId, 'm-116');
      expect(r.top.first.personal, isFalse);
      expect(r.top[1].mugId, 'm-19');
      expect(r.top[1].personal, isFalse, reason: 'too weak to lift');
      expect(r.autoAdd, isFalse, reason: 'twin');
    });

    // The next mug after m-17 was taught: a look of m-19 at which the m-17
    // reference scores a little higher (phone, build 2019, 12:30:32).
    final dirs = _file([
      ('m-17', 0.7, math.sqrt(1 - 0.49)),
      ('m-19', 0.777, math.sqrt(1 - 0.777 * 0.777)),
      ('far', -1.0, 0.0),
    ]);
    // The look is (1, 0), so a vector's x is its score.
    MatchResult look(double own, {bool cutout = true, String id = 'm-17'}) {
      final index = MugIndex(dirs);
      return index.search(
        v(1.0, 0.0),
        cutout: cutout,
        personal: index.personalSet([(id, v(own, math.sqrt(1 - own * own)))]),
      );
    }

    test('a weak reference does not hide the next mug; it only keeps its mug '
        'second', () {
      for (final own in [0.789, 0.809, 0.822, 0.85]) {
        for (final cutout in [true, false]) {
          final r = look(own, cutout: cutout);
          expect(r.top.first.mugId, 'm-19', reason: '$own, cut-out $cutout');
          expect(r.top.first.score, closeTo(0.777, 1e-6));
          expect(r.top[1].mugId, 'm-17');
          expect(r.top[1].score, closeTo(0.7, 1e-6), reason: 'catalog score');
          expect(r.top[1].personal, isFalse);
        }
      }
    });

    test('a strong reference lifts: 0.76 and 0.075 ahead for a cut-out, 0.86 '
        'and 0.03 for a box crop', () {
      expect(ScanDecider.holdScore(cutout: true), closeTo(0.76, 1e-9));
      expect(ScanDecider.holdMargin(cutout: true), closeTo(0.075, 1e-9));
      expect(ScanDecider.holdScore(cutout: false), closeTo(0.86, 1e-9));
      expect(ScanDecider.holdMargin(cutout: false), closeTo(0.03, 1e-9));
      final cut = look(0.86);
      expect(cut.top.first.mugId, 'm-17');
      expect(cut.top.first.personal, isTrue);
      expect(cut.top.first.score, closeTo(0.86, 1e-6));
      expect(look(0.855, cutout: false).top.first.mugId, 'm-19');
      expect(look(0.865, cutout: false).top.first.mugId, 'm-17');
    });

    test('a learned mug is asked about on the first look when the catalog '
        'alone would (box, catalog 0.84, own photo 0.90)', () {
      final index = MugIndex(
        _file([
          ('a', 0.84, math.sqrt(1 - 0.84 * 0.84)),
          ('b', 0.74, math.sqrt(1 - 0.74 * 0.74)),
          ('far', -1.0, 0.0),
        ]),
      );
      final r = index.search(
        v(1.0, 0.0),
        cutout: false,
        personal: index.personalSet([('a', v(0.9, math.sqrt(1 - 0.81)))]),
      );
      expect(r.top.first.personal, isTrue);
      expect(r.top.first.catalogScore, closeTo(0.84, 1e-6));
      expect(ScanDecider().matched(0, r).sureId, 'a');
    });

    test('a learned mug that the catalog is sure of by itself may still be '
        'added automatically (review M8)', () {
      final index = MugIndex(_file([('a', 0.95, 0.3122), ('b', 0.0, 1.0)]));
      final r = index.search(
        v(1.0, 0.0),
        personal: index.personalSet([('a', v(1.0, 0.0))]),
      );
      expect(r.top.first.personal, isTrue);
      expect(r.top.first.score, closeTo(1.0, 1e-6));
      expect(r.autoAdd, isTrue);
    });

    test('references of mugs no longer in the catalog are left out', () {
      final index = MugIndex(twins());
      final set = index.personalSet([
        ('gone', v(1.0, 0.0)),
        ('m-19', v(1.0, 0.0)),
      ]);
      expect(set.owner, [0]);
    });
  });
}
