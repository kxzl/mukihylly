import '../l10n/l10n.dart';
import '../models/catalog.dart';
import '../models/mug.dart';
import 'mug_search.dart';

/// The mugs of [series] (the English name) in [catalog], in [inSeriesOrder].
List<Mug> mugsOfSeries(Catalog catalog, String series) => inSeriesOrder([
  for (final mug in catalog.mugs)
    if (mug.series == series) mug,
]);

/// The mugs of one series in the order every list of a series has: a letter or
/// name series ([isNameSeries]) by the name shown ([compareShownNames]), any
/// other oldest first, then by name, the ones with no year last. Marks play no
/// part, so a mug keeps its place whatever the user has.
List<Mug> inSeriesOrder(Iterable<Mug> mugs) {
  final list = mugs.toList();
  if (isNameSeries(list)) return list..sort(compareShownNames);
  return list..sort((a, b) {
    final ay = a.year, by = b.year;
    if (ay != by) {
      if (ay == null) return 1;
      if (by == null) return -1;
      return ay.compareTo(by);
    }
    return compareShownNames(a, b);
  });
}

/// Whether nearly all of [mugs] (at least 80 %, and at least 5) have a name
/// that begins with the same word, as "Letter A" and "Letter B" do. Read from
/// the English name, so a series has the same kind of order in every language.
bool isNameSeries(List<Mug> mugs) {
  final counts = <String, int>{};
  var most = 0;
  for (final mug in mugs) {
    final first = mug.name.trim().toLowerCase().split(' ').first;
    final count = counts[first] = (counts[first] ?? 0) + 1;
    if (count > most) most = count;
  }
  return most >= 5 && most * 5 >= mugs.length * 4;
}

/// A to Z by the name shown, as the language in use orders its letters: case
/// does not matter, and Å, Ä, Ö (Swedish, Finnish) or Æ, Ø, Å (Norwegian) come
/// after Z. A size at the end ("0.4 L") counts only between equal names, the
/// smaller first and no size before any. Then by id.
int compareShownNames(Mug a, Mug b) {
  final (an, asize) = _splitName(a.localName);
  final (bn, bsize) = _splitName(b.localName);
  var c = compareShownText(an, bn);
  if (c == 0) c = asize.compareTo(bsize);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Newest first, the ones with no year last; then [compareShownNames].
int compareShownYears(Mug a, Mug b) {
  final ay = a.year, by = b.year;
  if (ay != by) {
    if (ay == null) return 1;
    if (by == null) return -1;
    return by.compareTo(ay);
  }
  return compareShownNames(a, b);
}

/// A to Z by the series shown, the mugs with no series last; then
/// [compareShownNames].
int compareShownSeries(Mug a, Mug b) {
  final as = a.localSeries, bs = b.localSeries;
  if (as != bs) {
    if (as == null) return 1;
    if (bs == null) return -1;
    final c = compareShownText(as, bs);
    if (c != 0) return c;
  }
  return compareShownNames(a, b);
}

/// [a] to [b] as the language in use orders its letters ([compareShownNames]),
/// for names that are not a mug's: the series.
int compareShownText(String a, String b) {
  final (al, ak) = _keyOf(a);
  final (bl, bk) = _keyOf(b);
  final c = ak.compareTo(bk);
  // "a" and "ä" are one letter in English: the plain one first.
  return c != 0 ? c : al.compareTo(bl);
}

/// How many names each cache below holds. A catalog has far fewer.
const int _cacheMost = 4096;

/// A sort asks for the same names again and again, and a search box sorts on
/// every letter typed: each name is worked out once per language.
final Map<String, (String, double)> _splits = {};
final Map<String, (String, String)> _keys = {};
String _keysFor = '';

(String, double) _splitName(String name) {
  if (_splits.length >= _cacheMost) _splits.clear();
  return _splits[name] ??= _nameAndSize(name);
}

/// [text] in lower case, and its letter key in the language in use.
(String, String) _keyOf(String text) {
  if (_keysFor != L10n.language || _keys.length >= _cacheMost) {
    _keys.clear();
    _keysFor = L10n.language;
  }
  return _keys[text] ??= () {
    final lower = text.toLowerCase();
    return (lower, _letterKey(lower));
  }();
}

final RegExp _size = RegExp(r'\s+(\d+(?:[.,]\d+)?)\s*(ml|cl|dl|l)$');

const Map<String, int> _millilitres = {'ml': 1, 'cl': 10, 'dl': 100, 'l': 1000};

/// [name] in lower case without the size at its end, and that size in ml.
(String, double) _nameAndSize(String name) {
  final lower = name.trim().toLowerCase();
  final match = _size.firstMatch(lower);
  if (match == null) return (lower, 0);
  final number = double.parse(match[1]!.replaceAll(',', '.'));
  return (lower.substring(0, match.start), number * _millilitres[match[2]]!);
}

// "{", "|" and "}" are the three code points right after "z".
const Map<String, String> _swedish = {
  'å': '{', 'ä': '|', 'æ': '|', 'ö': '}', 'ø': '}', //
};

const Map<String, Map<String, String>> _afterZ = {
  'sv': _swedish,
  'fi': _swedish,
  'nb': {'æ': '{', 'ä': '{', 'ø': '|', 'ö': '|', 'å': '}'},
};

/// [lower] with its letters as the language in use files them: its own letters
/// after "z", every other accented letter as the plain one.
String _letterKey(String lower) {
  final own = _afterZ[L10n.language] ?? const {};
  return [
    for (final rune in lower.runes)
      own[String.fromCharCode(rune)] ?? foldText(String.fromCharCode(rune)),
  ].join();
}

/// A series by its key (the English name) and its name in the language in use.
typedef SeriesHit = ({String name, String label});

/// The one series of [catalog] that [query] names: every word of it starts a
/// word of the series' name, in any language. Null when it names none or more
/// than one ("mug" would bury the mugs found under series), except that a
/// series' whole name is that series even when others have it in theirs. Null
/// for a query of fewer than three letters.
SeriesHit? searchSeries(Catalog catalog, String query) {
  final asked = foldedWords(query);
  if (asked.join().length < 3) return null;
  final whole = asked.join(' ');
  final seen = <String>{};
  final hits = <SeriesHit>[];
  for (final mug in catalog.mugs) {
    final series = mug.series;
    if (series == null || !seen.add(series)) continue;
    var named = false;
    for (final name in [series, ...mug.seriesNames.values]) {
      final words = foldedWords(name);
      if (words.join(' ') == whole) {
        return (name: series, label: mug.localSeries ?? series);
      }
      named |= asked.every((a) => words.any((w) => w.startsWith(a)));
    }
    if (named) hits.add((name: series, label: mug.localSeries ?? series));
  }
  return hits.length == 1 ? hits.single : null;
}
