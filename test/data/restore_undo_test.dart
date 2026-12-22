import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

import '../helpers/failing_disk.dart';
import '../helpers/wait_for.dart';

/// Undo of "Bring a copy back": what the person had comes back exactly, and
/// what they did since is kept (`restore_undo_crash_test.dart` has the kills).
void main() {
  late Directory root;
  late Directory docs;
  late DateTime now;

  setUp(() {
    root = Directory.systemTemp.createTempSync('restore_undo');
    docs = Directory('${root.path}/docs')..createSync();
    now = DateTime(2026, 12, 22, 10);
  });
  tearDown(() => root.deleteSync(recursive: true));

  void put(String path, String text) => File('${docs.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  String read(String path) => File('${docs.path}/$path').readAsStringSync();
  bool there(String path) =>
      FileSystemEntity.typeSync('${docs.path}/$path') !=
      FileSystemEntityType.notFound;

  /// The photos in use, by name.
  Map<String, String> photos() => {
    for (final f in Directory('${docs.path}/photos').listSync())
      f.uri.pathSegments.last: (f as File).readAsStringSync(),
  };

  /// A new start of the app.
  Future<(CollectionStore, BackupService)> open() async {
    final store = CollectionStore(
      file: CollectionFile(() async => docs),
      saveDelay: const Duration(days: 1),
      now: () => now,
    );
    addTearDown(store.dispose);
    await BackupService.recoverImport(docs);
    await store.load();
    return (
      store,
      BackupService(
        store: store,
        documents: () async => docs,
        temp: () async => Directory('${root.path}/temp'),
        run: <T>(job) async => job(),
      ),
    );
  }

  Future<File> copyOf(List<String> ids, {String name = 'copy'}) async {
    final pack = File('${root.path}/$name.mkh');
    final writer = PackWriter()
      ..addBytes(
        'collection.json',
        utf8.encode(
          jsonEncode({
            'schema': 2,
            'entries': {
              for (final id in ids)
                id: {
                  'mark': 'owned',
                  'added': '2026-11-01',
                  'photo': 'photos/$id.webp',
                  'photoAt': 7,
                },
            },
          }),
        ),
      );
    for (final id in ids) {
      writer.addBytes('photos/$id.webp', '$id of $name'.codeUnits);
    }
    writer.addBytes('refs.bin', 'MKPR refs of $name'.codeUnits);
    await writer.writeTo(pack);
    return pack;
  }

  Future<SetAsideCollection> bringBack(BackupService s, File copy) async =>
      s.apply(await s.inspect(copy));

  /// A collection that uses every field, with two photos of its own.
  Future<(CollectionStore, BackupService)> openRich() async {
    final (store, service) = await open();
    store.value = CollectionState(
      entries: {
        'a': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 3),
          value: 35.5,
          currency: 'NOK',
          duplicates: 2,
          everOwned: true,
          photo: 'photos/a.png',
          photoAt: 42,
          note: 'Gift from Aunt Liisa\nchipped handle',
          since: const OwnedSince.inYear(1999),
          extra: const {
            'futureField': [1, 2],
          },
        ),
        's': CollectionEntry(
          mark: Mark.wishlist,
          added: DateTime(2026),
          photo: 'photos/s.webp',
          photoAt: 43,
        ),
      },
      settings: const AppSettings(
        theme: ThemeSetting.dark,
        sort: SortOrder.year,
        currency: DisplayCurrency.nok,
      ),
      loaded: true,
      unknown: const {
        'lent': {'mark': 'lent', 'to': 'Kari'},
      },
    );
    put('photos/a.png', 'a of mine');
    put('photos/s.webp', 's of mine');
    put('personal_refs.bin', 'MKPR refs of mine');
    return (store, service);
  }

  test('Undo gives back exactly what was there', () async {
    final (store, service) = await openRich();
    final before = await store.document();

    final replaced = await bringBack(service, await copyOf(['b', 's']));
    expect(store.value.entries.keys, ['b', 's']);
    expect(photos(), {'b.webp': 'b of copy', 's.webp': 's of copy'});
    expect(read('personal_refs.bin'), 'MKPR refs of copy');

    await service.restoreSetAside(replaced);

    expect(await store.document(), before);
    expect(read('user_data.json'), before);
    expect(photos(), {'a.png': 'a of mine', 's.webp': 's of mine'});
    expect(read('personal_refs.bin'), 'MKPR refs of mine');
  });

  test('Undo works after the app was closed', () async {
    final (first, service) = await openRich();
    final before = await first.document();
    await bringBack(service, await copyOf(['b']));
    first.dispose();

    final (store, later) = await open();
    final undoable = (await store.undoable()).single;
    expect(undoable.state.entries.keys, ['a', 's']);
    expect(undoable.at, now);
    expect(undoable.until, now.add(CollectionFile.undoKept));
    expect(undoable.byUndo, isFalse);
    // It is not a damaged collection: that row and its notice stay away.
    expect(await store.newestSetAside(), isNull);
    await later.restoreSetAside(undoable);
    // The mugs from the copy are not "the mugs from before the copy".
    expect((await store.undoable()).single.byUndo, isTrue);

    expect(await store.document(), before);
    expect(photos(), {'a.png': 'a of mine', 's.webp': 's of mine'});
  });

  test('the title of a row follows the button that was tapped last', () async {
    final (first, service) = await openRich();
    await bringBack(service, await copyOf(['b']));
    // Undo, "Get them back", Undo: told after a restart, too.
    for (final byUndo in [true, false, true]) {
      await service.restoreSetAside((await first.undoable()).single);
      expect((await first.undoable()).single.byUndo, byUndo);
      final (later, _) = await open();
      expect((await later.undoable()).single.byUndo, byUndo);
    }
    // A mark of the version before this one does not say it.
    final mark = Directory('${docs.path}/set_aside')
        .listSync()
        .whereType<File>()
        .singleWhere((f) => f.path.contains('/undo.bad'));
    final json = jsonDecode(mark.readAsStringSync()) as Map;
    mark.writeAsStringSync(jsonEncode({...json}..remove('byUndo')));
    expect((await first.undoable()).single.byUndo, isTrue);
  });

  test('changes made since are kept, and can be switched back to', () async {
    final (store, service) = await openRich();
    final replaced = await bringBack(service, await copyOf(['b']));
    store.setNote('b', 'written after the copy');
    store.mark('new', Mark.owned);
    put('photos/new.webp', 'new photo');
    store.setPhoto('new', 'photos/new.webp', at: 9);
    // Not saved yet: the Undo saves it first.

    await service.restoreSetAside(replaced);
    expect(store.value.entries.keys, ['a', 's']);
    final kept = (await store.undoable()).single;
    expect(kept.state.entries['b']!.note, 'written after the copy');

    await service.restoreSetAside(kept);
    expect(store.value.entries.keys, ['b', 'new']);
    expect(store.value.entries['b']!.note, 'written after the copy');
    expect(photos(), {'b.webp': 'b of copy', 'new.webp': 'new photo'});
  });

  test('a second copy does not take away the way to the first', () async {
    final (store, service) = await openRich();
    final before = await store.document();
    await bringBack(service, await copyOf(['b'], name: 'wrong'));
    now = now.add(const Duration(minutes: 5));
    await bringBack(service, await copyOf(['c'], name: 'also wrong'));

    final undoable = await store.undoable();
    expect(
      [for (final u in undoable) u.state.entries.keys.join(',')],
      ['b', 'a,s'],
      reason: 'the newest first',
    );
    await service.restoreSetAside(undoable.last);
    expect(await store.document(), before);
    expect(photos(), {'a.png': 'a of mine', 's.webp': 's of mine'});
  });

  test('an Undo that is used up changes nothing', () async {
    final (store, service) = await openRich();
    final replaced = await bringBack(service, await copyOf(['b']));
    await service.restoreSetAside(replaced);
    store.setNote('a', 'a later note');

    await expectLater(
      service.restoreSetAside(replaced),
      throwsA(isA<FileSystemException>()),
    );

    expect(store.readOnly, isFalse);
    expect(store.value.entries['a']!.note, 'a later note');
    expect(await store.flushChecked(), isTrue);
    expect(read('user_data.json'), contains('a later note'));
  });

  test('the janitor leaves the photos that Undo needs', () async {
    final (store, service) = await openRich();
    final janitor = PhotoJanitor(
      collection: store,
      photos: PhotoStore(docs),
      grace: const Duration(milliseconds: 20),
    )..start();
    addTearDown(janitor.dispose);

    final replaced = await bringBack(service, await copyOf(['b']));
    expect(janitor.pendingMugs, {'a', 's'});
    await waitFor(() => janitor.pendingMugs.isEmpty);
    await letItNotHappen();
    await service.restoreSetAside(replaced);
    await waitFor(() => janitor.pendingMugs.isEmpty);
    await letItNotHappen();

    expect(photos(), {'a.png': 'a of mine', 's.webp': 's of mine'});
  });

  group('the space comes back', () {
    /// Starts of the app, a few days apart.
    Future<void> useUntil(DateTime end) async {
      while (now.isBefore(end)) {
        final next = now.add(const Duration(days: 4));
        now = next.isBefore(end) ? next : end;
        (await open()).$1.dispose();
      }
    }

    /// Brings back a copy that holds as much as [openRich] once it has a note
    /// and a price.
    Future<void> bringAsMuch(CollectionStore store, BackupService s) async {
      await bringBack(s, await copyOf(['b', 'c', 'd']));
      store
        ..setNote('b', 'n')
        ..setValue('b', 1);
      await store.flush();
    }

    test('some days after the 30 days, not before', () async {
      final (first, service) = await openRich();
      put(
        'set_aside/user_data.json.bad',
        '{"schema":2,"entries":{"z":{"mark":"owned","added":"2026-12-01"}}}',
      );
      put('set_aside/photos.bad/z.webp', 'z');
      await bringAsMuch(first, service);
      first.dispose();

      await useUntil(DateTime(2027, 1, 28, 9));
      final (second, _) = await open();
      expect(await second.undoable(), hasLength(1));
      expect(there('set_aside/photos.bad.2/a.png'), isTrue);
      second.dispose();

      now = DateTime(2027, 1, 29);
      final (third, _) = await open();
      expect(await third.undoable(), isEmpty);
      expect(
        Directory('${docs.path}/set_aside')
            .listSync()
            .map((f) => f.path.split('/').last)
            .toSet(),
        {'user_data.json.bad', 'photos.bad'},
        reason: 'one with no undo mark stays for good',
      );
      expect(photos().keys, {'b.webp', 'c.webp', 'd.webp'});
    });

    test('not while a damaged collection lies on the phone', () async {
      final (first, service) = await openRich();
      put('set_aside/user_data.json.bad', '{"schema":2, damaged');
      put('set_aside/photos.bad/d.webp', 'd');
      await bringAsMuch(first, service);
      first.dispose();

      await useUntil(DateTime(2028));
      final (store, _) = await open();
      expect(await store.undoable(), hasLength(1));
      expect(there('set_aside/photos.bad.2/a.png'), isTrue);
    });

    test('not while the phone has no mug to show', () async {
      final (first, service) = await openRich();
      await bringBack(service, await copyOf(['b']));
      first.dispose();
      put('user_data.json', 'damaged');

      now = DateTime(2027, 6);
      final (store, _) = await open();
      expect(store.keptBadFile, isTrue);
      expect(await store.undoable(), hasLength(1));
      expect(there('set_aside/photos.bad/a.png'), isTrue);
    });

    test('an undo mark never speaks for another collection', () async {
      final (first, service) = await openRich();
      await bringBack(service, await copyOf(['b']));
      first.dispose();
      // An older app version swapped it and later set another one aside under
      // the same name: it does not know the mark, which stayed.
      put(
        'set_aside/user_data.json.bad',
        '{"schema":2,"entries":{"z":{"mark":"owned","added":"2026-12-01"}}}',
      );

      now = DateTime(2027, 6);
      final (store, _) = await open();
      expect(await store.undoable(), isEmpty);
      expect((await store.newestSetAside())!.state.entries.keys, ['z']);
      expect(there('set_aside/photos.bad/a.png'), isTrue);
    });
  });

  test('a full phone says so and changes nothing', () async {
    final (store, service) = await openRich();
    final before = await store.document();
    final copy = await copyOf(['b']);
    store.setNote('s', 'not saved yet');

    for (var at = 0; at < 4; at++) {
      await FailingDisk(DiskFailure.full, at).run(() async {
        final onDisk = BackupService(
          store: store,
          documents: () async => Directory(docs.path),
          temp: () async => Directory(root.path),
          run: <T>(job) async => job(),
        );
        final preview = await onDisk.inspect(File(copy.path));
        await expectLater(
          onDisk.apply(preview),
          throwsA(
            isA<BackupException>().having(
              (e) => e.problem,
              'problem',
              BackupProblem.phoneFull,
            ),
          ),
        );
      });
      expect(store.readOnly, isFalse);
      expect(photos(), {'a.png': 'a of mine', 's.webp': 's of mine'});
      expect(there('set_aside/photos.new'), isFalse, reason: 'at $at');
    }

    expect(await store.flushChecked(), isTrue);
    expect(read('user_data.json'), isNot(before));
    expect(read('user_data.json'), contains('not saved yet'));
  });

  test('a folder copy at the same time: one waits, none is lost', () async {
    now = DateTime.now();
    final (store, service) = await openRich();
    final status = BackupStatus(now: () => now);
    addTearDown(status.dispose);
    status.setFolder('content://tree/mk', 'Mk');
    final folder = _Folder();
    final auto = AutoCopyService(
      backup: service,
      status: status,
      platform: folder,
      now: () => now,
    );
    final replaced = await bringBack(service, await copyOf(['b']));

    // The folder copy runs first: the Undo is refused and changes nothing.
    final copying = auto.copyNow();
    expect(auto.running, isTrue);
    await expectLater(
      service.restoreSetAside(replaced),
      throwsA(isA<BackupException>()),
    );
    expect(store.value.entries.keys, ['b']);
    expect(await copying, isTrue);

    // The Undo runs first: the folder copy makes none.
    final undoing = service.restoreSetAside(replaced);
    expect(await auto.copyNow(), isFalse);
    await undoing;
    expect(store.value.entries.keys, ['a', 's']);
  });

  test('the folder keeps the copy made earlier the same day', () async {
    now = DateTime.now();
    final (_, service) = await openRich();
    final status = BackupStatus(now: () => now);
    addTearDown(status.dispose);
    status.setFolder('content://tree/mk', 'Mk');
    final folder = _Folder();
    final auto = AutoCopyService(
      backup: service,
      status: status,
      platform: folder,
      now: () => now,
    );
    expect(await auto.copyNow(), isTrue);
    final morning = {...folder.files};

    await bringBack(service, await copyOf(['b']));
    expect(await auto.copyNow(), isTrue);

    expect(folder.files, hasLength(2));
    expect(folder.files[morning.keys.single], morning.values.single);
  });
}

class _Folder extends FolderCopyPlatform {
  final Map<String, List<int>> files = {};

  @override
  bool get supported => true;
  @override
  Future<PickedFolder?> pickFolder() async => null;
  @override
  Future<bool> stillAllowed(String uri) async => true;
  @override
  Future<List<String>> list(String uri) async => [...files.keys];
  @override
  Future<void> write(String uri, String name, String path) async =>
      files[name] = File(path).readAsBytesSync();
  @override
  Future<void> delete(String uri, String name) async => files.remove(name);
  @override
  Future<void> release(String uri) async {}
}
