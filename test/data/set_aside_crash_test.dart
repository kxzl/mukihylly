import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';

/// Setting a collection aside and restoring one, killed at every step (and
/// killed again at every step of the start that repairs it): each collection
/// must end up with exactly its own photos.
void main() {
  late Directory docs;

  setUp(() => docs = Directory.systemTemp.createTempSync('set_aside_crash'));
  tearDown(() => docs.deleteSync(recursive: true));

  void put(String path, String text) {
    File('${docs.path}/$path')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  /// A collection whose mugs each have the photo `photos/<id>.webp`.
  String collection(List<String> ids) => jsonEncode({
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
    'settings': <String, Object?>{},
  });

  void clear() {
    docs.deleteSync(recursive: true);
    docs.createSync();
  }

  /// The photo files under [path], by name, with their text.
  Map<String, String> photos(String path) {
    final dir = Directory('${docs.path}/$path');
    return {
      if (dir.existsSync())
        for (final f
            in dir.listSync(recursive: true).whereType<File>().toList()
              ..sort((a, b) => a.path.compareTo(b.path)))
          f.uri.pathSegments.last: f.readAsStringSync(),
    };
  }

  /// Every collection on disk with its photos: the mug ids (or the raw text of
  /// a damaged file), then the photo texts. The current one comes first.
  List<(String, Map<String, String>)> all() {
    String name(File f) {
      final text = f.readAsStringSync();
      try {
        final ids = ((jsonDecode(text) as Map)['entries'] as Map).keys.toList();
        return (ids..sort()).join(',');
      } on FormatException {
        return text;
      }
    }

    final current = File('${docs.path}/user_data.json');
    return [
      (current.existsSync() ? name(current) : '', photos('photos')),
      for (final f
          in Directory('${docs.path}/set_aside')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.contains('user_data.json')))
        (
          name(f),
          photos(
            'set_aside/${CollectionFile.photosOf(f).uri.pathSegments.lastWhere((s) => s.isNotEmpty)}',
          ),
        ),
    ];
  }

  /// One run of the app that is killed before change number [killAt] on disk.
  /// Returns whether it got that far.
  Future<bool> run(int killAt, {bool restore = false}) async {
    var step = 0;
    var killed = false;
    final store = CollectionStore(
      file: CollectionFile(
        () async => docs,
        beforeStep: () {
          if (killed || step++ == killAt) {
            killed = true;
            throw const _Killed();
          }
        },
      ),
      saveDelay: const Duration(days: 1),
    );
    await store.load();
    if (restore && !killed) {
      try {
        await store.restoreSetAside((await store.newestSetAside())!);
      } catch (_) {
        expect(killed, isTrue);
      }
    }
    store.dispose();
    return killed;
  }

  Future<int> killEverywhere({
    required void Function() before,
    required void Function(String reason) check,
    bool restore = false,
  }) async {
    for (var first = 0; ; first++) {
      for (var second = 0; ; second++) {
        clear();
        before();
        if (!await run(first, restore: restore)) {
          check('not killed');
          return first;
        }
        final again = await run(second);
        // Two clean starts: the second must have nothing left to do.
        await run(-1);
        final once = all().toString();
        await run(-1);
        expect(all().toString(), once);
        expect(
          File('${docs.path}/set_aside/restore.json').existsSync(),
          isFalse,
        );
        check('killed at $first, then ${again ? second : 'not'}');
        if (!again) break;
      }
    }
  }

  test('a damaged collection takes all photos with it', () async {
    const damaged =
        '{"schema":2,"entries":{"a":{"mark":"owned",'
        '"photo":"photos/a.webp"},"b":{"mark"';
    final steps = await killEverywhere(
      before: () {
        put('user_data.json', damaged);
        put('photos/a.webp', 'a');
        put('photos/a.orig.webp', 'a as taken');
        put('photos/b.webp', 'b');
      },
      check: (reason) {
        final [current, aside] = all();
        expect(current.$2, isEmpty, reason: reason);
        expect(aside.$1, damaged, reason: reason);
        expect(aside.$2, {
          'a.webp': 'a',
          'a.orig.webp': 'a as taken',
          'b.webp': 'b',
        }, reason: reason);
      },
    );
    expect(steps, 6);
  });

  test('set-aside files of the version before get their photos', () async {
    await killEverywhere(
      before: () {
        put('user_data.json', collection(['c', 's']));
        put('set_aside/user_data.json.bad', collection(['a', 's', 't']));
        put('set_aside/user_data.json.bad.2', '{"schema":2, cut off');
        File('${docs.path}/set_aside/user_data.json.bad')
            .setLastModifiedSync(DateTime(2026, 12));
        for (final id in ['a', 'c', 's', 't', 'x']) {
          put('photos/$id.webp', id);
        }
      },
      check: (reason) {
        expect(photos('photos'), {
          'c.webp': 'c',
          's.webp': 's',
        }, reason: reason);
        expect(photos('set_aside/photos.bad'), {
          'a.webp': 'a',
          's.webp': 's',
          't.webp': 't',
        }, reason: reason);
        // Nobody names x: it may belong to the file that is cut off.
        expect(photos('set_aside/photos.bad.2'), {
          'x.webp': 'x',
        }, reason: reason);
      },
    );
  });

  test('a restore swaps the collections, each with its photos', () async {
    var swapped = 0;
    final steps = await killEverywhere(
      restore: true,
      before: () {
        put('user_data.json', collection(['c', 's']));
        put('photos/c.webp', 'c');
        put('photos/s.webp', 'the s of c');
        put('set_aside/user_data.json.bad', collection(['a', 's']));
        put('set_aside/photos.bad/a.webp', 'a');
        put('set_aside/photos.bad/s.webp', 'the s of a');
      },
      check: (reason) {
        final found = {for (final (name, photos) in all()) name: photos};
        expect(found, {
          'c,s': {'c.webp': 'c', 's.webp': 'the s of c'},
          'a,s': {'a.webp': 'a', 's.webp': 'the s of a'},
        }, reason: reason);
        if (all().first.$1 == 'a,s') swapped++;
      },
    );
    expect(steps, 6);
    expect(swapped, greaterThan(5));
  });

  test('a damaged journal does not lock a healthy collection', () async {
    for (final damaged in ['{"from":"user_da', '[]', '{"from":"../x"}']) {
      clear();
      put('user_data.json', collection(['c']));
      put('photos/c.webp', 'c');
      put('set_aside/user_data.json.bad', collection(['a']));
      put('set_aside/photos.bad/a.webp', 'a');
      put('set_aside/restore.json', damaged);
      final store = CollectionStore(file: CollectionFile(() async => docs));
      await store.load();

      expect(store.readOnly, isFalse, reason: damaged);
      expect(store.value.entries.keys, ['c']);
      store.dispose();
      expect(
        File('${docs.path}/set_aside/restore.json.bad').readAsStringSync(),
        damaged,
      );
      expect(photos('photos'), {'c.webp': 'c'});
      expect(photos('set_aside/photos.bad'), {'a.webp': 'a'});
    }
  });

  test('a damaged journal with no collection in place stays put', () async {
    put('set_aside/user_data.json.bad', collection(['a']));
    put('set_aside/restore.json', 'damaged');
    final store = CollectionStore(file: CollectionFile(() async => docs));
    await store.load();

    expect(store.readOnly, isTrue);
    expect(File('${docs.path}/set_aside/restore.json').existsSync(), isTrue);
    store.dispose();
  });

  test('a photo saved in the middle of a restore is not lost', () async {
    put('user_data.json', collection(['c']));
    put('photos/c.webp', 'c');
    put('set_aside/user_data.json.bad', collection(['a']));
    put('set_aside/photos.bad/a.webp', 'a');
    await run(3, restore: true);
    put('photos/c.webp', 'c again');

    await run(-1);

    expect(photos('photos'), {'a.webp': 'a'});
    final kept = Directory('${docs.path}/set_aside/photos.bad.2')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.readAsStringSync());
    expect(kept, unorderedEquals(['c', 'c again']));
  });
}

class _Killed implements Exception {
  const _Killed();
}
