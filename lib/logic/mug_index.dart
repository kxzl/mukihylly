import 'dart:typed_data';

import '../data/vector_file.dart';
import 'mug_matcher.dart';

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
  /// Ties keep file order.
  MatchResult search(Float32List query, {PersonalSet? personal}) {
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
    // The user's own references: each lifts only its own mug.
    final mine = List<bool>.filled(file.ids.length, false);
    if (personal != null && personal.dims == dims) {
      final pv = personal.vectors;
      for (var i = 0; i < personal.owner.length; i++) {
        var dot = 0.0;
        final o = i * dims;
        for (var k = 0; k < dims; k++) {
          dot += pv[o + k] * query[k];
        }
        final m = personal.owner[i];
        if (dot > best[m]) {
          best[m] = dot;
          mine[m] = true;
        }
      }
    }
    final order = List<int>.generate(best.length, (i) => i)
      ..sort((a, b) {
        final c = best[b].compareTo(best[a]);
        return c != 0 ? c : a.compareTo(b);
      });
    final top = [
      for (final i in order.take(topCount))
        MatchCandidate(file.ids[i], best[i], personal: mine[i]),
    ];
    return decide(top);
  }

  /// Applies the auto-add rule to a ranked list.
  MatchResult decide(List<MatchCandidate> top) {
    if (top.isEmpty) {
      return const MatchResult(top: [], autoAdd: false, why: 'no candidates');
    }
    final first = top.first;
    // A look lifted by the user's own reference may ask, never add by itself:
    // the auto-add rule was fitted on catalog pictures.
    if (first.personal) {
      return MatchResult(top: top, autoAdd: false, why: 'own reference');
    }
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
