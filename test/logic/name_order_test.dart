// Every list sorted by name, and the series names, follow the letters of the
// language in use, as a letter series does.

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';

Mug mug(String id, String name, {String? series}) =>
    Mug(id: id, name: name, series: series);

// By code points: Zebra, Ärlig, Åse, Øya.
final mugs = [
  mug('oya', 'Øya', series: 'Øyene'),
  mug('zebra', 'Zebra', series: 'Zoo'),
  mug('ase', 'Åse', series: 'Åsen'),
  mug('arlig', 'Ærlig', series: 'Æra'),
];

void main() {
  setUp(() => L10n.setLanguage('nb'));
  tearDown(() => L10n.setLanguage('en'));

  const byName = ['zebra', 'arlig', 'oya', 'ase'];
  const series = ['Zoo', 'Æra', 'Øyene', 'Åsen'];

  for (final sort in [SortOrder.name, SortOrder.series]) {
    test('My mugs by ${sort.name}', () {
      final sorted = sortedOwnedMugs(mugs, (_) => true, sort);
      expect([for (final m in sorted) m.id], byName);
    });

    test('Missing and Find by ${sort.name}', () {
      expect([for (final m in sortedMugs(mugs, sort)) m.id], byName);
    });
  }

  test('both lists have one order, with and without year and series', () {
    const mixed = [
      Mug(id: 'bare-b', name: 'B'),
      Mug(id: 'old', name: 'D', year: 2001, series: 'Zoo'),
      Mug(id: 'undated', name: 'C', series: 'Æra'),
      Mug(id: 'new', name: 'E', year: 2020, series: 'Zoo'),
      Mug(id: 'loose', name: 'F', year: 2020),
      Mug(id: 'bare-a', name: 'A'),
    ];
    const expected = {
      SortOrder.name: ['bare-a', 'bare-b', 'undated', 'old', 'new', 'loose'],
      SortOrder.year: ['new', 'loose', 'old', 'bare-a', 'bare-b', 'undated'],
      SortOrder.series: ['old', 'new', 'undated', 'bare-a', 'bare-b', 'loose'],
    };
    for (final MapEntry(key: sort, value: ids) in expected.entries) {
      final owned = sortedOwnedMugs(mixed, (_) => true, sort);
      expect([for (final m in owned) m.id], ids, reason: sort.name);
      expect(
        [for (final m in sortedMugs(mixed, sort)) m.id],
        ids,
        reason: sort.name,
      );
    }
  });

  test('the series of Overview', () {
    final stats = computeOverviewStats(mugs: mugs, entries: const {});
    expect([for (final s in stats.series) s.name], series);
  });
}
