import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';

import '../../../helpers/fixture_catalog.dart';

void main() {
  final mugs = fixtureCatalog().mugs;
  List<String> ids(Iterable<Mug> list) => [for (final m in list) m.id];

  group('sortedMugs', () {
    test('by name is A to Z', () {
      expect(ids(sortedMugs(mugs.reversed, SortOrder.name)), [
        'alpha',
        'beta',
        'delta',
        'gamma',
      ]);
    });

    test('by year is newest first and undated mugs last', () {
      expect(ids(sortedMugs(mugs, SortOrder.year)), [
        'beta',
        'delta',
        'alpha',
        'gamma',
      ]);
    });

    test('by series is A to Z and mugs with no series last', () {
      expect(ids(sortedMugs(mugs, SortOrder.series)), [
        'beta',
        'alpha',
        'delta',
        'gamma',
      ]);
    });

    test('does not change the input', () {
      final before = ids(mugs);
      sortedMugs(mugs, SortOrder.year);
      expect(ids(mugs), before);
    });
  });

  group('MissingFilters', () {
    List<String> pass(MissingFilters f) => ids(mugs.where(f.allows));

    test('the default shows everything', () {
      expect(pass(const MissingFilters()), hasLength(4));
    });

    test('availability picks one', () {
      expect(pass(const MissingFilters(availability: Availability.shops)), [
        'alpha',
        'gamma',
      ]);
      expect(pass(const MissingFilters(availability: Availability.retired)), [
        'beta',
        'delta',
      ]);
    });

    test('editions can both be on, and combine with availability', () {
      final both = const MissingFilters()
          .toggleEdition(MugEdition.seasonal)
          .toggleEdition(MugEdition.limited);
      expect(pass(both), ['beta', 'gamma']);
      expect(pass(both.withAvailability(Availability.retired)), ['beta']);
      expect(pass(both.toggleEdition(MugEdition.seasonal)), ['gamma']);
    });
  });

  test('matchesQuery ignores case and an empty query matches all', () {
    expect(matchesQuery(mugs.first, ''), isTrue);
    expect(matchesQuery(mugs.first, 'lph'), isTrue);
    expect(matchesQuery(mugs.first, 'beta'), isFalse);
  });
}
