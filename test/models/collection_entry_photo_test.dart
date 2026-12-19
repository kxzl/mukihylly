import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';

final DateTime _today = DateTime(2026, 12, 8);

CollectionEntry? _read(Object? json) =>
    CollectionEntry.tryFromJson(json, today: _today);

void main() {
  photoCutoutTests();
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

  test('a photo path this version does not know is kept, not used', () {
    // A later version may store photos in another format (photos/a.avif). An
    // older build must not drop the link when it saves the file again.
    final e = _read({
      'mark': 'owned',
      'photo': 'photos/alpha.avif',
      'photoAt': 5,
    })!;
    expect(e.photo, isNull);
    expect(e.photoAt, isNull);
    expect(e.toJson()['photo'], 'photos/alpha.avif');
    expect(e.toJson()['photoAt'], 5);
    expect(_read(e.toJson())!.toJson(), e.toJson());
    // A photo taken now replaces it; removing the photo removes it.
    final taken = e.withPhoto('photos/alpha.webp', 9);
    expect(taken.toJson()['photo'], 'photos/alpha.webp');
    expect(taken.toJson()['photoAt'], 9);
    expect(e.withoutPhoto().toJson().containsKey('photo'), isFalse);
    expect(e.withoutPhoto().toJson().containsKey('photoAt'), isFalse);
    // Not a string: nothing to keep.
    expect(
      _read({'mark': 'owned', 'photo': 42})!.toJson(),
      isNot(contains('photo')),
    );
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

void photoCutoutTests() {
  group('photoCutout', () {
    test('is false for a photo saved before the flag existed', () {
      final e = _read({
        'mark': 'owned',
        'added': '2026-12-03',
        'photo': 'photos/alpha.png',
        'photoAt': 5,
      })!;
      expect(e.photoCutout, isFalse);
    });

    test('is true when the entry says so, and the flag is kept on write', () {
      final json = {
        'mark': 'owned',
        'added': '2026-12-03',
        'photo': 'photos/alpha.png',
        'photoAt': 5,
        'photoCutout': true,
      };
      final e = _read(json)!;
      expect(e.photoCutout, isTrue);
      expect(e.toJson()['photoCutout'], isTrue);
    });

    CollectionEntry flagged() => _read({
      'mark': 'owned',
      'added': '2026-12-03',
      'photo': 'photos/alpha.png',
      'photoAt': 5,
      'photoCutout': true,
      'future': 7,
    })!;

    test('a new photo does not inherit the flag of the old one', () {
      final next = flagged().withPhoto('photos/alpha.png', 9);
      expect(next.photoCutout, isFalse);
      expect(next.toJson().containsKey('photoCutout'), isFalse);
      expect(next.toJson()['future'], 7, reason: 'other unknown fields stay');
    });

    test('a new photo can bring its own flag', () {
      final plain = flagged().withoutPhoto().withPhoto(
        'photos/alpha.png',
        9,
        cutout: true,
      );
      expect(plain.photoCutout, isTrue);
      expect(_read(plain.toJson())!.photoCutout, isTrue);
    });

    test('removing the photo drops the flag', () {
      final gone = flagged().withoutPhoto();
      expect(gone.photo, isNull);
      expect(gone.photoCutout, isFalse);
      expect(gone.toJson().containsKey('photoCutout'), isFalse);
      expect(gone.withPhoto('photos/alpha.png', 3).photoCutout, isFalse);
    });

    test('only true counts, and only with a photo', () {
      final text = _read({
        'mark': 'owned',
        'added': '2026-12-03',
        'photo': 'photos/alpha.png',
        'photoCutout': 'yes',
      })!;
      final bare = _read({
        'mark': 'owned',
        'added': '2026-12-03',
        'photoCutout': true,
      })!;
      expect(text.photoCutout, isFalse);
      expect(bare.photoCutout, isFalse);
    });
  });
}
