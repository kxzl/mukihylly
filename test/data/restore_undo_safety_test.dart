import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_migrator.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/scan_adder.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/failing_disk.dart';
import '../helpers/undo_phone.dart';
import '../helpers/wait_for.dart';

/// The findings of the data-loss review of Undo for "Bring a copy back": when
/// a kept collection may go, and what else may touch the files meanwhile.
void main() {
  late UndoPhone phone;
  setUp(() => phone = UndoPhone());
  tearDown(() => phone.dispose());

  /// The person's own mugs a and s are still somewhere, with their photos.
  void expectMineKept([String? reason]) {
    final files = phone.tree();
    expect(
      files.values,
      containsAll(['a of mine', 's of mine']),
      reason: reason,
    );
    expect(
      files.entries.where(
        (e) => e.key.contains('user_data.json') && e.value.contains('of a"'),
      ),
      isNotEmpty,
      reason: reason,
    );
  }

  group('a kept collection stays', () {
    setUp(() => phone.seed(['a', 's']));

    Future<void> bring(List<String> ids, {bool photos = true}) async {
      final (store, service) = await phone.open();
      await phone.bringBack(
        service,
        await phone.copy('copy', ids, photos: photos),
      );
      store.dispose();
    }

    /// Starts now, twice, and says how many collections can be got back.
    Future<int> starts() async {
      (await phone.open()).$1.dispose();
      final (store, _) = await phone.open();
      final n = (await store.undoable()).length;
      store.dispose();
      return n;
    }

    test('when the one that replaced it was damaged, and mugs were marked '
        'since', () async {
      await bring(['b', 'c', 'd']);
      phone.now = DateTime(2027, 2);
      phone.put('user_data.json', '{"schema":2,"entries":{"b":{"ma');
      final (store, _) = await phone.open();
      for (final id in ['one', 'two', 'three']) {
        store
          ..mark(id, Mark.owned)
          ..setNote(id, 'n')
          ..setPhoto(id, 'photos/$id.webp', at: 1);
        phone.put('photos/$id.webp', id);
      }
      await store.flush();
      store.dispose();

      await phone.useUntil(DateTime(2028));
      expect(await starts(), 1);
      expectMineKept();
    });

    test('while the phone has fewer mugs, photos or notes than it', () async {
      await bring(['b']);
      await phone.useUntil(DateTime(2028));
      expect(await starts(), 1);
      expectMineKept();

      // As many mugs, but no photo of one.
      final (store, _) = await phone.open();
      store
        ..mark('c', Mark.owned)
        ..setNote('c', 'n');
      await store.flush();
      store.dispose();
      await phone.useUntil(DateTime(2028, 6));
      expect(await starts(), 1);

      // The link to a photo is not a photo.
      final (again, _) = await phone.open();
      again.setPhoto('c', 'photos/c.webp', at: 1);
      await again.flush();
      again.dispose();
      await phone.useUntil(DateTime(2029));
      expect(await starts(), 1);
      expectMineKept();

      // Now it is as good as the kept one: 30 more days, then the space
      // comes back.
      phone.put('photos/c.webp', 'c');
      await phone.useUntil(phone.now.add(const Duration(days: 20)));
      expect(await starts(), 1);
      await phone.useUntil(phone.now.add(const Duration(days: 20)));
      expect(await starts(), 0);
    });

    test('a wanted mug does not count for one the person has', () async {
      await bring(['b', 'c']);
      final (store, _) = await phone.open();
      store.mark('c', Mark.wishlist);
      await store.flush();
      store.dispose();
      await phone.useUntil(DateTime(2028));
      expect(await starts(), 1);
    });

    test('when a new copy just replaced a small collection', () async {
      await bring(['b']);
      await phone.useUntil(DateTime(2027, 6));
      await bring(['x', 'y', 'z']);
      expect(await starts(), 2);
      expectMineKept();
    });

    test('when the clock was behind as the copy came back', () async {
      phone.now = DateTime(2024);
      await bring(['b', 'c']);
      phone.now = DateTime(2026, 12, 22, 10, 5);
      expect(await starts(), 1);
      // 30 real days, all of them.
      await phone.useUntil(DateTime(2027, 1, 21, 10, 5));
      expect(await starts(), 1);
      expectMineKept();
    });

    test('when the clock was wrong in several ways in a row', () async {
      phone.now = DateTime(1970);
      await bring(['b', 'c']);
      for (final wrong in [DateTime(2024), DateTime(2028), DateTime(2031)]) {
        phone.now = wrong;
        expect(await starts(), 1);
      }
      phone.now = DateTime(2026, 12, 23);
      await phone.useUntil(DateTime(2027, 1, 22));
      expect(await starts(), 1);
      expectMineKept();
    });

    test('when the clock was ahead for one start', () async {
      await bring(['b', 'c']);
      phone.now = DateTime(2030);
      expect(await starts(), 1);
      phone.now = DateTime(2026, 12, 23);
      expect(await starts(), 1);
      await phone.useUntil(DateTime(2027, 1, 21));
      expect(await starts(), 1);
      expectMineKept();
      // The clock is right again: the space comes back in the end.
      await phone.useUntil(DateTime(2027, 2, 10));
      expect(await starts(), 0);
    });

    test('when the clock is 25 days ahead from the next start on', () async {
      await bring(['b', 'c']);
      // One start adds 7 days at most, so 30 real days pass first.
      final day = phone.now.add(const Duration(days: 25));
      for (var real = 0; real < 30; real++) {
        phone.now = day.add(Duration(days: real));
        expect(await starts(), 1, reason: 'after $real real days');
      }
      expectMineKept();
      phone.now = day.add(const Duration(days: 31));
      expect(await starts(), 0);
    });

    test('for the whole of the last day the user was shown', () async {
      // The clock was 10 days ahead, so the count is full before that day.
      phone.now = DateTime(2027, 1, 1, 10);
      await bring(['b', 'c']);
      for (var d = 22; d <= 62; d++) {
        phone.now = DateTime(2026, 12, d, 9);
        expect(await starts(), 1, reason: '${phone.now}');
      }
      phone.now = DateTime(2027, 1, 31, 23, 59);
      expect(await starts(), 1);
      expectMineKept();
      phone.now = DateTime(2027, 2);
      expect(await starts(), 0);
    });

    test('while the phone is too full to count the days', () async {
      await bring(['b', 'c']);
      await FailingDisk(
        DiskFailure.full,
        0,
      ).run(() => phone.useUntil(DateTime(2027, 6)));
      expect(await starts(), 1);
      expectMineKept();
    });
  });

  group('scan references stay with their collection', () {
    test('Undo when the phone had none', () async {
      phone.seed(['a', 's']);
      final (_, service) = await phone.open();
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b'], refs: 'MKPR refs of copy'),
      );
      await service.restoreSetAside(mine);
      final files = phone.tree();
      expect(files, isNot(contains('personal_refs.bin')));
      expect(files.values, contains('MKPR refs of copy'));
    });

    test('Undo to the first after a copy without, then one with', () async {
      phone.seed(['a', 's'], refs: 'MKPR refs of mine');
      final (store, service) = await phone.open();
      await phone.bringBack(service, await phone.copy('one', ['b', 'c']));
      expect(phone.tree()['personal_refs.bin'], 'MKPR refs of mine');
      phone.now = phone.now.add(const Duration(minutes: 5));
      await phone.bringBack(
        service,
        await phone.copy('two', ['d', 'e'], refs: 'MKPR refs of two'),
      );
      expect(phone.tree()['personal_refs.bin'], 'MKPR refs of two');
      await service.restoreSetAside((await store.undoable()).last);
      expect(store.value.entries.keys, ['a', 's']);
      expect(phone.tree()['personal_refs.bin'], 'MKPR refs of mine');

      store.dispose();
      await phone.useUntil(DateTime(2027, 3));
      expect(phone.tree()['personal_refs.bin'], 'MKPR refs of mine');
      expect(phone.tree().keys.where((k) => k.contains('refs.bin.')), isEmpty);
    });
  });

  test('a phone with no photo folder that gets full loses no sight of its '
      'mugs', () async {
    final pack = await phone.copy('copy', ['b']);
    for (var at = 0; ; at++) {
      phone.docs.deleteSync(recursive: true);
      phone.docs.createSync();
      phone.put('user_data.json', documentOf(['a'], photos: false));
      final disk = FailingDisk(DiskFailure.full, at);
      await disk.run(() async {
        final (store, service) = await phone.open();
        try {
          await phone.bringBack(service, pack);
        } on BackupException catch (e) {
          expect(e.problem, BackupProblem.phoneFull, reason: disk.where);
        }
        expect(store.readOnly, isFalse, reason: disk.where);
        store.dispose();
        // Still full.
        final (next, _) = await phone.open();
        expect(next.readOnly, isFalse, reason: disk.where);
        expect(next.value.entries, isNotEmpty, reason: disk.where);
        next.dispose();
      });
      if (!disk.hit) break;
    }
  });

  test('a handle from before never brings back an older state', () async {
    phone.seed(['a', 's']);
    final (store, service) = await phone.open();
    final stale = await phone.bringBack(
      service,
      await phone.copy('one', ['b']),
    );
    await service.restoreSetAside(stale);
    store.setNote('a', 'new note');
    // The same name again, with the new note in it.
    final now = await phone.bringBack(service, await phone.copy('two', ['c']));
    if (now.file.path != stale.file.path) {
      await service.restoreSetAside(now);
      await phone.bringBack(service, await phone.copy('three', ['d']));
    }
    expect(stale.file.readAsStringSync(), contains('new note'));

    await service.restoreSetAside(stale);
    expect(store.value.entries['a']!.note, 'new note');
    store.mark('late', Mark.owned);
    expect(await store.flushChecked(), isTrue);
    expect(phone.tree()['user_data.json'], contains('new note'));
  });

  group('a photo that is being saved while the collections swap', () {
    /// The copy is in use and has mug s without a photo; the kept collection
    /// has its own photo of s.
    Future<(CollectionStore, BackupService, SetAsideCollection)> open() async {
      phone.seed(['a', 's']);
      final (store, service) = await phone.open();
      addTearDown(store.dispose);
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b', 's'], photos: false),
      );
      return (store, service, mine);
    }

    PhotoStore photosWith(PhotoEncoder encoder) => PhotoStore(
      Directory(phone.docs.path),
      encoder: encoder,
      verify: (_, _) async => true,
    );

    void expectApart(CollectionStore store) {
      final files = phone.tree();
      expect(store.value.entries.keys, ['a', 's']);
      expect(files['photos/s.webp'], 's of mine');
      expect(files['photos/a.webp'], 'a of mine');
      expect(store.value.entries['s']!.photoAt, 1);
      expect(store.value.entries['s']!.photoCutout, isFalse);
    }

    /// What the collection of the copy has now for mug s: the new photo.
    void expectPhotoInCopy() {
      final aside = phone.tree().entries.singleWhere(
        (e) => RegExp(r'user_data\.json\.bad(\.\d+)?$').hasMatch(e.key),
      );
      final s = ((jsonDecode(aside.value) as Map)['entries'] as Map)['s'];
      expect((s as Map)['photo'], 'photos/s.webp');
      final folder = aside.key.replaceFirst('user_data.json', 'photos');
      expect(phone.tree()['$folder/s.webp'], 'NEW');
    }

    /// Like [open], with an Undo that has begun and waits in the middle.
    Future<(CollectionStore, Future<void> Function())> swapping() async {
      phone.seed(['a', 's']);
      final documents = Directory(phone.docs.path);
      final file = _HeldFile(() async => documents);
      final store = CollectionStore(
        file: file,
        saveDelay: const Duration(days: 1),
        now: () => phone.now,
      );
      addTearDown(store.dispose);
      await store.load();
      final service = BackupService(
        store: store,
        documents: () async => documents,
        temp: () async => documents,
        run: <T>(job) async => job(),
      );
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b', 's'], photos: false),
      );
      file.gate = Completer<void>();
      final undoing = service.restoreSetAside(mine);
      await file.held.future;
      return (
        store,
        () {
          file.gate!.complete();
          return undoing;
        },
      );
    }

    test('an own photo that begins during the swap is not saved', () async {
      final (store, finish) = await swapping();
      final saving = photosWith(_Now()).keep(
        's',
        Uint8List.fromList([1]),
        current: () => store.canSetPhoto('s', 'photos/s.webp'),
        record: (path) => store.setPhoto('s', path, at: 99),
        flush: store.flushChecked,
      );
      await letItNotHappen();
      await finish();
      expect(await saving, isNull);
      expectApart(store);
    });

    test('other work on a photo that begins during the swap waits', () async {
      final (_, finish) = await swapping();
      final before = phone.tree();
      var ran = false;
      final work = photosWith(_Now()).locked('s', () async => ran = true);
      final saving = photosWith(_Now()).save('b', Uint8List.fromList([1]));
      await letItNotHappen();
      expect(ran, isFalse);
      expect(phone.tree(), before);
      await finish();
      await work;
      await saving;
      expect(ran, isTrue);
    });

    test('a scan', () async {
      final (store, service, mine) = await open();
      final encoder = _Gated();
      final adder = ScanAdder(store: store, photos: photosWith(encoder));
      final saving = adder.attachPhoto(
        ScanAdded(mugId: 's', before: null, copy: false),
        Uint8List.fromList([1]),
      );
      await encoder.started.future;
      final undoing = service.restoreSetAside(mine);
      await letItNotHappen();
      encoder.gate.complete();
      await saving;
      await undoing;
      expectApart(store);
      expectPhotoInCopy();
    });

    test('an own photo', () async {
      final (store, service, mine) = await open();
      final encoder = _Gated();
      final saving = photosWith(encoder).keep(
        's',
        Uint8List.fromList([1]),
        current: () => store.canSetPhoto('s', 'photos/s.webp'),
        record: (path) => store.setPhoto('s', path, at: 99),
        flush: store.flushChecked,
      );
      await encoder.started.future;
      final undoing = service.restoreSetAside(mine);
      await letItNotHappen();
      encoder.gate.complete();
      await saving;
      await undoing;
      expectApart(store);
      expectPhotoInCopy();
    });

    test('a scan whose cut-out is ready after the swap', () async {
      phone.seed(['a', 's']);
      phone.put('user_data.json', documentOf(['a', 's'], photos: false));
      final (store, service) = await phone.open();
      addTearDown(store.dispose);
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b'], photos: false),
      );
      final adder = ScanAdder(store: store, photos: photosWith(_Now()));
      final added = await adder.add('s', null);
      await service.restoreSetAside(mine);
      final before = await store.document();

      await adder.attachPhoto(added, Uint8List.fromList([1]));
      expect(await store.document(), before);
      // Its Undo is about the other collection, too.
      await adder.undo(added);
      expect(await store.document(), before);
    });

    test('the migrator, with no turn of its own for the swap', () async {
      // Both have the same path and save time for s: a copy made of this
      // collection.
      phone.seed(['a', 's']);
      phone.put(
        'user_data.json',
        documentOf(['a', 's']).replaceFirst('s.webp', 's.png'),
      );
      File('${phone.docs.path}/photos/s.webp')
          .renameSync('${phone.docs.path}/photos/s.png');
      final (store, service) = await phone.open();
      addTearDown(store.dispose);
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b', 's'], photos: false),
      );
      phone.put('photos/s.png', 'a long PNG of the copy');
      store.setPhoto('s', 'photos/s.png', at: 1);
      final encoder = _Gated();
      final migrator = PhotoMigrator(
        collection: store,
        photos: photosWith(encoder),
        log: (_) {},
      );
      final running = migrator.run();
      await encoder.started.future;
      final undoing = service.restoreSetAside(mine);
      await letItNotHappen();
      encoder.gate.complete();
      await running;
      await undoing;
      expect(phone.tree()['photos/s.png'], 's of mine');
      expect(phone.tree().keys, isNot(contains('photos/s.webp')));
      expect(store.value.entries['s']!.photo, 'photos/s.png');
    });

    test('the janitor: a photo of the mugs that came back stays', () async {
      phone.seed(['a', 's']);
      final (store, service) = await phone.open();
      addTearDown(store.dispose);
      final mine = await phone.bringBack(
        service,
        await phone.copy('copy', ['b', 's']),
      );
      final janitor = PhotoJanitor(
        collection: store,
        photos: PhotoStore(Directory(phone.docs.path)),
        grace: Duration.zero,
      )..start();
      addTearDown(janitor.dispose);
      // Many times, so the delete falls into every part of the swap.
      var kept = mine;
      for (var i = 0; i < 20; i++) {
        store.unmark('s');
        await Future<void>.delayed(Duration(microseconds: i * 150));
        await service.restoreSetAside(kept);
        await letItNotHappen();
        expectApart(store);
        kept = (await store.undoable()).single;
        await service.restoreSetAside(kept);
        store.mark('s', Mark.owned);
        kept = (await store.undoable()).single;
      }
    });
  });

  test('what is left of another copy stops the next one', () async {
    phone.seed(['a', 's']);
    final pack = await phone.copy('copy', ['b']);
    final disk = FailingDisk(DiskFailure.error, 0);
    await disk.run(() async {
      final (store, service) = await phone.open();
      addTearDown(store.dispose);
      final preview = await service.inspect(pack);
      // It would become the copy's: neither has any of its own.
      Zone.root.run(
        () => phone.put(
          'set_aside/personal_refs.bin.new',
          'MKPR refs of another',
        ),
      );
      await expectLater(
        service.apply(preview),
        throwsA(
          isA<BackupException>().having(
            // The copy is fine: the user must not be told it cannot be read.
            (e) => e.problem,
            'problem',
            BackupProblem.notReplaced,
          ),
        ),
      );
      expect(disk.where, contains('delete personal_refs.bin.new'));
      expect(store.value.entries.keys, ['a', 's']);
      expect(await store.undoable(), isEmpty);
    });
    expectMineKept();
    // The next try works.
    final (store, service) = await phone.open();
    addTearDown(store.dispose);
    await phone.bringBack(service, pack);
    expect(phone.tree()['personal_refs.bin'], isNull);
  });

  test('an old import that cannot be put back is not blamed on the '
      'copy', () async {
    final pack = await phone.copy('copy', ['b']);
    var blocked = 0;
    for (var at = 0; ; at++) {
      phone.docs.deleteSync(recursive: true);
      phone.docs.createSync();
      phone.seed(['a', 's']);
      final (store, _) = await phone.open();
      Directory('${phone.docs.path}/photos')
          .renameSync('${phone.docs.path}/photos.old');
      final disk = FailingDisk(DiskFailure.error, at);
      Object? problem;
      await disk.run(() async {
        final documents = Directory(phone.docs.path);
        final service = BackupService(
          store: store,
          documents: () async => documents,
          temp: () async => documents,
          run: <T>(job) async => job(),
        );
        try {
          await phone.bringBack(service, pack);
        } on BackupException catch (e) {
          problem = e.problem;
        }
      });
      if (disk.where?.startsWith('rename photos.old') ?? false) {
        blocked++;
        expect(problem, BackupProblem.notReplaced);
        expect(store.value.entries.keys, ['a', 's']);
      }
      store.dispose();
      if (!disk.hit) break;
    }
    expect(blocked, 1);
  });

  test(
    'photos of an old import that was cut off never go to the copy',
    () async {
      final pack = await phone.copy('copy', ['b', 's']);
      for (final how in [
        DiskFailure.kill,
        DiskFailure.error,
        DiskFailure.stat,
        DiskFailure.list,
        DiskFailure.read,
      ]) {
        for (var at = 0; ; at++) {
          phone.docs.deleteSync(recursive: true);
          phone.docs.createSync();
          phone.seed(['a', 's']);
          final (store, _) = await phone.open();
          // The start could not put them back.
          Directory('${phone.docs.path}/photos')
              .renameSync('${phone.docs.path}/photos.old');
          final disk = FailingDisk(how, at);
          await disk.run(() async {
            final documents = Directory(phone.docs.path);
            final service = BackupService(
              store: store,
              documents: () async => documents,
              temp: () async => documents,
              run: <T>(job) async => job(),
            );
            try {
              await phone.bringBack(service, pack);
            } on Exception {
              // Said to the user.
            }
          });
          store.dispose();
          final (next, _) = await phone.open();
          final reason = '$how at $at (${disk.where})';
          final mine = next.value.isOwned('a');
          expect(
            phone.tree()['photos/s.webp'],
            mine ? 's of mine' : 's of copy',
            reason: reason,
          );
          final folder = mine ? 'photos' : 'set_aside/photos.bad';
          expect(
            [
              for (final id in ['a', 's']) phone.tree()['$folder/$id.webp'],
            ],
            ['a of mine', 's of mine'],
            reason: reason,
          );
          next.dispose();
          if (!disk.hit) break;
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test('a copy to the folder fails when the kept collections cannot be '
      'listed', () async {
    phone.seed(['a', 's']);
    final (first, service) = await phone.open();
    await phone.bringBack(service, await phone.copy('copy', ['b']));
    first.dispose();
    for (final how in [DiskFailure.list, DiskFailure.stat]) {
      for (var at = 0; ; at++) {
        final disk = FailingDisk(how, at);
        await disk.run(() async {
          final (store, _) = await phone.open();
          store.dispose();
          List<DateTime>? times;
          try {
            times = await store.file.setAsideTimes();
          } on FileSystemException {
            // Said, not taken for "none": the folder keeps its older copies.
          }
          if (times != null) expect(times, hasLength(1), reason: disk.where);
        });
        if (!disk.hit) break;
      }
    }
  });
}

/// Holds a swap open, once [gate] is set, before its first change.
class _HeldFile extends CollectionFile {
  _HeldFile(super.documents);

  Completer<void>? gate;
  final Completer<void> held = Completer<void>();

  @override
  Future<bool> restore(
    File aside, {
    required File to,
    DateTime? undoAt,
    bool byUndo = false,
  }) async {
    final wait = gate;
    if (wait != null) {
      held.complete();
      await wait.future;
    }
    return super.restore(aside, to: to, undoAt: undoAt, byUndo: byUndo);
  }
}

/// Encodes when [gate] opens.
class _Gated extends PhotoEncoder {
  final Completer<void> gate = Completer<void>();
  final Completer<void> started = Completer<void>();

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    if (!started.isCompleted) started.complete();
    await gate.future;
    return Uint8List.fromList('NEW'.codeUnits);
  }
}

class _Now extends PhotoEncoder {
  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async =>
      Uint8List.fromList('NEW'.codeUnits);
}
