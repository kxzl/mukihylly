import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/scan_adder.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_pipeline.dart';

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('adder'));
  tearDown(() => docs.deleteSync(recursive: true));

  group('add without a photo (the live scan)', () {
    test('marks the mug owned and saves no photo yet', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      expect(store.value.isOwned('alpha'), isTrue);
      expect(store.value.entryOf('alpha')!.photo, isNull);
      expect(added.photoSaved, isFalse);
    });

    test('attachPhoto then keeps the cut-out as the mug\'s photo', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      final done = await adder.attachPhoto(added, tinyPng());
      expect(done.photoSaved, isTrue);
      expect(done.mugId, 'alpha');
      final entry = store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.png');
      expect(entry.photoCutout, isTrue);
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isTrue);
      // Undo takes the photo away with the mug.
      await adder.undo(done);
      expect(store.value.entryOf('alpha'), isNull);
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isFalse);
    });

    test('attachPhoto leaves a photo the mug already has', () async {
      final store = fakeCollection(
        entries: {
          'alpha': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            photo: 'photos/old.png',
            photoAt: 1,
          ),
        },
      );
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      expect(added.copy, isTrue);
      final same = await adder.attachPhoto(added, tinyPng());
      expect(identical(same, added), isTrue);
      expect(store.value.entryOf('alpha')!.photo, 'photos/old.png');
    });

    test('attachPhoto after the mug was taken away does nothing', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      await adder.undo(added);
      final same = await adder.attachPhoto(added, tinyPng());
      expect(identical(same, added), isTrue);
      expect(store.value.entryOf('alpha'), isNull);
      expect(Directory('${docs.path}/photos').existsSync(), isFalse);
    });
  });

  test('add with a photo still saves it at once', () async {
    final store = fakeCollection();
    final adder = ScanAdder(store: store, photos: PhotoStore(docs));
    final added = await adder.add('alpha', tinyPng());
    expect(added.photoSaved, isTrue);
    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
  });
}
