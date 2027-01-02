import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/photo_migrator.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/scan_adder.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// A session whose collection could not be read, or was set aside, must not
/// change or overwrite what the set-aside collection still needs (review of
/// PR 168, round 3).
void main() {
  late Directory documents;

  setUp(() {
    documents = Directory.systemTemp.createTempSync('set_aside_safety');
  });
  tearDown(() => documents.deleteSync(recursive: true));

  File userData() => File('${documents.path}/user_data.json');
  File photo(String name) => File('${documents.path}/photos/$name');
  File asidePhoto(String name) =>
      File('${documents.path}/set_aside/photos.bad/$name');
  void putPhoto(String name, String text) {
    photo(name)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void putAside(String json, {String name = 'user_data.json.bad'}) {
    final f = File('${documents.path}/set_aside/$name')
      ..parent.createSync(recursive: true);
    f.writeAsStringSync(json);
  }

  CollectionStore newStore({CollectionFile? file}) {
    final store = CollectionStore(
      file: file ?? CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    addTearDown(store.dispose);
    return store;
  }

  BackupService service(CollectionStore store, {PhotoMigrator? migrator}) =>
      BackupService(
        store: store,
        documents: () async => documents,
        temp: () async =>
            Directory('${documents.path}/../tmp-${documents.hashCode}'),
        run: <T>(job) async => job(),
        migrator: migrator,
      );

  test('a read-only session takes no marks', () async {
    userData().writeAsStringSync('{"schema":2,"entries":{}}');
    final store = newStore(file: _Unreadable(documents));
    await store.load();
    expect(store.readOnly, isTrue);

    store.mark('a', Mark.owned);

    expect(store.value.entries, isEmpty);
    expect(store.canSetPhoto('a', 'photos/a.webp'), isFalse);
  });

  test('a read-only session changes no setting and no photo', () async {
    userData().writeAsStringSync('{"schema":2,"entries":{}}');
    putPhoto('a.webp', 'the only photo of a');
    final store = newStore(file: _Unreadable(documents));
    await store.load();

    store.updateSettings((s) => s.copyWith(sort: SortOrder.year));
    expect(store.value.settings.sort, const AppSettings().sort);

    // Undo of a scan whose mark was refused.
    final adder = ScanAdder(store: store, photos: PhotoStore(documents));
    await adder.undo(await adder.add('a', null));
    expect(photo('a.webp').readAsStringSync(), 'the only photo of a');

    // An import is refused before anything is unpacked or moved.
    await Directory('${documents.path}/photos')
        .rename('${documents.path}/photos.old');
    final pack = File('${documents.path}/in.mkh');
    await (PackWriter()
          ..addBytes('collection.json', '{"schema":2,"entries":{}}'.codeUnits))
        .writeTo(pack);
    final s = service(store);
    await expectLater(
      s.apply(await s.inspect(pack)),
      throwsA(isA<BackupException>()),
    );
    expect(Directory('${documents.path}/photos.old').existsSync(), isTrue);
  });

  test('a read-only session makes no backup file', () async {
    userData().writeAsStringSync('{"schema":2,"entries":{}}');
    final store = newStore(file: _Unreadable(documents));
    await store.load();

    await expectLater(service(store).export(), throwsA(isA<BackupException>()));
  });

  test('a mug of a set-aside collection can get a new photo', () async {
    // The damaged file referenced photos/a.webp; the shelf starts empty.
    putPhoto('a.webp', 'the only photo of a');
    userData().writeAsStringSync('{"schema":2,"entries":{"a":');
    final store = newStore();
    await store.load();
    expect(store.keptBadFile, isTrue);
    store.mark('a', Mark.owned);

    final path = await PhotoStore(documents).keep(
      'a',
      Uint8List.fromList([1, 2, 3]),
      current: () => store.canSetPhoto('a', 'photos/a.png'),
      record: (p) => store.setPhoto('a', p, at: 1),
      flush: store.flushChecked,
    );

    expect(path, 'photos/a.png');
    expect(asidePhoto('a.webp').readAsStringSync(), 'the only photo of a');
  });

  test('Undo of a scan leaves the photo of a set-aside collection', () async {
    putPhoto('a.webp', 'the only photo of a');
    userData().writeAsStringSync('{"schema":2,"entries":{"a":');
    final store = newStore();
    await store.load();
    final adder = ScanAdder(store: store, photos: PhotoStore(documents));

    await adder.undo(await adder.add('a', Uint8List.fromList([1, 2, 3])));

    expect(store.value.entries, isEmpty);
    expect(photo('a.png').existsSync(), isFalse);
    expect(asidePhoto('a.webp').readAsStringSync(), 'the only photo of a');
  });

  test('when the photos cannot be moved, nothing is written', () async {
    putPhoto('a.webp', 'the only photo of a');
    userData().writeAsStringSync('{"schema":2,"entries":{"a":');
    var steps = 0;
    final store = newStore(
      file: CollectionFile(
        () async => documents,
        // The collection moves aside; its photos do not.
        beforeStep: () => steps++ > 0 ? throw const FileSystemException() : 0,
      ),
    );
    await store.load();
    expect(store.readOnly, isTrue);
    expect(store.moveFailed, isTrue, reason: 'not "could not be read"');
    final adder = ScanAdder(store: store, photos: PhotoStore(documents));
    await adder.add('a', Uint8List.fromList([1, 2, 3]));
    expect(photo('a.webp').readAsStringSync(), 'the only photo of a');

    final next = newStore();
    await next.load();
    expect(next.readOnly, isFalse);
    expect(asidePhoto('a.webp').readAsStringSync(), 'the only photo of a');
  });

  test('an import keeps the photos a set-aside collection uses', () async {
    putAside(
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01",'
      '"photo":"photos/a.webp"}}}',
    );
    putPhoto('a.webp', 'aside a');
    putPhoto('z.webp', 'nobody');
    userData().writeAsStringSync('{"schema":2,"entries":{}}');
    final store = newStore();
    await store.load();
    final pack = File('${documents.path}/in.mkh');
    await (PackWriter()
          ..addBytes(
            'collection.json',
            '{"schema":2,"entries":{"b":{"mark":"owned"}}}'.codeUnits,
          )
          ..addBytes('photos/b.webp', 'imported b'.codeUnits))
        .writeTo(pack);
    final s = service(store);

    await s.apply(await s.inspect(pack));

    expect(asidePhoto('a.webp').readAsStringSync(), 'aside a');
    expect(photo('b.webp').readAsStringSync(), 'imported b');
    expect(photo('z.webp').existsSync(), isFalse);
  });

  test('restore runs one job at a time and repairs photo links', () async {
    // The aside entry points at a PNG that was converted to WebP since.
    putAside(
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01",'
      '"photo":"photos/a.png","photoAt":5}}}',
    );
    putPhoto('a.webp', 'converted a');
    final store = newStore();
    await store.load();
    final migrator = PhotoMigrator(
      collection: store,
      photos: PhotoStore(documents),
    );
    final s = service(store, migrator: migrator);
    final aside = (await store.newestSetAside())!;

    s.busy = true;
    await expectLater(
      s.restoreSetAside(aside),
      throwsA(isA<BackupException>()),
    );
    expect(store.value.entries, isEmpty);
    s.busy = false;

    await s.restoreSetAside(aside);

    expect(store.value.entries['a']!.photo, 'photos/a.webp');
    expect(s.busy, isFalse);
  });

  test('a restore stays busy until the photo links are repaired', () async {
    putAside(
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01"}}}',
    );
    final store = newStore();
    await store.load();
    final migrator = _SlowHeal(
      collection: store,
      photos: PhotoStore(documents),
    );
    final s = service(store, migrator: migrator);

    final restoring = s.restoreSetAside((await store.newestSetAside())!);
    await migrator.asked.future;

    expect(s.busy, isTrue);
    migrator.gate.complete();
    await restoring;
    expect(s.busy, isFalse);
  });
}

/// A collection file that always fails to read with an I/O error.
class _Unreadable extends CollectionFile {
  _Unreadable(Directory dir) : super(() async => dir);

  @override
  Future<String?> read() async => throw const FileSystemException('I/O error');
}

/// A migrator whose repair waits for [gate].
class _SlowHeal extends PhotoMigrator {
  _SlowHeal({required super.collection, required super.photos});

  final asked = Completer<void>();
  final gate = Completer<void>();

  @override
  Future<int> heal() async {
    asked.complete();
    await gate.future;
    return 0;
  }

  @override
  Future<int> run() async => 0;
}
