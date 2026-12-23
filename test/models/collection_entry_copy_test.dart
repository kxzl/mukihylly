import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

/// Every field of an entry set to something that is not its default, so a copy
/// method that drops or resets one shows. A new field belongs here too.
const Map<String, Object?> _all = {
  'mark': 'owned',
  'value': 30,
  'currency': 'NOK',
  'duplicates': 2,
  'added': '2025-03-04',
  'everOwned': true,
  'ownedSince': '2001',
  'note': 'from grandma',
  'photo': 'photos/alpha.webp',
  'photoAt': 1733650000000,
  'photoCutout': true,
  'later': {
    'nested': [1, 2],
  },
};

CollectionEntry _read(Map<String, Object?> json) =>
    CollectionEntry.tryFromJson(json, today: DateTime(2026))!;

/// [_all] with [changes] applied and [removed] keys taken out.
Map<String, Object?> _but([
  Map<String, Object?> changes = const {},
  List<String> removed = const [],
]) => {..._all, ...changes}..removeWhere((k, _) => removed.contains(k));

/// [copy] writes exactly [expected], and reads back as the same entry.
void _expectJson(CollectionEntry copy, Map<String, Object?> expected) {
  expect(copy.toJson(), expected);
  expect(copy, _read(expected));
}

void main() {
  final full = _read(_all);

  test('the entry with every field set writes them all back', () {
    _expectJson(full, _all);
    _expectJson(full.copyWith(), _all);
  });

  test('copyWith changes only what it is given', () {
    _expectJson(full.copyWith(mark: Mark.wishlist), _but({'mark': 'wishlist'}));
    _expectJson(
      full.copyWith(added: DateTime(2024, 1, 2)),
      _but({'added': '2024-01-02'}),
    );
    _expectJson(full.copyWith(value: 0), _but({'value': 0}));
    _expectJson(full.copyWith(currency: 'SEK'), _but({'currency': 'SEK'}));
    _expectJson(full.copyWith(duplicates: 0), _but({'duplicates': 0}));
    _expectJson(full.copyWith(everOwned: false), _but({}, ['everOwned']));
    _expectJson(
      full.copyWith(since: const OwnedSince.unknown()),
      _but({'ownedSince': 'unknown'}),
    );
    _expectJson(full.copyWith(note: 'blue'), _but({'note': 'blue'}));
  });

  test('a new photo drops only the old photo and its cut-out flag', () {
    _expectJson(
      full.withPhoto('photos/beta.png', 9),
      _but({'photo': 'photos/beta.png', 'photoAt': 9}, ['photoCutout']),
    );
    _expectJson(
      full.withPhoto('photos/beta.png', 9, cutout: true),
      _but({'photo': 'photos/beta.png', 'photoAt': 9}),
    );
  });

  test('another format changes only the path', () {
    _expectJson(
      full.withPhotoPath('photos/alpha.png'),
      _but({'photo': 'photos/alpha.png'}),
    );
  });

  test('each clear keeps all the others', () {
    _expectJson(
      full.withoutPhoto(),
      _but({}, ['photo', 'photoAt', 'photoCutout']),
    );
    _expectJson(full.withoutValue(), _but({}, ['value', 'currency']));
    expect(full.withoutValue().currency, CollectionEntry.defaultCurrency);
    _expectJson(full.withoutNote(), _but({}, ['note']));
  });
}
