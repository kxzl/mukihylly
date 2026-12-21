import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// An import swaps the photos folder and then writes the collection. A phone
/// that dies in between must find the old photos again at the next start, and
/// a hostile backup must not fill the disk.
void main() {
  late Directory root;
  late Directory documents;

  setUp(() {
    root = Directory.systemTemp.createTempSync('import_crash');
    documents = Directory('${root.path}/documents')..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Directory dir(String name) => Directory('${documents.path}/$name');
  File userData() => File('${documents.path}/user_data.json');

  void put(String folder, String name, String text) {
    dir(folder).createSync(recursive: true);
    File('${dir(folder).path}/$name').writeAsStringSync(text);
  }

  Map<String, String> files(String folder) => {
    if (dir(folder).existsSync())
      for (final f in dir(folder).listSync().whereType<File>())
        f.uri.pathSegments.last: f.readAsStringSync(),
  };

  const oldDoc =
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01",'
      '"photo":"photos/a.webp"}}}';
  const newDoc = '{"schema":2,"entries":{"b":{"mark":"owned"}}}';

  void writeJournal({String? before = oldDoc, String after = newDoc}) =>
      File('${documents.path}/${BackupService.importJournal}')
          .writeAsStringSync(jsonEncode({'before': before, 'after': after}));

  test('killed between the two renames: the old photos come back', () async {
    userData().writeAsStringSync(oldDoc);
    // photos was renamed to photos.old; the staged import never moved in.
    put('photos.old', 'a.webp', 'my only photo');
    put('photos.import', 'b.webp', 'imported');
    writeJournal();

    await BackupService.recoverImport(documents);

    expect(files('photos'), {'a.webp': 'my only photo'});
    expect(dir('photos.old').existsSync(), isFalse);
    expect(
      File('${documents.path}/${BackupService.importJournal}').existsSync(),
      isFalse,
    );
  });

  test('killed after the swap, before the collection: rolled back', () async {
    userData().writeAsStringSync(oldDoc);
    put('photos.old', 'a.webp', 'my only photo');
    put('photos', 'b.webp', 'imported');
    writeJournal();

    await BackupService.recoverImport(documents);

    expect(files('photos'), {'a.webp': 'my only photo'});
    expect(dir('photos.old').existsSync(), isFalse);
  });

  test('killed after the collection was written: the import stays', () async {
    userData().writeAsStringSync(newDoc);
    put('photos.old', 'a.webp', 'my only photo');
    put('photos', 'b.webp', 'imported');
    writeJournal();

    await BackupService.recoverImport(documents);

    // The import stands; the old photo stays as an orphan, never deleted.
    expect(files('photos'), {'b.webp': 'imported', 'a.webp': 'my only photo'});
    expect(dir('photos.old').existsSync(), isFalse);
  });

  test('a finished import leaves no journal and no side folder', () async {
    final store = CollectionStore(
      file: CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    addTearDown(store.dispose);
    final service = BackupService(
      store: store,
      documents: () async => documents,
      temp: () async => Directory('${root.path}/temp'),
      run: <T>(job) async => job(),
    );
    final pack = File('${root.path}/in.mkh');
    await (PackWriter()
          ..addBytes('collection.json', newDoc.codeUnits)
          ..addBytes('photos/b.webp', 'imported'.codeUnits))
        .writeTo(pack);
    put('photos', 'a.webp', 'mine');

    await service.apply(await service.inspect(pack));

    expect(store.value.entries.keys, ['b']);
    expect(files('photos'), {'b.webp': 'imported'});
    expect(
      documents.listSync().map(
        (e) => e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      ),
      isNot(contains(BackupService.importJournal)),
    );
    expect(dir('photos.old').existsSync(), isFalse);
  });

  test('a backup whose photos add up to more than the file is refused', () async {
    // Every entry points at the same bytes: staged, they would fill the disk.
    final pack = File('${root.path}/bomb.mkh');
    final body = List<int>.filled(1000, 7);
    final header =
        '{"entries":[{"name":"collection.json","offset":0,"length":${newDoc.length}}'
        '${[for (var i = 0; i < 50; i++) ',{"name":"photos/p$i.webp","offset":${newDoc.length},"length":1000}'].join()}]}';
    final h = header.codeUnits;
    pack.writeAsBytesSync([
      0x4d, 0x4b, 0x48, 0x50, //
      (h.length >> 24) & 255, (h.length >> 16) & 255, (h.length >> 8) & 255,
      h.length & 255,
      ...h,
      ...newDoc.codeUnits,
      ...body,
    ]);
    final store = CollectionStore(
      file: CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    addTearDown(store.dispose);
    store.mark('keep', Mark.owned);
    final service = BackupService(
      store: store,
      documents: () async => documents,
      temp: () async => Directory('${root.path}/temp'),
      run: <T>(job) async => job(),
    );

    await expectLater(
      service.inspect(pack),
      throwsA(
        isA<BackupException>().having(
          (e) => e.problem,
          'problem',
          BackupProblem.notAPack,
        ),
      ),
    );
    expect(dir('photos.import').existsSync(), isFalse);
    expect(store.value.entries.keys, ['keep']);
  });

  test(
    'no journal, both folders: photos missing from the new one are kept',
    () async {
      put('photos.old', 'a.webp', 'old a');
      put('photos.old', 'b.webp', 'old b');
      put('photos', 'b.webp', 'new b');

      await BackupService.recoverImport(documents);

      expect(files('photos'), {'a.webp': 'old a', 'b.webp': 'new b'});
      expect(dir('photos.old').existsSync(), isFalse);
    },
  );

  test('a stale journal never deletes photos taken since', () async {
    // The import finished, but the journal and photos.old could not be
    // deleted (I/O errors). The user then added a mug and took its photo.
    userData().writeAsStringSync(
      '{"schema":2,"entries":{"b":{"mark":"owned"},"c":{"mark":"owned"}}}',
    );
    put('photos.old', 'a.webp', 'pre-import a');
    put('photos', 'b.webp', 'imported b');
    put('photos', 'c.webp', 'new c');
    writeJournal();

    await BackupService.recoverImport(documents);

    expect(files('photos'), {
      'a.webp': 'pre-import a',
      'b.webp': 'imported b',
      'c.webp': 'new c',
    });
    expect(dir('photos.old').existsSync(), isFalse);
  });

  test(
    'a rollback keeps a same-named import photo aside, not deleted',
    () async {
      userData().writeAsStringSync(oldDoc);
      put('photos.old', 'a.webp', 'old a');
      put('photos', 'a.webp', 'imported a');
      writeJournal();

      await BackupService.recoverImport(documents);

      expect(files('photos'), {'a.webp': 'old a'});
      expect(files('photos.kept'), {'a.webp': 'imported a'});
    },
  );

  test('importing the same collection, killed between the renames', () async {
    // Re-importing the backup just made: before and after are the same text.
    userData().writeAsStringSync(oldDoc);
    put('photos.old', 'a.webp', 'my only photo');
    put('photos.import', 'a.webp', 'same photo');
    writeJournal(before: oldDoc, after: oldDoc);

    await BackupService.recoverImport(documents);

    expect(files('photos'), {'a.webp': 'my only photo'});
  });

  test('the same collection, killed after the swap: photos in place', () async {
    userData().writeAsStringSync(oldDoc);
    put('photos.old', 'a.webp', 'old a');
    put('photos', 'a.webp', 'imported a');
    writeJournal(before: oldDoc, after: oldDoc);

    await BackupService.recoverImport(documents);

    expect(files('photos').keys, ['a.webp']);
    expect(dir('photos.old').existsSync(), isFalse);
  });

  test('recovery run twice ends the same', () async {
    userData().writeAsStringSync(oldDoc);
    put('photos.old', 'a.webp', 'my only photo');
    put('photos', 'b.webp', 'imported');
    writeJournal();

    await BackupService.recoverImport(documents);
    final once = files('photos');
    await BackupService.recoverImport(documents);

    expect(files('photos'), once);
    expect(once, {'a.webp': 'my only photo'});
    expect(files('photos.kept'), {'b.webp': 'imported'});
  });

  test('a staged import left by a crash is cleared at start', () async {
    put('photos', 'a.webp', 'mine');
    put('photos.import', 'b.webp', 'half staged');

    await BackupService.recoverImport(documents);

    expect(dir('photos.import').existsSync(), isFalse);
    expect(files('photos'), {'a.webp': 'mine'});
  });

  test('kept copies equal to the photo in use are cleaned up', () async {
    put('photos', 'a.webp', 'same');
    put('photos.kept', 'a.webp', 'same');
    put('photos.kept', 'b.webp', 'only copy');

    await BackupService.recoverImport(documents);

    expect(files('photos.kept'), {'b.webp': 'only copy'});
  });

  test('a kept folder with only twins goes away', () async {
    put('photos', 'a.webp', 'same');
    put('photos.kept', 'a.webp', 'same');

    await BackupService.recoverImport(documents);

    expect(dir('photos.kept').existsSync(), isFalse);
  });

  test('a subfolder in the old photos is kept aside, not deleted', () async {
    put('photos', 'b.webp', 'new');
    put('photos.old/sub', 'x.webp', 'nested');

    await BackupService.recoverImport(documents);

    expect(dir('photos.old').existsSync(), isFalse);
    expect(
      File('${dir('photos.kept').path}/sub/x.webp').readAsStringSync(),
      'nested',
    );
  });
}
