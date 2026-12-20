import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/eur_rates.dart';

void main() {
  test('the built-in rates are the fixed fallback', () {
    expect(EurRates.builtIn.of('EUR'), 1);
    expect(EurRates.builtIn.of('NOK'), 11.6);
    expect(EurRates.builtIn.of('SEK'), 11.2);
    expect(EurRates.builtIn.of('USD'), isNull);
    expect(EurRates.builtIn.updated, isNull);
  });

  test('takes sane catalog rates and the date', () {
    final rates = EurRates.tryFromJson({
      'NOK': 11.48,
      'SEK': 11.05,
      'updated': '2026-12-20',
    })!;
    expect(rates.of('NOK'), 11.48);
    expect(rates.of('SEK'), 11.05);
    expect(rates.of('EUR'), 1);
    expect(rates.updated, '2026-12-20');
  });

  test('integer rates count', () {
    expect(EurRates.tryFromJson({'NOK': 12})!.of('NOK'), 12);
  });

  test('a rate outside 50 percent of the built-in one falls back', () {
    final rates = EurRates.tryFromJson({
      'NOK': 100, // far above 11.6 * 1.5
      'SEK': 3, // far below 11.2 * 0.5
    })!;
    expect(rates.of('NOK'), 11.6);
    expect(rates.of('SEK'), 11.2);
  });

  test('zero, negative, NaN, text and null rates fall back', () {
    for (final bad in [0, -11.6, double.nan, double.infinity, '11.4', null]) {
      final rates = EurRates.tryFromJson({'NOK': bad})!;
      expect(rates.of('NOK'), 11.6, reason: '$bad');
    }
  });

  test('one bad rate does not spoil the good one', () {
    final rates = EurRates.tryFromJson({'NOK': 11.4, 'SEK': -1})!;
    expect(rates.of('NOK'), 11.4);
    expect(rates.of('SEK'), 11.2);
  });

  test('EUR cannot be changed and unknown codes are dropped', () {
    final rates = EurRates.tryFromJson({'EUR': 2, 'USD': 1.1})!;
    expect(rates.of('EUR'), 1);
    expect(rates.of('USD'), isNull);
  });

  test('anything but an object is no rates', () {
    expect(EurRates.tryFromJson(null), isNull);
    expect(EurRates.tryFromJson('NOK'), isNull);
    expect(EurRates.tryFromJson([11.5]), isNull);
  });

  test('toJson gives back what was accepted', () {
    final rates = EurRates.tryFromJson({
      'NOK': 11.48,
      'SEK': 99,
      'updated': '2026-12-20',
    })!;
    expect(rates.toJson(), {
      'NOK': 11.48,
      'SEK': 11.2,
      'updated': '2026-12-20',
    });
    expect(EurRates.tryFromJson(rates.toJson()), rates);
  });
}
