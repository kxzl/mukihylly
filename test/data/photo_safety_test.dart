// The user's own photos cannot be taken again. These tests pin down that no
// path loses one: the PNG goes only after a saved collection points at the
// WebP, a retake is never overwritten by a conversion, and a backup or an
// import never meets a half-done switch (review of PR 143).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_migrator.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// Makes a "WebP" a tenth of the PNG's length whose bytes are the PNG's first
/// byte, so a test can tell which photo a file holds. [gate] runs inside the
/// encoder: the moment "in the middle of a conversion".
class _Enc extends PhotoEncoder {
  _Enc({this.gate, this.make = _tenth});

  Future<void> Function(int call)? gate;
  final Uint8List? Function(Uint8List png) make;
  int calls = 0;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    final n = ++calls;
    await gate?.call(n);
    return make(png);
  }
}

Uint8List? _tenth(Uint8List png) =>
    Uint8List.fromList(List.filled(png.length ~/ 10, png.first));

Future<bool> _ok(Uint8List webp, Uint8List source) async => true;
Future<bool> _bad(Uint8List webp, Uint8List source) async => false;

/// A collection file whose writes can be made to fail (a full disk).
class _FlakyFile extends CollectionFile {
  const _FlakyFile(super.documents, this.state);

  final _Flaky state;

  @override
  Future<void> write(String text) async {
    if (state.failing) throw const FileSystemException('disk full');
    await super.write(text);
  }
}

class _Flaky {
  bool failing = false;
}

/// A store that runs [between] just before the second delete of a mug, as an
/// import that ends at that moment would.
class _ImportBetween extends PhotoStore {
  _ImportBetween(super.documents, this.between);

  final void Function() between;
  int calls = 0;

  @override
  Future<bool> deleteAtIf(String path, bool Function() safe) {
    if (++calls == 2) between();
    return super.deleteAtIf(path, safe);
  }
}

CollectionEntry _owned(String photo, {int at = 42}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime.utc(2026, 1, 1),
  photo: photo,
  photoAt: at,
);

Directory _copy(Directory from) {
  final to = Directory.systemTemp.createTempSync('snapshot');
  for (final e in from.listSync(recursive: true)) {
    final rel = e.path.substring(from.path.length);
    if (e is Directory) {
      Directory('${to.path}$rel').createSync(recursive: true);
    } else if (e is File) {
      File('${to.path}$rel')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(e.readAsBytesSync());
    }
  }
  return to;
}

void main() {
  late Directory docs;
  late _Flaky flaky;
  final extraDirs = <Directory>[];

  setUp(() {
    docs = Directory.systemTemp.createTempSync('photo_safety');
    flaky = _Flaky();
  });
  tearDown(() {
    docs.deleteSync(recursive: true);
    for (final d in extraDirs) {
      if (d.existsSync()) d.deleteSync(recursive: true);
    }
    extraDirs.clear();
  });

  CollectionFile fileOf(Directory d) => _FlakyFile(() async => d, flaky);

  /// A store on [dir] (default: the main folder) with the real 500 ms delay,
  /// holding [entries] and with that state already on disk, as a last run left
  /// it.
  Future<CollectionStore> storeWith(
    Map<String, CollectionEntry> entries, {
    Directory? dir,
  }) async {
    final d = dir ?? docs;
    final file = fileOf(d);
    final store = CollectionStore(file: file);
    addTearDown(store.dispose);
    store.value = CollectionState(entries: entries, loaded: true);
    await CollectionFile(() async => d)
        .write(CollectionStore.encode(store.value));
    return store;
  }

  Future<CollectionStore> reload(Directory d) async {
    final store = CollectionStore(file: CollectionFile(() async => d));
    addTearDown(store.dispose);
    await store.load();
    return store;
  }

  File photoFile(String path, [Directory? d]) =>
      File('${(d ?? docs).path}/$path');

  void put(String path, int byte, {int length = 1000, Directory? dir}) {
    final f = photoFile(path, dir)..parent.createSync(recursive: true);
    f.writeAsBytesSync(List.filled(length, byte));
  }

  /// Every entry of the collection as saved in [d] has its file.
  void expectAllResolve(CollectionStore store, Directory d) {
    for (final e in store.value.entries.entries) {
      final p = e.value.photo;
      if (p == null) continue;
      expect(
        photoFile(p, d).existsSync(),
        isTrue,
        reason: '${e.key} points at $p, which is gone',
      );
    }
  }

  PhotoStore photosOf(PhotoEncoder? enc) =>
      PhotoStore(docs, encoder: enc, verify: _ok);

  group('M1: a kill never leaves the saved collection on a deleted PNG', () {
    test(
      'at every encode the saved file resolves, and so after a kill',
      () async {
        final ids = ['a1', 'b2', 'c3', 'd4', 'e5'];
        for (final id in ids) {
          put('photos/$id.png', 1);
        }
        final store = await storeWith({
          for (final id in ids) id: _owned('photos/$id.png'),
        });
        Directory? snapshot;
        final enc = _Enc(
          gate: (n) async {
            // What a kill right now would leave on disk must be consistent.
            final killed = _copy(docs);
            extraDirs.add(killed);
            final after = await reload(killed);
            expectAllResolve(after, killed);
            if (n == 4) snapshot = killed;
          },
        );
        final moved = await PhotoMigrator(
          collection: store,
          photos: photosOf(enc),
          batch: 2,
        ).run();
        expect(moved, 5);
        // Done: saved, on WebP, no PNG left.
        final done = await reload(docs);
        for (final id in ids) {
          expect(done.value.entries[id]!.photo, 'photos/$id.webp');
          expect(photoFile('photos/$id.png').existsSync(), isFalse);
        }
        // The kill in the middle: restart, finish, every photo still resolves.
        final killed = await reload(snapshot!);
        expectAllResolve(killed, snapshot!);
        final again = await PhotoMigrator(
          collection: killed,
          photos: PhotoStore(snapshot!, encoder: _Enc(), verify: _ok),
        ).run();
        expect(again, greaterThan(0));
        expectAllResolve(killed, snapshot!);
      },
    );

    test('a collection that cannot be saved keeps every PNG', () async {
      for (final id in ['a1', 'b2', 'c3']) {
        put('photos/$id.png', 1);
      }
      final store = await storeWith({
        for (final id in ['a1', 'b2', 'c3']) id: _owned('photos/$id.png'),
      });
      flaky.failing = true; // disk full
      await PhotoMigrator(
        collection: store,
        photos: photosOf(_Enc()),
        batch: 2,
      ).run();
      for (final id in ['a1', 'b2', 'c3']) {
        expect(photoFile('photos/$id.png').existsSync(), isTrue);
      }
      // What is on disk is the old collection, and it resolves.
      expectAllResolve(await reload(docs), docs);
      // Space comes back: the next start finishes, PNGs go after the save.
      flaky.failing = false;
      final restarted = await reload(docs);
      final migrator = PhotoMigrator(
        collection: restarted,
        photos: photosOf(_Enc()),
      );
      await migrator.run();
      final saved = await reload(docs);
      for (final id in ['a1', 'b2', 'c3']) {
        expect(saved.value.entries[id]!.photo, 'photos/$id.webp');
        expect(photoFile('photos/$id.png').existsSync(), isFalse);
      }
    });
  });

  group('self-heal', () {
    test('a link to a missing PNG moves to the WebP next to it', () async {
      // What the first build of this change left after a kill.
      put('photos/alpha.webp', 7, length: 100);
      final store = await storeWith({'alpha': _owned('photos/alpha.png')});
      final moved = await PhotoMigrator(
        collection: store,
        photos: PhotoStore(docs), // no encoder: still heals
      ).run();
      expect(moved, 0);
      expect(store.value.entries['alpha']!.photo, 'photos/alpha.webp');
      expect(store.value.entries['alpha']!.photoAt, 42);
      // And it is saved, not only in memory.
      expect(
        (await reload(docs)).value.entries['alpha']!.photo,
        'photos/alpha.webp',
      );
    });

    test('a link to a missing WebP moves back to the PNG', () async {
      put('photos/alpha.png', 1);
      final store = await storeWith({'alpha': _owned('photos/alpha.webp')});
      await PhotoMigrator(collection: store, photos: PhotoStore(docs)).heal();
      expect(store.value.entries['alpha']!.photo, 'photos/alpha.png');
    });

    test('a link with no file at all is left alone', () async {
      final store = await storeWith({'alpha': _owned('photos/alpha.png')});
      await PhotoMigrator(collection: store, photos: PhotoStore(docs)).heal();
      expect(store.value.entries['alpha']!.photo, 'photos/alpha.png');
    });

    test('a PNG left next to a WebP goes only after a checked save', () async {
      put('photos/alpha.webp', 7, length: 100);
      put('photos/alpha.png', 1);
      final store = await storeWith({'alpha': _owned('photos/alpha.webp')});
      final migrator = PhotoMigrator(
        collection: store,
        photos: PhotoStore(docs),
      );
      store.setNote('alpha', 'unsaved'); // a change the disk does not have yet
      flaky.failing = true;
      await migrator.heal();
      expect(photoFile('photos/alpha.png').existsSync(), isTrue);
      flaky.failing = false;
      await migrator.heal();
      expect(photoFile('photos/alpha.png').existsSync(), isFalse);
      expect(photoFile('photos/alpha.webp').existsSync(), isTrue);
    });

    test('temporary files of a crash are removed, photos are not', () async {
      put('photos/alpha.webp', 7, length: 100);
      put('photos/alpha.webp.part', 7, length: 50);
      put('photos/beta.webp.migrating', 7, length: 50);
      final store = await storeWith({'alpha': _owned('photos/alpha.webp')});
      await PhotoMigrator(collection: store, photos: PhotoStore(docs)).run();
      expect(
        Directory('${docs.path}/photos')
            .listSync()
            .map((e) => e.uri.pathSegments.last)
            .toList(),
        ['alpha.webp'],
      );
    });
  });

  group('M2: a retake keeps the old photo until the new one is saved', () {
    late PhotoStore store;
    late CollectionStore collection;

    setUp(() async {
      put('photos/alpha.png', 1);
      collection = await storeWith({'alpha': _owned('photos/alpha.png')});
      store = photosOf(_Enc());
    });

    Future<String?> keep({bool record = true}) => store.keep(
      'alpha',
      Uint8List.fromList(List.filled(1000, 2)),
      record: (path) =>
          record && collection.setPhoto('alpha', path, at: 99, cutout: true),
      flush: collection.flushChecked,
    );

    test('after the checked save the old PNG goes', () async {
      expect(await keep(), 'photos/alpha.webp');
      expect(photoFile('photos/alpha.png').existsSync(), isFalse);
      final saved = await reload(docs);
      expect(saved.value.entries['alpha']!.photo, 'photos/alpha.webp');
      expectAllResolve(saved, docs);
    });

    test(
      'with a failed save the old PNG stays, and a kill loses nothing',
      () async {
        flaky.failing = true;
        expect(await keep(), 'photos/alpha.webp');
        expect(photoFile('photos/alpha.png').existsSync(), isTrue);
        // The kill: what is on disk is the old collection on the old file.
        final saved = await reload(docs);
        expect(saved.value.entries['alpha']!.photo, 'photos/alpha.png');
        expectAllResolve(saved, docs);
      },
    );

    test('an entry that did not take the path keeps both files', () async {
      expect(await keep(record: false), isNull);
      expect(photoFile('photos/alpha.png').existsSync(), isTrue);
      expect(collection.value.entries['alpha']!.photo, 'photos/alpha.png');
    });

    test('setPhoto says no for a mug that is not owned', () async {
      expect(
        collection.setPhoto('nobody', 'photos/nobody.webp', at: 1),
        isFalse,
      );
      expect(collection.setPhoto('alpha', '../x.webp', at: 1), isFalse);
      expect(collection.setPhoto('alpha', 'photos/alpha.webp', at: 1), isTrue);
      expect(collection.canSetPhoto('nobody', 'photos/nobody.png'), isFalse);
    });
  });

  group(
    'M3: a retake and a conversion of one mug never overwrite each other',
    () {
      test('a retake started during the conversion wins', () async {
        put('photos/alpha.png', 1);
        final collection = await storeWith({
          'alpha': _owned('photos/alpha.png'),
        });
        final user = photosOf(_Enc());
        Future<String?>? retake;
        // The moment "in the middle": the user keeps a new photo to the same
        // path (photos/alpha.webp) through the store; it waits for the lock.
        final enc = _Enc(
          gate: (n) async {
            retake = user.keep(
              'alpha',
              Uint8List.fromList(List.filled(1000, 2)),
              record: (p) => collection.setPhoto('alpha', p, at: 99),
              flush: collection.flushChecked,
            );
            await Future<void>.delayed(const Duration(milliseconds: 20));
          },
        );
        await PhotoMigrator(
          collection: collection,
          photos: photosOf(enc),
        ).run();
        await retake;
        final entry = collection.value.entries['alpha']!;
        expect(entry.photo, 'photos/alpha.webp');
        expect(entry.photoAt, 99);
        expect(photoFile('photos/alpha.webp').readAsBytesSync().first, 2);
        expect(photoFile('photos/alpha.png').existsSync(), isFalse);
        expect(
          Directory('${docs.path}/photos').listSync().length,
          1,
          reason: 'no temporary file is left',
        );
      });

      test(
        'a retake whose entry is not saved yet is not overwritten',
        () async {
          // The gap the review found: the new WebP is written, the entry still
          // says photos/alpha.png at the old time. The conversion must wait.
          put('photos/alpha.png', 1);
          final collection = await storeWith({
            'alpha': _owned('photos/alpha.png'),
          });
          final enc = _Enc();
          final migrator = PhotoMigrator(
            collection: collection,
            photos: photosOf(enc),
          );
          final inFlush = Completer<void>();
          final release = Completer<void>();
          final retake = photosOf(_Enc()).keep(
            'alpha',
            Uint8List.fromList(List.filled(1000, 2)),
            record: (p) => collection.setPhoto('alpha', p, at: 99),
            flush: () async {
              inFlush.complete();
              await release.future; // slow save, the lock is held
              return collection.flushChecked();
            },
          );
          await inFlush.future;
          final run = migrator.run(); // wants alpha, waits for the lock
          await Future<void>.delayed(const Duration(milliseconds: 30));
          release.complete();
          await retake;
          expect(await run, 0, reason: 'the entry is no longer the one it saw');
          expect(photoFile('photos/alpha.webp').readAsBytesSync().first, 2);
          expect(collection.value.entries['alpha']!.photoAt, 99);
          expect(enc.calls, 0, reason: 'nothing was even encoded');
        },
      );

      test(
        'the lock queues work of one mug and lets other mugs pass',
        () async {
          final store = PhotoStore(docs);
          final order = <String>[];
          final first = Completer<void>();
          final a = store.locked('alpha', () async {
            order.add('a1');
            await first.future;
            order.add('a2');
          });
          final b = store.locked('alpha', () async => order.add('b'));
          await store.locked('beta', () async => order.add('other'));
          expect(order, ['a1', 'other']);
          first.complete();
          await Future.wait([a, b]);
          expect(order, ['a1', 'other', 'a2', 'b']);
        },
      );
    },
  );

  group('S1 and S2: a backup export or import and the migrator', () {
    late Directory temp;

    BackupService service(CollectionStore store, PhotoMigrator migrator) =>
        BackupService(
          store: store,
          documents: () async => docs,
          temp: () async => temp,
          shareFile: (_) async => true,
          migrator: migrator,
        );

    setUp(() {
      temp = Directory.systemTemp.createTempSync('photo_safety_temp');
      extraDirs.add(temp);
    });

    test(
      'an exclusive job waits for the step in flight and holds the next',
      () async {
        put('photos/alpha.png', 1);
        put('photos/beta.png', 1);
        final collection = await storeWith({
          'alpha': _owned('photos/alpha.png'),
          'beta': _owned('photos/beta.png'),
        });
        final inEncode = Completer<void>();
        final release = Completer<void>();
        final enc = _Enc(
          gate: (n) async {
            if (n != 1) return;
            inEncode.complete();
            await release.future;
          },
        );
        final migrator = PhotoMigrator(
          collection: collection,
          photos: photosOf(enc),
        );
        final run = migrator.run();
        await inEncode.future;
        final events = <String>[];
        final job = migrator.exclusive(() async {
          events.add('job:encoded=${enc.calls}');
          await Future<void>.delayed(const Duration(milliseconds: 30));
          events.add('job:encoded=${enc.calls}');
        });
        release.complete();
        await job;
        // The photo in flight finished first; the next one waited for the job.
        expect(events, ['job:encoded=1', 'job:encoded=1']);
        await run;
        expect(enc.calls, greaterThanOrEqualTo(2));
      },
    );

    test('S1: the pack holds every file its collection points at', () async {
      final ids = ['a1', 'b2', 'c3', 'd4'];
      for (final id in ids) {
        put('photos/$id.png', 1);
      }
      final collection = await storeWith({
        for (final id in ids) id: _owned('photos/$id.png'),
      });
      final inEncode = Completer<void>();
      final release = Completer<void>();
      final enc = _Enc(
        gate: (n) async {
          if (n != 2) return;
          inEncode.complete();
          await release.future;
        },
      );
      final migrator = PhotoMigrator(
        collection: collection,
        photos: photosOf(enc),
        batch: 2,
      );
      final backup = service(collection, migrator);
      final run = migrator.run();
      await inEncode.future; // the migrator is half way
      final exporting = backup.export();
      release.complete();
      final file = await exporting;
      await run;
      final reader = await PackReader.open(file);
      final json = jsonDecode(
        utf8.decode(await reader.readBytes(BackupService.collectionEntry)),
      ) as Map;
      for (final e in (json['entries'] as Map).entries) {
        final photo = (e.value as Map)['photo'] as String;
        expect(reader.names, contains(photo), reason: '${e.key}: $photo');
      }
    });

    test(
      'S2: an import during a conversion keeps the imported photo',
      () async {
        // Another phone's backup: alpha with a photo of its own (bytes 5, time 7).
        final other = Directory.systemTemp.createTempSync('photo_safety_other');
        extraDirs.add(other);
        put('photos/alpha.png', 5, dir: other);
        final otherStore = await storeWith({
          'alpha': _owned('photos/alpha.png', at: 7),
        }, dir: other);
        final otherTemp = Directory.systemTemp.createTempSync(
          'photo_safety_ot',
        );
        extraDirs.add(otherTemp);
        final pack = await BackupService(
          store: otherStore,
          documents: () async => other,
          temp: () async => otherTemp,
          shareFile: (_) async => true,
        ).export();
        // This phone: alpha with the old photo (bytes 1, time 42), converting.
        put('photos/alpha.png', 1);
        final collection = await storeWith({
          'alpha': _owned('photos/alpha.png'),
        });
        final inEncode = Completer<void>();
        final release = Completer<void>();
        final enc = _Enc(
          gate: (n) async {
            if (n != 1) return;
            inEncode.complete();
            await release.future;
          },
        );
        final migrator = PhotoMigrator(
          collection: collection,
          photos: photosOf(enc),
        );
        final backup = service(collection, migrator);
        final preview = await backup.inspect(pack);
        final run = migrator.run();
        await inEncode.future;
        final importing = backup.apply(preview);
        release.complete();
        await importing;
        await run;
        await migrator.run(); // the one apply started, if it is still going
        final entry = collection.value.entries['alpha']!;
        expect(entry.photoAt, 7, reason: 'the imported entry');
        final bytes = photoFile(entry.photo!).readAsBytesSync();
        expect(bytes.first, 5, reason: 'the imported photo, not the old one');
        expectAllResolve(await reload(docs), docs);
      },
    );

    test(
      'an imported pack whose photo is in the other format is healed',
      () async {
        final other = Directory.systemTemp.createTempSync('photo_safety_other');
        extraDirs.add(other);
        // Made mid-conversion: the entry says PNG, the pack has only the WebP.
        put('photos/alpha.webp', 5, length: 100, dir: other);
        final otherStore = await storeWith({
          'alpha': _owned('photos/alpha.png', at: 7),
        }, dir: other);
        final otherTemp = Directory.systemTemp.createTempSync(
          'photo_safety_ot',
        );
        extraDirs.add(otherTemp);
        final pack = await BackupService(
          store: otherStore,
          documents: () async => other,
          temp: () async => otherTemp,
          shareFile: (_) async => true,
        ).export();
        final collection = await storeWith({});
        final migrator = PhotoMigrator(
          collection: collection,
          photos: PhotoStore(docs),
        );
        final backup = service(collection, migrator);
        await backup.apply(await backup.inspect(pack));
        expect(collection.value.entries['alpha']!.photo, 'photos/alpha.webp');
        expectAllResolve(await reload(docs), docs);
      },
    );

    test(
      'movePhoto with a save time refuses another photo of the same path',
      () async {
        final collection = await storeWith({
          'alpha': _owned('photos/alpha.png'),
        });
        expect(
          collection.movePhoto(
            'alpha',
            'photos/alpha.png',
            'photos/alpha.webp',
            checkAt: true,
            at: 41,
          ),
          isFalse,
        );
        expect(
          collection.movePhoto(
            'alpha',
            'photos/alpha.png',
            'photos/alpha.webp',
            checkAt: true,
            at: 42,
          ),
          isTrue,
        );
      },
    );
  });

  group('S3: a new photo is WebP only when the WebP is a faithful copy', () {
    test('falls back to the PNG when the check fails', () async {
      final store = PhotoStore(docs, encoder: _Enc(), verify: _bad);
      final path = await store.save('alpha', Uint8List.fromList([1, 2, 3, 4]));
      expect(path, 'photos/alpha.png');
      expect(photoFile(path).readAsBytesSync(), [1, 2, 3, 4]);
    });

    test('falls back to the PNG when the check throws', () async {
      final store = PhotoStore(
        docs,
        encoder: _Enc(),
        verify: (a, b) async => throw StateError('codec'),
      );
      expect(await store.save('alpha', Uint8List(100)), 'photos/alpha.png');
    });

    test('is WebP when the check passes', () async {
      final path = await photosOf(_Enc()).save('alpha', Uint8List(100));
      expect(path, 'photos/alpha.webp');
    });
  });

  group('failures are remembered', () {
    late DateTime now;
    late ConversionFailures failures;

    setUp(() {
      now = DateTime.utc(2026, 12, 19);
      failures = ConversionFailures(File('${docs.path}/failed.json'));
    });

    PhotoMigrator migrator(CollectionStore c, _Enc enc) => PhotoMigrator(
      collection: c,
      photos: photosOf(enc),
      failures: failures,
      now: () => now,
    );

    test('a photo that does not convert is not tried at every start', () async {
      put('photos/alpha.png', 1);
      final enc = _Enc(make: (_) => null);
      final c = await storeWith({'alpha': _owned('photos/alpha.png')});
      await migrator(c, enc).run();
      await migrator(c, enc).run();
      expect(enc.calls, 1);
      expect(c.value.entries['alpha']!.photo, 'photos/alpha.png');
      expect(photoFile('photos/alpha.png').existsSync(), isTrue);
    });

    test('it is tried again after a week', () async {
      put('photos/alpha.png', 1);
      final enc = _Enc(make: (_) => null);
      final c = await storeWith({'alpha': _owned('photos/alpha.png')});
      await migrator(c, enc).run();
      now = now.add(const Duration(days: 6));
      await migrator(c, enc).run();
      expect(enc.calls, 1);
      now = now.add(const Duration(days: 2));
      await migrator(c, enc).run();
      expect(enc.calls, 2);
    });

    test(
      'it is tried again after an app update, and for a new photo',
      () async {
        put('photos/alpha.png', 1);
        final enc = _Enc(make: (_) => null);
        final c = await storeWith({'alpha': _owned('photos/alpha.png')});
        await migrator(c, enc).run();
        // A file written by another attempt version counts for nothing.
        final f = File('${docs.path}/failed.json');
        final json = jsonDecode(f.readAsStringSync()) as Map;
        json['v'] = PhotoMigrator.attemptVersion - 1;
        f.writeAsStringSync(jsonEncode(json));
        await migrator(c, enc).run();
        expect(enc.calls, 2);
        // A retake (another save time) is a new photo.
        c.setPhoto('alpha', 'photos/alpha.png', at: 99);
        await migrator(c, enc).run();
        expect(enc.calls, 3);
      },
    );

    test('a photo that does convert leaves no mark', () async {
      put('photos/alpha.png', 1);
      final c = await storeWith({'alpha': _owned('photos/alpha.png')});
      await migrator(c, _Enc()).run();
      expect(await failures.load(now, const Duration(days: 7)), isEmpty);
    });
  });

  group('files', () {
    test('a failed write leaves no .part file', () async {
      // The target name is a folder with something in it: the rename fails.
      Directory('${docs.path}/photos/alpha.webp').createSync(recursive: true);
      File('${docs.path}/photos/alpha.webp/x').writeAsBytesSync([1]);
      final store = photosOf(_Enc());
      await expectLater(store.save('alpha', Uint8List(100)), throwsA(anything));
      expect(
        Directory('${docs.path}/photos')
            .listSync()
            .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last),
        ['alpha.webp'],
      );
    });

    test(
      'S8: a mug an import brings back is not deleted by the janitor',
      () async {
        put('photos/alpha.png', 1);
        final c = await storeWith({'alpha': _owned('photos/alpha.png')});
        final photos = _ImportBetween(docs, () {
          // The import finishes between the two deletes: alpha is back, with
          // its photo in the other format.
          put('photos/alpha.webp', 7, length: 100);
          c.restore('alpha', _owned('photos/alpha.webp'));
        });
        final janitor = PhotoJanitor(
          collection: c,
          photos: photos,
          grace: const Duration(milliseconds: 10),
        )..start();
        addTearDown(janitor.dispose);
        c.unmark('alpha');
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(photoFile('photos/alpha.png').existsSync(), isFalse);
        expect(
          photoFile('photos/alpha.webp').existsSync(),
          isTrue,
          reason: 'the imported photo stays',
        );
      },
    );

    test('the migrator logs one line per run', () async {
      put('photos/alpha.png', 1);
      put('photos/beta.png', 1);
      final c = await storeWith({
        'alpha': _owned('photos/alpha.png'),
        'beta': _owned('photos/beta.png'),
      });
      final lines = <String>[];
      await PhotoMigrator(
        collection: c,
        photos: photosOf(_Enc(make: (p) => p.first == 1 ? _tenth(p) : null)),
        log: lines.add,
      ).run();
      expect(lines, hasLength(1));
      expect(lines.single, contains('converted 2'));
      expect(lines.single, contains('failed 0'));
      expect(lines.single, isNot(contains('photos/')));
    });

    final comesBack = <String, void Function(CollectionStore)>{
      'the mug is marked again': (c) => c.mark('alpha', Mark.owned),
      'an Undo is on offer': (c) => c.undoHolds.hold('alpha'),
      'another mug has the photo': (c) =>
          c.restore('beta', _owned('photos/alpha.webp')),
    };
    for (final MapEntry(key: name, value: change) in comesBack.entries) {
      test('$name while the janitor waits for the lock: it stays', () async {
        put('photos/alpha.webp', 7, length: 100);
        final c = await storeWith({'alpha': _owned('photos/alpha.webp')});
        final photos = PhotoStore(docs);
        final janitor = PhotoJanitor(
          collection: c,
          photos: photos,
          grace: Duration.zero,
        )..start();
        addTearDown(janitor.dispose);
        final gate = Completer<void>();
        final work = photos.locked('alpha', () => gate.future);
        c.unmark('alpha');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(janitor.pendingMugs, isEmpty, reason: 'it waits for the lock');

        change(c);
        gate.complete();
        await work;
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(photoFile('photos/alpha.webp').existsSync(), isTrue);
      });
    }

    test('the janitor deletes a leftover of the other format too', () async {
      put('photos/alpha.webp', 7, length: 100);
      put('photos/alpha.png', 1);
      final c = await storeWith({'alpha': _owned('photos/alpha.webp')});
      final janitor = PhotoJanitor(
        collection: c,
        photos: PhotoStore(docs),
        grace: const Duration(milliseconds: 10),
      )..start();
      addTearDown(janitor.dispose);
      c.unmark('alpha');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(Directory('${docs.path}/photos').listSync(), isEmpty);
    });
  });

  group('S4: decodesAsImage', () {
    // 8x8 pictures made with Pillow: a red square with the top left quarter
    // transparent (cut), and a fully opaque one; their WebP (q 80); and an
    // opaque WebP of 16x8.
    final cutPng = base64.decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAIUlEQVR4nGNkQAMn5OT+I/OZ0BWgA8oVMKLbSX0rCCoAAPqiBBWdPFdfAAAAAElFTkSuQmCC',
    );
    final opaquePng = base64.decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAFklEQVR4nGM8ISf3nwEPYMInOXwUAAAXJAITh6nqIwAAAABJRU5ErkJggg==',
    );
    final cutWebp = base64.decode(
      'UklGRnQAAABXRUJQVlA4WAoAAAAQAAAABwAABwAAQUxQSA0AAAABDzD/ERHi8P8R/Q94AFZQOCBAAAAAsAEAnQEqCAAIAAFAJiWwAnS6AAQwAAD+8dyPqXQDNvwmrN+frx//YdeDc7+8o/+F3PYgF8X/vYL/3YL/WwAAAA==',
    );
    final opaqueWebp = base64.decode(
      'UklGRjoAAABXRUJQVlA4IC4AAACwAQCdASoIAAgAAUAmJaACdLoABDAAAP7x3I/4DdfFtMv/vYL/3YL/3YL/WwAA',
    );
    final wideWebp = base64.decode(
      'UklGRjoAAABXRUJQVlA4IC4AAACwAQCdASoQAAgAAUAmJaACdLoABDAAAP7x3I/4DdfFtMv/vYL/3YL/3YL/WwAA',
    );

    Future<bool?> check(
      WidgetTester tester,
      Uint8List webp,
      Uint8List source,
    ) => tester.runAsync(() => decodesAsImage(webp, source));

    testWidgets('a real WebP of the same picture passes', (tester) async {
      expect(await check(tester, cutWebp, cutPng), isTrue);
      expect(await check(tester, opaqueWebp, opaquePng), isTrue);
    });

    testWidgets('another size fails', (tester) async {
      expect(await check(tester, wideWebp, opaquePng), isFalse);
    });

    testWidgets('a cut-out that came back opaque fails', (tester) async {
      expect(await check(tester, opaqueWebp, cutPng), isFalse);
    });

    testWidgets('garbage, as the WebP or as the source, fails', (tester) async {
      final junk = Uint8List.fromList([1, 2, 3]);
      expect(await check(tester, junk, cutPng), isFalse);
      expect(await check(tester, cutWebp, junk), isFalse);
    });
  });
}
