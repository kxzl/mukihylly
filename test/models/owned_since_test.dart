import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

final DateTime _today = DateTime(2026, 12, 8);

CollectionEntry _read(Map<String, Object?> json) =>
    CollectionEntry.tryFromJson(json, today: _today)!;

void main() {
  group('OwnedSince text', () {
    test('an exact day, a year and unknown are written and read back', () {
      expect(OwnedSince.exact(DateTime(2015, 6, 2, 13)).toJson(), '2015-06-02');
      expect(const OwnedSince.inYear(2015).toJson(), '2015');
      expect(const OwnedSince.unknown().toJson(), 'unknown');
      expect(const OwnedSince.app().toJson(), isNull);

      expect(
        OwnedSince.fromJson('2015-06-02'),
        OwnedSince.exact(DateTime(2015, 6, 2)),
      );
      expect(OwnedSince.fromJson('2015'), const OwnedSince.inYear(2015));
      expect(OwnedSince.fromJson('unknown'), const OwnedSince.unknown());
    });

    test('missing and bad text reads as the day added in the app', () {
      for (final bad in [null, 5, '', '2015-02-31', '15', 'soon', '2015-6-2']) {
        expect(
          OwnedSince.fromJson(bad),
          const OwnedSince.app(),
          reason: '$bad',
        );
      }
    });

    test('sort date: unknown has none, a year is its first of January', () {
      final added = DateTime(2026, 12, 1);
      expect(const OwnedSince.app().sortDate(added), added);
      expect(
        OwnedSince.exact(DateTime(2010, 3, 4)).sortDate(added),
        DateTime(2010, 3, 4),
      );
      expect(const OwnedSince.inYear(2015).sortDate(added), DateTime(2015));
      expect(const OwnedSince.unknown().sortDate(added), isNull);
    });
  });

  group('CollectionEntry.since', () {
    test('an entry from before the field keeps its date as an app date', () {
      final e = _read({'mark': 'owned', 'added': '2026-11-20'});
      expect(e.since, const OwnedSince.app());
      expect(e.added, DateTime(2026, 11, 20));
      // Nothing new is written for it.
      expect(e.toJson().containsKey('ownedSince'), isFalse);
      expect(e.toJson()['added'], '2026-11-20');
    });

    test('each kind survives a write and a read, and added never moves', () {
      for (final since in [
        OwnedSince.exact(DateTime(2012, 5, 6)),
        const OwnedSince.inYear(1999),
        const OwnedSince.unknown(),
      ]) {
        final e = CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 3),
          since: since,
        );
        final back = _read(e.toJson());
        expect(back.since, since);
        expect(back.added, DateTime(2026, 12, 3));
        expect(back, e);
      }
    });

    test('other changes to an entry keep the owned date', () {
      final e = CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2026, 12, 3),
        value: 10,
        note: 'x',
        since: const OwnedSince.inYear(2010),
      );
      expect(e.withPhoto('photos/a.webp', 1).since, e.since);
      expect(e.withoutPhoto().since, e.since);
      expect(e.withoutValue().since, e.since);
      expect(e.withoutNote().since, e.since);
      expect(e.copyWith(duplicates: 2).since, e.since);
      expect(e.copyWith(mark: Mark.wishlist).since, e.since);
    });

    test('a bad stored value reads as an app date, not as an error', () {
      final e = _read({'mark': 'owned', 'ownedSince': 42});
      expect(e.since, const OwnedSince.app());
      expect(e.extra.containsKey('ownedSince'), isFalse);
    });
  });
}
