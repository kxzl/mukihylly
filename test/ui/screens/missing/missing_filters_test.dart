import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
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

    test('only a mug the catalog has in stock is in shops', () {
      final all = Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'stock', 'name': 'A', 'shop': 'in_stock'},
          {'id': 'sold', 'name': 'B', 'shop': 'sold_out'},
          {'id': 'soon', 'name': 'C', 'shop': 'coming_soon'},
          {'id': 'unknown', 'name': 'D'},
          {'id': 'retired', 'name': 'E', 'retired': 2008},
          {'id': 'gone', 'name': 'F', 'retired': 2008, 'shop': 'in_stock'},
        ],
      }).mugs;
      List<String> of(Availability a) =>
          ids(all.where(MissingFilters(availability: a).allows));

      expect(of(Availability.shops), ['stock']);
      expect(of(Availability.retired), ['retired', 'gone']);
      expect(of(Availability.all), hasLength(6));
    });

    test('editions can both be on, and combine with availability', () {
      final both = const MissingFilters()
          .toggleEdition(MugEdition.seasonal)
          .toggleEdition(MugEdition.limited);
      expect(pass(both), ['beta', 'gamma']);
      expect(pass(both.withAvailability(Availability.retired)), ['beta']);
      expect(pass(both.toggleEdition(MugEdition.seasonal)), ['gamma']);
    });

    test('an edition filter alone shows both shop states', () {
      final seasonal = const MissingFilters().toggleEdition(
        MugEdition.seasonal,
      );
      expect(pass(seasonal), ['beta']);
      expect(
        pass(seasonal.withAvailability(Availability.shops)),
        isEmpty,
        reason: 'the seasonal mug is retired',
      );
    });

    test('the wishlist filter keeps only wishlisted mugs', () {
      const wish = MissingFilters(wishlistOnly: true);
      final wished = {'beta', 'gamma'};
      List<String> passWish(MissingFilters f) => ids(
        mugs.where((m) => f.allows(m, wishlisted: wished.contains(m.id))),
      );
      expect(passWish(wish), ['beta', 'gamma']);
      expect(pass(wish), isEmpty, reason: 'nothing is wishlisted by default');
      // Off, the flag is ignored.
      expect(passWish(const MissingFilters()), hasLength(4));
    });

    test('availability AND edition AND wishlist all have to hold', () {
      final wished = {'beta', 'gamma', 'delta'};
      List<String> passWish(MissingFilters f) => ids(
        mugs.where((m) => f.allows(m, wishlisted: wished.contains(m.id))),
      );
      const wish = MissingFilters(wishlistOnly: true);
      expect(passWish(wish.withAvailability(Availability.retired)), [
        'beta',
        'delta',
      ]);
      expect(
        passWish(
          wish
              .withAvailability(Availability.retired)
              .toggleEdition(MugEdition.seasonal),
        ),
        ['beta'],
      );
      expect(
        passWish(
          wish
              .withAvailability(Availability.shops)
              .toggleEdition(MugEdition.seasonal),
        ),
        isEmpty,
      );
      // Two editions are alternatives: seasonal or limited, still on the
      // wishlist and in shops.
      expect(
        passWish(
          wish
              .withAvailability(Availability.shops)
              .toggleEdition(MugEdition.seasonal)
              .toggleEdition(MugEdition.limited),
        ),
        ['gamma'],
      );
    });

    test('toggles flip and flip back', () {
      final on = const MissingFilters().toggleWishlist();
      expect(on.wishlistOnly, isTrue);
      expect(on.toggleWishlist().wishlistOnly, isFalse);
      // The other groups are kept.
      final mixed = const MissingFilters(
        availability: Availability.retired,
        editions: {MugEdition.limited},
      ).toggleWishlist();
      expect(mixed.availability, Availability.retired);
      expect(mixed.editions, {MugEdition.limited});
    });
  });
}
