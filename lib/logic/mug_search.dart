import 'dart:math' as math;

import '../models/catalog.dart';
import '../models/mug.dart';

/// [text] in lower case without accents, so "Grön" and "gron" are one.
String foldText(String text) {
  final out = StringBuffer();
  for (final unit in text.toLowerCase().runes) {
    // A combining mark (a decomposed accent) adds nothing.
    if (unit >= 0x300 && unit <= 0x36f) continue;
    final char = String.fromCharCode(unit);
    out.write(_plain[char] ?? char);
  }
  return out.toString();
}

const Map<String, String> _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae', //
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', //
  'î': 'i', 'ï': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', //
  'ö': 'o', 'ø': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', //
  'ÿ': 'y', 'š': 's', 'ž': 'z',
};

final RegExp _gap = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

List<String> _words(String folded) => [
  for (final word in folded.split(_gap))
    if (word.isNotEmpty) word,
];

/// The words of [text], folded ([foldText]).
List<String> foldedWords(String text) => _words(foldText(text));

/// What one mug can be found by, folded once.
class _Entry {
  _Entry(Mug mug) {
    names = [
      for (final name in [mug.name, ...mug.names.values]) foldText(name),
    ];
    text = [
      ...names,
      for (final other in mug.aliases) foldText(other),
      if (mug.series case final series?) foldText(series),
      for (final series in mug.seriesNames.values) foldText(series),
      if (mug.year case final year?) '$year',
    ].join(' ');
    words = {
      ..._words(text),
      // "winterforest" typed without the space.
      for (final name in names) _words(name).join(),
    };
  }

  late final List<String> names;
  late final String text;
  late final Set<String> words;
}

final Expando<Map<String, _Entry>> _index = Expando('mugSearch');

_Entry _entry(Catalog catalog, Mug mug) =>
    (_index[catalog] ??= {})[mug.id] ??= _Entry(mug);

/// The mugs of [mugs] (from [catalog]) that have every word of [query] in
/// their name, other names, series or year. Mugs whose name starts with the
/// query come first, then those with it in the name, then the rest; each
/// group keeps the order of [mugs]. An empty query gives [mugs].
List<Mug> searchMugs(Catalog catalog, List<Mug> mugs, String query) {
  final asked = _words(foldText(query));
  if (asked.isEmpty) return mugs;
  final phrase = foldText(query.trim());
  final starts = <Mug>[], named = <Mug>[], rest = <Mug>[];
  for (final mug in mugs) {
    final entry = _entry(catalog, mug);
    if (!asked.every(entry.text.contains)) continue;
    if (entry.names.any((n) => n.startsWith(phrase))) {
      starts.add(mug);
    } else if (entry.names.any((n) => asked.every(n.contains))) {
      named.add(mug);
    } else {
      rest.add(mug);
    }
  }
  return [...starts, ...named, ...rest];
}

/// Up to [limit] mugs with words near the ones of [query], nearest first:
/// for a typing mistake. Words of up to three letters must be right; a word
/// of four or five may be one off, a longer one two. Numbers must be right.
List<Mug> closestMugs(Catalog catalog, String query, {int limit = 3}) {
  final asked = _words(foldText(query));
  if (asked.isEmpty) return const [];
  final found = <(int, int, Mug)>[];
  for (final (place, mug) in catalog.mugs.indexed) {
    final entry = _entry(catalog, mug);
    var total = 0;
    var near = true;
    for (final word in asked) {
      // A year or other number is never "nearly" another one.
      final allowed = word.length <= 3 || int.tryParse(word) != null
          ? 0
          : (word.length <= 5 ? 1 : 2);
      var best = allowed + 1;
      for (final other in entry.words) {
        best = math.min(best, _distance(word, other, best));
        // Also against the start of a longer word: still typing.
        if (best > 1 && other.length > word.length) {
          final start = other.substring(0, word.length);
          best = math.min(best, _distance(word, start, best - 1) + 1);
        }
        if (best == 0) break;
      }
      if (best > allowed) {
        near = false;
        break;
      }
      total += best;
    }
    if (near) found.add((total, place, mug));
  }
  found.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final hit in found.take(limit)) hit.$3];
}

/// The edit distance of [a] and [b], or [cap] when it is that much or more.
int _distance(String a, String b, int cap) {
  if ((a.length - b.length).abs() >= cap) return cap;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, i);
    var lowest = i;
    for (var j = 1; j <= b.length; j++) {
      final change =
          previous[j - 1] +
          (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
      row[j] = math.min(change, math.min(previous[j], row[j - 1]) + 1);
      lowest = math.min(lowest, row[j]);
    }
    if (lowest >= cap) return cap;
    previous = row;
  }
  return math.min(previous[b.length], cap);
}
