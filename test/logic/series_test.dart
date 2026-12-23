import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mask_rings.dart';
import 'package:mukihylly/logic/series.dart';
import 'package:mukihylly/logic/word_breaks.dart';
import 'package:mukihylly/models/catalog.dart';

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
