import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// The user's own photos and the backup: a photo saved by [PhotoStore] is in the
/// backup file, and after a restore on another phone the entry still names it.
void main() {
  late Directory root;
  late List<CollectionStore> stores;

  setUp(() {
    root = Directory.systemTemp.createTempSync('backup_my_photo');
    stores = [];
  });
  tearDown(() {
    for (final s in stores) {
      s.dispose();
    }
    root.deleteSync(recursive: true);
  });

  (Directory, CollectionStore, BackupService) phone(String name) {
    final documents = Directory('${root.path}/$name/documents')
      ..createSync(recursive: true);
    final temp = Directory('${root.path}/$name/temp')..createSync();
    final store = CollectionStore(
      file: CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    stores.add(store);
    final service = BackupService(
      store: store,
      documents: () async => documents,
      temp: () async => temp,
      now: () => DateTime(2026, 12, 8),
      shareFile: (_) async => true,
    );
    return (documents, store, service);
  }

  test('a photo and its entry fields survive a backup and a restore', () async {
    final (docs1, store1, service1) = phone('one');
    store1.mark('vd-1991-lantern', Mark.owned);
    final png = Uint8List.fromList(List.generate(300, (i) => i % 251));
    final path = await PhotoStore(docs1).save('vd-1991-lantern', png);
    store1.setPhoto('vd-1991-lantern', path, at: 1765234800000);
    final file = await service1.export();

    final (docs2, store2, service2) = phone('two');
    final preview = await service2.inspect(file);
    expect(preview.photos, 1);
    await service2.apply(preview);

    final entry = store2.value.entries['vd-1991-lantern']!;
    expect(entry.photo, 'photos/vd-1991-lantern.png');
    expect(entry.photoAt, 1765234800000);
    final restored = PhotoStore(docs2).file(entry.photo!);
    expect(restored.readAsBytesSync(), png);
  });

  test('a half-written photo file is not restored', () async {
    final (docs1, store1, service1) = phone('one');
    store1.mark('vd-1991-lantern', Mark.owned);
    final photos = PhotoStore(docs1);
    final path = await photos.save(
      'vd-1991-lantern',
      Uint8List.fromList([1, 2, 3]),
    );
    store1.setPhoto('vd-1991-lantern', path, at: 1);
    File('${docs1.path}/photos/vd-1991-lantern.png.part')
        .writeAsBytesSync([9, 9]);
    final file = await service1.export();

    final (docs2, _, service2) = phone('two');
    await service2.apply(await service2.inspect(file));
    expect(
      Directory('${docs2.path}/photos')
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toList(),
      ['vd-1991-lantern.png'],
    );
  });
}
