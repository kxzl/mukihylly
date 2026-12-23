import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';

import '../helpers/fake_catalog.dart';

/// Records the paths the janitor asks to delete, and touches no file.
class _RecordingPhotos extends PhotoStore {
  _RecordingPhotos(super.documents);

  final List<String> deleted = [];

  @override
  Future<bool> deleteAtIf(String path, bool Function() safe) async {
    // The PNG path stands for the photo; the janitor also asks for the other
    // format (checked with real files in photo_safety_test.dart).
    if (!path.endsWith('.png') || !safe()) return false;
    deleted.add(path);
    return true;
  }
}

/// A collection file on a phone with no space left.
class _FullPhone extends CollectionFile {
  _FullPhone(Directory docs) : super(() async => docs);

  @override
  Future<void> write(String text) async =>
      throw const FileSystemException('disk full');
}

CollectionEntry _owned({String? photo}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime.utc(2026, 1, 1),
  photo: photo,
  photoAt: photo == null ? null : 1,
);

void main() {
  const grace = PhotoJanitor.defaultGrace;

  group('with a fake clock', () {
    late _RecordingPhotos photos;
    late CollectionStore store;
    late PhotoJanitor janitor;

    /// Runs [body] with fake time, a janitor, and an owned mug "alpha" that
    /// has a photo.
    void run(
      void Function(FakeAsync async) body, {
      Map<String, CollectionEntry>? entries,
    }) {
      fakeAsync((async) {
        photos = _RecordingPhotos(Directory.systemTemp);
        store = fakeCollection(
          entries: entries ?? {'alpha': _owned(photo: 'photos/alpha.png')},
        );
        janitor = PhotoJanitor(collection: store, photos: photos, grace: grace)
          ..start();
        body(async);
        janitor.dispose();
      });
    }

    test('the grace outlasts the Undo note, also when its flip-in is late', () {
      // The note holds noteHoldUndo only after its flip-in, and the flip-in
      // needs frames. Keep a wide margin so a longer hold fails this test.
      expect(
        grace,
        greaterThan(
          MotionSpecs.noteHoldUndo +
              AppMotion.standard.noteIn +
              const Duration(seconds: 20),
        ),
      );
    });

    group('while an Undo is on offer', () {
      test('the file stays for an hour, and goes when the Undo ends', () {
        run((async) {
          final release = store.undoHolds.hold('alpha');
          store.unmark('alpha');

          async.elapse(const Duration(hours: 1));
          expect(photos.deleted, isEmpty);
          release();
          async.flushMicrotasks();
          expect(photos.deleted, ['photos/alpha.png']);
          expect(janitor.pendingMugs, isEmpty);
        });
      });

      test(
        'an Undo after an hour brings back the entry and keeps the file',
        () {
          run((async) {
            final old = store.value.entryOf('alpha')!;
            final release = store.undoHolds.hold('alpha');
            store.unmark('alpha');
            async.elapse(const Duration(hours: 1));

            store.restore('alpha', old);
            release();
            async.elapse(grace * 2);
            expect(photos.deleted, isEmpty);
            expect(store.value.entryOf('alpha'), old);
          });
        },
      );

      test('an Undo that ends early leaves the usual wait', () {
        run((async) {
          final release = store.undoHolds.hold('alpha');
          store.unmark('alpha');
          async.elapse(const Duration(seconds: 2));
          release();
          async.flushMicrotasks();
          expect(photos.deleted, isEmpty);
          async.elapse(grace);
          expect(photos.deleted, ['photos/alpha.png']);
        });
      });

      test('two holds: the file goes only after the last one', () {
        run((async) {
          final note = store.undoHolds.hold('alpha');
          final page = store.undoHolds.hold('alpha');
          store.unmark('alpha');
          async.elapse(grace);
          note();
          note();
          async.flushMicrotasks();
          expect(photos.deleted, isEmpty);
          page();
          async.flushMicrotasks();
          expect(photos.deleted, ['photos/alpha.png']);
        });
      });

      test('a hold on another mug keeps nothing', () {
        run((async) {
          store.undoHolds.hold('beta');
          store.unmark('alpha');
          async.elapse(grace);
          expect(photos.deleted, ['photos/alpha.png']);
        });
      });

      test(
        'never released, as when the app is killed: the file only stays',
        () {
          run((async) {
            store.undoHolds.hold('alpha');
            store.unmark('alpha');
            async.elapse(const Duration(days: 1));
            expect(photos.deleted, isEmpty);
            expect(store.value.entryOf('alpha'), isNull);
          });
        },
      );
    });

    test('removing the mark deletes the photo file after the grace time', () {
      run((async) {
        store.unmark('alpha');

        async.elapse(grace - const Duration(milliseconds: 1));
        expect(photos.deleted, isEmpty, reason: 'still there for the Undo');
        async.elapse(const Duration(milliseconds: 1));
        expect(photos.deleted, ['photos/alpha.png']);
        expect(janitor.pendingMugs, isEmpty);
      });
    });

    test('toggling the owned mark off deletes the photo file', () {
      run((async) {
        store.toggle('alpha', Mark.owned);

        async.elapse(grace);
        expect(photos.deleted, ['photos/alpha.png']);
      });
    });

    test('an Undo inside the grace time keeps the file and the entry', () {
      run((async) {
        final old = store.value.entryOf('alpha')!;
        store.unmark('alpha');
        async.elapse(const Duration(seconds: 3));
        store.restore('alpha', old);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
        expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
      });
    });

    test('an Undo after a long time in the background deletes nothing', () {
      run((async) {
        final old = store.value.entryOf('alpha')!;
        store.unmark('alpha');
        // The app sleeps: the note's hold has not even started when the old 6 s
        // wait would have ended. The user comes back and taps Undo.
        async.elapse(
          MotionSpecs.noteHoldUndo +
              AppMotion.standard.noteIn +
              const Duration(seconds: 10),
        );
        expect(photos.deleted, isEmpty);
        store.restore('alpha', old);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a new photo at the same path is not deleted by an old removal', () {
      run((async) {
        store.unmark('alpha');
        store.mark('alpha', Mark.owned);
        store.setPhoto('alpha', 'photos/alpha.png', at: 2);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a mug marked again and retaken inside the grace keeps the photo', () {
      run((async) {
        store.unmark('alpha');
        async.elapse(const Duration(seconds: 5));
        // Marked again: the new photo is saved to the same file, and the entry
        // gets its path only a moment later.
        store.mark('alpha', Mark.owned);
        expect(janitor.pendingMugs, isEmpty);
        async.elapse(const Duration(seconds: 2));
        store.setPhoto('alpha', 'photos/alpha.png', at: 2);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a mug marked again and retaken after the old wait ended is safe', () {
      run((async) {
        store.unmark('alpha');
        async.elapse(grace - const Duration(seconds: 1));
        store.mark('alpha', Mark.owned);
        // The old timer would fire here, before the retake has an entry.
        async.elapse(const Duration(seconds: 2));
        expect(photos.deleted, isEmpty);
        store.setPhoto('alpha', 'photos/alpha.png', at: 2);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('marked again, then removed again, waits a full new grace', () {
      run((async) {
        store.unmark('alpha');
        async.elapse(const Duration(seconds: 10));
        store.mark('alpha', Mark.owned);
        store.setPhoto('alpha', 'photos/alpha.png', at: 2);
        async.elapse(const Duration(seconds: 10));
        store.unmark('alpha');

        async.elapse(grace - const Duration(milliseconds: 1));
        expect(photos.deleted, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(photos.deleted, ['photos/alpha.png']);
      });
    });

    test('an import that brings the mug back cancels the wait', () {
      run((async) {
        store.unmark('alpha');
        async.elapse(const Duration(seconds: 2));
        // What replaceAll does at its end: one new state.
        store.value = CollectionState(
          entries: {'alpha': _owned(photo: 'photos/alpha.png')},
          loaded: true,
        );

        expect(janitor.pendingMugs, isEmpty);
        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('an import that drops the entries deletes their photos', () {
      run(
        entries: {
          'alpha': _owned(photo: 'photos/alpha.png'),
          'beta': _owned(photo: 'photos/beta.png'),
          'gamma': _owned(photo: 'photos/gamma.png'),
        },
        (async) {
          store.unmark('alpha');
          async.elapse(const Duration(seconds: 5));
          // The import keeps gamma only: beta is dropped now, alpha is still
          // waiting from before.
          store.value = CollectionState(
            entries: {'gamma': _owned(photo: 'photos/gamma.png')},
            loaded: true,
          );
          expect(janitor.pendingMugs, {'alpha', 'beta'});

          async.elapse(grace);
          expect(
            photos.deleted,
            unorderedEquals(['photos/alpha.png', 'photos/beta.png']),
          );
        },
      );
    });

    test('an import that gives another mug the path keeps the file', () {
      run((async) {
        store.unmark('alpha');
        store.value = CollectionState(
          entries: {'beta': _owned(photo: 'photos/alpha.png')},
          loaded: true,
        );

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a change that leaves the entries alone does not touch the wait', () {
      run((async) {
        store.unmark('alpha');
        store.value = CollectionState(
          entries: store.value.entries,
          settings: store.value.settings,
          loaded: true,
        );

        async.elapse(grace);
        expect(photos.deleted, ['photos/alpha.png']);
      });
    });

    test('moving to the wishlist keeps the file', () {
      run((async) {
        store.mark('alpha', Mark.wishlist);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a retake replaces the file and deletes nothing', () {
      run((async) {
        store.setPhoto('alpha', 'photos/alpha.png', at: 2);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('removing only the photo is left to the caller', () {
      run((async) {
        store.clearPhoto('alpha');

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a mug with no photo, and a second removal, delete only once', () {
      run((async) {
        store.mark('beta', Mark.owned);
        store.unmark('beta');
        store.unmark('alpha');
        store.unmark('alpha');

        async.elapse(grace * 2);
        expect(photos.deleted, ['photos/alpha.png']);
      });
    });

    test('it never touches another mug photo', () {
      run(
        entries: {
          'alpha': _owned(photo: 'photos/alpha.png'),
          'beta': _owned(photo: 'photos/beta.png'),
        },
        (async) {
          store.unmark('alpha');

          async.elapse(grace * 2);
          expect(photos.deleted, ['photos/alpha.png']);
        },
      );
    });

    test('after dispose nothing is deleted', () {
      run((async) {
        store.unmark('alpha');
        janitor.dispose();

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });

    test('a path that is not in the exact lowercase form is never deleted', () {
      run(
        entries: {
          'alpha': _owned(photo: 'photos/ALPHA.png'),
          'beta': _owned(photo: 'photos/be.ta.png'),
          'gamma': _owned(photo: 'photos/Gamma.png'),
        },
        (async) {
          store.unmark('alpha');
          store.unmark('beta');
          store.unmark('gamma');

          expect(janitor.pendingMugs, isEmpty);
          async.elapse(grace * 2);
          expect(photos.deleted, isEmpty);
        },
      );
    });

    test('an alias of the path in another case counts as still in use', () {
      run(
        entries: {
          'alpha': _owned(photo: 'photos/alpha.png'),
          'beta': _owned(photo: 'photos/Alpha.png'),
        },
        (async) {
          // On a file system that ignores case, both entries are one file.
          store.unmark('alpha');

          async.elapse(grace * 2);
          expect(photos.deleted, isEmpty);
        },
      );
    });

    test('an alias that appears during the wait cancels it', () {
      run((async) {
        store.unmark('alpha');
        store.mark('beta', Mark.owned);
        store.setPhoto('beta', 'photos/ALPHA.png', at: 2);

        async.elapse(grace * 2);
        expect(photos.deleted, isEmpty);
      });
    });
  });

  group('with real files', () {
    late Directory docs;
    late PhotoStore photos;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('janitor');
      photos = PhotoStore(docs);
    });
    tearDown(() => docs.deleteSync(recursive: true));

    test('the janitor removes the real file of an unmarked mug', () async {
      const short = Duration(milliseconds: 40);
      final store = fakeCollection();
      final janitor = PhotoJanitor(
        collection: store,
        photos: photos,
        grace: short,
      )..start();
      addTearDown(janitor.dispose);
      store.mark('alpha', Mark.owned);
      final path = await photos.save('alpha', Uint8List.fromList([1]));
      store.setPhoto('alpha', path, at: 1);

      store.unmark('alpha');
      expect(photos.file(path).existsSync(), isTrue);
      await Future<void>.delayed(short * 5);
      expect(photos.file(path).existsSync(), isFalse);
    });

    test('a removal that could not be saved keeps the file', () async {
      const short = Duration(milliseconds: 40);
      final store = CollectionStore(
        file: _FullPhone(docs),
        saveDelay: Duration.zero,
      );
      addTearDown(store.dispose);
      store.value = CollectionState(
        entries: {'alpha': _owned(photo: 'photos/alpha.png')},
        loaded: true,
      );
      final janitor = PhotoJanitor(
        collection: store,
        photos: photos,
        grace: short,
      )..start();
      addTearDown(janitor.dispose);
      final path = await photos.save('alpha', Uint8List.fromList([1]));

      store.unmark('alpha');
      await Future<void>.delayed(short * 5);

      expect(janitor.pendingMugs, isEmpty);
      expect(photos.file(path).existsSync(), isTrue);
    });

    test('an import over a pending removal is read by the janitor', () async {
      final store = fakeCollection(
        entries: {
          'alpha': _owned(photo: 'photos/alpha.png'),
          'beta': _owned(photo: 'photos/beta.png'),
        },
      );
      // Long grace: the test reads the waiting list, not the clock.
      final janitor = PhotoJanitor(
        collection: store,
        photos: photos,
        grace: const Duration(hours: 1),
      )..start();
      addTearDown(janitor.dispose);

      store.unmark('alpha');
      expect(janitor.pendingMugs, {'alpha'});
      await store.replaceAll(
        CollectionState(
          entries: {'alpha': _owned(photo: 'photos/alpha.png')},
          loaded: true,
        ),
      );
      expect(janitor.pendingMugs, {
        'beta',
      }, reason: 'alpha is back; the import dropped beta');
    });

    test('deleteAtIf deletes the exact lowercase path', () async {
      final file = photos.file('photos/alpha.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await photos.deleteAtIf('photos/alpha.png', () => true);

      expect(file.existsSync(), isFalse);
    });

    test('deleteAtIf leaves a path in another form alone', () async {
      final file = photos.file('photos/alpha.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([1]);
      final outside = File('${docs.path}/keep.txt')..writeAsStringSync('x');

      // On a file system that ignores case, these would reach alpha.png.
      await photos.deleteAtIf('photos/Alpha.png', () => true);
      await photos.deleteAtIf('photos/ALPHA.png', () => true);
      await photos.deleteAtIf('photos/alpha.PNG', () => true);
      await photos.deleteAtIf('keep.txt', () => true);
      await photos.deleteAtIf('photos/../keep.txt', () => true);

      expect(file.existsSync(), isTrue);
      expect(outside.existsSync(), isTrue);
    });

    test('isCanonicalPath matches what relativePath produces', () {
      expect(
        PhotoStore.isCanonicalPath(PhotoStore.relativePath('a-b-1')),
        isTrue,
      );
      expect(PhotoStore.isCanonicalPath('photos/a_b.png'), isFalse);
      expect(PhotoStore.isCanonicalPath('photos/.png'), isFalse);
      expect(PhotoStore.isCanonicalPath('photos/a/b.png'), isFalse);
    });
  });
}
