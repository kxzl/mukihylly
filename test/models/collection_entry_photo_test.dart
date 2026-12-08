import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';

final DateTime _today = DateTime(2026, 12, 8);

CollectionEntry? _read(Object? json) =>
    CollectionEntry.tryFromJson(json, today: _today);

void main() {
  test('an old entry has no photo', () {
    final e = _read({'mark': 'owned', 'added': '2026-12-03'})!;

    expect(e.photo, isNull);
    expect(e.photoAt, isNull);
    expect(e.toJson().containsKey('photo'), isFalse);
    expect(e.toJson().containsKey('photoAt'), isFalse);
  });

  test('the photo path is written in the entry JSON and read back', () {
    final e = CollectionEntry(
      mark: Mark.owned,
      added: _today,
    ).withPhoto('photos/alpha.png', 1733650000000);

    final json = e.toJson();
    expect(json['photo'], 'photos/alpha.png');
    expect(json['photoAt'], 1733650000000);

    final back = _read(json)!;
    expect(back.photo, 'photos/alpha.png');
    expect(back.photoAt, 1733650000000);
    expect(back, e);
  });

  test('a bad photo path reads as no photo', () {
    for (final bad in [
      '../secret.png',
      '/etc/passwd',
      'photos/../../x.png',
      'photos\\a.png',
      'other/a.png',
      'photos/a.jpg',
      '',
      42,
    ]) {
      final e = _read({'mark': 'owned', 'photo': bad, 'photoAt': 5})!;
      expect(e.photo, isNull, reason: '$bad');
      expect(e.photoAt, isNull, reason: '$bad');
    }
  });

  test('the photo survives the other edits, and can be removed', () {
    final e = CollectionEntry(
      mark: Mark.owned,
      added: _today,
      value: 30,
    ).withPhoto('photos/alpha.png', 7);

    expect(e.copyWith(duplicates: 2).photo, 'photos/alpha.png');
    expect(e.copyWith(mark: Mark.wishlist).photo, 'photos/alpha.png');
    expect(e.withoutValue().photo, 'photos/alpha.png');
    expect(e.withoutNote().photo, 'photos/alpha.png');
    expect(e.withoutPhoto().photo, isNull);
    expect(e.withoutPhoto().value, 30);
  });

  test('unknown fields are still kept next to the photo', () {
    final e = _read({
      'mark': 'owned',
      'photo': 'photos/alpha.png',
      'photoAt': 1,
      'future': {'a': 1},
    })!;

    expect(e.toJson()['future'], {'a': 1});
    expect(e.toJson()['photo'], 'photos/alpha.png');
  });
}
