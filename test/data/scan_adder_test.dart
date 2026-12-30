import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_migrator.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/scan_adder.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_pipeline.dart';

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('adder'));
  tearDown(() => docs.deleteSync(recursive: true));

  group('add without a photo (the live scan)', () {
    test('marks the mug owned and saves no photo yet', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      expect(store.value.isOwned('alpha'), isTrue);
      expect(store.value.entryOf('alpha')!.photo, isNull);
      expect(added.photoSaved, isFalse);
    });

    test('attachPhoto then keeps the cut-out as the mug\'s photo', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      final done = await adder.attachPhoto(added, tinyPng());
      expect(done.photoSaved, isTrue);
      expect(done.mugId, 'alpha');
      final entry = store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.png');
      expect(entry.photoCutout, isTrue);
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isTrue);
      // Undo takes the photo away with the mug.
      await adder.undo(done);
      expect(store.value.entryOf('alpha'), isNull);
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isFalse);
    });

    test('attachPhoto leaves a photo the mug already has', () async {
      final store = fakeCollection(
        entries: {
          'alpha': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            photo: 'photos/old.png',
            photoAt: 1,
          ),
        },
      );
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      expect(added.copy, isTrue);
      final same = await adder.attachPhoto(added, tinyPng());
      expect(identical(same, added), isTrue);
      expect(store.value.entryOf('alpha')!.photo, 'photos/old.png');
    });

    test('attachPhoto after the mug was taken away does nothing', () async {
      final store = fakeCollection();
      final adder = ScanAdder(store: store, photos: PhotoStore(docs));
      final added = await adder.add('alpha', null);
      await adder.undo(added);
      final same = await adder.attachPhoto(added, tinyPng());
      expect(identical(same, added), isTrue);
      expect(store.value.entryOf('alpha'), isNull);
      expect(Directory('${docs.path}/photos').existsSync(), isFalse);
    });
  });

  test('add with a photo still saves it at once', () async {
    final store = fakeCollection();
    final adder = ScanAdder(store: store, photos: PhotoStore(docs));
    final added = await adder.add('alpha', tinyPng());
    expect(added.photoSaved, isTrue);
    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
  });

  group('photos go through the PhotoStore (WebP, lock, checked save)', () {
    final webpBytes = Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 4]);

    PhotoStore webpStore({_Enc? enc}) => PhotoStore(
      docs,
      encoder: enc ?? _Enc(webpBytes),
      verify: (_, _) async => true,
    );

    File photo(String name) => File('${docs.path}/photos/$name');

    _Store storeOf(Map<String, CollectionEntry> entries) {
      final dir = Directory.systemTemp.createTempSync('scan-store');
      final store = _Store(
        file: CollectionFile(() async => dir),
        saveDelay: const Duration(days: 1),
        onFlush: () => [
          photo('alpha.webp').existsSync(),
          photo('alpha.png').existsSync(),
        ],
      );
      addTearDown(() {
        store.dispose();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      store.value = CollectionState(entries: entries, loaded: true);
      return store;
    }

    test('a scan add saves a .webp and records it as a cut-out', () async {
      final store = storeOf({});
      final enc = _Enc(webpBytes);
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', tinyPng());
      expect(added.photoSaved, isTrue);
      expect(enc.calls, 1);
      final entry = store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.webp');
      expect(entry.photoCutout, isTrue);
      expect(photo('alpha.webp').readAsBytesSync(), webpBytes);
      expect(photo('alpha.png').existsSync(), isFalse);
      // The collection was saved with the entry (a checked save).
      expect(store.flushes, isNotEmpty);
    });

    test('the background bake saves a .webp too', () async {
      final store = storeOf({});
      final adder = ScanAdder(store: store, photos: webpStore());
      final added = await adder.add('alpha', null);
      final done = await adder.attachPhoto(added, tinyPng());
      expect(done.photoSaved, isTrue);
      expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.webp');
      expect(photo('alpha.webp').existsSync(), isTrue);
    });

    test(
      'Undo after the bake deletes the photo only after a checked save',
      () async {
        final store = storeOf({});
        final adder = ScanAdder(store: store, photos: webpStore());
        final added = await adder.add('alpha', null);
        final done = await adder.attachPhoto(added, tinyPng());
        store.flushes.clear();
        await adder.undo(done);
        expect(store.value.entryOf('alpha'), isNull);
        expect(photo('alpha.webp').existsSync(), isFalse);
        // At the checked save the file was still there: the collection that no
        // longer needs it was saved first.
        expect(store.flushes, [
          [true, false],
        ]);
      },
    );

    test(
      'Undo keeps the photo when the collection could not be saved',
      () async {
        final store = storeOf({});
        final adder = ScanAdder(store: store, photos: webpStore());
        final done = await adder.attachPhoto(
          await adder.add('alpha', null),
          tinyPng(),
        );
        store.failFlush = true;
        await adder.undo(done);
        expect(store.value.entryOf('alpha'), isNull);
        expect(photo('alpha.webp').existsSync(), isTrue);
      },
    );

    test('a bake that finishes after Undo writes nothing', () async {
      final store = storeOf({});
      final enc = _Enc(webpBytes);
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', null);
      await adder.undo(added);
      final same = await adder.attachPhoto(added, tinyPng());
      expect(identical(same, added), isTrue);
      expect(enc.calls, 0);
      expect(Directory('${docs.path}/photos').existsSync(), isFalse);
    });

    test('attachPhoto notes a photo that could not be saved', () async {
      final store = storeOf({});
      final adder = ScanAdder(store: store, photos: webpStore());
      final added = await adder.add('alpha', null);
      File('${docs.path}/photos').writeAsStringSync('');
      final done = await adder.attachPhoto(added, tinyPng());
      expect(done.photoFailed, isTrue);
      expect(done.photoSaved, isFalse);
      expect(store.value.entryOf('alpha')!.mark, Mark.owned);
    });

    test('a cancel seen inside the lock writes nothing', () async {
      final store = storeOf({});
      final enc = _Enc(webpBytes);
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', null);
      final same = await adder.attachPhoto(
        added,
        tinyPng(),
        cancelled: () => true,
      );
      expect(identical(same, added), isTrue);
      expect(enc.calls, 0);
      expect(Directory('${docs.path}/photos').existsSync(), isFalse);
      expect(store.value.entryOf('alpha')!.photo, isNull);
    });

    test('Undo while the bake is being saved leaves no file behind', () async {
      final store = storeOf({});
      final inEncoder = Completer<void>();
      final release = Completer<void>();
      final enc = _Enc(
        webpBytes,
        gate: () async {
          inEncoder.complete();
          await release.future;
        },
      );
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', null);
      final attach = adder.attachPhoto(added, tinyPng());
      await inEncoder.future;
      final undo = adder.undo(added);
      release.complete();
      await Future.wait([attach, undo]);
      expect(store.value.entryOf('alpha'), isNull);
      expect(photo('alpha.webp').existsSync(), isFalse);
      expect(photo('alpha.png').existsSync(), isFalse);
    });

    test('Undo of a copy add while its bake is written attaches nothing '
        '(review of 0b4eb38)', () async {
      // Owned, no photo: the copy add's bake could attach.
      final store = storeOf({
        'alpha': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
        ),
      });
      final inEncoder = Completer<void>();
      final release = Completer<void>();
      final enc = _Enc(
        webpBytes,
        gate: () async {
          inEncoder.complete();
          await release.future;
        },
      );
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', null);
      expect(added.copy, isTrue);
      final attach = adder.attachPhoto(added, tinyPng());
      await inEncoder.future;
      final undo = adder.undo(added);
      release.complete();
      await Future.wait([attach, undo]);
      final entry = store.value.entryOf('alpha')!;
      expect(entry.photo, isNull);
      expect(entry.duplicates, 0);
      await pumpEventQueue();
      expect(photo('alpha.webp').existsSync(), isFalse);
    });

    test('a copy add keeps the photo the mug already has', () async {
      final store = storeOf({
        'alpha': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          photo: 'photos/alpha.webp',
          photoAt: 5,
        ),
      });
      photo('alpha.webp')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([9, 9, 9]);
      final enc = _Enc(webpBytes);
      final adder = ScanAdder(
        store: store,
        photos: webpStore(enc: enc),
      );
      final added = await adder.add('alpha', tinyPng());
      expect(added.copy, isTrue);
      expect(added.photoSaved, isFalse);
      expect(enc.calls, 0);
      expect(store.value.entryOf('alpha')!.duplicates, 1);
      expect(photo('alpha.webp').readAsBytesSync(), [9, 9, 9]);
      // Undoing the copy leaves the original photo alone.
      await adder.undo(added);
      expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.webp');
      expect(store.value.entryOf('alpha')!.duplicates, 0);
      expect(photo('alpha.webp').readAsBytesSync(), [9, 9, 9]);
    });

    group('Undo reverts only what the add did (review of 9d5d3e7)', () {
      PhotoMigrator migratorOf(CollectionStore store) =>
          PhotoMigrator(collection: store, photos: webpStore(), log: (_) {});

      test(
        'Undo of a copy keeps a photo the migrator converted meanwhile',
        () async {
          // An owned mug with a PNG photo from before WebP; the scan adds one
          // more copy; the migrator moves the photo to WebP; then Undo.
          final store = storeOf({
            'alpha': CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 12, 1),
              photo: 'photos/alpha.png',
              photoAt: 5,
            ),
          });
          photo('alpha.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(List.filled(1000, 1));
          final adder = ScanAdder(store: store, photos: webpStore());
          final added = await adder.add('alpha', null);
          expect(added.copy, isTrue);
          expect(await migratorOf(store).run(), 1);
          expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.webp');
          await adder.undo(added);
          final entry = store.value.entryOf('alpha')!;
          expect(entry.duplicates, 0);
          expect(entry.photo, 'photos/alpha.webp');
          expect(entry.photoAt, 5);
          expect(photo('alpha.webp').existsSync(), isTrue);
        },
      );

      test(
        'Undo of wishlist to owned keeps the wishlist mug\'s photo',
        () async {
          final store = storeOf({
            'alpha': CollectionEntry(
              mark: Mark.wishlist,
              added: DateTime(2026, 12, 1),
              everOwned: true,
              photo: 'photos/alpha.png',
              photoAt: 5,
            ),
          });
          photo('alpha.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(List.filled(1000, 1));
          final adder = ScanAdder(store: store, photos: webpStore());
          final added = await adder.add('alpha', null);
          expect(await migratorOf(store).run(), 1);
          await adder.undo(added);
          final entry = store.value.entryOf('alpha')!;
          expect(entry.mark, Mark.wishlist);
          expect(entry.photo, 'photos/alpha.webp');
          expect(photo('alpha.webp').existsSync(), isTrue);
        },
      );

      test(
        'Undo of a copy keeps the photo of the earlier add\'s bake',
        () async {
          final store = storeOf({});
          final adder = ScanAdder(store: store, photos: webpStore());
          final a1 = await adder.add(
            'alpha',
            null,
          ); // its bake is still running
          final a2 = await adder.add('alpha', null); // one more copy
          expect(a2.copy, isTrue);
          final a1Done = await adder.attachPhoto(a1, tinyPng());
          expect(a1Done.photoSaved, isTrue);
          await adder.undo(a2);
          final entry = store.value.entryOf('alpha')!;
          expect(entry.mark, Mark.owned);
          expect(entry.duplicates, 0);
          expect(entry.photo, 'photos/alpha.webp');
          expect(photo('alpha.webp').existsSync(), isTrue);
        },
      );

      test('Undo of the add that wrote the photo removes it, also after a conversion', () async {
        final store = storeOf({});
        // Saved as PNG (no encoder), converted later by the migrator.
        final adder = ScanAdder(store: store, photos: PhotoStore(docs));
        final added = await adder.add('alpha', tinyPng());
        expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
        // The PNG here is far smaller than a real one; make the fake smaller.
        final tiny = _Enc(Uint8List.fromList([1]));
        final migrator = PhotoMigrator(
          collection: store,
          photos: PhotoStore(docs, encoder: tiny, verify: (_, _) async => true),
          log: (_) {},
        );
        expect(await migrator.run(), 1);
        expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.webp');
        await adder.undo(added);
        expect(store.value.entryOf('alpha'), isNull);
        expect(photo('alpha.webp').existsSync(), isFalse);
        expect(photo('alpha.png').existsSync(), isFalse);
      });

      test(
        'a scan attach does not take a photo the mug got meanwhile',
        () async {
          final store = storeOf({});
          final inEncoder = Completer<void>();
          final release = Completer<void>();
          final enc = _Enc(
            webpBytes,
            gate: () async {
              inEncoder.complete();
              await release.future;
            },
          );
          final adder = ScanAdder(
            store: store,
            photos: webpStore(enc: enc),
          );
          final added = await adder.add('alpha', null);
          final attach = adder.attachPhoto(added, tinyPng());
          await inEncoder.future;
          // The entry got a photo of its own while the encoder worked.
          store.setPhoto('alpha', 'photos/other.png', at: 9);
          release.complete();
          final done = await attach;
          expect(identical(done, added), isTrue);
          expect(store.value.entryOf('alpha')!.photo, 'photos/other.png');
        },
      );

      test(
        'Undo while the bake\'s collection save runs removes the mug',
        () async {
          final store = storeOf({});
          final inFlush = Completer<void>();
          final release = Completer<void>();
          final added0 = ScanAdder(store: store, photos: webpStore());
          final added = await added0.add('alpha', null);
          store
            ..inFirst = inFlush
            ..gateFirst = release.future;
          final attach = added0.attachPhoto(added, tinyPng());
          await inFlush.future; // the entry has the photo, the save is running
          expect(store.value.entryOf('alpha')!.photo, isNotNull);
          expect(
            added.photoSaved,
            isTrue,
            reason: 'noted when the entry changed',
          );
          final undo = added0.undo(added);
          release.complete();
          await Future.wait<void>([attach, undo]);
          expect(store.value.entryOf('alpha'), isNull);
          expect(photo('alpha.webp').existsSync(), isFalse);
          expect(photo('alpha.png').existsSync(), isFalse);
        },
      );

      test(
        'Undo changes the collection at once, before the migrator\'s turn',
        () async {
          final store = storeOf({});
          final migrator = migratorOf(store);
          final adder = ScanAdder(
            store: store,
            photos: webpStore(),
            migrator: migrator,
          );
          final a1 = await adder.add('alpha', null);
          final gate = Completer<void>();
          final hold = migrator.exclusive(() => gate.future);
          final undo = adder.undo(a1);
          expect(store.value.entryOf('alpha'), isNull, reason: 'at once');
          // The mug is scanned again in the gap: a fresh add, then a copy.
          await adder.add('alpha', null);
          final a3 = await adder.add('alpha', null);
          expect(a3.copy, isTrue);
          expect(store.value.entryOf('alpha')!.duplicates, 1);
          gate.complete();
          await Future.wait<void>([hold, undo]);
          // The old Undo did not touch the new adds.
          expect(store.value.entryOf('alpha')!.duplicates, 1);
        },
      );

      test('Undo\'s save and deletes run inside the migrator\'s exclusive '
          'turn', () async {
        final store = storeOf({});
        final migrator = migratorOf(store);
        final adder = ScanAdder(
          store: store,
          photos: webpStore(),
          migrator: migrator,
        );
        final added = await adder.add('alpha', null);
        final gate = Completer<void>();
        var undone = false;
        final hold = migrator.exclusive(() => gate.future);
        final undo = adder.undo(added).then((_) => undone = true);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(undone, isFalse, reason: 'waits for the exclusive turn');
        expect(
          store.value.entryOf('alpha'),
          isNull,
          reason: 'reverted at once',
        );
        gate.complete();
        await Future.wait<void>([hold, undo]);
        expect(store.value.entryOf('alpha'), isNull);
      });
    });
  });
}

/// A "WebP" encoder with fixed bytes; [gate] runs inside it, the moment "in
/// the middle of a save".
class _Enc extends PhotoEncoder {
  _Enc(this.bytes, {this.gate});

  final Uint8List bytes;
  final Future<void> Function()? gate;
  int calls = 0;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    calls++;
    await gate?.call();
    return bytes;
  }
}

/// A collection store that notes what [onFlush] saw at each checked save, and
/// can be made to fail it.
class _Store extends CollectionStore {
  _Store({required super.file, super.saveDelay, required this.onFlush});

  final List<bool> Function() onFlush;

  /// The first checked save waits for this (when set): the moment "the
  /// collection is being written".
  Future<void>? gateFirst;
  Completer<void>? inFirst;
  final List<List<bool>> flushes = [];
  bool failFlush = false;

  @override
  Future<bool> flushChecked() async {
    flushes.add(onFlush());
    final gate = gateFirst;
    if (gate != null) {
      gateFirst = null;
      inFirst?.complete();
      await gate;
    }
    if (failFlush) return false;
    return super.flushChecked();
  }
}
