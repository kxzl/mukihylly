import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';

final DateTime _today = DateTime(2026, 12, 8);

CollectionEntry? _read(Object? json) =>
    CollectionEntry.tryFromJson(json, today: _today);

void main() {
  group('value and currency', () {
    test('an old entry with no currency reads as EUR', () {
      final e = _read({
        'mark': 'owned',
        'value': 35,
        'duplicates': 1,
        'added': '2026-12-03',
      })!;
      expect(e.value, 35);
      expect(e.currency, 'EUR');
      expect(e.duplicates, 1);
      expect(e.note, isNull);
    });

    test('a currency is read, and written next to the value', () {
      final e = _read({'mark': 'owned', 'value': 400, 'currency': 'NOK'})!;
      expect(e.currency, 'NOK');
      expect(e.toJson()['value'], 400);
      expect(e.toJson()['currency'], 'NOK');
    });

    test('a bad currency reads as EUR', () {
      expect(
        _read({'mark': 'owned', 'value': 4, 'currency': 7})!.currency,
        'EUR',
      );
      expect(
        _read({'mark': 'owned', 'value': 4, 'currency': ''})!.currency,
        'EUR',
      );
    });

    test('no value means no currency in the file', () {
      final e = CollectionEntry(mark: Mark.owned, added: _today);
      expect(e.toJson().containsKey('value'), isFalse);
      expect(e.toJson().containsKey('currency'), isFalse);
    });

    test('withoutValue drops the value and goes back to EUR', () {
      final e = CollectionEntry(
        mark: Mark.owned,
        added: _today,
        value: 5,
        currency: 'SEK',
        note: 'n',
      ).withoutValue();
      expect(e.value, isNull);
      expect(e.currency, 'EUR');
      expect(e.note, 'n');
    });

    test('copyWith keeps the currency unless a new one is given', () {
      final e = CollectionEntry(
        mark: Mark.owned,
        added: _today,
        value: 5,
        currency: 'SEK',
      );
      expect(e.copyWith(value: 6).currency, 'SEK');
      expect(e.copyWith(value: 6, currency: 'NOK').currency, 'NOK');
    });
  });

  group('note', () {
    test('a note is read and written', () {
      final e = _read({'mark': 'wishlist', 'note': 'two\nlines'})!;
      expect(e.note, 'two\nlines');
      expect(e.toJson()['note'], 'two\nlines');
    });

    test('a missing, blank or non-text note reads as none', () {
      expect(_read({'mark': 'owned'})!.note, isNull);
      expect(_read({'mark': 'owned', 'note': '  \n '})!.note, isNull);
      expect(_read({'mark': 'owned', 'note': 3})!.note, isNull);
      expect(_read({'mark': 'owned'})!.toJson().containsKey('note'), isFalse);
    });

    test('a very long note is cut', () {
      final long = 'x' * (CollectionEntry.maxNoteLength + 50);
      expect(
        _read({'mark': 'owned', 'note': long})!.note!.length,
        CollectionEntry.maxNoteLength,
      );
    });

    test('a note is counted as the field counts it, an emoji as one', () {
      // 950 characters, about 1100 UTF-16 units: the field accepts it all.
      final note = '${'x' * 800}${'\u{1F600}' * 150}';
      expect(CollectionEntry.clipNote(note), note);
      expect(CollectionEntry.clipNote('\u{1F600}' * 1001), '\u{1F600}' * 1000);
      expect(_read({'mark': 'owned', 'note': note})!.note, note);
    });

    test('withoutNote clears only the note', () {
      final e = CollectionEntry(
        mark: Mark.owned,
        added: _today,
        value: 5,
        note: 'n',
      ).withoutNote();
      expect(e.note, isNull);
      expect(e.value, 5);
    });
  });

  test('equality covers currency and note', () {
    final a = CollectionEntry(mark: Mark.owned, added: _today, value: 1);
    expect(a, CollectionEntry(mark: Mark.owned, added: _today, value: 1));
    expect(a == a.copyWith(currency: 'NOK'), isFalse);
    expect(a == a.copyWith(note: 'x'), isFalse);
  });

  test('unknown fields are still kept', () {
    final e = _read({'mark': 'owned', 'sticker': 'star'})!;
    expect(e.toJson()['sticker'], 'star');
  });

  test('entries with the same nested unknown fields are equal', () {
    Map<String, Object?> json() => {
      'mark': 'owned',
      'future': {
        'list': [1, 2],
        'map': {'a': 'b'},
      },
    };
    expect(_read(json()), _read(json()));
    final other = json()
      ..['future'] = {
        'list': [1, 3],
      };
    expect(_read(json()) == _read(other), isFalse);
  });
}
