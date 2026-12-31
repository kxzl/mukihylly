import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/l10n/strings_fi.dart';
import 'package:mukihylly/l10n/strings_nb.dart';
import 'package:mukihylly/l10n/strings_sv.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';

/// The keys of the texts in `lib/strings.dart`: the first argument of `_t(` or
/// `_f(`.
Set<String> englishKeys() {
  final source = File('lib/strings.dart').readAsStringSync();
  return {
    for (final m in RegExp(r"_[tf]\(\s*'(\w+)'").allMatches(source)) m[1]!,
  };
}

void main() {
  tearDown(() => L10n.setLanguage('en'));

  test('the scan finds the English keys', () {
    final keys = englishKeys();

    expect(keys, containsAll(['appName', 'back', 'groupLanguage', 'undo']));
    expect(keys.length, greaterThan(100));
  });

  group('every translation table', () {
    final tables = {'nb': stringsNb, 'fi': stringsFi, 'sv': stringsSv};

    test('is the table L10n uses for its language', () {
      expect(L10n.tables.keys.toSet(), tables.keys.toSet());
      for (final entry in tables.entries) {
        expect(L10n.tables[entry.key], same(entry.value), reason: entry.key);
      }
    });

    test('only has keys that exist in English', () {
      final english = englishKeys();
      for (final entry in tables.entries) {
        final unknown = entry.value.keys.where((k) => !english.contains(k));
        expect(unknown, isEmpty, reason: '${entry.key} has unknown keys');
      }
    });

    test('has no empty text', () {
      for (final entry in tables.entries) {
        final empty = [
          for (final t in entry.value.entries)
            if (t.value.trim().isEmpty) t.key,
        ];
        expect(empty, isEmpty, reason: entry.key);
      }
    });
  });

  test('the currency note names no currency for the catalog values', () {
    const notes = {
      'en': 'Values in another currency are converted roughly.',
      'nb': 'Verdier i en annen valuta regnes grovt om.',
      'fi': 'Muussa valuutassa olevat arvot muunnetaan suuntaa antavasti.',
      'sv': 'Värden i en annan valuta räknas om ungefärligt.',
    };
    for (final entry in notes.entries) {
      L10n.setLanguage(entry.key);
      expect(Strings.currencyNote, entry.value, reason: entry.key);
    }
  });

  group('Strings.fileSize', () {
    const sizes = {
      'en': ['1 KB', '999 KB', '1.0 MB', '12.3 MB'],
      'nb': ['1 kB', '999 kB', '1,0 MB', '12,3 MB'],
      'fi': ['1 kt', '999 kt', '1,0 Mt', '12,3 Mt'],
      'sv': ['1 kB', '999 kB', '1,0 MB', '12,3 MB'],
    };
    for (final entry in sizes.entries) {
      test('is written as ${entry.key} writes it', () {
        L10n.setLanguage(entry.key);
        final [one, most, mega, more] = entry.value;

        expect(Strings.fileSize(1000), one);
        expect(Strings.fileSize(999000), most);
        // Rounded up it would be 1000 kilobytes: that is one megabyte.
        expect(Strings.fileSize(999001), mega);
        expect(Strings.fileSize(999999), mega);
        expect(Strings.fileSize(1000000), mega);
        expect(Strings.fileSize(12300000), more);
      });
    }
  });

  group('L10n.text', () {
    test('is English until a language is set', () {
      expect(L10n.language, 'en');
      expect(Strings.back, 'Back');
    });

    test('gives the text of the current language', () {
      L10n.setLanguage('nb');
      expect(Strings.back, 'Tilbake');
      L10n.setLanguage('fi');
      expect(Strings.back, 'Takaisin');
      L10n.setLanguage('sv');
      expect(Strings.back, 'Tillbaka');
      L10n.setLanguage('en');
      expect(Strings.back, 'Back');
    });

    test('falls back to English for a key a table does not have', () {
      L10n.setLanguage('nb');

      expect(L10n.text('notInAnyTable', 'English text'), 'English text');
      // The easter-egg quotes have no draft yet.
      expect(Strings.allOwnedQuotes, isNotEmpty);
    });

    test('falls back to English for an empty translation', () {
      L10n.setLanguage('nb');

      expect(L10n.text('back', 'Back'), 'Tilbake');
      expect(L10n.text('', 'Back'), 'Back');
    });

    test('translates the value hint and the currency state in nb', () {
      L10n.setLanguage('nb');

      expect(Strings.worthHint('NOK'), 'Per krus, i NOK');
      expect(Strings.worthHint('NOK'), isNot(startsWith('For one')));
      expect(Strings.currencyState('SEK'), 'Verdier vises i SEK');
    });

    test('an unknown language code means English', () {
      L10n.setLanguage('nb');
      L10n.setLanguage('xx');

      expect(L10n.language, 'en');
      expect(Strings.back, 'Back');
      expect(L10n.locale.languageCode, 'en');
    });

    test('translates the counts, the edition and the date', () {
      final day = DateTime(2026, 11, 1);
      final texts = {
        'en': ['1 mug', '7 mugs', 'Regular', 'Seasonal', '1 Nov 2026'],
        'nb': ['1 krus', '7 krus', 'Vanlig', 'Sesong', '1. nov. 2026'],
        'fi': ['1 muki', '7 mukia', 'Tavallinen', 'Kausituote', '1.11.2026'],
        'sv': ['1 mugg', '7 muggar', 'Vanlig', 'Säsong', '1 nov. 2026'],
      };
      for (final MapEntry(key: code, value: want) in texts.entries) {
        L10n.setLanguage(code);
        expect(
          [
            Strings.mugCount(1),
            Strings.mugCount(7),
            Strings.edition(MugEdition.regular),
            Strings.edition(MugEdition.seasonal),
            Strings.date(day),
          ],
          want,
          reason: code,
        );
      }
    });

    test('a sentence with a count is whole in one language', () {
      L10n.setLanguage('nb');

      expect(
        Strings.importFileHas(3, 0, 1),
        'I kopien: 3 krus, 0 på ønskelisten, 1 bilde.',
      );
      expect(Strings.retiredIn(2019), 'Utgått 2019');
      expect(Strings.seriesCount(6, 12), 'Du har 6 av 12');
    });

    test('keeps the function texts working in every language', () {
      for (final code in L10n.supported) {
        L10n.setLanguage(code);
        expect(Strings.mugCount(2), isNotEmpty, reason: code);
        expect(Strings.retiredIn(2020), contains('2020'), reason: code);
        expect(Strings.date(DateTime(2026, 12, 8)), contains('2026'));
      }
    });

    test('writes the size of a mug', () {
      final texts = {
        'en': ['Size', '0.3 l', '0.26 l', '1 l', '0.1 l', '12 ml'],
        'nb': ['Størrelse', '0,3 l', '0,26 l', '1 l', '0,1 l', '12 ml'],
        'fi': ['Koko', '0,3 l', '0,26 l', '1 l', '0,1 l', '12 ml'],
        'sv': ['Storlek', '0,3 l', '0,26 l', '1 l', '0,1 l', '12 ml'],
      };
      for (final MapEntry(key: code, value: want) in texts.entries) {
        L10n.setLanguage(code);
        expect(
          [
            Strings.detailSize,
            for (final size in [0.3, 0.26, 1, 0.1, 0.012])
              Strings.mugSize(size),
          ],
          want,
          reason: code,
        );
      }
    });

    test('the Scenery plate texts are whole in every language', () {
      final seen = <String>{};
      for (final code in L10n.supported) {
        L10n.setLanguage(code);
        final lines = [
          Strings.sceneryPlateRandomTitle,
          Strings.sceneryLockedMugs(5, 10),
          Strings.sceneryLockedDays(14),
          Strings.sceneryLockedDays(1),
        ];
        expect(lines[1], allOf(contains('5'), contains('10')), reason: code);
        expect(lines[2], contains('14'), reason: code);
        expect(lines[3], isNot(contains('{')), reason: code);
        expect(lines.any((l) => l.contains('{')), isFalse, reason: code);
        seen.add(lines.join('|'));
      }
      // English and each translation read differently.
      expect(seen.length, L10n.supported.length);
    });
  });

  test('Norwegian says "dette" on the two mark buttons', () {
    addTearDown(() => L10n.setLanguage('en'));
    L10n.setLanguage('nb');
    expect(Strings.iHaveIt, 'Jeg har dette');
    expect(Strings.iWantIt, 'Jeg ønsker meg dette');
    expect(Strings.iHaveItFor('Kopp'), 'Jeg har dette, Kopp');
    expect(Strings.iWantItFor('Kopp'), 'Jeg ønsker meg dette, Kopp');
  });
}
