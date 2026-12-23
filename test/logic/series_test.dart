import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mask_rings.dart';
import 'package:mukihylly/logic/series.dart';
import 'package:mukihylly/logic/word_breaks.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';

import '../helpers/series_catalog.dart';

void main() {
  tearDown(() => L10n.setLanguage('en'));

  group('mugsOfSeries', () {
    test('oldest first, a mug with no year last, no other series', () {
      final catalog = Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'none', 'name': 'A', 'series': 'S'},
          {'id': 'new', 'name': 'B', 'year': 2010, 'series': 'S'},
          {'id': 'z', 'name': 'Z', 'year': 1999, 'series': 'S'},
          {'id': 'a', 'name': 'C', 'year': 1999, 'series': 'S'},
          {'id': 'other', 'name': 'D', 'year': 1980, 'series': 'T'},
        ],
      });
      expect(mugsOfSeries(catalog, 'S').map((m) => m.id), [
        'a',
        'z',
        'new',
        'none',
      ]);
      expect(mugsOfSeries(catalog, 'Nope'), isEmpty);
    });
  });

  group('a series of letters or names', () {
    // Years run against the letters, so year order and name order differ.
    Catalog letters(List<String> names) => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final (i, name) in names.indexed)
          {'id': 'l$i', 'name': name, 'year': 2030 - i, 'series': 'S'},
      ],
    });
    List<String> order(List<String> names) => [
      for (final mug in mugsOfSeries(letters(names), 'S')) mug.name,
    ];

    const mixed = [
      'Letter J',
      'letter b',
      'Letter Ö 0.4 L',
      'Letter I 0.4 L',
      'Letter Ä 0.4 L',
      'Letter Å',
      'Letter Z',
      'Letter Ø',
      'Letter Æ',
      'Letter A',
    ];

    test('A to Z as each language orders its letters', () {
      const nordic = ['Letter A', 'letter b', 'Letter I 0.4 L', 'Letter J'];
      final expected = {
        'en': [
          'Letter A',
          'Letter Ä 0.4 L',
          'Letter Å',
          'Letter Æ',
          'letter b',
          'Letter I 0.4 L',
          'Letter J',
          'Letter Ö 0.4 L',
          'Letter Ø',
          'Letter Z',
        ],
        'sv': [
          ...nordic,
          'Letter Z',
          'Letter Å',
          'Letter Ä 0.4 L',
          'Letter Æ',
          'Letter Ö 0.4 L',
          'Letter Ø',
        ],
        'nb': [
          ...nordic,
          'Letter Z',
          'Letter Ä 0.4 L',
          'Letter Æ',
          'Letter Ö 0.4 L',
          'Letter Ø',
          'Letter Å',
        ],
      };
      expected['fi'] = expected['sv']!;
      for (final MapEntry(key: code, value: names) in expected.entries) {
        L10n.setLanguage(code);
        expect(order(mixed), names, reason: code);
      }
    });

    test('the size at the end does not move a letter', () {
      expect(
        order([
          'Letter Ab',
          'Letter A 1 L',
          'Letter B',
          'Letter A 0,4 l',
          'Letter A',
          'Letter A 30 cl',
        ]),
        [
          'Letter A',
          'Letter A 30 cl',
          'Letter A 0,4 l',
          'Letter A 1 L',
          'Letter Ab',
          'Letter B',
        ],
      );
    });

    test('sorts by the name shown in the language in use', () {
      final catalog = Catalog.fromJson({
        'version': 1,
        'mugs': [
          for (final (i, (en, nb)) in const [
            ('Letter Cat', 'Letter Pus'),
            ('Letter D', 'Letter D'),
            ('Letter Eel', 'Letter Ål'),
            ('Letter F', 'Letter F'),
            ('Letter Z', 'Letter Z'),
          ].indexed)
            {'id': 'm$i', 'name': en, 'name_nb': nb, 'series': 'S'},
        ],
      });
      L10n.setLanguage('nb');
      expect(mugsOfSeries(catalog, 'S').map((m) => m.localName), [
        'Letter D',
        'Letter F',
        'Letter Pus',
        'Letter Z',
        'Letter Ål',
      ]);
    });

    test('from 5 mugs and 80 % with one first word, else by year', () {
      const five = ['Cup E', 'Cup D', 'Cup C', 'Cup B', 'Cup A'];
      // Year order is the order listed backwards: A first. Name order puts
      // "Alone" before every "Cup".
      expect(order([...five.take(4), 'Alone']).first, 'Alone');
      expect(order([...five.take(3), 'Alone']), [
        'Alone',
        'Cup C',
        'Cup D',
        'Cup E',
      ], reason: 'fewer than 5 with the word: year order');
      expect(order(['Alone', ...five]).take(2), ['Alone', 'Cup A']);
      expect(order([...five, 'Alone']).first, 'Alone');
      expect(order([...five, 'Bell', 'Alone']), [
        'Alone',
        'Bell',
        ...five.reversed,
      ], reason: '5 of 7 is under 80 %: year order');
    });
  });

  test('the Overview, My mugs and Missing have the same letter order', () {
    final mugs = [
      for (final (i, letter) in const ['Ö', 'E', 'D', 'Ä', 'A'].indexed)
        Mug(id: 'm$i', name: 'Letter $letter', year: 2000 + i, series: 'S'),
    ];
    L10n.setLanguage('sv');
    const names = ['Letter A', 'Letter D', 'Letter E', 'Letter Ä', 'Letter Ö'];
    expect(
      computeOverviewStats(
        mugs: mugs,
        entries: const {},
      ).series.single.mugs.map((m) => m.mug.name),
      names,
    );
    expect(sortedMugs(mugs, SortOrder.series).map((m) => m.name), names);
    expect(
      sortedOwnedMugs(mugs, (_) => true, SortOrder.series).map((m) => m.name),
      names,
    );
  });

  group('searchSeries', () {
    test('finds a series by the start of a word, in any language', () {
      final catalog = seriesCatalog(3);
      for (final words in ['har', 'Harbour morn', 'havne', 'SATAMAN']) {
        expect(searchSeries(catalog, words)?.name, harbour, reason: words);
      }
      for (final words in ['', 'ha', 'arbour', 'harbour ferry']) {
        expect(searchSeries(catalog, words), isNull, reason: words);
      }
    });

    Catalog named(List<String> series) => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final (i, name) in series.indexed)
          {'id': 'm$i', 'name': 'Mug $i', 'series': name},
      ],
    });

    test('nothing when more than one series matches', () {
      final catalog = named(['Summer mugs', 'Winter mugs', 'Harbour']);
      expect(searchSeries(catalog, 'mug'), isNull);
      expect(searchSeries(catalog, 'mugs'), isNull);
      expect(searchSeries(catalog, 'wint mug')?.name, 'Winter mugs');
    });

    test('a whole name is that series, though another has it in its own', () {
      final catalog = named(['Harbour Nights', 'Harbour']);
      expect(searchSeries(catalog, 'harb'), isNull);
      expect(searchSeries(catalog, ' HARBOUR ')?.name, 'Harbour');
      expect(searchSeries(catalog, 'harbour nights')?.name, 'Harbour Nights');
    });

    test('says the name in the language of the app', () {
      L10n.setLanguage('fi');
      expect(searchSeries(seriesCatalog(1), 'harb')?.label, 'Sataman aamut');
    });
  });

  group('breakLongWords', () {
    String broken(String text, int most, {bool finnish = true}) =>
        breakLongWords(text, finnish: finnish, fits: (p) => p.length <= most);

    test('leaves words that fit alone', () {
      expect(broken('Köysi ja ankkuri', 8), 'Köysi ja ankkuri');
    });

    test('breaks a long word between syllables, with a hyphen', () {
      final lines = broken('Merimajakanvartijan lyhty', 9).split('\n');
      expect(lines.length, greaterThan(1));
      for (final line in lines.take(lines.length - 1)) {
        expect(line, endsWith('-'));
        expect(line.length, lessThanOrEqualTo(9));
      }
      expect(lines.join().replaceAll('-', ''), 'Merimajakanvartijan lyhty');
    });

    test('breaks at the syllable nearest the middle, where the first part '
        'fits', () {
      // Sa-ta-ma-ka-la-to-ri: the last break that fits is before "ri".
      expect(broken('Satamakalatori', 12), 'Satama-\nkalatori');
      // Ven-la-mok: both breaks are one letter from the middle.
      expect(broken('Venlamok', 6), 'Ven-\nlamok');
      // The nearest break leaves a rest too long: broken again.
      expect(broken('Satamakalatori', 6), 'Sata-\nmaka-\nlatori');
    });

    test('every break in Finnish starts with one consonant and a vowel', () {
      const word = 'Lauantaikalamarkkinat';
      for (final at in wordBreaks(word, finnish: true)) {
        expect(word.substring(at), matches(RegExp('^[^aeiouyäö][aeiouyäö]')));
      }
    });

    test('a word with nowhere to break stays whole', () {
      expect(broken('Brrrrrrrrrrr', 4), 'Brrrrrrrrrrr');
    });

    String joined(String text, int most, List<String> joints) =>
        breakLongWords(text, joints: joints, fits: (p) => p.length <= most);

    test('a joint from the catalog comes before the syllables', () {
      expect(
        joined('Satamakalatori', 12, ['Satama|kalatori']),
        'Satama-\nkalatori',
      );
      expect(
        joined('Satamakalatori', 12, ['Satamakala|tori']),
        'Satamakala-\ntori',
      );
    });

    test('the first entry whose first part fits wins, in the rest too', () {
      const joints = ['Satama|kalatori', 'Satamakala|tori'];
      // The rest is still too long: the second entry breaks it.
      expect(joined('Satamakalatori', 7, joints), 'Satama-\nkala-\ntori');
      // One entry with two joints does the same.
      expect(
        joined('Satamakalatori', 7, ['Satama|kala|tori']),
        'Satama-\nkala-\ntori',
      );
    });

    test('no joint fits: the rule of the syllables', () {
      expect(
        joined('Satamakalatori', 6, ['Satamakala|tori']),
        'Sata-\nmaka-\nlatori',
      );
    });

    test('a joint is for the whole word only, punctuation aside', () {
      expect(
        joined('Satamakalatorit', 12, ['Satama|kalatori']),
        joined('Satamakalatorit', 12, const []),
      );
      expect(
        joined('(Satamakalatori) x', 12, ['Satama|kalatori']),
        '(Satama-\nkalatori) x',
      );
      expect(
        joined('Satamakalatori-juhla', 12, ['Satama|kalatori']),
        'Satama-\nkalatori-juhla',
      );
    });
  });

  group('maskRings', () {
    Uint8List picture(bool Function(int x, int y) on) {
      final rgba = Uint8List(32 * 32 * 4);
      for (var y = 0; y < 32; y++) {
        for (var x = 0; x < 32; x++) {
          if (on(x, y)) rgba[(y * 32 + x) * 4 + 3] = 255;
        }
      }
      return rgba;
    }

    bool box(int x, int y, int from, int to) =>
        x >= from && x < to && y >= from && y < to;

    test('an outline and its hole, and only the outline as outer ring', () {
      final rings = maskRings(
        picture((x, y) => box(x, y, 4, 28) && !box(x, y, 10, 22)),
        32,
        32,
      );
      expect(rings, hasLength(2));
      final outer = outerRings(rings).single;
      final left = outer
          .map((Offset p) => p.dx)
          .reduce((a, b) => a < b ? a : b);
      final right = outer
          .map((Offset p) => p.dx)
          .reduce((a, b) => a > b ? a : b);
      expect(left, closeTo(4 / 32, 0.01));
      expect(right, closeTo(28 / 32, 0.01));
    });

    test('nothing for a plain photo or an empty picture', () {
      expect(maskRings(picture((_, _) => true), 32, 32), isEmpty);
      expect(maskRings(picture((_, _) => false), 32, 32), isEmpty);
      expect(outerRings(const []), isEmpty);
    });
  });
}
