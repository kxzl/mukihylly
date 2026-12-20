import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/eur_rates.dart';
import 'package:mukihylly/models/mug.dart';

Catalog _parse(String source) =>
    Catalog.fromJson(jsonDecode(source) as Map<String, dynamic>);

void main() {
  test('parses all 12 mugs of the bundled sample', () {
    final catalog = _parse(
      File('assets/catalog/sample.json').readAsStringSync(),
    );

    expect(catalog.schema, 1);
    expect(catalog.version, 1);
    expect(catalog.updated, '2026-12-02');
    expect(catalog.mugs, hasLength(12));
  });

  test('round-trips every field', () {
    const json = {
      'schema': 2,
      'version': 3,
      'updated': '2026-12-02',
      'mugs': [
        {'id': 'a', 'name': 'A', 'edition': 'limited', 'year': 2000},
      ],
    };

    expect(Catalog.fromJson(json).toJson(), json);
  });

  test('reads eur_rates when the catalog has them', () {
    final catalog = _parse(
      '{"version": 1, "mugs": [], "eur_rates": '
      '{"NOK": 11.48, "SEK": 11.05, "updated": "2026-12-20"}}',
    );

    expect(catalog.eurRates?.of('NOK'), 11.48);
    expect(catalog.eurRates?.of('SEK'), 11.05);
    expect(catalog.eurRates?.updated, '2026-12-20');
    expect(catalog.toJson()['eur_rates'], {
      'NOK': 11.48,
      'SEK': 11.05,
      'updated': '2026-12-20',
    });
  });

  test('a catalog without eur_rates has none, and the sample still parses', () {
    expect(_parse('{"version": 1, "mugs": []}').eurRates, isNull);
    expect(
      _parse(File('assets/catalog/sample.json').readAsStringSync()).eurRates,
      isNull,
    );
    expect(
      _parse('{"version": 1, "mugs": []}').toJson().containsKey('eur_rates'),
      isFalse,
    );
  });

  test('a bad eur_rates never rejects the catalog', () {
    expect(
      _parse('{"version": 1, "mugs": [], "eur_rates": 5}').eurRates,
      isNull,
    );
    final catalog = _parse(
      '{"version": 1, "mugs": [], "eur_rates": {"NOK": 0, "SEK": 500}}',
    );
    expect(catalog.eurRates?.of('NOK'), EurRates.builtIn.of('NOK'));
    expect(catalog.eurRates?.of('SEK'), EurRates.builtIn.of('SEK'));
  });

  test('leaves a missing updated out of toJson', () {
    final catalog = _parse('{"version": 1, "mugs": []}');

    expect(catalog.updated, isNull);
    expect(catalog.toJson().containsKey('updated'), isFalse);
  });

  test('ignores unknown extra fields', () {
    final catalog = _parse(
      '{"version": 1, "extra": 1, "mugs": [{"id": "a", "name": "A", "x": 2}]}',
    );

    expect(catalog.mugs, const [Mug(id: 'a', name: 'A')]);
  });

  test('skips a bad mug and keeps the others', () {
    final catalog = _parse('''
      {
        "version": 1,
        "mugs": [
          { "id": "a", "name": "A" },
          { "name": "No id" },
          { "id": "no-name" },
          "not a mug",
          null,
          { "id": "b", "name": "B" }
        ]
      }
    ''');

    expect(catalog.mugs.map((mug) => mug.id), ['a', 'b']);
  });

  test('skips a mug with a bad id', () {
    final catalog = _parse('''
      {
        "version": 1,
        "mugs": [
          { "id": "../../etc", "name": "Path" },
          { "id": "a", "name": "A" }
        ]
      }
    ''');

    expect(catalog.mugs, const [Mug(id: 'a', name: 'A')]);
  });

  test('keeps the first of two mugs with the same id', () {
    final catalog = _parse('''
      {
        "version": 1,
        "mugs": [
          { "id": "a", "name": "First" },
          { "id": "b", "name": "B" },
          { "id": "a", "name": "Second" }
        ]
      }
    ''');

    expect(catalog.mugs, const [
      Mug(id: 'a', name: 'First'),
      Mug(id: 'b', name: 'B'),
    ]);
  });

  test('throws a clear FormatException for bad mugs lists', () {
    for (final source in [
      '{"version": 1}',
      '{"version": 1, "mugs": null}',
      '{"version": 1, "mugs": {}}',
      '{"version": 1, "mugs": "none"}',
    ]) {
      expect(
        () => _parse(source),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('mugs'),
          ),
        ),
        reason: source,
      );
    }
  });

  test('throws UnsupportedCatalogSchema for an unknown schema', () {
    for (final schema in ['0', '3', '"2"']) {
      expect(
        () => _parse('{"schema": $schema, "version": 1, "mugs": []}'),
        throwsA(isA<UnsupportedCatalogSchema>()),
        reason: 'schema $schema',
      );
    }
  });

  test('reports an unknown schema before looking at mugs', () {
    expect(
      () => _parse('{"schema": 3}'),
      throwsA(
        isA<UnsupportedCatalogSchema>().having((e) => e.schema, 'schema', 3),
      ),
    );
  });

  test('reads a missing schema as 1', () {
    expect(_parse('{"version": 1, "mugs": []}').schema, 1);
  });

  test('reads schema 2 and ignores its extra fields', () {
    final catalog = _parse('''
      {
        "schema": 2,
        "version": 5,
        "series": [{ "id": "vd", "name": "Valley Days" }],
        "replaced": { "old": "a" },
        "mugs": [
          {
            "id": "a",
            "name": "A",
            "introduced": 1998,
            "year": 1998,
            "series_id": "vd",
            "series": "Valley Days"
          }
        ]
      }
    ''');

    expect(catalog.schema, 2);
    expect(catalog.mugs, const [
      Mug(id: 'a', name: 'A', year: 1998, series: 'Valley Days'),
    ]);
  });

  test('accepts a high version', () {
    expect(_parse('{"version": 42, "mugs": []}').version, 42);
  });

  test('reads a missing version as 0', () {
    expect(_parse('{"mugs": []}').version, 0);
  });

  test('has a mugs list that cannot be changed', () {
    final catalog = _parse('{"version": 1, "mugs": []}');

    expect(
      () => catalog.mugs.add(const Mug(id: 'a', name: 'A')),
      throwsUnsupportedError,
    );
  });
}
