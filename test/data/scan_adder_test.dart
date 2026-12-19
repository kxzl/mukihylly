import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_encoder.dart';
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
  final List<List<bool>> flushes = [];
  bool failFlush = false;

  @override
  Future<bool> flushChecked() async {
    flushes.add(onFlush());
    if (failFlush) return false;
    return super.flushChecked();
  }
}
