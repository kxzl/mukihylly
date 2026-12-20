import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/models/sponsors.dart';

List<int> doc(Object? sponsors, {Object? schema = 1, String? updated}) =>
    utf8.encode(
      jsonEncode({
        'schema': schema,
        'updated': ?updated,
        'sponsors': sponsors,
        'extra': 1,
      }),
    );

void main() {
  test('reads names and the date, and ignores unknown fields', () {
    final s = Sponsors.parse(
      doc([
        {'name': 'Anna Berg', 'login': 'anna'},
        {'name': 'Bob'},
      ], updated: '2026-12-20'),
    );
    expect(s.names, ['Anna Berg', 'Bob']);
    expect(s.updated, '2026-12-20');
    expect(s.isEmpty, isFalse);
  });

  test('an empty list is a valid, empty result', () {
    final s = Sponsors.parse(doc([]));
    expect(s.isEmpty, isTrue);
    expect(s.updated, isNull);
    expect(Sponsors.none.isEmpty, isTrue);
  });

  test('skips bad entries, repeats and blank names', () {
    final s = Sponsors.parse(
      doc([
        {'name': '  Anna \n Berg  '},
        {'name': 'anna berg'},
        {'name': ''},
        {'name': 5},
        {'login': 'x'},
        'Bob',
        {'name': 'Zed\u202e'},
      ]),
    );
    expect(s.names, ['Anna Berg', 'Zed']);
  });

  test('cuts a long name and caps the list', () {
    final long = Sponsors.parse(
      doc([
        {'name': 'x' * 200},
      ]),
    );
    expect(long.names.single.length, Sponsors.maxNameLength);
    final many = Sponsors.parse(
      doc([
        for (var i = 0; i < Sponsors.maxNames + 50; i++) {'name': 'n$i'},
      ]),
    );
    expect(many.names.length, Sponsors.maxNames);
  });

  test('refuses another schema and anything that is not a list', () {
    expect(() => Sponsors.parse(doc([], schema: 2)), throwsFormatException);
    expect(() => Sponsors.parse(doc('x')), throwsFormatException);
    expect(() => Sponsors.parse(utf8.encode('[1]')), throwsFormatException);
    expect(() => Sponsors.parse(utf8.encode('<html>')), throwsFormatException);
  });

  test('the manifest may name a sponsors file; a bad entry reads as none', () {
    final hash = 'cd' * 32;
    Map<String, dynamic> manifest(Object? entry) => {
      'schema': 1,
      'version': 3,
      'files': {
        'catalog': {'url': 'catalog.v3.json', 'sha256': hash},
        'sponsors': ?entry,
      },
    };
    final good = Manifest.fromJson(
      manifest({'url': 'sponsors.json', 'sha256': hash, 'bytes': 40}),
    );
    expect(good.sponsors!.url, 'sponsors.json');
    expect(good.toJson()['files']['sponsors']['sha256'], hash);
    expect(Manifest.fromJson(manifest(null)).sponsors, isNull);
    expect(Manifest.fromJson(manifest({'url': 'x'})).sponsors, isNull);
    expect(Manifest.fromJson(manifest('x')).sponsors, isNull);
  });
}
