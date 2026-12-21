import 'dart:typed_data';

import '../data/vector_file.dart';
import 'mug_matcher.dart';
import 'scan_decider.dart';

/// The catalog vectors and the auto-add rule: turns the match vector of a scan
/// into a [MatchResult]. Plain synchronous code, so it runs in the matcher's
/// isolate and in unit tests. The same rule is in `tools/recognition/recog/rule.py`.
///
/// autoAdd = s1 >= T and s1 - s2 >= M and the best mug is in no twin pair.
/// s1 and s2 are the best and the second best score; a mug's score is its best
/// vector (a mug has several, see `docs/SPEC.md` section 6).
class MugIndex {
  MugIndex(this.file) : _twinOf = _twinMap(file.twins);

  /// How many candidates [search] returns at most.
  static const int topCount = 5;

  final VectorFile file;
  final Map<String, String> _twinOf;

  /// The mug it is a twin of, for a mug that is in a twin pair, else null.
  String? twinOf(String mugId) => _twinOf[mugId];

  /// The best [topCount] mugs for [query] (length `file.dims`, length 1).
  /// Ties keep file order. [cutout] says whether the look is a cut-out or a
  /// box crop: the bars for the user's own references differ.
  ///
  /// An own reference ([personal]) lifts its mug to its own score only when it
  /// is strong: at least [ScanDecider.holdScore], and [ScanDecider.holdMargin]
  /// ahead of every other mug's catalog score. A weak one changes no score (it
  /// used to hide the next mug); it only puts its mug second in the list, so
  /// the strip still shows it. Numbers: `docs/SPEC.md`, Quick scan.
  MatchResult search(
    Float32List query, {
    PersonalSet? personal,
    bool cutout = true,
  }) {
    final dims = file.dims;
    if (query.length != dims) {
      throw MatcherException('Query has ${query.length} values, not $dims.');
    }
    final best = Float64List(file.ids.length)
      ..fillRange(0, file.ids.length, -2);
    final v = file.vectors;
    final owner = file.owner;
    for (var i = 0; i < owner.length; i++) {
      var dot = 0.0;
      final o = i * dims;
      for (var k = 0; k < dims; k++) {
        dot += v[o + k] * query[k];
      }
      if (dot > best[owner[i]]) best[owner[i]] = dot;
    }
    // The user's own references: the best score of each mug's.
    final own = Float64List(file.ids.length)..fillRange(0, file.ids.length, -2);
    if (personal != null && personal.dims == dims) {
      final pv = personal.vectors;
      for (var i = 0; i < personal.owner.length; i++) {
        var dot = 0.0;
        final o = i * dims;
        for (var k = 0; k < dims; k++) {
          dot += pv[o + k] * query[k];
        }
        final m = personal.owner[i];
        if (dot > own[m]) own[m] = dot;
      }
    }
    final plain = _ranked(best);
    final holdScore = ScanDecider.holdScore(cutout: cutout);
    final holdMargin = ScanDecider.holdMargin(cutout: cutout);
    final shown = Float64List.fromList(best);
    final mine = List<bool>.filled(best.length, false);
    int? weak;
    for (var m = 0; m < own.length; m++) {
      if (own[m] <= best[m]) continue;
      final rival = plain.firstWhere((i) => i != m, orElse: () => -1);
      final lead = own[m] - (rival < 0 ? -1.0 : best[rival]);
      if (own[m] >= holdScore && lead >= holdMargin) {
        shown[m] = own[m];
        mine[m] = true;
      } else if (lead > 0 && (weak == null || own[m] > own[weak])) {
        weak = m;
      }
    }
    final order = mine.contains(true) ? _ranked(shown) : plain;
    final top = order.take(topCount).toList();
    if (weak != null && top.first != weak) {
      top
        ..remove(weak)
        ..insert(1, weak);
      if (top.length > topCount) top.removeLast();
    }
    final auto = decide([
      for (final i in plain.take(2)) MatchCandidate(file.ids[i], best[i]),
    ]);
    final first = top.first;
    // The auto-add rule was fitted on catalog pictures, so it judges the
    // catalog's own ranking; a reference never makes an add by itself.
    final agrees = first == plain.first;
    return MatchResult(
      top: [
        for (final i in top)
          MatchCandidate(
            file.ids[i],
            shown[i],
            personal: mine[i],
            catalogScore: mine[i] ? best[i] : null,
          ),
      ],
      autoAdd: auto.autoAdd && agrees,
      why: agrees
          ? (mine[first] && !auto.autoAdd
                ? 'own reference, ${auto.why}'
                : auto.why)
          : 'own reference',
    );
  }

  /// The mugs by score, best first; ties keep file order.
  static List<int> _ranked(Float64List score) =>
      List<int>.generate(score.length, (i) => i)..sort((a, b) {
        final c = score[b].compareTo(score[a]);
        return c != 0 ? c : a.compareTo(b);
      });

  /// Applies the auto-add rule to a ranked list.
  MatchResult decide(List<MatchCandidate> top) {
    if (top.isEmpty) {
      return const MatchResult(top: [], autoAdd: false, why: 'no candidates');
    }
    final first = top.first;
    final twin = _twinOf[first.mugId];
    if (twin != null) {
      return MatchResult(top: top, autoAdd: false, why: 'twin of $twin');
    }
    // Written so that a NaN score or number refuses (fail closed).
    if (!(first.score >= file.threshold)) {
      return MatchResult(
        top: top,
        autoAdd: false,
        why:
            'score ${first.score.toStringAsFixed(3)} < '
            '${file.threshold.toStringAsFixed(3)}',
      );
    }
    final second = top.length > 1 ? top[1].score : -1.0;
    final lead = first.score - second;
    if (!(lead >= file.margin)) {
      return MatchResult(
        top: top,
        autoAdd: false,
        why:
            'margin ${lead.toStringAsFixed(3)} < '
            '${file.margin.toStringAsFixed(3)}',
      );
    }
    return MatchResult(top: top, autoAdd: true);
  }

  /// The user's references in the index's terms: each vector's mug as an
  /// index into [VectorFile.ids]. References of mugs no longer in the catalog
  /// are left out.
  PersonalSet personalSet(List<(String, Float32List)> refs) {
    final at = {for (var i = 0; i < file.ids.length; i++) file.ids[i]: i};
    final owner = <int>[];
    final vectors = <double>[];
    for (final (id, v) in refs) {
      final i = at[id];
      if (i == null || v.length != file.dims) continue;
      owner.add(i);
      vectors.addAll(v);
    }
    return PersonalSet(
      Int32List.fromList(owner),
      Float32List.fromList(vectors),
      file.dims,
    );
  }

  static Map<String, String> _twinMap(List<(String, String)> pairs) {
    final out = <String, String>{};
    for (final (a, b) in pairs) {
      out.putIfAbsent(a, () => b);
      out.putIfAbsent(b, () => a);
    }
    return out;
  }
}

/// The user's own references, ready for [MugIndex.search].
class PersonalSet {
  const PersonalSet(this.owner, this.vectors, this.dims);

  /// The mug (index into the catalog ids) of each vector.
  final Int32List owner;

  /// The vectors, one after another, [dims] each.
  final Float32List vectors;
  final int dims;
}
