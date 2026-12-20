import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/easter_eggs.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

CollectionEntry owned(
  DateTime added, {
  OwnedSince since = const OwnedSince.app(),
  Mark mark = Mark.owned,
}) => CollectionEntry(mark: mark, added: added, since: since);

void main() {
  group('stampDue', () {
    test('an exact milestone above the last stamped one is due', () {
      expect(stampDue(25, 0), 25);
      expect(stampDue(50, 25), 50);
      expect(stampDue(100, 75), 100);
    });

    test('a number between milestones is not', () {
      for (final n in [0, 1, 24, 26, 49, 51, 99, 101]) {
        expect(stampDue(n, 0), isNull, reason: '$n');
      }
    });

    test('a milestone already stamped is not due again', () {
      expect(stampDue(25, 25), isNull);
      expect(stampDue(25, 50), isNull);
    });
  });

  group('findAnniversary', () {
    final today = DateTime(2026, 12, 20);
    bool all(String _) => true;

    test('an exact day in an earlier year matches', () {
      final found = findAnniversary(
        today: today,
        entries: {
          'a': owned(
            DateTime(2026, 1, 1),
            since: OwnedSince.exact(DateTime(2023, 12, 20)),
          ),
        },
        known: all,
      );
      expect(found?.mugId, 'a');
      expect(found?.years, 3);
      expect(found?.mugs, 1);
    });

    test('a mug never edited falls back to the day it was added', () {
      final found = findAnniversary(
        today: today,
        entries: {'a': owned(DateTime(2025, 12, 20))},
        known: all,
      );
      expect(found?.years, 1);
    });

    test('a year only and "I do not know" never match', () {
      final found = findAnniversary(
        today: today,
        entries: {
          'a': owned(
            DateTime(2023, 12, 20),
            since: const OwnedSince.inYear(2023),
          ),
          'b': owned(DateTime(2023, 12, 20), since: const OwnedSince.unknown()),
        },
        known: all,
      );
      expect(found, isNull);
    });

    test('the same day this year, another day and a wishlist mug do not', () {
      final found = findAnniversary(
        today: today,
        entries: {
          'today': owned(DateTime(2026, 12, 20)),
          'other': owned(DateTime(2023, 12, 19)),
          'wish': owned(DateTime(2023, 12, 20), mark: Mark.wishlist),
        },
        known: all,
      );
      expect(found, isNull);
    });

    test('a mug that is not in the catalog is never named', () {
      final found = findAnniversary(
        today: today,
        entries: {'gone': owned(DateTime(2023, 12, 20))},
        known: (_) => false,
      );
      expect(found, isNull);
    });

    test('the oldest group wins, and a shared day counts its mugs', () {
      final found = findAnniversary(
        today: today,
        entries: {
          'b': owned(DateTime(2024, 12, 20)),
          'z': owned(DateTime(2021, 12, 20)),
          'y': owned(DateTime(2021, 12, 20)),
        },
        known: all,
      );
      expect(found?.years, 5);
      expect(found?.mugs, 2);
      expect(found?.mugId, 'y');
    });

    test('29 February is remembered on 28 February in a year without it', () {
      final entries = {'leap': owned(DateTime(2020, 2, 29))};
      expect(
        findAnniversary(
          today: DateTime(2027, 2, 28),
          entries: entries,
          known: all,
        )?.years,
        7,
      );
      expect(
        findAnniversary(
          today: DateTime(2027, 3, 1),
          entries: entries,
          known: all,
        ),
        isNull,
      );
      // In a leap year it is the 29th itself.
      expect(
        findAnniversary(
          today: DateTime(2028, 2, 28),
          entries: entries,
          known: all,
        ),
        isNull,
      );
      expect(
        findAnniversary(
          today: DateTime(2028, 2, 29),
          entries: entries,
          known: all,
        )?.years,
        8,
      );
    });
  });

  group('stampedMilestone setting', () {
    test('defaults to 0, round-trips and ignores bad values', () {
      expect(const AppSettings().stampedMilestone, 0);
      final back = AppSettings.fromJson(
        const AppSettings(stampedMilestone: 50).toJson(),
      );
      expect(back.stampedMilestone, 50);
      expect(
        AppSettings.fromJson({'stampedMilestone': 'x'}).stampedMilestone,
        0,
      );
      expect(
        AppSettings.fromJson({'stampedMilestone': -3}).stampedMilestone,
        0,
      );
      expect(
        const AppSettings(stampedMilestone: 25),
        isNot(const AppSettings()),
      );
    });
  });
}
