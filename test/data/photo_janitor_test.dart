import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';

void main() {
  const grace = Duration(milliseconds: 40);
  late Directory docs;
  late PhotoStore photos;
  late CollectionStore store;
  late PhotoJanitor janitor;

  setUp(() async {
    docs = Directory.systemTemp.createTempSync('janitor');
    photos = PhotoStore(docs);
    store = fakeCollection();
    janitor = PhotoJanitor(collection: store, photos: photos, grace: grace)
      ..start();
    store.mark('alpha', Mark.owned);
    final path = await photos.save('alpha', Uint8List.fromList([1]));
    store.setPhoto('alpha', path, at: 1);
  });
  tearDown(() {
    janitor.dispose();
    docs.deleteSync(recursive: true);
  });

  bool exists() => photos.file('photos/alpha.png').existsSync();
  Future<void> pastGrace() => Future<void>.delayed(grace * 3);

  test(
    'removing the mark deletes the photo file after the grace time',
    () async {
      store.unmark('alpha');

      expect(exists(), isTrue, reason: 'still there during the Undo time');
      await pastGrace();
      expect(exists(), isFalse);
    },
  );

  test('toggling the owned mark off deletes the photo file', () async {
    store.toggle('alpha', Mark.owned);

    await pastGrace();
    expect(exists(), isFalse);
  });

  test('an Undo inside the grace time keeps the file and the entry', () async {
    final old = store.value.entryOf('alpha')!;
    store.unmark('alpha');
    store.restore('alpha', old);

    await pastGrace();
    expect(exists(), isTrue);
    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
  });

  test(
    'a new photo at the same path is not deleted by an old removal',
    () async {
      store.unmark('alpha');
      store.mark('alpha', Mark.owned);
      await photos.save('alpha', Uint8List.fromList([2, 2]));
      store.setPhoto('alpha', 'photos/alpha.png', at: 2);

      await pastGrace();
      expect(photos.file('photos/alpha.png').readAsBytesSync(), [2, 2]);
    },
  );

  test('moving to the wishlist keeps the file', () async {
    store.mark('alpha', Mark.wishlist);

    await pastGrace();
    expect(exists(), isTrue);
  });

  test('a retake replaces the file and deletes nothing', () async {
    await photos.save('alpha', Uint8List.fromList([9]));
    store.setPhoto('alpha', 'photos/alpha.png', at: 2);

    await pastGrace();
    expect(photos.file('photos/alpha.png').readAsBytesSync(), [9]);
  });

  test('removing only the photo is left to the caller', () async {
    store.clearPhoto('alpha');

    await pastGrace();
    expect(exists(), isTrue);
  });

  test('a mug with no photo, and a second removal, delete nothing', () async {
    store.mark('beta', Mark.owned);
    store.unmark('beta');
    store.unmark('alpha');
    store.unmark('alpha');

    await pastGrace();
    expect(exists(), isFalse);
    expect(Directory('${docs.path}/photos').listSync(), isEmpty);
  });

  test('it never touches another mug photo', () async {
    store.mark('beta', Mark.owned);
    final path = await photos.save('beta', Uint8List.fromList([5]));
    store.setPhoto('beta', path, at: 1);

    store.unmark('alpha');
    await pastGrace();

    expect(photos.file('photos/beta.png').existsSync(), isTrue);
  });

  test('after dispose nothing is deleted', () async {
    store.unmark('alpha');
    janitor.dispose();

    await pastGrace();
    expect(exists(), isTrue);
  });

  test('deleteAt ignores a path that is not a photo path', () async {
    final outside = File('${docs.path}/keep.txt')..writeAsStringSync('x');

    await photos.deleteAt('keep.txt');
    await photos.deleteAt('photos/../keep.txt');

    expect(outside.existsSync(), isTrue);
  });
}
