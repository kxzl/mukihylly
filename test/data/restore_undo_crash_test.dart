import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/failing_disk.dart';

/// Bringing a copy back, its Undo, the end of the time for Undo, and "Delete
/// these", with every kind of failure at every change on disk, and one more at every change of
/// the start after it. Each collection must be there in full with its own
/// photos and scan references, or (the copy only) not at all.
///
/// The second failure is a kill in the middle of a write and, after a kill, a
/// folder that cannot be listed; `CRASH_ALL=1` tries every kind (an hour on a
/// busy computer).
void main() {
  late Directory root;
  late Directory docs;
  late File pack;

  final day = DateTime(2026, 12, 22, 10);

  setUp(() async {
    root = Directory.systemTemp.createTempSync('restore_undo_crash');
    docs = Directory('${root.path}/docs')..createSync();
    pack = File('${root.path}/copy.mkh');
    await (PackWriter()
          ..addBytes('collection.json', utf8.encode(_document(['b', 's'])))
          ..addBytes('photos/b.webp', 'b'.codeUnits)
          ..addBytes('photos/s.webp', 's of b'.codeUnits)
          ..addBytes('refs.bin', _refs('b').codeUnits))
        .writeTo(pack);
  });
  tearDown(() => root.deleteSync(recursive: true));

  void put(String path, String text) => File('${docs.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  /// Mugs a and s, and one damaged collection that was set aside before.
  void seed() {
    docs.deleteSync(recursive: true);
    docs.createSync();
    put('user_data.json', _document(['a', 's']));
    put('photos/a.webp', 'a');
    put('photos/s.webp', 's of a');
    put('personal_refs.bin', _refs('a'));
    put('set_aside/user_data.json.bad', _document(['d', 's']));
    put('set_aside/photos.bad/d.webp', 'd');
    put('set_aside/photos.bad/s.webp', 's of d');
  }

  Map<String, String> tree() => {
    for (final f in docs.listSync(recursive: true).whereType<File>())
      f.path.substring(docs.path.length + 1): f.readAsStringSync(),
  };

  /// One run of the app, from its start to [action].
  Future<FailingDisk> session(
    DiskFailure how,
    int at, {
    Future<void> Function(CollectionStore store, BackupService service)? action,
    DateTime? now,
  }) async {
    final disk = FailingDisk(how, at);
    await disk.run(() async {
      final documents = Directory(docs.path);
      final store = CollectionStore(
        file: CollectionFile(() async => documents),
        saveDelay: const Duration(days: 1),
        retryDelay: const Duration(days: 1),
        now: () => now ?? day,
      );
      final service = BackupService(
        store: store,
        documents: () async => documents,
        temp: () async => documents,
        run: <T>(job) async => job(),
      );
      await BackupService.recoverImport(documents);
      await store.load();
      if (action != null) {
        try {
          await action(store, service);
        } on Exception {
          // The user goes on after a problem: what is saved must stay.
          if (!store.readOnly) store.mark('late', Mark.owned);
          final saved = await store.flushChecked();
          if (saved && store.value.isOwned('late')) lateMark = true;
        }
      }
      store.dispose();
    });
    return disk;
  }

  Future<void> bringBack(CollectionStore store, BackupService service) async =>
      service.apply(await service.inspect(File(pack.path)));

  Future<void> undo(CollectionStore store, BackupService service) async {
    final kept = await store.undoable();
    // The disk could not say: the row is not there this time.
    if (kept.isEmpty) throw const FileSystemException('nothing to undo');
    await service.restoreSetAside(kept.first);
  }

  /// Every collection on disk by its mugs (without [lateMark]): its photos and
  /// scan references. The one in use has the key `now`, too.
  Map<String, Map<String, String>> collections() {
    final files = tree();
    final found = <String, Map<String, String>>{};
    for (final MapEntry(:key, :value) in files.entries) {
      final name = RegExp(r'^(set_aside/)?user_data\.json(\.bad(\.\d+)?)?$')
          .firstMatch(key);
      if (name == null) continue;
      final folder = name[1] ?? '';
      final suffix = name[2] ?? '';
      final mugs = ((jsonDecode(value) as Map)['entries'] as Map).keys
          .where((id) => id != 'late')
          .join(',');
      final its = {
        for (final f in files.entries)
          if (f.key.startsWith('${folder}photos$suffix/'))
            f.key.split('/').last: f.value,
        'refs': files['${folder}personal_refs.bin$suffix'] ?? '',
      };
      expect(found, isNot(contains(mugs)), reason: 'twice: $mugs');
      found[mugs] = its;
      if (folder.isEmpty) found['now'] = {'mugs': mugs};
    }
    return found;
  }

  const a = {'a.webp': 'a', 's.webp': 's of a', 'refs': 'MKPR refs of a'};
  const b = {'b.webp': 'b', 's.webp': 's of b', 'refs': 'MKPR refs of b'};
  const d = {'d.webp': 'd', 's.webp': 's of d', 'refs': ''};

  /// Fails [action] everywhere, then the next start, then starts cleanly twice
  /// and asks [check].
  Future<void> everywhere(
    String name, {
    required Future<void> Function() before,
    required void Function(String reason, {required bool done}) check,
    Future<void> Function(CollectionStore store, BackupService service)? action,
    DateTime? now,
  }) async {
    var runs = 0;
    final all = Platform.environment['CRASH_ALL'] == '1';
    for (final how in DiskFailure.values.skip(1)) {
      final second = all
          ? DiskFailure.values
          : [
              DiskFailure.killTorn,
              if (how == DiskFailure.kill) DiskFailure.list,
            ];
      for (var i = 0; ; i++) {
        var reached = true;
        for (final again in second) {
          for (var j = 0; ; j++) {
            lateMark = false;
            await before();
            final first = await session(how, i, action: action, now: now);
            reached = first.hit;
            final next = await session(again, j, now: now);
            await session(DiskFailure.none, 0, now: now);
            final once = tree();
            await session(DiskFailure.none, 0, now: now);
            final reason =
                '${how.name} at $i (${first.where}), '
                'then ${again.name} at $j (${next.where})';
            expect(tree(), once, reason: 'not settled: $reason');
            for (final part in ['restore.json', '.new']) {
              expect(
                once.keys.where(
                  (k) => k.contains(part) && !k.endsWith('.part'),
                ),
                isEmpty,
                reason: reason,
              );
            }
            if (lateMark) {
              expect(
                once.entries.where(
                  (e) =>
                      e.key.contains('user_data.json') &&
                      !e.key.endsWith('.part') &&
                      e.value.contains('"late"'),
                ),
                isNotEmpty,
                reason: 'a saved mark is lost: $reason',
              );
            }
            check(reason, done: !reached);
            runs++;
            if (!next.hit) break;
          }
        }
        if (!reached) break;
      }
    }
    // The count goes into the report of a change here.
    // ignore: avoid_print
    print('$name: $runs runs');
    expect(runs, greaterThan(50));
  }

  test('bringing a copy back', () async {
    var old = 0;
    var swapped = 0;
    await everywhere(
      'bring back',
      before: () async => seed(),
      action: bringBack,
      check: (reason, {required done}) {
        final all = collections();
        expect(all['a,s'], a, reason: reason);
        expect(all['d,s'], d, reason: reason);
        if (all['now']!['mugs'] == 'b,s') {
          swapped++;
          expect(all['b,s'], b, reason: reason);
        } else {
          old++;
          expect(done, isFalse);
          expect(all['now'], {'mugs': 'a,s'}, reason: reason);
          expect(all.keys, isNot(contains('b,s')), reason: reason);
        }
      },
    );
    expect(old, greaterThan(20));
    expect(swapped, greaterThan(20));
  }, timeout: const Timeout(Duration(minutes: 90)));

  test('undo, with a mug added since', () async {
    var undone = 0;
    await everywhere(
      'undo',
      before: () async {
        seed();
        await session(
          DiskFailure.none,
          0,
          action: (store, service) async {
            await bringBack(store, service);
            store.mark('new', Mark.owned);
            await store.flush();
          },
        );
      },
      action: undo,
      check: (reason, {required done}) {
        final all = collections();
        expect(all['a,s'], a, reason: reason);
        expect(all['b,s,new'], b, reason: reason);
        expect(all['d,s'], d, reason: reason);
        if (all['now']!['mugs'] == 'a,s') {
          undone++;
        } else {
          expect(done, isFalse);
          expect(all['now'], {'mugs': 'b,s,new'}, reason: reason);
        }
      },
    );
    expect(undone, greaterThan(20));
  }, timeout: const Timeout(Duration(minutes: 90)));

  test('the end of the time for Undo', () async {
    await everywhere(
      'end of undo',
      now: DateTime(2027, 1, 30),
      before: () async {
        seed();
        await session(DiskFailure.none, 0, action: bringBack);
        // The app is opened now and then.
        for (final d in [28, 34, 40, 46, 52, 58]) {
          await session(DiskFailure.none, 0, now: DateTime(2026, 12, d));
        }
      },
      check: (reason, {required done}) {
        final all = collections();
        expect(all['now'], {'mugs': 'b,s'}, reason: reason);
        expect(all['b,s'], b, reason: reason);
        expect(all['d,s'], d, reason: reason);
        // Nothing of it stays: the space is free again.
        expect(all.keys, isNot(contains('a,s')), reason: reason);
        expect(
          tree().keys.where((k) => k.contains('.bad.2') || k.contains('undo')),
          isEmpty,
          reason: reason,
        );
      },
    );
  }, timeout: const Timeout(Duration(minutes: 90)));

  test('the user deletes the kept collection', () async {
    var gone = 0;
    var stayed = 0;
    await everywhere(
      'delete',
      now: DateTime(2027, 2, 10),
      before: () async {
        seed();
        await session(DiskFailure.none, 0, action: bringBack);
      },
      action: (store, service) async {
        final kept = await store.undoable();
        if (kept.isEmpty) throw const FileSystemException('no row');
        await service.deleteKept(kept.single);
      },
      check: (reason, {required done}) {
        final all = collections();
        expect(all['now'], {'mugs': 'b,s'}, reason: reason);
        expect(all['b,s'], b, reason: reason);
        expect(all['d,s'], d, reason: reason);
        if (all.containsKey('a,s')) {
          stayed++;
          expect(done, isFalse);
          expect(all['a,s'], a, reason: reason);
        } else {
          gone++;
          expect(
            tree().keys.where(
              (k) => k.contains('.bad.2') || k.contains('undo'),
            ),
            isEmpty,
            reason: reason,
          );
        }
      },
    );
    expect(gone, greaterThan(20));
    expect(stayed, greaterThan(5));
  }, timeout: const Timeout(Duration(minutes: 90)));
}

/// True when a mark made after a failure was saved.
bool lateMark = false;

String _refs(String of) => 'MKPR refs of $of';

/// A collection whose mugs each have the photo `photos/<id>.webp`.
String _document(List<String> ids) => jsonEncode({
  'schema': 2,
  'entries': {
    for (final id in ids)
      id: {
        'mark': 'owned',
        'added': '2026-12-01',
        'note': 'note of $id',
        'photo': 'photos/$id.webp',
        'photoAt': 1,
      },
  },
  'settings': <String, Object?>{},
});
