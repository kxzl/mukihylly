import '../models/catalog.dart';
import '../models/mug.dart';
import 'mug_search.dart';

/// The mugs of [series] (the English name) in [catalog]: oldest first, then by
/// name, the ones with no year last. Marks play no part, so a mug keeps its
/// place whatever the user has.
List<Mug> mugsOfSeries(Catalog catalog, String series) {
  final mugs = [
    for (final mug in catalog.mugs)
      if (mug.series == series) mug,
  ];
  return mugs..sort((a, b) {
    final ay = a.year, by = b.year;
    if (ay != by) {
      if (ay == null) return 1;
      if (by == null) return -1;
      return ay.compareTo(by);
    }
    final byName = a.localName.toLowerCase().compareTo(
      b.localName.toLowerCase(),
    );
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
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
