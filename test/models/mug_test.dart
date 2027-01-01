import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/mug.dart';

const _fullJson = '''
{
  "id": "vd-1998-lantern",
  "name": "Lantern Valley",
  "year": 1998,
  "retired": 2001,
  "shop": "sold_out",
  "edition": "seasonal",
  "series": "Valley Days",
  "image": "vd-1998-lantern.webp",
  "source_url": "https://example.org/mugs/vd-1998-lantern",
  "value_hint": { "low": 20, "high": 40.5, "currency": "EUR" }
}
''';

Map<String, dynamic> _decode(String source) =>
    jsonDecode(source) as Map<String, dynamic>;

Mug _mug(Map<String, dynamic> extra) =>
    Mug.fromJson({'id': 'a', 'name': 'A', ...extra});

void main() {
  test('reads a full mug', () {
    final mug = Mug.fromJson(_decode(_fullJson));

    expect(mug.id, 'vd-1998-lantern');
    expect(mug.name, 'Lantern Valley');
    expect(mug.year, 1998);
    expect(mug.retired, 2001);
    expect(mug.edition, MugEdition.seasonal);
    expect(mug.series, 'Valley Days');
    expect(mug.image, 'vd-1998-lantern.webp');
    expect(mug.sourceUrl, 'https://example.org/mugs/vd-1998-lantern');
    expect(
      mug.valueHint,
      const ValueHint(low: 20, high: 40.5, currency: 'EUR'),
    );
    expect(mug.inShops, isFalse);
    expect(mug.isSeasonalOrLimited, isTrue);
  });

  test('round-trips every field', () {
    final json = _decode(_fullJson);
    final mug = Mug.fromJson(json);

    expect(mug.toJson(), json);
    expect(Mug.fromJson(_decode(jsonEncode(mug.toJson()))), mug);
  });

  test('reads a mug with only id and name and writes no null fields', () {
    final mug = _mug({});

    expect(mug.year, isNull);
    expect(mug.retired, isNull);
    expect(mug.shop, isNull);
    expect(mug.edition, MugEdition.regular);
    expect(mug.series, isNull);
    expect(mug.image, isNull);
    expect(mug.sourceUrl, isNull);
    expect(mug.valueHint, isNull);
    expect(mug.inShops, isFalse);
    expect(mug.isSeasonalOrLimited, isFalse);
    expect(mug.toJson(), {'id': 'a', 'name': 'A', 'edition': 'regular'});
    expect(Mug.fromJson(mug.toJson()), mug);
  });

  test('ignores unknown extra fields', () {
    final mug = _mug({
      'volume_dl': 3,
      'extra': {'nested': true},
    });

    expect(mug, const Mug(id: 'a', name: 'A'));
  });

  test('reads edition values, and an unknown one as regular', () {
    expect(_mug({'edition': 'limited'}).edition, MugEdition.limited);
    expect(_mug({'edition': 'limited'}).isSeasonalOrLimited, isTrue);
    expect(_mug({'edition': 'golden'}).edition, MugEdition.regular);
    expect(_mug({'edition': 7}).edition, MugEdition.regular);
  });

  test('ignores a bad value_hint', () {
    final bad = <Object>[
      'about 30',
      <String, dynamic>{},
      {'low': 20, 'currency': 'EUR'},
      {'low': '20', 'high': 40, 'currency': 'EUR'},
      {'low': 20, 'high': 40},
      {'low': 20, 'high': 40, 'currency': ''},
    ];
    for (final hint in bad) {
      expect(
        _mug({'value_hint': hint}).valueHint,
        isNull,
        reason: 'value_hint: $hint',
      );
    }
  });

  test('ignores a value_hint that is not finite', () {
    for (final hint in [
      '{"low": 20, "high": 1e400, "currency": "EUR"}',
      '{"low": -1e400, "high": 40, "currency": "EUR"}',
    ]) {
      final mug = _mug({'value_hint': _decode(hint)});

      expect(mug.valueHint, isNull, reason: hint);
      expect(() => jsonEncode(mug.toJson()), returnsNormally, reason: hint);
    }
  });

  test('throws for an id that is not safe as a file name', () {
    for (final id in ['../a', 'a/b', 'a.png', 'A', 'a b', 'a_b', 'a\n', 'ä']) {
      expect(() => _mug({'id': id}), throwsFormatException, reason: 'id: $id');
    }
  });

  test('reads size_l as a number over 0, and writes it back', () {
    for (final size in <num>[0.3, 0.012, 1]) {
      final mug = _mug({'size_l': size});
      expect(mug.sizeL, size);
      expect(mug.toJson()['size_l'], size);
      expect(Mug.fromJson(mug.toJson()), mug);
    }
    expect(_mug({'size_l': 0.3}), isNot(_mug({'size_l': 0.4})));
    expect(_mug({'size_l': 0.3}), isNot(_mug({})));
  });

  test('reads a wrong or missing size_l as none', () {
    for (final size in [
      null,
      0,
      -0.3,
      '0.3',
      true,
      double.nan,
      double.infinity,
    ]) {
      final mug = _mug({'size_l': size});
      expect(mug.sizeL, isNull, reason: '$size');
      expect(mug.toJson(), isNot(contains('size_l')));
    }
    expect(_mug({}).sizeL, isNull);
  });

  test('reads an optional field of the wrong type as missing', () {
    final mug = _mug({'year': '1998', 'series': 5});

    expect(mug.year, isNull);
    expect(mug.series, isNull);
  });

  test('throws when id or name is missing', () {
    for (final json in <Map<String, dynamic>>[
      {'name': 'A'},
      {'id': 'a'},
      {'id': '', 'name': 'A'},
      {'id': 'a', 'name': 3},
    ]) {
      expect(() => Mug.fromJson(json), throwsFormatException, reason: '$json');
    }
  });

  test('has value equality over every field', () {
    final json = _decode(_fullJson);
    final mug = Mug.fromJson(json);

    expect(Mug.fromJson(json), mug);
    expect(Mug.fromJson(json).hashCode, mug.hashCode);
    final changes = <(String, Object)>[
      ('id', 'other'),
      ('name', 'Other'),
      ('year', 1999),
      ('retired', 2002),
      ('shop', 'in_stock'),
      ('edition', 'limited'),
      ('series', 'Other'),
      ('image', 'other.webp'),
      ('source_url', 'https://example.org/other'),
      ('value_hint', {'low': 21, 'high': 40.5, 'currency': 'EUR'}),
      ('value_hint', {'low': 20, 'high': 41, 'currency': 'EUR'}),
      ('value_hint', {'low': 20, 'high': 40.5, 'currency': 'NOK'}),
    ];
    for (final (key, value) in changes) {
      expect(
        Mug.fromJson({...json, key: value}),
        isNot(mug),
        reason: 'changed $key to $value',
      );
    }
  });

  test('reads the joints of long words, and writes them back', () {
    final json = _decode(_fullJson);
    final mug = Mug.fromJson({
      ...json,
      'name_joints': ['Sail|boat', 3],
    });

    expect(mug.nameJoints, ['Sail|boat']);
    expect(Mug.fromJson(mug.toJson()), mug);
    expect(mug, isNot(Mug.fromJson(json)));
    expect(
      Mug.fromJson({...json, 'name_joints': 'Sail|boat'}),
      Mug.fromJson(json),
    );
    expect(Mug.fromJson(json).toJson(), isNot(contains('name_joints')));
  });

  test('is const-constructible', () {
    const a = Mug(
      id: 'a',
      name: 'A',
      valueHint: ValueHint(low: 1, high: 2, currency: 'EUR'),
    );
    const b = Mug(
      id: 'a',
      name: 'A',
      valueHint: ValueHint(low: 1, high: 2, currency: 'EUR'),
    );

    expect(identical(a, b), isTrue);
  });

  test('photo_credit is kept as it is, also empty, and optional', () {
    Mug read(Object? credit) =>
        Mug.fromJson({'id': 'a', 'name': 'A', 'photo_credit': ?credit});

    expect(read(null).photoCredit, isNull);
    expect(read(7).photoCredit, isNull);
    expect(read('').photoCredit, '');
    expect(read('<b>Test</b>').photoCredit, '<b>Test</b>');
    expect(Mug.fromJson(read('Test').toJson()), read('Test'));
    expect(read('Test'), isNot(read(null)));
  });
}
