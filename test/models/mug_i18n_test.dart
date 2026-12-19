import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/mug.dart';

Mug _mug(Map<String, dynamic> extra) =>
    Mug.fromJson({'id': 'a', 'name': 'Lantern', ...extra});

void main() {
  tearDown(() => L10n.setLanguage('en'));

  test('reads the translated fields of every offered language', () {
    final mug = _mug({
      'name_nb': 'Lykt',
      'name_fi': 'Lyhty',
      'series': 'Winter mugs',
      'series_nb': 'Vinterkrus',
      'description': 'A lamp.',
      'description_nb': 'En lampe.',
    });

    expect(mug.names, {'nb': 'Lykt', 'fi': 'Lyhty'});
    expect(mug.seriesNames, {'nb': 'Vinterkrus'});
    expect(mug.descriptions, {'nb': 'En lampe.'});
    expect(mug.description, 'A lamp.');
  });

  test('the name, series and description follow the language in use', () {
    final mug = _mug({
      'name_nb': 'Lykt',
      'series': 'Winter mugs',
      'series_nb': 'Vinterkrus',
      'description': 'A lamp.',
      'description_nb': 'En lampe.',
    });

    expect(mug.localName, 'Lantern');
    expect(mug.localSeries, 'Winter mugs');
    expect(mug.localDescription, 'A lamp.');

    L10n.setLanguage('nb');
    expect(mug.localName, 'Lykt');
    expect(mug.localSeries, 'Vinterkrus');
    expect(mug.localDescription, 'En lampe.');
    // The English series stays the key.
    expect(mug.series, 'Winter mugs');

    L10n.setLanguage('en');
    expect(mug.localName, 'Lantern');
  });

  test('a missing or empty translation falls back to English', () {
    final mug = _mug({'name_nb': '  ', 'name_sv': 7, 'series': 'Winter mugs'});
    L10n.setLanguage('nb');

    expect(mug.names, isEmpty);
    expect(mug.localName, 'Lantern');
    expect(mug.localSeries, 'Winter mugs');
    expect(mug.localDescription, isNull);
    L10n.setLanguage('sv');
    expect(mug.localName, 'Lantern');
  });

  test(
    'a mug with no series and no description shows none in any language',
    () {
      final mug = _mug({'name_nb': 'Lykt'});
      L10n.setLanguage('nb');

      expect(mug.localSeries, isNull);
      expect(mug.localDescription, isNull);
    },
  );

  test('nameContains matches the name in any language', () {
    final mug = _mug({'name_nb': 'Snølykt'});

    expect(mug.nameContains('lantern'), isTrue);
    expect(mug.nameContains('snø'), isTrue);
    expect(mug.nameContains('zzz'), isFalse);
  });

  test('round-trips the translations and compares them', () {
    final json = {
      'id': 'a',
      'name': 'Lantern',
      'edition': 'regular',
      'series': 'Winter mugs',
      'description': 'A lamp.',
      'name_nb': 'Lykt',
      'series_nb': 'Vinterkrus',
      'description_nb': 'En lampe.',
    };
    final mug = Mug.fromJson(json);

    expect(mug.toJson(), json);
    expect(Mug.fromJson(jsonDecode(jsonEncode(mug.toJson()))), mug);
    expect(Mug.fromJson(json).hashCode, mug.hashCode);
    expect(mug == _mug({'series': 'Winter mugs', 'name_nb': 'Annet'}), isFalse);
  });

  test('a mug with no translations writes no extra fields', () {
    expect(_mug({}).toJson().keys, ['id', 'name', 'edition']);
  });

  for (final code in L10n.supported.where((c) => c != 'en')) {
    test('the $code side file covers the catalog format', () {
      final data = jsonDecode(
        File('tools/catalog/i18n/$code.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final mugs = (data['mugs'] as Map).cast<String, Map<String, dynamic>>();

      expect(data['language'], code);
      expect(mugs, isNotEmpty);
      for (final MapEntry(:key, :value) in mugs.entries) {
        expect(
          {
            'official',
            'translated',
            'unchanged',
            'verified',
            'verified-medium',
          },
          contains(value['source']),
          reason: key,
        );
        expect(value['en'], isA<String>(), reason: key);
        if (value['source'] == 'unchanged') {
          expect(value['name'], isNull, reason: key);
        } else {
          expect(value['name'], isNot(value['en']), reason: key);
          expect((value['name'] as String).trim(), isNotEmpty, reason: key);
        }
      }
      expect(data['series'], isNotEmpty);
    });
  }
}
