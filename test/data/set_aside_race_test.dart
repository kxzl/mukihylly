import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/wait_for.dart';

/// What else may run while a restore swaps the files: saves, marks and the
/// photo janitor (review of PR 201). Mug s is in both collections, each with
/// its own photo.
void main() {
  late Directory docs;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('set_aside_race');
    void put(String path, String text) => File('${docs.path}/$path')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
    put('user_data.json', _document(['c', 's']));
    put('photos/c.webp', 'c');
    put('photos/s.webp', 's of c');
    put('set_aside/user_data.json.bad', _document(['a', 's']));
    put('set_aside/photos.bad/a.webp', 'a');
    put('set_aside/photos.bad/s.webp', 's of a');
  });
  tearDown(() => docs.deleteSync(recursive: true));

  String read(String path) => File('${docs.path}/$path').readAsStringSync();

  /// A loaded store. [atStep] is called before each change on disk of the
  /// restore, with its number: 0 writes the journal, 1 moves the collection, 2
  /// and 3 the photos, 4 the restored collection, 5 deletes the journal.
  Future<CollectionStore> open({
    void Function(int step, CollectionStore store)? atStep,
    CollectionFile Function(void Function() beforeStep)? file,
  }) async {
    var step = 0;
    var loaded = false;
    late final CollectionStore store;
    void beforeStep() {
      if (loaded) atStep?.call(step++, store);
    }

    store = CollectionStore(
      file:
          file?.call(beforeStep) ??
          CollectionFile(() async => docs, beforeStep: beforeStep),
      saveDelay: const Duration(days: 1),
    );
    await store.load();
    loaded = true;
    return store;
  }

  Future<void> restore(CollectionStore store) async =>
      store.restoreSetAside((await store.newestSetAside())!);

  test('a save during a restore that breaks off writes nothing', () async {
    final store = await open(
      atStep: (step, store) {
        if (step == 1) {
          store.mark('m', Mark.owned);
          unawaited(store.flush());
        }
        if (step == 5) throw const FileSystemException('I/O error');
      },
    );
    // A change queued as a save just before the swap begins.
    final aside = (await store.newestSetAside())!;
    final restoring = store.restoreSetAside(aside);
    store.mark('late', Mark.owned);
    final saving = store.flush();

    await expectLater(restoring, throwsA(isA<FileSystemException>()));
    await saving;
    await store.flush();

    expect(store.readOnly, isTrue);
    expect(photoIdsIn(read('user_data.json')), {'a', 's'});
    store.dispose();
    final next = await open();
    expect(next.value.entries.keys, ['a', 's']);
    expect(read('photos/s.webp'), 's of a');
    next.dispose();
  });

  test('the janitor deletes nothing after a restore that broke off', () async {
    final store = await open(
      atStep: (step, _) {
        if (step == 4) throw const FileSystemException('I/O error');
      },
    );
    final janitor = PhotoJanitor(
      collection: store,
      photos: PhotoStore(docs),
      grace: const Duration(milliseconds: 100),
    )..start();
    // The user removes s, then restores the collection that has its own s.
    store.unmark('s');
    await expectLater(restore(store), throwsA(isA<FileSystemException>()));
    await waitFor(() => janitor.pendingMugs.isEmpty);
    await letItNotHappen();

    expect(read('photos/s.webp'), 's of a');
    janitor.dispose();
    store.dispose();
  });

  test('a mark made during the swap is refused, not lost later', () async {
    final store = await open(
      atStep: (step, store) {
        if (step != 1) return;
        expect(store.readOnly, isTrue);
        store.mark('m', Mark.owned);
        expect(store.value.isOwned('m'), isFalse);
      },
    );

    await restore(store);

    expect(store.readOnly, isFalse);
    store.mark('n', Mark.owned);
    expect(await store.flushChecked(), isTrue);
    expect(store.value.entries.keys, ['a', 's', 'n']);
    store.dispose();
  });

  test('the photo of an entry this app cannot read stays', () async {
    final aside = File('${docs.path}/set_aside/user_data.json.bad');
    final json = jsonDecode(aside.readAsStringSync()) as Map;
    ((json['entries'] as Map)['s'] as Map)['mark'] = 'lent';
    aside.writeAsStringSync(jsonEncode(json));
    final store = await open();
    final janitor = PhotoJanitor(
      collection: store,
      photos: PhotoStore(docs),
      grace: const Duration(milliseconds: 20),
    )..start();

    await restore(store);
    expect(store.value.unknown.keys, ['s']);
    // Only c is gone for good.
    expect(janitor.pendingMugs, {'c'});
    await waitFor(() => janitor.pendingMugs.isEmpty);
    await letItNotHappen();

    expect(read('photos/s.webp'), 's of a');
    janitor.dispose();
    store.dispose();
  });

  test('a restore that cannot begin leaves a session that saves', () async {
    late final _FailingOnce file;
    final store = await open(file: (_) => file = _FailingOnce(docs));
    store.mark('m', Mark.owned);
    file.failNext = true;

    await expectLater(restore(store), throwsA(isA<FileSystemException>()));

    expect(store.readOnly, isFalse);
    // No further change and no tap: the pending mark is saved by itself.
    await waitFor(() => read('user_data.json').contains('"m"'));
    expect(store.value.entries.keys, ['c', 's', 'm']);
    store.dispose();
  });
}

/// A collection whose mugs each have the photo `photos/<id>.webp`.
String _document(List<String> ids) => jsonEncode({
  'schema': 2,
  'entries': {
    for (final id in ids)
      id: {
        'mark': 'owned',
        'added': '2026-12-01',
        'photo': 'photos/$id.webp',
        'photoAt': 1,
      },
  },
});

/// A file whose next write fails.
class _FailingOnce extends CollectionFile {
  _FailingOnce(Directory docs) : super(() async => docs);

  bool failNext = false;

  @override
  Future<void> write(String text) {
    if (failNext) {
      failNext = false;
      throw const FileSystemException('disk full');
    }
    return super.write(text);
  }
}
