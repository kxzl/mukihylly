import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/personal_refs.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

/// A [CollectionFile] that cannot be written, for the rollback test.
class _BrokenFile extends CollectionFile {
  const _BrokenFile(super.documents);

  @override
  Future<void> write(String text) async =>
      throw const FileSystemException('disk full');
}

/// The disk fills while the photos are written to the pack: the first photo
/// gets in, half of the second does, and that write fails.
final class _FullDisk extends IOOverrides {
  int writes = 0;
  int written = 0;
  bool flushed = false;

  @override
  File createFile(String path) {
    final real = super.createFile(path);
    return path.endsWith('.part') ? _FullPart(real, this) : real;
  }
}

class _FullPart implements File {
  _FullPart(this.real, this.disk);

  final File real;
  final _FullDisk disk;

  @override
  String get path => real.path;
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      _FullAccess(await real.open(mode: mode), disk);
  @override
  bool existsSync() => real.existsSync();
  @override
  void deleteSync({bool recursive = false}) => real.deleteSync();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FullAccess implements RandomAccessFile {
  _FullAccess(this.real, this.disk);

  final RandomAccessFile real;
  final _FullDisk disk;

  @override
  Future<RandomAccessFile> writeFrom(
    List<int> buffer, [
    int start = 0,
    int? end,
  ]) async {
    // Before the photos: the prefix, the header and the collection.
    final full = ++disk.writes == 5;
    final data = buffer.sublist(start, end);
    final fits = full ? data.sublist(0, data.length ~/ 2) : data;
    await real.writeFrom(fits);
    disk.written += fits.length;
    if (full) {
      throw FileSystemException(
        'writeFrom failed',
        real.path,
        const OSError('No space left on device', 28),
      );
    }
    return this;
  }

  @override
  Future<RandomAccessFile> flush() async {
    disk.flushed = true;
    await real.flush();
    return this;
  }

  @override
  Future<void> close() => real.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One phone: a documents folder, a temp folder and a store on top of them.
class Phone {
  Phone(Directory root, {CollectionFile? file, List<String>? shared})
    : documents = Directory('${root.path}/documents')..createSync(),
      temp = Directory('${root.path}/temp')..createSync() {
    store = CollectionStore(
      file: file ?? CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    service = BackupService(
      store: store,
      documents: () async => documents,
      temp: () async => temp,
      now: () => DateTime(2026, 12, 8, 23, 59),
      shareFile: (f) async {
        shared?.add(f.path);
        return true;
      },
    );
  }

  final Directory documents;
  final Directory temp;
  late final CollectionStore store;
  late final BackupService service;

  Directory get photos => Directory('${documents.path}/photos');

  void addPhoto(String name, List<int> bytes) {
    photos.createSync(recursive: true);
    File('${photos.path}/$name').writeAsBytesSync(bytes);
  }

  /// File names and bytes in the photos folder.
  Map<String, List<int>> photoBytes() => {
    if (photos.existsSync())
      for (final f in photos.listSync().whereType<File>())
        f.uri.pathSegments.last: f.readAsBytesSync(),
  };

  /// What is on disk beside photos: any side folder left behind.
  List<String> leftovers() => [
    for (final e in documents.listSync())
      if (e.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .last
          .startsWith('photos.'))
        e.path,
  ];
}

/// A collection that uses every field, including one the app does not know.
Map<String, CollectionEntry> richEntries() => {
  'vd-1998-lantern': CollectionEntry(
    mark: Mark.owned,
    added: DateTime(2026, 12, 3),
    value: 35.5,
    currency: 'NOK',
    duplicates: 2,
    everOwned: true,
    photo: 'photos/vd-1998-lantern.png',
    note: 'Gift from Aunt Liisa\nchipped handle',
    extra: const {
      'futureField': {
        'a': [1, 2],
      },
      'tag': 'x',
    },
  ),
  'wish-1': CollectionEntry(
    mark: Mark.wishlist,
    added: DateTime(2026, 1, 31),
    value: 12,
    everOwned: true,
    photo: 'photos/wish-1.png',
  ),
  'id-not-in-catalog': CollectionEntry(
    mark: Mark.owned,
    added: DateTime(2025),
    photo: 'photos/empty.png',
  ),
};

void main() {
  group('the phone keeps', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('backup_keeps'));
    tearDown(() => root.deleteSync(recursive: true));

    test('a change made while a copy is written as not covered by it', () async {
      final phone = Phone(root);
      final status = BackupStatus()..watch(phone.store);
      addTearDown(status.dispose);
      final entered = Completer<void>();
      final written = Completer<bool>();
      final service = BackupService(
        store: phone.store,
        documents: () async => phone.documents,
        temp: () async => phone.temp,
        status: status,
        saveFile: (_) {
          entered.complete();
          return written.future;
        },
      );
      phone.store.mark('a', Mark.owned);

      final saving = service.exportAndSave();
      await entered.future;
      phone.store.mark('b', Mark.owned);
      written.complete(true);

      expect(await saving, isTrue);
      expect(status.unsaved, 1);
      expect(status.lastFileAt, isNotNull);
    });

    void earn(CollectionStore store) => store.updateSettings(
      (s) => s.copyWith(
        treatUnlocked: true,
        unlockedScenes: ['treat-scene'],
        treatMessageShown: true,
        reviewAsked: true,
      ),
    );

    void expectEarned(CollectionStore store) {
      final s = store.value.settings;
      expect(s.treatUnlocked, isTrue);
      expect(s.unlockedScenes, contains('treat-scene'));
      expect(s.treatMessageShown, isTrue);
      expect(s.reviewAsked, isTrue);
    }

    test('the answer about the pictures and what was unlocked, both', () async {
      final phone = Phone(root);
      phone.store.mark('a', Mark.owned);
      final copy = await phone.service.export();
      final kept = File('${root.path}/old.mkh')
        ..writeAsBytesSync(copy.readAsBytesSync());
      earn(phone.store);
      phone.store.updateSettings(
        (s) => s.copyWith(picturesAsked: true, picturesOfferDismissed: true),
      );

      await phone.service.apply(await phone.service.inspect(kept));

      expectEarned(phone.store);
      expect(phone.store.value.settings.picturesAsked, isTrue);
      expect(phone.store.value.settings.picturesOfferDismissed, isTrue);
    });

    test('what was unlocked, when an older copy is brought back', () async {
      final phone = Phone(root);
      phone.store.mark('a', Mark.owned);
      final copy = await phone.service.export();
      final kept = File('${root.path}/old.mkh')..writeAsBytesSync(
        copy.readAsBytesSync(),
      );
      earn(phone.store);

      await phone.service.apply(await phone.service.inspect(kept));

      expectEarned(phone.store);
      await phone.store.flush();
      final again = CollectionStore(
        file: CollectionFile(() async => phone.documents),
      );
      addTearDown(again.dispose);
      await again.load();
      expectEarned(again);
    });

    test('what was unlocked, when the mugs from before come back', () async {
      final phone = Phone(root);
      phone.store.mark('a', Mark.owned);
      final copy = await phone.service.export();
      final replaced = await phone.service.apply(
        await phone.service.inspect(copy),
      );
      earn(phone.store);

      await phone.service.restoreSetAside(replaced);

      expectEarned(phone.store);
      // On disk at once: the store's own save would wait.
      final again = CollectionStore(
        file: CollectionFile(() async => phone.documents),
      );
      addTearDown(again.dispose);
      await again.load();
      expectEarned(again);
    });

  });

  late Directory root;
  late List<Phone> phones;

  setUp(() {
    root = Directory.systemTemp.createTempSync('backup_test');
    phones = [];
  });
  tearDown(() {
    for (final p in phones) {
      p.store.dispose();
    }
    root.deleteSync(recursive: true);
  });

  Phone newPhone({CollectionFile? file, List<String>? shared}) {
    final dir = Directory('${root.path}/phone${phones.length}')..createSync();
    final phone = Phone(dir, file: file, shared: shared);
    phones.add(phone);
    return phone;
  }

  /// A phone with the rich collection, some settings and three photos.
  Phone seeded() {
    final phone = newPhone();
    phone.store.value = CollectionState(
      entries: richEntries(),
      settings: const AppSettings(
        theme: ThemeSetting.dark,
        sort: SortOrder.year,
        currency: DisplayCurrency.nok,
        unlockedScenes: ['porch'],
      ),
      loaded: true,
    );
    phone.addPhoto('vd-1998-lantern.png', [1, 2, 3, 4]);
    phone.addPhoto('wish-1.png', List.filled(5000, 7));
    phone.addPhoto('empty.png', const []);
    return phone;
  }

  group('own scan references', () {
    File refsOf(Phone p) => PersonalRefs.fileIn(p.documents.path);

    test(
      'are in the backup as refs.bin and come back on another phone',
      () async {
        final a = seeded();
        refsOf(a).writeAsBytesSync([7, 7, 7]);
        final file = await a.service.export();
        final reader = await PackReader.open(file);
        expect(reader.names, contains(BackupService.refsEntry));
        final b = newPhone();
        await b.service.apply(await b.service.inspect(file));
        expect(refsOf(b).readAsBytesSync(), [7, 7, 7]);
      },
    );

    test('of another model do not replace the ones on the phone', () async {
      Uint8List refs(int model, String id) => PersonalRefs.empty(
        Uint8List.fromList(List.filled(8, model)),
        2,
      ).add(id, Float32List(2)).encode();
      final a = seeded();
      final b = newPhone();
      Future<void> import() async =>
          b.service.apply(await b.service.inspect(await a.service.export()));

      refsOf(a).writeAsBytesSync(refs(1, 'old-model'));
      refsOf(b).writeAsBytesSync(refs(2, 'learned'));
      await import();
      expect(refsOf(b).readAsBytesSync(), refs(2, 'learned'));

      refsOf(a).writeAsBytesSync(refs(2, 'same-model'));
      await import();
      expect(refsOf(b).readAsBytesSync(), refs(2, 'same-model'));
    });

    test(
      'no file, no entry; a backup without them keeps the phone\'s',
      () async {
        final a = seeded();
        final file = await a.service.export();
        expect(
          (await PackReader.open(file)).names,
          isNot(contains(BackupService.refsEntry)),
        );
        final b = newPhone();
        refsOf(b).writeAsBytesSync([1, 2]);
        await b.service.apply(await b.service.inspect(file));
        expect(refsOf(b).readAsBytesSync(), [1, 2]);
        expect(b.store.value.entries.keys, a.store.value.entries.keys);
      },
    );
  });

  group('export', () {
    test('writes mukihylly-backup-<date>.mkh and hands it to share', () async {
      final shared = <String>[];
      final phone = newPhone(shared: shared);
      await phone.service.exportAndShare();
      expect(shared, ['${phone.temp.path}/mukihylly-backup-2026-12-08.mkh']);
      expect(File(shared.single).existsSync(), isTrue);
    });

    test('the pack holds collection.json and every photo', () async {
      final phone = seeded();
      final file = await phone.service.export();
      final reader = await PackReader.open(file);
      expect(reader.names, [
        'collection.json',
        'photos/empty.png',
        'photos/vd-1998-lantern.png',
        'photos/wish-1.png',
      ]);
      // The stored document, unchanged.
      expect(
        utf8.decode(await reader.readBytes('collection.json')),
        CollectionStore.encode(phone.store.value),
      );
      expect(await reader.readBytes('photos/vd-1998-lantern.png'), [
        1,
        2,
        3,
        4,
      ]);
    });

    test('an unsaved change is in the backup', () async {
      final phone = newPhone();
      phone.store.value = const CollectionState(loaded: true);
      phone.store.mark('new-mug', Mark.owned);
      final file = await phone.service.export();
      final reader = await PackReader.open(file);
      final doc = jsonDecode(
        utf8.decode(await reader.readBytes('collection.json')),
      );
      expect((doc as Map)['entries'], contains('new-mug'));
    });

    test('works with no photos folder, and removes older backups', () async {
      final phone = newPhone();
      File('${phone.temp.path}/mukihylly-backup-2020-01-01.mkh')
          .writeAsStringSync('old');
      File('${phone.temp.path}/other.txt').writeAsStringSync('keep');
      final file = await phone.service.export();
      expect((await PackReader.open(file)).names, ['collection.json']);
      expect(
        File('${phone.temp.path}/mukihylly-backup-2020-01-01.mkh').existsSync(),
        isFalse,
      );
      expect(File('${phone.temp.path}/other.txt').existsSync(), isTrue);
    });

    test('file name pads month and day', () {
      expect(
        BackupService.fileName(DateTime(2026, 3, 4)),
        'mukihylly-backup-2026-03-04.mkh',
      );
    });
  });

  for (final (name, send) in [
    ('shared', (BackupService s) => s.exportAndShare()),
    ('saved on the phone', (BackupService s) => s.exportAndSave()),
  ]) {
    test('a copy to be $name that fills the phone leaves nothing', () async {
      final phone = seeded();
      final status = BackupStatus();
      addTearDown(status.dispose);
      var sends = 0;
      Future<bool> sent(File file) async {
        sends++;
        return true;
      }

      final service = BackupService(
        store: phone.store,
        documents: () async => phone.documents,
        temp: () async => phone.temp,
        // In this zone, so that the full disk is seen.
        run: <T>(job) async => job(),
        shareFile: sent,
        saveFile: sent,
        status: status,
      );
      final disk = _FullDisk();
      await IOOverrides.runWithIOOverrides(
        () => expectLater(
          send(service),
          throwsA(
            isA<BackupException>().having(
              (e) => e.problem,
              'problem',
              BackupProblem.phoneFull,
            ),
          ),
        ),
        disk,
      );
      expect(disk.writes, 5);
      expect(disk.written, greaterThan(0));
      expect(disk.flushed, isFalse);
      expect(phone.temp.listSync(), isEmpty);
      expect(sends, 0);
      expect(status.lastBackupAt, isNull);
    });
  }

  group('round trip', () {
    test('export then import on a fresh phone restores everything', () async {
      final a = seeded();
      final file = await a.service.export();

      final b = newPhone();
      final preview = await b.service.inspect(file);
      expect(preview.mugs, 3);
      expect(preview.owned, 2);
      expect(preview.photos, 3);
      // Inspecting changes nothing.
      expect(b.store.value.entries, isEmpty);
      expect(b.photoBytes(), isEmpty);

      await b.service.apply(preview);

      expect(b.store.value.entries, a.store.value.entries);
      final lantern = b.store.value.entries['vd-1998-lantern']!;
      expect(lantern.value, 35.5);
      expect(lantern.currency, 'NOK');
      expect(lantern.duplicates, 2);
      expect(lantern.added, DateTime(2026, 12, 3));
      expect(lantern.everOwned, isTrue);
      expect(lantern.note, 'Gift from Aunt Liisa\nchipped handle');
      expect(lantern.extra, {
        'futureField': {
          'a': [1, 2],
        },
        'tag': 'x',
      });
      expect(b.store.value.entries['wish-1']!.mark, Mark.wishlist);
      expect(b.store.value.settings, a.store.value.settings);
      expect(b.photoBytes(), a.photoBytes());
      expect(b.leftovers(), isEmpty);

      // It is on disk, not only in memory: a new store reads it back.
      final again = CollectionStore(
        file: CollectionFile(() async => b.documents),
      );
      addTearDown(again.dispose);
      await again.load();
      expect(again.value.entries, a.store.value.entries);
      expect(again.value.settings, a.store.value.settings);
    });

    test(
      'a second export of the restored phone is byte for byte equal',
      () async {
        final a = seeded();
        final first = await a.service.export();
        final b = newPhone();
        await b.service.apply(await b.service.inspect(first));
        final second = await b.service.export();
        expect(second.readAsBytesSync(), first.readAsBytesSync());
      },
    );

    test('a copy that names a replaced scene shows the new one', () async {
      final a = newPhone();
      a.store.value = CollectionState(
        entries: richEntries(),
        settings: const AppSettings(scenery: 'ink-aurora-curtains'),
        loaded: true,
      );

      final b = newPhone();
      await b.service.apply(await b.service.inspect(await a.service.export()));

      final settings = b.store.value.settings;
      expect(SceneSession().current(settings).id, 'pencil-northern-lights');
    });

    test('every setting and every photo field survives the trip', () async {
      final a = newPhone();
      final settings = AppSettings(
        theme: ThemeSetting.light,
        motion: MotionSetting.reduced,
        clear: ClearSetting.clear,
        homeView: HomeView.missing,
        sort: SortOrder.series,
        currency: DisplayCurrency.sek,
        scenery: 'pencil-snowy-pond',
        sceneStyle: SceneStyleSet.both,
        language: 'fi',
        unlockedScenes: const ['porch', 'attic'],
        firstRun: DateTime(2026, 11, 2),
        treatUnlocked: true,
        treatMessageShown: true,
        reviewAsked: true,
      );
      a.store.value = CollectionState(
        entries: {
          'cup': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
          ).withPhoto('photos/cup.webp', 1766000000000, cutout: true),
          'old': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 2),
          ).withPhoto('photos/old.png', 1760000000000),
        },
        settings: settings,
        loaded: true,
      );
      a.addPhoto('cup.webp', [9, 9, 9]);
      a.addPhoto('old.png', [8, 8]);

      final b = newPhone();
      await b.service.apply(await b.service.inspect(await a.service.export()));

      expect(b.store.value.settings, settings);
      for (final id in ['cup', 'old']) {
        final entry = b.store.value.entries[id]!;
        expect(entry, a.store.value.entries[id]);
        // The path in the entry resolves to a file with the same bytes.
        final file = File('${b.documents.path}/${entry.photo}');
        expect(file.existsSync(), isTrue, reason: id);
        expect(
          file.readAsBytesSync(),
          a.photoBytes()[file.uri.pathSegments.last],
        );
      }
      expect(b.store.value.entries['cup']!.photoCutout, isTrue);
      expect(b.store.value.entries['cup']!.photoAt, 1766000000000);
    });

    test(
      'sharing the file is what records a backup, closing the sheet is not',
      () async {
        final status = BackupStatus(now: () => DateTime(2026, 12, 19));
        var sent = false;
        final a = newPhone();
        final service = BackupService(
          store: a.store,
          documents: () async => a.documents,
          temp: () async => a.temp,
          status: status,
          shareFile: (_) async => sent,
        );

        await service.exportAndShare();
        expect(status.lastFileAt, isNull);

        sent = true;
        await service.exportAndShare();
        expect(status.lastFileAt, DateTime(2026, 12, 19));
      },
    );

    test('import replaces what was on the phone, photos included', () async {
      final a = seeded();
      final file = await a.service.export();

      final b = newPhone();
      b.store.value = CollectionState(
        entries: {
          'gone': CollectionEntry(mark: Mark.owned, added: DateTime(2020)),
        },
        loaded: true,
      );
      b.addPhoto('gone.png', [9]);
      b.addPhoto('wish-1.png', [8, 8]);
      await b.service.apply(await b.service.inspect(file));

      expect(b.store.value.entries.keys, a.store.value.entries.keys);
      expect(b.photoBytes().keys, unorderedEquals(a.photoBytes().keys));
      expect(b.photoBytes(), a.photoBytes());
      expect(b.leftovers(), isEmpty);
    });

    test('a pending save does not overwrite the restored collection', () async {
      final a = seeded();
      final file = await a.service.export();
      final b = newPhone();
      b.store.value = const CollectionState(loaded: true);
      b.store.mark('later', Mark.owned); // schedules a save
      await b.service.apply(await b.service.inspect(file));
      await b.store.flush();
      final again = CollectionStore(
        file: CollectionFile(() async => b.documents),
      );
      addTearDown(again.dispose);
      await again.load();
      expect(again.value.entries.keys, a.store.value.entries.keys);
    });
  });

  group('files with a problem change nothing', () {
    late Phone phone;
    late Map<String, CollectionEntry> before;
    late Map<String, List<int>> photosBefore;

    setUp(() {
      phone = seeded();
      before = phone.store.value.entries;
      photosBefore = phone.photoBytes();
    });

    Future<File> pack(String name, void Function(PackWriter w) fill) async {
      final writer = PackWriter();
      fill(writer);
      final out = File('${root.path}/$name');
      await writer.writeTo(out);
      return out;
    }

    Future<void> expectRefused(File file, BackupProblem problem) async {
      await expectLater(
        phone.service.inspect(file),
        throwsA(
          isA<BackupException>().having((e) => e.problem, 'problem', problem),
        ),
      );
      // Even if the user got past the preview, apply refuses and changes nothing.
      await expectLater(
        phone.service.apply(
          BackupPreview(path: file.path, mugs: 0, owned: 0, photos: 0),
        ),
        throwsA(
          isA<BackupException>().having((e) => e.problem, 'problem', problem),
        ),
      );
      expect(phone.store.value.entries, before);
      expect(phone.photoBytes(), photosBefore);
      expect(phone.leftovers(), isEmpty);
      final onDisk = File('${phone.documents.path}/user_data.json');
      expect(onDisk.existsSync(), isFalse);
    }

    Future<File> withDocument(String text) => pack(
      'doc.mkh',
      (w) => w
        ..addBytes('collection.json', utf8.encode(text))
        ..addBytes('photos/new.png', [1]),
    );

    test('a text file is not a pack', () async {
      final file = File('${root.path}/notes.txt')
        ..writeAsStringSync('hello, this is not a backup');
      await expectRefused(file, BackupProblem.notAPack);
    });

    test('an empty file is not a pack', () async {
      final file = File('${root.path}/empty.mkh')..writeAsBytesSync([]);
      await expectRefused(file, BackupProblem.notAPack);
    });

    test('a pack cut off in the middle', () async {
      final good = await phone.service.export();
      final bytes = good.readAsBytesSync();
      final cut = File('${root.path}/cut.mkh');
      // In the photos, in the header, right after the first four bytes, in them.
      for (final left in [bytes.length - 3, 20, 4, 2]) {
        cut.writeAsBytesSync(bytes.sublist(0, left));
        await expectRefused(cut, BackupProblem.damaged);
      }
    });

    test('a missing file', () async {
      await expectRefused(
        File('${root.path}/missing.mkh'),
        BackupProblem.unreadable,
      );
    });

    test('a pack with no collection.json', () async {
      final file = await pack(
        'nocol.mkh',
        (w) => w.addBytes('photos/a.png', [1]),
      );
      await expectRefused(file, BackupProblem.noCollection);
    });

    test('a collection.json that is not JSON', () async {
      await expectRefused(
        await withDocument('{ not json'),
        BackupProblem.badCollection,
      );
    });

    test('a collection.json that is not valid UTF-8', () async {
      final file = await pack(
        'bytes.mkh',
        (w) => w.addBytes('collection.json', [0xff, 0xfe, 0xfd]),
      );
      await expectRefused(file, BackupProblem.badCollection);
    });

    test('a collection.json that is a list', () async {
      await expectRefused(
        await withDocument('[1,2]'),
        BackupProblem.badCollection,
      );
    });

    test('a collection.json with no or a bad schema', () async {
      await expectRefused(
        await withDocument('{"entries":{}}'),
        BackupProblem.badCollection,
      );
      await expectRefused(
        await withDocument('{"schema":"1","entries":{}}'),
        BackupProblem.badCollection,
      );
      await expectRefused(
        await withDocument('{"schema":0,"entries":{}}'),
        BackupProblem.badCollection,
      );
    });

    test('a collection.json from a newer app', () async {
      await expectRefused(
        await withDocument(
          '{"schema":${CollectionStore.schema + 1},"entries":{}}',
        ),
        BackupProblem.newerVersion,
      );
    });
  });

  group('"Lines and letters" and a copy', () {
    /// Brings [settings] (as the copy's JSON) onto a phone set to Clear.
    Future<ClearSetting> bringBack(Map<String, dynamic>? settings) async {
      final pack = File('${root.path}/old.mkh');
      final writer = PackWriter()
        ..addBytes(
          BackupService.collectionEntry,
          utf8.encode(
            jsonEncode({
              'schema': CollectionStore.schema,
              'entries': <String, Object>{},
              'settings': ?settings,
            }),
          ),
        );
      await writer.writeTo(pack);
      final phone = newPhone();
      phone.store.value = const CollectionState(
        settings: AppSettings(clear: ClearSetting.clear),
        loaded: true,
      );
      await phone.service.apply(await phone.service.inspect(pack));
      return phone.store.value.settings.clear;
    }

    test('a copy made before the setting keeps the look', () async {
      final old = const AppSettings(theme: ThemeSetting.dark).toJson()
        ..remove('clear');
      expect(await bringBack(old), ClearSetting.clear);
    });

    test('a copy with no settings at all keeps the look', () async {
      expect(await bringBack(null), ClearSetting.clear);
    });

    test('a copy that names a look brings it', () async {
      expect(await bringBack({'clear': 'system'}), ClearSetting.system);
      expect(await bringBack({'clear': 'normal'}), ClearSetting.normal);
    });
  });

  group('"No thanks" to the mug pictures and a copy', () {
    for (final (name, onPhone, inCopy, after) in [
      ('the phone said no', true, false, true),
      ('the copy said no', false, true, true),
      ('neither said no', false, false, false),
    ]) {
      test('$name, and Undo gives back what there was', () async {
        final from = newPhone();
        from.store.value = CollectionState(
          settings: AppSettings(picturesOfferDismissed: inCopy),
          loaded: true,
        );
        final file = await from.service.export();

        final phone = newPhone();
        // Saved, so that there is something for Undo to bring back.
        phone.store.updateSettings(
          (s) => s.copyWith(
            theme: ThemeSetting.dark,
            picturesOfferDismissed: onPhone,
          ),
        );
        await phone.store.flush();
        final replaced = await phone.service.apply(
          await phone.service.inspect(file),
        );
        expect(phone.store.value.settings.picturesOfferDismissed, after);
        expect(phone.store.value.settings.theme, ThemeSetting.system);

        await phone.service.restoreSetAside(replaced);
        expect(phone.store.value.settings.picturesOfferDismissed, onPhone);
        expect(phone.store.value.settings.theme, ThemeSetting.dark);
      });
    }
  });

  group('owned since in a backup', () {
    test('every kind survives export and import, added stays', () async {
      final a = newPhone();
      a.store.value = CollectionState(
        entries: {
          'exact': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 3),
            since: OwnedSince.exact(DateTime(2011, 4, 5)),
          ),
          'year': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 3),
            since: const OwnedSince.inYear(1998),
          ),
          'unknown': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 3),
            since: const OwnedSince.unknown(),
          ),
          'app': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 3),
          ),
        },
        loaded: true,
      );
      final file = await a.service.export();
      final reader = await PackReader.open(file);
      final doc = jsonDecode(
        utf8.decode(await reader.readBytes('collection.json')),
      ) as Map<String, dynamic>;
      expect(doc['schema'], 2);
      expect(doc['entries']['exact']['ownedSince'], '2011-04-05');
      expect(doc['entries']['year']['ownedSince'], '1998');
      expect(doc['entries']['unknown']['ownedSince'], 'unknown');
      expect(doc['entries']['app'].containsKey('ownedSince'), isFalse);

      final b = newPhone();
      await b.service.apply(await b.service.inspect(file));
      expect(b.store.value.entries, a.store.value.entries);
      expect(b.store.value.entryOf('exact')!.added, DateTime(2026, 12, 3));
    });

    test('a backup made before the field imports, dates kept', () async {
      final doc = jsonEncode({
        'schema': 1,
        'entries': {
          'old': {'mark': 'owned', 'added': '2026-12-01', 'duplicates': 0},
        },
      });
      final out = File('${root.path}/schema1.mkh');
      await (PackWriter()..addBytes('collection.json', utf8.encode(doc)))
          .writeTo(out);
      final phone = newPhone();
      await phone.service.apply(await phone.service.inspect(out));
      final e = phone.store.value.entryOf('old')!;
      expect(e.added, DateTime(2026, 12, 1));
      expect(e.since, const OwnedSince.app());
      expect(e.since.sortDate(e.added), DateTime(2026, 12, 1));
    });
  });

  group('old and odd but readable files', () {
    test('a collection from before currency and notes imports', () async {
      final doc = jsonEncode({
        'schema': 1,
        'entries': {
          'old-mug': {
            'mark': 'owned',
            'value': 20,
            'duplicates': 1,
            'added': '2026-12-01',
          },
          'broken': {'mark': 'nonsense'},
        },
      });
      final out = File('${root.path}/old.mkh');
      await (PackWriter()..addBytes('collection.json', utf8.encode(doc)))
          .writeTo(out);
      final phone = newPhone();
      final preview = await phone.service.inspect(out);
      expect(preview.mugs, 1);
      await phone.service.apply(preview);
      final entry = phone.store.value.entries['old-mug']!;
      expect(entry.value, 20);
      expect(entry.currency, 'EUR');
      expect(entry.note, isNull);
      expect(phone.store.value.settings, const AppSettings());
    });

    test('only photos/<id>.png are restored, the rest is skipped', () async {
      final doc = jsonEncode({'schema': 1, 'entries': {}});
      final out = File('${root.path}/odd.mkh');
      await (PackWriter()
            ..addBytes('collection.json', utf8.encode(doc))
            ..addBytes('photos/ok.png', [1])
            ..addBytes('photos/sub/deep.png', [2])
            ..addBytes('photos/pic.jpg', [3])
            ..addBytes('photos/.png', [4])
            ..addBytes('other/x.png', [5])
            ..addBytes('notes.txt', [6]))
          .writeTo(out);
      final phone = newPhone();
      final preview = await phone.service.inspect(out);
      expect(preview.photos, 1);
      await phone.service.apply(preview);
      expect(phone.photoBytes(), {
        'ok.png': [1],
      });
    });

    test('photos in both formats are backed up and restored', () async {
      final a = newPhone()
        ..addPhoto('old-mug.png', [1, 1, 1])
        ..addPhoto('new-mug.webp', [2, 2])
        ..addPhoto('half.webp.part', [9])
        ..addPhoto('notes.txt', [8]);
      for (final path in ['photos/old-mug.png', 'photos/new-mug.webp']) {
        final id = path.substring(7, 14);
        a.store.mark(id, Mark.owned);
        a.store.setPhoto(id, path, at: 1);
      }
      final file = await a.service.export();
      final reader = await PackReader.open(file);
      expect(
        reader.names.where((n) => n.startsWith('photos/')),
        unorderedEquals(['photos/old-mug.png', 'photos/new-mug.webp']),
      );
      final b = newPhone();
      final preview = await b.service.inspect(file);
      expect(preview.photos, 2);
      await b.service.apply(preview);
      expect(b.photoBytes(), {
        'old-mug.png': [1, 1, 1],
        'new-mug.webp': [2, 2],
      });
    });

    test('the photo of a removed mug is not in the backup', () async {
      final a = newPhone()
        ..addPhoto('kept.webp', [1])
        ..addPhoto('kept.orig.webp', [2])
        ..addPhoto('removed.webp', [3]);
      a.store.mark('kept', Mark.owned);
      a.store.setPhoto('kept', 'photos/kept.webp', at: 1);
      final reader = await PackReader.open(await a.service.export());
      expect(reader.names, [
        'collection.json',
        'photos/kept.orig.webp',
        'photos/kept.webp',
      ]);
    });

    test('isPhotoEntry', () {
      expect(BackupService.isPhotoEntry('photos/a.webp'), isTrue);
      expect(BackupService.isPhotoEntry('photos/.webp'), isFalse);
      expect(BackupService.isPhotoEntry('photos/a/b.webp'), isFalse);
      expect(BackupService.isPhotoEntry('photos/a.webp.part'), isFalse);
      expect(BackupService.isPhotoEntry('photos/a.png'), isTrue);
      expect(BackupService.isPhotoEntry('photos/a.b.png'), isTrue);
      expect(BackupService.isPhotoEntry('photos/.png'), isFalse);
      expect(BackupService.isPhotoEntry('photos/a/b.png'), isFalse);
      expect(BackupService.isPhotoEntry('photos/a.PNG'), isFalse);
      expect(BackupService.isPhotoEntry('x/a.png'), isFalse);
    });
  });

  test('a failed write puts the old photos and collection back', () async {
    final a = seeded();
    final file = await a.service.export();

    final documents = Directory('${root.path}/broken/documents')
      ..createSync(recursive: true);
    final b = Phone(
      Directory('${root.path}/broken'),
      file: _BrokenFile(() async => documents),
    );
    phones.add(b);
    b.store.value = CollectionState(
      entries: {
        'keep': CollectionEntry(mark: Mark.owned, added: DateTime(2020)),
      },
      loaded: true,
    );
    b.addPhoto('keep.png', [5, 5]);

    final preview = await b.service.inspect(file);
    await expectLater(
      b.service.apply(preview),
      throwsA(isA<BackupException>()),
    );
    expect(b.store.value.entries.keys, ['keep']);
    expect(b.photoBytes(), {
      'keep.png': [5, 5],
    });
    expect(b.leftovers(), isEmpty);
  });
}
