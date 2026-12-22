import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_store.dart';

void main() {
  late Directory docs;
  late PhotoStore store;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('photos');
    store = PhotoStore(docs);
  });
  tearDown(() => docs.deleteSync(recursive: true));

  test('save writes photos/<id>.png and leaves no temporary file', () async {
    final path = await store.save(
      'vd-1998-lantern',
      Uint8List.fromList([1, 2]),
    );

    expect(path, 'photos/vd-1998-lantern.png');
    expect(store.file(path).readAsBytesSync(), [1, 2]);
    final names = Directory('${docs.path}/photos')
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toList();
    expect(names, ['vd-1998-lantern.png']);
  });

  test('a second photo replaces the first', () async {
    await store.save('alpha', Uint8List.fromList([1]));
    await store.save('alpha', Uint8List.fromList([9, 9]));

    expect(store.file('photos/alpha.png').readAsBytesSync(), [9, 9]);
    expect(Directory('${docs.path}/photos').listSync(), hasLength(1));
  });

  test('delete removes the file, and does nothing if there is none', () async {
    await store.save('alpha', Uint8List.fromList([1]));

    await store.delete('alpha');
    await store.delete('alpha');
    await store.delete('never-saved');

    expect(store.file('photos/alpha.png').existsSync(), isFalse);
  });

  test('delete spares a photo that was saved while it waited', () async {
    await store.save('alpha', Uint8List.fromList([1]));
    var linked = false;
    final retake = store.keep(
      'alpha',
      Uint8List.fromList([9]),
      record: (_) => linked = true,
      flush: () async => true,
    );

    await store.delete('alpha', safe: () => !linked);

    await retake;
    expect(store.file('photos/alpha.png').readAsBytesSync(), [9]);
  });

  test('an id that could leave the folder is refused', () {
    for (final bad in ['../x', 'a/b', 'A', 'a b', '', 'a.b']) {
      expect(
        () => PhotoStore.relativePath(bad),
        throwsArgumentError,
        reason: bad,
      );
    }
  });

  test('a new photo of the same mug is a different image for the cache', () {
    final file = File('${docs.path}/photos/alpha.png');

    expect(PhotoFileImage(file, 1), PhotoFileImage(file, 1));
    expect(PhotoFileImage(file, 1), isNot(PhotoFileImage(file, 2)));
    expect(PhotoFileImage(file, 1).hashCode, PhotoFileImage(file, 1).hashCode);
    expect(PhotoFileImage(file, 1), isNot(FileImage(file)));
  });
}
