import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/eur_rates.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

final _day = DateTime(2026, 12, 1);

Mug _mug(String id, {String? series, ValueHint? hint}) =>
    Mug(id: id, name: id, series: series, valueHint: hint);

CollectionEntry _own({num? value, int duplicates = 0}) => CollectionEntry(
  mark: Mark.owned,
  added: _day,
  value: value,
  duplicates: duplicates,
);

CollectionEntry _wish() => CollectionEntry(mark: Mark.wishlist, added: _day);

const _hint = ValueHint(low: 20, high: 40, currency: 'EUR');

void main() {
  final mugs = [
    _mug('a1', series: 'Alpha', hint: _hint),
    _mug('a2', series: 'Alpha'),
    _mug('b1', series: 'beta'),
    _mug('c1'),
  ];

  test('empty collection', () {
    final s = computeOverviewStats(mugs: mugs, entries: const {});
    expect(s.owned, 0);
    expect(s.copies, 0);
    expect(s.wishlist, 0);
    expect(s.total, 0);
    expect(s.fromGuide, 0);
    expect(s.noValue, 0);
    expect(s.catalog, 4);
    expect(s.notOwned, 4);
    expect(s.series, const [
      SeriesProgress(name: 'Alpha', owned: 0, total: 2),
      SeriesProgress(name: 'beta', owned: 0, total: 1),
    ]);
  });

  test('empty catalog and empty collection', () {
    final s = computeOverviewStats(mugs: const [], entries: const {});
    expect(s.catalog, 0);
    expect(s.notOwned, 0);
    expect(s.series, isEmpty);
  });

  test('partial collection: counts, copies, wishlist, series', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {
        'a1': _own(duplicates: 2),
        'b1': _own(value: 10),
        'c1': _wish(),
      },
    );
    expect(s.owned, 2);
    expect(s.copies, 4);
    expect(s.wishlist, 1);
    expect(s.catalog, 4);
    // A wishlist mug is not owned.
    expect(s.notOwned, 2);
    expect(s.series, const [
      SeriesProgress(name: 'Alpha', owned: 1, total: 2),
      SeriesProgress(name: 'beta', owned: 1, total: 1),
    ]);
    expect(s.series[0].fraction, 0.5);
    expect(s.series[1].fraction, 1);
  });

  test('a series lists its mugs, oldest first, with who is owned', () {
    final list = [
      Mug(id: 'n2', name: 'Newer', year: 2000, series: 'Alpha'),
      Mug(id: 'o1', name: 'Older', year: 1990, series: 'Alpha'),
      Mug(id: 'w1', name: 'Wish', year: 1995, series: 'Alpha'),
    ];
    final s = computeOverviewStats(
      mugs: list,
      entries: {'n2': _own(), 'w1': _wish()},
    );
    expect(
      [for (final m in s.series.single.mugs) (m.id, m.owned)],
      [('o1', false), ('w1', false), ('n2', true)],
    );
    expect(s.series.single.owned, 1);
    // The colour slot is the shelf's for a mug of this series.
    expect(s.series.single.slot, MugPicture.seriesSlot(list.first));
  });

  test('all owned', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {for (final m in mugs) m.id: _own()},
    );
    expect(s.owned, 4);
    expect(s.notOwned, 0);
    expect(s.series.every((p) => p.owned == p.total), isTrue);
  });

  test('value: own value, else middle of the guide, else none', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {
        'a1': _own(duplicates: 1), // guide 30 x 2 copies
        'a2': _own(), // no value
        'b1': _own(value: 5, duplicates: 2), // own 5 x 3 copies
      },
    );
    expect(s.total, 60 + 15);
    expect(s.fromGuide, 1);
    expect(s.noValue, 1);
  });

  test('own value wins over the guide, and zero is a value', () {
    final s = computeOverviewStats(mugs: mugs, entries: {'a1': _own(value: 0)});
    expect(s.total, 0);
    expect(s.fromGuide, 0);
    expect(s.noValue, 0);
  });

  test('a hint in another currency is ignored', () {
    final s = computeOverviewStats(
      mugs: [
        _mug('x', hint: const ValueHint(low: 100, high: 200, currency: 'USD')),
      ],
      entries: {'x': _own()},
    );
    expect(s.total, 0);
    expect(s.noValue, 1);
  });

  test('a hint in NOK counts through EUR', () {
    final s = computeOverviewStats(
      mugs: [
        _mug('x', hint: const ValueHint(low: 580, high: 580, currency: 'NOK')),
      ],
      entries: {'x': _own(duplicates: 1)},
    );
    expect(s.total, closeTo(100, 1e-9));
    expect(s.fromGuide, 1);
    expect(s.noValue, 0);
  });

  test('all owned mugs without a value', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {'a2': _own(), 'b1': _own()},
    );
    expect(s.total, 0);
    expect(s.noValue, 2);
    expect(s.fromGuide, 0);
  });

  test('the total is converted to the display currency', () {
    final entries = {'a1': _own(value: 100)};
    final nok = computeOverviewStats(
      mugs: mugs,
      entries: entries,
      currency: DisplayCurrency.nok,
    );
    expect(nok.total, closeTo(1160, 1e-9));
    final sek = computeOverviewStats(
      mugs: mugs,
      entries: entries,
      currency: DisplayCurrency.sek,
    );
    expect(sek.total, closeTo(1120, 1e-9));
  });

  test('a value counts in the currency it was typed in', () {
    CollectionEntry own(num value, String currency, {int duplicates = 0}) =>
        CollectionEntry(
          mark: Mark.owned,
          added: _day,
          value: value,
          currency: currency,
          duplicates: duplicates,
        );
    final entries = {
      'a1': own(100, 'EUR'),
      'a2': own(1160, 'NOK'), // 100 EUR
      'b1': own(1120, 'SEK', duplicates: 1), // 100 EUR x 2 copies
    };
    final eur = computeOverviewStats(mugs: mugs, entries: entries);
    expect(eur.total, closeTo(400, 1e-9));
    final nok = computeOverviewStats(
      mugs: mugs,
      entries: entries,
      currency: DisplayCurrency.nok,
    );
    expect(nok.total, closeTo(4640, 1e-9));
    expect(eur.noValue, 0);
  });

  test('a value in a currency with no rate falls back to the guide', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {
        'a1': CollectionEntry(
          mark: Mark.owned,
          added: _day,
          value: 999,
          currency: 'XYZ',
        ),
      },
    );
    expect(s.total, 30);
    expect(s.fromGuide, 1);
  });

  test('a wishlist mug keeps its value but adds nothing', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {
        'a1': CollectionEntry(
          mark: Mark.wishlist,
          added: _day,
          value: 500,
          currency: 'NOK',
          duplicates: 4,
        ),
      },
    );
    expect(s.total, 0);
    expect(s.copies, 0);
    expect(s.wishlist, 1);
    expect(s.owned, 0);
    expect(s.noValue, 0);
  });

  test('rates convert to EUR', () {
    expect(toEur(116, 'NOK'), closeTo(10, 1e-9));
    expect(toEur(5, 'EUR'), 5);
    expect(toEur(5, 'XYZ'), isNull);
    expect(eurRateOf('SEK'), 11.2);
    expect(eurRateOf('usd'), isNull);
  });

  group('catalog rates', () {
    final catalogRates = EurRates.tryFromJson({'NOK': 10, 'SEK': 12})!;

    test('conversion uses them', () {
      expect(toEur(100, 'NOK', catalogRates), 10);
      expect(eurRateOf('SEK', catalogRates), 12);
      expect(eurRateOf('usd', catalogRates), isNull);
    });

    test('the Overview total converts at the catalog rates', () {
      final entries = {
        'x': _own(value: 100, duplicates: 0),
        'y': _own(value: 20),
      };
      final built = computeOverviewStats(
        mugs: mugs,
        entries: entries,
        currency: DisplayCurrency.nok,
      );
      final fresh = computeOverviewStats(
        mugs: mugs,
        entries: entries,
        currency: DisplayCurrency.nok,
        rates: catalogRates,
      );
      // Both values are EUR: 120 EUR shown in NOK.
      expect(built.total, closeTo(120 * 11.6, 1e-9));
      expect(fresh.total, closeTo(120 * 10, 1e-9));
    });

    test('a NOK value and the catalog guide use the catalog rate', () {
      final s = computeOverviewStats(
        mugs: [
          _mug(
            'g',
            hint: const ValueHint(low: 100, high: 100, currency: 'NOK'),
          ),
        ],
        entries: {'g': _own(), 'n': _own(value: 500)},
        currency: DisplayCurrency.eur,
        rates: catalogRates,
      );
      // 500 EUR (typed, EUR) + 100 NOK / 10 = 10 EUR.
      expect(s.total, closeTo(510, 1e-9));
    });

    test('the guide text converts at them', () {
      final mug = _mug('g', hint: _hint);
      expect(mugGuideText(mug, DisplayCurrency.nok), 'NOK 232 to NOK 464');
      expect(
        mugGuideText(mug, DisplayCurrency.nok, catalogRates),
        'NOK 200 to NOK 400',
      );
    });
  });

  group('value next to a typed amount', () {
    test('shows the conversion when the currencies differ', () {
      expect(
        valueWithConversion(20, 'EUR', DisplayCurrency.nok),
        '€20 (about NOK 232)',
      );
      expect(
        valueWithConversion(232, 'NOK', DisplayCurrency.eur),
        'NOK 232 (about €20)',
      );
    });

    test('uses the catalog rates when given', () {
      final rates = EurRates.tryFromJson({'NOK': 11.48})!;
      expect(
        valueWithConversion(20, 'EUR', DisplayCurrency.nok, rates),
        '€20 (about NOK 230)',
      );
    });

    test('the wording follows the language', () {
      addTearDown(() => L10n.setLanguage('en'));
      final text = {
        for (final code in L10n.supported)
          code: (() {
            L10n.setLanguage(code);
            return valueWithConversion(20, 'EUR', DisplayCurrency.nok);
          })(),
      };
      expect(text, {
        'en': '€20 (about NOK 232)',
        'nb': '20\u00a0€ (ca. 232\u00a0NOK)',
        'fi': '20\u00a0€ (n. 232\u00a0NOK)',
        'sv': '20\u00a0€ (ca 232\u00a0NOK)',
      });
    });

    test('shows nothing for the display currency or an unknown one', () {
      expect(valueWithConversion(20, 'EUR', DisplayCurrency.eur), isNull);
      expect(valueWithConversion(20, 'USD', DisplayCurrency.nok), isNull);
    });
  });

  test('ids that are not in the catalog still count', () {
    final s = computeOverviewStats(
      mugs: mugs,
      entries: {'gone': _own(value: 7, duplicates: 1), 'gone2': _wish()},
    );
    expect(s.owned, 1);
    expect(s.copies, 2);
    expect(s.wishlist, 1);
    expect(s.total, 14);
    // An owned mug outside the catalog does not shrink "not yet owned".
    expect(s.notOwned, 4);
    expect(s.series.every((p) => p.owned == 0), isTrue);
  });

  test('money text', () {
    expect(Strings.money(0, DisplayCurrency.eur), '€0');
    expect(Strings.money(1234.4, DisplayCurrency.eur), '€1,234');
    expect(Strings.money(1234567, DisplayCurrency.nok), 'NOK 1,234,567');
    expect(Strings.money(999.5, DisplayCurrency.sek), 'SEK 1,000');
  });
}
