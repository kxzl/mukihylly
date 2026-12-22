import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/failing_disk.dart';
import '../helpers/undo_phone.dart';
import '../helpers/wait_for.dart';

/// "Delete these": the user deletes a collection that a copy replaced
/// (`restore_undo_crash_test.dart` has every kill and error).
void main() {
  late UndoPhone phone;
  setUp(() => phone = UndoPhone());
  tearDown(() => phone.dispose());

  /// The first day the user may delete what was kept on 22 December.
  final free = DateTime(2027, 1, 22);

  Future<(CollectionStore, BackupService)> open() async {
    final (store, service) = await phone.open();
    addTearDown(store.dispose);
    return (store, service);
  }

  /// Mugs a and s are kept, those of the copy (b) are in use, on [free].
  Future<(CollectionStore, BackupService, SetAsideCollection)> kept() async {
    phone.seed(['a', 's'], refs: 'MKPR refs of mine');
    final (_, service) = await open();
    await phone.bringBack(
      service,
      await phone.copy('copy', ['b', 's'], refs: 'MKPR refs of copy'),
    );
    phone.now = free;
    final (store, later) = await open();
    return (store, later, (await store.undoable()).single);
  }

  final refused = throwsA(isA<FileSystemException>());

  test('it may go when the day the user is shown is over', () async {
    final (store, service, _) = await kept();
    for (final (now, may) in [
      (DateTime(2026, 12, 23), false),
      (DateTime(2027, 1, 21), false),
      (DateTime(2027, 1, 21, 23, 59), false),
      (free, true),
    ]) {
      phone.now = now;
      final aside = (await store.undoable()).single;
      expect(aside.deletable, may, reason: '$now');
      if (may) continue;
      await expectLater(service.deleteKept(aside), refused, reason: '$now');
    }
    expect((await store.undoable()).single.state.entries.keys, ['a', 's']);
  });

  test('only that collection goes, with its photos and references', () async {
    phone.seed(['a', 's'], refs: 'MKPR refs of mine');
    // One that could not be read before, kept for good.
    phone.put('set_aside/user_data.json.bad', documentOf(['d', 's']));
    phone.put('set_aside/photos.bad/s.webp', 's of d');
    final (_, service) = await open();
    await phone.bringBack(
      service,
      await phone.copy('one', ['b', 's'], refs: 'MKPR refs of one'),
    );
    phone.now = phone.now.add(const Duration(minutes: 5));
    await phone.bringBack(
      service,
      await phone.copy('two', ['c', 's'], refs: 'MKPR refs of two'),
    );
    phone.now = free;
    final (store, later) = await open();
    final before = phone.tree();
    final mine = (await store.undoable()).last;
    expect(mine.state.entries.keys, ['a', 's']);

    await later.deleteKept(mine);

    final its = RegExp(r'\.bad\.2(\.json|/|$)');
    expect(before.keys.where(its.hasMatch), hasLength(5));
    expect(phone.tree(), {
      for (final e in before.entries)
        if (!its.hasMatch(e.key)) e.key: e.value,
    });
    expect((await store.undoable()).single.state.entries.keys, ['b', 's']);
    expect((await store.newestSetAside())!.state.entries.keys, ['d', 's']);
    // The mugs in use can be changed and saved as before.
    store.setNote('c', 'later');
    expect(await store.flushChecked(), isTrue);
  });

  for (final (name, marks) in [
    ('one mug', {'a': Mark.owned}),
    ('only a wishlist', {'a': Mark.wishlist, 's': Mark.wishlist}),
  ]) {
    test('$name: it goes, and the wishlist is not counted as owned', () async {
      phone.put('user_data.json', documentOf([], photos: false));
      final (first, service) = await open();
      marks.forEach(first.mark);
      await phone.bringBack(service, await phone.copy('copy', ['b', 'c']));
      phone.now = free;
      final (store, later) = await open();
      final aside = (await store.undoable()).single;
      expect((
        aside.state.ownedCount,
        aside.state.wishlistIds.length,
      ), name == 'one mug' ? (1, 0) : (0, 2));
      await later.deleteKept(aside);
      expect(await store.undoable(), isEmpty);
      expect(store.value.entries.keys, ['b', 'c']);
    });
  }

  test('twice at once deletes once', () async {
    final (store, service, aside) = await kept();
    final first = service.deleteKept(aside);
    await expectLater(service.deleteKept(aside), throwsException);
    await first;
    await expectLater(service.deleteKept(aside), refused);
    expect(store.value.entries.keys, ['b', 's']);
  });

  test('a clock that is put back before the answer keeps it', () async {
    final (store, service, aside) = await kept();
    expect(aside.deletable, isTrue);
    phone.now = DateTime(2026, 12, 24);
    await expectLater(service.deleteKept(aside), refused);
    expect((await store.undoable()).single.deletable, isFalse);
  });

  test('another collection under the same name stays', () async {
    final (store, service, aside) = await kept();
    await service.restoreSetAside(aside);
    // A swap back and forth can use the name again.
    final path = aside.file.path;
    var now = (await store.undoable()).single;
    for (var i = 0; now.file.path != path && i < 3; i++) {
      await service.restoreSetAside(now);
      now = (await store.undoable()).single;
    }
    expect(now.file.path, path);
    phone.now = DateTime(2027, 6);
    final before = phone.tree();
    await expectLater(service.deleteKept(aside), refused);
    expect(phone.tree(), before);
  });

  test('one kept at the same time that holds something else stays', () async {
    final (_, service, aside) = await kept();
    final other = SetAsideCollection(
      aside.file,
      CollectionState(
        entries: {...aside.state.entries}..remove('s'),
        loaded: true,
      ),
      aside.at,
      until: aside.until,
      deletable: true,
    );
    final before = phone.tree();
    await expectLater(service.deleteKept(other), refused);
    expect(phone.tree(), before);
  });

  test('one that is kept for good is not deleted', () async {
    phone.seed(['a']);
    phone.put('set_aside/user_data.json.bad', documentOf(['d']));
    phone.now = DateTime(2028);
    final (store, service) = await open();
    final aside = (await store.newestSetAside())!;
    expect(aside.deletable, isFalse);
    await expectLater(service.deleteKept(aside), refused);
    expect(await store.newestSetAside(), isNotNull);
  });

  test('not while collections swap', () async {
    final (store, service, aside) = await kept();
    final swapping = service.restoreSetAside(aside);
    await expectLater(
      service.deleteKept(aside),
      throwsA(isA<BackupException>()),
    );
    await swapping;
    expect(store.value.entries.keys, ['a', 's']);
    expect(phone.tree()['photos/a.webp'], 'a of mine');
  });

  test('the queue of the store lets one of a swap and a delete win', () async {
    var swaps = 0;
    for (var i = 0; i < 25; i++) {
      phone.docs.deleteSync(recursive: true);
      phone.docs.createSync();
      phone.now = DateTime(2026, 12, 22, 10);
      final (store, _, aside) = await kept();
      Future<bool> works(Future<void> job) =>
          job.then((_) => true, onError: (_) => false);
      final swapping = works(store.restoreSetAside(aside));
      if (i > 0) await Future<void>.delayed(Duration(microseconds: i * 100));
      final deleted = await works(store.deleteKept(aside));
      final swapped = await swapping;
      expect(deleted, isNot(swapped), reason: 'round $i');
      final files = phone.tree();
      final folder = swapped ? 'photos' : 'set_aside/photos.bad';
      expect(files['$folder/a.webp'], swapped ? 'a of mine' : null);
      expect(files.values, contains('b of copy'));
      expect(store.value.entries.keys, [swapped ? 'a' : 'b', 's']);
      if (swapped) swaps++;
      store.dispose();
    }
    expect(swaps, greaterThan(0));
  });

  test('a swap that begins during a delete waits for its end', () async {
    final (_, _, aside) = await kept();
    final documents = Directory(phone.docs.path);
    final file = _HeldFile(() async => documents);
    final store = CollectionStore(
      file: file,
      saveDelay: const Duration(days: 1),
      now: () => phone.now,
    );
    addTearDown(store.dispose);
    await store.load();
    final deleting = store.deleteKept(aside);
    await file.held.future;
    final swapping = expectLater(store.restoreSetAside(aside), refused);
    await letItNotHappen();
    expect(file.swaps, 0);
    expect(store.readOnly, isFalse);
    file.gate.complete();
    await deleting;
    await swapping;
    expect(store.readOnly, isFalse);
    expect(store.value.entries.keys, ['b', 's']);
    expect(phone.tree()['photos/b.webp'], 'b of copy');
  });

  test('not while a copy is saved to the folder', () async {
    final (store, service, aside) = await kept();
    final status = BackupStatus(now: () => phone.now);
    addTearDown(status.dispose);
    status.setFolder('content://tree/mk', 'Mk');
    final folder = _SlowFolder();
    final auto = AutoCopyService(
      backup: service,
      status: status,
      platform: folder,
      now: () => phone.now,
    );
    final copying = auto.copyNow();
    await expectLater(
      service.deleteKept(aside),
      throwsA(isA<BackupException>()),
    );
    folder.gate.complete();
    expect(await copying, isTrue);
    expect(await store.undoable(), hasLength(1));
    // And the other way round.
    final deleting = service.deleteKept(aside);
    expect(await auto.copyNow(), isFalse);
    await deleting;
    expect(await store.undoable(), isEmpty);
  });

  test('not in a session that saves nothing', () async {
    final (_, _, aside) = await kept();
    final before = phone.tree();
    // The start cannot tell whether a swap is open: the second listing.
    final disk = FailingDisk(DiskFailure.list, 1);
    final (store, service) = await disk.run(phone.open);
    addTearDown(store.dispose);
    expect(store.readOnly, isTrue, reason: disk.where);
    await expectLater(service.deleteKept(aside), refused);
    expect(phone.tree(), before);
  });

  test('what a cut-off delete left goes at the next start, also when '
      'something else is damaged', () async {
    final (store, _, aside) = await kept();
    phone.put('set_aside/user_data.json.bad.7', 'damaged');
    phone.put('set_aside/photos.bad.7/x.webp', 'x');
    // Killed right after the collection file went.
    final disk = FailingDisk(DiskFailure.kill, 1);
    await disk.run(() async {
      final (killed, service) = await phone.open();
      await service.deleteKept((await killed.undoable()).single);
      killed.dispose();
    });
    expect(disk.hit, isTrue);
    expect(aside.file.existsSync(), isFalse);
    expect(await store.undoable(), isEmpty);
    expect(phone.tree().keys, contains('set_aside/photos.bad/a.webp'));

    await open();
    expect(phone.tree().keys.where((k) => k.startsWith('set_aside/')).toSet(), {
      'set_aside/user_data.json.bad.7',
      'set_aside/photos.bad.7/x.webp',
    });
  });

  test('nothing goes because its collection is not there: an app that does '
      'not know the photos folder may have put it back', () async {
    await kept();
    final aside = '${phone.docs.path}/set_aside/user_data.json.bad';
    final inUse = '${phone.docs.path}/user_data.json';
    File(inUse).renameSync('$aside.2');
    File(aside).renameSync(inUse);
    final photos = phone.tree()
      ..removeWhere((k, _) => !k.startsWith('set_aside/photos.bad/'));
    expect(photos, isNotEmpty);

    await open();

    for (final MapEntry(:key, :value) in photos.entries) {
      expect(phone.tree()[key], value);
    }
  });

  test('a collection set aside right after a cut-off delete stays', () async {
    // After the collection file, the photos, the references and the mark.
    final now = phone.now;
    for (var at = 1; at <= 4; at++) {
      phone.now = now;
      await kept();
      final disk = FailingDisk(DiskFailure.kill, at);
      await disk.run(() async {
        final (killed, service) = await phone.open();
        await service.deleteKept((await killed.undoable()).single);
      });
      expect(disk.hit, isTrue);
      phone.put('user_data.json', 'damaged');
      phone.put('photos/x.webp', 'x');

      expect((await open()).$1.keptBadFile, isTrue);
      await open();

      final left = {
        for (final MapEntry(:key, :value) in phone.tree().entries)
          if (key.startsWith('set_aside/')) key.split('/').last: value,
      };
      expect(
        left.values,
        unorderedEquals(['damaged', 'x', 'b of copy', 's of copy']),
        reason: '$at',
      );
      phone.docs.deleteSync(recursive: true);
      phone.docs.createSync();
    }
  });

  test('what an older app set aside under that name stays', () async {
    await kept();
    await FailingDisk(DiskFailure.kill, 1).run(() async {
      final (killed, service) = await phone.open();
      await service.deleteKept((await killed.undoable()).single);
    });
    phone.put('set_aside/user_data.json.bad', 'damaged');

    await open();
    await open();

    expect(phone.tree()['set_aside/user_data.json.bad'], 'damaged');
    expect(phone.tree()['set_aside/photos.bad/a.webp'], 'a of mine');
    expect(phone.tree().keys.where((k) => k.contains('gone')), isEmpty);
  });

  test('the automatic rule still counts after a refused delete', () async {
    final (_, service, aside) = await kept();
    phone.now = DateTime(2026, 12, 24);
    await expectLater(service.deleteKept(aside), refused);
    await phone.useUntil(DateTime(2027, 2, 10));
    final (store, _) = await open();
    expect(await store.undoable(), isEmpty);
  });
}

/// Holds a delete open until [gate], and counts the swaps that begin.
class _HeldFile extends CollectionFile {
  _HeldFile(super.documents);

  final Completer<void> gate = Completer<void>();
  final Completer<void> held = Completer<void>();
  int swaps = 0;

  @override
  Future<void> deleteKept(
    File aside, {
    required DateTime at,
    required DateTime now,
    required bool Function(String document) isSame,
  }) async {
    held.complete();
    await gate.future;
    return super.deleteKept(aside, at: at, now: now, isSame: isSame);
  }

  @override
  Future<File> freeSetAside() {
    swaps++;
    return super.freeSetAside();
  }
}

class _SlowFolder extends FolderCopyPlatform {
  final Completer<void> gate = Completer<void>();

  @override
  bool get supported => true;
  @override
  Future<PickedFolder?> pickFolder() async => null;
  @override
  Future<bool> stillAllowed(String uri) async => true;
  @override
  Future<List<String>> list(String uri) async => const [];
  @override
  Future<void> write(String uri, String name, String path) => gate.future;
  @override
  Future<void> delete(String uri, String name) async {}
  @override
  Future<void> release(String uri) async {}
}
